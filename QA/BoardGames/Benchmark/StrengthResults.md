# Five-level practice results

December 28, 2026 · Swift 6.4.4 · arm64 macOS · Release

Chess and Xiangqi gained the most against the classical references.
In Go, 9×9 showed the clearest improvement against two-visit KataGo.
The three middle Go levels still lost most reference games. Ultimate
remains a large step above Expert, especially in Go. A human playtest
is still needed to assess the difficulty labels.

## Native progression

Each percentage is the higher level's share of points against the previous
level. Bold values fall outside the [proposed bands](StrengthLadder.md#native-progression).
The [seat scores and paired 95% intervals](ProgressionResults.csv) include the
first 19×19 trial and the Chess and Xiangqi results before the defense fix.

| Game | Medium / Easy | Hard / Medium | Expert / Hard | Ultimate / Expert |
| --- | ---: | ---: | ---: | ---: |
| Chess | 82.8% | **84.4%** | **89.1%** | **92.2%** |
| Xiangqi | **88.3%** | **85.2%** | **90.6%** | **86.7%** |
| Go 9×9 | 71.9% | **61.7%** | 75.0% | **100.0%** |
| Go 13×13 | 75.0% | 67.2% | 79.7% | **100.0%** |
| Go 19×19 | 81.2% | 72.7% | **82.8%** | **100.0%** |

Eight of 20 point estimates are in band. The internal test uses both seats per
opening, scores a draw as half a point and bootstraps whole pairs 5,000 times.
Every lower 95% bound exceeds 50%. A clean sweep in a finite sample
does not establish a perfect player.

Three steps exceeded a 15 percentage point Go color difference. On 9×9,
Medium scored 62.5% as Black and 81.2% as White against Easy. Expert against
Hard favored Black on 13×13 (89.1% vs 70.3%) and 19×19 (95.3% vs 70.3%).
The paired gap intervals are in the CSV. The last two exclude zero.

### What changed

* Chess Medium uses the former three-ply Hard search. Xiangqi Medium
  evaluates legal recaptures and resolves mate and repetition on the played
  history. Both games use the existing tactical search on Hard and Expert
  with nominal limits of 1,100 and 5,500 nodes. Ultimate keeps 48,000 for
  Chess and 40,000 for Xiangqi. All three levels share the fallback below.
* Go keeps the local policy as a fallback. On turns where it would play,
  one evaluation can replace its choice if the best legal action's share of
  the shortlisted policy reaches the threshold. Medium, Hard and Expert use
  0.82 / 0.69 / 0.60 on 9×9, 0.92 / 0.68 / 0.61 on 13×13 and
  0.90 / 0.56 / 0.46 on 19×19. Ultimate keeps its full search and its
  existing response to a pass. The thresholds describe move preference.

### Chess and Xiangqi defense

The search previously kept the first candidate even after finding a reply
that won immediately against it. The revised search reuses the positions
from the first pass, tries known winning replies first where legal and
distinguishes a proven loss from an unfinished check. It retains a verified
defense when a deeper iteration runs out of time or nodes. A tight budget
can still expire before any move is fully checked.

* The [Chess](../../../Games/Board/Chess/Tests/ChessCoreTests/ChessResultsTests.swift)
  and [Xiangqi](../../../Games/Board/Xiangqi/Tests/XiangqiCoreTests/XiangqiGameTests.swift)
  tests restore six positions with just one defense. All six found it on
  Hard, Expert and Ultimate and with explicit limits of 137, 275, 550, 687
  and 1,100 nodes. These are simulated search limits on macOS.
* One example came from the original Expert vs Hard Xiangqi game at seed
  12,455 with Expert playing Black. After 46 plies, Hard played 5040 and
  Black mated with 9293. Replaying that position with the fix gave 6472,
  the only move that prevented an immediate loss, at all five limits.
  Each digit pair gives the zero-based row and column. In the new match,
  Expert still won, at ply 56 instead of 48.
* Both builds also defended all 45 continuations from the
  [earlier Xiangqi test](ImmediateReplies.md#xiangqi-ultimate) at each of
  137, 275, 550, 687, 1,100, 1,375, 2,750, 5,000, 5,500, 10,000, 20,000
  and 40,000 nodes. The positions are related and cannot establish the
  frequency of missed defenses against humans.

We also checked the last two plies of games ending in checkmate or Xiangqi
stalemate where the loser was a native Hard, Expert or Ultimate player.
For each such finish we checked whether any alternative on the loser's
last turn survived every legal reply. Combining native and external games,
the earlier panel had one avoidable finish in 425, at seed 12,455. The
latest had zero in 417. This check cannot detect a threat the opponent
missed or losses forced several turns earlier.

### Sample sizes

* The first build used 32 pairs for each cell starting at offset 8,768.
  We also played the next 32 for Xiangqi Medium and Hard and for Hard and
  Expert on all three Go sizes. The initial comparison covers 1,792 games.
* On 19×19, Hard scored 51.6% over 64 pairs, too close to Medium. We changed
  the policy thresholds for Hard and Expert and repeated the affected
  matchups on the same openings (320 games). Hard rose to 72.7% against
  Medium. Expert rose from 72.7% to 82.8% against Hard, with a wider
  difference between colors. Medium and Easy were unchanged in this revision.
* After the defense change we repeated all eight Chess and Xiangqi matchups
  with the same openings, seat assignments and sample sizes (640 games).
  All outcomes matched, including 62 games where the moves changed.
  All 192 Medium vs Easy replays were identical. The table shows the
  latest scores for each game.
* The first 32 pairs were reserved before tuning. The extensions were chosen
  after the first results. Treat all these ranges as used. Development also
  used openings near the start of the sequence, including 0–35 and 64–79.
  Do not use any of these samples for a new independent claim.

## Reference matches

The [ladder](StrengthLadder.md) ran all five levels, with 12 opening pairs
(24 games) per cell at offset 14,336. Those openings are repeats from earlier
work. The baseline covers 2,280 games. A second run covered 1,920 games in
the changed modes. A further 360 games check the revised 19×19 player.
After the defense change we repeated all 840 Chess and Xiangqi games.
The [per-setting CSV](StrengthResults.csv) includes every panel, W/D/L,
scores by seat, batch size and mean signed Go margin.

Comparing the two most recent Chess and Xiangqi runs, Chess Hard fell
from 70.8% to 54.2% against Stockfish skill 0. Xiangqi Hard rose from
64.6% to 87.5% against Fairy skill 0.3. Even unchanged Medium moved by
up to 8.3 percentage points in Chess. Treat these small samples as
regression checks. They do not establish a general strength change.

Scores below are percentages from baseline → latest. Gomoku was measured once.
Chess and Xiangqi used 1,000 nodes at the listed skill. Fairy means
Fairy-Stockfish with classical evaluation. Rapfi settings are nodes and
KataGo settings are visits. Each row stands alone. Strength across games
or different engine families cannot be compared by number.

| Game | Reference | Easy | Medium | Hard | Expert | Ultimate |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Chess | Stockfish 0 | 14.6 → 12.5 | 22.9 → 52.1 | 37.5 → 54.2 | 64.6 → 91.7 | 100.0 → 100.0 |
| Chess | Stockfish 3 | 0.0 → 0.0 | 4.2 → 8.3 | 6.2 → 8.3 | 0.0 → 20.8 | 77.1 → 45.8 |
| Chess | Stockfish 8 | 0.0 → 0.0 | 0.0 → 0.0 | 0.0 → 14.6 | 0.0 → 12.5 | 50.0 → 37.5 |
| Chess | Fairy 0.5 | 6.2 → 6.2 | 12.5 → 37.5 | 27.1 → 47.9 | 54.2 → 97.9 | 95.8 → 95.8 |
| Xiangqi | Fairy 0.3 | 0.0 → 0.0 | 14.6 → 50.0 | 29.2 → 87.5 | 60.4 → 100.0 | 100.0 → 100.0 |
| Xiangqi | Fairy 1 | 0.0 → 0.0 | 12.5 → 29.2 | 35.4 → 60.4 | 25.0 → 100.0 | 95.8 → 95.8 |
| Xiangqi | Fairy 4 | 0.0 → 0.0 | 4.2 → 12.5 | 8.3 → 47.9 | 12.5 → 75.0 | 91.7 → 91.7 |
| Go 9×9 | KataGo 1 | 0.0 → 0.0 | 0.0 → 0.0 | 0.0 → 0.0 | 0.0 → 4.2 | 100.0 → 100.0 |
| Go 9×9 | KataGo 2 | 0.0 → 0.0 | 0.0 → 0.0 | 0.0 → 0.0 | 0.0 → 4.2 | 87.5 → 87.5 |
| Go 9×9 | KataGo 12 | 0.0 → 0.0 | 0.0 → 0.0 | 0.0 → 0.0 | 0.0 → 0.0 | 91.7 → 91.7 |
| Go 13×13 | KataGo 1 | 0.0 → 0.0 | 0.0 → 0.0 | 0.0 → 0.0 | 0.0 → 0.0 | 91.7 → 95.8 |
| Go 13×13 | KataGo 2 | 0.0 → 0.0 | 0.0 → 0.0 | 0.0 → 0.0 | 0.0 → 0.0 | 87.5 → 87.5 |
| Go 13×13 | KataGo 12 | 0.0 → 0.0 | 0.0 → 0.0 | 0.0 → 0.0 | 0.0 → 0.0 | 79.2 → 83.3 |
| Go 19×19 | KataGo 1 | 0.0 → 0.0 | 0.0 → 0.0 | 4.2 → 0.0 | 8.3 → 0.0 | 95.8 → 100.0 |
| Go 19×19 | KataGo 2 | 0.0 → 0.0 | 0.0 → 0.0 | 8.3 → 4.2 | 4.2 → 0.0 | 91.7 → 91.7 |
| Go 19×19 | KataGo 12 | 0.0 → 0.0 | 0.0 → 0.0 | 0.0 → 0.0 | 0.0 → 0.0 | 75.0 → 83.3 |
| Gomoku | Rapfi 10 | 20.8 | 50.0 | 62.5 | 75.0 | 100.0 |
| Gomoku | Rapfi 100 | 0.0 | 0.0 | 20.8 | 27.1 | 75.0 |
| Gomoku | Rapfi 1000 | 0.0 | 0.0 | 12.5 | 8.3 | 75.0 |

### Go point margins at two visits

Positive numbers favor the native player. An average across all games
retains information when a level scores zero wins. The app uses area
scoring with 7.5 komi, without players agreeing to remove dead stones.

| Board | Easy | Medium | Hard | Expert | Ultimate |
| --- | ---: | ---: | ---: | ---: | ---: |
| Go 9×9 | -78.1 → -78.1 | -70.5 → -61.8 | -61.0 → -49.8 | -59.5 → -41.2 | 8.6 → 8.6 |
| Go 13×13 | -137.7 → -137.7 | -137.9 → -135.4 | -94.2 → -100.1 | -103.9 → -106.3 | 14.9 → 14.9 |
| Go 19×19 | -278.8 → -278.8 | -245.9 → -243.9 | -205.4 → -213.8 | -213.4 → -202.6 | 25.8 → 25.8 |

On 13×13, both Hard and Expert lost ground on mean margin. On 19×19,
Expert's deficit narrowed by 10.8 points but it went from one win to zero.
Hard lost an additional 8.4 points on average. Better separation against
Medium did not translate into an across-the-board gain against KataGo.

### Interpretation and reproduction

Easy, the default selection (Medium), scoring and the bundled weights
are unchanged. We compared Easy and Ultimate on the three Go
sizes. All 144 two-visit control games matched their baseline replays.
One- and twelve-visit games sometimes diverged first on the reference
engine's turn. The panel used different batch sizes before and after, which
changes process restart points. Use the two-visit setting as the primary
Go comparison. Keep batching fixed on future panels. The UCI engines also
vary at reduced skill. Before the defense fix, the unchanged Chess Ultimate
moved from 50.0% to 22.9% against Stockfish skill 8. A single win moves
a cell by 4.17 points.

Use the [run instructions](StrengthLadder.md) with the [reference
builds](External.md). We used 12 pairs and the ladder's default batching
for the baseline, then 12 pairs with `--batch-pairs 2` for each rerun.
Use `--games go19 go13 go9 chess xiangqi` for the first rerun,
`--games go19` for the second and `--games chess xiangqi` for the defense
rerun. The Swift reporter verified replay hashes,
opening sequences, seats, legal endings and outcomes. Native scores pool
the individual opening pairs after matching each seed to the controls.
We ran games concurrently, so these results do not measure device latency.

### Local binary identities

The listed revisions identify the Swift sources for each benchmark binary.
The baseline used the new Python driver with the original Swift executable.
External executables and reference networks remain outside the app.

| Binary | SHA-256 |
| --- | --- |
| Baseline a25b350 | `e92c7f9a1c173550d1241fcd552221b8aa676e1f7ae7d9be8906b6d56779bd96` |
| First pass 86def48 | `506d0e383ef196a4d0b53e73e6cee90fb162ab606593377b1c9d9bc3e6e8ca3d` |
| 19×19 revision 26e0b34 | `c32d010ce665ae574c2733d7fad95e09500f14e94fb8808836ceb1118fa2db59` |
| Defense 81d1dc3 | `9f30bdc84dc02604b7391c2174514248fd4b4595010ca5c53c3cbf9238a62d95` |
| Stockfish | `8eed61129d1493c5d1f2fd9323f0c54c47ac49319911fbde18c6b9c87e8b13c5` |
| Fairy | `c61126f88d8cbcf8e4036bbdac56aa69f03c9d23114b16d4ea234ed6eb88038e` |
| Rapfi | `9bfc22c4457088687c2194c3829198981f1c2b7a0f73c43ddc4e1d28f20fc912` |
| KataGo | `84a6475ae33278ad160900ca2367cc84d0a204c14d500c6ecf7db11fc6b293ab` |
