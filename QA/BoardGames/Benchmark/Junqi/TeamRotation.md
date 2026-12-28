# Junqi Ultimate team decisions across one rotation

December 27, 2026 · optimized Swift on arm64 macOS · engine `ede53cf`

## What the review found

The previous [team defense build](TeamDefense.md) at `3d6d5f8` failed each new case on the original board. The new search makes the following decisions in both orientations.

| Case | Mode and ply | Earlier move | New move | Equivalent layouts per orientation |
| --- | --- | --- | --- | ---: |
| company-intercept | Team Hidden 138 | 23→142 | 23→24 | 375 |
| division-intercept | Team Hidden 213 | 171→155 | 171→154 | 312 |
| visible-engineer | Team Open 213 | 171→155 | 171→154 | 198 |
| last-mobile-bomb | Team Open 170 | 27→61 | 27→43 | 370 |
| last-mobile-bomb | Team Hidden 170 | 27→61 | 27→43 | 565 |

The first two positions came from the other side of the earlier Ultimate matches at seeds 47,003 (candidate side 1) and 47,141 (candidate side 0). The Team Open version switches the latter game's mode and swaps deployment slots 4 and 15 in seat 3's army. Slots are zero-based. The last case is a legal variation of `last-ally`.

**Partial defenses.** In the division example an engineer could reach the attacker but could stop only a bomb or another engineer. The acting division covers eight of the nine supported ranks. The search now scores one reachable plan at a time, counts the rank copies it can defeat or trade with, and considers uncertain partner ranks and decoy headquarters. On the recorded board the earlier retreat allowed a forced loss after all 35 replies. The new interception survives that rotation for all 35.

**Losing the last movable piece.** Seat 2 can trade its bomb with an engineer. That leaves only a commander locked in headquarters, three mines and the flag. All 76 opposing replies force defeat before seat 2 moves again. Retreating to the camp on 43 gives the partner a surviving answer to all 87 replies. The search also checks whether a win by flag capture or immobilization comes first and respects the 480-move limit.

The projected rank estimates can be imperfect when hidden ranks are correlated. The search extends through the rotation for these tactical conditions. It does not solve arbitrary multi-turn combinations. A safe reply in the host checks establishes that an escape exists on that deal. A partner can still choose a different move.

## Paired results

The same reference module at `8ff41cc` supplied both opponents. Each row plays 256 deals from both sides, with half a point for a draw. The 95% intervals resample whole deals 5,000 times. Move times include projection and selection on a Mac under concurrent load.

| First seed | Mode | Opponent | Wins / draws / losses | Score | 95% interval | Side 0 / 1 | Mac p95 ms |
| ---: | --- | --- | ---: | ---: | ---: | ---: | ---: |
| 47,001 | Team Open | Ultimate | 343/2/167 | 67.19% | 63.18%–71.09% | 66.02% / 68.36% | 9.379 |
| 47,001 | Team Open | Expert | 429/0/83 | 83.79% | 80.47%–86.91% | 85.55% / 82.03% | 8.613 |
| 47,001 | Team Hidden | Ultimate | 325/3/184 | 63.77% | 59.77%–67.68% | 61.13% / 66.41% | 10.239 |
| 47,001 | Team Hidden | Expert | 432/0/80 | 84.38% | 81.05%–87.50% | 84.77% / 83.98% | 7.973 |
| 48,001 | Team Open | Ultimate | 318/0/194 | 62.11% | 58.01%–66.02% | 62.11% / 62.11% | 8.587 |
| 48,001 | Team Open | Expert | 423/0/89 | 82.62% | 79.30%–85.94% | 82.81% / 82.42% | 8.543 |
| 48,001 | Team Hidden | Ultimate | 316/4/192 | 62.11% | 58.20%–66.21% | 63.48% / 60.74% | 9.106 |
| 48,001 | Team Hidden | Expert | 439/0/73 | 85.74% | 82.62%–88.67% | 85.16% / 86.33% | 7.003 |
| 49,001 | Team Open | Ultimate | 347/0/165 | 67.77% | 63.67%–71.68% | 71.09% / 64.45% | 9.918 |
| 49,001 | Team Open | Expert | 438/0/74 | 85.55% | 82.62%–88.48% | 87.11% / 83.98% | 8.501 |
| 49,001 | Team Hidden | Ultimate | 339/3/170 | 66.50% | 62.50%–70.41% | 66.99% / 66.02% | 10.064 |
| 49,001 | Team Hidden | Expert | 438/0/74 | 85.55% | 82.42%–88.48% | 87.50% / 83.59% | 8.096 |

The first two batches replay seeds 47,001–47,256 and 48,001–48,256. The third uses team seeds 49,001–49,256, reserved for validation after the engine changes. All three ranges are disjoint within each mode. Use other deals for future validation.

On the 4,096 repeated games, 149 histories changed compared with `3d6d5f8`. Five losses became wins and one win became a loss. At the first change in that loss (Team Hidden, seed 47,183, move count 49), the earlier 196→231 and new 110→195 both survived the reply cycle. The host found a surviving answer to all 44 and 45 replies respectively. The game ended at move count 81.

All twelve point estimates clear the targets of 60% against the previous Ultimate and 75% against Expert. The new batch also clears these thresholds at the lower ends of the paired intervals. Some of the repeated intervals against Ultimate include 60%. The small change on repeated deals is consistent with fixing specific tactical mistakes. It provides little evidence of a large overall change in strength.

One Team Hidden loss shows the limits of the estimates. At seed 49,070, candidate side 1, ply 47, both engines tried 26→9 for a possible flag win. The flag was at 7. On this deal 185→168 survived every reply, but a stronger hidden attacker could defeat that battalion. The player had no guaranteed interception.

## Verification

All 49 Junqi and 35 benchmark package tests passed in Release. The tactical suite passed 63 positions across 12,329 related layouts. This includes 24 team positions across 9,236 layouts, of which 3,640 cover the new findings. The host checked the full rotation on each new original deal and rotation. Swaps with identical projections check the decision and rank evidence. Alternative hidden ranks can change whether an attempted capture succeeds.

Across both team modes 144 game replays through Expert matched the preceding build byte for byte (12 pairs per matchup at offset 10). Across 6,144 games the rank checks retained the true ranks before and after conditioning on the exchange for all 345,243 candidate decisions. The benchmark exercises macOS code. No simulator or phone performance measurements were taken.

Run from the repository root. The build needs a fresh output directory.

```sh
lab=QA/BoardGames/Benchmark/Junqi
out=$(mktemp -d)
bash "$lab/build.sh" "$out"
"$out/junqi"
for start in 47001 48001 49001; do
    for mode in teamOpen teamHidden; do
        python3 "$lab/compare.py" "$out/junqi" "$start" 256 "$out/$mode-$start" --variant "$mode" --jobs 7
    done
done
swift test -c release --package-path Games/Board/Junqi
swift test -c release --package-path QA/BoardGames/Benchmark
```
