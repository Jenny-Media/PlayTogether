# Team Hidden reply prediction

The opt-in search at `9478eb4` predicts the other three moves in a
rotation using two small models. The [route planner](TeamRoutes.md)
had used the same scoring rule for all replies. It could miss differences
between how the opponent and our teammate prioritize the same moves.
The [frozen opponents and paired match protocol](TeamHiddenMatches.md)
are unchanged. This experiment leaves the app's difficulty selector alone.

## Model and data

The root search compares all legal moves on the same sampled deployments.
Each simulated seat sees a new projection after the preceding move.
In a non-urgent rotation the first and third replies use the opponent
weights and the second uses the partner weights. The models rank legal
moves by a dot product with 32 integer features, including the moving
piece, attack, distance to the possible flags, camps and repeated routes.
The models receive no deal seed, opponent setting or unobserved ranks.
Flag attempts still take priority. A defensive emergency at the root
retains the previous tactical response for the whole rotation.
Only the shared simulator resolves a move.

[Training fixtures](ReplyTraining/games.jsonl) contain 32 deployments
and all 128 games from the full-budget route planner development run.
One row stores the seed, four armies and four move lists. The offline
[Swift fitter](ReplyTraining/main.swift) verifies each replay as it
extracts the active player's view and legal moves. It skips positions
that need immediate defense. It learns from the previous planner's
choices for the partner and from frozen Ultimate for the opponent.
Only the two sets of 32 rounded weights and feature calculation belong
to the search. The training data and fitter stay in QA.

The fitter optimizes a regularized conditional choice model over all
legal moves per position. The first 24 deals (49,501–49,524) supply
training examples. The other eight (49,525–49,532) check how often the
highest-scoring action matches the recorded choice. All 32 are development
deals. These figures measure the ranking model alone, before flag overrides.

| Model | Training choices | Check choices | Exact match |
| --- | ---: | ---: | ---: |
| Opponent | 1,805 | 655 | 45.50% |
| Partner | 3,289 | 1,147 | 49.17% |

Short development runs on subsets of 49,501–49,564 also tried changing
the value of a formation and mixing different opponent styles. We kept
a single response model per role. With 32 samples on 49,501–49,532 the
development version scored 39/64 (60.94%) against Ultimate and 57/64
(89.06%) against Expert. The checked-in search repeated all 32 sampled
middle moves with the same work. No development games enter validation.

## Reproduction

Run on macOS at `9478eb4` with the full `229a151` commit available locally.
The first command after setup checks that fitting reproduces both sets of
weights. The final command repeats the validation data. Use other seeds
for new measurements.

~~~sh
set -e
lab=QA/BoardGames/Benchmark/Junqi
out=$(mktemp -d)
bash "$lab/ReplyTraining/check.sh" "$out/fit"
bash "$lab/build.sh" "$out/tactics"
"$out/tactics/junqi" --team-prototype
bash "$lab/build.sh" "$out/match" --team-match
TEAM_MATCH_BINARY="$out/match/team-match" python3 -B "$lab/test_compare.py"
python3 -B "$lab/compare.py" "$out/match/team-match" 49701 128 "$out/results" \
    --team-prototype --jobs 12
~~~

## Fresh validation on December 28, 2026

We fixed the search before running seeds 49,701–49,828. Each opponent
played the same 128 deployments twice, once on each team. A draw earns
half a point. The 95% intervals resample whole deployments 5,000 times.
The thresholds apply to the unrounded point scores.

**Both point estimates passed.** Both intervals extend below the target.
This is evidence for the candidate against these two frozen opponents.
It does not establish a lower bound on performance against other players.

| Frozen opponent | Wins / draws / losses | Score | Paired 95% interval | Seats 0+2 / 1+3 | Target |
| --- | ---: | ---: | ---: | ---: | ---: |
| Ultimate | 155 / 0 / 101 | 60.55% | 54.69–66.41% | 60.94% / 60.16% | 55% |
| Expert | 215 / 0 / 41 | 83.98% | 78.91–88.67% | 86.72% / 81.25% | 80% |

On replays we compared the old and new response functions on actual
acting views for the next enemy and partner turns following each
non-urgent search. Across both opponents, the exact match rate on
18,261 enemy decisions rose from 24.58% to 34.04%. On 18,261 partner
decisions it rose from 31.38% to 47.89%. These are correlated decisions
from the new candidate's games. Sampled deployments can induce other
observations in the actual search. Better prediction on real positions
alone cannot establish the reason for a change in strength.

### Timing and correctness

On a shared arm64 Mac with 12 jobs, the median, p95 and maximum across
24,525 decisions were 211, 1,097 and 4,204 ms. All 24,312 searches
finished 32 samples, with 143,442,849 simulated moves in total.
The remaining 213 decisions took identified flags. There were no
fallbacks. A single worker repeated one middle decision per deployment,
cycling the two opponents and both teams. All 128 choices, sample counts
and transition counts matched. The single-worker median was 142 ms.

The frozen host replayed every action from the deal seeds and verified
all 512 results. No deployment recurred from the two previous Phase 5
ranges. No rule or hidden-information discrepancies were observed in
the match checks, 500,618 simulator plays, 500 original AI choices or
18,120 sampled deployments. Those checks cover specific samples.

The search passed all 40 mandatory rotated positions across 19,864
related layouts and 11 defense checks. The 245 decisions included 15
at serious heat and 135 at critical heat, with maxima of 284 and 267 ms
respectively. A separate interruption harness cancelled before and after
the first complete sample pair for each seat. No cancelled search returned
a move. Expiring the budget during the third sample retained the result
from the first two. The thermal checks use injected budgets on macOS.
Phone performance is unmeasured.

## Phase 6 regression

The [early defense change](TeamOpen.md) at `d1e18c9` also applies to
Team Hidden. We repeated the 49,701–49,828 comparison against both
opponents. All 512 game histories and all 24,525 move and work counts
matched this validation exactly, with no new independent observations.
The scores remained 60.55% against frozen Ultimate and 83.98% against
Expert. A separate frozen replay verified all outcomes. On a shared Mac
the median, p95 and maximum were 280, 1,542 and 7,201 ms. A single worker
repeated 128 middle decisions and the ten slowest ones. Each move and
work count matched. The slowest repeat took 2,810 ms.

The [locked comparisons with the timing reserve](TeamOpen.md#locked-comparisons-at-42fb5e5)
repeat these same deployments. No Team Hidden decision changed.
