# Go practice weights

The app bundles one offline network, `Sources/GoCore/g170e-b10c128.bin`. It replaces the earlier 4,124,446-byte six-block file. The Swift evaluator uses Apple's system Accelerate framework. No download, training, or engine installation is needed.

Medium, Hard and Expert use one root evaluation when local play would continue. Each takes the most likely legal action if its normalized weight among the shortlisted moves reaches the board's threshold. Otherwise it keeps the local choice. Ultimate uses the full search and cleanup logic. Easy does not evaluate the network.

## Provenance and redistribution

- David J. Wu's [training history](https://github.com/lightvector/KataGo/blob/v1.19.0/TrainingHistory.md) lists `g170e-b10c128-s1141046784-d204142634` as the extended ten-block network from the g170 run. Its internal header uses `g170-b10c128-s1141046784-d204142634` without the e. The training and data step counts match.
- The publisher identifies the [older g170 run as CC0](https://katagotraining.org/network_license/). [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) permits commercial copying and redistribution without a source disclosure or attribution condition. Retain this provenance and review any future replacement separately.
- The [upstream repository license](https://github.com/lightvector/KataGo/blob/v1.19.0/LICENSE) distinguishes engine code and external components. No engine source, binary, linked runtime, or third-party dependencies from that project are part of this implementation. QA runs the engine separately.
- Verified on 2026-12-27 against the [pinned compressed file](https://github.com/lightvector/KataGo/blob/v1.19.0/cpp/tests/models/g170e-b10c128-s1141046784-d204142634.bin.gz) in v1.19.0. Git blob ID `7dc3470c40f2d41b8bffdb5c772fe1698b080f79`. The 11,138,361 compressed bytes have SHA-256 `1a8e05a4ea3fca20dab79410cbb566c760767fcdd2fa0b701cfe259a84cc8b04`. Decompressing with `gzip -dc` gives the unmodified 12,003,218 bundled bytes, SHA-256 `49b75eacdfd8587fe153e6889070d509504750a45fda16105e67bf8c456148d4`.
- The [reference opponent](../../../QA/BoardGames/Benchmark/External.md) still uses the original six-block model and two visits. The comparison measures the combined change in parameters, features and search. It does not isolate the quality of the search implementation.

## Inference checks

The fixed version 8 evaluator reads ten 128-channel residual blocks with global context in blocks 5 and 8. The score and ownership heads help select legal endgame moves. The game library remains authoritative for legality and scoring. Ladder inputs use bounded local reading and may miss long or ko-dependent tactics. Area estimates come from the app's scoring rules.

The package tests compare predictions to independent `kata-raw-nn 0` output with the **ten-block** file, 7.5 komi, area scoring, positional superko and no suicide. Fixtures cover the empty 9×9 board, positions with move history on 13×13 and 19×19, and a ladder on 9×9. These checks are separate from competitive matches.
