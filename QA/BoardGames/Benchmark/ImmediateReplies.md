# Defending the next move in Xiangqi and Junqi

December 27, 2026 · Swift 6.4.4 · Release on arm64 macOS

We repeated the affected [earlier comparisons](PracticeDefense.md) with the previous executable from `5e1ceea` and the new one from `9e8b1c6`. Only benchmark documentation changed between `5e1ceea` and the preceding PR head `83b7fc7`. The new build includes main through `083176f`. These are regression checks on reused positions.

## Xiangqi Ultimate

The shared Chess and Xiangqi search still looks for a win on the current turn first. It now checks the opponent’s legal replies to find a fallback before extending captures. It also checks a replacement from the first completed search depth, where a quiet mating reply might otherwise go unnoticed. Both checks use the existing node and time limits.

We replayed the first 90 moves in [the Xiangqi regression test](../../../Games/Board/Xiangqi/Tests/XiangqiCoreTests/XiangqiGameTests.swift) and tried all 45 legal Red moves. In every position Black could prevent an immediate loss. Counts below show how often Black allowed Red to win on the very next move.

| Simulated limit | Nodes | Previous | New |
| --- | ---: | ---: | ---: |
| Critical | 5,000 | 11 / 45 | 0 / 45 |
| Serious | 10,000 | 7 / 45 | 0 / 45 |
| Low Power | 20,000 | 0 / 45 | 0 / 45 |
| Normal | 40,000 | 0 / 45 | 0 / 45 |

For the three saved continuations `3101`, `3121` and `3130`, we also exercised the public computer move function with simulated power and thermal inputs. Each four-digit move gives the source row and column followed by the destination row and column, starting from zero. Black now plays `6393` under both heat limits and `5464` otherwise. The original 97-move line still ends in an immediate win for Black. A deadline can still expire before a defense has been fully checked. These related positions do not measure error rates or heat on a phone.

## Junqi Expert

In two-player Hidden and Open, a guaranteed capture or trade against the sole flag attacker now takes priority over positional bonuses. A certain winning flag capture still comes first. Hidden uses the player’s masked view and public history. For example, surviving a mine identifies an engineer.

- Expert stopped the immediate loss in all 11 restored positions. In Hidden deal 22 it chose 32→6, leaving no immediate wins in 27 replies. In deal 594 it chose 28→8, with none in 21 replies. The [permanent test](../../../Games/Board/Junqi/Tests/JunqiCoreTests/TestJunqiGame.swift) replays deal 150 in Hidden and Open. After 32→6 none of the 37 legal replies wins in either mode.
- We played 4,096 deals in each duel mode on both builds with Expert in seat 1. Seat 0 cycled through Medium, Easy, Expert and Hard using seed modulo four for seeds 1 through 4,096. The detector counted a missed defense only when one identifiable mobile attacker could take the flag, the chosen move allowed that reply without trying a possible flag, and another move could remove the attacker against every possible rank and leave no immediate winning reply. Changes in play can change game length.

| Mode | Earlier misses / Expert turns | New misses / Expert turns |
| --- | ---: | ---: |
| Hidden | 4 / 160,294 | 0 / 160,350 |
| Open | 9 / 78,092 | 0 / 78,153 |

## Paired matches

We checked initial states, seeds and seat assignments across both builds. The higher level played both sides of each opening. A draw earns half a point. The 95% intervals resample whole pairs 5,000 times. A perfect score over 32 pairs gives little information about other openings.

| Higher level vs lower level | Offset | Games | Previous | New (95% interval) | Wins / draws / losses | Identical replays |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Chess Ultimate vs Expert | 12,288 | 64 | 100% | 100% [100, 100] | 64 / 0 / 0 | 64 |
| Xiangqi Ultimate vs Expert | 12,288 | 64 | 100% | 100% [100, 100] | 64 / 0 / 0 | 64 |
| Hidden Expert vs Hard | 5,120 | 2,048 | 63.5% | 64.1% [62.1, 66.1] | 1,309 / 7 / 732 | 2,030 |
| Open Expert vs Hard | 5,120 | 2,048 | 63.1% | 63.2% [61.4, 64.9] | 1,286 / 15 / 747 | 2,044 |
| Hidden Ultimate vs Expert | 23,520 | 2,048 | 76.6% | 76.5% [74.8, 78.1] | 1,449 / 234 / 365 | 2,030 |
| Open Ultimate vs Expert | 23,520 | 192 | 82.8% | 82.8% [77.6, 87.5] | 159 / 0 / 33 | 191 |

All six point estimates met their respective targets. Across the 6,464 games, 41 replays and 15 results changed. Expert converted 11 Hidden and two Open losses into wins against Hard. It also won two more Hidden games against Ultimate. The Hidden Ultimate interval still includes scores below 75% against Expert.

At offset 10, all 176 control replays matched byte for byte. We checked four pairs per matchup through Hard for Chess, Xiangqi and all five Junqi modes. We also checked Expert for Chess, Xiangqi, Flip and the team modes, and Ultimate for Flip and both team modes.

## External opponents

We used the same [local reference builds](External.md#tested-builds) at offset 12,288 with 32 pairs each, one thread and 1,000 nodes. We checked the executable hashes and loaded all batches through the external report reader. Reduced skill can produce different moves on repeated runs. These scores describe the limited settings and do not measure full engine strength.

| Ultimate | Opponent | Skill | Games | Wins / draws / losses | Score |
| --- | --- | ---: | ---: | ---: | ---: |
| Chess | Fairy-Stockfish | 0.5 | 64 | 61 / 0 / 3 | 95.3% |
| Chess | Stockfish 19 | 0 | 64 | 63 / 0 / 1 | 98.4% |
| Xiangqi | Fairy-Stockfish | 0.3 | 64 | 64 / 0 / 0 | 100% |

## Reproduce the matches

Run from the repository root at each revision. Each output directory must be new. Run the external commands only on the newer revision, setting `fairy` and `stockfish` to the reference executable paths. The recorded Chess and Xiangqi runs used contiguous four-pair batches and combined all 32 pairs per result.

```sh
set -eu
for game in Junqi Xiangqi Chess
do
  swift test -c release --package-path "Games/Board/$game"
done
swift build -c release --package-path QA/BoardGames/Benchmark
bench=QA/BoardGames/Benchmark/.build/release/BoardBenchmark
out=$(mktemp -d)
play() {
  "$bench" --games "$1" --match "$2" --skip "$3" --pairs "$4" \
    --check --check-target --output "$out/$1-$2"
}
for game in chess xiangqi
do
  play "$game" ultimate 12288 32
done
for game in hidden open
do
  play "$game" expert 5120 1024
done
play hidden ultimate 23520 1024
play open ultimate 23520 96
```

```sh
compare() {
  "$bench" external --game "$1" --engine "$2" --binary "$3" --skill "$4" \
    --level ultimate --nodes 1000 --skip 12288 --pairs 32 --output "$out/external-$1-$2"
}
compare chess fairy "$fairy" 0.5
compare xiangqi fairy "$fairy" 0.3
compare chess stockfish "$stockfish" 0
"$bench" external report "$out"/external-*/
```
