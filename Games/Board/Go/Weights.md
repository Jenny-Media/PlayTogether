# Go Ultimate weights

The only third-party AI artifact in the app is `Sources/GoCore/g170.bin`. It contains David J. Wu's [g170-b6c96-s175395328-d26788732](https://github.com/lightvector/KataGo/blob/master/TrainingHistory.md) trained parameters, including their original model header. Board Games loads them offline with its Swift evaluator using Apple's system Accelerate framework. The Swift package copies the file into its resource bundle.

## Provenance and redistribution

- The publisher identifies the [g170 run as CC0](https://katagotraining.org/network_license/). [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) permits commercial copying and redistribution without a source disclosure or attribution condition. Keep this provenance with the project and verify any future replacement separately.
- The [upstream repository license](https://github.com/lightvector/KataGo/blob/v1.19.0/LICENSE) distinguishes engine code and external components. No engine source, executable, build system, linked runtime, or bundled dependencies from that project are incorporated. The app uses independently implemented Swift inference and search. QA invokes engines as separate processes.
- This model is a fixed input to the local reference comparison too. The two Go opponents share trained weights. Report this when interpreting their scores.
- Verified on 2026-12-27. [Pinned compressed artifact](https://github.com/lightvector/KataGo/blob/v1.19.0/cpp/tests/models/g170-b6c96-s175395328-d26788732.bin.gz) SHA-256 is `f5d32604e3675c480c7c8f6aa579a1ea857135628a0afccc8fa56330fbacd38d`. Decompression with `gzip -dc` yields 4,124,446 bytes, SHA-256 `2bcc7c4daac6e33e9b9f5f8a427e1536b50aa705cfdb7fe21bffacbcdbfc7242`. No conversion, model download at runtime, or training is required.

## Implementation scope

The network uses the app's current area estimate and liberty counts. The ladder and historical ladder inputs are zero. The native search uses win/loss and policy predictions, including pass. It ignores auxiliary score and ownership outputs. All moves go through the normal positional superko, capture and suicide checks. Players retain the usual scoring review and resume controls.
