# Native Expert vs Hard

This historical report used the earlier target. See [four-level calibration](AllExpert.md) for the current 60–75% target and results.

Measured December 27, 2026 with Apple Swift 6.4.4 in release mode on an arm64 Mac. The app and the benchmark call the same Swift game libraries. No external engine, weights, book or network service is required.

## Held-out results

Both games met the 60–70% target in each batch and across both batches. Each row combines 512 distinct openings with two games per opening. W/D/L and the scores are from Expert's perspective. A draw earns half a point. The first seat is White in chess and Red in Xiangqi.

| Game | W/D/L | Score | Paired 95% interval | First / second | Decisions |
| --- | --- | ---: | --- | --- | ---: |
| Chess | 651 / 70 / 303 | 67.0% | 64.2–69.7% | 67.8% / 66.2% | 95,159 |
| Xiangqi | 528 / 282 / 214 | 65.3% | 62.8–67.9% | 65.0% / 65.6% | 152,967 |

The two seat scores varied across batches. Over both batches, first minus second was +1.6 percentage points in chess (95% interval −3.8 to +7.1) and −0.6 in Xiangqi (−5.5 to +4.2). The intervals use 5,000 resamples of whole opening pairs. These synthetic games measure relative strength against Hard. They cannot establish a human rating or predict the difficulty for an individual player.

| Game | Skip | W/D/L | Score | Expert / Hard p95 per decision |
| --- | ---: | --- | ---: | --- |
| Chess | 4608 | 341 / 26 / 145 | 69.1% | 11.03 / 6.75 ms |
| Chess | 4864 | 310 / 44 / 158 | 64.8% | 10.52 / 6.56 ms |
| Xiangqi | 4608 | 264 / 140 / 108 | 65.2% | 5.53 / 4.01 ms |
| Xiangqi | 4864 | 264 / 142 / 106 | 65.4% | 5.35 / 3.87 ms |

Each batch passed `--check`. The second batch used the same code to confirm the result after chess scored close to 70%. The timing samples were collected while other work ran on the host. Phone performance and battery use require separate measurements.

## Decisions and regression coverage

* **Chess** keeps Hard's three-ply alpha-beta search. When a capture ends the search, Expert deducts the full value of the capturing piece if the opponent can legally recapture. In the knight defense test, Expert plays c3 so that a queen taking on d4 would be lost. Hard plays a4.
* **Xiangqi** examines profitable captures after each legal escape from check. It scores the line against the opponent's best escape, rewards extra legal destinations for horses, chariots and cannons, and discourages repeated positions. The checking fork test wins a chariot where Hard takes a soldier.
* **Tuning** used development openings starting at offsets 0 and 512. Restricting chess recapture risk to trades with a more valuable attacker and rewarding Xiangqi attacks without checking the available replies both fell short. No opening from either held-out batch was used to select the settings.
* **Compatibility** was checked across all 15 modes with two pairs per matchup. All 120 existing game records matched the earlier calibration replays byte for byte. The two Expert matchups added eight games. The runner checks move legality and decodes each final saved game before counting it.

## Reproduce

Run from the repository root at the historical policy `f28d612`. The archive isolates the two Expert implementations and their opening generator from later tuning. The combined command covers both consecutive batches. For separate timing reports use `--pairs 256` with offsets 4,608 and 4,864 and separate output folders.

```sh
set -eu
work=$(mktemp -d)
git archive f28d612 Games/Board Packages/BoardKit QA/BoardGames/Benchmark |
  tar -x -C "$work"
swift run -c release --package-path "$work/QA/BoardGames/Benchmark" BoardBenchmark \
  --games chess,xiangqi --match expert --skip 4608 --pairs 512 --check --output "$work/expert"
```

The [benchmark guide](README.md) describes the score, confidence interval and timing fields. The historical 60–70% target applied to the score. The automated ordering check requires a lower confidence bound above 50%.
