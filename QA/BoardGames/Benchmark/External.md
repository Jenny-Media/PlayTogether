# External opponents for Board Games

Use this optional macOS command to compare Easy, Medium, Hard, Expert and Ultimate against fixed local opponents. The [first results](ExternalResults.md) include both low search budgets and stronger configurations. Keep using the [native suite](README.md) for the progression targets and for Junqi and Chinese Checkers. None of the adapters supports those two games.

## Run a comparison

Build from the repository root with Swift 6. The package and tests require no engines. The examples assume trusted executables and weights installed separately on a private Mac. Set the shell variables to the corresponding local paths. Use a fresh output directory for each run.

These examples reuse the [original opening sets](ExternalResults.md). For new validation, [reserve unused openings for each mode](README.md#choosing-openings) and change the offsets below.

For Xiangqi Medium through Ultimate, including the default five-level run, keep `XiangqiCore_XiangqiCore.bundle` beside `BoardBenchmark`. The Swift model is bundled independently of the external engine’s `--network` option.

For Go Medium through Ultimate, including the default five-level run, keep the native `GoCore_GoCore.bundle` beside `BoardBenchmark`. The runner checks those weights separately from the six-block network passed to KataGo.

```sh
swift test -c release --package-path QA/BoardGames/Benchmark
bench=QA/BoardGames/Benchmark/.build/release/BoardBenchmark
"$bench" external --help
out=$(mktemp -d) || exit 1

"$bench" external --game chess --engine stockfish --binary "$stockfish" \
  --skill 0 --nodes 1000 --pairs 128 --skip 14336 --output "$out/chess"
"$bench" external --game xiangqi --engine fairy --binary "$fairy" \
  --skill 0.3 --nodes 1000 --pairs 128 --skip 14336 --output "$out/xiangqi"
"$bench" external --game gomoku --engine rapfi --binary "$rapfi" \
  --nodes 10 --pairs 128 --skip 14336 --output "$out/gomoku"
for game in go9 go13 go19; do
  "$bench" external --game "$game" --engine katago --binary "$katago" \
    --network "$go_net" --visits 2 --pairs 32 --skip 14336 --output "$out/$game"
done
"$bench" external report "$out"/*/ > "$out/scores.csv"
```

Use `--level expert` to select one level. All five are included by default. Use `--level ultimate` for the strongest policy. For a fast compatibility check, use `--pairs 1 --skip 0`. The default sample is 32 pairs at offset zero. The default search budgets are 1,000 nodes or four visits. Use the explicit settings above for the initial budgets and sample sizes.

## Check the Go Ultimate targets

Run `"$bench" external check-go "$out/go9"` on an Ultimate-only run. Use
one board size per invocation. Targets are at least 75% wins on 9×9, 65%
on 13×13 and 60% on 19×19. Exit 0 means the point estimate meets the
target, 1 means it fell short and 2 means the evidence was invalid.

Provide one run or several contiguous ranges covering 32–5,000 distinct
openings. For example, runs of 16 pairs at offsets 16,384 and 16,400
can be checked together. The command validates the replay outcomes, both
seats, the exact opening sequence, KataGo version, two visits, thread count,
network hash, fixed symmetry and consistency of the engine binary across
runs. Check the binary hash against the prior panel separately. The 95%
interval resamples whole pairs across the combined range. Never average
percentiles or confidence limits from separate runs.

## Keeping runs together

Both `external report` and `external check-go` require an engine `binarySHA256` of exactly 64 lowercase hexadecimal characters, including for legacy runs. This checks the format. Compare the digest to the trusted executable separately.

The saved `name` must match the selected engine’s protocol identity, including when reading a legacy folder. For example, a Chess run labeled `fairy` with the name `Stockfish 19` fails with exit 2 before any CSV is printed. The live adapter and the report loader use the same name checks. They allow version changes. The Go target check separately requires the specified KataGo version.

Before emitting any CSV rows, the loader checks that the settings match a supported single-threaded profile. It rejects invalid budgets, incompatible options and unrecognized network hashes with exit 2. Stockfish and Rapfi use no separate network. Fairy-Stockfish may use the listed network for its game. KataGo requires the listed Go network and a visit count. Historical KataGo reports without the symmetry field can still be inspected individually with `--allow-legacy`. They cannot pass the fixed-symmetry target check.

Keep `scores.json` and `replays.jsonl` from the same run together. New results include `nativeSHA256` for the running BoardBenchmark executable and `replaySHA256` for the exact replay bytes. Both commands verify the replay digest before scoring. `external report` lists each build separately in the CSV. `external check-go` requires one native build across all pooled batches. Build once and use that executable for the entire comparison. Rebuilding can change the binary digest even from the same source.

Runs recorded before these fields were added are rejected by default. To inspect one historical folder, use `external report --allow-legacy RUN_FOLDER` or `external check-go --allow-legacy RUN_FOLDER`. The output marks the run as `legacy-unverified`. It still has to pass the opening, legality and score checks. Historical runs cannot be pooled. Neither flag bypasses a missing field in a partially recorded pair of hashes or a replay digest mismatch.

## Tested builds

| Opponent | Build and configuration |
| --- | --- |
| [Stockfish 19](https://github.com/official-stockfish/Stockfish/releases/tag/sf_19) | Official universal macOS binary with embedded NNUE. Use integer skill 0 through 20. |
| [Fairy-Stockfish](https://github.com/fairy-stockfish/Fairy-Stockfish/tree/ce5df4ae1f763a748e367b42ed15516fa589fbb2) | Build in its own checkout with `make -C src build ARCH=apple-silicon COMP=clang largeboards=yes nnue=no`. The runner selects Chess or Xiangqi and defaults to classical evaluation. Pass `--network` for NNUE. Fractional skill is supported by this version. |
| [Rapfi 250615](https://github.com/dotb1ue/rapfi/tree/250615) | Release build of the Rapfi CMake project with NEON and dot product enabled. Use the built-in evaluation tables. Keep `config.toml` out of the launch and executable directories. The runner uses freestyle Gomocup on a 15×15 board. |
| [KataGo 1.19.0](https://github.com/lightvector/KataGo/tree/v1.19.0) | Release build with Eigen 3.4.0 on CPU. The runner supplies GTP configuration, positional superko, area scoring, no suicide and 7.5 komi. It disables pondering and resignation. Both sides accept the app's score after two passes, with no manual dead-stone edits. |

Use the same binary and search settings to compare revisions. Every engine uses one search thread and resets at the game boundary. Both UCI engines use 16 MiB hash and skill 20 by default. Search budgets are engine-specific requests and can be exceeded. Reduced skill can randomize decisions. Fixing the openings does not guarantee identical results.

The [Go Expert follow-up](GoExpert.md) fixed the neural network orientation for KataGo. The runner now disables random board symmetries and sets both the search and network seeds to `BoardBenchmark`. Look for `nnRandomize=false` in the JSON or CSV when comparing runs. Older reports omit this setting and used the engine default. Rerun the baseline with the same settings as the candidate.

## Weights and distribution

These commands exchange moves with a separate local process. Keep the reference executables, engine source and external weights outside the app, repository and result archive. The Go package contains one separately reviewed [CC0 network](../../../Games/Board/Go/Weights.md) for its own Swift implementation. The native Ultimate player uses ten blocks. Keep the reference on its original six-block network. There is no runtime download. Use trusted local builds and review their licenses before changing how they are used or shared. See the [GPLv3 private-use terms](https://github.com/official-stockfish/Stockfish/blob/sf_19/Copying.txt) and the [KataGo license](https://github.com/lightvector/KataGo/blob/v1.19.0/LICENSE).

The runner checks the following SHA-256 values before launching with an external network. Stockfish uses its own embedded evaluation. The default Pikafish weights are excluded. The [Pikafish network terms](https://github.com/official-pikafish/Networks#nnue-license) separately identify the CC0 exception for Fairy-Stockfish Xiangqi. The Go model is from the [g170 series](https://katagotraining.org/network_license/).

| External network | SHA-256 |
| --- | --- |
| [Fairy Chess](https://github.com/official-stockfish/networks/blob/master/nn-3475407dc199.nnue) | `3475407dc19973ea44467678634cce023d620e419770c111cc8937fe6689ec87` |
| [Fairy Xiangqi](https://github.com/fairy-stockfish/Fairy-Stockfish-NNUE/blob/xiangqi-c07e94a5c7cb/xiangqi-c07e94a5c7cb.nnue) | `c07e94a5c7cbeae443ed79a8fa412875d833a7f8e04333815e39729c59d52e11` |
| [KataGo g170-b6c96](https://github.com/lightvector/KataGo/blob/v1.19.0/cpp/tests/models/g170-b6c96-s175395328-d26788732.bin.gz) | `f5d32604e3675c480c7c8f6aa579a1ea857135628a0afccc8fa56330fbacd38d` |

## Reading the results

* Every level plays each distinct opening twice with seats exchanged. All outcomes and scores are from the Swift player's perspective. Wins count one, draws half and losses zero. First seat means White in Chess, Red in Xiangqi and Black in Go or Gomoku.
* The app's game libraries decide legality and the result, including repetition. Each game must survive a save round trip. Invalid moves, missing evaluation confirmations, timeouts and abnormal exits fail the run. A partial replay file without `scores.json` is incomplete.
* `scores.json` identifies the opponent, hashes, requested budget, sample, seat scores, W/D/L, 95% paired bootstrap interval and p95 decision times. External timing includes protocol traffic and move conversion. It is a host measurement.
* `replays.jsonl` contains one synthetic game per line with its seed, level, native seat, initial and final saves and result. Both `external report` and `external check-go` regenerate the declared distinct openings and check both seats, game configuration, move history, results and aggregate scores. Use the same opening generator as the original run.
* Each game must continue for 1–2,000 decisions after the opening. Resignations and agreed draws are invalid. Go allows only placements and passes followed by two score approvals after consecutive passes. Marking and resuming are outside this benchmark. The CSV includes the mean signed Go margin including komi. Negative means Swift finished behind.
* The interval resamples complete openings. If every game is lost, the bootstrap collapses to zero. That describes the sample only. Compare levels against the same named profile and keep the adjacent-level checks independent. These scores do not establish a human Elo or Go rank.
