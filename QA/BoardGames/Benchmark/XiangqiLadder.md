# Xiangqi practice recalibration

December 29, 2026 · Swift 6.4.4 · arm64 macOS · Release · control `b800e13`

Easy keeps its beginner rules. Medium, Hard and Expert now share [Ultimate’s offline CC0 evaluator](../../../Games/Board/Xiangqi/Weights.md) at 1,900, 4,500 and 11,000 nodes per move. This calibration used the former 40,000-node Ultimate. See the [subsequent 200K results](Xiangqi200K.md) for the current top step. This reuses the same weights and adds no model file. The default remains Medium. A missing model restores the former policies for each level in the app. Benchmarks that depend on neural evaluation fail before writing scores if the resource is missing.

## Playing strength

Each external result covers 64 games at offsets 14,336–14,367, swapping sides on every opening. Both builds used the [previous reference](XiangqiCC0.md), Fairy-Stockfish NNUE `ce5df4ae`, one thread, skill 20 and **1,000 nodes per move**. The reference and the app evaluate positions with the same network and different searches. This is one limited setting, with no conversion to human ratings. A draw earns half a point.

| Level | Before | After | New W/D/L | Red / Black |
| --- | ---: | ---: | ---: | ---: |
| Easy | 0.0% | 0.0% | 0/0/64 | 0.0% / 0.0% |
| Medium | 0.0% | 32.0% | 18/5/41 | 34.4% / 29.7% |
| Hard | 1.6% | 54.7% | 33/4/27 | 62.5% / 46.9% |
| Expert | 0.8% | 80.5% | 50/3/11 | 85.9% / 75.0% |
| Ultimate | 89.8% | 89.8% | 56/3/5 | 95.3% / 84.4% |

Every Easy and Ultimate replay matched the control move for move. Absolute strength can change with the reference budget. In the [earlier 40,000-node probe](XiangqiCC0.md#budget-check), Ultimate lost all 16 games.

## Native progression

For each step, the higher level plays Red and Black on 32 distinct four-ply openings per panel. The repeat panel at offsets 8,768–8,799 provides a matched comparison. We reserved 16,512–16,543 for a second panel before selecting the final settings. None of its 32 opening seeds appeared in the local Xiangqi runs we checked. The [detailed results](XiangqiLadder.csv) include seat splits and 95% percentile intervals from 5,000 resamples of whole opening pairs. The combined column pools both final panels. Only the second panel was held out.

| Higher vs lower | Before, repeat | After, repeat | After, held out | After, combined | [Target](StrengthLadder.md#native-progression) |
| --- | ---: | ---: | ---: | ---: | ---: |
| Medium vs Easy | 88.3% | 100.0% | 100.0% | 100.0% | 70–85% |
| Hard vs Medium | 84.4% | 71.9% | 82.0% | 77.0% | 65–80% |
| Expert vs Hard | 90.6% | 77.3% | 77.3% | 77.3% | 65–80% |
| Ultimate vs Expert | 100.0% | 78.1% | 71.1% | 74.6% | 70–85% |

All three combined steps from Medium to Ultimate fall within their bands. Ultimate earned 95.5 of 128 points, half a point short of the older 75% minimum. Hard scored 82.0% over Medium in the held-out games, two points above the target ceiling, and 71.9% in the repeat games. We kept the same settings across both panels. On the held-out openings, Expert scored 89.1% as Red and 65.6% as Black against Hard. These results depend on the openings and should not be interpreted as predictions of individual human win rates.

### Beginner check

The first step deliberately remains steep. We prioritized an approachable Easy and closer spacing from Medium through Ultimate. Even a 160-node neural trial scored 98.4% over 32 games against Easy. A search this small also leaves little budget to screen replies when a phone is hot.

We ran the [scripted learners](Beginner.md) from the normal initial position with seeds 1–64 and both colors, giving 128 games per cell. Every recorded Easy result and decision count matched. The simple learner scored 19.5% against Easy and the mixed learner 30.1%. Their scores against Medium fell from 0.4% and 6.6% respectively to zero. The stronger default could be difficult for new players. Human playtesting is still needed.

### Checks

- The middle levels made distinct moves on a shared middlegame fixture. The missing-model paths retained the earlier decisions. Five forced defenses also passed at each new level’s nominal, Low Power, serious and critical budgets.
- The iOS heat indicator now includes Xiangqi Medium. The 129 iPad host tests, 31 Xiangqi tests and 49 benchmark tests passed. All four native comparisons, the beginner trial and the four dependent external levels rejected a missing model bundle.
- Replayed 840 final-build games, including eight separate games from the standard initial board. Each higher level won both standard-start games. These deterministic controls are excluded from the scores. For 402 checkmate or stalemate finishes where a native Medium or stronger player lost and had a previous decision, we found 0 cases with an alternative that would have avoided immediate loss. This last-move check does not assess earlier errors.
- After the tournaments, serial Mac p95 move times were 0.4 / 9.82 / 24.77 / 75.49 / 250.05 ms from Easy through Ultimate. The 64 early positions per level used the first native turn in each external game, rotating level order and excluding model loading. All 320 choices matched the replays.

## Reproduce

Keep each build’s SwiftPM resource bundles next to its executable. See the [external setup](External.md) for the local engine and network. Set `fairy` and `net` to their absolute paths and run from the repository root. Repeat from the control revision with a separate output directory for the baseline. For a quick check use the unbatched native commands below. The recorded candidate split native panels into two-pair batches. External runs used eight pairs per batch for Easy through Expert and four for Ultimate in both builds.

```bash
set -e
qa=QA/BoardGames/Benchmark
swift test -c release --package-path Games/Board/Xiangqi
swift test -c release --package-path "$qa"
swift build -c release --package-path "$qa" --product BoardBenchmark
bench="$qa/.build/release/BoardBenchmark"
out=$(mktemp -d)
for start in 8768 16512; do
    "$bench" --games xiangqi --skip "$start" --pairs 32 --check --output "$out/native-$start"
done
"$bench" beginner --games xiangqi --from-start --pairs 64 --output "$out/learners"
for level in easy medium hard expert ultimate; do
    batch=8
    if [[ "$level" == ultimate ]]; then batch=4; fi
    for ((s=14336; s<14368; s+=batch)); do
        "$bench" external --game xiangqi --engine fairy --binary "$fairy" --network "$net" \
            --skill 20 --nodes 1000 --level "$level" --skip "$s" --pairs "$batch" \
            --output "$out/fairy-$level-$s"
    done
done
"$bench" external report "$out"/fairy-* > "$out/fairy.csv"
```

The `--check` flag requires a paired lower bound above 50%. The separate `--check-progression` flag checks the point estimates against the requested bands and is expected to flag the first step. Concurrent tournament timings vary with machine load.
