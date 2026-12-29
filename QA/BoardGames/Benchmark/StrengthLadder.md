# Practice strength ladder

The [Xiangqi recalibration](XiangqiLadder.md) covers the neural levels and a separate Fairy-Stockfish NNUE reference. See the [first five-level results](StrengthResults.md) for the baseline,
the three-game rebalance and the follow-up on 19×19 Go. The
[Go endgame rerun](GoEndgame.md) covers all three sizes after the
placement filter changed. The [remaining ten modes](PracticeLadder.md)
cover Gomoku, all Chinese Checkers layouts and all five Junqi variants.

Use the macOS [external runner](External.md) to measure each level against
fixed opponents. The native test suite measures the steps between levels.
Keep both measurements. Two adjacent policies can beat each other by the
desired margin while both lose every game to the same outside opponent.

## Reference settings

| Game | Reference | Settings per move |
| --- | --- | --- |
| Chess | Stockfish | 1,000 nodes at skills 0, 3, 8 |
| Chess | Fairy-Stockfish classical | 1,000 nodes at skill 0.5, a separate historical reference |
| Xiangqi | Fairy-Stockfish classical | 1,000 nodes at skills 0.3, 1, 4 |
| Gomoku | Rapfi freestyle | 10, 100, 1,000 nodes |
| Go 9×9, 13×13 and 19×19 | KataGo, g170-b6c96 | 1, 2, 12 visits, fixed symmetry |

Each setting gets all five levels, the same distinct openings for that mode
and both seats per opening. A draw counts as half a point. These budgets
do not represent human ratings or guarantee monotonic reference strength.
For Go, check the signed margin as well as points earned. The game uses
the app's area scoring, with no agreement to remove dead stones. Junqi
and Chinese Checkers still use the [native tests](README.md).

## Reproduce a panel

Use Python 3.9+ and the [separately installed references](External.md).
Keep both `GoCore_GoCore.bundle` and `XiangqiCore_XiangqiCore.bundle` next to the executable. From the repo root,
with shell paths set as in the individual reference examples, run

```sh
qa=QA/BoardGames/Benchmark
swift build -c release --package-path "$qa" --product BoardBenchmark
bench="$qa/.build/release/BoardBenchmark"
export STOCKFISH="$stockfish" FAIRY="$fairy" RAPFI="$rapfi" KATAGO="$katago" GO_NET="$go_net"
python3 -B -m unittest discover -s "$qa" -p test_ladder.py
out=$(mktemp -d) || exit 1
python3 -B "$qa/ladder.py" "$bench" "$out/before" --skip 14336 --pairs 12 --jobs 4
python3 -B "$qa/ladder.py" "$bench" "$out/before" --skip 14336 --pairs 12 --verify --summary "$out/before.csv"
```

These are repeat openings. Save the original executable and its bundles
before rebuilding. Use a new directory for the candidate. Compare the
engine and network hashes, settings, offsets, sizes and `batchPairs` across builds.
The native hash should match the corresponding executable. Weakened UCI
engines can vary their play even against unchanged code. A new batch starts
a new engine process. Keep the same batching and level order between builds.
KataGo's one- and twelve-visit continuations can vary across process
boundaries even with fixed seeds and symmetry. Use two visits for the
primary Go comparison and inspect unchanged Easy and Ultimate replays.

* Use `--games chess xiangqi` to select a subset, or `--pairs 1` to smoke test.
  A full panel plays 190 games per pair. The default is 32 pairs with one job.
* The deepest large-board Go profiles split into single-opening batches.
  `--batch-pairs N` overrides batching across the entire panel. Keep the same
  batching when verifying. Each worker runs a separate single-threaded
  opponent. Concurrent runs are unsuitable for latency comparisons.
* The Swift reporter verifies every opening, seat, continuation, score and
  replay hash. The wrapper checks the complete matrix, binary identities,
  settings and exact offsets. `ladder.csv` has one row per level and batch,
  including per-batch confidence bounds, seat splits and mean Go margins.
  Console scores pool half-points across batches. `--summary FILE` exports
  one row per setting and level with pooled counts, scores by seat and
  point margins. Never average intervals.
* `--collect` can regenerate a missing CSV from complete batches.
  `--verify` requires the existing CSV to agree with the checked runs.
  Both require the same local binaries and network. Neither starts opponents.

## Native progression

Use `--check-progression` with any selection of games or `--games all`.
It checks the higher level's score, inclusively, over at least 32 pairs.
The outer steps (Medium over Easy, Ultimate over Expert) aim for 70–85%.
The inner steps (Hard over Medium, Expert over Hard) aim for 65–80%.
Use `--check` to also require a paired lower 95% bound above 50%.
The historical `--check-target` remains available separately.

```sh
"$bench" --games chess,xiangqi,go9,go13,go19 --pairs 32 --skip 8768 \
  --check --check-progression --output "$out/native"
```

For independent confirmation [reserve different offsets](README.md#choosing-openings).
For product decisions also play complete games from the normal initial board.

In three-, four- and six-player races, inspect `wins`, `losses`, `otherWins`
and `draws` alongside the score. A win by another seat splits the points.
For example, when comparing Medium to Easy in a six-player race, four more
seats play at Medium. If those four win most races, the score can stay near
50% even when Easy never wins. The same score bands apply to the CLI check.
