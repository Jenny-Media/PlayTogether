# Junqi flags and draws, Go scoring and benchmark verification

December 27, 2026 · Release · Swift 6.4.4 · arm64 macOS

We compared `2bc7f64` with the gameplay at `8ff7846` and the benchmark at `a0146e8`. We ran 36,032 games on the candidate. We repeated 25,792 on the previous build and used its [archived results](UltimateTactics.md) for the other 10,240. We checked the initial position, seed and seats of every pair. Each win earns one point and each draw half a point. Intervals are 95% bootstrap estimates from 5,000 resamples of whole pairs. Each change uses the difference on matched pairs before rounding. These are repeated positions. They measure changes against the given opponents and cannot establish a human rating.

## Junqi

Expert and Ultimate now keep each rival army's possible flag locations separate. Only the player's view and public actions count. After a commander falls, Ultimate rules out a second flag and the fallen commander in the same army. A headquarters attacked without ending the game cannot hold a flag. Expert and Ultimate take a legal, certain flag capture immediately.

- In Team Hidden and Team Open, the flag at 135 is public and the other army's remaining headquarters is 153. After a save round trip both levels now win with 170→153. On a separate Team Hidden save from deal 1,027 they win with 120→119 at ply 69, or 168→169 with the board rotated.
- A scan of the same 6,144 previous Hidden, Team Hidden and Team Open games found zero attacks where the masked rank options still allowed a duplicate flag, down from 111. This counts erroneous assumptions in the original decisions. A piece can still attack the other headquarters for a different reason.
- In two-player Open and Flip, Ultimate stops its search at the game's move limit. Capturing a flag or leaving an opponent unable to move still wins before the draw. In the Flip regression at ply 238, Ultimate defends with 10→5. All 50 replies draw. The earlier move lost immediately.

| Higher level vs previous level | Offset | Before | Now (95% interval) | Wins / draws / losses | Change in points (95% interval) |
| --- | ---: | ---: | ---: | ---: | ---: |
| Hidden Expert | 5,120 | 61.3% | 63.5% [61.6, 65.6] | 1,298 / 7 / 743 | +2.2 [1.3, 3.2] |
| Team Hidden Expert | 6,144 | 71.3% | 73.4% [71.6, 75.3] | 1,504 / 0 / 544 | +2.1 [0.0, 4.1] |
| Team Open Expert | 6,144 | 70.0% | 72.3% [70.5, 74.2] | 1,480 / 0 / 568 | +2.3 [0.2, 4.3] |
| Hidden Ultimate | 23,520 | 78.2% | 76.6% [74.9, 78.1] | 1,451 / 234 / 363 | −1.7 [−2.7, −0.6] |
| Team Hidden Ultimate | 23,520 | 77.8% | 76.7% [74.8, 78.5] | 1,570 / 1 / 477 | −1.1 [−2.9, 0.6] |
| Team Hidden Ultimate | 27,648 | 78.0% | 77.3% [75.6, 79.0] | 1,583 / 1 / 464 | −0.7 [−2.4, 1.0] |
| Team Hidden Ultimate | 30,720 | 77.9% | 76.6% [74.8, 78.3] | 1,569 / 1 / 478 | −1.3 [−3.1, 0.5] |
| Team Open Ultimate | 23,520 | 76.9% | 76.2% [74.4, 78.0] | 1,561 / 0 / 487 | −0.7 [−2.5, 1.1] |
| Open Ultimate | 23,520 | 82.8% | 82.8% [77.6, 87.5] | 159 / 0 / 33 | 0.0 [0.0, 0.0] |
| Flip Ultimate | 23,520 | 62.2% | 62.2% [60.4, 63.9] | 1,259 / 28 / 761 | 0.0 [−0.1, 0.0] |
| Flip Ultimate | 32,000 | 61.7% | 61.7% [59.7, 63.6] | 1,249 / 29 / 770 | 0.0 [−0.1, 0.1] |

Expert scored higher against Hard in all three affected modes. Ultimate's lead over Expert narrowed in each of those comparisons. Both sides changed, so these results cannot isolate the change in Ultimate's absolute strength. All five estimates cleared 75%, although four intervals include values below 75%. All 192 Open replay records matched. Flip changed 61 of 4,096 replays and remains below the Ultimate target.

## Go

Practice now uses placements and passes to decide when to change strategy at every difficulty. The game retains scoring edits and resumption in the save. We compared identical restored positions after resuming with and without marking the same group twice. In deliberately selected positions near phase changes, different replies fell from 86/500 to 0/500 for Easy White on 13×13, 2/500 to 0/500 for Hard Black on 13×13 and 10/80 to 0/80 for Medium Black on 19×19. These trials do not measure everyday frequency. In the separate 13×13 Easy game both paths now play 62 and White wins by 2½ points.

All 15,360 ordinary Go replays matched byte for byte. These games finish without editing the score. Each entry uses the specified number of pairs for that matchup.

| Size | Offset | Pairs | Medium vs Easy | Hard vs Medium | Expert vs Hard |
| --- | ---: | ---: | ---: | ---: | ---: |
| 9×9 | 5,120 | 512 | 61.0% | 67.5% | 71.7% |
| 13×13 | 10,240 | 1,024 | 63.6% | 76.1% | 69.6% |
| 19×19 | 10,240 | 512 | 72.5% | 72.6% | 68.8% |
| 9×9 | 3,200 | 1,024 | 61.3% | — | — |
| 13×13 | 3,200 | 512 | 64.2% | — | — |

The known 13×13 Hard score remains above the 60–75% range. The widest Black/White gap in the combined rows was 12.0 percentage points in that matchup.

## Verification

- Both external reporting commands reject malformed engine hashes, including a group of eight batches with identical empty hashes. All nine archived [two-visit KataGo](External.md) sets (576 games) and the 256 archived Rapfi games passed replay verification. We also replayed one opening in both colors at offset 20,000 against KataGo on each size. All six new games matched the archived records byte for byte.
- We rebuilt the pinned [Expert](Expert.md#reproduce) and [defense](Defense.md#reproduce) policies. The 1,024 games per Expert matchup reproduced 67.0% in Chess and 65.3% in Xiangqi. At offset 32,000 Flip reproduced 55.2% and 61.7% against Expert. At offset 16,384 Gomoku reproduced 68.9% and 76.2% against Rapfi. The [historical Go comparison](GoUltimate.md#reproduce) at `7d624c9` reproduced 59/64 and 62/64 against KataGo on 13×13. The same historical verifier confirmed the six archived `4e95db5` results.

## Reproduce

Run from the repository root. This extracts each snapshot into its own temporary directory. The comparison checks progression for each combined row. Adding `--check-target` separately should flag the two Flip rows and Go 13×13 Hard. The original runs split Flip into batches of 256 pairs, Open into 48 and Go 19×19 into 128. Pool the pairs before checking a target.

```sh
set -eu
work=$(mktemp -d)
for revision in 2bc7f64 a0146e8
do
  src="$work/$revision"
  mkdir "$src"
  git archive "$revision" Games/Board Packages/BoardKit QA/BoardGames/Benchmark |
    tar -x -C "$src"
  package="$src/QA/BoardGames/Benchmark"
  swift build -c release --package-path "$package"
  bench="$package/.build/release/BoardBenchmark"
  run_match() {
    "$bench" --games "$1" --match "$2" --skip "$3" --pairs "$4" --check \
      --output "$src/$1-$2-$3"
  }
  run_match hidden expert 5120 1024
  run_match teamHidden,teamOpen expert 6144 1024
  run_match hidden,teamHidden,teamOpen,flip ultimate 23520 1024
  run_match teamHidden ultimate 27648 1024
  run_match teamHidden ultimate 30720 1024
  run_match open ultimate 23520 96
  run_match flip ultimate 32000 1024
  for level in medium hard expert
  do
    run_match go9 "$level" 5120 512
    run_match go13 "$level" 10240 1024
    run_match go19 "$level" 10240 512
  done
  run_match go9 medium 3200 1024
  run_match go13 medium 3200 512
done
```
