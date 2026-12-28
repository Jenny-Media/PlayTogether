# Phase 7 Junqi Flip

The candidate at `7a33548` is opt-in through the benchmark driver.
Its opponents use the unmodified Swift sources at `229a151`. The
[active tactical policy](#active-flip-ultimate-at-51720c2) has separate
benchmarks below. Both run offline in Swift.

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
  an attack on our exposed flag. Keep positional preferences for the
  fallback and shorter iterations. Omit root bonuses and repetition
  costs from the score when the iteration reaches the last ply.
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
  has expired. Ordinary refinement starts only if the mandatory pass leaves room
  in the 4,800-transition allowance, reduced in low power and heat.
  Even at nominal power the mandatory pass itself can exceed that
  allowance. A fully revealed test board required 6,026 transitions.
  [Known endings](#known-endings-at-7a33548) have a separate allowance
  for checking the final three or four plies.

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

## First paired validation at `85217d6`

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

## Endgame revision at `99539b6`

With three plies left, the initial candidate could still risk its own
flag even though a commander could stop every attacker. One of 45 cards
lost immediately on station 5. All 2,024 last moves after the other
44 draws of a card tied against the tested defense. The bonus for
attacking from that station exceeded the expected loss. A safe move
existed on the other flank.

When the remaining turns fit the search horizon, `99539b6` disabled
the risky exception and removed root bonuses and repetition costs
even before the first refinement. It chose 34→29 at nominal,
serious and critical budgets. None of 2,160 replies could win immediately.
The new regression compares the card outcomes, checks the fallback and
tests the complete choice under each budget. Opening work assertions now
request nominal power explicitly and test heat reduction separately.

In the earlier 4,096 games, 106 reached the last seven plies. Replaying
all 103 affected pairs changed 32 histories. All results stayed the same.
The earlier moves and work counts matched in every replayed game.

### Fresh comparison after the revision

Seeds 40,001–41,024 gave 1,024 distinct decks, disjoint from both the
earlier validation and the 640 development decks. The same paired method
ran with 12 workers on arm64 macOS. These are the results at `99539b6`.

| Opponent | Wins / draws / losses | Score | 95% interval | Seat 0 / 1 | Median / p95 / max ms |
| --- | ---: | ---: | ---: | ---: | ---: |
| Ultimate | 1,044 / 56 / 948 | 52.34% | 50.56–54.13% | 53.66 / 51.03% | 7.36 / 32.67 / 153.06 |
| Expert | 1,265 / 22 / 761 | 62.30% | 60.40–64.16% | 62.70 / 61.91% | 7.77 / 35.96 / 114.73 |

**Both scores remain below target.** On this batch frozen Ultimate
scored 60.60% against Expert (1,227 wins, 28 draws, 793 losses).
The paired gain of 1.71 percentage points has a 95% interval of
−0.66 to +4.13. This leaves the size and direction of the gain
uncertain. Different deals limit comparisons with the first batch.
Against frozen Ultimate the candidate again scored much better with
the opposing flag revealed first (83.22% in 1,034 games) than with
its own flag revealed first (19.60% in 972 games).

The frozen referee verified all 4,096 games and 187,892 plies. All
94,095 candidate inventories and chosen transitions matched the host.
The search examined 59,984,684 root reveal branches. Reversing the
remaining deck changed 4,092 of the 4,096 middle positions' underlying
deals. All decisions and work counts matched. The same 18 tactics,
216 cutoffs and 64 equivalent searches passed.

## Fallback correction at `0c03524`

Removing the repetition cost before refinement could turn a draw into
a loss with four plies left. In a fully revealed position, 16→11 tied
with 18→13 in the initial pass. The first move in board order repeated
an unrelated maneuver. After 9→13 the opposing commander in camp could
take the flag on the last ply after all 49 defenses.

The correction retains the earlier ordering whenever the completed
iteration stops short of the limit. Root costs drop out of the score
at the limit, with ties keeping the order from the preceding pass.
The restriction on risky reveals still applies before refinement.
The corrected search chose 18→13 at nominal, serious and critical power.
Against all 39 replies it found a defense and all 1,523 ensuing final
moves drew. The three-ply regression still produced 34→29.

### Locked validation repeat

At `0c03524`, repeating all 4,096 games on 40,001–41,024 changed
22 histories among the 79 games reaching the last seven plies.
All outcomes matched `99539b6`, as did the 2,048 control games.
The scores and intervals remain 52.34% (50.56–54.13%) against
Ultimate and 62.30% (60.40–64.16%) against Expert. This repeat adds
no independent deals. For the earlier 42,001–43,024 batch we also
replayed the 103 pairs that reached the affected turns. Nine histories
changed relative to `85217d6`, again without changing any results.

The referee reproduced all 187,892 plies of the full repeat. All
94,095 inventories and selected transitions matched, with 59,984,713
root reveal branches. The 4,096 middle decisions and work counts
repeated exactly when the remaining deck was reversed. All 18 tactical
positions and 216 cutoffs passed. Median, p95 and maximum thinking
times in the full repeat were 7.11, 32.17 and 95.16 ms on the Mac.

## Known endings at `7a33548`

On the other flank, the same repetition history favored the wrong
defense. After 18→13 the enemy commander could enter camp 11 from 5
and take the flag on 12 after every one of 49 replies. With identical
history and the commander on 9, defending camp 13 was essential.

With three or four plies left and at most one covered card, all
identities follow from public information. After checking immediate
threats, the search now compares legal continuations through the shared
simulator using only wins, draws and losses. It stops on a forced win.
The move order can still matter if the search runs out of time or work.
It retains a proven draw if available, otherwise it prefers an unresolved
move to one already known to lose.

This check allows up to 65,536 additional transitions at nominal power,
32,768 at low power, 16,384 under serious heat and 8,192 under critical
heat. It respects cancellation and the clock throughout. The test cutoff
for optional work applies once a draw has been secured. An already expired
clock leaves the immediate defense pass as the fallback.

- In the two package regressions the chosen defense avoided defeat on
  either flank at nominal, serious and critical budgets, including with
  optional work disabled. A separate host search checked 48 related
  positions with zero or one covered card. All 192 choices under nominal
  and critical budgets with and without optional work preserved a draw.
  After deliberately playing the wrong defense in 24 positions, both
  budgets found all 20 forced wins and held the four remaining draws.
- Of 4,096 games on seeds 40,001–41,024, only three reached a candidate
  decision eligible for this check. One history changed from `0c03524`
  and all results matched. The repeat adds no independent deals. Scores
  remain **52.34% against Ultimate and 62.30% against Expert**. On the
  earlier batch, replaying the same 103 pairs changed ten histories
  relative to `85217d6` and no results.
- The frozen referee reproduced 187,892 plies. All 94,095 inventories
  and selected transitions matched. The search visited 59,984,713 root
  reveal branches. All 4,096 middle decisions and work counts repeated
  when reversing the remaining deck. The 18 tactics, 216 cutoffs and 64
  equivalent searches passed. Median, p95 and maximum thinking times
  were 6.91, 30.88 and 92.54 ms on the Mac.

## Reproduction

Run from the repository root with the frozen commit available locally.
These commands repeat used decks. Select unused deals for new validation.

~~~sh
set -e
lab=QA/BoardGames/Benchmark/Junqi
out=$(mktemp -d)
bash "$lab/build.sh" "$out/tactics"
"$out/tactics/junqi" --duel-prototype flip
bash "$lab/build.sh" "$out/duel" --duel-match
python3 -B "$lab/compare.py" "$out/duel/duel-match" 40001 1024 "$out/flip" \
    --variant flip --duel-prototype --jobs 12
bash "$lab/build.sh" "$out/team" --team-match
DUEL_MATCH_BINARY="$out/duel/duel-match" TEAM_MATCH_BINARY="$out/team/team-match" \
    python3 -B "$lab/test_compare.py" -v
~~~

The ordinary match driver still uses the app policy and its original
`8ff41cc` reference. For additional audit evidence the local validation
archive retains the frozen replay program, visibility check, control
games, analysis, raw paired replays and build hashes.

## Active Flip Ultimate at 51720c2

The tactical search checks for an unblockable attack from a protected
camp before cutting off quiet moves or limiting the number of replies.
It needs time for the capture and verifies that the opponent cannot
take the other flag first. A positional bonus can no longer outweigh
the difference between losing earlier and surviving longer.

After 6→11, the move 14→13 set up a diagonal capture. It ranked tenth
and the search stopped at nine. All 54 defenses then lost to 13→7. In deal 42665
at ply 107, vacating camp 42 allowed either 36→42 or 46→42, followed by
42→43 after all 27 defenses. The new choices 53→54 and 5→0 avoid those
four-ply losses. The tests also check reduced budgets and a counterattack
when no move can save the flag. They do not establish a forced win.

Each batch used 1,024 decks from both sides against each opponent.
Scores include half a point for a draw. Intervals use paired 95%
bootstrap estimates. The first batch compares directly with the PR
before the fix. The second repeats the [original decks](VariantResults.md).

| First seed | Opponent | Wins / draws / losses | Score | 95% interval |
| ---: | --- | ---: | ---: | ---: |
| 43501 | Ultimate `aeb01bf` | 997 / 68 / 983 | 50.34% | 50.05–50.68% |
| 43501 | Expert `aeb01bf` | 1,243 / 42 / 763 | 61.72% | 59.79–63.67% |
| 48501 | Ultimate `8ff41cc` | 1,003 / 72 / 973 | 50.73% | 50.34–51.12% |
| 48501 | Expert `8ff41cc` | 1,255 / 34 / 759 | 62.11% | 60.18–64.06% |

The improvement is small. These are regression results for the app
policy. The Phase 7 prototype remains below both strength targets.

~~~sh
set -e
lab=QA/BoardGames/Benchmark/Junqi
out=$(mktemp -d)
sed 's/^rev=8ff41cc3fb5d0d4713c120da1189fbeeab0d63e0$/rev=aeb01bfb8ab85c581c427a37755a3fac8fce0e9c/' \
    "$lab/build.sh" > "$out/pre-fix.sh"
bash "$out/pre-fix.sh" "$out/direct"
python3 -B "$lab/compare.py" "$out/direct/junqi" 43501 1024 "$out/paired" --jobs 6 --variant flip
bash "$lab/build.sh" "$out/repeat"
python3 -B "$lab/compare.py" "$out/repeat/junqi" 48501 1024 "$out/locked" --jobs 6 --variant flip
~~~
