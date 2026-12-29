# Xiangqi Ultimate search budgets

December 29, 2026 · [Xiangqi ladder](XiangqiLadder.md) at `073c6ce` · Release

**Choose 200K nodes for a three-second move limit on the iPhone 17 Pro Max.** It scored 78.1% against the current 40K Ultimate and stayed below three seconds in all 102 timed searches. The longest took 1.740 seconds. The [subsequent adoption](Xiangqi200K.md) adds the 2.8-second search deadline and tests the integrated 200K player.

## Phone timing

Each row measures search time on the same 48 positions on a physical iPhone 17 Pro Max running iOS 27.3.1 (24C101). We required **every** measured search to finish in under three seconds. The 95th percentile uses the nearest rank.

| Nodes | Median | p95 | Slowest | At least 3 s |
| ---: | ---: | ---: | ---: | ---: |
| 40K | 0.218 s | 0.249 s | 0.255 s | 0/48 |
| 200K | 1.156 s | 1.484 s | 1.707 s | 0/48 |
| 320K | 2.017 s | 2.456 s | 3.059 s | 1/48 |
| 480K | 3.071 s | 4.084 s | 4.454 s | 27/48 |

We rotated the order of the budgets on each position. The sample included 16 openings after 4–5 plies, 16 middlegames after 32–33 plies and 16 later positions after 90–91 plies, balanced between Red and Black to move.

A second run alternated 200K and 320K on 48 more positions. We chose two slow, distinct native searches from each of the 24 games at offsets 14,336–14,337 against 40K and Fairy 5K across all three candidates and both colors. Host load can influence which positions this selects. We then took the five-ply opening where 320K missed the limit and tested it six more times per budget.

| Nodes | Additional 48 median | p95 | Slowest | Six repeats at least 3 s | Slowest repeat |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 200K | 1.155 s | 1.539 s | 1.740 s | 0/6 | 1.336 s |
| 320K | 2.005 s | 2.531 s | 2.989 s | 6/6 | 3.115 s |

The 320K opening took 3.066–3.115 seconds on the retries. The repeated misses demonstrate a reproducible slow position. They do not estimate how often that position arises in play.

All 300 phone choices matched an independent Mac run of the same positions with the original search. Both phone runs used the regular thermal and time limits, stayed in the nominal thermal state and had Low Power Mode off. Timing excludes UI work and one-time model loading (7.6 ms and 6.4 ms). A single device sample cannot guarantee a hard limit on other hardware or under load. The normal search guard allows eight seconds. A strict product deadline would require an earlier cutoff and separate validation.

## Playing strength

The Mac played 176 games. Each cell gives the native player's score and wins/draws/losses. A draw earns half a point. Both sides played each four-ply opening. The native and Fairy 5K columns used offsets 14,336–14,343. The Fairy 1K and 10K columns used the first four openings. These are [previously used openings](XiangqiLadder.md).

| Native | vs 40K (16) | vs Fairy 1K (8) | vs Fairy 5K (16) | vs Fairy 10K (8) |
| ---: | ---: | ---: | ---: | ---: |
| 40K | — | 100.0% (8/0/0) | 25.0% (4/0/12) | 0.0% (0/0/8) |
| 200K | 78.1% (9/7/0) | 100.0% (8/0/0) | 53.1% (6/5/5) | 31.3% (2/1/5) |
| 320K | 81.3% (10/6/0) | 100.0% (8/0/0) | 62.5% (9/2/5) | 50.0% (3/2/3) |
| 480K | 78.1% (9/7/0) | 100.0% (8/0/0) | 53.1% (7/3/6) | 18.8% (1/1/6) |

200K gained 4½ points in 16 games over 40K against Fairy 5K. At 1K even the control won every game. At 10K, 200K earned 2½ points in eight games. The 320K candidate had the highest observed scores against 40K, Fairy 5K and Fairy 10K, but exceeded the phone limit. The 480K candidate tied 200K against 40K and Fairy 5K while missing the deadline on more than half the mixed positions.

See [scores by color and opening-pair intervals](XiangqiBudgets.csv). The intervals use 5,000 bootstrap resamples of whole opening pairs. With just four or eight pairs per opponent, close scores and even sweeps are weak evidence for a ranking beyond these openings.

### Controls

- Each candidate changed only the requested node limit in the native Swift search. The control used the existing Ultimate entry point. All players used the same [CC0 network](../../../Games/Board/Xiangqi/Weights.md). Fairy-Stockfish NNUE `ce5df4ae` ran at skill 20 with one thread and a 16 MB hash table. Each engine counts work differently. The external results apply to these reference settings.
- Concurrent builds caused timeouts in a pilot run. All 33 completed pilot games reproduced move for move. We excluded the pilot and restarted the entire Mac tournament with a 90-second wall-clock guard for every native search, rejecting results within 10 ms of that guard. The slowest host search was 22.743 seconds. Only the phone runs determined latency eligibility.
- We verified all 176 game histories with the original rules, checked every opening and seat, and matched all eight 40K vs Fairy 1K controls move for move against archived results.
