# Ultimate difficulty

This is the original six-game calibration at `4e95db5`. See [Go Ultimate against KataGo](GoUltimate.md) and the [Junqi Flip and Gomoku follow-up](Defense.md) for subsequent changes and validation.

December 27, 2026 · Apple Swift 6.4.4 · arm64 macOS · Release

Ultimate targets a score of at least 75% against Expert with no upper bound. Easy through Expert retain the 60–75% band. All 15 matchups cleared the separate progression check, a paired 95% lower bound above 50%. **14 of 15** met the strength target.

## Native results

The 9,920 games below used distinct paired starts, with both seats played from each start. A draw earns half a point. In a race, a Medium bystander winning also earns half a point. Junqi teammates use the same level. The 95% interval resamples pairs 5,000 times. A 100–100 interval means there was no variation within that sample. It cannot establish perfect play.

| Mode | Skip | Pairs | Score, 95% interval (%) | First / second (%) | Median / p95 / max (ms) |
| --- | ---: | ---: | ---: | ---: | ---: |
| chess | 12,288 | 32 | 100.0 [100.0, 100.0] | 100.0 / 100.0 | 146.17 / 210.69 / 492.88 |
| xiangqi | 12,288 | 32 | 100.0 [100.0, 100.0] | 100.0 / 100.0 | 151.84 / 231.28 / 584.23 |
| gomoku | 12,288 | 64 | 90.2 [85.5, 94.9] | 100.0 / 80.5 | 53.55 / 171.67 / 229.68 |
| go9 | 24,576 | 128 | 87.1 [82.8, 91.0] | 82.0 / 92.2 | 9.14 / 14.00 / 103.91 |
| go13 | 24,576 | 32 | 100.0 [100.0, 100.0] | 100.0 / 100.0 | 13.29 / 18.34 / 50.20 |
| go19 | 24,576 | 32 | 100.0 [100.0, 100.0] | 100.0 / 100.0 | 14.49 / 24.85 / 75.70 |
| star2 | 23,520 | 96 | 98.4 [96.4, 100.0] | 97.9 / 99.0 | 3.75 / 4.88 / 7.21 |
| star3 | 23,520 | 96 | 94.5 [91.1, 97.4] | 95.8 / 93.2 | 6.14 / 8.70 / 15.70 |
| star4 | 23,520 | 96 | 84.6 [79.7, 89.3] | 84.4 / 84.9 | 10.02 / 13.52 / 29.59 |
| star6 | 24,000 | 160 | 83.1 [79.2, 86.9] | 86.2 / 80.0 | 134.96 / 221.34 / 703.61 |
| flip | 23,520 | 1,024 | **53.2 [51.3, 55.1]** | 54.0 / 52.3 | 0.82 / 3.24 / 59.36 |
| hidden | 23,520 | 1,024 | 77.0 [75.1, 78.7] | 78.4 / 75.6 | 0.06 / 0.10 / 2.60 |
| open | 23,520 | 96 | 82.8 [77.6, 87.5] | 81.2 / 84.4 | 10.04 / 13.85 / 26.76 |
| teamHidden | 23,520 | 1,024 | 79.7 [78.1, 81.4] | 80.0 / 79.5 | 0.12 / 0.26 / 2.33 |
| teamOpen | 23,520 | 1,024 | 80.1 [78.4, 81.8] | 79.1 / 81.1 | 0.11 / 0.26 / 2.88 |

Times are move selection on a Mac under varying concurrent load. The six-player row pools five contiguous 32-pair runs starting at offset 24,000. Its median and p95 columns report the highest corresponding percentile among those runs. The maximum column covers every decision. Other rows come from a single run each. The expanded 9×9 run includes its original 32 pairs. All Go sizes met the optional 15 percentage point color-gap check.

## What changed

- Chess and Xiangqi use iterative alpha-beta with capture extensions, evasions, move ordering and a history-preserving copy of each game. Repetition can change the result, so the cache shares ordering hints only. This comparison used 48,000 and 40,000 nodes respectively. [Xiangqi Ultimate](Xiangqi200K.md) now searches up to 200,000 nodes with a 2.8-second deadline.
- Gomoku updates four directional pattern scores incrementally. It searches up to 90,000 positions and extends forced blocks, including broken lines and counter-threats.
- Go uses [CC0 g170 parameters](../../../Games/Board/Go/Weights.md) with a Swift evaluator and Accelerate. The search considers up to eight legal options per position with 12, 8 or 6 visits on the three board sizes. It avoids volunteering an early pass when the network expects a different treatment of dead stones. Scoring, approval, resumption and responses to a human pass are unchanged. Historical ladder features remain unmodeled.
- Chinese Checkers keeps several plans across complete rotations. With six players, recent public routes guide the prediction of a rival who frequently chooses a different move from the immediate route heuristic. The forecast also penalizes offering that rival a long jump. It has no access to the other seats’ actual difficulty settings. A static finish planner scored about 62% across 180 development pairs. The first forecast with longer planning reached 71.6% on 160 pairs. Pricing the rival’s jump improved the score on the same 80 development pairs from 75.9% to 85.0%. The table uses a new 160-pair sample.
- Open Junqi searches known exchanges. Hidden and team variants track feasible ranks from the masked opening, movement and public battle results. They weigh assaults on headquarters and potential recaptures differently for two and four players. Flip keeps face-down units unknown, estimates control of each possible reveal and searches visible exchanges. The host deck never enters a decision.

### Remaining strength gap

Flip Junqi scored 1,085 wins, 8 draws and 955 losses. The paired interval supports a small advantage over Expert. It falls far short of the 75% goal. Tests covered two to four plies, hundreds of combinations of reveal timing, nearby control, flag defense and camp weights, plus a separate railway-reach experiment. Small-sample gains weakened on larger panels. The retained three-ply candidate scored 54.8% in 800 additional development pairs before the independent 1,024-pair validation. A flip can expose either side’s flag. The policy values that risk locally. It does not search a distribution of possible future reveals. Modeling those public probabilities is the next experiment. Keep the existing information boundary.

## Reference comparisons

[External QA](External.md) used separate processes and one thread per opponent. The 1,152 games had identical starts, native seats, executable hashes, network hashes and settings within each Expert/Ultimate comparison. Move budgets refer to the reference engine. These are fixed-opponent comparisons, with different amounts of compute available to each player. Weak skill settings are specific to these binaries and do not establish ratings.

| Reference | Pairs per level | Expert | Ultimate | Goal |
| --- | ---: | ---: | ---: | ---: |
| Chess, Fairy-Stockfish classical, skill 0.5 | 32 | 46.1% | 96.9% | ≥75% |
| Xiangqi, Fairy-Stockfish classical, skill 0.3 | 32 | 40.6% | 100% | ≥75% |
| Chess, Stockfish 19, skill 0 | 32 | 60.9% | 100% | — |
| Gomoku, Rapfi, 100 nodes | 64 | 25.8% | 73.4% | ≥60% |
| Go 9×9, KataGo | 32 | 0.0% | 42.2% | Improve |
| Go 13×13, KataGo | 32 | 0.0% | 21.9% | Improve |
| Go 19×19, KataGo | 32 | 7.8% | 12.5% | Improve |

Gomoku scored 95.3% as Black and 51.6% as White against Rapfi. Small stronger-opponent probes used eight pairs each. At 1,000 nodes and skill 20, Ultimate scored 0% against Stockfish 19, 34.4% against Fairy Chess NNUE and 3.1% against Fairy Xiangqi NNUE. Expert scored 0% in all three. At 1,000 nodes against Rapfi, Ultimate scored 56.3% and Expert 12.5%. No standard Pikafish weights were used.

KataGo 1.19.0 used two visits, CPU Eigen, fixed symmetry and 7.5 komi. The native Go player and reference use the same g170 weights and different inference, feature and search implementations. The 19×19 win difference is only three games. The mean point gains below resample the within-opening change in margin after averaging both seats. Negative margins are losses under the app’s area scoring.

| Board | Expert margin | Ultimate margin | Gain, paired 95% interval |
| --- | ---: | ---: | ---: |
| 9×9 | −64.5 | −5.6 | +58.9 [52.5, 65.5] |
| 13×13 | −102.0 | −28.3 | +73.7 [62.3, 85.4] |
| 19×19 | −198.5 | −59.8 | +138.8 [113.0, 162.5] |

## Reproduction and validation

From the repository root, build the [standalone runner](README.md) in Release. For each row use the mode, skip and pair count in the table. Use a new output folder each time. The progression and target checks can fail independently. Expect a target failure for Flip.

```sh
swift build -c release --package-path QA/BoardGames/Benchmark
runner=QA/BoardGames/Benchmark/.build/release/BoardBenchmark
"$runner" --match ultimate --games "$mode" --skip "$skip" --pairs "$pairs" --check --check-target --output "$newFolder"
```

For each external row run both `--level expert` and `--level ultimate` using [the local reference commands and hashes](External.md). Use skip 12,288 for Chess, Xiangqi and Gomoku, 16,384 for Go, and the pair counts above. The UCI opponents use 1,000 nodes per move. Compare reports with `external report`. Saved host games are synthetic. Each completed game must decode and match the played state.

- Rebuilt the baseline at `03b839c`. Raw replay logs for 360 games matched byte for byte across Easy through Expert, using four pairs per matchup per mode at offset 10.
- Release package suites passed 144 tests. BoardGamesCI ran 289 tests on an iPad Pro 13-inch simulator. The iPhone 17e checks covered all levels’ legal moves, localized setup, in-game changes and persisted selection. The iPhone Duo checks exercised folded setup across six boards and the Ultimate reply. All simulators were reused with a separate validation bundle suffix.
- Two unsigned generic iOS Release builds with Xcode 27.3 measured 21,125,797 and 25,549,538 bytes by summing the files in the app bundles. The increase of 4,423,741 bytes includes the 4,124,446-byte network. Store download size will vary with thinning, compression and signing.
- A separate Release host run of all 15 modes at one pair per mode and offset 37 recorded 27,934,720 bytes maximum resident set size for the whole benchmark process via `/usr/bin/time -l`. This is a smoke measurement. The 256 MB device working-memory target still needs physical profiling.
- Search runs off the main actor. Cancelling or replacing a turn cancels its worker. Each budget uses an eight-second cooperative deadline with reduced work in Low Power Mode and serious or critical thermal states. The clock is checked between bounded units of work. Before release, measure sustained play, memory, cold model loading, cancellation and thermal throttling on physical iPhones and iPads. The targets are typically within 1–3 seconds, p95 under 5 seconds and at most 10 seconds per decision.
