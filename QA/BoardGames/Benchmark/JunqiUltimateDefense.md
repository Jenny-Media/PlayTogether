# Hidden Junqi Ultimate defense

December 27, 2026 · Release on arm64 macOS · Swift 6.4.4

The [previous comparison](ImmediateReplies.md) covered Expert. This follow-up compares the merged version of PR #99 at `3b91022` with `280e769`. The earlier executable came from `9e8b1c6`, which differs from the merge only in benchmark documentation.

## Saved positions

The computer now tests whether its pieces will have any legal moves after a trade or a move into headquarters. It considers all possible occupants of the destination using the player's masked view. It still accounts for a possible enemy flag, an opponent who cannot reply and the move limit.

The table counts immediate winning replies for the opponent. Each restored position below leaves Ultimate with just one playable piece, a bomb, even though another piece has a mobile rank.

| Plies | Earlier move | Winning replies | New move | Winning replies |
| ---: | --- | ---: | --- | ---: |
| 41 | 28→26 | 30/30 | 28→23 | 0/35 |
| 49 | 17→18 | 19/19 | 17→21 | 0/23 |
| 57 | 6→5 | 30/30 | 6→11 | 0/42 |
| 67 | 11→16 | 13/13 | 11→5 | 0/17 |

A second test extends the 67-ply game until a bomb on 9 blocks the regiment on 4. Trading the bomb at 8 defends the flag and opens a path for the regiment. Ultimate still makes that trade.

If one enemy can take the flag, Ultimate now prefers a defense that stops every plausible rank. A certain flag capture still wins first. In an 11-ply save, 7→6 fails against a commander and allows 6→1. The new 11→6 bomb trade leaves no winning reply out of 40. We varied the hidden attacker across eight ranks that produced identical views. Ultimate chose the trade in every case.

We repeated the diagnostic sweep from the review with Ultimate in seat 1 for 32,768 Hidden deals. Seat 0 used Medium, Easy, Expert or Hard according to seed modulo four, starting with seed 1. We checked attacks on a single known mobile intruder when a guaranteed defense left no immediate winning reply. Attempts on possible flags were excluded. The earlier build chose a risky attack twice in 1,282 qualifying positions. Neither actual attacker punished the choice. The new build took no such risks in 1,313 qualifying positions. These are synthetic games and do not estimate the frequency in human play.

## Ultimate against Expert

Both builds played the same 3,072 distinct deals in both seats. Each batch used 1,024 pairs. Draws count for half a point. Confidence intervals resample whole deals 5,000 times.

| Offset | Earlier | New | New wins / draws / losses | Replays changed |
| ---: | ---: | ---: | ---: | ---: |
| 23,520 | 76.5% | 76.5% | 1,449 / 234 / 365 | 6 |
| 27,648 | 77.6% | 77.6% | 1,473 / 231 / 344 | 8 |
| 32,000 | 77.4% | 77.5% | 1,464 / 246 / 338 | 3 |

Ultimate converted two losses into wins across 6,144 games. Its combined score was **77.2%** (95% interval 76.2–78.1%). The difference is small, about 0.03 percentage points before rounding. All 2,080 control replays matched byte for byte, including Hidden Expert vs Hard at 64.1% and eight games each of Flip, Open, Team Hidden and Team Open.

## Reproduce the checks

Run the [regression tests](../../../Games/Board/Junqi/Tests/JunqiCoreTests/TestJunqiGame.swift) on the newer revision. Run the matches from the root of each checkout with separate output directories. These are repeated comparisons on the same deals.

```sh
set -eu
swift test -c release --package-path Games/Board/Junqi --filter testHiddenUltimate
swift build -c release --package-path QA/BoardGames/Benchmark
bench=QA/BoardGames/Benchmark/.build/release/BoardBenchmark
out=$(mktemp -d)
for skip in 23520 27648 32000
do
  "$bench" --games hidden --match ultimate --skip "$skip" --pairs 1024 \
    --check --check-target --output "$out/hidden-$skip"
done
"$bench" --games hidden --match expert --skip 5120 --pairs 1024 \
  --check --check-target --output "$out/expert"
for mode in flip open teamHidden teamOpen
do
  "$bench" --games "$mode" --match ultimate --skip 10 --pairs 4 --output "$out/$mode"
done
```
