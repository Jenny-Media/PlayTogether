# First difficulty calibration

This historical report used the earlier target. See [four-level calibration](AllExpert.md) for the current 60–75% target and results.

The six standard modes passed both adjacent-level checks on the development set and again on separate openings and deals. The reserved runs across all 15 modes covered 8,064 games. Each of the 30 comparisons had a lower 95% bootstrap bound above 50%. These intervals are per comparison. Some steps remain steep, and individual seats can favor the lower level.

## Standard modes

Each score is the higher level's share of points across 128 starting positions played from both sides. Each row compares 512 games before tuning with 512 after. The initial positions matched exactly across versions. Draws earn half a point.

| Game | Medium vs Easy before | After | Hard vs Medium before | After | Hard as first / second vs Medium |
| --- | ---: | ---: | ---: | ---: | ---: |
| Chess | 100.0% | 67.8% | 95.7% | 61.3% | 68.0% / 54.7% |
| Xiangqi | 92.4% | 63.9% | 72.5% | 72.5% | 74.6% / 70.3% |
| Gomoku | 80.5% | 80.5% | 45.3% | 61.3% | 71.9% / 50.8% |
| Go 9×9 | 96.9% | 75.0% | 36.3% | 66.8% | 39.8% / 93.8% |
| Chinese Checkers, 2 seats | 86.7% | 76.2% | 41.4% | 79.9% | 80.9% / 78.9% |
| Junqi Flip | 54.3% | 59.4% | 55.5% | 62.1% | 61.7% / 62.5% |

The 60–70% range is a tuning target. The regression check tests whether levels are ordered. The change to Chess strengthens Easy and Medium while keeping Hard's three-ply search. A smaller gap can therefore reflect a better opponent at the lower level. These games measure the relationship between levels within each version. They do not estimate human ratings or establish absolute strength gains against a fixed opponent.

## Reserved scores and 95% intervals

All figures below are percentages. The interval resamples pairs of games from the same start together. The skip column counts distinct starts before the first position used. Go and team Junqi used later ranges after extra tuning.

| Mode | Skip | Pairs per matchup | Medium vs Easy | Hard vs Medium |
| --- | ---: | ---: | ---: | ---: |
| chess | 128 | 128 | 67.8 [63.5, 72.1] | 61.3 [55.1, 67.0] |
| xiangqi | 128 | 128 | 63.9 [58.6, 69.1] | 72.5 [67.4, 77.3] |
| gomoku | 128 | 128 | 80.5 [75.8, 84.8] | 61.3 [56.6, 65.8] |
| go9 | 256 | 128 | 75.0 [69.5, 80.1] | 66.8 [62.5, 71.1] |
| go13 | 256 | 64 | 70.3 [62.5, 77.3] | 78.9 [71.9, 85.2] |
| go19 | 256 | 32 | 71.9 [60.9, 82.8] | 62.5 [51.6, 73.4] |
| star2 | 128 | 128 | 76.2 [71.5, 80.9] | 79.9 [75.0, 84.6] |
| star3 | 128 | 128 | 70.5 [66.8, 74.2] | 66.4 [61.9, 70.7] |
| star4 | 128 | 128 | 67.4 [64.6, 70.3] | 57.6 [52.9, 62.1] |
| star6 | 128 | 128 | 59.8 [57.4, 62.5] | 56.6 [53.3, 60.2] |
| flip | 128 | 128 | 59.4 [55.5, 63.3] | 62.1 [57.8, 66.4] |
| hidden | 128 | 128 | 57.8 [52.3, 63.3] | 60.0 [55.7, 64.5] |
| open | 128 | 128 | 83.6 [79.3, 87.9] | 59.4 [53.9, 64.5] |
| teamHidden | 512 | 256 | 63.1 [59.0, 67.2] | 57.2 [53.3, 61.3] |
| teamOpen | 512 | 256 | 63.1 [59.0, 67.2] | 57.2 [53.3, 61.3] |

## Interpreting the results

* Go uses the game's 7.5 komi and automatic acceptance of the current score in self-play. Hard still scored below half as Black on 9×9 and 19×19. The smaller 19×19 sample has wider intervals. A regression test covers an opening that went beyond 2,000 decisions during tuning.
* In Chinese Checkers with extra seats, a third player winning gives half a point to each compared player. Six-seat Hard vs Medium was inconclusive on the first 128 development starts (53.3%, interval 49.6–57.0%). It scored 53.9% [51.3, 56.4] on another 256 starts after skipping 256. The other seats won 301 of those 512 games.
* The team Junqi variants scored identically on the same deals. Their opponents share a policy and the same limits on seeing enemy ranks. Count these as related measurements. Small runs can also be inconclusive in Flip. Its first 64 development deals gave Medium a 53.9% score with a lower bound of 50%.
* Measure human enjoyment, battery use and device latency separately. All timings here come from native release builds on an Apple silicon Mac.

## Reproduction

The benchmark commit `0bd8f68` contains the original opponents from `7e1b1ad` and seeded deal generation. Run the same commands on that commit for the original scores, omitting `--check` and selecting just the standard modes. Use the same Swift toolchain (Apple Swift 6.4.4 for this run) and compare initial layouts across builds. For new evaluation, reserve a fresh range such as `--skip 768`.

```sh
swift build -c release --package-path QA/BoardGames/Benchmark
bench=QA/BoardGames/Benchmark/.build/release/BoardBenchmark
"$bench" --games chess,xiangqi,gomoku,star2,star3,star4,star6,flip,hidden,open --skip 128 --pairs 128 --check
"$bench" --games go9 --skip 256 --pairs 128 --check
"$bench" --games go13 --skip 256 --pairs 64 --check
"$bench" --games go19 --skip 256 --pairs 32 --check
"$bench" --games teamHidden,teamOpen --skip 512 --pairs 256 --check
```

See the [benchmark guide](README.md) for output files, exit codes and sampling details.
