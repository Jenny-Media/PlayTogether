"""Run both frozen opponents, retain replays and bootstrap whole deal pairs."""
import argparse
from collections import Counter
import json
from pathlib import Path
import random
import signal
import subprocess
import time
import threading


def launch(task):
    level, start, count, destination, binary, variant, prototype = task
    args = [level, str(start), str(count)]
    if prototype:
        args = ["--team-match", *args]
    if not prototype or variant != "teamHidden":
        args.append(variant)
    with destination.open("xb") as stream:
        return subprocess.Popen([binary, *args], stdout=stream)


def run_matches(tasks, workers):
    # A parent-only SIGINT can arrive between spawning a child and
    # recording its handle. Defer it until we can reap every child, and
    # keep cleanup safe from repeated interrupts. Only the CLI thread
    # owns the process's default interrupt handler.
    interrupted = False

    def request_stop(signum, frame):
        nonlocal interrupted
        interrupted = True

    def check_stop():
        if interrupted:
            raise KeyboardInterrupt

    handle = (threading.current_thread() is threading.main_thread()
              and signal.getsignal(signal.SIGINT) is signal.default_int_handler)
    if handle:
        signal.signal(signal.SIGINT, request_stop)
    try:
        _schedule(tasks, workers, check_stop)
    finally:
        if handle:
            signal.signal(signal.SIGINT, signal.default_int_handler)
    check_stop()


def _schedule(tasks, workers, check_stop):
    def checked_rows(path):
        # A legacy worker can return thousands of pairs in one file.
        # Keep handling interrupts while its siblings are still running.
        check_stop()
        for record in rows([path]):
            check_stop()
            yield record
            check_stop()

    # Only the currently running jobs have children. A failure on either
    # side stops scheduling, even while the other side is still thinking.
    queue = iter(tasks)
    running = {}
    exhausted = False
    seen = {}
    by_seed = {}
    try:
        while running or not exhausted:
            while len(running) < workers and not exhausted:
                task = next(queue, None)
                if task is None:
                    exhausted = True
                    break
                check_stop()
                running[launch(task)] = task
            check_stop()
            finished = [child for child in running if child.poll() is not None]
            if not finished and running:
                time.sleep(0.05)
            for child in finished:
                check_stop()
                level, start, count, path, _, variant, prototype = running.pop(child)
                if child.returncode:
                    raise subprocess.CalledProcessError(child.returncode, child.args)
                # Check the completed block before scheduling more work.
                layouts = validate(checked_rows(path), level, start, count, variant, prototype)[0]
                for seed, layout in enumerate(layouts, start):
                    check_stop()
                    if by_seed.setdefault(seed, layout) != layout:
                        raise ValueError("Opponents faced different layouts")
                    if seen.setdefault(layout, seed) != seed:
                        raise ValueError("Duplicate deal")
    finally:
        # Reap only the matching processes we started. Leave partial
        # replays in place for diagnosis without scoring them.
        for child in running:
            if child.poll() is None:
                child.terminate()
        for child in running:
            try:
                child.wait(timeout=2)
            except subprocess.TimeoutExpired:
                child.kill()
                child.wait()


def check_prototype(record, counters):
    log = record["prototype"]
    if log["reference"] != "229a151d79b3ec268d788bdfb314c7d77577d7bc":
        raise ValueError("Wrong frozen reference")
    game = record["game"]
    plies = len(game["actions"]) - 4
    moves = (plies + 1 - record["seat"]) // 2
    if game["startingSeat"] != 0 or not 1 <= plies <= 480 or record["points"] not in (0, 0.5, 1):
        raise ValueError("Unexpected team record")
    deals, work = log["completedDeals"], log["transitions"]
    if any(len(values) != moves for values in (deals, work, record["nanos"])):
        raise ValueError("Missing decision diagnostics")
    if any(not 0 <= n <= 32 or t < 0 or (n and not t) for n, t in zip(deals, work)):
        raise ValueError("Invalid prototype work")
    flags, fallback = log["flagCaptures"], log["fallbacks"]
    if flags not in (0, 1) or fallback < 0 or flags + fallback != deals.count(0):
        raise ValueError("Inconsistent zero-deal decisions")
    counters.update(full=deals.count(32), partial=sum(0 < n < 32 for n in deals),
                    flags=flags, fallback=fallback, transitions=sum(work))


def validate(records, level, start, pairs, variant, prototype):
    layouts = []
    totals = Counter()
    times = []
    scores = [[], []]
    counters = Counter()
    for seed in range(start, start + pairs):
        for seat in (0, 1):
            r = next(records, None)
            if r is None:
                raise ValueError("Missing game")
            if (r["seed"], r["seat"], r["opponent"]) != (seed, seat, level):
                raise ValueError("Mismatched seat, deal or opponent")
            game = r["game"]
            if game["variant"] != variant:
                raise ValueError("Unexpected variant")
            seats = 4 if variant.startswith("team") else 2
            opening = game["deck"] if variant == "flip" else game["actions"][:seats]
            layout = json.dumps(opening, sort_keys=True)
            if seat == 0:
                layouts.append(layout)
            elif layout != layouts[-1]:
                raise ValueError("Different deployments in a pair")
            if prototype:
                check_prototype(r, counters)
            elif "prototype" in r:
                raise ValueError("Unexpected prototype record")
            totals[r["points"]] += 1
            scores[seat].append(r["points"])
            times.extend(r["nanos"])
    if next(records, None) is not None or len(set(layouts)) != pairs:
        raise ValueError("Extra game or duplicate deal")
    return layouts, totals, times, scores, counters


def summary(records, level, start, pairs, variant, prototype=False):
    layouts, totals, times, scores, counters = validate(records, level, start, pairs, variant, prototype)
    times.sort()
    means = [(a + b) * 0.5 for a, b in zip(*scores)]
    rng = random.Random(109)
    samples = sorted(sum(rng.choices(means, k=pairs)) / pairs for _ in range(5000))
    print(f"{level} W/D/L {totals[1]}/{totals[0.5]}/{totals[0]} "
          f"{sum(means)/pairs:.2%} [{samples[124]:.2%}, {samples[4874]:.2%}] "
          f"seats {sum(scores[0])/pairs:.2%} {sum(scores[1])/pairs:.2%} "
          f"median/p95/max ms {times[(len(times)-1)//2]/1e6:.3f} "
          f"{times[(95*len(times)-1)//100]/1e6:.3f} {times[-1]/1e6:.3f}", flush=True)
    if prototype:
        print(level, "decisions", len(times), dict(counters), flush=True)
    return layouts


def rows(paths):
    for path in paths:
        with path.open() as stream:
            for line in stream:
                yield json.loads(line)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("binary", type=Path)
    parser.add_argument("first_seed", type=int)
    parser.add_argument("pairs", type=int)
    parser.add_argument("output", type=Path)
    parser.add_argument("--jobs", type=int, default=4)
    parser.add_argument("--variant", choices=["hidden", "flip", "teamHidden", "teamOpen"], default=None)
    parser.add_argument("--team-prototype", action="store_true",
                        help="Use the team-match build with the frozen 229a151 opponents")
    args = parser.parse_args()
    if args.team_prototype and args.variant not in (None, "teamHidden", "teamOpen"):
        parser.error("The team prototype only supports teamHidden and teamOpen")
    variant = args.variant or ("teamHidden" if args.team_prototype else "hidden")
    start, pairs, out = args.first_seed, args.pairs, args.output
    if not (1 <= start <= start + pairs - 1 <= 50000 and args.jobs >= 1):
        parser.error("Invalid seed range or jobs")
    out.mkdir()
    # Distribute expensive pairs individually across workers. Interleave
    # opponents so that both encounter similar host load.
    width = 1 if args.team_prototype else (pairs + args.jobs - 1) // args.jobs
    levels = ("ultimate", "expert")
    blocks = range(start, start + pairs, width)
    binary = args.binary.resolve()
    tasks = ((level, i, min(width, start + pairs - i), out / f"{level}-{i}.jsonl",
              binary, variant, args.team_prototype) for i in blocks for level in levels)
    run_matches(tasks, args.jobs)
    # Read completed jobs in seed order regardless of finish order.
    for level in levels:
        paths = (out / f"{level}-{i}.jsonl" for i in blocks)
        summary(rows(paths), level, start, pairs, variant, args.team_prototype)


if __name__ == "__main__":
    main()
