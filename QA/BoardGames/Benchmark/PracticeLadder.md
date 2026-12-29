# Practice difficulty in Gomoku, Chinese Checkers and Junqi

December 28, 2026 · Swift 6.4.4 · arm64 macOS · Release

All 40 steps favored the higher level on the held-out openings, with
each paired 95% interval above 50%. **23 steps met the progression bands,
up from 15.** Medium and Hard account for the improvement. Expert and
Ultimate still need playtesting, especially in multiplayer games.
The initial setting remains Medium. These policies run offline in Swift.

## Adjacent levels

Each column shows the higher level's share of points against the preceding
level, before → after. Bold values miss the [progression bands](StrengthLadder.md#native-progression).
These are 70–85% for Medium and Ultimate and 65–80% for Hard and Expert.
The stretch goal for Ultimate is 75–85%. Only
two-player Chinese Checkers clears 75%, and it exceeds 85%.

| Higher level (%) | Medium | Hard | Expert | Ultimate |
| --- | ---: | ---: | ---: | ---: |
| Gomoku | 65.4 → 70.0 | 68.3 → 78.8 | 55.4 → 65.2 | 93.5 → 70.6 |
| Chinese Checkers · 2 | 70.0 → 79.6 | 67.1 → 72.1 | 70.8 → **86.2** | 100.0 → **87.5** |
| Chinese Checkers · 3 | 75.8 → 76.0 | 69.8 → 71.0 | 70.6 → 72.1 | 90.4 → **68.3** |
| Chinese Checkers · 4 | 67.1 → **68.3** | 59.8 → 68.3 | 67.9 → 70.2 | 80.8 → **58.5** |
| Chinese Checkers · 6 | 60.0 → **60.6** | 58.8 → 68.3 | 67.9 → **62.1** | 77.7 → **63.5** |
| Junqi Hidden | 64.0 → 74.6 | 60.1 → **64.1** | 65.1 → 68.9 | 88.2 → **65.4** |
| Junqi Open | 60.5 → 70.3 | 63.0 → **61.8** | 60.9 → 73.4 | 86.4 → 74.5 |
| Junqi Team Hidden | 64.5 → 77.9 | 64.8 → 66.8 | 73.0 → **57.6** | 85.5 → **68.9** |
| Junqi Team Open | 64.5 → 77.9 | 64.8 → 66.8 | 71.7 → **58.2** | 84.8 → 70.3 |
| Junqi Flip | 61.9 → **66.2** | 61.5 → 66.4 | 63.9 → **57.2** | 64.6 → **64.6** |

Medium reached its band in seven modes, up from two. Hard reached eight,
up from three. Expert reached five, down from seven. Ultimate reached
three in both builds. The largest remaining jumps are both in two-player
Chinese Checkers. The narrowest is Flip Expert over Hard. We kept Flip
Expert unchanged because even the original Ultimate scored just 64.6%
against it. No Ultimate policy was tuned.

## Direct matches against the previous level of the same name

Each revised player faced its counterpart at `856d9e7` with seats swapped.
The brackets give paired 95% intervals. This separates improvement in a
player from changes in the opponents on either side of it.

| Revised vs frozen (%) | Medium | Hard | Expert |
| --- | ---: | ---: | ---: |
| Gomoku | 59.2 [56.0, 62.5] | 68.3 [63.1, 73.3] | 82.1 [78.1, 86.0] |
| Chinese Checkers · 2 | 59.6 [54.2, 65.0] | 61.7 [55.8, 67.5] | 77.5 [72.5, 82.5] |
| Chinese Checkers · 3 | 62.7 [58.1, 67.1] | 70.0 [64.2, 75.6] | 74.8 [69.6, 80.0] |
| Chinese Checkers · 4 | 60.0 [55.0, 64.8] | 68.1 [63.5, 72.9] | 68.5 [62.5, 74.4] |
| Chinese Checkers · 6 | 50.2 [46.7, 53.8] | 65.2 [60.2, 70.2] | 56.2 [51.0, 61.7] |
| Junqi Hidden | 66.2 [63.0, 69.4] | 61.1 [57.0, 65.4] | 71.4 [67.9, 74.8] |
| Junqi Open | 59.8 [56.4, 63.1] | 69.6 [66.0, 73.2] | 80.9 [77.5, 84.0] |
| Junqi Team Hidden | 64.1 [60.5, 67.8] | 71.3 [67.6, 75.0] | 62.7 [59.8, 65.6] |
| Junqi Team Open | 64.1 [60.5, 67.8] | 71.3 [67.6, 75.0] | 63.3 [60.5, 66.0] |
| Junqi Flip | 53.9 [52.0, 56.1] | 56.4 [53.7, 59.4] | 50.0 [50.0, 50.0] |

Of the 29 changed players, 28 scored above 50% with the whole interval
above 50%. Six-player Medium was inconclusive in the main sample. A separate
720-pair check at offset 22,500 scored 53.3% [51.9, 54.8], with 318 wins,
one draw, 222 losses and 899 wins by other seats. This is a small gain.

### Gomoku

Medium gives more weight to open threes. Hard and Expert use the forcing
search after five placements with extra nodes for White. Black retains a
large advantage. Expert scored 91.25% as Black and 39.2% as White against
Hard. Against frozen Expert, the new Expert scored 71.25% as White. Against
100-node Rapfi it scored 18.75% as White, up from 6.25%. These are different
opponents on two different panels.

| Nodes per move | Easy | Medium | Hard | Expert | Ultimate |
| --- | ---: | ---: | ---: | ---: | ---: |
| 10 | 23.4 → 23.4 | 66.4 → 77.3 | 69.5 → 90.6 | 78.9 → 95.3 | 98.4 → 98.4 |
| 100 | 3.1 → 3.1 | 2.3 → 10.2 | 20.3 → 34.4 | 18.8 → 53.1 | 73.4 → 73.4 |
| 1,000 | 4.7 → 4.7 | 1.6 → 7.0 | 9.4 → 34.4 | 13.3 → 42.2 | 62.5 → 62.5 |

Rapfi played both colors against each level. All 384 Easy and Ultimate
replays matched across builds. Even the 1,000-node profile uses a small
budget. These results measure performance against those specific settings.

### Chinese Checkers

Medium keeps the back marbles moving. Hard looks for future jumps and,
with six players, predicts a full rotation. Expert compares continuations
after the intervening rivals move. Ultimate still forecasts opponents
using its original internal policies.

The counts below show wins / draws / losses / other winners for each
revised matchup. Easy won only one of the 240 six-player races against
Medium. Four more seats playing Medium took 187, which explains why
the paired score was just 60.6%.

| Players | Medium | Hard | Expert | Ultimate |
| --- | ---: | ---: | ---: | ---: |
| 3 | 125 / 0 / 0 / 115 | 151 / 0 / 50 / 39 | 168 / 0 / 62 / 10 | 163 / 0 / 75 / 2 |
| 4 | 88 / 0 / 0 / 152 | 121 / 0 / 33 / 86 | 149 / 0 / 52 / 39 | 137 / 0 / 96 / 7 |
| 6 | 52 / 0 / 1 / 187 | 108 / 0 / 20 / 112 | 112 / 0 / 54 / 74 | 128 / 0 / 63 / 49 |

### Junqi

Hard and Expert search visible replies in Open. Hard uses public flag
deductions and checks for exposed lines to the flag in Flip. In Hidden
and the two team games, Expert starts the existing reply search partway
through the game. The switch uses the public number of occupied squares.
Team Hidden and Team Open had identical results through Hard on these
deals. This does not establish equivalent play for all possible layouts.

In both team modes, Hard now prioritizes a guaranteed defense against
the next seat's lone flag attacker after checking for a winning flag
capture. The [Team Hard tests](Tests/BoardBenchmarkTests/TeamHardTests.swift)
replay two positions from Hard self-play. On seed 311 after 127 plies,
Hard trades a bomb instead of losing a platoon. On seed 426 after 98
plies, it removes the engineer that can take its flag and ignores the decoy.
Neither defense leaves an immediate winning reply in either mode.
Across seeds 1–512 per mode, the number of positions where Hard allowed
a certain flag loss that frozen Hard prevented fell from two to zero.
The same two deals triggered both variants. Human frequency is unknown.

The first Hidden Expert candidate drew 261 of 512 games against Hard.
In 158 draws the last six moves repeated the preceding six. Quiet routes
could cycle before enough pieces were removed to start the reply search.
Expert now asks the search to reconsider a repeated quiet route. It can
still choose that route if needed for defense.

That change alone cut draws to 39. Hidden Hard could still spend the
whole game maneuvering against a passive opponent. It now discounts
routes repeated since the last exchange and gradually removes its bonus
for quiet moves. A necessary defensive move stays available.

Two Hidden endgames exposed another problem. Defending the flag could
leave the last mobile piece open to capture. Medium and Hard now share
a check for immediate defeat across all publicly possible battle results.
It accounts for remaining rank counts, the board after the move and
the turn limit. A third position required checking the whole army at
once. Two attackers could each be the last engineer. At least one of
them must be strong enough to take the last platoon. The check now
asks whether any legal allocation avoids all winning replies together.
The [tactical suite](Junqi/README.md#hidden-positions) covers these three
deals from both sides in 1,096 checks including correlated layouts.

Each row below compares 256 pairs before and after adding the shared
check, using the same deals within a row. These are repeats. The main
tables above compare the frozen build with the final policies.

| Offset | Medium vs Easy | Hard vs Medium | Expert vs Hard | Expert vs Hard draws |
| --- | ---: | ---: | ---: | ---: |
| 22,140 | 72.9 → 77.1 | 62.9 → 62.5 | 70.0 → 70.0 | 1 → 1 |
| 33,280 (main) | 67.4 → 74.6 | 64.5 → 64.1 | 69.2 → 68.9 | 3 → 4 |
| 35,840 | 69.4 → 76.7 | 64.3 → 63.9 | 69.6 → 69.6 | 1 → 1 |

Hard vs Medium had no draws on any panel and remains just under 65%.
On the main panel Expert won 351, drew four and lost 157 against Hard.
Ultimate vs Expert still drew 80 games, up from 21 in the frozen build.

In the [Hidden Hard tests](Tests/BoardBenchmarkTests/HiddenHardTests.swift),
the player shuttling between 35 and 36 on seed 22 lost on ply 34 after
previously drawing on ply 240. Across seeds 1–128 the scripted player
prefers quiet moves in the rear. Draws without a Hard attack fell from
58 to zero. Hard won 101, drew 25 and lost two. On the same seeds in
Hard self-play, draws fell from 71 to zero and long cycles from 57 to
zero. A long cycle requires more than 40 consecutive matches of the
acting player's visible position and move at a fixed even period of
2–62 plies. These tests measure specific failure modes. How often they
arise in games against humans is unknown.

Open Medium, Hard and Expert now discount quiet moves that retrace a route
since the last exchange. A repeated move stays available for defense.
We checked for long cycles by comparing the full board and move with
those an even number of turns earlier (2 through 32), requiring more
than 40 consecutive matches for the same period.

* At offset 22,140, Expert vs Hard draws fell from 24 to 1 in 512 games.
  Eight of the original draws had long cycles. The remaining draw had
  none. Seeds 22,378 (Expert first) and 22,233 (Expert second) finished
  in 63 and 62 moves, respectively, instead of reaching 240.
* At offset 34,400, the previous candidate drew 30 games against Hard.
  The revised Expert won 376 and lost 136. Its score was 73.4% in each
  seat. Ultimate vs Expert draws dropped from 29 to 3. Neither matchup
  had a long cycle after the change. The remaining Medium vs Easy
  cycle disappeared. None of the 4,096 games at the two offsets met
  the long-cycle definition.
* The tables use the second set of deals for Open. On this set frozen
  Ultimate scored 86.4% against frozen Expert, above the band. It scored
  just inside the band on the original set, accounting for the change
  from 16 to 15 baseline steps in range.

The [Open regressions](Tests/BoardBenchmarkTests/OpenDuelTests.swift)
cover protected camp entry and two ways to immobilize the opponent.
Medium now checks threats after moving. On seed 1, repeating 35↔36
previously drew at ply 240. Medium now wins when the scripted player
continues with rear moves if the shuttle is blocked. In a separate
128-game rear-move test, draws fell from 28 to 10. One of the ten still
ended after more than 100 quiet plies.

Hard and Expert check for terminal replies before discarding quiet moves
and trades. The safety check agreed with the host rules for 1,400 legal
moves and 45,040 replies on 60 Open positions. In a diagnostic scan
of seeds 1–520 with Expert first, five avoidable immediate losses after
ply six fell to zero. Two of those five were regressions against the
frozen move at the same position. These samples do not measure frequency
in human games.

In Open Expert self-play on deals 1–800, two of 60,562 decisions on
`27d1cbe` allowed an immediate win that the frozen Expert avoided on the
same board. Both involved trades outside the reply shortlist. After
the fix, none of 60,795 decisions met that condition on the same deals.
The number of moves changed because some games played out differently.
On deal 671 with five plies left in a reconstructed game, the revised
Expert drew on ply 240 instead of losing on ply 237.

Flip Medium now uses legal moves to identify threats to the flag.
It blocks the exposed railway in both orientations of the locked
headquarters test. On the main panel it scored 66.2% against Easy,
up from 65.8%. Hard scored 66.4% against the revised Medium, down
from 67.2%. The mixed learner's score against Medium stayed at 37.5%.

Open Medium improved against frozen Medium from 57.8% to 59.8%. Hard
held at 69.6% against frozen Hard. Against each other, Hard scored
61.8% at 34,400 and 57.0% at 22,140, both below the 65% goal.

### Scripted players from a normal start

The [learner test](BeginnerTuning.md) rotated a simple player and a mixed
player through every seat on 32 seeds per mode at offset 22,140. The mixed
player uses Easy on about four moves in five and a simple rule otherwise.
For Junqi these are the first 32 deals at the original offset. They
overlap the repeat panels for Hidden and Open and the main panels for
Flip and both team modes. The other games start with the normal board.
Each build played 3,968 games at this offset, including 1,984 against
Easy. All Easy records matched across builds.

The mixed player's share against Medium went from 40.6% to 17.2% in
Gomoku, 9.4% to 0% in two-player Chinese Checkers and 44.5% to 26.6%
in Hidden. Neither build conceded a point to the mixed player in races
with three or more seats. Flip went from 40.6% to 37.5% and Open from
32.8% to 28.1%. Both team variants went from 40.6% to 42.2%. A learner
on a team also gets a Medium partner. These small samples describe one
scripted style. Human playtesting is needed to judge whether the new
default experience feels too demanding.

We also ran the first 32 deals of the main Hidden panel separately
(offset 33,280). In 64 games against Medium the mixed player scored
49.2% before and 27.3% after, compared with 44.5% and 26.6% at 22,140.
Immediately before the shared safety check, the corresponding scores
were 36.7% and 28.1%. The mixed player scored 28.9% on the additional
sample at 35,840 after the change.

## How to read the results

The [native CSV](PracticeLadder.csv) reports all four steps for each mode
and the three direct comparisons with the previous players. Scores count
a win as one point, a draw as half and a loss as zero. A race won by a
third player gives both compared seats half a point. In Junqi, seats 0
and 2 form one side and seats 1 and 3 form the other. Any teammate winning
earns the team a full point.

* `initial` covers the panel run before tuning, 64 pairs per mode at
  offset 9,660. The initial Rapfi panel used 16 pairs per level and
  setting at 14,336, a repeat of earlier openings. Together these account
  for 5,120 native games and 480 external games.
* `old` and `new` compare adjacent levels within the same build. Each build
  played 15,040 games. Both use 120 held-out pairs for Gomoku and
  each Chinese Checkers layout and 256 per Junqi mode. Hidden starts at
  offset 33,280 and Open at 34,400. Other modes start at 22,140.
  A pair plays the same start twice with sides
  exchanged. Seeds, initial positions, assignments and results were
  checked against the native replay logs. The benchmark validates legal
  play and a round trip of each final save.
* `peer` compares one revised level with its frozen counterpart on those
  same positions, another 11,280 games. The [Swift driver](Peers/main.swift) linked the
  game cores from `856d9e7` under separate module names and used the same
  opening generator, turn order and score calculation. Both rules
  implementations applied every move. The final positions had to agree
  after decoding. For teams, both partners play the side's policy.
  In multiplayer races the challenger rotates through the other seats.
  Extra seats use frozen Medium in these comparisons and the respective
  build's Medium in the adjacent tests.
* For Hidden and Open at 22,140, `repeatBase`, `trial` and `repeat`
  record the baseline, first candidate and final policies. `trialPeer`
  and `repeatPeer` compare the first and final candidates with the
  baseline at the same level. `reviewed` records the previous Open
  policy at 34,400 and the Hidden Hard matchups before the quiet-move
  fix at 33,280.
  `repeatReviewed` records those Hidden Hard matchups at 22,140.
  `extraReviewed` records them at 35,840, where `extra` contains all
  four final steps. `beforeSafety`, `repeatBeforeSafety` and
  `extraBeforeSafety` record the affected Hidden results at 33,280,
  22,140 and 35,840 after the quiet-move fix and before the shared check.
  `extraPeer` records the separate six-player Medium check.
  Altogether the CSV covers 78,128 games.
* The 95% intervals use 5,000 resamples of complete opening pairs after
  pooling the batches in seed order. They describe the score in each row.
  They do not measure the uncertainty of a change between rows. Small
  differences around the bands can move with different openings.
* The [Rapfi CSV](PracticeRapfi.csv) compares all five levels on 32 other
  pairs at 22,000 with four pairs per batch. The same external freestyle
  binary ran at 10, 100 and 1,000 nodes. The complete panels passed
  `ladder.py --verify`. An earlier candidate run ended with a Rapfi mutex
  error. After a protocol failure on the replacement run, we retained
  21 complete batches and ran the three remaining four-pair batches
  serially from scratch. No partial games entered the results.
* The unchanged levels matched on 1,008 sampled decisions. Each mode
  contributed 48 positions from the frozen Ultimate vs Expert logs
  (12 openings, sampled at the start, one third, two thirds and the last
  turn). The two builds agreed on Easy and Ultimate for all 480 positions
  and on Flip Expert for its 48 positions. These samples and the package
  tests run on macOS. Concurrent workers make the timings unsuitable for
  device performance claims.

## Repeat the comparisons

Build the release benchmark in separate checkouts of `856d9e7` and this
revision. The first candidate is `acedadc`. The first Hidden rerun uses
`7850c30`, which also provides the pre-fix Open comparison at 34,400.
The Open rerun uses `7c09ec4`. We replayed all four Hidden matchups at
22,140 and 33,280 on `ccfb63c` (4,096 games), then ran both Hidden Hard
matchups at 35,840 on `7c09ec4` and `ccfb63c` (2,048 games). The latter
build also reproduced all 960 Gomoku replays against Rapfi and supplied
the additional 512 Medium vs Easy games at 35,840 for the safety comparison.
The shared check in `db853bf` was tested on all four Hidden matchups
at all three offsets (6,144 games), plus the Hidden learner and peer
comparisons. The safety checks in `e9e804c` ran on all 6,144
Hidden and 4,096 Open games. The rerun used the same deals and seats,
and all 2,560 Ultimate vs Expert replays matched. We reran 1,024
learner games for these modes and all 43 cross-build rows.
For the Open Expert and Flip Medium fixes in `3a94e50`, we repeated
4,096 Open and 2,048 Flip games, 512 learner games and all 43
cross-build rows. One Ultimate vs Expert replay changed at 22,140 in
Open without changing its outcome. For the Team Hard fix in `db6d33b`,
we repeated the four adjacent matchups in each team mode at 22,140
(4,096 games). All 2,048 Medium vs Easy and Ultimate vs Expert replays
matched. Hard won one more game against Medium in each mode. Expert won
three fewer games against Hard in Team Hidden and the same number in
Team Open. We also reproduced all 43 cross-build rows (18,864 games).
Unaffected rows retain earlier results.
We repeated all 3,968 learner games at 22,140, 96 native Gomoku games
at 22,140 and 120 Rapfi games at 22,000 on the Open rerun build.
The learner records and game replays matched the earlier runs.
Run the following from each repository root with
[Rapfi configured separately](External.md).
The native command can run unsharded. To reproduce the smaller batches,
split each mode into contiguous groups of 12 pairs for Gomoku, 20 for
Chinese Checkers and 32 for Junqi, advancing the skip by the corresponding
count and using a fresh output path each time. Set `rapfi` to the
absolute path of the separate executable before running the ladder.

```sh
qa=QA/BoardGames/Benchmark
swift build -c release --package-path "$qa" --product BoardBenchmark
bench="$qa/.build/release/BoardBenchmark"
out=$(mktemp -d) || exit 1
"$bench" --games gomoku,star2,star3,star4,star6 --skip 22140 --pairs 120 --output "$out/races"
"$bench" --games teamHidden,teamOpen,flip --skip 22140 --pairs 256 --output "$out/junqi"
"$bench" --games hidden --skip 33280 --pairs 256 --output "$out/hidden"
"$bench" --games open --skip 34400 --pairs 256 --output "$out/open"
"$bench" --games hidden,open --skip 22140 --pairs 256 --output "$out/repeat"
"$bench" --games hidden --skip 35840 --pairs 256 --output "$out/extra"
"$bench" beginner --games gomoku,star2,star3,star4,star6,hidden,open,teamHidden,teamOpen,flip --from-start --skip 22140 --pairs 32 --output "$out/learner"
"$bench" beginner --games hidden --from-start --skip 33280 --pairs 32 --output "$out/learner-hidden"
"$bench" beginner --games hidden --from-start --skip 35840 --pairs 32 --output "$out/learner-extra"
export RAPFI="$rapfi"
python3 -B "$qa/ladder.py" "$bench" "$out/rapfi" --games gomoku --skip 22000 --pairs 32 --batch-pairs 4 --jobs 2
python3 -B "$qa/ladder.py" "$bench" "$out/rapfi" --games gomoku --skip 22000 --pairs 32 --batch-pairs 4 --verify --summary "$out/rapfi.csv"
```

| Executable | SHA-256 |
| --- | --- |
| Baseline | `8dbaa3ccb5d56aeccc63e9b74ae7496daf21c3b374b45bcdb4f69cf1502470ec` |
| First candidate | `199c5459f83144b72218a256f99ea325e65dba931e510ef62b7d7ea535e80fdf` |
| First Hidden rerun | `9a0dd0842c09d8769723fd3c67b64479439758d7fb83b99f56d8c486fb16f832` |
| Open rerun | `00e193f4c30d201f0ae6440d07e025e34e59cf83c343b2371b72fed7b2435b3c` |
| Hidden Hard rerun | `836ec60e8ec741e6edacc9e2833ba070659ed180b14cf9a53791498134eb7bfd` |
| Hidden shared safety check | `018659aa1291da696b0e409d376681be7a8a864b6932dea9c459786df1b45690` |
| Hidden and Open reply checks | `b2a557c83e1fb2a91d58f2de12644db10ef3c8c01e3934e3e41378070c2fc8ee` |
| Open Expert and Flip Medium fixes | `9c6db26cfde8ea137a964461934e32fe10c4a4436fd9d70df90bcf7bb5756e8f` |
| Rapfi | `9bfc22c4457088687c2194c3829198981f1c2b7a0f73c43ddc4e1d28f20fc912` |

### Cross-build comparisons

Run these commands from the checkout containing [Peers](Peers) with
the listed commits available locally. The script builds the players
from Git archives in empty directories and records both revisions in
`revisions.txt`. It shares unchanged BoardKit sources, the benchmark's
opening generator and its scoring code. The verifier checks all 43
same-level rows (18,864 games), including the first candidate's rows.

```sh
qa=QA/BoardGames/Benchmark
out=$(mktemp -d) || exit 1
bash "$qa/Peers/build.sh" "$out/current" 3a94e502ce896e6cdde14330237153f631ae6704
bash "$qa/Peers/build.sh" "$out/trial" acedadc603de14c770ed7b5f0055eb6d5620f029
python3 -B "$qa/Peers/verify.py" "$out/current/peers" "$out/trial/peers" --jobs 3
"$out/current/peers" hidden 256 33280 hard
swift test -c release --package-path "$qa" --filter 'HiddenHardTests|OpenDuelTests'
bash "$qa/Junqi/build.sh" "$out/tactics"
"$out/tactics/junqi"
"$out/tactics/junqi" --duel-prototype open
```
