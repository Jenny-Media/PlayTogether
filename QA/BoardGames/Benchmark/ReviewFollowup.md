# Practice AI follow-up

December 27, 2026 · Swift 6.4.4 · Release on arm64 macOS

The gameplay changes are in `806e57e` and benchmark model validation is in `ab59307`. We played 7,680 games with those changes. Each pair reverses seats on the same opening. The score counts a draw as half a win. Intervals on changes resample whole pairs of **differences** 5,000 times. The previous results come from the same starts, including the same Junqi deployments. Each row below lists the zero-based offset and number of pairs for the [Release runner](README.md).

## Xiangqi

Expert now resolves opponent replies using the game history before scoring the next exchange. In the 57-ply reproduction, Black previously checked and lost on Red's evasion by the perpetual check rule. After a save round trip, Expert chose a different move with no winning reply on the next turn. A shorter regression test covers the same rule with Red as the attacker.

| Match | Offset | Pairs | Previous | Current | Win / draw / loss | Change in percentage points, 95% interval |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Expert vs Hard | 5,120 | 128 | 63.1% | 68.4% | 142 / 66 / 48 | +5.3 [+2.7, +8.0] |
| Ultimate vs Expert | 12,288 | 32 | 100% | 100% | 64 / 0 / 0 | 0.0 [0.0, 0.0] |
| Expert vs Fairy-Stockfish | 12,288 | 32 | 40.6% | 50.8% | 31 / 3 / 30 | +10.2 [−8.6, +28.1] |

Expert scored 68.0% as Red and 68.8% as Black against Hard. The external result is inconclusive. Fairy-Stockfish at skill 0.3 and 1,000 nodes can vary between runs. The perfect score against Expert is from a small sample.

## Junqi

A quiet retreat can open a railway through the square the piece just left. Ultimate now evaluates the resulting board for these moves as well as captures. The regression test uses a masked player view in Hidden deal 143. Past public battles identify the commander at 9. Moving from 39 to 44 would give it a clear attack on 44.

Each mode used 1,024 pairs at offset 23,520 against Expert. The previous values are from the [capture correction](UltimateCorrections.md#junqi). All three point estimates exceed 75%. Team Hidden declined by 1.4 percentage points. Only that change had a paired interval excluding zero. The differences use unrounded scores. Flip and two-player Open use separate searches.

| Mode | Previous | Current | Win / draw / loss | Change in percentage points, 95% interval |
| --- | ---: | ---: | ---: | ---: |
| Hidden | 77.5% | 76.5% | 1,505 / 125 / 418 | −0.9 [−2.1, +0.3] |
| Team Hidden | 81.6% | 80.1% | 1,641 / 0 / 407 | −1.4 [−2.5, −0.3] |
| Team Open | 79.2% | 79.3% | 1,624 / 0 / 424 | 0.0 [−1.0, +1.1] |

## Gomoku

Ultimate saves its highest-priority root move before searching deeper. In two 43-ply fork positions, White blocked at 100 or countered at 69 with a winning threat at 71. Both positions passed with limits of 1, 30,000, 60,000, 120,000 and 240,000 nodes.

At full budget all 384 replays matched the previous games move for move. Both runs start at offset 16,384. Against Expert, Ultimate scored 90.6% in 64 pairs (115 wins, two draws and 11 losses). Against [100-node Rapfi](Defense.md), it won 195/256 games, including 73/128 as White (57.0%).

## Go

Ultimate comparisons now require the bundled ten-block native model. The benchmark rejects a missing bundle, an empty bundle, a truncated file and a single-byte change that preserves file size. All 12 trials across native, mixed and external commands exited with code 2 before writing results. Expert and offline reporting still worked without the bundle. App fallback behavior is unchanged.

The [historical Expert instructions](GoExpert.md#reproduction) pin the four-level runner. Both builds passed a one-pair external smoke test per size and the candidate played one pair per size against Hard. The [original Ultimate report](GoUltimate.md#comparison-design) now identifies the prior Expert use of offsets 20,000–20,031.

The Go policy and weights did not change. The two 32-pair runs per size at offsets 16,384 and 20,000 against [two-visit KataGo](External.md) and 32 pairs per size at offset 21,400 against Expert reproduced all 576 [previous replays](UltimateCorrections.md#go).

Before playing the additional KataGo games, we compared the colored four-stone layouts at offsets 26,624–26,655 against the available local archive. It contained 5,984 distinct 9×9 starts, 7,219 on 13×13 and 4,857 on 19×19. None of the 96 new layouts occurred in the archive. The check ignores move order within each color. These offsets are now used on all three sizes. The selected layouts were used only for evaluation.

| Board | Target | Wins | Black / White wins out of 32 each | Win rate, 95% interval |
| --- | ---: | ---: | ---: | ---: |
| 9×9 | 75% | 59/64 | 29 / 30 | 92.2% [85.9, 98.4] |
| 13×13 | 65% | 59/64 | 28 / 31 | 92.2% [85.9, 98.4] |
| 19×19 | 60% | 57/64 | 26 / 31 | 89.1% [79.7, 96.9] |

All three sizes cleared their external win targets. On 19×19, Black trailed White by 15.6 percentage points (95% paired interval for Black minus White, −28.1 to −3.1). Track this in further matches. The optional 15-point native color check compares adjacent levels and is separate from the external win targets.

Use the [same engine profile and commands](GoUltimate.md#reproduce) with `--skip 26624 --pairs 32` for a repeat. We pooled four-pair batches for 9×9 and 13×13 and two-pair batches for 19×19 with `external check-go`. All runs used the same KataGo 1.19.0 Eigen CPU executable, six-block network, fixed symmetry, one thread and two visits. These short matches describe this configuration only. A perfect sample can give an artificially narrow bootstrap interval.

## Controls

All 172 Release tests passed across BoardKit, the six game packages and the benchmark. Following the [lower-level replay procedure](UltimateCorrections.md#reproduce) at offset 10 with four pairs per comparison reproduced 168 records byte for byte. Repeating Medium vs Easy and Hard vs Medium for Xiangqi added another 16 identical records. These controls are separate from the 7,680 games above.

For the [native runner](README.md), set `--games` to the mode, `--match` to the higher level, `--skip` to the offset and `--pairs` to the pair count. For the [external runner](External.md), select just the listed native level with `--level`. The Ultimate Xiangqi and Gomoku native runs used batches of four and eight pairs respectively. Rapfi used sixteen pairs per batch.
