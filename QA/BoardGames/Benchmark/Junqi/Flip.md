# Phase 7 Junqi Flip

The local candidate at `85217d6` is opt-in through the benchmark driver.
The app continues to use the existing policies at every level. The frozen
opponents are the unmodified Swift sources at `229a151`. Neither model
weights nor an external engine are needed for Flip.

## Information and search

- The only input is the acting player's projection. Both seats observe
  every reveal. Subtract those cards from the two armies, including
  captures and trades. Reconstruct a legal completion of the public
  history and require its projection to match exactly.
- A reveal has no default result. Branch once per remaining owner and
  rank, weighted by copies. A branch exchanges two still covered slots
  on its own copy. Concealed pieces cannot move or be taken. The shared
  simulator applies the move. Subsequent draws are without replacement.
- Before refinement, check all actions for immediate wins and losses,
  stopping early on a certain win. With more than one covered station
  left after our move, there is still a legal reveal after any reply.
  Only a flag capture can win immediately there. Otherwise play out
  every reply, including the last possible reveal.
- Prefer a safe move. One deliberate exception applies when only the
  enemy flag is visible, a friendly mobile card remains, at least four
  cards are covered and the move limit lies beyond the flag search
  horizon (one move plus six reply plies). A reveal on a direct
  ordinary attack route can risk exposing our own flag as the single
  losing draw. Its probability counts against the move. The player still
  gets a reply after a favorable draw. We never apply this exception to
  an attack on our exposed flag. Within the horizon, omit root positional
  bonuses and repetition costs even for the initial fallback.
- Favor stations covered by friendly pieces. Penalize nearby unguarded
  stations and open approaches through camps. After the initial pass,
  compare up to four reveal sites and all remaining visible moves at
  equal depths. Each proposed reveal includes every possible card before
  comparing sites. Evaluate replies separately after observing each
  outcome, with independent alpha-beta windows.
- Search up to two reply plies before either flag appears and six during
  a flag race. Extend selected captures and flag defenses. With more
  than two cards left, approximate subsequent reveals with the current
  position's evaluation. Search actual further reveals in small endings.
  The shortlist, selective replies and static estimates can miss better
  plans. The search is bounded. It cannot prove optimal play.
- A completed iteration replaces the previous choice. An interruption
  during refinement keeps the last complete choice. Task cancellation
  discards the answer. The mandatory root pass runs even if the budget
  has expired. Refinement starts only if the mandatory pass leaves room
  in the 4,800-transition allowance, reduced in low power and heat.
  Even at nominal power the mandatory pass itself can exceed that
  allowance. A fully revealed test board required 6,026 transitions.

## Development

Used seeds 47,001–47,640 from the earlier Flip development range. Counts
are paired deals per opponent. Treat all these comparisons as exploratory.

| Trial | Deals | Score vs Ultimate | Score vs Expert |
| --- | ---: | ---: | ---: |
| Initial visible search with chance at the root | 128 | 48.24% | 63.48% |
| Five-ply sampled continuations with Expert replies | 64 | 56.25% | 74.22% |
| Same sampled policy on the next deals | 256 | 47.27% | 66.31% |
| Favor defended reveals, two opening reply plies | 128 | 52.54% | 66.99% |
| Same approach on the next deals | 256 | 54.20% | 67.58% |
| Avoid every immediate loss when possible | 256 | 46.19% | 65.33% |
| Allow one risky draw on direct attacks | 256 | 49.90% | 66.70% |
| Allow that risk on any reveal in the race | 256 | 50.10% | 66.70% |

The last three trials used identical decks (47,385–47,640). The broader
exception gained one point in 512 games against Ultimate. We kept the
direct attack restriction and required a mobile friendly draw to remain.
The rollout experiment and tuning switches are outside the product.

## Paired validation

Fixed the search before validation. The 1,024 unique decks on seeds
42,001–43,024 did not overlap the 640 decks used in these trials.
Both seats played every deck against both opponents. Draws earn half
a point. The intervals use 5,000 bootstrap resamples of complete pairs
with seed 109.

| Opponent | Wins / draws / losses | Score | 95% interval | Seat 0 / 1 | Median / p95 / max ms |
| --- | ---: | ---: | ---: | ---: | ---: |
| Ultimate | 1,032 / 74 / 942 | 52.20% | 50.46–53.93% | 51.76 / 52.64% | 7.30 / 31.21 / 87.66 |
| Expert | 1,341 / 31 / 676 | 66.24% | 64.43–68.09% | 65.43 / 67.04% | 7.37 / 33.96 / 100.91 |

**Flip missed both comparison targets.** The observed advantage over
Ultimate was modest. Frozen Ultimate itself scored 62.94% against
Expert on these decks (1,270 wins, 38 draws, 740 losses). Subtracting
that score within each deck gives a gain of 3.30 percentage points for
the prototype, paired 95% interval +0.95 to +5.69. Keep Flip experimental.
The two aggregate scores against Expert are rounded independently.

Against frozen Ultimate, the candidate scored 81.77% on the 1,015 games
where the opposing flag appeared first and 21.57% in the 976 games where
its own appeared first. The other 57 games ended in draws with both flags
covered. The first group and the second group include different positions
and reveal choices. This association suggests a separate test of defensive
play after an early reveal. It cannot isolate how much is due to the draw.

### Checks on this build

- All nine fixtures passed from both starting seats. The host checked
  13,876 distinct reveal branches and 607,182 replies. The search passed
  216 cutoffs and 64 comparisons across equivalent views under nominal,
  low-power, serious and critical budgets. The package tests also cover
  cancellation, an expired deadline and drawing the last copy of a card.
- A separate local replay program rebuilt every deck from its seed with
  the frozen host. It verified all opponent moves, 193,200 plies and all
  4,096 results. Four games ended by immobilization, 105 reached the
  limit and 3,987 ended by flag capture.
- After play, an inventory check compared public rank counts and each
  chosen transition with the host for all 96,785 decisions. Across
  these decisions the search visited 60,615,186 root reveal branches.
  Reversing the still covered slots for one middle decision per game
  changed 4,091 decks. All 4,096 moves, depths and work counts repeated.
- The normal search log records root reveal branches (one per distinct
  card at each visited station), all simulated transitions and the last
  completed reply depth. A guaranteed win may end the first pass early.
  Depth zero includes immediate moves and interrupted refinements.
- Times include projection and search on arm64 macOS with Swift 6.4.4
  and ten game workers. Across both opponents, median, p95 and maximum
  were 7.34, 32.56 and 100.91 ms. No physical device or human tests ran.

### Reproduction

Run from the repository root with the frozen commit available locally.
These commands repeat used decks. Select unused deals for new validation.

~~~sh
set -e
lab=QA/BoardGames/Benchmark/Junqi
out=$(mktemp -d)
bash "$lab/build.sh" "$out/tactics"
"$out/tactics/junqi" --duel-prototype flip
bash "$lab/build.sh" "$out/duel" --duel-match
python3 -B "$lab/compare.py" "$out/duel/duel-match" 42001 1024 "$out/flip" \
    --variant flip --duel-prototype --jobs 10
bash "$lab/build.sh" "$out/team" --team-match
DUEL_MATCH_BINARY="$out/duel/duel-match" TEAM_MATCH_BINARY="$out/team/team-match" \
    python3 -B "$lab/test_compare.py" -v
~~~

The ordinary match driver still uses the app policy and its original
`8ff41cc` reference. For additional audit evidence the local validation
archive retains the frozen replay program, visibility check, control
games, analysis, raw paired replays and build hashes.
