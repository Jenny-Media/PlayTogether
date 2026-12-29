"""Replay every cross-build row in PracticeLadder.csv from two peer executables."""

import argparse
import csv
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import subprocess


def panels(current, trial):
    for game in ("teamHidden", "teamOpen", "flip", "hidden", "open"):
        offset = {"hidden": 33280, "open": 34400}.get(game, 22140)
        yield "peer", current, game, 256, offset, []
    for game in ("gomoku", "star2", "star3", "star4", "star6"):
        yield "peer", current, game, 120, 22140, []
    for game in ("hidden", "open"):
        yield "trialPeer", trial, game, 256, 22140, []
        yield "repeatPeer", current, game, 256, 22140, []
    yield "extraPeer", current, "star6", 720, 22500, ["medium"]


def replay(panel):
    series, binary, game, pairs, offset, selection = panel
    command = [binary, game, str(pairs), str(offset), *selection]
    data = subprocess.check_output(command, text=True)
    rows = list(csv.DictReader(data.splitlines()))
    if ([r["level"] for r in rows] != (selection or ["medium", "hard", "expert"])
            or any(r["game"] != game or int(r["pairs"]) != pairs for r in rows)):
        raise ValueError(f"Unexpected results for {series} {game}")
    print(f"Finished {series} {game}", flush=True)
    return [dict(series=series, **row) for row in rows]


def indexed(rows):
    result = {}
    for row in rows:
        key = row["series"], row["game"], row["level"]
        if key in result:
            raise ValueError(f"Duplicate row {key}")
        result[key] = row
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("current", type=Path, help="peers built from the revised game sources")
    parser.add_argument("trial", type=Path, help="peers built from acedadc")
    parser.add_argument("--jobs", type=int, choices=range(1, 9), default=1)
    args = parser.parse_args()
    report = Path(__file__).resolve().parents[1] / "PracticeLadder.csv"
    with report.open(newline="") as source:
        expected = indexed(row for row in csv.DictReader(source) if row["series"].lower().endswith("peer"))
    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        results = pool.map(replay, panels(args.current.resolve(), args.trial.resolve()))
        actual = indexed(row for group in results for row in group)
    if actual != expected:
        for key in sorted(actual.keys() | expected.keys()):
            if actual.get(key) != expected.get(key):
                print("Mismatch", key, "got", actual.get(key), "expected", expected.get(key))
        raise SystemExit(1)
    games = sum(2 * int(row["pairs"]) for row in actual.values())
    print(f"Verified {len(actual)} rows across {games} games")


if __name__ == "__main__":
    main()
