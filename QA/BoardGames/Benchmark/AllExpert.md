# Four-level practice benchmark

The [Go Expert follow-up](GoExpert.md) supersedes the Go Expert results below.

All six games use the same offline Swift policies in practice and in this benchmark. Each game offers Easy, Medium, Hard and Expert. The target for every adjacent step is 60–75% of available points for the higher level, including both endpoints.

The [six-player follow-up](StarSix.md) supersedes the Expert result for that mode. The original comparison below remains the baseline.

## Paired results

Across 69,120 games and 7,411,924 decisions, **43 of 45** scores met the target. **All 45** had a paired 95% lower bound above 50%. All six standard modes are listed first. Bold scores fall outside the target. Each opening or deal was played once from each side, with the same starting state across the three matchups. A win scores one point and a draw scores half.

| Mode | Skip | Pairs per step | Medium vs Easy (%) | Hard vs Medium (%) | Expert vs Hard (%) |
| --- | ---: | ---: | ---: | ---: | ---: |
| chess | 5120 | 128 | 63.1 | 67.4 | 66.6 |
| xiangqi | 5120 | 128 | 61.1 | 71.3 | 63.1 |
| gomoku | 5120 | 512 | 64.0 | 60.3 | 61.3 |
| go9 | 5120 | 512 | 67.5 | 67.5 | 64.1 |
| star2 | 5120 | 512 | 65.7 | 67.9 | 72.9 |
| flip | 7168 | 2048 | 61.4 | 61.2 | 61.7 |
| go13 | 10240 | 1024 | 70.6 | **76.1** | 66.3 |
| go19 | 10240 | 512 | 72.5 | 72.6 | 73.6 |
| star3 | 5120 | 512 | 71.2 | 65.5 | 66.4 |
| star4 | 5120 | 512 | 66.1 | 63.4 | 66.7 |
| star6 | 7168 | 1024 | 60.9 | 60.2 | **54.3** |
| hidden | 5120 | 1024 | 62.1 | 61.6 | 61.3 |
| open | 5120 | 1024 | 60.3 | 61.1 | 63.1 |
| teamHidden | 6144 | 1024 | 63.9 | 65.3 | 71.3 |
| teamOpen | 6144 | 1024 | 63.9 | 65.3 | 70.0 |

Two comparisons fell outside the band. Their paired 95% intervals show the uncertainty in each estimate.

* On 13×13 Go, Hard scored 76.1% (74.2–77.9%).
* In six-player Chinese Checkers, Expert scored 54.3% (52.7–56.0%).

The first 512 13×13 Go openings at offset 10,240 put Hard at 76.1% against Medium. A further 512 at offset 10,752 with the same code gave 76.2%. The table combines both batches.

In six-player Chinese Checkers, seat zero swaps levels with a rotating challenger. The other four players stay at Medium. Expert won 709 races, Hard won 531, other seats won 807 and one race ended in a draw. A win by another seat or a draw splits the points. Among wins by either compared player, Expert took 57.2%. The full-race score remains the acceptance metric. Junqi team seats share one level and outcome. Team modes use related deals and should not be treated as independent evidence.

## Go color checks

The higher level played both Black and White. All nine differences were within the 15-point limit. The gap is Black minus White in percentage points. The interval resamples whole openings. Scoring, 7.5 komi, legality and pass rules are the same at every difficulty.

| Mode | Higher level | Black (%) | White (%) | Gap (pp) | 95% interval (pp) |
| --- | --- | ---: | ---: | ---: | --- |
| go9 | Medium | 64.8 | 70.1 | -5.3 | -11.3 to 0.6 |
| go9 | Hard | 68.6 | 66.4 | +2.1 | -3.7 to 8.0 |
| go9 | Expert | 59.8 | 68.4 | -8.6 | -14.8 to -2.7 |
| go13 | Medium | 74.5 | 66.7 | +7.8 | 3.9 to 11.7 |
| go13 | Hard | 82.1 | 70.1 | +12.0 | 8.5 to 15.6 |
| go13 | Expert | 62.2 | 70.4 | -8.2 | -12.3 to -4.1 |
| go19 | Medium | 75.0 | 69.9 | +5.1 | -0.4 to 10.5 |
| go19 | Hard | 70.3 | 74.8 | -4.5 | -10.0 to 1.0 |
| go19 | Expert | 73.6 | 73.6 | +0.0 | -5.5 to 5.5 |

A separate self-play check used identical levels on both sides of the same openings. The table shows Black's win percentage across 8,192 additional games, excluded from the progression results. Color bias remains within individual levels. Black won only 19.1% of Easy games on 9×9, while it won 61.3% of Expert games on 19×19.

| Mode | Easy (%) | Medium (%) | Hard (%) | Expert (%) |
| --- | ---: | ---: | ---: | ---: |
| go9 | 19.1 | 40.2 | 52.7 | 32.6 |
| go13 | 39.7 | 39.9 | 43.4 | 47.3 |
| go19 | 46.1 | 61.1 | 34.0 | 61.3 |

## Method and limitations

* Apple Swift 6.4.4 in release mode on an arm64 Mac, December 27, 2026. Every counted game completed with legal moves and a successful final save round trip. The first two pairs of every matchup were rerun on the final release binary. All 180 replay records matched byte for byte. For each comparison, the runner resampled whole pairs 5,000 times. The intervals are per comparison.
* The offsets identify the verification batch for each mode. Earlier samples informed tuning. For example, the first six-seat version scored 58.3% at Hard and 55.0% at Expert. Giving Hard more weight on its next jump improved the middle step. Forecasting opponents and adding endgame search failed to improve Expert reliably. The first large-board Go checks exposed a color gap, so the final run used new layouts after adjusting contact priorities and expansion.
* Scores near either boundary can cross it in another sample. These are relative bot strengths on generated openings and deals. They do not establish human skill ratings, equal difficulty across different games or physical-device performance.

## Reproduce

Run from the repository root with the four-level runner and policies at `7afcccb`. The current runner also plays Ultimate and includes later changes to the other policies. This example runs exactly the three historical matchups for 9×9 Go in a temporary directory.

```sh
set -eu
work=$(mktemp -d)
git archive 7afcccb Games/Board Packages/BoardKit QA/BoardGames/Benchmark |
  tar -x -C "$work"
swift run -c release --package-path "$work/QA/BoardGames/Benchmark" BoardBenchmark \
  --games go9 --skip 5120 --pairs 512 --check --check-target --max-go-gap 15
```

For other rows, substitute the listed mode, skip and pair count. Omit `--max-go-gap` for modes other than Go. Expect a nonzero target check for the two historical exceptions. Some batches were split at consecutive offsets for runtime. Pool the underlying pairs before computing confidence bounds or checking the target. The [benchmark guide](README.md) describes flags, replay logs and fresh ranges.
