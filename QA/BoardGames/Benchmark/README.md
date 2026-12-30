# Board Games strength benchmark

The [external strength ladder](StrengthLadder.md) measures all five levels against 19 reference settings. Its native progression checks cover all 15 modes.

See the [Gomoku, Chinese Checkers and Junqi results](PracticeLadder.md) for the latest middle-level comparisons.

The [Junqi tactical suite](Junqi/README.md) checks endgames and compares a candidate with frozen Ultimate and Expert opponents. See the [Hidden redesign results](Junqi/Results.md), [team rotation checks](Junqi/TeamRotation.md), [team mobility reruns](Junqi/TeamMobility.md) and [team safety checks](Junqi/TeamSafety.md).

The [Hidden Junqi Ultimate comparison](JunqiUltimateDefense.md) covers blocked pieces and guaranteed flag defenses.

The [earlier results](ImmediateReplies.md) cover the shared Chess and Xiangqi search, reduced budgets in Xiangqi and Junqi Expert defending the flag in Hidden and Open. The [previous checks](PracticeDefense.md) cover Junqi defense, expired searches in Junqi and Go, and the Chess learner’s en passant captures. The [previous comparison](LastReveal.md) covers Junqi’s last known piece and external engine names. The [endgame results](EndgameReview.md) cover immediate wins, Flip endgames and report validation.

See the [previous matched results](PracticeReview.md) for Junqi flag captures, the move limit, Go scoring edits and historical benchmark checks. See the [earlier tactical results](UltimateTactics.md) for Go after a pass, Gomoku threats, Junqi attacks and benchmark verification. The [previous comparison](ReviewFollowup.md) covers Xiangqi Expert, Junqi railway threats, Gomoku defense and Go model validation. The [earlier corrections](UltimateCorrections.md) cover Go superko inputs, Junqi recapture risk and Gomoku defense under thermal limits.

Go comparisons from Medium through Ultimate require the native weights in `GoCore_GoCore.bundle` beside the executable. Native, beginner and external runs check the model checksum and load the evaluator before playing. Missing or invalid weights produce exit code 2 without creating a result folder. Easy-only external runs and offline report verification remain available without the weights.

Run from the repository root on macOS with Swift 6. This standalone package links the same six local game libraries as Board Games. It never launches the app or a simulator.

See the [practice tuning results](BeginnerTuning.md) for the current Easy and Medium changes. Use the [original beginner evaluation](Beginner.md) to check how often simpler play can compete with Easy and Medium, including normal starts and multiplayer fields. The [Junqi Flip and Gomoku follow-up](Defense.md) records the first Ultimate adjustments for those games.

The [Xiangqi follow-up](XiangqiReview.md) repeats the adjacent and reference matchups after the deadline change, including iPhone timings. The [Xiangqi Expert results](XiangqiExpert.md) cover both adjacent steps with Ultimate at 200K. The [initial Xiangqi ladder](XiangqiLadder.md) measures Medium, Hard and Expert against each other and Fairy-Stockfish NNUE. The [200K adoption results](Xiangqi200K.md) cover the current Ultimate search and 2.8-second deadline. The [Ultimate budget comparison](XiangqiBudgets.md) tests 200K, 320K and 480K nodes against 40K and Fairy, with timings on an iPhone 17 Pro Max. The [Xiangqi CC0 benchmark](XiangqiCC0.md) compares the bundled Ultimate evaluator with its predecessor and Fairy-Stockfish NNUE. Keep `XiangqiCore_XiangqiCore.bundle` beside the executable for Xiangqi Medium through Ultimate. The runner rejects a missing or invalid model before creating the output folder.

The optional [external benchmark](External.md) plays all five levels against separately installed local engines. Its [reference scores](ExternalResults.md) are independent of the native progression checks. See [Go Ultimate against KataGo](GoUltimate.md) and the [six-game Ultimate report](Ultimate.md) for earlier measurements. Keep new acceptance ranges separate from the development and validation positions in these reports.

```sh
swift test -c release --package-path QA/BoardGames/Benchmark
swift run -c release --package-path QA/BoardGames/Benchmark BoardBenchmark --games all --pairs 2
swift run -c release --package-path QA/BoardGames/Benchmark BoardBenchmark --check
swift run -c release --package-path QA/BoardGames/Benchmark BoardBenchmark --match expert --pairs 128 --check --check-target
swift run -c release --package-path QA/BoardGames/Benchmark BoardBenchmark --games go9,star2 --match hard --pairs 32
swift run -c release --package-path QA/BoardGames/Benchmark BoardBenchmark --games all --match ultimate --skip 11776 --pairs 32 --check --check-target --output /tmp/board-repeat
```

The default run uses 128 distinct starts per game and plays 6,144 games across 24 matchups. Use the two-pair command for a quick smoke test. See [four-level calibration](AllExpert.md) and the [six-player Chinese Checkers update](StarSix.md) for measurements and limitations. Earlier runs cover [Chess and Xiangqi Expert](Expert.md), [color and difficulty calibration](Calibration.md) and the [original baseline](Results.md).

Every mode includes Medium vs Easy, Hard vs Medium, Expert vs Hard and Ultimate vs Expert. Use `--match expert` to select only Expert vs Hard or `--games all` for all 15 modes (60 comparisons across the full ladder).

Use a new output directory each time. The default six modes are chess, xiangqi, gomoku, go9, star2 and flip. Use `--help` for the full list. Larger Go boards take substantially longer. Run the game packages' tactical and rules tests separately.

```sh
for game in Chess Xiangqi Go Gomoku Star Junqi
do
  swift test -c release --package-path "Games/Board/$game" || exit 1
done
```

## Choosing openings

The commands above are repeatable checks. For a matched comparison, use the same compiler, opening generator, modes, skip and pair count for the baseline and candidate. Both builds play the same openings.

For a fresh validation, reserve an unused range **for each mode** before tuning. Record the mode, generator revision, `--skip`, `--pairs` and purpose. Check earlier reports and local runs, including development trials and external matches. A run uses the zero-based offsets from `skip` through `skip + pairs - 1`. With the same generator, an interval overlaps a previous run if they share even one offset. If the generator changed, compare the actual layouts.

For example, [the first external comparison](ExternalResults.md) already used 14,336–14,463 in Chess, Xiangqi and Gomoku and 14,336–14,367 on each Go size. Higher offsets also appear in [Go Expert](GoExpert.md), [Ultimate](Ultimate.md), [Go Ultimate](GoUltimate.md) and the [defense follow-up](Defense.md). Reusing these ranges is useful for regression checks. Label the results as repeats.

Xiangqi also used offsets 16,512–16,543 for the [CC0 ladder validation](XiangqiLadder.md). The [Expert follow-up](XiangqiExpert.md) used 17,024–17,055 and 17,120–17,151.

The [middle-level comparison](PracticeLadder.md) used 9,660–9,723 in Gomoku, all Chinese Checkers layouts and all Junqi modes, 22,000–22,031 in Gomoku, 22,140–22,259 in Gomoku and Chinese Checkers, 22,140–22,395 in Junqi, 22,500–23,219 in six-player Chinese Checkers, 33,280–33,535 and 35,840–36,095 in Hidden Junqi and 34,400–34,655 in Open Junqi. Hidden Hard regression tests also use seeds 1–128. Reserve other ranges for independent checks.

All three Go sizes have also used offsets 26,624–26,655 in the [Go validation](ReviewFollowup.md#go). [Team Hidden](UltimateTactics.md#additional-team-hidden-checks) has used 23,520–24,543, 27,648–28,671 and 30,720–31,743. [Both Junqi team modes](Junqi/TeamRotation.md) have also used offsets 47,000–47,255, 48,000–48,255 and 49,000–49,255. Reserve different ranges for the next independent check.

`--skip` counts distinct layouts. Different move orders reaching the same board count once. The generator stops with an error if 50,000 seeds do not yield enough distinct positions. Beginner runs with `--from-start` vary learner seeds on the normal starting board.

## Comparing changes

* Both bots play both sides from the identical state, including the Junqi deal. Deployed games use seeded legal deployments. Team partners share a difficulty and a result. In races with more than two seats, seat zero swaps levels with a rotating challenger. Other seats stay at Medium. Other winners are reported separately and split the points.
* Read W/D/L from the higher level's perspective. A win earns one point, a draw half and a loss zero. The seat scores split the higher level's results by who went first. The interval resamples whole opening pairs 5,000 times. Small samples or identical pair scores can produce misleadingly narrow intervals. These synthetic positions measure relative strength. Human difficulty needs separate playtests. Go bots accept the board score without marking dead stones.
* `--check` requires at least 32 distinct pairs and exits 1 if any selected matchup's lower 95% bootstrap bound is at or below 50%. Exit 2 indicates a run error, including a missing or rejected move, 2,000-decision safety cap, or failed save round trip. Inspect both seat scores and the gap as well. A very high score can signal too steep a step for players.
* `--check-target` requires at least 32 pairs and a higher-level score of 60–75% inclusive through Expert. Ultimate vs Expert requires at least 75% with no upper limit. It checks the point estimate. Combine it with `--check` to also require statistically clear progression. Either check can fail independently.
* `--max-go-gap 15` checks each selected Go matchup for an absolute difference of at most 15 percentage points between the higher level's Black and White scores. Use an integer from 0 to 100 with at least 32 pairs. This optional check is independent of the other checks. All checks return exit code 1 on failure and still write the scores. Use at least 128 pairs when possible. The difference is more variable than the paired mean.
* `seatDifference` in JSON is first score minus second score, recorded as a fraction. Its 95% interval resamples the within-opening differences. A negative value favors White in Go. The terminal shows percentage points. These are relative scores against the adjacent level, so they do not estimate the advantage of moving first between equally skilled humans.
* `scores.json` includes per-opening results, counts and the higher level’s median and maximum plus the 95th percentile time in milliseconds for each difficulty's move selection. Timing excludes applying moves and validating replays. These host measurements vary with system load. Measure battery, memory and latency separately on real devices.
* `replays.jsonl` contains the initial and final Codable games, seat assignments and outcome for each match. These are synthetic host saves, including any hidden Junqi pieces. The opponents themselves receive only their player views. Each finished game is decoded and compared to the original before counting it.
