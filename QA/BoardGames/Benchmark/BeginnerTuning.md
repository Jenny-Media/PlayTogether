# Practice tuning for new players

December 27, 2026 · Baseline [beginner evaluation](Beginner.md) at `978326c`

These historical Chess scores predate the [en passant correction](PracticeDefense.md#chess-beginner-benchmark). The newer panel uses the current Easy policy for the mixed learner.

Practice still starts on **Medium** and remembers each game's selected level. Easy Chess now takes more risks once it has a four-pawn material lead. Easy Chinese Checkers limits early combinations and still takes winning routes. Gomoku changes how Black develops on Easy and Medium, and how both colors defend on Medium. Easy Go adjusts contact on 9×9 and early in 13×13. The 19×19 learner advantage changed sides between normal and benchmark openings, so that board stays unchanged. There are no changes to Xiangqi, Junqi, Hard, Expert, Ultimate, rules, saves or scoring.

## How much more forgiving is Easy?

Scores below are points earned by a **fixed mixed learner**, as a percentage. Each cell shows before → after. The learner earns one point for winning and half a point for drawing. In a race the learner gets zero for losing to any rival. Each column uses 128 seeds per mode and rotates the learner through every seat. Everyone else plays Easy.

| Mode | Normal start | Second set of normal starts | Benchmark openings |
| --- | ---: | ---: | ---: |
| Chess | 15.4 → 39.1 | 13.7 → 35.4 | 18.8 → 32.2 |
| Chinese Checkers · 2 | 18.0 → 22.3 | 19.1 → 24.2 | 20.3 → 33.0 |
| Chinese Checkers · 3 | 3.9 → 33.9 | 6.8 → 33.1 | 12.5 → 27.6 |
| Chinese Checkers · 4 | 7.0 → 21.1 | 7.6 → 19.3 | 8.0 → 24.7 |
| Chinese Checkers · 6 | 8.5 → 18.1 | 5.8 → 16.8 | 4.9 → 17.3 |

On the first 256 Chess games, wins increased from 14 to 28, draws from 51 to 144, and losses fell from 191 to 84. Most of the gain came from draws. In multiplayer Chinese Checkers the new scores approach an equal share of wins (33%, 25% or 17%). Medium remains very difficult in those races. On the original normal starts the mixed player still won only one game across all three multiplayer formats. The simpler single-jump player won none against Easy. Playtesting should check whether new players can recognize jump chains.

## Does the learner's color still matter?

Each pair shows Black / White scores for the same learner. Normal starts are especially relevant for the first game. Benchmark openings test whether the effect holds after several moves.

| Opponent | Normal before | Normal after | Second normal before | Second normal after | Openings before | Openings after |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Gomoku Easy | 62.5 / 7.0 | 62.5 / 60.2 | 57.8 / 8.6 | 57.8 / 53.1 | 53.1 / 24.2 | 53.1 / 55.5 |
| Gomoku Medium | 54.7 / 7.8 | 38.3 / 36.7 | 50.0 / 8.6 | 34.4 / 26.6 | 36.7 / 14.1 | 35.2 / 13.3 |
| Go 9×9 Easy | 14.1 / 81.3 | 46.1 / 55.5 | 12.5 / 77.3 | 46.1 / 60.9 | 24.2 / 68.8 | 49.2 / 60.9 |
| Go 13×13 Easy | 29.7 / 38.3 | 38.3 / 38.3 | 25.0 / 45.3 | 37.5 / 45.3 | 22.7 / 48.4 | 39.8 / 48.4 |

Gomoku Medium still favors the learner playing Black on preset openings. Go 9×9 is harder for the simple player, whose original normal-start score fell from 47.7% to 35.9%. Go 13×13 remains sensitive to playing style. Medium Go was unchanged, including its 37.5 / 18.0 split on the first normal 13×13 panel and 31.3 / 30.5 on preset openings. Go 19×19 Easy previously gave 31.3 / 18.8 from normal starts and 28.1 / 44.5 from benchmark starts.

These are responses to specific policies. For example, using the **new** Easy policy inside the mixed learner yields 22.7 / 60.2 against Gomoku Easy on normal starts. A player who copies Black's new spread-out opening can lose the first-move advantage. Ask new players to try both colors before drawing conclusions about human difficulty.

## Adjacent levels

All nine affected comparisons scored in the 60–75% target range over 14,848 games. Each score belongs to the higher level. The ladder includes a half point when a Chinese Checkers bystander wins. That is why the six-seat ladder and the learner's chance of winning the whole race answer different questions.

| Mode | Higher vs lower | Pairs | Score | Higher first | Higher second |
| --- | --- | ---: | ---: | ---: | ---: |
| Chess | Medium vs Easy | 256 | 69.7 | 72.5 | 67.0 |
| Chinese Checkers · 2 | Medium vs Easy | 1,024 | 73.3 | 76.6 | 69.9 |
| Chinese Checkers · 3 | Medium vs Easy | 1,024 | 74.8 | 75.8 | 73.7 |
| Chinese Checkers · 4 | Medium vs Easy | 1,024 | 66.9 | 67.5 | 66.4 |
| Chinese Checkers · 6 | Medium vs Easy | 1,024 | 61.2 | 62.5 | 60.0 |
| Gomoku | Medium vs Easy | 1,024 | 71.7 | 74.6 | 68.8 |
| Gomoku | Hard vs Medium | 512 | 66.5 | 71.5 | 61.5 |
| Go 9×9 | Medium vs Easy | 1,024 | 61.3 | 56.0 | 66.6 |
| Go 13×13 | Medium vs Easy | 512 | 64.2 | 62.9 | 65.4 |

The first 512 pairs gave 59.6% on 9×9 and 75.5% in three-player races. Extending those panels with the next 512 pairs gave the results above. Both are close to a target boundary. The Go gaps of 10.6 and 2.5 percentage points are within 15. For regression coverage, all 54 final replays matched the baseline byte for byte across Chess, Gomoku, all three Go sizes and all four Chinese Checkers layouts. That sample used two Expert vs Hard opening pairs at offset 19 and one Ultimate vs Expert pair at offset 37 per mode.

## Method and reproduction

The [standard beginner command](Beginner.md#reproduce) uses the current Easy policy for most mixed decisions. For the matched comparisons above, a separate QA build supplied the old `computerMove(difficulty: .easy)` from `978326c` only to the learner on its non-simple turns. The opponents used the build under test. We verified that the mixed and simple players produced identical records against every unchanged Medium opponent across the paired panels. Both builds played the same 41,216 games each, including the simple player and the steady Easy control on benchmark openings. The normal starts used offsets 0 and 2,600 with `--from-start`. Benchmark openings used offset 1,400. Deterministic positions can repeat under different learner seeds. Human win rates remain unmeasured.

To reproduce the ladder from the repository root, use a Release build at `f7c0104`. Every comparison starts at distinct opening offset 3,200. The batches below combine the same consecutive pairs used in the report.

```sh
swift build -c release --package-path QA/BoardGames/Benchmark
bench=QA/BoardGames/Benchmark/.build/release/BoardBenchmark
out=$(mktemp -d)
"$bench" --match medium --games chess --skip 3200 --pairs 256 --output "$out/chess"
"$bench" --match medium --games star2,star3,star4,star6,gomoku,go9 --skip 3200 --pairs 1024 --output "$out/medium"
"$bench" --match medium --games go13 --skip 3200 --pairs 512 --output "$out/go13"
"$bench" --match hard --games gomoku --skip 3200 --pairs 512 --output "$out/hard"
```
