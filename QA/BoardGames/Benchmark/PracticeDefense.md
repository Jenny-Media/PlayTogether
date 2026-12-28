# Junqi defense, turn deadlines and the Chess learner

December 27, 2026 · Swift 6.4.4 · Release on arm64 macOS

We compared [the prior build](LastReveal.md) at `60dfd09` with `5e1ceea`. The new build played 18,968 games. We repeated the Junqi and Go matches on the prior build and used its archived Chess learner records. The same seeds, openings and seats were used on both sides. These repeated positions test for changes in behavior. Human difficulty still needs playtesting.

## Junqi

- In Team Hidden, an attack that rules out one headquarters can identify a partner’s flag. Expert and Ultimate now defend that flag using public history while the displayed rank remains hidden. In the restored 32-ply game, seat 3 plays 155→154 to prevent 154→153. None of the 65 replies wins immediately. Both levels also defend in the rotated position and in Team Open.
- In Hidden, Ultimate avoids sacrificing the last mobile unit if the opponent is certain to have a reply and the move limit would not end the game first. After 67 plies of deal 613, all 13 replies to the old 11→16 win immediately. Ultimate now plays 11→5. None of the 17 replies wins immediately. The decision uses the masked view.

Each row covers 1,024 paired deployments, or 2,048 games. Draws count for half a point. Both builds produced the same outcomes in all 16,384 games. Only three Team Hidden replays differed, two at offset 23,520 and one at 30,720. The regression positions above exercise decisions that rarely came up in these matches.

| Mode | Offset | Expert vs Hard | Ultimate vs Expert |
| --- | ---: | ---: | ---: |
| Hidden | 5,120 | 63.5% | — |
| Team Hidden | 6,144 | 73.4% | — |
| Team Open | 6,144 | 72.3% | — |
| Hidden | 23,520 | — | 76.6% |
| Team Hidden | 23,520 | — | 76.7% |
| Team Open | 23,520 | — | 76.2% |
| Team Hidden | 27,648 | — | 77.3% |
| Team Hidden | 30,720 | — | 76.6% |

## Expired searches

The new tests pass an already expired critical budget into the search. A separate macOS harness delayed the worker for 1.05 seconds after starting the one-second critical deadline. With the old build, Hidden, Team Hidden and Team Open Junqi returned no move after deployment seed 13 and an Easy opening move. So did White in 9×9 Go after a center move or a pass. All five now return a legal action. Go falls back to passing. Junqi uses its best evaluated move or the first legal move if time expires before any evaluation. Cancellation still stops the worker.

All 24 Go Ultimate vs Expert control replays matched byte for byte, eight games per size. The controls check normal play. The injected delay models a scheduling interruption and gives no estimate of its frequency on phones.

## Chess beginner benchmark

The [scripted learner](Beginner.md) now credits en passant as a pawn capture. In the simple White game against Easy at seed 41, 11...c5 allows 12.dxc6 en passant. The previous learner played 12.Nh3 and lost. The corrected learner draws. The shipping Chess opponents are unchanged.

| Learner and start | Previous vs Easy | Current vs Easy | Current vs Medium |
| --- | ---: | ---: | ---: |
| Simple, normal | 7.8% | 8.2% | 0.0% |
| Simple, benchmark | 9.2% | 9.2% | 0.0% |
| Mixed, normal | 36.9% | 37.3% | 3.5% |
| Mixed, benchmark | 30.9% | 31.2% | 4.5% |

Each cell uses 128 starts and both colors. The mixed learner uses the current Easy policy on most turns. The [earlier tuning comparison](BeginnerTuning.md) froze an older Easy policy for the learner. Among 2,048 scripted games, 17 normal and 14 benchmark outcomes changed, all against Easy. Learners gained three points in 1,024 games against Easy. All 512 additional steady Easy control records matched.

## Reproduce

Run from the repository root on each revision with a separate output directory. Keep the Go resource bundle beside the executable. The Swift tests include the saved Junqi lines, expiry and cancellation cases, and the Chess capture.

```sh
set -eu
for package in Games/Board/Junqi Games/Board/Go QA/BoardGames/Benchmark
do
  swift test -c release --package-path "$package"
done
bench=QA/BoardGames/Benchmark/.build/release/BoardBenchmark
out=$(mktemp -d)
compare() {
  "$bench" --games "$1" --match "$2" --skip "$3" --pairs 1024 --check --check-target \
    --output "$out/$1-$2-$3"
}
compare hidden expert 5120
for game in teamHidden teamOpen
do
  compare "$game" expert 6144
done
for game in hidden teamHidden teamOpen
do
  compare "$game" ultimate 23520
done
for skip in 27648 30720
do
  compare teamHidden ultimate "$skip"
done
for game in go9 go13 go19
do
  for skip in 12288 12290
  do
    "$bench" --games "$game" --match ultimate --skip "$skip" --pairs 2 --output "$out/$game-$skip"
  done
done
"$bench" beginner --games chess --from-start --pairs 128 --output "$out/normal"
"$bench" beginner --games chess --skip 1400 --pairs 128 --output "$out/openings"
```
