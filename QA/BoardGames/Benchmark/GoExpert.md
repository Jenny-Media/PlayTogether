# Go Expert follow-up

December 27, 2026 · Apple Swift 6.4.4 · arm64 macOS · release configuration

Expert now avoids non-capturing moves that would leave its connected stones with just one liberty. Captures still use the resulting board, including potential ko captures. Expert also rewards extending a three-liberty chain to four or more liberties, with a cap on how much one chain contributes. Contact priorities were recalibrated by board size and color. The extra 9×9 reward for putting an opponent in atari was removed.

The rule engine, komi, score acceptance, save format and lower difficulty policies are unchanged. The app still plays locally in Swift. The reference opponent runs only in the [host benchmark](External.md).

## Native results

Each row uses 1,024 distinct openings against Hard and 512 different openings against the previous Expert from `6f3640c`. Each opening was played in both colors. Percentages are the updated Expert's scores. The intervals resample whole opening pairs 5,000 times.

| Board | Against Hard, 95% interval | Black / White vs Hard | Against previous Expert, 95% interval | Black / White vs previous |
| --- | ---: | ---: | ---: | ---: |
| 9×9 | 72.8% [70.8, 74.8] | 68.0 / 77.6 | 56.3% [53.4, 59.1] | 38.5 / 74.0 |
| 13×13 | 71.1% [69.2, 73.1] | 68.8 / 73.4 | 57.8% [54.8, 60.8] | 58.8 / 56.8 |
| 19×19 | 67.1% [65.1, 69.1] | 63.8 / 70.4 | 66.2% [63.3, 69.0] | 59.8 / 72.7 |

All boards meet the 60–75% target and the 15 percentage point color-gap limit against Hard. The paired lower bounds against the previous Expert exceed 50% on all three sizes. On 9×9 the overall gain came from playing White. The new version lost more often than it won as Black against its predecessor.

The native checks used 6,144 games against Hard at offset 18,432 and 3,072 head-to-head games at offset 19,456. The latter used a temporary Swift harness with the previous move selector renamed and both versions using the same Go rules and opening generator. Games had to finish legally and round-trip through the save format. A separate 96-game check across all three sizes produced byte-identical replays for Easy through Hard before and after the change.

### Equal-level color check

For each size and revision, both sides played that revision's Expert on the same 256 openings at offset 19,968. Each deterministic matchup needs only one game per opening. These games are excluded from the progression checks.

| Board | Black wins with previous Expert | Black wins with updated Expert |
| --- | ---: | ---: |
| 9×9 | 96/256 (37.5%) | 80/256 (31.3%) |
| 13×13 | 118/256 (46.1%) | 87/256 (34.0%) |
| 19×19 | 157/256 (61.3%) | 125/256 (48.8%) |

White's advantage in equal-level play increased on the two smaller boards. The 19×19 result moved closer to even. These are results for the generator's four-stone starts. They do not estimate the first-player advantage for human games.

## KataGo comparison

The initial runner fixed KataGo's search seed but still randomized neural network symmetry. Repeating the same inputs produced different games. This run used the same fixed orientation and seeds on **both** revisions. The first two opening pairs on each board were repeated on each revision. All 24 replay records matched byte for byte.

The reference was KataGo 1.19.0 with the g170-b6c96 network, Eigen CPU backend, one search thread and two requested visits. Each revision played 64 identical opening pairs per size at offset 16,384. The tables report wins out of 128 and the mean Swift point margin including komi. Positive changes favor the update.

| Board | Previous wins | Updated wins | Previous margin | Updated margin | Change, paired 95% interval |
| --- | ---: | ---: | ---: | ---: | ---: |
| 9×9 | 0 | 1 | −65.4 | −62.0 | +3.4 [−1.3, +7.9] |
| 13×13 | 0 | 0 | −109.3 | −103.7 | +5.6 [−1.4, +12.4] |
| 19×19 | 19 | 12 | −193.0 | −197.6 | −4.6 [−21.5, +12.4] |

None of the point-margin changes is conclusive. The native improvement does not establish a gain against KataGo. All 19×19 Swift wins on both revisions came as White after KataGo passed first. The app accepts the area score after two passes without dead-stone edits in automated matches. These early finishes can leave unsettled groups on the board. The single updated 9×9 win came as Black.

## Reproduction

These measurements used the four-level runner at `03b839c`. From the repository root, prepare two temporary copies of that revision. Replace only the baseline selector. The earlier selector predates Ultimate and cannot be compiled against the five-level BoardKit.

```sh
set -eu
work=$(mktemp -d)
for revision in baseline candidate; do
  mkdir "$work/$revision"
  git archive 03b839c Games/Board Packages/BoardKit QA/BoardGames/Benchmark |
    tar -x -C "$work/$revision"
done
selector=Games/Board/Go/Sources/GoCore/GoComputer.swift
git show "6f3640c:$selector" > "$work/baseline/$selector"
```

Set `katago` and `go_net` to absolute paths for the same [reference engine and weights](External.md) in both runs. Earlier reports without the symmetry setting used a different evaluation configuration. The native command pools the openings in each mode. The recorded run combined consecutive batches and recomputed scores and intervals from the pooled pairs.

```sh
for revision in baseline candidate; do
  (
    cd "$work/$revision"
    swift test -c release --package-path QA/BoardGames/Benchmark
    bench=QA/BoardGames/Benchmark/.build/release/BoardBenchmark
    if [ "$revision" = candidate ]; then
      swift test -c release --package-path Games/Board/Go
      "$bench" --games go9,go13,go19 --match expert --skip 18432 --pairs 1024 \
        --check --check-target --max-go-gap 15 --output native
    fi
    for game in go9 go13 go19; do
      "$bench" external --game "$game" --engine katago --binary "$katago" --network "$go_net" \
        --visits 2 --level expert --skip 16384 --pairs 64 --output "$game"
    done
    "$bench" external report go9 go13 go19 > external.csv
  )
done
```
