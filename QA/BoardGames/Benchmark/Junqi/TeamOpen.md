# Team Open Ultimate

Phase 6 starts with the four-player game in which partners see each
other's ranks. The opt-in policy at `4083701` shares the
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
that can be captured takes priority. In Team Open, if several unconfirmed
headquarters are reachable, each distinct target gets a turn across
samples. The first reply cycles through them each sample, the second
every two samples and the last every four. This schedule is deterministic
and independent of the opponent's private information. It approximates
uncertainty about the reply, without assigning more weight to a square
just because two units can reach it. Team Hidden retains its validated
first-target choice.

The initial Team Open trial always tried the first reachable headquarters.
At ply 250 in the commander exchange, the search played 117→134 when
the partner flag was on 281. The opponent could expose the flag and then
take it after any partner response. Accounting for alternative attacks
restored the trade 263→280 on both layouts. The fixture checks every legal
reply through the fourth seat on the actual deals.

## Checks and reproduction

Run at `4083701` on macOS with full local history for `229a151`.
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
python3 -B "$lab/compare.py" "$out/match/team-match" 49851 128 "$out/results" \
    --team-prototype --variant teamOpen --jobs 12
~~~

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

## Paired games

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
