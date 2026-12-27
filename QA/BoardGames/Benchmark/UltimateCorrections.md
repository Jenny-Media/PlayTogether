# Ultimate search and replay checks

December 27, 2026 · Release on arm64 macOS · Swift 6.4.4

These are matched repeats of the [Go](GoUltimate.md), [Gomoku](Defense.md) and [Junqi](Ultimate.md) comparisons. We matched each opening, seed and seat against the archived run. A pair consists of two games from the same start with the seats reversed. Draws count half a point in native comparisons. The change intervals below use the benchmark's 5,000 paired bootstrap samples of the per-opening differences. Reusing these starts helps isolate the changes. It gives no human rating or independent estimate on unseen openings.

## Go

The Swift input encoder now checks positional superko separately from suicide. It considers every previously occupied point that is currently empty, including after scoring resumes. A move can recreate an earlier board only if there was a stone at that point. The rules engine checks capture and suicide before looking for a repeated board. The ten-block network is unchanged.

On the archived 192 games at offset 20,000 we checked every empty intersection at each native decision outside scoring with no pass pending. As an independent check, an illegal placement is a repetition ban if it has an adjacent liberty, joins a friendly chain with another liberty, or captures an adjacent chain. The old and corrected input errors count positions whose repetition marks differ from that check.

| Board | Decisions | Previous errors | Corrected errors |
| --- | ---: | ---: | ---: |
| 9×9 | 1,794 | 81 | 0 |
| 13×13 | 4,328 | 206 | 0 |
| 19×19 | 9,862 | 371 | 0 |

This includes 650 positions with suicide mistaken for ko. In the 9×9 test with moves 12, 70, 35, 76, 9, 0, 1, the network now estimates White's lead at 5.375 points, matching raw inference with symmetry zero. A separate test covers a genuine recapture ban after two passes, resumption and a save round trip.

The [KataGo reference](External.md) used the same 1.19.0 Eigen binary and six-block network, one thread, two visits and fixed symmetry. All six runs passed their original targets. Combined wins increased from 364 to 365 out of 384. The samples are too small to establish a strength gain.

| Board | Offset | Previous wins | Current wins | Black / White wins | Change in percentage points, 95% interval |
| --- | ---: | ---: | ---: | ---: | ---: |
| 9×9 | 16,384 | 58/64 | 58/64 | 29 / 29 | 0.0 [0.0, 0.0] |
| 9×9 | 20,000 | 64/64 | 64/64 | 32 / 32 | 0.0 [0.0, 0.0] |
| 13×13 | 16,384 | 59/64 | 60/64 | 28 / 32 | +1.6 [0.0, +4.7] |
| 13×13 | 20,000 | 62/64 | 61/64 | 31 / 30 | −1.6 [−4.7, 0.0] |
| 19×19 | 16,384 | 64/64 | 64/64 | 32 / 32 | 0.0 [0.0, 0.0] |
| 19×19 | 20,000 | 57/64 | 58/64 | 27 / 31 | +1.6 [−3.1, +7.8] |

At offset 20,000 the 19×19 Black versus White gap narrowed from 21.9 to 12.5 percentage points. In the native rematches at offset 21,400, Ultimate won all 64 games against Expert on each size. That matches the old outcome in all 192 games.

## Junqi

Ultimate now checks recapture routes on the board that would result from a successful attack. The victim is excluded and the vacated origin can open a railway. Only the player's projected pieces and rank possibilities inferred from public play enter this calculation. The regression test uses deal 1 where the regiment on 27 could take 32 but would be lost to a brigade on 31. Flip and two-player Open use a separate search.

Each mode played 1,024 pairs against Expert at offset 23,520. Only Team Hidden's improvement had a paired 95% interval excluding zero. Team Open scored slightly lower. All three scores cleared 75%.

| Mode | Previous | Current | Win / draw / loss | Change in percentage points, 95% interval |
| --- | ---: | ---: | ---: | ---: |
| Hidden | 77.0% | 77.5% | 1,538 / 97 / 413 | +0.5 [−1.4, +2.4] |
| Team Hidden | 79.7% | 81.6% | 1,670 / 1 / 377 | +1.8 [+0.4, +3.2] |
| Team Open | 80.1% | 79.2% | 1,623 / 0 / 425 | −0.8 [−2.3, +0.7] |

## Gomoku and heat limits

Gomoku stores the only available defense before following forced replies. On the 43-move regression position White now blocks at index 100 with caps of 1, 30,000, 60,000 and 240,000 nodes. Before the fix, the search abandoned its only defense and played at index 0 under the 60,000-node cap.

The full-budget rematch against Expert at offset 16,384 reproduced all 128 previous games move for move. Ultimate scored 90.6% overall (115 wins, two draws and 11 losses) and 81.3% as White. We used eight batches of eight pairs.

For all six games the table shows a thermometer and a localized notice when the device running Ultimate is under serious or critical thermal pressure. The existing budget adjustments remain in force. The notice clears when the device cools and the saved level is unchanged. Low Power Mode alone does not trigger a heat notice. Simulator tests inject a serious thermal state into isolated Debug practice. Actual device heat, power consumption and sustained latency are unmeasured.

## Validation

The gameplay fixes are in `9b25c7b` and the heat notice is in `f5ae957`. All 168 Swift Release tests passed across eight packages. On iOS 27.3 simulators, the iPad CI scheme passed 307 tests. The iPhone 17e passed 17 checks including all four warning translations and preservation of the selected level. The iPhone Duo passed three checks including folded layouts for all six games.

The unsigned iOS Release build succeeded. Its executable excludes the simulator heat override. The bundled Go weights match the original SHA-256 digest and remain 12,003,218 bytes.

## Reproduce

Use the [Release runner](README.md) at `f7c0104` and `4b9e1e5`. In the [Go comparison commands](GoUltimate.md#reproduce) substitute these revisions, run both native and external comparisons for each build and expect both builds to pass the Go targets. Use the verifier from `4b9e1e5` for offsets 16,384 and 20,000 against KataGo and 21,400 against Expert. The rerun split each 32-pair set into four-pair batches on 9×9 and 13×13 and two-pair batches on 19×19. With that historical verifier, pool the external folders for each size and offset with `external check-go`. The separate [engine setup](External.md) only applies to external games.

Run these native checks from the repository root. Use the same offsets on both revisions. To reproduce the lower-level comparison, compare each `replays.jsonl` byte for byte against the previous build. All 168 sampled games matched.

```sh
set -eu
swift test -c release --package-path QA/BoardGames/Benchmark
bench=QA/BoardGames/Benchmark/.build/release/BoardBenchmark
out=$(mktemp -d)
for game in hidden teamHidden teamOpen
do
  "$bench" --match ultimate --games "$game" --pairs 1024 --skip 23520 \
    --check --check-target --output "$out/$game"
done
"$bench" --match ultimate --games gomoku --pairs 64 --skip 16384 \
  --check --check-target --output "$out/gomoku"
for level in medium hard expert
do
  "$bench" --match "$level" --games go9,go13,go19,gomoku,hidden,teamHidden,teamOpen \
    --pairs 4 --skip 10 --output "$out/$level"
done
```
