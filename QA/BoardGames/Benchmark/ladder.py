#!/usr/bin/env python3
"""Run paired external profiles with BoardBenchmark, then verify every replay."""
import argparse
import csv
import hashlib
import io
import os
from pathlib import Path
import signal
import subprocess
import sys
import time
from typing import NamedTuple


class Profile(NamedTuple):
    engine: str
    budget: int
    skill: float = None

    def options(self):
        if self.engine == "katago":
            return ["--visits", str(self.budget), "--network", os.environ["GO_NET"]]
        args = ["--nodes", str(self.budget)]
        if self.skill is not None:
            args += ["--skill", str(self.skill)]
        return args


LEVELS = ["easy", "medium", "hard", "expert", "ultimate"]
PROFILES = {
    **{g: [Profile("katago", v) for v in (1, 2, 12)] for g in ("go19", "go13", "go9")},
    "chess": [Profile("stockfish", 1000, v) for v in (0, 3, 8)] + [Profile("fairy", 1000, 0.5)],
    "xiangqi": [Profile("fairy", 1000, v) for v in (0.3, 1, 4)],
    "gomoku": [Profile("rapfi", n) for n in (10, 100, 1000)],
}


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def schedule(tasks, jobs):
    """Keep at most jobs processes active. No queued work survives a failure."""
    active = {}
    pending = list(reversed(tasks))
    try:
        while pending or active:
            for p, label in list(active.items()):
                if p.poll() is not None:
                    del active[p]
                    if p.returncode:
                        raise RuntimeError(f"{label} failed ({p.returncode}), see its log")
                    print("finished", label, flush=True)
            if pending and len(active) < jobs:
                label, log, args = pending.pop()
                with log.open("x") as out:
                    p = subprocess.Popen(args, stdout=out, stderr=subprocess.STDOUT)
                    active[p] = label
            elif active:
                time.sleep(0.1)
    finally:
        for p in active:
            if p.poll() is None:
                p.terminate()
        for p in active:
            try:
                p.wait(timeout=3)
            except subprocess.TimeoutExpired:
                p.kill()
                p.wait()


class Batch(NamedTuple):
    game: str
    profile: Profile
    label: str
    pairs: int
    skip: int


def plan(games, pairs, skip, batch_pairs=None):
    for game in games:
        for i, profile in enumerate(PROFILES[game]):
            # The deep KataGo runs on large boards dominate a full sweep.
            # Split those first so even a small worker pool stays busy.
            deep = game in ("go19", "go13") and profile.budget == 12
            size = batch_pairs or (1 if deep else pairs)
            for start in range(0, pairs, size):
                label = f"{game}-{i + 1}"
                if size < pairs:
                    label += f"-{start}"
                yield Batch(game, profile, label, min(pairs - start, size), skip + start)


def validate(rows, batches, native, binaries):
    # The Swift verifier regenerates openings and both seat results. Additionally
    # require the exact matrix in directory order, including unchanged binaries.
    if len(rows) != len(batches) * len(LEVELS):
        raise ValueError("Incomplete ladder")
    for i, (game, profile, _, pairs, skip) in enumerate(batches):
        go = profile.engine == "katago"
        for j, level in enumerate(LEVELS):
            row = rows[i * len(LEVELS) + j]
            if (row["game"] != game or row["level"] != level or row["engine"] != profile.engine
                    or row["binarySHA256"] != binaries[profile.engine] or row["nativeSHA256"] != native
                    or int(row["pairs"]) != pairs or int(row["skip"]) != skip
                    or int(row["visits" if go else "nodes"]) != profile.budget
                    or (float(row["skill"]) if row["skill"] else None) != profile.skill
                    or row["networkSHA256"] != (binaries["GO_NET"] if go else "")
                    or row["nnRandomize"] != ("false" if go else "")):
                raise ValueError(f"Unexpected ladder entry for {game} {profile} {level}")


def summarize(rows, batches):
    """Pool counts, seat scores and point margins, never interval endpoints."""
    groups = {}
    for i, row in enumerate(rows):
        batch = batches[i // len(LEVELS)]
        groups.setdefault((batch.game, batch.profile, row["level"]), []).append(row)
    for (game, profile, level), parts in groups.items():
        pairs = sum(int(p["pairs"]) for p in parts)
        wins, draws, losses = (sum(int(p[k]) for p in parts) for k in ("wins", "draws", "losses"))
        first = parts[0]
        # The Swift reporter prints seat percentages to 0.001%. At <= 5000
        # pairs this is precise enough to recover each integer half-point.
        def seat(column):
            points = sum(round(float(p[column]) * int(p["pairs"]) / 50) for p in parts)
            return f"{50 * points / pairs:.3f}"

        margin = ""
        if profile.engine == "katago":
            total = sum(float(p["meanGoMargin"]) * int(p["pairs"]) for p in parts)
            margin = f"{total / pairs:.3f}"
        result = {k: first[k] for k in ("game", "engine", "nodes", "visits", "skill", "level", "skip",
                                         "nativeSHA256", "binarySHA256", "networkSHA256")}
        result.update(pairs=pairs, batchPairs=int(first["pairs"]), wins=wins, draws=draws, losses=losses,
                      scorePct=f"{25 * (2 * wins + draws) / pairs:.3f}",
                      firstPct=seat("firstPct"), secondPct=seat("secondPct"), meanGoMargin=margin)
        yield result


def run(args):
    runner = args.runner.resolve(strict=True)
    batches = list(plan(args.games, args.pairs, args.skip, args.batch_pairs))
    if len(batches) > 1000 or any(b.skip > 45000 for b in batches):
        raise ValueError("Too many batches or offset exceeds 45000. Increase --batch-pairs")
    native = digest(runner)
    binaries = {engine: digest(os.environ[engine.upper()]) for engine in {b.profile.engine for b in batches}}
    if "katago" in binaries:
        binaries["GO_NET"] = digest(os.environ["GO_NET"])
    runs, tasks = [], []
    for game, p, label, count, offset in batches:
        output = args.output / label
        runs.append(str(output))
        command = [runner, "external", "--game", game, "--engine", p.engine,
                   "--binary", os.environ[p.engine.upper()], *p.options(), "--level", "all",
                   "--pairs", str(count), "--skip", str(offset), "--output", output]
        tasks.append((label, args.output / (label + ".log"), command))
    if not (args.verify or args.collect):
        args.output.mkdir(parents=True, exist_ok=False)
        schedule(tasks, args.jobs)
    result = subprocess.run([runner, "external", "report", *runs], check=True, text=True, stdout=subprocess.PIPE)
    rows = list(csv.DictReader(io.StringIO(result.stdout)))
    validate(rows, batches, native, binaries)
    if not args.verify:
        with (args.output / "ladder.csv").open("x") as output:
            output.write(result.stdout)
    elif (args.output / "ladder.csv").read_text() != result.stdout:
        raise ValueError("Ladder CSV differs from verified reports")
    summary = list(summarize(rows, batches))
    if args.summary:
        with args.summary.open("x", newline="") as out:
            writer = csv.DictWriter(out, fieldnames=summary[0].keys(), lineterminator="\n")
            writer.writeheader()
            writer.writerows(summary)
    print("game engine setting", *LEVELS)
    for i in range(0, len(summary), len(LEVELS)):
        first = summary[i]
        setting = first["skill"] or first["visits"] or first["nodes"]
        scores = summary[i:i + len(LEVELS)]
        print(first["game"], first["engine"], setting, *(s["scorePct"] for s in scores))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("runner", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--pairs", type=int, default=32)
    parser.add_argument("--skip", type=int, required=True)
    parser.add_argument("--jobs", type=int, default=1)
    parser.add_argument("--summary", type=Path, help="write pooled counts, seat scores and Go margins to a new CSV")
    parser.add_argument("--batch-pairs", type=int, help="split every profile into batches of this many pairs")
    parser.add_argument("--games", nargs="+", choices=PROFILES, default=list(PROFILES))
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--verify", action="store_true", help="recheck an existing run with its original settings")
    mode.add_argument("--collect", action="store_true", help="verify completed batches and create a missing CSV")
    args = parser.parse_args()
    if not 1 <= args.jobs <= 32 or not 1 <= args.pairs <= 5000 or not 0 <= args.skip <= 45000:
        parser.error("Expected jobs 1–32, pairs 1–5000, skip 0–45000")
    if len(set(args.games)) != len(args.games):
        parser.error("Duplicate game")
    if args.batch_pairs is not None and not 1 <= args.batch_pairs <= args.pairs:
        parser.error("Expected batch size between 1 and --pairs")

    def stop(signum, frame):
        raise SystemExit(128 + signum)

    for sig in (signal.SIGINT, signal.SIGTERM):
        signal.signal(sig, stop)
    try:
        run(args)
    except (OSError, KeyError, ValueError, RuntimeError, subprocess.CalledProcessError) as error:
        sys.exit(f"Ladder failed: {error}")


if __name__ == "__main__":
    main()
