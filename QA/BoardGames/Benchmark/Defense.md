# Ultimate follow-up for Junqi Flip and Gomoku

December 27, 2026 · Swift Release · arm64 macOS · baseline `7d624c9`

Both changes helped on fresh starts. Junqi Flip is still well below the 75% goal against Expert. Gomoku still has a large first-player advantage. The 95% interval for White's **improvement** against Rapfi excludes zero, while the interval for its **score** spans 50% (48.4–65.6%).

| Opponent and seat | Opening set | Games per version | Previous | New | New W/D/L | Change in points, paired 95% interval |
| --- | --- | ---: | ---: | ---: | --- | --- |
| Flip vs Expert, both seats | Original | 2,048 | 53.2% | 62.2% | 1,258/31/759 | +9.0 [6.4, 11.5] |
| Flip vs Expert, both seats | Fresh | 2,048 | 55.2% | 61.7% | 1,248/31/769 | +6.5 [3.8, 9.1] |
| Gomoku vs Rapfi, White | Original | 64 | 51.6% | 62.5% | 40/0/24 | +10.9 [0, 21.9] |
| Gomoku vs Rapfi, White | Fresh | 128 | 42.6% | 57.0% | 73/0/55 | +14.5 [5.5, 23.0] |
| Gomoku vs Rapfi, both colors | Fresh | 256 | 68.9% | 76.2% | 195/0/61 | +7.2 [2.7, 11.5] |
| Gomoku vs Expert, White | Fresh | 64 | 81.3% | 81.3% | 51/2/11 | 0.0 [−6.3, 5.5] |
| Gomoku vs Expert, both colors | Fresh | 128 | 90.6% | 90.6% | 115/2/11 | 0.0 [−3.1, 2.7] |

On fresh deals Flip scored 61.5% going first and 61.9% going second. Draws rose from 8 to 31, and wins increased by 121. Against Rapfi, Black reproduced all 192 prior games exactly, scoring 95.3% on each set. Black also reproduced all 64 games against Expert.

Each version played both seats on identical starts. The table includes overlapping subsets. Draws score half a point. We calculated the change per opening, averaging the two seats for combined results, then resampled those differences 5,000 times with the benchmark's bootstrap. The original Rapfi set was used during development. The fresh openings were reserved for validation. These results measure the listed opponents at their stated settings.

## Decisions

- Flip uses only the player's projected view. It removes every publicly flipped piece from the remaining rank counts, including casualties. It weighs the risk of losing a piece or flag immediately, the chance of revealing a friendly attacker near the opposing flag, and whether camps, headquarters or railway turns change those chances. The search still approximates later reveals. There is no access to the host deck. A test changes the hidden piece at the chosen station and checks that the decision stays the same.
- Gomoku White reuses positions reached through different orders of play and searches forcing fours and fork defenses beyond the usual cutoff. The normal White budget rises from 90,000 to 240,000 nodes and from 10 to 14 nominal plies. The existing 22-ply cap, thermal and time safeguards apply. The 320,000 and 450,000 node variants also changed threat handling, took longer and scored less well on the original set. Black retains its original search. A regression test exercises the defense from seed 15757.
- Rapfi used one thread and 100 nodes, with the [same executable](External.md) as before. One process failed at startup. Rerunning its eight pairs completed the set, and the final rebuild reproduced all 128 original games from the selected development version. The external report command checked all completed match records.

## Validation and cost

- 22 Junqi and 15 Gomoku Release package tests passed. BoardGamesCI passed all 297 tests on the existing iPad Pro 13-inch M5 simulator, iOS 27.3, with a separate QA bundle suffix. Easy through Expert matched the prior 360 replay records byte for byte across 15 modes at offset 10 and four pairs per step.
- The maximum batch p95 under concurrent Mac load was 18.4 ms for Flip, 1,278 ms for Gomoku against Rapfi and 1,400 ms against Expert. In a separate four-pair Gomoku run against Expert at offset 7,500 the Mac p95 was 368 ms and the whole benchmark process peaked at 33,947,648 bytes resident. No physical-device or battery measurements were made.

## Reproduce

Run from the repository root. Set `rapfi` to the absolute path of the [reference binary](External.md). This compares the historical policies at `7d624c9` and `aa99449` with separate builds and output folders. For the original sets substitute 23,520 for the Flip offset and 12,288 with 64 pairs for Rapfi.

```sh
set -eu
work=$(mktemp -d)
for revision in 7d624c9 aa99449
do
  src="$work/$revision"
  mkdir "$src"
  git archive "$revision" Games/Board Packages/BoardKit QA/BoardGames/Benchmark |
    tar -x -C "$src"
  package="$src/QA/BoardGames/Benchmark"
  swift build -c release --package-path "$package"
  bench="$package/.build/release/BoardBenchmark"
  "$bench" --games flip --match ultimate --pairs 1024 --skip 32000 --check --output "$src/flip"
  "$bench" --games gomoku --match ultimate --pairs 64 --skip 16384 --check --check-target --output "$src/gomoku"
  "$bench" external --engine rapfi --binary "$rapfi" --game gomoku --level ultimate \
    --nodes 100 --pairs 128 --skip 16384 --output "$src/rapfi"
  "$bench" external report "$src/rapfi"
done
```

The recorded runs used contiguous batches of 128 deals for Flip, eight openings for native Gomoku and eight or 16 openings for original or fresh Rapfi. Weight each opening equally. Flip passes the progression check and fails the separate strength check (`--check-target`). These archived runners predate native and replay hashes. With today's runner, inspect one historical folder at a time using `external report --allow-legacy`.
