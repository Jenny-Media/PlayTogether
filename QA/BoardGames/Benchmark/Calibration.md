# Go color balance and second difficulty calibration

This historical report used the earlier target. See [four-level calibration](AllExpert.md) for the current 60–75% target and results.

All 12 adjacent-level scores for the six standard modes fell between 60% and 70%. That is up from 6 of 12. Across all 15 modes, 23 of 30 scores met the target, up from 11. All 30 passed the progression check.

The mean distance outside the target fell from 2.80 to 0.29 percentage points, counting in-range scores as zero. Six of the seven remaining misses are within 1.1 points. The largest remaining gap is six-player Chinese Checkers, where Hard scored 53.5% against Medium.

## Matched openings

The baseline is `4893742`. Each percentage is the higher level's share of points before → after the changes. Each opening was played with the levels in both seats. A win earns one point and a draw earns half. In multiplayer Chinese Checkers a third-party win also splits the points. The first six rows are the standard modes.

| Mode | Skip | Pairs per matchup | Medium vs Easy (%) | Hard vs Medium (%) |
| --- | ---: | ---: | ---: | ---: |
| chess | 1536 | 160 | 64.2 → 64.2 | 58.6 → 62.5 |
| xiangqi | 1024 | 128 | 63.3 → 63.3 | 67.8 → 67.8 |
| gomoku | 1024 | 256 | 75.0 → 66.7 | 60.7 → 60.7 |
| go9 | 1536 | 256 | 80.3 → 67.2 | 68.4 → 69.3 |
| star2 | 1024 | 256 | 71.2 → 64.1 | 79.6 → 68.0 |
| flip | 2048 | 512 | 57.2 → 60.1 | 64.2 → 60.5 |
| go13 | 1536 | 128 | 75.4 → 64.1 | 81.6 → 70.3 |
| go19 | 2176 | 80 | 61.9 → 64.4 | 65.0 → 61.3 |
| star3 | 1024 | 256 | 71.1 → 71.1 | 70.2 → 70.2 |
| star4 | 1024 | 256 | 65.7 → 65.7 | 58.2 → 64.3 |
| star6 | 1024 | 256 | 59.8 → 59.8 | 51.2 → 53.5 |
| hidden | 2048 | 512 | 57.6 → 61.5 | 57.1 → 60.0 |
| open | 1536 | 512 | 87.8 → 61.3 | 59.6 → 60.4 |
| teamHidden | 1536 | 512 | 63.1 → 63.1 | 59.5 → 59.8 |
| teamOpen | 1536 | 512 | 63.1 → 63.1 | 59.5 → 59.8 |

The primary run contains 18,368 games per build. Each baseline game matched the tuned game’s opening, seat assignment and matchup. All 30 tuned comparisons cleared a paired 95% lower bound of 50%. The 60–70% band is a target for the point estimate, with no requirement that its entire confidence interval fit inside. Confidence intervals are per comparison. These synthetic opponents cannot establish human difficulty or a player's rating.

## Go by color

Each higher level played both colors on every opening. The gap is Black's score minus White's score in percentage points, with a paired 95% bootstrap interval. Negative values favor White. I used a 15-point maximum absolute gap as an additional check for this run. The game keeps the same area scoring, 7.5 komi, pass rules and legal moves at every level. The 80 openings for 19×19 in the main table were used in tuning. See the independent 128-opening check below.

| Board | Higher level | Before Black / White (%) | After Black / White (%) | After gap [95% interval] |
| --- | --- | ---: | ---: | ---: |
| go9 | Medium | 69.9 / 90.6 | 61.7 / 72.7 | -10.9 [-19.1, -2.7] |
| go9 | Hard | 43.4 / 93.4 | 68.4 / 70.3 | -2.0 [-10.2, 5.9] |
| go13 | Medium | 74.2 / 76.6 | 64.1 / 64.1 | 0.0 [-12.5, 11.7] |
| go13 | Hard | 71.9 / 91.4 | 69.5 / 71.1 | -1.6 [-11.7, 8.6] |
| go19 | Medium | 57.5 / 66.2 | 58.8 / 70.0 | -11.2 [-25.0, 2.5] |
| go19 | Hard | 52.5 / 77.5 | 68.8 / 53.8 | 15.0 [-2.5, 31.2] |

All six primary comparisons passed the 15-point check. Hard on 19×19 landed exactly at the limit, with 55 wins as Black and 43 as White across 80 pairs. Only the 9×9 Medium interval excludes zero. The Medium gap on 19×19 widened by 2.5 points. Small gaps on the other boards do not establish exact parity.

### Independent 19×19 Hard check

The final strategy gives Black on Hard four extra points per adjacent enemy stone when ranking moves. Medium restores normal connection priority after 241 actions. The more aggressive candidate scored 69.5% on 128 openings at `--skip 2432`, but Hard scored 25 points higher as Black. We rejected that version.

On 128 new openings at `--skip 2560`, the baseline scored 53.1% as Black and 77.3% as White, a 24.2-point advantage for White. On those exact openings the final Hard scored 60.9% as Black and 58.6% as White. Its 2.3-point gap had a 95% interval from −8.6 to +13.3 points. Hard scored 59.8% overall, just below the target, with a 95% interval of 53.5–66.0%. The progression and color checks both passed on the full sample. The four consecutive 32-opening batches scored 62.5%, 48.4%, 67.2% and 60.9%. Short runs are noisy.

Across both sets of 19×19 Hard openings, the gap changed from 24.5 points favoring White to 7.2 points favoring Black. Hard scored 60.3% overall across these 416 games. These pooled figures include the 80 openings used in tuning.

### Additional checks

* Another 256 openings on 9×9 (`--skip 1792`) brought the total to 512. Across those openings Hard scored 69.5% as Black and 68.2% as White. Medium scored 60.2% and 69.3%. Some White advantage remains at Medium.
* Two earlier batches of 80 openings on 19×19 (`--skip 1536` and `1616`) still favored Hard as White by 20.6 points after the first change. Penalizing quiet connections for Black throughout play reversed the bias. On 80 different openings (`--skip 2048`), Hard scored 72.5% as Black and 42.5% as White. Restoring normal connection priority after 181 actions narrowed the gap to 5 points on those same 80 openings. However, White led by 21.6 points on the next 208 openings (80 at `--skip 2176` and 128 at `--skip 2304`).
* In the earlier 19×19 run with `--skip 1536`, the baseline exceeded the 2,000-decision limit at seed 1623 with Medium as Black. That failure reproduced in isolation. The updated bots finished both games in 408 and 341 actions including opening and scoring. A regression test replays that layout alongside seeds 2, 13 and 17.
* The 3,072-game default run passed both checks. Flip Hard scored 58.4% in that smaller sample. Scores close to either edge of the target can cross it on a different sample.

## Gameplay changes

* Go accounts for Black's need to overcome komi in its choices of contact and connection. Both colors avoid repeated unsupported invasions in long endgames. The benchmark still rejects games that reach 2,000 decisions.
* Chess Hard discounts captures that expose the queen at the edge of its search. Gomoku Easy recognizes straight fours. Xiangqi's policy was already in range and stayed unchanged.
* Chinese Checkers favors keeping the formation together and varies route priorities with seat count. Easy can chain three jumps in duels. In the six-seat Hard comparison, the other four players won 298 of 512 games. The scoring convention draws this comparison toward 50%.
* Junqi weighs exposed pieces in Flip, known exchanges in Open and possible mines and threats to the rear rows in Hidden. Each bot still receives only its player's projection. Team results on the same deals are correlated.

## Reproduce the main run

Use Apple Swift 6.4.4 in release mode at `12d7274` for this calibration or `4893742` for the baseline. The table lists each mode's skip and pair count. The commands save each batch in a new directory. The older commit accepts the same sampling flags, without `--max-go-gap`. Time per decision varies with host load and is not a device measurement.

```sh
swift build -c release --package-path QA/BoardGames/Benchmark
bench=QA/BoardGames/Benchmark/.build/release/BoardBenchmark
run=$(mktemp -d) || exit 1
echo "$run"
"$bench" --games chess --output "$run/chess" --skip 1536 --pairs 160 --check
"$bench" --games xiangqi --output "$run/xiangqi" --skip 1024 --pairs 128 --check
"$bench" --games gomoku,star2,star3,star4,star6 --output "$run/races-and-gomoku" --skip 1024 --pairs 256 --check
"$bench" --games go9 --output "$run/go9" --skip 1536 --pairs 256 --check --max-go-gap 15
"$bench" --games go13 --output "$run/go13" --skip 1536 --pairs 128 --check --max-go-gap 15
"$bench" --games go19 --output "$run/go19" --skip 2176 --pairs 80 --check --max-go-gap 15
"$bench" --games flip,hidden --output "$run/flip-and-hidden" --skip 2048 --pairs 512 --check
"$bench" --games open,teamHidden,teamOpen --output "$run/open-and-teams" --skip 1536 --pairs 512 --check
```

Reproduce the independent 19×19 Hard check with the following command. The recorded run used four consecutive batches of 32 and resampled all 128 opening pairs together.

```sh
"$bench" --games go19 --match hard --output "$run/go19-confirm" --skip 2560 --pairs 128 --check --max-go-gap 15
```

Use `--skip 2688` or later for a future independent evaluation. See the [benchmark guide](README.md) for the sampling and scoring methods.
