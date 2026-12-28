# Six-player Chinese Checkers

Expert now evaluates the five leading routes by playing each one on a copy of the game, predicting the intervening moves at Medium and scoring the best reply. A short move now can leave a longer route open next turn. The regression test for opening seed 7180 checks a jump that becomes possible after the fifth opponent moves.

## Expert vs Hard

The original [four-level run](AllExpert.md) at `7afcccb` used 1,024 opening pairs. The second sample used 1,280 previously unused pairs, evenly rotating the challenger through the five other seats. The same positions, seat assignments and scoring were used before and after. A draw or win by one of the four other players splits the point. Those players stayed at Medium.

| Sample | Skip | Pairs | Previous | Updated | Updated 95% interval | First / second |
| --- | ---: | ---: | ---: | ---: | --- | --- |
| Original | 7168 | 1024 | 54.3% | 67.1% | 65.5–68.8% | 68.8% / 65.5% |
| Fresh | 12544 | 1280 | 53.9% | 66.7% | 65.2–68.2% | 68.7% / 64.6% |

In the fresh sample Expert won 1,351 games and Hard won 497. Other seats won 709 and three ended in draws. Expert's 66.7% point score meets the 60–75% target. This is a 12.8 percentage point increase on the same fresh openings. The intervals use 5,000 bootstrap samples of whole opening pairs. On the development Mac, the highest per-batch p95 for Expert rose from 0.30 ms to 1.66 ms. These timings are for release builds on the host and can vary with other workloads.

## Controls

* Medium scored 59.8% against Easy on the fresh sample, just below the target. Hard scored 60.6% against Medium. Both sets of replays matched the previous version byte for byte across all 5,120 games. The earlier sample scored 60.9% and 60.2%, respectively.
* In a separate sensitivity test, the four other players all played Easy or all played Hard on the first 256 fresh pairs. Expert scored 61.3% and 59.8% respectively against the designated Hard opponent. The forecast always assumes Medium replies and can misjudge actual moves.
* The two-, three- and four-player modes produced identical replay records across all three comparisons on 64 paired starts per mode, 1,152 games in total. No other game changed.

## Reproduce

Run from the repository root. Extract the baseline at `7afcccb` and the updated four-level policy at `608ad89` into separate temporary directories. Running the current five-level code adds Ultimate to the second comparison. The original Expert missed the target, so check the 60–75% band only for the updated policy on the first set. The second set checks ordering at all three steps.

```sh
set -eu
work=$(mktemp -d)
for revision in 7afcccb 608ad89; do
  mkdir "$work/$revision"
  git archive "$revision" Games/Board Packages/BoardKit QA/BoardGames/Benchmark |
    tar -x -C "$work/$revision"
  package="$work/$revision/QA/BoardGames/Benchmark"
  swift build -c release --package-path "$package"
  bench="$package/.build/release/BoardBenchmark"
  set -- --games star6 --match expert --skip 7168 --pairs 1024 --check
  if [ "$revision" = 608ad89 ]; then set -- "$@" --check-target; fi
  "$bench" "$@"
  "$bench" --games star6 --skip 12544 --pairs 1280 --check
done
```

The measurements pooled eight consecutive batches of 128 pairs for the original set and eight of 160 for the fresh set. Opening indices and challenger rotation continue across batches. The sensitivity test used a temporary copy of the runner with just the four other seat levels changed.
