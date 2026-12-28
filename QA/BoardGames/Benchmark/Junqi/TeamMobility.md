# Junqi Ultimate team mobility

December 27, 2026 · arm64 macOS · optimized Swift · candidate `142fea2`

## Four endgame regressions

All four [recorded positions](variants.json) left Ultimate facing a forced loss on the previous [rotation build](TeamRotation.md) at `73f2b94`. On each deal the new move gives the partner an answer to every next-seat reply. The counts below come from replaying both choices through the host rules. A reply counts as forcing a loss if it wins immediately or every legal partner answer lets the fourth player win. Each row gave the same counts in Team Open and Team Hidden at starting seats 0 and 3. Coordinates use starting seat 0.

| Position | Ply | Earlier move | Forcing replies | New move | Forcing replies |
| --- | ---: | --- | ---: | --- | ---: |
| boxed-brigade | 186 | 27→61 | 76/76 | 27→43 | 0/84 |
| boxed-commander | 218 | 27→61 | 76/76 | 27→43 | 0/84 |
| fourth-road | 186 | 43→60 | 44/49 | 43→59 | 0/49 |
| fourth-many-replies | 186 | 43→60 | 100/105 | 43→59 | 0/105 |

In the first two cases, a brigade or commander on 6 has no legal step past its own flag on 7 and mine on 23. Trading the bomb strands the army. In the other two, the bomb on 60 still has exits, but the fourth player can trade it away from 61. The camp on 59 protects the bomb.

The search checks legal first steps. Every railway route requires one, even for engineers. When there are too few independent exits to guarantee a surviving move, it examines the partner's replies and the fourth player's opportunities to take the flag or leave the acting seat unable to move. A partner can release a blocked piece or win first. Rank coverage remains an estimate based on the acting player's information. A partner may also choose a different move in a real game.

An additional move-limit check replayed the same positions after reversible opening moves. With four moves remaining, immobilization on move 480 still won ahead of the draw and the engine chose the safe camps. With only two moves remaining, none of the earlier moves allowed a forced loss before the draw.

## Paired rerun

The frozen opponents are from `8ff41cc`. All 6,144 outcomes matched the previous run. One Team Hidden game against Ultimate changed moves at ply 474, seed 48,132, side 0. Both 112→103 and 112→104 allowed an answer to all 40 replies and both games reached the 480-move draw.

The earlier matches contained just five candidate turns in two games with a single playable piece plus another mobile rank boxed in outside headquarters. These are opportunities for the issue to arise. The count does not establish how often a blunder occurs in human play. The tactical improvement had no measurable effect on scores here.

Each row uses 256 previously tested deals played from both sides. Draws count half and 95% intervals resample whole pairs 5,000 times. All point estimates exceed the 60% and 75% goals against frozen Ultimate and Expert respectively. Some Ultimate intervals include 60%. Mac timings include projection and selection under concurrent load. They do not measure phone performance.

| Seeds start | Mode | Opponent | Wins / draws / losses | Score | 95% interval | Side 0 / 1 | Mac p95 ms |
| ---: | --- | --- | ---: | ---: | ---: | ---: | ---: |
| 47,001 | Team Open | Ultimate | 343/2/167 | 67.19% | 63.18%–71.09% | 66.02% / 68.36% | 19.569 |
| 47,001 | Team Open | Expert | 429/0/83 | 83.79% | 80.47%–86.91% | 85.55% / 82.03% | 8.160 |
| 47,001 | Team Hidden | Ultimate | 325/3/184 | 63.77% | 59.77%–67.68% | 61.13% / 66.41% | 9.576 |
| 47,001 | Team Hidden | Expert | 432/0/80 | 84.38% | 81.05%–87.50% | 84.77% / 83.98% | 7.922 |
| 48,001 | Team Open | Ultimate | 318/0/194 | 62.11% | 58.01%–66.02% | 62.11% / 62.11% | 6.756 |
| 48,001 | Team Open | Expert | 423/0/89 | 82.62% | 79.30%–85.94% | 82.81% / 82.42% | 6.307 |
| 48,001 | Team Hidden | Ultimate | 316/4/192 | 62.11% | 58.20%–66.21% | 63.48% / 60.74% | 6.490 |
| 48,001 | Team Hidden | Expert | 439/0/73 | 85.74% | 82.62%–88.67% | 85.16% / 86.33% | 5.276 |
| 49,001 | Team Open | Ultimate | 347/0/165 | 67.77% | 63.67%–71.68% | 71.09% / 64.45% | 5.925 |
| 49,001 | Team Open | Expert | 438/0/74 | 85.55% | 82.62%–88.48% | 87.11% / 83.98% | 4.777 |
| 49,001 | Team Hidden | Ultimate | 339/3/170 | 66.50% | 62.50%–70.41% | 66.99% / 66.02% | 6.183 |
| 49,001 | Team Hidden | Expert | 438/0/74 | 85.55% | 82.42%–88.48% | 87.50% / 83.59% | 5.326 |

## Verification

All 53 Junqi and 35 benchmark package tests passed in Release. The tactical suite passed 79 positions across 19,785 legal layouts, including 40 team positions across 16,692 layouts. The 16 new team checks accounted for 7,456 of those layouts. The full rotation check runs on the recorded deal and its rotation. Equivalent layouts test the same decision, legal play and rank evidence when swapping hidden deployments. These are correlated tests.

All 345,243 candidate decisions in the paired games retained the actual ranks in the evidence checks. Across 144 lower-level games the Medium versus Easy, Hard versus Medium and Expert versus Hard replays matched the previous build byte for byte. Each team mode used 12 pairs per matchup at offset 10.

Use the [rotation commands](TeamRotation.md#verification) from this revision to rerun the tactical suite, paired matches and package tests. The three seed ranges are 47,001–47,256, 48,001–48,256 and 49,001–49,256. Reserve different deals for future independent validation.
