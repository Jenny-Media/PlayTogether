# Team Open Ultimate

Phase 6 starts with the four-player game in which partners see each
other's ranks. The opt-in policy at `317f0ba` shares the
[rotation search](Prototype.md), [route costs](TeamRoutes.md) and
[reply models](TeamReplies.md) with Team Hidden. The app selector and
Easy through Expert remain unchanged. See the
[latest emergency decisions and reruns](#interrupted-team-searches-at-76ec0bb)
for both team variants.

## What information reaches a seat

After deployment, the acting player sees both friendly armies. Each
proposed world must reconstruct the whole game and reproduce that view.
Both friendly armies stay fixed. Only the two opponents are uncertain.
Outside a defensive emergency, one complete sample can update the
incumbent. Team Hidden compares both possible locations of an
undisclosed partner flag before updating. Both variants require a
complete batch before changing the emergency move.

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

## Interrupted defenses at `d1e18c9`

A short sample can omit the enemy rank that distinguishes two defenses.
Before taking the first draw, both team policies now prefer the capture
that stops the most supported attacking ranks, including trades. Keep
that move until the distinguishing ranks have appeared or the regular
sample limit has been reached. When only one unit can move and there
is no interception, start with a reachable camp if available.

At ply 213 of the engineer case, moving the brigade from 137 to 154
allowed the opponent to win after every one of 62 partner responses
on an indistinguishable deployment. The division from 171 was safe.
At ply 133 of the rear defense, the regiment from 155 could lose after
all 42 responses, while the bomb from 120 protected the flag. Expiring
the one-second critical budget after four samples in the first case and
one sample in the second reproduced the failures. Both revised decisions
held the defense under the same interruptions.

Per team mode the tactical driver checks 648 early interceptions and
120 early survival cutoffs. Team Open also covers the previous double
headquarters defense at zero work. An instrumented search checked every
distinct published decision, including the initial move, on 480
combinations of mode, rotated position and search stream. No tested
choice missed the host's tactical requirement.

The driver passed 40/40 mandatory positions, 13,520 equivalent layouts
and 11/11 defenses in Team Open. Team Hidden passed 40/40, 19,864
layouts and 11/11 defenses. Development used the first eight previously
seen Team Open deals from 49,501. The new comparison used 48,401–48,528,
128 unique deployments distinct from all 512 archived comparisons.

| Frozen opponent | Wins / draws / losses | Score | Paired 95% interval | Seats 0+2 / 1+3 |
| --- | ---: | ---: | ---: | ---: |
| Ultimate | 155 / 0 / 101 | 60.55% | 54.69–66.41% | 57.03% / 64.06% |
| Expert | 230 / 0 / 26 | 89.84% | 85.94–93.36% | 87.50% / 92.19% |

The point scores passed. The lower end of the Ultimate interval is
below 55%. Both referees agreed on the moves and results, the separate
frozen replay verified all 512 outcomes and the evidence check found
no excluded real ranks. These checks cover the observed games.

The timing requirement missed on one of 24,357 decisions under load.
At seed 48,459 against Expert, side 1 on ply 173, the measured time
including projection was 8,000.0125 ms. The search stopped after 29
complete samples. The first replay returned the same move in 7,521 ms
with a different work count. We retained that game and its original
time. The remaining 24,139 searches completed 32 samples, and 217
decisions took an identified flag.

## Timing reserve

The time check at `8c8d3be` stops team refinement after seven seconds,
scaled to 3.5 s on low power, 1.75 s under serious heat and 875 ms under
critical heat. The original outer budget and cancellation checks remain.
The reserve helps cover setup, finishing the current operation and
returning a result. Scheduling delays can still exceed a clock budget.

With the combined candidate at `42fb5e5`, a test paused for 895 ms while
drawing the third sample under critical heat. At all four starting seats
the search returned the first complete pair before the outer budget
expired. Cancelling on the first draw or during the third sample
suppressed the decision in all eight cases.

One critical-heat test under match load stopped after 15 of the requested
16 samples at ply 213, starting seat 1. The tactical driver rejected the
incomplete batch. Repeating the choice at 15 samples, one transition short
of 16 and at 16 samples retained the correct division capture under both
tested random streams. With the match workers idle the full tactical run
passed all 40 rotated positions and 11 defenses per mode, including
13,520 Team Open and 19,864 Team Hidden layouts. Maximum time in the
critical checks was 314 ms for Team Open and 216 ms for Team Hidden.

### Locked comparisons at `42fb5e5`

Repeat the same 48,401–48,528 Team Open and 49,701–49,828 Team Hidden
deployments with the dedicated team driver and 12 workers. The following
scores use each deal once per pairing. Reruns add no independent games.

| Variant | Opponent at `229a151` | Wins / draws / losses | Score | Paired 95% interval |
| --- | --- | ---: | ---: | ---: |
| Team Open | Ultimate | 155 / 0 / 101 | 60.55% | 54.69–66.41% |
| Team Open | Expert | 230 / 0 / 26 | 89.84% | 85.94–93.36% |
| Team Hidden | Ultimate | 155 / 0 / 101 | 60.55% | 54.69–66.41% |
| Team Hidden | Expert | 215 / 0 / 41 | 83.98% | 78.91–88.67% |

All four point estimates passed. The lower ends for both Ultimate
comparisons and for Team Hidden against Expert remain below the target.

| Variant | Decisions | Median / p95 / maximum ms | Above 2 s | Above 8 s |
| --- | ---: | ---: | ---: | ---: |
| Team Open | 24,357 | 200 / 1,003 / 4,219 | 74 | 0 |
| Team Hidden | 24,525 | 193 / 1,015 / 3,779 | 90 | 0 |

All 1,024 game histories matched the first run exactly. The measured
difference in work was confined to the earlier timeout. That decision
completed 32 samples in 4,219 ms, with the same move. This run had less
competing work, so the timing difference cannot be attributed to the new
cutoff alone. Neither mode used a fallback or partial comparison here.

The frozen replay verified all results. Both match hosts agreed on
legality and outcomes and the rank checks found no excluded actual
pieces. One worker repeated 128 middle decisions and the ten slowest per
variant. All moves and work counts matched. The longest repeats took
2,808 ms for Team Open and 2,438 ms for Team Hidden. These measurements
are from the Mac, without mobile performance data.

## Interrupted team searches at 76ec0bb

An emergency can occur before any sampled reply is available or between
completed comparisons. At critical heat the 875 ms refinement cutoff
can end the search while the outer one-second deadline still has time.
A scheduling pause of 895 ms exposed two failures.

* In Team Hidden at ply 222, two opponents threatened different possible
  partner flags. Only one was within reach. The move 261→262 protects
  the salvageable layout. At ply 250 one intruder at 280 could reach
  both possible flags. After 117→134, an enemy commander exchange at
  231→230 revealed the flag. All 25 partner responses lost on either
  layout. The trade 263→280 covers both.
* In both team modes at ply 202, a short sample favored 108→244 and
  left the acting seat immobile. After 60→43, all 48 partner responses
  lost to 42→25. The public defense 108→107 and the complete search
  move 108→40 both survived on the recorded deal.

The revised emergency move uses the acting seat's view. Consider every
legal capture of an intruder with a direct road to an allied flag before
the move cap. Count the possible partner flag placements threatened,
weighting each by the fraction of supported mobile ranks removed by
the capture or trade. Prefer the highest coverage, with Expert breaking
ties when possible. With no interception and only one movable unit, take
a reachable camp if available. Otherwise retain Expert. This estimates
which individual threat to intercept. It cannot guarantee every defense
when multiple attacks coincide.

Use the same public occupancy test as the reply policy to recognize a
defensive search. Retain the emergency move until all 32 deals, or all
16 under reduced power or heat, have been compared. The completed deal
counter still records finished comparisons even if they could not change
the emergency move. Less urgent positions can still update the move
after one complete comparison. That requires both possible partner flag
locations when the partner's flag is unknown. The normal scoring, search
stream, cancellation behavior and timing reserve are unchanged.

### Tactical checks

The permanent driver rotates each additional endgame through all four
starting seats. For each it checks the move available at expiry using
the host's legal reply tree. It then tests three streams at eight work
limits, including a stop one transition before the final result. The
partner must have a way to prevent a loss on the recorded deal after
each enemy reply. That does not predict whether a real partner will
find it. Both placements at ply 250 also exercise the first four samples
and interruptions in the following sample. At ply 222, only the original
layout has a defense. Its hidden alternative checks that the same player
view yields the same decision.

| Mode | Rotated positions | Related layouts | Defenses | Urgent cutoffs | Critical maximum |
| --- | ---: | ---: | ---: | ---: | ---: |
| Team Open | 40/40 | 13,520 | 20/20 | 480/480 | 651 ms |
| Team Hidden | 40/40 | 19,864 | 20/20 | 480/480 | 230 ms |

The time column covers timed decisions in the tactical driver, rounded
up to whole milliseconds. All 40 additional 895 ms delay checks passed
under the one-second critical budget. These cover the opening draw on
the two flag defenses, the railway after a short sample, and the same
railway with legal shuttles to vary the public ply. The longest delayed
decision took 930 ms. A separate cancellation test suppressed the answer
when interrupted while sampling either the first or third deal
at all four starts. These tests use synthetic heat states on macOS.

A separate stress check used each team's ten original fixtures plus
the five additional layouts in all four orientations. Across seeds
0–31 with critical and nominal budgets all 7,680 searches met the
host's tactical objective. We also checked every initial defense.
This is finite coverage of selected positions. The equivalent layouts
and repeated searches are correlated.

The Hidden duel tests now set a fresh nominal budget for each baseline
search, independent of the iOS device's current power and thermal state.
The same fixture also checks the low-power, serious and critical limits
explicitly. The 89 Junqi and 35 BoardBenchmark Release tests, 18 focused
Debug tests and 17 Python driver tests passed. The five-mode rules check
agreed on 500,618 plays and 500 existing decisions. The information tests
checked 18,120 sampled deployments.

### Locked team comparisons

Reproduce the tactical checks and the paired reruns on macOS with the
local frozen commit available. Run from the repository root in Bash.
These deals have already been used. Choose other deals for any new
strength estimate.

~~~sh
set -eo pipefail
out=$(mktemp -d)
lab=QA/BoardGames/Benchmark/Junqi
bash "$lab/build.sh" "$out/tactics"
bash "$lab/build.sh" "$out/match" --team-match
"$out/tactics/junqi" --team-prototype teamHidden
"$out/tactics/junqi" --team-prototype teamOpen
python3 -B "$lab/compare.py" "$out/match/team-match" 48401 128 "$out/open" \
    --team-prototype --variant teamOpen --jobs 12
python3 -B "$lab/compare.py" "$out/match/team-match" 49701 128 "$out/hidden" \
    --team-prototype --variant teamHidden --jobs 12
~~~

With 12 workers, the two comparison runs reproduced every one of the
1,024 saved games. All moves, results and search counts matched the
previous timing-reserve runs. No partial search or fallback occurred
in these matches. The separate frozen referee also reproduced all
1,024 outcomes. Scores and paired intervals match the
[original timing-reserve results](#locked-comparisons-at-42fb5e5).
These are regression checks on the original deployments.

| Mode | Decisions | Median / p95 / maximum ms | Above 2 s | Above 8 s |
| --- | ---: | ---: | ---: | ---: |
| Team Open | 24,357 | 211 / 1,066 / 4,304 | 112 | 0 |
| Team Hidden | 24,525 | 198 / 1,023 / 3,712 | 96 | 0 |

One worker then repeated a middle decision from each of the 128
deployments and the ten slowest decisions per mode. All 276 moves
and work counts matched. The slowest repeats were 2,886 ms in Team
Open and 2,455 ms in Team Hidden. Mobile timings remain unmeasured.
