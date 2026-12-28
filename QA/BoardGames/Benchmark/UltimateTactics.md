# Ultimate tactics and benchmark verification

December 27, 2026 · Swift 6.4.4 · Release on arm64 macOS

We repeated 7,296 games from the [previous evaluation](ReviewFollowup.md) at `6425e10` with the gameplay fixes in `706dd34` and `c42f624` and benchmark changes in `84f4106`. We also played 4,096 more games per revision to check Team Hidden. Each pair uses the same opening or deployment with seats reversed. The score counts each draw as half a win. Changes use unrounded scores and 95% intervals from 5,000 bootstrap samples of whole matched pairs. The repeated games measure changes on known positions. They cannot establish human playing strength.

## Junqi

Ultimate can now infer an engineer when a public railway move is impossible for an ordinary piece. It reconstructs the occupancy before the move using the player's masked history. In the regression position the move from 20 to 27 reveals the engineer. Ultimate captures it from 22. In a separate position the platoon at 54 can never survive an attack at 34. The search now weights a future route by survival and keeps the immediate recapture penalty separate. On the team board a failed attack keeps the cost of the original distance to the flag. Otherwise losing a distant piece could artificially improve the evaluation. The team test covers a platoon on 213 that loses to every possible defender at 214. The tests also check that the earlier recapture at 32 is still recognized.

Each mode used 1,024 pairs at offset 23,520 against Expert. Flip and two-player Open use different searches.

| Mode | Previous | Current | Wins / draws / losses | Change in percentage points, 95% interval |
| --- | ---: | ---: | ---: | ---: |
| Hidden | 76.5% | 78.2% | 1,488 / 228 / 332 | +1.7 [−0.3, +3.6] |
| Team Hidden | 80.1% | 77.8% | 1,592 / 3 / 453 | −2.3 [−4.3, −0.4] |
| Team Open | 79.3% | 76.9% | 1,574 / 3 / 471 | −2.4 [−4.3, −0.4] |

Both team scores fell compared with the prior PR revision. All three modes cleared the 75% target.

### Additional Team Hidden checks

The first fix scored 76.2% on the original Team Hidden set and 73.2% on the second set at offset 27,648. We used these results to investigate attacks that lost a distant piece. We checked alternatives on a subset at offset 23,520 and retained the original distance cost on failed attacks. The third set at offset 30,720 was used only to check the final choice. We verified that the three sets of 1,024 deployments each were disjoint.

| Offset | Previous | Current | Wins / draws / losses | Change in percentage points, 95% interval |
| --- | ---: | ---: | ---: | ---: |
| 27,648 | 79.7% | 78.0% | 1,596 / 3 / 449 | −1.7 [−3.6, +0.2] |
| 30,720 | 80.6% | 77.9% | 1,593 / 5 / 450 | −2.7 [−4.5, −0.9] |

The extra sets show that the final policy stayed above target while giving up points against Expert. Treat all three ranges as used in future evaluations.

## Gomoku

When two overlapping five-cell windows need the same two empty points, filling one leaves just one winning point. The search now counts the pair once. Across all 6,561 line patterns, the number of open-three classifications without a continuation to two distinct wins fell from 101 to zero. In the 15-move regression position White plays 110 instead of 112 at both 30,000 and 240,000 nodes.

Both matches started at offset 16,384. Against Expert, Ultimate scored 91.0% in 64 pairs (115 wins, three draws and ten losses), up from 90.6%. Against [100-node Rapfi](Defense.md), it won 198/256 games (77.3%), up from 195/256. Black won 123/128 and White won 75/128 (58.6%, previously 57.0%). The paired changes were +0.4 percentage points [−1.2, +2.3] and +1.2 [0.0, +2.7] respectively. Neither interval excludes zero.

## Go

When behind after a pass, Ultimate checks whether an immediate legal recapture can take back at least as many stones. In the 9×9 regression position, Black previously took one stone at 9 and lost two to White at 0. Black now captures at 71 and remains ahead after every legal White placement. The legality check includes positional superko.

Placements and passes now supply the last five turns, ladder history and move counts after a scoring review. Marking, accepting and resuming still round-trip through saved games. In 104 matched 9×9 positions, the only difference was marking and unmarking a group before resuming. After a save round trip, Ultimate changed its reply in 15 cases on the previous revision and zero on the corrected revision. Standard tournament games accept the unmarked board, so they do not exercise scoring edits.

All 768 Go games reproduced the previous move histories. Ultimate won 64/64 against Expert on each size at offset 21,400. Against [two-visit KataGo](GoUltimate.md#comparison-design), each column below covers 32 pairs (64 games) at the indicated offset. The last column gives wins as each color across all three sets. White won more often on the larger boards in this sample.

| Board | 16,384 | 20,000 | 26,624 | Total, 95% interval | Black / White out of 96 each |
| --- | ---: | ---: | ---: | ---: | ---: |
| 9×9 | 58 | 64 | 59 | 181/192, 94.3% [91.1, 97.4] | 90 / 91 |
| 13×13 | 60 | 61 | 59 | 180/192, 93.8% [90.1, 96.9] | 87 / 93 |
| 19×19 | 64 | 58 | 57 | 179/192, 93.2% [89.1, 96.9] | 85 / 94 |

## Verification and reproduction

Use the [Release runner](README.md) at `c42f624` with the [external profiles](External.md). For native games, set `--match ultimate` and select `hidden`, `teamHidden`, `teamOpen`, `gomoku`, `go9`, `go13` or `go19`. For external games, set `--level ultimate` and either `--nodes 100` for Rapfi or `--visits 2` for KataGo. Use the offsets and pair counts above. The Gomoku batches used eight native pairs or 16 external pairs. Go batches used four pairs on 9×9 and 13×13 and two pairs on 19×19. Run `external check-go` separately for each size and contiguous 32-pair range.

- One frozen build ran all Go and Gomoku matches, including every external batch. Subsequent gameplay adjustments affected only Junqi. We rebuilt and repeated every affected Junqi match. A further 22 Go and Gomoku games on the rebuilt runner matched the first runner byte for byte. The executable SHA-256 values were `88c1a73c35aec0b20fa49187ff77b13372d63b6829013e294816ac5cb22709aa` and `8f07d7d77b6820f3b99ea5262bd52272239620a5bc4c738cb91e3c197e0a1ada`, respectively. No result combines external batches from different builds.
- A substituted replay with the same win count failed verification. The Go checker also rejected batches from the two different builds. Inspecting one older directory requires `--allow-legacy` and labels the result unverified.
- The [four-level calibration example](AllExpert.md#reproduce) and [Chinese Checkers comparisons](StarSix.md#reproduce) used the pinned historical builds. In 22,528 games, Go 9×9 reproduced 67.5%, 67.5% and 64.1% at successive steps. Six-player Expert reproduced 54.3% → 67.1% and 53.9% → 66.7%. Medium and Hard scored 59.8% and 60.6% on both builds in the second sample.
- All 180 Release package tests passed. The 168 lower-level replays across the seven affected modes matched `6425e10` byte for byte (four pairs per adjacent step through Expert at offset 10).
