# Xiangqi practice weights

The [Fairy-Stockfish network list](https://fairy-stockfish.github.io/nnue/) identifies the Pikafish developers as the authors of the Xiangqi network dated October 31, 2025. Their [published terms](https://github.com/official-pikafish/Networks#nnue-license) explicitly place the Fairy-Stockfish Xiangqi weights under [CC0](https://creativecommons.org/publicdomain/zero/1.0/). This exception is specific to the Fairy-Stockfish weights.

- Original [release](https://github.com/fairy-stockfish/Fairy-Stockfish-NNUE/releases/tag/xiangqi-c07e94a5c7cb) and [network file](https://github.com/fairy-stockfish/Fairy-Stockfish-NNUE/releases/download/xiangqi-c07e94a5c7cb/xiangqi-c07e94a5c7cb.nnue)
- Bundled file `Sources/XiangqiCore/xiangqi-c07e94a5c7cb.nnue`, unchanged, 11,261,932 bytes
- SHA-256 `c07e94a5c7cbeae443ed79a8fa412875d833a7f8e04333815e39729c59d52e11`

The app uses its Swift rules and tactical search with a native Swift evaluator. It does not include either external engine or the standard Pikafish network. Medium through Ultimate share these weights. The first request validates the size and digest, then decodes shared immutable weights. Scratch storage is local to each evaluation. If resources are missing or invalid, each level falls back to its [previous rules or search](README.md). The benchmark requires a valid model for every run that uses Medium through Ultimate, including the beginner comparison.

For the reference positions, matched games, device tests and reproduction instructions, see the [initial Ultimate experiment](../../../QA/BoardGames/Benchmark/XiangqiCC0.md) and [current level comparison](../../../QA/BoardGames/Benchmark/XiangqiExpert.md).
