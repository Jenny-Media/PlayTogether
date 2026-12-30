# Xiangqi Expert at 18K nodes

December 29, 2026 · arm64 macOS Release · Swift 6.4.4 · control `f527708`

Expert now searches up to **18,000 nodes** with the existing [CC0 evaluator](../../../Games/Board/Xiangqi/Weights.md), up from 11,000. Hard stays at 4,500. [Ultimate](Xiangqi200K.md) keeps its 200,000-node limit and 2.8-second search deadline. The classical Expert fallback stays at 5,500 nodes. No new weights or app settings are needed.

## Difficulty progression

The higher level plays both colors on each four-ply opening. A win scores one point and a draw scores half a point. The [detailed results](XiangqiExpert.csv) include results by color and 95% intervals from 5,000 bootstrap samples of whole opening pairs. The [progression check](StrengthLadder.md#native-progression) applies the band to the point estimate. The separate strength check requires a paired lower bound above 50%.

| Openings | Games per step | Expert over Hard | Ultimate over Expert |
| --- | ---: | ---: | ---: |
| Target | | 65–80% | 70–85% |
| Previous 11K Expert on repeat openings | 128 | 77.3% | 91.4% |
| 8,768–8,799 | 64 | 75.0% | 88.3% |
| 16,512–16,543 | 64 | 78.9% | 82.8% |
| Both repeat panels | 128 | 77.0% | 85.55% |
| 17,024–17,055 | 64 | 77.3% | 80.5% |
| 17,120–17,151 | 64 | 77.3% | 78.1% |
| Both reserved panels | 128 | 77.3% | 79.3% |
| **All four panels** | **256** | **77.1%** | **82.4%** |

On the repeat openings, the 128-game comparison missed the upper target for Ultimate by 0.55 percentage points. Ultimate scored 109.5 points, down from 117 on the same openings. We selected 18K before testing on the first 32 reserved openings. Both steps passed there. After seeing the repeat miss, we added another 32 unused openings to match the 128-game repeat sample. We kept the build, settings and every earlier result. Each pair counts once in the combined result.

Both steps passed on the 128 reserved games per step and on all 256 games per step. We kept Hard unchanged to preserve its spacing above Medium.

| Combined matchup | W/D/L | Red / Black | Paired 95% interval |
| --- | ---: | ---: | ---: |
| Expert vs Hard | 181/33/42 | 87.5% / 66.8% | 72.9%–81.4% |
| Ultimate vs Expert | 191/40/25 | 94.5% / 70.3% | 78.7%–85.7% |

The intervals describe uncertainty across openings. They extend beyond the target bands, and the higher level scores more as Red. These tests cannot predict an individual human player's win rate.

## Strength checks

- Against the previous 11K Expert, the new Expert scored **64.1%** (33 wins, 16 draws, 15 losses, paired 95% interval 55.5–72.7%). Both players used the public move API and the same weights on offsets 8,768–8,799.
- Against Fairy-Stockfish NNUE at 1,000 nodes, Expert scored **78.1%** (48/4/12), compared with [80.5%](XiangqiLadder.md) on the same 32 openings at 11K. The paired 95% interval for the change was −12.5 to +8.6 percentage points. This test gives no clear evidence of an external strength gain.
- Screening on the 128 repeat games against Hard gave 77.0% at 18K, 83.6% at 20K, 82.8% at 22K and 85.9% at 24K. These trials are separate from the final benchmark.
- From the standard opening, Expert drew as Red and won as Black against Hard. Ultimate won both games against Expert. These four games are separate from the randomized openings.

## Verification

- These are timed Mac games under concurrent load. At least one Ultimate call reached 2.8 seconds in 100 of 128 pairs. The longest call took 3.072 s. The deadline is cooperative, so scheduling and returning a move can add time. These measurements do not replace the [iPhone timing results](Xiangqi200K.md#iphone-17-pro-max).
- In a separate diagnostic, we gave both searches up to 90 seconds to finish their node budgets on the first eight opening pairs. The longest call took 3.56 seconds. Seven histories changed and one Ultimate win became a draw (90.6% timed, 87.5% with extra time). No diagnostic result replaced a timed game.
- Replayed 640 scored games against the original rules, including 512 adjacent-level games and 64 each against the old Expert and Fairy. Rechecked all 320 matched baseline histories. A separate audit found no avoidable immediate loss in 454 relevant checkmate or stalemate endings in the adjacent-level, external and standard-start games.
- With enough time to finish the searches, all 76 Easy, Medium, Hard and Ultimate decisions on 19 positions matched the original build. With the network missing all 95 decisions across the five levels matched. All 33 Xiangqi, 22 BoardKit and 49 BoardBenchmark Release tests passed, including the new opening regression and reduced-budget defenses.

## Reproduction

Run from the repository root. Set `fairy` and `net` to the absolute paths for [Fairy-Stockfish and the CC0 network](External.md). The reference used build `ce5df4ae`, skill 20, one thread and a 16 MB hash table. The measured runs used one pair per command. The commands below group each native panel into one run for automatic checks. Scores can vary with system load.

```bash
set -e
qa=QA/BoardGames/Benchmark
swift build --package-path "$qa" -c release --product BoardBenchmark
bench="$qa/.build/release/BoardBenchmark"
out=$(mktemp -d)
failures=0
for offset in 8768 16512 17024 17120; do
  for step in expert ultimate; do
    "$bench" --games xiangqi --match "$step" --skip "$offset" --pairs 32 \
      --check --check-progression --output "$out/$step-$offset" || failures=$((failures+1))
  done
done
for ((i=14336; i<14368; i++)); do
  "$bench" external --game xiangqi --level expert --engine fairy --skill 20 \
    --binary "$fairy" --network "$net" --nodes 1000 --skip "$i" --pairs 1 --output "$out/fairy-$i"
done
"$bench" external report "$out"/fairy-* > "$out/reference.csv"
echo "$failures native panels failed or were outside the band"
```

For pooled results, concatenate the disjoint opening pairs in offset order before computing the score and bootstrap interval. The pooled rows use the same `Stats` and `Options.accepts` as the benchmark. Averaging the interval endpoints would give a different result.
