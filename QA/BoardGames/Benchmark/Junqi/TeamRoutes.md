# Team Hidden route planning

The opt-in search at `d94adc2` adds positional play to the
[Phase 4 search](Prototype.md). The regular Ultimate selector and
Easy through Expert are unchanged. See [reply prediction](TeamReplies.md)
for the subsequent search and its separate validation deals.

## What happened before the losses

We replayed all 256 [original matches](TeamHiddenMatches.md).
In the 128 games against frozen Ultimate, the original prototype
lost 91 attacks outright in the first 40 plies. The opponent lost 20.
During plies 41–80 the prototype targeted a square within two Manhattan
steps of an enemy flag 15 times. Frozen Ultimate did so 105 times.
These counts include failed attacks. Only post-game analysis used
the actual flag locations.

We also counted occupation of each six-row arm after plies 20, 40,
60 and 80 when reached. Across 499 snapshots the prototype held an
average of 9.69 of its team's 10 home camps, compared with 5.84 for
the opponent. Both prototype players had pieces in the same enemy
arm on 68 arm observations, compared with 28 for frozen Ultimate.
Sending both players into one arm and holding camps did little to
guarantee a close approach. These are descriptive observations from
correlated positions.

## How route planning works

- Use only occupancy to decide when to prioritize survival. An enemy
  road to an occupied headquarters, or any player with five or fewer
  pieces with road exits, selects the original tactical evaluation.
  Three of those pieces could be mines. The choice stays fixed for the
  root comparison. Each simulated actor receives only its own projection.
- Otherwise, estimate paths back from the two opponents' possible flags
  over the current position. Compute one set of costs for ordinary rail
  travel and another for engineers, which can turn. The estimate penalizes
  enemy obstacles and cannot pass through an occupied camp or an ally.
  It does not predict every route opened by vacating the initial square.
- Balance forward routes against intercepting an intruder or sheltering
  a strong unit near either teammate's possible flag. A fast projected
  reply considers possible captures, rank, flag pressure and camps.
  The leaf score gives more weight to advanced units. The route score
  is a preference for an action, so it can still affect a nonterminal
  line where that piece is taken.
- Every legal action still receives the same complete sampled layouts.
  All transitions go through the shared simulator. A terminal result
  replaces the positional score. No unfinished comparison or unpaired
  partner flag vote can change the chosen move.

## Development and validation

Development used subsets of 49,501–49,564, including quick six-sample
experiments. A fast reply alone missed a railway defense at critical
heat. Retaining the original tactical search under immediate pressure
restored that defense. The last development run used the full 32-sample
budget on 49,501–49,532. It scored 38/64 (59.38%) against Ultimate and
55/64 (85.94%) against Expert. After refactoring, the integrated code
repeated all 32 sampled middle decisions with identical moves and work.
Development results do not contribute to the validation score.

Reproduce the separate validation below from the repository root at
`d94adc2`. The [match protocol](TeamHiddenMatches.md) uses the same
`229a151` opponents, move-based random stream and paired bootstrap
intervals. Use new seeds for future tests.

~~~sh
set -e
lab=QA/BoardGames/Benchmark/Junqi
out=$(mktemp -d)
bash "$lab/build.sh" "$out/tactics"
"$out/tactics/junqi" --team-prototype
bash "$lab/build.sh" "$out/match" --team-match
TEAM_MATCH_BINARY="$out/match/team-match" python3 -B "$lab/test_compare.py"
python3 "$lab/compare.py" "$out/match/team-match" 49601 64 "$out/results" \
    --team-prototype --jobs 10
~~~

## Fresh validation on December 28, 2026

**Keep the current app policy.** On seeds 49,601–49,664 the candidate
finished one win short of each target. Both
95% intervals include the target. All 256 games ended in flag captures.

| Frozen opponent | Wins / draws / losses | Score | 95% paired interval | Seats 0+2 / 1+3 | Target |
| --- | ---: | ---: | ---: | ---: | ---: |
| Ultimate | 70 / 0 / 58 | 54.69% | 46.09–63.28% | 50.00% / 59.38% | 55% |
| Expert | 102 / 0 / 26 | 79.69% | 73.44–85.16% | 81.25% / 78.12% | 80% |

The role of attacking speed changed. Against Ultimate in the first 40
plies the candidate targeted squares within two steps of an enemy flag
146 times and captured 13 flags. Frozen Ultimate did so 23 times and
captured one flag. After ply 80 the candidate lost 210 attacks outright
and captured 36 flags. The opponent lost 100 attacks and captured 45
flags. The late-game subset excludes games already won or lost.

The optimized macOS run used ten jobs. Across 12,319 candidate decisions
the median, p95 and maximum were 164, 1,158 and 4,263 ms. All 12,221
searches completed 32 deals. The other 98 actions took identified flags.
No fallbacks or partial results determined a move. An independent replay
from the deal seeds verified all 256 outcomes. A single worker repeated
one middle decision per seed, alternating teams and opponents. All 64
moves and work counts matched. The single-worker median was 84 ms.

The candidate passed 40 rotated tactical positions over 19,864 related
layouts and 11 defense checks. The 245 decisions included 135 at the
critical thermal setting with a maximum of 524 ms. The tests inject
thermal budgets on macOS and do not establish performance on a phone.
The simulator comparison matched all 500,618 plays and 500 original
AI decisions across five variants. The separate information check
verified 18,120 sampled deployments. The projection, cancellation,
expiry and partial-comparison tests passed. These checks cover only the
recorded positions and seeds.
