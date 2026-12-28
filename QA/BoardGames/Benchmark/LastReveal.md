# Junqi’s last reveal and external engine names

December 27, 2026 · Swift 6.4.4 · Release on arm64 macOS

We compared `9c34cfa` with [the previous PR revision](EndgameReview.md) at `b10232a`. These are repeat runs on the same openings. They measure the effect of a rules correction and check that real engine reports still load.

## Junqi Ultimate

The last covered piece in Flip is determined by the public list of revealed ranks. Ultimate now places that piece on the simulated board whenever it considers the last flip. It checks whether a player has legal moves before it stops evaluating a position. Earlier uncertain reveals still use the public rank counts.

- With one mine covered after 71 plies, flipping 16 wins immediately by immobilizing the opponent. Before the change, Ultimate traded 0→1 and gave the opponent a single winning reply. The regression test builds the legal position and restores both the game and the player’s view.
- At seed 13,720, use Expert’s moves for seat 0 and Easy’s moves for seat 1. Restore the game after 93 plies and switch seat 1 to Ultimate. The old move revealed an opposing platoon at 59 and lost to 59→58. Ultimate now plays 53→54. None of the 40 replies wins immediately. Against the same Expert opponent, Ultimate won on ply 98.
- Both decisions held under the nominal and critical node limits in a macOS test harness. A separate check of all legal continuations from 116 positions in the last two plies found no missed wins or draws under either limit. Only the checker had the full deal.

Each opening was played from both seats. A draw earns half a point. The 95% intervals resample complete pairs 5,000 times.

| Ultimate vs Expert | Offset | Games | Previous | Current (95% interval) | Wins / draws / losses | Identical replays |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Flip | 23,520 | 2,048 | 62.2% | 62.2% [60.4, 64.0] | 1,260 / 29 / 759 | 2,040 |
| Flip | 32,000 | 2,048 | 61.7% | 61.7% [59.7, 63.6] | 1,249 / 29 / 770 | 2,041 |
| Open | 23,520 | 192 | 82.8% | 82.8% [77.6, 87.5] | 159 / 0 / 33 | 192 |

In Flip two losses and three draws became wins. Two wins and a draw became losses. None of those three new losses allowed a winning reply immediately after the first changed decision. The net gain was one point in 4,096 games. Flip remains below 75%. All 96 control replays through Expert matched byte for byte at offset 10 across Chess, Xiangqi, Flip and Open.

## External reports

The live adapter and report reader check the same protocol names. The reader rejected eight mismatched copies before writing any CSV, covering each of the four engines with current and legacy metadata. Valid controls kept 24 fields per row. It rechecked all 1,024 archived games from the earlier comparisons (192 Chess and Xiangqi, 576 Go and 256 Gomoku), plus 416 older games in single-folder legacy reports.

We ran the [limited reference engines](External.md) separately from the app. The Chess and Xiangqi runs used 32 pairs each at offset 12,288, one thread and 1,000 nodes. Reduced UCI skill can vary between runs. The shorter Rapfi and KataGo checks used offset 16,384 to exercise loading, playing and reporting on real opponents. Their samples are too small to judge playing strength.

| Game | Opponent | Setting | Games | Wins / draws / losses |
| --- | --- | --- | ---: | ---: |
| Chess | Fairy-Stockfish | Skill 0.5 | 64 | 63 / 0 / 1 |
| Xiangqi | Fairy-Stockfish | Skill 0.3 | 64 | 64 / 0 / 0 |
| Chess | Stockfish 19 | Skill 0 | 64 | 61 / 0 / 3 |
| Gomoku | Rapfi | 100 nodes | 32 | 23 / 0 / 9 |
| Go 9×9 | KataGo | 2 visits | 8 | 8 / 0 / 0 |
| Go 13×13 | KataGo | 2 visits | 8 | 8 / 0 / 0 |
| Go 19×19 | KataGo | 2 visits | 4 | 4 / 0 / 0 |

All 52 Rapfi and KataGo replays matched their earlier records byte for byte.

## Reproduce

Use the [previous benchmark instructions](EndgameReview.md#reproduce) with revisions `b10232a` and `9c34cfa`. Omit the native Chess and Xiangqi Ultimate runs. The recorded runs used contiguous batches of 128 pairs for Flip, 48 for Open and four for the UCI engines. Use the entire range for each confidence interval.

Run the following with the newer executable and the [reference binaries and Go network](External.md#tested-builds). Use a new output folder for each invocation.

```sh
set -eu
out=$(mktemp -d)
"$bench" external --game gomoku --engine rapfi --binary "$rapfi" --nodes 100 \
  --level ultimate --skip 16384 --pairs 16 --output "$out/gomoku"
for size in 9 13 19
do
  pairs=4
  if [ "$size" = 19 ]; then pairs=2; fi
  "$bench" external --game "go$size" --engine katago --binary "$katago" \
    --network "$go_net" --visits 2 --level ultimate --skip 16384 \
    --pairs "$pairs" --output "$out/go$size"
done
"$bench" external report "$out"/*/
```
