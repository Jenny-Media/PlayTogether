# Team Hidden Ultimate paired benchmark

Phase 5 tests the opt-in simulation policy from `9b40395` without changing
the app. The match driver at `c838d87` builds both opponents from
`229a151d79b3ec268d788bdfb314c7d77577d7bc`, the reference used for the
[simulator comparison](Simulator/README.md). The default driver still
uses the older `8ff41cc` opponents.

For the subsequent candidate see [Team Hidden routes](TeamRoutes.md).
Its results have a separate validation range. To reproduce the original
search with the repaired runner, use revision `d4bf393` for these commands.

## Reproduction

From the repository root, with the full reference commit available locally,
use two empty build directories. The last command creates its output directory.
It replays the published deal range. Use different seeds for fresh validation.

~~~sh
set -e
lab=QA/BoardGames/Benchmark/Junqi
out=$(mktemp -d)
bash "$lab/build.sh" "$out/tactics"
"$out/tactics/junqi" --team-prototype
bash "$lab/build.sh" "$out/matches" --team-match
TEAM_MATCH_BINARY="$out/matches/team-match" python3 -B "$lab/test_compare.py"
python3 "$lab/compare.py" "$out/matches/team-match" 49501 64 "$out/results" \
    --team-prototype --jobs 12
~~~

To inspect one pair, run `"$out/matches/team-match" --team-match ultimate 49501 1`.
Use `expert` for the other opponent. Each line contains one game. Both
drivers reject the other build's match command.

## What is measured

- Each of 64 new deployments is played four times. Seat 0 opens. The
  prototype plays seats 0 and 2 together, then 1 and 3 together against
  each opponent. The driver checks both hosts accept every move and agree
  on turns and the final result. The report checks deployment identity
  across sides and opponents and rejects duplicate deals.
- The prototype gets only the acting seat's projection. Its random stream
  starts at `0x5445414D00000000 + ply` for each decision. This uses the
  public move count and is independent of deployment, opponent and worker
  scheduling. Each teammate receives its own masked history. After a
  choice, the test driver checks rank evidence against the actual pieces.
- The Mac uses the normal budget of 32 sampled deals with an eight-second
  cooperative deadline. Known flag captures can skip the search. A
  partial search retains only complete comparisons. A fallback uses Expert
  before any complete comparison. Timings include projection and selection
  and exclude the evidence check. Work counts exclude reconstructing deals.
- A win scores one point and a draw scores half. The 95% intervals use
  5,000 bootstrap samples of whole deal pairs with replacement, using
  Python random seed 109. The score targets are 55% against frozen Ultimate
  and 80% against Expert. We held the candidate fixed throughout the run.

## Results from December 27, 2026

Keep the current Ultimate policy. The prototype missed the 55% target
against frozen Ultimate. Even the top of its paired interval was below
the target. Its point score against Expert exceeded 80%, with an interval
that includes values below 80%. The 64 deals used seeds 49,501–49,564.

| Frozen opponent | Wins / draws / losses | Score | 95% paired interval | Seats 0+2 / 1+3 | Pairs won twice / split / lost twice |
| --- | ---: | ---: | ---: | ---: | ---: |
| Ultimate | 45 / 0 / 83 | 35.16% | 27.34–42.97% | 40.62% / 29.69% | 6 / 33 / 25 |
| Expert | 106 / 0 / 22 | 82.81% | 75.78–89.06% | 85.94% / 79.69% | 44 / 18 / 2 |

The prototype won by flag capture 43 times against Ultimate and 85
times against Expert. Immobilization accounted for its other 2 and 21
wins respectively. The opponents won all 105 of their games by flag
capture. Against Ultimate, 43 losses involved the flag of the prototype
seat that had just moved and 40 involved its partner's flag.

### Search work and timing

Optimized Swift 6.4.4 on arm64 macOS. The paired comparison used 12
concurrent jobs on a shared Mac. Timing includes host load. The separate
one-worker check repeated one middle decision per seed, cycling the two
opponents and two sides. All 64 moves, completed deal counts and transition
counts matched. These timings do not measure iPhone performance.

| Run | Decisions | Median ms | p95 ms | Maximum ms |
| --- | ---: | ---: | ---: | ---: |
| Against Ultimate | 9,839 | 899.6 | 1,757.5 | 4,699.7 |
| Against Expert | 8,622 | 929.8 | 2,004.5 | 4,951.3 |
| Same 64 positions in the paired run | 64 | 909.4 | 2,106.9 | 3,519.1 |
| One worker on the 64 positions | 64 | 599.2 | 1,251.4 | 1,910.4 |

Across 113,332,209 simulated transitions, 18,366 decisions completed
all 32 deals. The other 95 took identified flags immediately. No partial
comparisons or Expert fallbacks determined a move.

### Replay checks and interpretation

A separate post-game check regenerated the armies from the published
seeds with the frozen host, replayed all 256 games and recomputed the
winners and scores. The recorded layouts and outcomes agreed throughout.

On each losing deal we examined the position four moves before the end
using the actual ranks. For every move by the prototype team, the opponent
had a reply that won immediately or left every legal partner answer open
to an immediate victory by the fourth seat. None of the 105 losses had
a surviving alternative at that point. The same check on intentionally
losing continuations of the tactical fixtures found the saving 41→24
move on the last team turn in `ally` and the previous one in `hidden-rear`.

That result bounds where to investigate next. The opponent might need
information unavailable during play to find the forcing line. The replay
does not establish a cause or a winning strategy. Look earlier than the
last rotation and examine how the prototype allows attacks to develop
against either teammate. The strength results do not support adoption.
