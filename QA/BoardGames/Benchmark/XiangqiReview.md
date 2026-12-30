# Xiangqi deadline and comparison checks

December 29, 2026 · code `ba8f8c5` · arm64 macOS Release · Swift 6.4.4

Both adjacent steps remain in their target bands **overall**. The search still uses 4,500 nodes for Hard, 18,000 for Expert and 200,000 for Ultimate. The 2.8-second Ultimate limit now belongs to the tactical search. The shared practice budget and the frozen opponents' compatibility checks are unchanged from the merge base.

## Repeated openings

We replayed the four [Expert calibration](XiangqiExpert.md) sets with both colors, once per opening per matchup. These are repeat measurements on known openings. A win earns one point and a draw half a point. The [CSV](XiangqiReview.csv) gives individual and pooled results. Each pooled score counts every game in its component sets once.

| Higher level | Games | W/D/L | Score | Target | Red / Black | Paired 95% interval |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Expert vs Hard | 256 | 181/33/42 | 77.15% | 65–80% | 87.5% / 66.8% | 72.9–81.4% |
| Ultimate vs Expert | 256 | 190/43/23 | 82.62% | 70–85% | 92.6% / 72.7% | 78.9–85.9% |

All 14 native rows cleared the strength check. The progression check applies to the score itself. One row fell outside its band. Ultimate scored **86.72%** on offsets 8,768–8,799 (64 games). The first two sets together scored 84.38% and the last two scored 80.86%. Both levels score higher as Red. The intervals describe variation across openings, and both extend past the upper targets.

Expert vs Hard reproduced all 256 previous games move for move. Under concurrent Mac load, 109 of 128 Ultimate pairs included a call lasting at least 2.8 seconds. The longest took 2.983 seconds. Compared with the prior timed run, 165 of 256 Ultimate histories and 232 outcomes matched. We kept every result. The score moved from 82.42% to 82.62%. Scheduling and the cooperative deadline can affect the last completed search depth.

## Fairy-Stockfish NNUE

The [reference](External.md) used build `ce5df4ae`, skill 20, one thread, a 16 MB hash table and the same [CC0 network](../../../Games/Board/Xiangqi/Weights.md). Scores are from the app player's perspective.

| Player | Fairy nodes | Games | W/D/L | Score | Paired 95% interval |
| --- | ---: | ---: | ---: | ---: | ---: |
| Expert | 1,000 | 64 | 48/4/12 | 78.13% | 69.5–85.9% |
| Ultimate | 1,000 | 64 | 59/2/3 | 93.75% | 88.3–98.4% |
| Ultimate | 5,000 | 16 | 4/6/6 | 43.75% | 25.0–65.6% |
| Ultimate | 10,000 | 8 | 2/1/5 | 31.25% | 12.5–50.0% |

The last two samples are small. All 64 Expert histories matched the previous run. These limited opponents do not measure full-strength Fairy or a person's chances of winning.

## iPhone 17 Pro Max

On a physical iPhone 17 Pro Max running iOS 27.3.1 (24C101), a signed Release harness timed 108 public Ultimate calls including a cold start. Median **1.151 s**, nearest-rank p95 **1.548 s**, maximum **1.737 s**. Every move was legal and matched the [previous device run](Xiangqi200K.md#iphone-17-pro-max), including five forced defenses.

A separate QA build raised only the node cap to 20 million to force the time cutoff. The six calls took 2.8003–2.8126 seconds including a cold start. All were legal and both required defenses were correct. The phone stayed at nominal temperature with Low Power Mode off in both runs. The clock is checked periodically, so a move can return after 2.8 seconds.

## Verification and reproduction

- Replayed all 664 scored games against the original rules at `d570577`. Verified openings, both seats and results. Of 462 applicable checkmate or stalemate endings, none gave the losing native player a way to avoid an immediate loss on its last move. This check does not measure deeper tactics.
- Rechecked the [archived experiment](XiangqiCC0.md#reproduce) covering 288 games. Both report and timing rejected the substituted neural controls. Timing matched all 64 frozen decisions. A separate six-game integration run also passed with the independently verified classical digest.
- Passed 244 Release tests across BoardKit (22), Xiangqi (34), Chess (23), Junqi (115) and BoardBenchmark (50), plus 130 app tests on a QA iPhone 17e simulator. The shared search reproduced all 16 Chess comparison histories. The peer driver completed 120 games across ten modes. The Junqi tools completed ten comparison games and checked 500,618 actions across all five variants.
- Follow [Expert reproduction](XiangqiExpert.md#reproduction) for the four native sets and Expert reference. Use the [Ultimate reference loop](Xiangqi200K.md) for the three Fairy budgets. Run at `ba8f8c5` with both resource bundles next to the executable. The recorded runs used one pair per invocation and up to 16 concurrent workers. For each pooled row, concatenate whole pairs in offset order and recompute the 5,000-sample paired interval. The benchmark's `Stats` and `Options.accepts` agreed with the independent calculations for every native row.

Release BoardBenchmark SHA-256 `7db9aba41d29ff48cbe1f6f6e5fb8472feeed5a29b026bd3d56cc8730d8a4e3c`.
