# Team Open Ultimate

Phase 6 starts with the four-player game in which partners see each
other's ranks. The opt-in policy at `317f0ba` shares the
[rotation search](Prototype.md), [route costs](TeamRoutes.md) and
[reply models](TeamReplies.md) with Team Hidden. The app selector and
Easy through Expert remain unchanged.

## What information reaches a seat

After deployment, the acting player sees both friendly armies. Each
proposed world must reconstruct the whole game and reproduce that view.
Both friendly armies stay fixed. Only the two opponents are uncertain.
One complete sample can update the incumbent. Team Hidden still compares
both possible locations of an undisclosed partner flag before updating.

At each step, the new actor receives its own projection. A visible flag
that can be captured takes priority. If several unconfirmed headquarters
are reachable, Team Open simulates one attack on each distinct target. It
averages their values at that decision before returning to the previous
player. A branch with more later replies gets the same weight as a
branch with just one. Two units that can reach the same target give it
one vote. As before, the player choosing these alternatives has access
only to its own observation. Team Hidden retains its validated first
choice when several targets are possible.

The initial Team Open trial always tried the first reachable headquarters.
At ply 250 in the commander exchange, the search played 117→134 when
the partner flag was on 281. The opponent could expose the flag and then
take it after any partner response. Accounting for alternative attacks
restored the trade 263→280 on both layouts. The fixture checks every legal
reply through the fourth seat on the actual deals.

## Checks and reproduction

Run at `317f0ba` on macOS with full local history for `229a151`.
Omit the variant to exercise the previous Team Hidden interface.
The final command repeats used deals. Reserve different deployments for
independent measurements.

~~~sh
set -e
lab=QA/BoardGames/Benchmark/Junqi
out=$(mktemp -d)
swift test -c release --package-path Games/Board/Junqi
bash "$lab/build.sh" "$out/tactical"
"$out/tactical/junqi" --team-prototype teamOpen
"$out/tactical/junqi" --team-prototype
bash "$lab/build.sh" "$out/match" --team-match
TEAM_MATCH_BINARY="$out/match/team-match" python3 -B "$lab/test_compare.py"
python3 -B "$lab/compare.py" "$out/match/team-match" 49301 128 "$out/results" \
    --team-prototype --variant teamOpen --jobs 12
~~~

The following table and timing discussion describe `4083701`. See the
[interruption retest](#interruption-retest-at-317f0ba) for the updated search.

The tactical driver repeats all positions with the benchmark's public
move-count seed at nominal and critical heat, in addition to the fixed
test seeds. Defense checks include that same stream at serious heat.
We count unique fixture rotations and the related legal layouts once,
even when we check them at multiple budgets.

| Variant | Positions | Related layouts | Defense checks | Timed decisions | Critical heat max |
| --- | ---: | ---: | ---: | ---: | ---: |
| Team Open | 40/40 | 13,520 | 11/11 | 410 | 706 ms |
| Team Hidden | 40/40 | 19,864 | 11/11 | 450 | 404 ms |

For Team Open, a separate harness interrupted sampling at every starting
seat. Cancellation before and after the first two samples returned no
move. Expiry during the third retained the previous decision. On one
middle turn per deployment from Team Hidden's prior validation, cycling
opponents and teams, all 128 moves and work counts matched. Timings
use simulated thermal budgets on a Mac. Phone performance is unmeasured.

## Original paired games at `4083701`

Development used 49,501–49,532. With 32 samples, both the original and
revised Team Open trials scored 39/64 (60.94%) against frozen Ultimate
and 58/64 (90.625%) against Expert. The change addressed tactical coverage.
We fixed the candidate for a separate validation on 49,851–49,978.

Both frozen opponents use `229a151`. Each plays the same 128 new deployments
twice, once on each team. A win earns one point and a draw earns half.
The [match protocol](TeamHiddenMatches.md) reports 95% intervals from
5,000 bootstrap resamples of whole deployments. We applied the same point
thresholds as Team Hidden.

### December 28, 2026 validation

**Both scores cleared the thresholds.** Both paired intervals also have
lower endpoints above the thresholds.

| Frozen opponent | Wins / draws / losses | Score | Paired 95% interval | Seats 0+2 / 1+3 | Target |
| --- | ---: | ---: | ---: | ---: | ---: |
| Ultimate | 162 / 0 / 94 | 63.28% | 57.81–69.14% | 56.25% / 70.31% | 55% |
| Expert | 221 / 0 / 35 | 86.33% | 82.03–90.23% | 82.03% / 90.63% | 80% |

Seat 0 always opens. The candidate scored better as the second team.
An exploratory paired bootstrap of the difference (second minus first)
gave 14.06 percentage points against Ultimate (95% interval 2.34–25.78)
and 8.59 against Expert (0–17.19). Both sides individually met the point
thresholds. These results do not separate first-move effects from other
seat or policy effects.

A separate replay from the deal seeds under the frozen rules verified
all 512 outcomes. The 128 deployments were distinct and none recurred
from the earlier 256 Team Hidden deployments or Team Open development.
The match checks found no illegal moves, referee disagreements or
exclusions of real ranks. The five-variant comparison matched 500,618
plays and 500 original AI decisions. Resampling verified 18,120 deployments.
All checks are limited to the recorded cases.

On a shared arm64 Mac, 24,659 decisions had a median of 253 ms, p95 of
1,417 ms and maximum of 7,019 ms. This includes other concurrent workloads.
416 decisions took over two seconds. All 24,456 searches finished 32
samples, applying 146,345,347 simulated moves. The other 203 actions took
known flags. No fallback or partial search determined a move. One worker
repeated one middle decision per deployment, alternating sides and
opponents. All 128 moves, sample counts and work counts matched, with
a median time of 145 ms.

As a separate load check, one worker also repeated the ten slowest
decisions. All ten matched the original move and work counts. The
7,019 ms decision took 1,760 ms in isolation. The slowest of these
repeats took 2,676 ms.

## Interruption retest at `317f0ba`

The first implementation at `4083701` rotated the final player's guesses
only every four samples. On flag 281, hitting the one-second critical
deadline after two complete samples allowed 117→134. The opponent could
play 231→230 to disclose the partner flag, then win against all 25
partner replies. A full search had found the defense.

The revised search resolves those alternatives within each sample. It
counts every simulated move and discards the entire incomplete sample
when a branch hits the limit. In this position, one sample now takes 84
transitions, with 17 root moves and 16 additional flag attempts. Before
the first complete sample, the existing Expert fallback can still lose.
Cancellation suppresses even a completed decision.

The tactical suite stopped at the first four complete samples and one
transition short of the next sample. All 64 checks kept the defensive
trade, covering both flag placements and all four starting seats. In
a direct comparison at the 32 complete sample boundaries, the previous
version found the trade 16 times. It chose the proven losing move 10
times and six other moves whose outcomes were unclassified. In a
separate deadline test, a 1.01 s pause on the first draw of the third
sample kept the same trade in all eight cases. In opening positions at
each seat, cancellation before and after two samples suppressed the move.
Expiry during the third sample retained the two-sample decision.

| Variant | Positions | Related layouts | Defenses | Timed decisions | Critical heat max |
| --- | ---: | ---: | ---: | ---: | ---: |
| Team Open | 40/40 | 13,520 | 11/11 | 410 | 439 ms |
| Team Hidden | 40/40 | 19,864 | 11/11 | 450 | 326 ms |

The 128 Team Hidden samples repeated at the new revision still matched
both moves and work counts. The simulator comparison matched all 500,618
plays and 500 original decisions across five variants. All 18,120 sampled
deployments passed the information checks. Timings are from macOS with
simulated thermal states.

Development used 49,501–49,516. The candidate scored 18/32 against
Ultimate and 29/32 against Expert. For validation we fixed the candidate
and used 128 fresh deployments from 49,301–49,428 with the same thresholds
and paired procedure as above.

| Frozen opponent | Wins / draws / losses | Score | Paired 95% interval | Seats 0+2 / 1+3 | Target |
| --- | ---: | ---: | ---: | ---: | ---: |
| Ultimate | 149 / 0 / 107 | 58.20% | 51.56–64.45% | 55.47% / 60.94% | 55% |
| Expert | 223 / 0 / 33 | 87.11% | 83.20–91.02% | 89.06% / 85.16% | 80% |

Both point estimates passed. The Ultimate interval includes scores below
55%. The initial and revised runs used different deployments, so the
score difference alone cannot tell us how much the change affected
strength. The second team's advantage was 5.47 percentage points against
Ultimate and −3.91 against Expert. Both paired intervals for the seat
difference included zero.

The separate frozen replay audit verified all 512 outcomes. The 128
deployments were unique and distinct from all 384 in the Phase 5 and
earlier Team Open comparison file. No illegal moves, rule disagreements
or exclusions of true ranks were observed.

Of 24,927 decisions, 24,715 completed 32 samples and 212 took a known
flag. None used a fallback or partial search. With 12 match workers on
a shared arm64 Mac, the median was 218 ms, p95 was 1,122 ms and the
maximum was 5,592 ms. There were 142 decisions over two seconds and
none over eight. The searches simulated 145,909,566 moves. One worker
repeated 128 middle decisions and the ten slowest decisions. Every
move and work count matched. The middle decisions had a median of
145 ms. The slowest repeat took 3,680 ms.
