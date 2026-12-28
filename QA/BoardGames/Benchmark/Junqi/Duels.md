# Phase 6 two-player Ultimate

The Open and Hidden policies at `42fb5e5` are opt-in. The active player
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
establishing a safe choice can still leave the Expert move if the bounded
scan runs out. The simulator checks actual battle results, mobility and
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
python3 -B "$lab/compare.py" "$out/duel/duel-match" 46301 128 "$out/hidden" \
    --duel-prototype --variant hidden --jobs 3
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

## Open validation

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

## Hidden validation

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

## Regression coverage

The shared rules driver agreed with the frozen host on 500,618 plays
and 500 original AI decisions across all five modes. Its independent
information checks verified 18,120 sampled deployments. The existing
policy passed all 30 Hidden and 49 Flip and team positions. All 88 Junqi
package tests, 35 BoardBenchmark tests and 17 Python driver tests passed.
The CIs, timings and correctness checks apply to the tested cases and
machine. They do not measure strength against humans or on-device speed.
