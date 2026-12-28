# Team Hidden Ultimate prototype

Phase 4 evaluates moves through the shared Junqi simulator. The prototype
has its own entry point and does not change app difficulty selection or
the default match driver. [Phase 5](TeamHiddenMatches.md) has a separate
build for matches against the frozen policy at `229a151`.

This page describes the original search at `9b40395`. The current
opt-in entry point adds [route planning](TeamRoutes.md) and
[reply prediction](TeamReplies.md) between defensive emergencies.
The [Team Open extension](TeamOpen.md) also checks both team variants
with the move-count random stream used in paired games. Current
[defensive searches](TeamOpen.md#interrupted-team-searches-at-76ec0bb)
keep the emergency move until the full batch is complete. A
[turn-order check](TeamOpen.md#turn-order-and-mobility-at-a4e2c87)
also guards against immediate flag capture in the final choice.
[Terminal checks](TeamOpen.md#terminal-outcomes-at-b425203) cover wins,
partner immobilization and the last turns before a draw in both modes.
The checks below exercise whichever version is checked out.

## Run the checks

Use an empty directory and the same macOS build prerequisites as the
[ordinary tactical suite](README.md). From the repository root run

~~~sh
lab=QA/BoardGames/Benchmark/Junqi
out=$(mktemp -d)
bash "$lab/build.sh" "$out"
"$out/junqi" --team-prototype
swift test -c release --package-path Games/Board/Junqi
~~~

## How a decision works

1. Accept only an active Team Hidden seat after deployment. Use Expert
   from that view for a legal fallback and take an identified flag at once.
2. Enumerate every legal root move. Draw complete deals from the acting
   player's [hidden-information model](Simulator/Information.md). The
   caller supplies a search random stream independent of the host deal.
3. If both partner headquarters remain possible, alternate them in pairs
   starting at a random one. Neither has been attacked or moved. Swap the
   partner's two original headquarters as needed before verifying the
   replay. If several different ranks can capture the same enemy, pick the
   target nearest our flag by Manhattan distance. Try one draw per
   distinct supported defender rank in shuffled order. A rank that cannot
   produce a full deal gives way to an ordinary draw. Every accepted deal
   must replay to the identical masked observation.
4. Test every candidate on a fresh copy of the same deal. Apply the move
   and up to three replies through the shared rules, stopping at a win or
   draw. Each subsequent actor gets its own updated view. It takes a
   known flag, tries a possible flag, or uses Expert. A later seat can
   exploit a newly disclosed flag. The root player never chooses a
   different candidate per hidden layout.
5. Score a win by either teammate equally, a draw as zero, and an opposing
   win as a loss. Nonterminal scores use both teams' material, playable
   pieces, camps and flag proximity in that sample. Maximize the sum over
   completed comparisons and prefer the fallback on a tie.

The normal target is 32 deals. Low power, serious and critical thermal
states target 16 deals with the existing 4, 2 and 1 second deadlines.
The normal deadline is 8 seconds. Time is checked cooperatively. The
search discards an unfinished comparison, including the first half of
a flag pair. Before the first complete comparison it returns the fallback.
Cancellation returns no decision. The transition count includes discarded
work on lines, excluding deal reconstruction. The optional transition
limit allows deterministic interruption tests.

## What the checks establish

- Rotate each Team Hidden fixture in [variants.json](variants.json) through
  all four starting seats. Use seed 42 on the round-tripped projection and
  the first equivalent swap. Apply that choice to all retained layouts.
  Check legality, evidence and each fixture's goal. For the three specified
  defenses, repeat with critical budgets and seeds 42, 1, 2, 3 and 4.
- Check the [headquarters and railway positions](TeamSafety.md) at all
  four starting seats, the two partner flag placements at ply 250 and
  the railway block at ply 214. Use seed 42 under nominal and serious
  budgets and the same five seeds as above under critical budgets. At
  ply 222 the partner swap checks information isolation only. One layout
  already loses regardless of the move.
- The host checks for a forced loss on each recorded defense after the
  choice. This includes the original `ally` deal at all four rotations
  since `131193e`. Every next-seat reply on the original deal must allow
  a partner answer that avoids a fourth-seat victory. Equivalent `ally`
  swaps check immediate replies. This tests the available defense. A simulated
  or real partner may choose a different reply. The fixed test inputs
  require full searches except for immediate identified flag captures.

These are correlated tactical positions. The deliberate rank coverage
gives rare ranks extra weight. The resulting scores are not calibrated
probabilities. One projected reply per seat can miss other forcing lines,
and different seeds or deadlines can change the decision. Playing strength
against Expert and frozen Ultimate remains a separate evaluation.

## December 27, 2026 results

The optimized arm64 macOS driver passed 40 rotated positions across
19,864 related layouts, plus 11 defense checks. The 245 decisions
included 60 critical-budget interception checks. They applied 483,328
simulated moves. The timings include search and sampling, excluding
host verification. Other local checks ran concurrently. The heat levels
use injected BoardKit budgets on a Mac. Phone performance is unmeasured.

| Budget | Decisions | p95 ms | Maximum ms |
| --- | ---: | ---: | ---: |
| Nominal | 95 | 512.6 | 723.5 |
| Serious | 15 | 362.5 | 362.5 |
| Critical | 135 | 336.9 | 385.2 |

At ply 250 the prototype traded 263→280 in both hidden layouts, removing
the attacker before a commander exchange could disclose the partner's
flag. At ply 214 it chose the camp 23→41. On the recorded deal that
leaves zero forcing replies out of 99. Moving to 74 would leave two
out of 89. These are tactical results on known positions.
