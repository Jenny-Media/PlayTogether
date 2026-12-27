# Board Games strength benchmark

Run from the repository root on macOS with Swift 6. This standalone package links the same six local game libraries as Board Games. It never launches the app or a simulator.

```sh
swift test -c release --package-path QA/BoardGames/Benchmark
swift run -c release --package-path QA/BoardGames/Benchmark BoardBenchmark --games all --pairs 1
swift run -c release --package-path QA/BoardGames/Benchmark BoardBenchmark --pairs 64
swift run -c release --package-path QA/BoardGames/Benchmark BoardBenchmark --games go9,star2 --match hard --pairs 32
swift run -c release --package-path QA/BoardGames/Benchmark BoardBenchmark --skip 128 --pairs 128 --output /tmp/board-holdout --check
```

Use a new output directory each time. The default six modes are chess, xiangqi, gomoku, go9, star2 and flip. Use `--help` for the full list. Larger Go boards take substantially longer. Run the game packages' tactical and rules tests separately with `swift test --package-path Games/Board/<game>`.

## Comparing changes

* Capture a baseline and candidate with the same compiler, opening generator, games, skip and pair count. Keep development and acceptance positions separate. `--skip` counts unique layouts from the start of the same deterministic sequence. Opening move orders that produce the same layout are counted once. Seeds identify starts within each mode. Use fresh ranges for future acceptance runs.
* Both bots play both sides from the identical state, including the Junqi deal. Deployed games use seeded legal deployments. Team partners share a difficulty and a result. In races with more than two seats, seat zero swaps levels with a rotating challenger. Other seats stay at Medium. Other winners are reported separately and split the points.
* Read W/D/L from the higher level's perspective. A win earns one point, a draw half and a loss zero. The seat scores split the higher level's results by who went first. The interval resamples whole opening pairs 5,000 times. Small samples or identical pair scores can produce misleadingly narrow intervals. These synthetic positions measure relative strength, not human ratings. Go bots accept the board score without marking dead stones.
* `--check` requires at least 32 distinct pairs and exits 1 if any selected matchup's lower 95% bootstrap bound is at or below 50%. Exit 2 indicates a run error, including a missing or rejected move, 2,000-decision safety cap, or failed save round trip. Inspect both seat scores and the gap as well. A very high score can signal too steep a step for players.
* `scores.json` includes per-opening results, counts and the 95th percentile time in milliseconds for each difficulty's move selection. Timing excludes applying moves and validating replays. These host measurements vary with system load. Measure battery, memory and latency separately on real devices.
* `replays.jsonl` contains the initial and final Codable games, seat assignments and outcome for each match. These are synthetic host saves, including any hidden Junqi pieces. The opponents themselves receive only their player views. Each finished game is decoded and compared to the original before counting it.
