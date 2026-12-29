# Junqi tactical and paired checks

This macOS driver builds Swift sources outside the app. By default the reference module comes from the exact reviewed version of PR #109 at `8ff41cc`. Fetch that commit if it is missing from a shallow checkout. Both opponents use its original Junqi sources with the common BoardKit difficulty and time budget. Run from the repository root with Swift 6 and Python 3.

```sh
lab=QA/BoardGames/Benchmark/Junqi
out=$(mktemp -d)
bash "$lab/build.sh" "$out"
"$out/junqi"
python3 "$lab/compare.py" "$out/junqi" 23521 32 "$out/repeat"
python3 "$lab/compare.py" "$out/junqi" 23521 32 "$out/team" --variant teamHidden
```

The [five-variant simulator comparison](Simulator/README.md) uses its own
build script with the rules at `229a151` and a separate reference at
`51720c2` for the corrected Flip Ultimate decisions only. The older
`8ff41cc` opponents remain available for strength comparisons.

See the [five-mode results](Ultimate.md) for the latest local comparisons.
The [Flip reveal search](Flip.md) uses `--duel-prototype flip` with
the ordinary tactical binary and `--duel-prototype --variant flip` with
the Python runner and the `--duel-match` build. Flip seeds 40,001–41,024,
42,001–43,024, 43,501–44,524, 47,001–48,024 and 48,501–49,524 have
already been used.

During scheduling, the CLI handles SIGINT and SIGTERM even when a
background shell ignored SIGINT. It checks existing workers before
each launch and reaps its children on failure or interruption. A partial
directory can contain unfinished replays. Use a new directory to rerun.

Run the [Team Hidden prototype tactics](Prototype.md) separately with
`"$out/junqi" --team-prototype`. For [Phase 5 paired matches](TeamHiddenMatches.md)
use the dedicated `--team-match` build pinned to `229a151`. The ordinary
tactical and match commands keep their original policies and reference.
The [route planner](TeamRoutes.md), [learned replies](TeamReplies.md)
and [Team Open search](TeamOpen.md) use the same drivers. For Team Open
use `--team-prototype teamOpen` with the tactical binary and
`--team-prototype --variant teamOpen` with the Python runner.
Both tactical commands include the
[terminal checks](TeamOpen.md#terminal-outcomes-at-b425203).
Treat team seeds 46,701–46,828, 46,851–46,978, 48,401–48,528,
48,601–48,728, 48,801–48,928,
49,301–49,428, 49,501–49,564,
49,601–49,664, 49,701–49,828 and 49,851–49,978 as used.

Team and two-player Hidden replays record `usedComparison` for each
decision. It is true when the search compared scores, even if it kept
the original move. The report counts a comparison as `full` or `partial`
according to the number of deals. Without a comparison it counts a known
flag capture or a `fallback`. An interrupted team defense can therefore
count as a fallback with several completed deals. The replay preserves
those deals and the transition count. Older logs remain readable when
all decisions have either zero deals or a full batch. A partial batch
without attribution is ambiguous and the report rejects it.

For [two-player Open and Hidden](Duels.md), build with `--duel-match`.
Use `--duel-prototype open` or `--duel-prototype hidden` with the ordinary
tactical binary. Use `--duel-prototype --variant open` or
`--duel-prototype --variant hidden` with the Python runner and duel
binary. Reserve 46,101–46,228, 46,301–46,428 and 46,501–46,628 as used
along with the [earlier batches](Results.md). Use other seeds for new
validation. The Hidden prototype tests both orientations and checks every
move that the public rank solver would permit as a replacement.

## Hidden positions

The ordinary tactical command also tests Medium and Hard on three Hidden
endgames. For each level, both seat orientations of `two-defenders`
must avoid every immediately winning reply in all 49 matching layouts.
In `last-regiment` both orientations must keep the only winning attempt
in all 57 matching layouts, including the unseen flag swap where it fails.
In [shared-engineer](practice.json), two public railway moves have already
accounted for two engineers. The remaining engineer could occupy either
attacking square. Moving the last platoon between both attackers loses
against every legal allocation because they cannot both be engineers.
The driver tests the position after 56, 64 and 68 plies. Each prefix
has 56 matching layouts per seat orientation and level. This gives
424 checks for the first two deals and 672 more for the third.

The `--duel-prototype open` command also verifies the shared reply check
against every legal move and reply on 60 Open positions. It tests Medium,
Hard, Expert and both search fallbacks with expired budgets. Each must
avoid immediate loss when a safe alternative exists.
The [Open practice tests](../Tests/BoardBenchmarkTests/OpenDuelTests.swift)
replay fixed sequences covering a protected camp, a quiet blockade and
an equal trade, plus a game against a player repeating a rear move.
The Junqi package tests replay a bomb trade on Open deal 671 with both
seat assignments and three budgets. They also check a Flip rail attack
beside a locked headquarters piece, a quiet block and a winning counterattack.

The tactical run exits unsuccessfully for any miss. The 30 Hidden positions include restored endgames, direct flag attacks, exchanges opening railway lines, ranks inferred from movement, immobilization and the move limit. Each fixture contains legal deployments and coordinate pairs in play order. The test swaps every pair of unequal opposing ranks, retains only valid games with an identical masked history and checks that the decision stays identical. Variants test robustness and are correlated. They are not independent games.

- **safe** checks every legal reply through the host rules. No reply may win immediately.
- **win** requires an immediate victory when available on these layouts. Some swaps remove every winning move. The safety check still applies then.
- **lastTurnWin** requires victory at ply 240. Only one of 34 legal moves wins across all 102 layouts.
- **chance** preserves the only winning attempt in the 79-ply position even when swapping the unobserved headquarters makes it fail.
- **play** and **avoid** check specific tactical regressions from the package tests.

On the original 28 cases, Ultimate before the redesign passed 25/28 positions and 2,537/2,645 deployments. It missed last-regiment, two-defenders and two layouts of trapped-6901. The expanded suite replaces the all-draw limit case and adds two retreat positions. The previous redesign at `1883248` missed both retreats across 112 layouts. A possible engineer attack on the escape square is less serious than a guaranteed loss after trading the last playable bomb.

## Flip and team positions

The 49 additional positions use [variants.json](variants.json). A single integer in a move array is a reveal. Two integers describe a move. The first digit of a deck entry is its owner. The fixture loads the host record, then passes the AI the active player's round-tripped projection. Each retained swap must give the same decision.

- Flip tests the last mine, two possible final cards, flag approaches, immediate defense, and play at the move limit. Swap the first unseen card with each distinct alternative among the remaining cards.
- Team scenarios run at starting seats 0 and 3 with the entire position rotated. The active player depends on the move count. A recorded case can specify its original `mode`. Otherwise it runs in both team modes. Vary one masked army at a time by swapping unequal deployment ranks. Team Open reveals the partner's ranks. Both modes hide the opponents' ranks.
- **coverFlag** requires the recorded bomb trade and removal of the attacker on every equivalent layout. For each original deal and its rotation, the host checks that every next-seat reply leaves at least one partner response that prevents the fourth seat from winning immediately. A hidden swap can introduce another winning attack elsewhere.
- **intercept** requires the move that covers more attacker ranks than relying on the partner. **stayMobile** requires the acting seat to retain a legal move in endgames with one playable piece. Both check the full reply cycle on the original deal and its rotation.
- The defense checks enumerate legal replies with the host rules. The team oracle verifies that every actual rank remains possible before and after conditioning on the chosen exchange. The oracle runs after the engine has chosen, outside its timer, in both the tactical and match drivers.

## Team safety and time limits

Run `"$out/junqi" --team-safety` for the 12 [team safety checks](TeamSafety.md) alone. The normal tactical run also includes them. These extend two recorded games from variants.json. Both run at four starting seats. The driver checks every legal candidate is scored, stops refinement before it starts, and exercises critical, serious and normal budgets. For the headquarters case it also checks that swapping the partner's two hidden headquarters leaves the decision unchanged. The macOS driver builds its private BoardKit module with testing enabled to supply thermal states. The app build is unchanged.

## Paired games

The runner accepts a **one-based first seed**, number of pairs, new output directory, optional `--jobs` and `--variant hidden|flip|teamHidden|teamOpen`. Hidden is the default. It uses BoardBenchmark's generation order. It checks deck or deployment identity within a pair, distinct deals within a run, and identical deals across opponents. Both engines play every deal from both sides. In team modes one policy controls seats 0 and 2 and the other controls 1 and 3. A win by either teammate counts for that side.

The independent rule copies must agree on legal moves and the final result. Replays contain the seed, candidate seat or team parity, opponent, synthetic host game and candidate decision times in nanoseconds. Draws score half. The 95% interval resamples whole pairs 5,000 times. The examples repeat existing deals. See [Hidden results](Results.md), [variant results](VariantResults.md), [team defenses](TeamDefense.md), [team rotation results](TeamRotation.md), [team mobility reruns](TeamMobility.md) and [team safety reruns](TeamSafety.md) for used seed ranges. Choose unused deals for new validation.
