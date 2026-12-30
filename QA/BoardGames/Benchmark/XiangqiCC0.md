# Xiangqi Ultimate with the CC0 network

The app uses the [bundled CC0 network](../../../Games/Board/Xiangqi/Weights.md) for Ultimate. At initial adoption, the Swift search, 40,000-node limit, forced-reply checks, practice budget and repetition rules were shared with the previous Ultimate. See the [200K follow-up](Xiangqi200K.md) for the current limits. The benchmark uses that earlier evaluator as its classical control. Only the macOS comparison starts Fairy-Stockfish, as an external opponent. Its `--network` option selects the file for the external process. No third-party engine or standard Pikafish weights ship in the app.

## Adoption checks

These results describe the initial adoption at `b800e13`. See the [initial recalibration](XiangqiLadder.md) and the [Expert follow-up](XiangqiExpert.md) for later settings.

Only **Ultimate** changes. The integrated Release player reproduced all 64 experimental games against Fairy at 1,000 nodes, move for move. The final Mac timing run on the 64 control positions measured 138.61/181.89 ms median/p95 with the previous evaluator and 211.46/243.57 ms with the bundled weights.

We also tried moving the old Ultimate into Expert. Each row uses the same 32 openings from offsets 8,768–8,799 in batches of four, swapping colors. The comparison uses native players throughout.

| Stronger player | Opponent | W/D/L | Score |
| --- | --- | ---: | ---: |
| Expert at 5,500 nodes | Hard at 1,100 | 54/8/2 | 90.63% |
| Proposed Expert at 40,000 nodes with the previous evaluator | Hard at 1,100 | 61/2/1 | 96.88% |
| Bundled Ultimate at 40,000 nodes | Retained Expert at 5,500 | 64/0/0 | 100% |

We retained Expert at 5,500 nodes. The proposed promotion widened an already large jump from Hard, and the previous Ultimate lost all 80 direct games against the new evaluator across the two panels below. The final Expert vs Hard replays matched the original 64 byte for byte. The gap between Expert and Ultimate remains large on this sample.

### Physical device

On December 29, 2026, a development-signed Release harness on an iPhone 17 Pro Max running iOS 27.3.1 (24C101) called the public Ultimate move API serially. It used the first native decision in each of the 64 main control games. The phone repeated the same positions three times per build, then twelve times in a separate continuous run with the new evaluator. We measured elapsed time around the move call, checked legality afterwards and compared the result with that build’s Mac replay. The nearest-rank p95 excludes first-use verification and decoding, measured separately at 9.64 ms in the three-pass run.

| Evaluator | Decisions | Median | p95 | Maximum |
| --- | ---: | ---: | ---: | ---: |
| Previous (`d570577`) | 192 | 131.16 ms | 170.49 ms | 185.78 ms |
| Bundled CC0 | 192 | 224.22 ms | 250.06 ms | 279.89 ms |
| Bundled CC0, sustained | 768 | 232.19 ms | 258.16 ms | 291.68 ms |

All 1,152 decisions matched their Mac references. The sustained run used 177.97 seconds of move computation. Its first and last 64-move medians were 215.2 ms and 236.3 ms. The system reported nominal thermal state before and after every move, with Low Power Mode off. The workload measures early-game computation on one phone. It leaves full-game battery use, slower devices, elevated thermal states and UI latency unmeasured.

### Packaging and tests

With Xcode 27.3, the uncompressed unsigned iOS Release app grew from 44,714,935 to 55,972,275 bytes (+11.26 MB). The App Store download size can differ. Both iOS and visionOS Release apps contained the pinned file with the expected SHA-256. SwiftPM Release passed 30 Xiangqi tests and 49 benchmark tests. All 129 BoardGames host tests passed on the iPad Pro 13-inch simulator with iOS 27.3, including the bundled-model check. A standalone benchmark with the entire model bundle missing rejected the run before writing a score.

## Main comparison

The initial experiment at `e975f42` used the base `d570577` on Apple silicon in Release with Swift 6.4.4. We froze the unmodified baseline executable before adding the evaluator. The main run repeated 32 distinct four-ply openings at offsets 14,336–14,367 in eight batches of four. Both players took Red and Black on each opening. Fairy-Stockfish NNUE used the same single-threaded large-board build (`ce5df4ae`), skill 20 and **1,000 nodes per move** as the earlier [stronger-opponent probe](Ultimate.md). Its smaller budget is important when interpreting the results.

| Player | Opponent | W/D/L | Score | As Red | As Black |
| --- | --- | ---: | ---: | ---: | ---: |
| CC0 Ultimate | Previous Ultimate | 64/0/0 | 100% | 100% | 100% |
| Previous Ultimate | Fairy NNUE | 5/2/57 | 9.38% | 10.94% | 7.81% |
| CC0 Ultimate | Fairy NNUE | 56/3/5 | 89.84% | 95.31% | 84.38% |

A draw earns half a point. The gain against Fairy was **80.47 percentage points** (95% paired bootstrap interval +69.53 to +89.84, 5,000 resamples of whole openings). Perfect scores on a finite sample give a degenerate bootstrap interval. They do not guarantee future wins. The openings are repeat benchmarks, and these results give no human rating.

## Budget check

The supplemental comparison repeated offsets 12,288–12,295, one pair per batch, with identical starting positions, executables and colors at both settings. Both Swift players kept their 40,000-node budgets. A node represents different work in the two search implementations, so equal node caps do not imply equal computation time.

| Fairy nodes per move | Previous vs Fairy W/D/L | CC0 vs Fairy W/D/L | CC0 score |
| ---: | ---: | ---: | ---: |
| 1,000 | 0/0/16 | 13/0/3 | 81.25% |
| 40,000 | 0/0/16 | 0/0/16 | 0% |

The candidate won the 16 additional direct games against previous Ultimate. The repeated direct games were identical move for move and count only once. In total there were 80 distinct head-to-head games across 40 openings. All 288 recorded games were replayed and verified, including the 16 repeats. The smaller panel shows a remaining strength gap at the larger reference budget. More openings and intermediate node limits would help locate the crossover. These are Fairy-Stockfish results. There was no Pikafish engine match.

## Speed and verification

After the tournaments, we compared the first Swift decision of all 64 main control games serially, alternating the order by opening. The previous player reproduced all 64 frozen moves. The timing excludes weight loading and covers early positions only. Median and p95 were 139.49 and 185.05 ms for previous Ultimate, and 213.12 and 258.16 ms for CC0. These are Mac measurements. The raw file is 10.74 MiB.

The initial experiment passed 27 Xiangqi and 51 benchmark tests in Release. The bundled model now runs the reference evaluations directly in XiangqiCoreTests. The offline checker also rejected a swapped seat order with a recomputed replay digest, mismatched opening batches, repeated offsets and mixed budgets.

The evaluator rebuilds both 512-channel feature sums at each leaf. It uses rank reversal for Black, one of nine palace squares per perspective, 13 piece planes, eight material buckets and integer layers with clipped activations. It combines the material and positional outputs before dividing by 16. The reference test covers 16 positions spanning all buckets and both turns. It checks the raw scores against a separate scalar calculation and the red-relative NNUE line of Fairy's `eval` to its displayed precision. Fairy applies further adjustments during play.

## Reproduce

These tables compare **40,000 nodes for both Swift players**. The `--nodes` option changes only Fairy's budget. Running `xiangqi-cc0` or `timing` from the current checkout would use the 200K Ultimate with a 2.8-second deadline. See the [current results](XiangqiReview.md) for that player.

| Revision | Role |
| --- | --- |
| `d570577` | Classical Ultimate control against Fairy |
| `e975f42` | Original CC0 experiment against classical Ultimate and Fairy, plus the original timing comparison |
| `b800e13` | Bundled 40K evaluator for the separate adoption timing measurement |
| Current checkout | Offline report and replay validation only |

Run from the repository root in Bash with all three historical commits available. Set `fairy` and `XIANGQI_CC0` to the absolute paths of the [reference binary and network](External.md). Preserve the network filename. Each build stays beside its own resource bundles. The commands run sequentially. The recorded strength runs used up to eight concurrent processes with one thread per opponent.

```bash
set -eo pipefail
qa=QA/BoardGames/Benchmark
out=$(mktemp -d)
build_revision() {
    local rev=$1
    mkdir "$out/$rev"
    git archive "$rev" Games/Board Packages/BoardKit "$qa" | tar -x -C "$out/$rev"
    swift build -c release --package-path "$out/$rev/$qa" --product BoardBenchmark
}
build_revision d570577
build_revision e975f42
build_revision b800e13
swift build -c release --package-path "$qa" --product BoardBenchmark

frozen="$out/d570577/$qa/.build/release/BoardBenchmark"
experiment="$out/e975f42/$qa/.build/release/BoardBenchmark"
adoption="$out/b800e13/$qa/.build/release/BoardBenchmark"
reporter="$qa/.build/release/BoardBenchmark"
classical_sha=$(shasum -a 256 "$frozen" | awk '{print $1}')

panel() {
    local name=$1 nodes=$2 start=$3 batch=$4 batches=$5 s base trial
    local -a runs=() controls=() settings=()
    for ((s=start; s<start+batches*batch; s+=batch)); do
        base="$out/$name-base-$s"
        trial="$out/$name-trial-$s"
        settings=(--binary "$fairy" --network "$XIANGQI_CC0" --nodes "$nodes" --pairs "$batch" --skip "$s")
        "$frozen" external --game xiangqi --level ultimate --engine fairy --skill 20 "${settings[@]}" --output "$base"
        "$experiment" xiangqi-cc0 "${settings[@]}" --output "$trial"
        runs+=("$base" "$trial")
        controls+=("$base")
    done
    "$reporter" xiangqi-cc0 report --classical-sha256 "$classical_sha" "${runs[@]}"
    if [[ $name == primary ]]; then
        "$experiment" xiangqi-cc0 timing "$XIANGQI_CC0" "${controls[@]}"
        "$adoption" xiangqi-cc0 timing "$XIANGQI_CC0" "${controls[@]}"
    fi
}
# For a six-game smoke test, use only the following call in place of all three panels.
# panel primary 1000 14336 1 1
panel primary 1000 14336 4 8
panel repeat 1000 12288 1 8
panel high 40000 12288 1 8
```

Each base folder contains the standard external reports. Each trial folder contains a manifest and four complete replays per opening with per-move timings. The current reporter verifies the classical executable digest, replay hashes, opening sequence, seats, opponents, network and budgets before the historical timing commands run. Those older commands predate `--classical-sha256`. The first timing output corresponds to [Speed and verification](#speed-and-verification) and the second to [Adoption checks](#adoption-checks).

For the archived classical build, the current reporter defaults to SHA-256 `7a501208b0de16fab325863679253543c4994007ff571c3624f9914c1c173785`. The example measures the clean `d570577` rebuild before generating results. Never take the expected digest from a result folder. The trial and control must use different executables.
