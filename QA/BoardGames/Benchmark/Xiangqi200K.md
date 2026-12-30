# Xiangqi Ultimate at 200K nodes

December 29, 2026 · iOS and arm64 macOS Release · Swift 6.4.4 · control `b6af6ab`

Ultimate now searches up to 200,000 nodes with a 2.8-second search deadline. Low Power Mode halves both limits. Serious heat divides both by four and critical heat by eight. A missing or damaged network keeps the classical 40K fallback with the new deadline. This run used the original 11K Expert and the same [CC0 weights](../../../Games/Board/Xiangqi/Weights.md). See the [Expert follow-up](XiangqiExpert.md) for the current spacing.

## iPhone 17 Pro Max

A signed Release harness used the public Ultimate API on a physical iPhone 17 Pro Max with iOS 27.3.1 (24C101). The harness measured wall time around the move call, then checked legality. All 108 calls finished under three seconds. Both device runs stayed at nominal thermal status with Low Power Mode off.

| Positions | Calls | Median | p95 | Maximum |
| --- | ---: | ---: | ---: | ---: |
| Standard start, cold | 1 | 1.003 s | — | 1.003 s |
| Opening, middle and late game | 48 | 1.105 s | 1.446 s | 1.643 s |
| Additional stress positions | 48 | 1.148 s | 1.536 s | 1.720 s |
| Repeated slow 320K opening | 6 | 1.288 s | 1.291 s | 1.291 s |
| Forced defenses | 5 | 1.301 s | 1.584 s | 1.584 s |
| **All** | **108** | **1.152 s** | **1.519 s** | **1.720 s** |

All 102 choices from the [earlier 200K trial](XiangqiBudgets.md) matched. All five forced defenses were correct. Times use the nearest-rank p95 and exclude UI animation. These measurements cover one phone.

The real positions finished before the deadline. A second QA-only harness raised the allowance to 20 million nodes for six calls to exercise the same search deadline. Calls took 2.8003–2.8091 seconds including the cold start. All six returned legal moves and both forced defenses were correct. The deadline is cooperative. The recursive search checks the clock every 32 nodes, and model loading, returning the result and OS scheduling can add time. The artificial probe is excluded from normal timings and game scores.

## Strength

We played 232 games on the Mac, swapping colors on every opening. The [scores by color](Xiangqi200K.csv) include 95% intervals. The old scores against Expert and Fairy come from [the previous ladder](XiangqiLadder.md) and [budget comparison](XiangqiBudgets.md) on the same openings. Draws count as half a point.

| Opponent | Games | Previous 40K | New 200K | New W/D/L | Red / Black |
| --- | ---: | ---: | ---: | ---: | ---: |
| Frozen 40K Ultimate | 16 | — | 81.3% | 10/6/0 | 93.8% / 68.8% |
| Expert, 8,768–8,799 | 64 | 78.1% | 91.4% | 55/7/2 | 90.6% / 92.2% |
| Expert, 16,512–16,543 | 64 | 71.1% | 91.4% | 57/3/4 | 98.4% / 84.4% |
| Expert, combined | 128 | 74.6% | 91.4% | 112/10/6 | 94.5% / 88.3% |
| Fairy 1K | 64 | 89.8% | 94.5% | 60/1/3 | 93.8% / 95.3% |
| Fairy 5K | 16 | 25.0% | 50.0% | 7/2/7 | 68.8% / 31.3% |
| Fairy 10K | 8 | 0.0% | 25.0% | 1/2/5 | 37.5% / 12.5% |

The new player beat the former Ultimate 10 times and drew six times. It scored 91.4% on each Expert panel, above the [70–85% progression target](StrengthLadder.md#native-progression). Moving from Expert to Ultimate now gives a larger jump in strength. Expert was left unchanged. Against Fairy, the clearest gain on these openings was at 5K, from four to eight points out of 16.

The strength runs used the actual 2.8-second limit under concurrent Mac load. In 55 of the 64 Expert pairs, at least one Ultimate call took 2.8 seconds or longer. The longest recorded call in these pairs was 2.989 seconds. These results measure timed play. The [earlier budget experiment](XiangqiBudgets.md) gave the Mac extra time to finish each node budget. Scores can change when the cutoff interrupts a search.

### Verification and limits

- Every result was replayed against the original game rules. A second run repeated the first nine pairs because of heavy host contention. Seven of 18 move histories changed. The table counts only first attempts. On the second run, 2 of 18 outcomes changed. Substituting the whole repeated batch would give 46.9% against Fairy 5K and 31.3% against Fairy 10K.
- The 95% intervals in the CSV resample pairs of games on the same opening 5,000 times. The openings have been used before. The two Expert rows are also shown combined and are counted only once. The smaller Fairy panels give only a rough comparison and do not predict human ratings.
- We compared 19 positions with both builds. All 76 Easy through Expert decisions matched with weights present. All 95 Easy through Ultimate decisions matched with the model bundle missing.
- Release tests passed in BoardKit (22), Xiangqi (32) and BoardBenchmark (49). They cover power and heat reductions, expired budgets, the classical fallback, neural move selection and forced defenses.

## Reproduction

Use [the local engine setup](External.md) for Fairy-Stockfish NNUE `ce5df4ae`, the pinned CC0 network, skill 20, one thread and a 16 MB hash table. Set `fairy` and `net` to the absolute paths. The scored runs used one opening pair per command. Run from the repository root. CPU load can change the outcomes.

```bash
set -e
qa=QA/BoardGames/Benchmark
swift build --package-path "$qa" -c release --product BoardBenchmark
bench="$qa/.build/release/BoardBenchmark"
out=$(mktemp -d)
for base in 8768 16512; do
    for ((i=base; i<base+32; i++)); do
        "$bench" --games xiangqi --match ultimate --skip "$i" --pairs 1 --output "$out/expert-$i"
    done
done
for nodes in 1000 5000 10000; do
    case $nodes in
        1000) pairs=32 ;;
        5000) pairs=8 ;;
        10000) pairs=4 ;;
    esac
    for ((i=14336; i<14336+pairs; i++)); do
        "$bench" external --game xiangqi --level ultimate --engine fairy --skill 20 --binary "$fairy" \
            --network "$net" --nodes "$nodes" --skip "$i" --pairs 1 --output "$out/fairy-$nodes-$i"
    done
    "$bench" external report "$out"/fairy-"$nodes"-* > "$out/fairy-$nodes.csv"
done
```

The direct comparison used separate players linked to each revision's Release modules. Both called `computerMove(difficulty: .ultimate)` with the full move history and the same verified weights at offsets 14,336–14,343. The historical `xiangqi-cc0` command uses a classical control, so it cannot substitute for this neural 40K control.
