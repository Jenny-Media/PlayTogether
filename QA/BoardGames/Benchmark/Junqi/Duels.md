# Phase 6 two-player Ultimate

The Open and Hidden policies are opt-in. The active player
projection is the only game input to either search. Neither policy sees
the live host, the deal generator, the opposing projection or the name
of the benchmark opponent. The match timer includes the projection and
the decision. Oracle checks take place afterwards.

## Open

Both armies are public after deployment. Reconstruct the branch from the
recorded opening in starting-seat order and replay the public moves. Reject
a branch unless its entire projected view matches. Play every candidate
through the simulator and take an immediate win, including immobilization.
Exclude moves that allow a one-turn loss if any alternative survives. If
all choices lose, use the full set so the search can still return a move.

The search reserves up to 4,096 transitions to find a first verified
move even if the refinement deadline has expired. This work counts in the
reported total. It stops on task cancellation. An interruption before
establishing a safe choice can still leave the static positional move if
the bounded scan runs out. This fallback uses Expert's positional scores
directly so it cannot start a separate practice search with a new budget.
The simulator checks actual battle results, mobility and
the move cap. A deeper selective negamax search extends captures and
flag defenses by up to two plies. It uses at most seven regular plies,
12,800 search nodes before power and thermal reductions, and publishes
only complete iterations. Deeper search ordering and width are heuristic.

## Hidden

Start with the existing public-rank solver's move. It makes one pass over
legal moves and considers enemy ranks supported by public observations.
This short pass is part of the timer. Its move remains available when the
simulation budget expires. A known flag capture needs no sampling.

Draw 24 legal worlds, reduced to 16 under low power or serious or critical
heat. Replay each one and check the player projection. If an opponent is
on a flag approach, first probe the possible defending ranks on that
square. Use the same worlds for all legal moves. In each world the
simulator checks each opposing reply until a winning one is found or all
are exhausted. This includes quiet moves. It is a conservative damage
estimate in that world. An actual opponent may lack the knowledge to
choose such a reply.

Wins and losses receive equal weight across samples. The positional
estimate uses a bounded preference for stronger pieces that have moved
or won attacks, traced through public events. No possible rank is excluded
on this basis. A movement route, target distance, camp safety, captures
and repetition contribute to the estimate. This is a heuristic prior,
with no claim of calibrated probabilities.

Only a complete batch can replace the incumbent. Use the differences
between moves on the same sampled deals to check that the leader is
distinguishable from the alternatives. Require a gap greater than one
estimated standard error, or a similarly clear gain in terminal results
against the incumbent. Otherwise keep the public-rank solver's move.
This threshold is a stability heuristic for correlated samples. The
paired intervals reported for actual game outcomes are a separate test.

### Guarding a change of move

The comparison at `42fb5e5` could miss an engineer reply or a layout
where blocking the opponent's last exit would win. Some samples also
overvalued an attack on a well-defended square. A sweep of 256 random
streams per position under normal and critical budgets found 20 failures
in 15,360 decisions. Four exposed the last mobile piece, five missed
immobilization, and eleven chose the bad recapture.

Starting at `652968d`, the simulation proposes a change only after a
complete batch. The public-rank solver checks that proposal against
the ranks still possible after each distinct combat result. It retains
the original move if it could capture a flag or immobilize the opponent.
For immobilization, a single consistent assignment must be able to
put mines on every opposing unit with an exit outside headquarters.
It also protects a certain capture with no winning reply or recapture
when enough moves remain to exploit the gain.

The solver vetoes an attack certain to lose its attacker alone or a
proposal that permits an immediate winning reply. For a surviving
piece, estimate exposure by adding each enemy origin's fraction of
supported rank copies that can remove the mover. This includes trades
and counts only engineers on routes that require one. Keep the original
move at one or more full attackers' worth of exposure. This material
threshold is a heuristic. The fractions are correlated and do not
represent independent probabilities. The rule can pass up a useful
sacrifice. It protects changes to the incumbent, with no guarantee that
the incumbent itself is optimal.

## Reproduction

From the repository root on macOS, with Swift 6, Python 3 and the local
frozen revision available, run the following commands in Bash. They
repeat used deals. Choose other seeds for future independent validation.

~~~sh
set -e
lab=QA/BoardGames/Benchmark/Junqi
out=$(mktemp -d)
bash "$lab/build.sh" "$out/tactics"
bash "$lab/build.sh" "$out/duel" --duel-match
bash "$lab/build.sh" "$out/team" --team-match
"$out/tactics/junqi" --duel-prototype open
"$out/tactics/junqi" --duel-prototype hidden
TEAM_MATCH_BINARY="$out/team/team-match" DUEL_MATCH_BINARY="$out/duel/duel-match" \
    python3 -B "$lab/test_compare.py" -v
python3 -B "$lab/compare.py" "$out/duel/duel-match" 46101 128 "$out/open" \
    --duel-prototype --variant open --jobs 3
python3 -B "$lab/compare.py" "$out/duel/duel-match" 46501 128 "$out/hidden" \
    --duel-prototype --variant hidden --jobs 10
~~~

The duel match build pins both opponents to
`229a151d79b3ec268d788bdfb314c7d77577d7bc`. It requires an explicit mode.
The older default driver keeps its original opponents. Hidden uses a
separate SplitMix64 stream seeded with `0x4455454C00000000` plus the
public ply. Each mode uses distinct deployments and plays each one in
both seats against both opponents. A draw counts as half a win. The
point targets are 55% against frozen Ultimate and 80% against Expert.
The 95% intervals resample whole pairs 5,000 times with seed 109.

## Development checks

Open reused 45,001–45,008, scoring 11/16 against Ultimate and 15/16
against Expert. Hidden reused 45,001–45,024 and scored 32 wins, four
draws and 12 losses against Ultimate (70.83%) and 41 wins in 48 games
against Expert (85.42%). Exclude the entire 45,001–46,024 historical
range and previous development batches from new validation.

The initial Open fallback missed 18 of the 60 rotated checks before
any search. In Hidden, unguarded sample prefixes could miss an escape
or a blockade. An alternate stream also chose 27→32 in the recapture
case at the end of the batch. Expanding that batch alone changed the
set of misses. These trials motivated the bounded Open scan and the
Hidden comparison against the incumbent.

## Tactical checks at `42fb5e5`

Open replays the 30 positions in public play with both starting seats.
The host found eight immediate wins, 44 positions with at least one
avoidable loss and eight other positions. It checked 45,040 legal replies.
All 60 positions passed with normal, low-power, serious and critical
budgets, zero refinement and an expired budget. The longest of the
240 timed searches took 328 ms.

Hidden passed all 30 positions across 2,777 legal, indistinguishable
deployments. The suite checks the match stream in four power modes,
ten other streams under normal and critical budgets, and an expired
budget. The host checks every distinct resulting move on the related
deployments. A new search on each swapped layout with the match
stream reproduced the original choice. The longest of the 720 timed
searches took 242 ms.

Additional interruption checks cancelled both policies on both starting
seats after requested delays of one and five milliseconds. All eight
cancelled tasks suppressed the result. With roughly three milliseconds
left, Open returned a completed first iteration in both tests and Hidden
retained the tactical move during the first batch. All four were legal.
These are simulated thermal states on a Mac. Device timings may differ.

## Open fallback after the practice rebalance

At `db853bf` the 60 Open positions passed at nominal, low power, serious
and critical settings, with 45,040 host replies checked. In a separate
instrumented build we counted visits to `JunqiTactics.search` on opening
seeds 1–32 with an expired critical budget. The practice search had added
6,131 nodes at `c3155db`. The static fallback added zero. Both runs
reported 2,129 simulator transitions. Stopping refinement at zero on
the revised build also used no practice search and returned the same
decisions as the expired budget.

We repeated the 128 paired Open deployments below with five workers.
Against frozen Ultimate the prototype won 182, drew six and lost 68
(72.27%). Against frozen Expert it won 240 and lost 16 (93.75%).
All 14,514 candidate decisions completed the safety stage. The scores
and transition total matched the earlier run. This prototype is
separate from the active practice opponent.

## Original Open validation

Seeds 46,101–46,228. The 128 unique deployments did not repeat a deal
from the 64-deal development file.

| Frozen opponent | Wins / draws / losses | Score | Paired 95% interval | Seats 0 / 1 |
| --- | ---: | ---: | ---: | ---: |
| Ultimate | 182 / 6 / 68 | 72.27% | 66.80–77.54% | 71.48% / 73.05% |
| Expert | 240 / 0 / 16 | 93.75% | 91.02–96.48% | 92.97% / 94.53% |

Both scores passed. A separate frozen replay rebuilt every deployment
and verified every move and result. Across 14,514 candidate turns it
found no missed immediate wins or avoidable one-reply losses. The six
draws reached the 240-ply limit. One game ended with 123 consecutive
moves without a battle. Search does not guarantee a forced win.

All decisions completed the safety stage. The 203,193,364 simulator
transitions include checking replies and deeper search. The median,
p95 and maximum were 162, 290 and 893 ms with three match workers and
other jobs on a shared Mac. One worker repeated a middle decision from
each deal, alternating seats and opponents, and the ten slowest calls.
All 138 choices and work counts matched. Median time for the middle
decisions was 152 ms. The slowest of the ten repeats took 199 ms.

## Earlier Hidden validation at `42fb5e5`

Seeds 46,301–46,428. All deployments were unique. None repeated an
opening from the 64-deal development file or the Open validation.

| Frozen opponent | Wins / draws / losses | Score | Paired 95% interval | Seats 0 / 1 |
| --- | ---: | ---: | ---: | ---: |
| Ultimate | 168 / 3 / 85 | 66.21% | 60.94–71.48% | 60.94% / 71.48% |
| Expert | 230 / 0 / 26 | 89.84% | 86.33–93.36% | 88.28% / 91.41% |

Both scores passed. Against Ultimate, seat 1 did better on 41 pairs,
seat 0 on 28, and 59 were even. The 10.55 percentage point difference
has a paired 95% interval of −1.95 to +22.66 points. This leaves open
both a real advantage and little difference. The gap against Expert
was 3.13 points (−4.69 to +10.94). The Open seat difference was
1.56 points against each opponent, with intervals spanning zero.

The independent replay reproduced all 512 outcomes. Both rule
implementations accepted all moves. The oracle checked each opposing
piece after the decision, with no real rank excluded from the sampling
model. Of 17,421 candidate decisions, 283 took known flags and 17,138
completed the full batch. No interrupted batch was used. The search
applied 533,436,145 transitions. Three games reached the move limit,
one after 125 moves without a battle.

Timing across all Hidden decisions was 68 ms median, 153 ms p95 and
684 ms maximum with three match workers. Replaying the middle decision
from each deal and the ten slowest calls reproduced all moves and work
counts. The middle decisions took 47 ms at the median. The slowest of
the ten repeats took 211 ms.

## Hidden revalidation at `652968d`

The first 24 development pairs gave 25 wins, five draws and 18 losses
against Ultimate and 43 wins in 48 games against Expert. The next 40
pairs gave 42 wins, nine draws and 29 losses against Ultimate and 72
wins, two draws and six losses against Expert. These reused deals
(45,001–45,064) gave aggregate scores of 57.81% and 90.63%.

The permanent suite now rotates every position and target, swapping
armies and the starting seat. As well as the match stream in four
power modes, it uses 17 other streams with nominal and critical heat
budgets and checks the expired fallback. The host tests the incumbent
and *every* permitted alternative on every indistinguishable layout,
even moves the samples never proposed. This makes the tactical check
independent of which proposals happened to win the sampled comparison.

All 60 positions passed across 5,554 equivalent layouts, including
136 permitted alternatives. The 2,280 timed decisions took at most
294 ms. A separate sweep found no misses in 30,720 decisions from
seeds 0–255 with both starting seats and both thermal budgets. The
critical match stream also avoided 27→32 after delaying the recapture
position to plies 47 and 127 with legal shuttles. These checks use
correlated cases and cannot estimate failure rates in ordinary games.

Fresh validation used 46,501–46,628. All 128 deployments were distinct
and disjoint from the previous 320 recorded duel deployments. Ten workers
played both sides of each deal against both frozen opponents.

| Frozen opponent | Wins / draws / losses | Score | Paired 95% interval | Seats 0 / 1 |
| --- | ---: | ---: | ---: | ---: |
| Ultimate | 132 / 19 / 105 | 55.27% | 49.61–60.74% | 58.20% / 52.34% |
| Expert | 219 / 9 / 28 | 87.30% | 83.59–90.82% | 91.02% / 83.59% |

Both point targets passed. The Ultimate interval includes 50% and the
55% target. More games would be needed to establish a reliable advantage.
The earlier 66.21% result used different deals and an earlier policy.
The seat 1 minus seat 0 differences were −5.86 points against Ultimate
(−17.97 to +6.64) and −7.42 against Expert (−16.02 to +0.78).

The separate frozen host replayed all 512 games, verified both armies
and reproduced every result. Both public rank models admitted the actual
ranks on all 420,232 opposing piece checks. The simulator changed the
original move 4,888 times. In those cases the replay found no forfeited
immediate victory and no immediate defeat across 164,627 legal replies.
That check covers the actual deals and changes to the incumbent only.

Of 22,692 timed decisions, 236 captured known flags. All other searches
completed 24 deals, for 639,447,489 simulator transitions in total.
Median, p95 and maximum were 65, 142 and 324 ms. Repeating a middle
decision from every deployment and the ten slowest calls reproduced
all 138 decisions and work counts. The middle decisions took 43 ms
at the median. The ten slowest repeats took at most 225 ms. All eight
duel cancellation tests suppressed the result. Four short deadlines
returned legal moves, including both Hidden incumbents.

**Remaining limitation.** Twenty-eight games reached the move cap.
Against Expert, three seat 1 games had no battles at all (46,514,
46,569 and 46,606). A development experiment applied the same guard
before ranking the moves. It increased draws from 16 to 18 out of
256 games and still had one game with no battles. Its scores were
64.84% and 86.72%, compared with 57.81% and 90.63% on those same
development deals. The experiment was discarded. Keep the candidate
opt-in and watch for extended quiet play in any future rollout.

## Regression coverage

The shared rules driver agreed with the frozen host on 500,618 plays
and 500 original AI decisions across all five modes. Its independent
information checks verified 18,120 sampled deployments. The existing
policy passed all 30 Hidden and 49 Flip and team positions. All 89 Junqi
package tests, 35 BoardBenchmark tests and 17 Python driver tests passed.
The 11 targeted Debug tests also passed.
The CIs, timings and correctness checks apply to the tested cases and
machine. They do not measure strength against humans or on-device speed.

## Hidden recapture threshold at `9f43acf`

The public guard sums fractions of supported rank copies that could
take or trade the proposed mover. This is an exposure measure. It can
exceed one. At ply 14 in the regression, three contributions of 3/18
and two of 5/20 total exactly one. Floating-point summation previously
put the result just below one, permitting 32→27. On that deal either
22→27 or 23→27 removes the attacking division in a trade.

Each denominator is at most 25. Counting in units of 1/26,771,144,400
makes all those fractions exact. The search kept 41→40 under nominal
and critical heat, with the same 27,257 and 18,408 transitions as before.
The package test reconstructs the position and checks the cutoff directly.

The tactical run passed all 60 positions, 5,554 layouts and 136 permitted
alternatives. The 2,280 timed decisions took at most 174 ms on the Mac.
The repeat on 46,501–46,628 matched all 512 games, 22,692 decisions and
work counts. These are the same paired results reported above, with
no new independent strength observations. Median, p95 and maximum were
59.5, 130.0 and 320.3 ms. A separate replay again confirmed all 420,232
rank checks and examined all 164,627 responses to the 4,888 substitutions.
No immediate wins were discarded or immediate defeats allowed on those
deals. The earlier uncertainty around strength and quiet draws remains.
