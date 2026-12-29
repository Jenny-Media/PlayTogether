# Xiangqi Ultimate with the CC0 network

This macOS experiment keeps the app's search and substitutes a neural score for the handcrafted evaluation of nonterminal positions. Both Swift players use the same 40,000-node limit, capture extensions, forced-reply checks, practice budget and repetition rules. The app continues to use its current evaluator. No level loads a network by default.

The [Fairy-Stockfish network list](https://fairy-stockfish.github.io/nnue/) credits the Pikafish developers for [xiangqi-c07e94a5c7cb.nnue](https://github.com/fairy-stockfish/Fairy-Stockfish-NNUE/releases/tag/xiangqi-c07e94a5c7cb). Their [network terms](https://github.com/official-pikafish/Networks#nnue-license) identify the CC0 exception for the Fairy-Stockfish Xiangqi weights. The trial checks all 11,261,932 bytes against the [external runner's pinned SHA-256](External.md). Standard Pikafish weights are excluded. Fairy-Stockfish runs in a separate process only as the opponent. The Swift player evaluates the supplied file locally. No executable or network is included in the repository.

## Main comparison

Tested from `d570577` on Apple silicon in Release with Swift 6.4.4. We froze the unmodified baseline executable before adding the evaluator. The main run repeated 32 distinct four-ply openings at offsets 14,336–14,367 in eight batches of four. Both players took Red and Black on each opening. Fairy-Stockfish NNUE used the same single-threaded large-board build (`ce5df4ae`), skill 20 and **1,000 nodes per move** as the earlier [stronger-opponent probe](Ultimate.md). Its smaller budget is important when interpreting the results.

| Player | Opponent | W/D/L | Score | As Red | As Black |
| --- | --- | ---: | ---: | ---: | ---: |
| CC0 Ultimate | Current Ultimate | 64/0/0 | 100% | 100% | 100% |
| Current Ultimate | Fairy NNUE | 5/2/57 | 9.38% | 10.94% | 7.81% |
| CC0 Ultimate | Fairy NNUE | 56/3/5 | 89.84% | 95.31% | 84.38% |

A draw earns half a point. The gain against Fairy was **80.47 percentage points** (95% paired bootstrap interval +69.53 to +89.84, 5,000 resamples of whole openings). Perfect scores on a finite sample give a degenerate bootstrap interval. They do not guarantee future wins. The openings are repeat benchmarks, and these results give no human rating.

## Budget check

The supplemental comparison repeated offsets 12,288–12,295, one pair per batch, with identical starting positions, executables and colors at both settings. Both Swift players kept their 40,000-node budgets. A node represents different work in the two search implementations, so equal node caps do not imply equal computation time.

| Fairy nodes per move | Current vs Fairy W/D/L | CC0 vs Fairy W/D/L | CC0 score |
| ---: | ---: | ---: | ---: |
| 1,000 | 0/0/16 | 13/0/3 | 81.25% |
| 40,000 | 0/0/16 | 0/0/16 | 0% |

The candidate won the 16 additional direct games against current Ultimate. The repeated direct games were identical move for move and count only once. In total there were 80 distinct head-to-head games across 40 openings. All 288 recorded games were replayed and verified, including the 16 repeats. The smaller panel shows a remaining strength gap at the larger reference budget. More openings and intermediate node limits would help locate the crossover. These are Fairy-Stockfish results. There was no Pikafish engine match.

## Speed and verification

After the tournaments, we compared the first Swift decision of all 64 main control games serially, alternating the order by opening. The current player reproduced all 64 frozen moves. The timing excludes weight loading and covers early positions only. Median and p95 were 139.49 and 185.05 ms for current Ultimate, and 213.12 and 258.16 ms for CC0. These are Mac measurements. Thermal load, sustained latency and app size on mobile devices remain unmeasured. The raw file is 10.74 MiB.

All 27 Xiangqi and 51 benchmark tests passed in Release with the network test enabled. The offline checker also rejected a swapped seat order with a recomputed replay digest, mismatched opening batches, repeated offsets and mixed budgets.

The evaluator rebuilds both 512-channel feature sums at each leaf. It uses rank reversal for Black, one of nine palace squares per perspective, 13 piece planes, eight material buckets and integer layers with clipped activations. It combines the material and positional outputs before dividing by 16. The reference test covers 16 positions spanning all buckets and both turns. It checks the raw scores against a separate scalar calculation and the red-relative NNUE line of Fairy's `eval` to its displayed precision. Fairy applies further adjustments during play.

## Reproduce

Use the local [reference binary and network](External.md). Set `fairy` and `XIANGQI_CC0` to their absolute paths, preserving the network filename. Set `frozen` to the absolute path of the Release BoardBenchmark from the base commit, saved outside the build directory. Run from the repository root in Bash. This example runs batches sequentially. The recorded strength runs used up to eight concurrent processes with one thread per opponent. Run the timing command separately.

```bash
set -e
qa=QA/BoardGames/Benchmark
export XIANGQI_CC0
swift test -c release --package-path Games/Board/Xiangqi
swift test -c release --package-path "$qa"
swift build -c release --package-path "$qa" --product BoardBenchmark
bench="$qa/.build/release/BoardBenchmark"
out=$(mktemp -d)
panel() {
    local name=$1 nodes=$2 start=$3 batch=$4 s base trial
    local -a runs=() controls=()
    for ((s=start; s<start+8*batch; s+=batch)); do
        base="$out/$name-base-$s"
        trial="$out/$name-trial-$s"
        settings=(--binary "$fairy" --network "$XIANGQI_CC0" --nodes "$nodes" --pairs "$batch" --skip "$s")
        "$frozen" external --game xiangqi --level ultimate --engine fairy --skill 20 "${settings[@]}" --output "$base"
        "$bench" xiangqi-cc0 "${settings[@]}" --output "$trial"
        runs+=("$base" "$trial")
        controls+=("$base")
    done
    "$bench" xiangqi-cc0 report "${runs[@]}"
    if [[ $name == primary ]]; then
        "$bench" xiangqi-cc0 timing "$XIANGQI_CC0" "${controls[@]}"
    fi
}
panel primary 1000 14336 4
panel repeat 1000 12288 1
panel high 40000 12288 1
```

Each base folder holds the standard external reports. Each trial folder holds a manifest and four complete replays per opening, including per-move timings. The offline report replays legal histories, checks the exact initial layout and moves, verifies both seats and the native, opponent and network identities across batches, and rejects mixed budgets, nonconsecutive offsets and altered logs. The native executable digest identifies each build within its own series. The initial candidate predates the extra 40,000-node command option and offline diagnostics. The evaluator and search stayed the same.
