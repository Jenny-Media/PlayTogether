# External benchmark results

The [Go Expert follow-up](GoExpert.md) supersedes the Go Expert results below.

December 27, 2026. The [local reference runner](External.md) played **6,912 games** across 12 configurations using the Swift game libraries at `608ad89` and the runner added in `6f3640c`, compiled in release mode with Apple Swift 6.4.4 on arm64 macOS. The same four levels played the same openings in both seats within each configuration. All runs skipped 14,336 distinct openings. The 32-pair samples use the first 32 openings of the corresponding 128-pair samples.

## Swift score in percent

Each cell covers twice the listed pair count. A win earns one point and a draw earns half. Both Chess and Xiangqi use 1,000 nodes per move. Fairy means Fairy-Stockfish. Rapfi uses its internal freestyle tables. KataGo uses the small g170-b6c96 network and two requested visits per move.

| Opponent | Pairs per level | Easy | Medium | Hard | Expert |
| --- | ---: | ---: | ---: | ---: | ---: |
| Chess · Fairy classical, skill 0.5 | 128 | 9.6 | 20.1 | 27.3 | 50.6 |
| Chess · Stockfish 19, skill 0 | 128 | 13.7 | 25.4 | 44.1 | 46.7 |
| Chess · Stockfish 19, skill 20 | 32 | 0.0 | 0.0 | 0.0 | 0.0 |
| Chess · Fairy NNUE, skill 20 | 32 | 0.0 | 1.6 | 0.0 | 0.0 |
| Xiangqi · Fairy classical, skill 0.3 | 128 | 6.3 | 15.0 | 31.1 | 43.6 |
| Xiangqi · Fairy NNUE, skill 20 | 32 | 0.0 | 1.6 | 0.0 | 0.0 |
| Gomoku · Rapfi, 10 nodes | 128 | 48.0 | 62.5 | 73.0 | 82.4 |
| Gomoku · Rapfi, 100 nodes | 128 | 12.5 | 8.2 | 21.9 | 24.0 |
| Gomoku · Rapfi, 1,000 nodes | 32 | 1.6 | 1.6 | 9.4 | 10.9 |
| Go 9×9 · KataGo | 32 | 0.0 | 0.0 | 0.0 | 0.0 |
| Go 13×13 · KataGo | 32 | 0.0 | 0.0 | 0.0 | 0.0 |
| Go 19×19 · KataGo | 32 | 0.0 | 0.0 | 3.1 | 10.9 |

* The classical Fairy settings separated the four levels in both games. Expert scored 50.6% in Chess (paired 95% interval 44.3–56.8%) and 43.6% in Xiangqi (37.3–49.8%). The two strongest Chess levels were closer against Stockfish at skill 0. These comparisons depend on the opponent.
* Rapfi at 10 nodes gave a useful range across the four levels. At 100 nodes Easy outscored Medium in this sample. Keep the seat breakdown and uncertainty when investigating that reversal. Expert scored 91.8% as Black and 73.0% as White against the 10-node opponent.
* Stockfish at skill 20 won all 256 games. The two full-skill Fairy NNUE runs produced one Swift win each. Those settings give little information about differences between adjacent levels.

## Mean Go margin in points

KataGo won all 512 games on 9×9 and 13×13. On 19×19, Swift won 9 of 256 games. Both Hard wins came as Black and all seven Expert wins came as White. The offline report recomputed the signed point difference from the final saves under the app's scoring rules. Values closer to zero indicate a smaller deficit.

| Board | Easy | Medium | Hard | Expert |
| --- | ---: | ---: | ---: | ---: |
| Go 9×9 | -79.2 | -74.0 | -62.8 | -63.0 |
| Go 13×13 | -126.6 | -131.7 | -108.5 | -107.4 |
| Go 19×19 | -282.6 | -250.5 | -210.6 | -197.6 |

All nine Swift wins ended after 95–118 actions including two passes and both score confirmations. KataGo passed first. The app accepts the area count without removing disputed dead stones, so interpret those wins under the app's scoring convention. Even the small network is too strong to rank the Swift levels reliably by wins. In particular the 9×9 point margins give little separation between Hard and Expert. Retain the [native paired comparisons](AllExpert.md) for product tuning, including the [six-player Chinese Checkers follow-up](StarSix.md). No external rating or 60–75% pass criterion is inferred from this table.
