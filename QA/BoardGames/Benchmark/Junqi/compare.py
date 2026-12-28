"""Run both frozen opponents, retain replays and bootstrap whole deal pairs."""
import argparse
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import random
import subprocess


def run(task):
    level, start, count, destination, binary, variant = task
    with destination.open("xb") as stream:
        subprocess.run([binary, level, str(start), str(count), variant], stdout=stream, check=True)
    return destination


def summary(records, level, start, pairs, variant):
    layouts = []
    totals = Counter()
    times = []
    scores = [[], []]
    for seed in range(start, start + pairs):
        for seat in (0, 1):
            r = next(records)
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
            totals[r["points"]] += 1
            scores[seat].append(r["points"])
            times.extend(r["nanos"])
    if next(records, None) is not None or len(set(layouts)) != pairs:
        raise ValueError("Extra game or duplicate deal")
    times.sort()
    means = [(a + b) * 0.5 for a, b in zip(*scores)]
    rng = random.Random(109)
    samples = sorted(sum(rng.choices(means, k=pairs)) / pairs for _ in range(5000))
    print(f"{level} W/D/L {totals[1]}/{totals[0.5]}/{totals[0]} "
          f"{sum(means)/pairs:.2%} [{samples[124]:.2%}, {samples[4874]:.2%}] "
          f"seats {sum(scores[0])/pairs:.2%} {sum(scores[1])/pairs:.2%} "
          f"median/p95/max ms {times[(len(times)-1)//2]/1e6:.3f} "
          f"{times[(95*len(times)-1)//100]/1e6:.3f} {times[-1]/1e6:.3f}", flush=True)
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
    parser.add_argument("--variant", choices=["hidden", "flip", "teamHidden", "teamOpen"], default="hidden")
    args = parser.parse_args()
    variant = args.variant
    start, pairs, out = args.first_seed, args.pairs, args.output
    if not (1 <= start <= start + pairs - 1 <= 50000 and args.jobs >= 1):
        parser.error("Invalid seed range or jobs")
    out.mkdir()
    width = (pairs + args.jobs - 1) // args.jobs
    layouts = None
    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        for level in ("ultimate", "expert"):
            tasks = [(level, i, min(width, start + pairs - i), out / f"{level}-{i}.jsonl",
                      args.binary.resolve(), variant) for i in range(start, start + pairs, width)]
            deals = summary(rows(pool.map(run, tasks)), level, start, pairs, variant)
            if layouts is not None and layouts != deals:
                raise ValueError("Opponents faced different layouts")
            layouts = deals


if __name__ == "__main__":
    main()
