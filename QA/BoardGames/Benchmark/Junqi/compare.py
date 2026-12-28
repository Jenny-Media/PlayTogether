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
        args = ["--duel-match" if variant in ("open", "hidden", "flip") else "--team-match", *args]
    if not prototype or variant != "teamHidden":
        args.append(variant)
    with destination.open("xb") as stream:
        return subprocess.Popen([binary, *args], stdout=stream)


def run_matches(tasks, workers, *, cli=False):
    # A parent-only signal can arrive between spawning a child and
    # recording its handle. Defer it until we can reap every child, and
    # keep cleanup safe from repeated interrupts. Background shells can
    # start the CLI with SIGINT ignored. Embedded callers keep their
    # own custom handlers.
    interrupted = None

    def request_stop(signum, frame):
        nonlocal interrupted
        if interrupted is None:
            interrupted = signum

    def check_stop():
        if interrupted == signal.SIGTERM:
            raise SystemExit(128 + signal.SIGTERM)
        if interrupted is not None:
            raise KeyboardInterrupt

    previous = {}
    try:
        if cli:
            for sig in (signal.SIGINT, signal.SIGTERM):
                previous[sig] = signal.signal(sig, request_stop)
        elif (threading.current_thread() is threading.main_thread()
              and signal.getsignal(signal.SIGINT) is signal.default_int_handler):
            previous[signal.SIGINT] = signal.signal(signal.SIGINT, request_stop)
        _schedule(tasks, workers, check_stop)
    finally:
        for sig, handler in previous.items():
            signal.signal(sig, handler)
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
            check_stop()
            # A sibling can finish while we validate a replay. Poll again
            # before every new launch, including while filling free slots.
            finished = [child for child in running if child.poll() is not None]
            if not finished:
                if len(running) < workers and not exhausted:
                    task = next(queue, None)
                    if task is None:
                        exhausted = True
                    else:
                        check_stop()
                        running[launch(task)] = task
                elif running:
                    time.sleep(0.05)
                continue
            for child in finished:
                check_stop()
                if child.returncode:
                    raise subprocess.CalledProcessError(child.returncode, child.args)
            for child in finished:
                check_stop()
                level, start, count, path, _, variant, prototype = running.pop(child)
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
    log = record.get("prototype", {})
    if log.get("reference") != "229a151d79b3ec268d788bdfb314c7d77577d7bc":
        raise ValueError("Wrong frozen reference")
    game = record["game"]
    seats, limit = (2, 24) if game["variant"] == "hidden" else (4, 32)
    plies = len(game["actions"]) - seats
    moves = (plies + 1 - record["seat"]) // 2
    if game["startingSeat"] != 0 or not 1 <= plies <= 120 * seats or record["points"] not in (0, 0.5, 1):
        raise ValueError("Unexpected prototype record")
    deals, work = log["completedDeals"], log["transitions"]
    if any(len(values) != moves for values in (deals, work, record["nanos"])):
        raise ValueError("Missing decision diagnostics")
    if any(type(n) is not int or not 0 <= n <= limit or (seats == 2 and n not in (0, limit))
           or type(t) is not int or t < 0 or (n and not t) for n, t in zip(deals, work)):
        raise ValueError("Invalid prototype work")
    # A defender can finish some deals and keep its emergency move without
    # comparing scores. Older full and zero-deal records are unambiguous.
    if "usedComparison" in log:
        used = log["usedComparison"]
    elif any(0 < n < limit for n in deals):
        raise ValueError("Partial decisions require comparison attribution")
    else:
        used = [n == limit for n in deals]
    if (not isinstance(used, list) or len(used) != moves
            or any(type(u) is not bool or (u and n == 0) or (not u and n == limit)
                   for u, n in zip(used, deals))):
        raise ValueError("Invalid comparison attribution")
    flags, fallback = log["flagCaptures"], log["fallbacks"]
    if (type(flags) is not int or type(fallback) is not int or flags not in (0, 1)
            or flags > deals.count(0) or fallback < 0 or flags + fallback != used.count(False)):
        raise ValueError("Inconsistent decision counts")
    counters.update(full=deals.count(limit), partial=used.count(True) - deals.count(limit),
                    flags=flags, fallback=fallback, transitions=sum(work))


def check_open(record, counters):
    log = record.get("openSearch", {})
    if log.get("reference") != "229a151d79b3ec268d788bdfb314c7d77577d7bc":
        raise ValueError("Wrong frozen reference")
    game = record["game"]
    plies = len(game["actions"]) - 2
    moves = (plies + 1 - record["seat"]) // 2
    if game["startingSeat"] != 0 or not 1 <= plies <= 240 or record["points"] not in (0, 0.5, 1):
        raise ValueError("Unexpected Open record")
    depths, work, safety = log["completedDepth"], log["transitions"], log["checkedSafety"]
    if any(len(values) != moves for values in (depths, work, safety, record["nanos"])):
        raise ValueError("Missing decision diagnostics")
    if any(type(d) is not int or not 0 <= d <= 7 or type(t) is not int or t < 0
           or type(s) is not bool or (s and not t) or (d and not s)
           for d, t, s in zip(depths, work, safety)):
        raise ValueError("Invalid Open work")
    counters.update(checked=sum(safety), incomplete=moves - sum(safety), transitions=sum(work))
    counters.update("depth" + str(d) for d in depths)


def check_flip(record, counters):
    log = record.get("flipSearch", {})
    if log.get("reference") != "229a151d79b3ec268d788bdfb314c7d77577d7bc":
        raise ValueError("Wrong frozen reference")
    game = record["game"]
    plies = len(game["actions"])
    moves = (plies + 1 - record["seat"]) // 2
    if (game["startingSeat"] != 0 or len(game["deck"]) != 50 or not 1 <= plies <= 240
            or record["points"] not in (0, 0.5, 1)):
        raise ValueError("Unexpected Flip record")
    army = Counter(flag=1, mine=3, bomb=2, engineer=3, platoon=3, company=3, battalion=2,
                   regiment=2, brigade=2, division=2, army=1, commander=1)
    for owner in (0, 1):
        if Counter(card["rank"] for card in game["deck"]
                   if type(card["owner"]) is int and card["owner"] == owner) != army:
            raise ValueError("Invalid Flip inventory")
    depths, work, branches = log["completedDepth"], log["transitions"], log["revealBranches"]
    if any(len(values) != moves for values in (depths, work, branches, record["nanos"])):
        raise ValueError("Missing decision diagnostics")
    # The Swift hosts check legality. Here count the covered stations before
    # each decision. A certain win can short-circuit the root enumeration.
    revealed = set()
    for ply, action in enumerate(game["actions"]):
        if ply % 2 == record["seat"]:
            i = ply // 2
            d, t, b = depths[i], work[i], branches[i]
            left = 50 - len(revealed)
            if (type(d) is not int or not 0 <= d <= 6 or type(t) is not int or t <= 0
                    or type(b) is not int or not 0 <= b <= min(t, left * min(left, 24))
                    or (ply == 0 and b != 1200)):
                raise ValueError("Invalid Flip work")
        if set(action) == {"flip"}:
            point = action["flip"]["_0"]
            if type(point) is not int or not 0 <= point < 60 or point in revealed:
                raise ValueError("Invalid reveal")
            revealed.add(point)
        elif set(action) != {"move"}:
            raise ValueError("Unexpected Flip action")
    counters.update(transitions=sum(work), revealBranches=sum(branches))
    counters.update("depth" + str(d) for d in depths)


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
            if prototype and (type(r["points"]) not in (int, float) or type(r["seat"]) is not int
                              or type(r["seed"]) is not int or not all(type(t) is int and t > 0 for t in r["nanos"])):
                raise ValueError("Invalid prototype metadata or timings")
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
            if "prototype" in r and (not prototype or variant in ("open", "flip")):
                raise ValueError("Unexpected prototype record")
            if "openSearch" in r and (not prototype or variant != "open"):
                raise ValueError("Unexpected Open record")
            if "flipSearch" in r and (not prototype or variant != "flip"):
                raise ValueError("Unexpected Flip record")
            if prototype:
                if variant == "flip":
                    check_flip(r, counters)
                elif variant == "open":
                    check_open(r, counters)
                else:
                    check_prototype(r, counters)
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
    parser.add_argument("--variant", choices=["hidden", "open", "flip", "teamHidden", "teamOpen"], default=None)
    policies = parser.add_mutually_exclusive_group()
    policies.add_argument("--team-prototype", action="store_true",
                          help="Use the team-match build with the frozen 229a151 opponents")
    policies.add_argument("--duel-prototype", action="store_true",
                          help="Use the duel-match build with the frozen 229a151 opponents")
    args = parser.parse_args()
    if args.duel_prototype and args.variant not in ("hidden", "open", "flip"):
        parser.error("The duel prototype requires --variant open, hidden or flip")
    if args.variant == "open" and not args.duel_prototype:
        parser.error("Use --duel-prototype and --variant open together")
    prototype = args.team_prototype or args.duel_prototype
    if args.team_prototype and args.variant not in (None, "teamHidden", "teamOpen"):
        parser.error("The team prototype only supports teamHidden and teamOpen")
    variant = args.variant or ("teamHidden" if args.team_prototype else "hidden")
    start, pairs, out = args.first_seed, args.pairs, args.output
    if not (1 <= start <= start + pairs - 1 <= 50000 and args.jobs >= 1):
        parser.error("Invalid seed range or jobs")
    out.mkdir()
    # Distribute expensive pairs individually across workers. Interleave
    # opponents so that both encounter similar host load.
    width = 1 if prototype else (pairs + args.jobs - 1) // args.jobs
    levels = ("ultimate", "expert")
    blocks = range(start, start + pairs, width)
    binary = args.binary.resolve()
    tasks = ((level, i, min(width, start + pairs - i), out / f"{level}-{i}.jsonl",
              binary, variant, prototype) for i in blocks for level in levels)
    run_matches(tasks, args.jobs, cli=True)
    # Read completed jobs in seed order regardless of finish order.
    for level in levels:
        paths = (out / f"{level}-{i}.jsonl" for i in blocks)
        summary(rows(paths), level, start, pairs, variant, prototype)


if __name__ == "__main__":
    main()
