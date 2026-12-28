# Junqi Ultimate review repairs and variant results

December 27, 2026 · arm64 macOS · optimized Swift · local engine `631eafa`

## Paired results

Hidden and both team modes cleared the point targets of 60% against the previous Ultimate and 75% against Expert. Flip remains close to the previous Ultimate and below both goals. The Team Hidden interval against Ultimate includes 60%. Each row uses the same deals from both sides, with a draw worth half a point. The interval is a 95% bootstrap over whole deals. Both opponents are frozen at `8ff41cc` on PR #109.

| Mode | Opponent | Wins / draws / losses | Score | 95% interval | Side 0 / 1 | Mac p95 ms |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Hidden | Ultimate | 1,021 / 554 / 473 | 63.38% | 61.72–64.97% | 63.82 / 62.94% | 1.07 |
| Hidden | Expert | 1,784 / 80 / 184 | 89.06% | 87.82–90.28% | 89.40 / 88.72% | 1.15 |
| Team Hidden | Ultimate | 326 / 3 / 183 | 63.96% | 59.96–67.87% | 61.91 / 66.02% | 5.66 |
| Team Hidden | Expert | 431 / 0 / 81 | 84.18% | 80.86–87.30% | 84.77 / 83.59% | 5.57 |
| Team Open | Ultimate | 343 / 2 / 167 | 67.19% | 63.18–71.09% | 66.02 / 68.36% | 6.36 |
| Team Open | Expert | 426 / 0 / 86 | 83.20% | 79.88–86.33% | 85.16 / 81.25% | 5.15 |
| Flip | Ultimate | 995 / 73 / 980 | 50.37% | 50.07–50.68% | 49.56 / 51.17% | 4.34 |
| Flip | Expert | 1,246 / 36 / 766 | 61.72% | 59.77–63.67% | 61.87 / 61.57% | 3.37 |

Hidden repeats the [original validation deals](Results.md) to isolate the two review repairs. The previous redesign scored 63.33% and 89.06%. One result improved against Ultimate and none changed against Expert. Across the two comparisons 264 histories changed. The team modes and final Flip comparison used fresh deals. Both team seats on one side use the same engine, each with its own masked information. Times include building the projection and choosing a move under concurrent Mac load. No human difficulty rating, phone performance or battery measurements were taken.

## Independent review of Hidden

Three reviewers examined `8ff41cc..1883248` independently, covering the full change, inference and benchmarks. Both findings were reproduced in a Swift harness and addressed separately in `e962c75`.

- **P2, last playable piece.** Extend `last-bomb` by 11→5, 38→39, 5→0, 16→17. For `boxed-regiment`, use 59→54 for the last move instead. At ply 71 the reviewed engine traded 0→1 and allowed 25/25 or 22/23 immediate winning replies. The previous engine retreated 0→5 with no immediate winning reply in either fixture. A possible engineer capture made this retreat look as bad as a certain loss. Hidden now ranks a proven defeat below a risky escape before material and repetition. Both retreats pass on all 112 equivalent layouts.
- **Low, move-limit coverage.** All 12 decisions in the old limit fixture drew across 82 layouts. Its replacement requires the only final-turn win among 34 choices on 102 layouts.

## Team and Flip behavior

Team play tracks the original identities of all four armies, including casualties. It alternates battle constraints with matching against each army's remaining rank copies. The next player's actual turn is distinguished from later threats. The search checks projected captures, attacks on either allied flag and whether the partner can still play. Cross-army constraints can leave extra possibilities. Hypothetical exchanges update the targeted inventory, and rank frequencies are estimates. Longer combinations are outside this two-ply search.

Flip keeps a legal defense when the exposed flag is under attack and a safe response exists. It values nearby protective camps and evaluates both assignments of the final two hidden pieces before choosing a reveal. Earlier reveals use public rank frequencies and a limited visible search. An experimental change to early reveals scored 48.17% against Ultimate and 60.86% against Expert on seeds 47,001–48,024. Removing it brought those scores to 50.15% and 61.57%. Those deals were used for selection and excluded from the final Flip measurement.

On the final 1,024 decks the two Ultimate policies split the available points on 1,005 pairs. The previous Flip Ultimate scored 61.11% against Expert on these same decks (1,235 wins, 33 draws and 780 losses). The measured increase was 0.61 percentage points, with a paired 95% interval of 0.15–1.07 points. The tactical gains did little to change overall playing strength.

## Verification and reproduction

All 30 Hidden positions and 17 Flip and team positions passed across 2,777 and 3,864 legal layouts respectively. These layouts are correlated. All 115,968 candidate team decisions retained every tested actual rank, including after conditioning on the selected exchange. The final combined build matched all 144 repeated game histories and scores sampled from the Hidden and team runs.

The Junqi and benchmark Release packages passed 47 and 35 tests respectively. Control replays matched the pre-extension build byte for byte across 384 games at offset 10. These cover 12 pairs per adjacent level through Expert in all five Junqi modes, plus 12 pairs of two-player Open Ultimate against Expert.

Run from the checkout root. The commands repeat the measurements above. Development also used batches beginning at 23,521 and 27,649. Reserve different seeds for future validation.

```sh
lab=QA/BoardGames/Benchmark/Junqi
out=$(mktemp -d)
bash "$lab/build.sh" "$out"
"$out/junqi"
python3 "$lab/compare.py" "$out/junqi" 45001 1024 "$out/hidden" --jobs 6
for mode in teamHidden teamOpen; do
    python3 "$lab/compare.py" "$out/junqi" 47001 256 "$out/$mode" --variant "$mode" --jobs 7
done
python3 "$lab/compare.py" "$out/junqi" 48501 1024 "$out/flip" --variant flip --jobs 7
swift test --package-path Games/Board/Junqi -c release
swift test --package-path QA/BoardGames/Benchmark -c release
```
