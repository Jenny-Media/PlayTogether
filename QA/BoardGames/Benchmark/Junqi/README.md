# Hidden Junqi tactical and paired checks

This macOS driver builds Swift sources outside the app. The reference module comes from the exact reviewed version of PR #109 at `8ff41cc`. Fetch that commit if it is missing from a shallow checkout. Both opponents use its original Junqi sources with the common BoardKit difficulty and time budget. Run from the repository root with Swift 6 and Python 3.

```sh
lab=QA/BoardGames/Benchmark/Junqi
out=$(mktemp -d)
bash "$lab/build.sh" "$out"
"$out/junqi"
python3 "$lab/compare.py" "$out/junqi" 23521 32 "$out/repeat"
```

The tactical run exits unsuccessfully for any miss. The 30 Hidden positions include restored endgames, direct flag attacks, exchanges opening railway lines, ranks inferred from movement, immobilization and the move limit. Each fixture contains legal deployments and coordinate pairs in play order. The test swaps every pair of unequal opposing ranks, retains only valid games with an identical masked history and checks that the decision stays identical. Variants test robustness and are correlated. They are not independent games.

- **safe** checks every legal reply through the host rules. No reply may win immediately.
- **win** requires an immediate victory when available on these layouts. Some swaps remove every winning move. The safety check still applies then.
- **lastTurnWin** requires victory at ply 240. Only one of 34 legal moves wins across all 102 layouts.
- **chance** preserves the only winning attempt in the 79-ply position even when swapping the unobserved headquarters makes it fail.
- **play** and **avoid** check specific tactical regressions from the package tests.

On the original 28 cases, Ultimate before the redesign passed 25/28 positions and 2,537/2,645 deployments. It missed last-regiment, two-defenders and two layouts of trapped-6901. The expanded suite replaces the all-draw limit case and adds two retreat positions. The previous redesign at `1883248` missed both retreats across 112 layouts. A possible engineer attack on the escape square is less serious than a guaranteed loss after trading the last playable bomb.

The paired runner accepts a **one-based first seed**, number of pairs, new output directory and optional `--jobs`. It uses the benchmark's Hidden generation order and checks unique layouts within the batch. Both opponents face the same deployments twice, swapping seats. The independent rule copies must agree on legal moves and the final result. Replays include the seed, candidate seat, opponent, full synthetic game and candidate decision times in nanoseconds. Draws score half. The 95% interval resamples whole pairs 5,000 times. The example repeats existing deals. Seeds 45,001–46,024 were used for the [final comparison](Results.md). Use a separate range for a new holdout.
