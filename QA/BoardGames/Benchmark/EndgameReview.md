# Immediate wins, Flip endgames and benchmark profiles

December 27, 2026 · Swift 6.4.4 · Release on arm64 macOS

The gameplay changes are in `6c1738f` and the profile checks are in `d2cb9c3`. We compared them with [the previous PR revision](PracticeReview.md) at `083f563`. These are matched repeats of known openings. They test specific tactics and strength against the listed opponents. They do not establish a human rating or how often players encounter these positions.

## Gameplay checks

- **Xiangqi.** In the legal 97-ply regression game, Black can mate with (6,6)→(6,3). Previously, the first search iteration took 10,153 nodes to complete. Under the 10,000 and 5,000 node caps, Ultimate chose (0,7)→(1,5) and Red could mate with (0,1)→(1,1). The shared Chess and Xiangqi search now checks terminal moves before extending captures. That scan consumes the existing budget. Black now wins under nominal, Low Power, serious and critical inputs. We supplied those inputs at the macOS budget initializer in a separate Release harness. Actual device heat, power use and timing remain unmeasured.
- **Junqi Flip.** Near the move limit a reveal can expose a flag or uncover an attacker. Ultimate now favors a visible move on a tie with an uncertain flip. The last piece can be inferred from public reveals. A legal flag capture still wins on the final turn. At ply 238 it now chooses 54→7 on seed 24,345 and 14→19 on seed 32,673. Neither gives the opponent a winning reply. Only the first position was an Ultimate loss in the original matches. For the other, we asked Ultimate to play the seat originally held by Expert.
- **Why the change covers earlier turns.** The first trial protected the last two turns but let Ultimate flip an enemy company beside its own flag one turn earlier on seed 32,673. We extended the tie preference to the full three-ply search plus its final-turn extension. Both games now draw. Comparing against all legal continuations with the deal known to the checker found no missed outcomes on 119 positions from the final two turns from the old games or 124 from the new ones, under both normal and critical budgets. The player still sees only the masked board.

## Matched results

Each opening or deal was played in both seats. A draw earns half a point. The intervals use 5,000 bootstrap samples of whole pairs. For Chess and Xiangqi we rebuilt the comparison by playing both versions. For Junqi we matched the new games to previous replay records. We checked seeds, seat assignments and initial states before comparing moves.

| Ultimate against Expert | Offset | Games | Previous | New (95% interval) | Wins / draws / losses | Identical replays |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Chess | 12,288 | 64 | 100% | 100% [100, 100] | 64 / 0 / 0 | 60 |
| Xiangqi | 12,288 | 64 | 100% | 100% [100, 100] | 64 / 0 / 0 | 60 |
| Junqi Flip | 23,520 | 2,048 | 62.2% | 62.2% [60.4, 64.0] | 1,258 / 31 / 759 | 2,020 |
| Junqi Flip | 32,000 | 2,048 | 61.7% | 61.7% [59.7, 63.6] | 1,248 / 31 / 769 | 2,021 |
| Junqi Open | 23,520 | 192 | 82.8% | 82.8% [77.6, 87.5] | 159 / 0 / 33 | 192 |

Across the 4,096 Flip games three losses and two wins became draws. In both previous wins Ultimate had revealed a piece and captured it two turns later. The net gain was half a point in 4,096 games. Flip remains below the 75% target. The perfect Chess and Xiangqi intervals reflect the small observed samples. All 96 control replays through Expert matched byte for byte across the four modes at offset 10.

## External opponents

We also played 32 pairs per opponent at offset 12,288, with a single search thread and 1,000 nodes. Reduced UCI skill can vary between runs. The settings and separate local executables are described in the [reference guide](External.md).

| Game | Opponent | Skill | Wins / draws / losses | Score (95% interval) |
| --- | --- | ---: | ---: | ---: |
| Chess | Fairy-Stockfish | 0.5 | 62 / 1 / 1 | 97.7% [93.8, 100] |
| Xiangqi | Fairy-Stockfish | 0.3 | 64 / 0 / 0 | 100% [100, 100] |
| Chess | Stockfish 19 | 0 | 62 / 0 / 2 | 96.9% [92.2, 100] |

The verifier rejected all six damaged copies of the Rapfi and KataGo records. Bad engine hashes, comma-containing network identifiers and zero budgets produced exit 2. The unmodified controls produced 24 columns per row. We also verified 576 archived KataGo games and 256 archived Rapfi games and checked older single-folder reports with `--allow-legacy`. The site build checked 16 pages across four languages, including both higher levels in the practice instructions and Go pass guidance.

## Reproduce

Run from the repository root. Set `fairy` and `stockfish` to the absolute paths to the classical Fairy-Stockfish and Stockfish 19 executables described in the [reference guide](External.md). The external games require no separate weights. The native runs below work independently.

```sh
set -eu
work=$(mktemp -d)
for revision in 083f563 d2cb9c3
do
  src="$work/$revision"
  mkdir "$src"
  git archive "$revision" Games/Board Packages/BoardKit QA/BoardGames/Benchmark |
    tar -x -C "$src"
  package="$src/QA/BoardGames/Benchmark"
  swift build -c release --package-path "$package"
  bench="$package/.build/release/BoardBenchmark"
  "$bench" --games chess,xiangqi --match ultimate --skip 12288 --pairs 32 --check --check-target --output "$src/duels"
  for start in 23520 32000
  do
    "$bench" --games flip --match ultimate --skip "$start" --pairs 1024 --check --output "$src/flip-$start"
  done
  "$bench" --games open --match ultimate --skip 23520 --pairs 96 --check --check-target --output "$src/open"
  for level in medium hard expert
  do
    "$bench" --games chess,xiangqi,flip,open --match "$level" --skip 10 --pairs 4 --output "$src/$level"
  done
done
for level in medium hard expert
do
  cmp "$work/083f563/$level/replays.jsonl" "$work/d2cb9c3/$level/replays.jsonl"
done
```

For the external checks use the second executable and directory from the loop above.

```sh
run_reference() {
  "$bench" external --game "$1" --engine "$2" --binary "$3" --skill "$4" \
    --nodes 1000 --level ultimate --skip 12288 --pairs 32 --output "$src/$1-$2"
  "$bench" external report "$src/$1-$2"
}
run_reference chess fairy "$fairy" 0.5
run_reference xiangqi fairy "$fairy" 0.3
run_reference chess stockfish "$stockfish" 0
```

The measured runs split Chess, Xiangqi and external matches into contiguous batches of four pairs. Flip used 128 pairs per batch and Open used 48. Check the combined openings for each row. The target check on Flip is expected to fail. All current and previous controls used the same opening generator.
