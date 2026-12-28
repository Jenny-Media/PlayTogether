# Junqi Ultimate team safety under a deadline

December 27, 2026 · optimized Swift on arm64 macOS · engine `e6b0444`

## Two Team Hidden endgames

The earlier [team mobility build](TeamMobility.md) at `f51c8bc` lost both positions in focused replays. A forcing reply wins immediately or leaves the partner unable to prevent victory on the fourth player's turn. These counts use the host's actual pieces and rules, after Ultimate chose from its masked view.

| Recorded position | Earlier move | Forcing replies | Current move | Forcing replies |
| --- | --- | ---: | --- | ---: |
| Headquarters, ply 222, starting seat 0 | 6→23 | 85/85 | 261→262 | 0/131 |
| Railway, ply 202, starting seat 2, serious heat | 180→61 | 102/102 | 180→214 | 0/86 |
| Same railway, critical heat | 180→44 | 106/106 | 180→214 | 0/86 |

**Headquarters.** The opponent can attack 281. If play continues, the partner's flag must be on 279. Ultimate now considers the resulting attack from 262 within that branch, so it trades the bomb before the two attacks can combine. Swapping the masked headquarters leaves the decision unchanged. On the swapped layout the opponent can take the flag on 281 immediately after either choice.

**Railway.** The previous search reached different candidates before its deadline depending on load. The new search scores every candidate before exploring partner replies separately for each opposing move. It estimates whether the partner can interpose, then rechecks the route and outcomes on each projected board. It keeps a candidate's earlier score until its deeper evaluation finishes. The search can still run out of time during the first pass.

In a focused run with concurrent benchmarks, the first pass over 17 railway moves took 11 ms. The critical, serious and nominal searches took 85, 92 and 89 ms respectively. Stopping the second pass after 0, 1, 5, 20, 50 or 100 ms also preserved the defense. The timing checks used BoardKit's budgets on a Mac. They do not measure heat or performance on a phone.

## Repeatable checks

[TeamSafety.swift](TeamSafety.swift) builds both cases from the existing legal histories and rotates each through four starting seats. The headquarters case runs in Team Hidden. The railway case runs in both team modes. All 12 checks passed with the normal budget, the one- and two-second heat budgets, and a deterministic stop between passes. Each check verifies the legal candidate list and tests each distinct chosen defense against the full reply cycle on the recorded deal. This establishes that a partner response exists. A real partner may choose differently.

An additional host check placed the same boards at ply 476 using reversible opening moves. Both defenses still worked with the fourth turn on move 480. At ply 478 the fourth player could no longer act before the draw. An immediate flag capture still won.

## Paired rerun

Both reference opponents use `8ff41cc`. Each row reuses 256 deals from the [previous run](TeamMobility.md) with both sides exchanged. Draws count half and the 95% intervals resample whole deals 5,000 times. Decision times include projection under concurrent load.

| Seeds start | Mode | Opponent | Wins / draws / losses | Score | 95% interval | Side 0 / 1 | Mac p95 ms |
| ---: | --- | --- | ---: | ---: | ---: | ---: | ---: |
| 47,001 | Team Open | Ultimate | 343/2/167 | 67.19% | 63.18%–71.09% | 66.02% / 68.36% | 6.590 |
| 47,001 | Team Open | Expert | 429/0/83 | 83.79% | 80.47%–86.91% | 85.55% / 82.03% | 7.002 |
| 47,001 | Team Hidden | Ultimate | 325/3/184 | 63.77% | 59.77%–67.68% | 61.13% / 66.41% | 7.875 |
| 47,001 | Team Hidden | Expert | 432/0/80 | 84.38% | 81.05%–87.50% | 84.77% / 83.98% | 8.800 |
| 48,001 | Team Open | Ultimate | 318/0/194 | 62.11% | 58.01%–66.02% | 62.11% / 62.11% | 9.950 |
| 48,001 | Team Open | Expert | 423/0/89 | 82.62% | 79.30%–85.94% | 82.81% / 82.42% | 7.400 |
| 48,001 | Team Hidden | Ultimate | 316/4/192 | 62.11% | 58.20%–66.21% | 63.48% / 60.74% | 8.439 |
| 48,001 | Team Hidden | Expert | 439/0/73 | 85.74% | 82.62%–88.67% | 85.16% / 86.33% | 6.251 |
| 49,001 | Team Open | Ultimate | 347/0/165 | 67.77% | 63.67%–71.68% | 71.09% / 64.45% | 7.144 |
| 49,001 | Team Open | Expert | 438/0/74 | 85.55% | 82.62%–88.48% | 87.11% / 83.98% | 5.672 |
| 49,001 | Team Hidden | Ultimate | 339/3/170 | 66.50% | 62.50%–70.41% | 66.99% / 66.02% | 6.839 |
| 49,001 | Team Hidden | Expert | 438/0/74 | 85.55% | 82.42%–88.48% | 87.50% / 83.59% | 6.752 |

All 6,144 outcomes matched `f51c8bc`. Pooled Team Open scored 65.69% against frozen Ultimate and 83.98% against Expert. Team Hidden scored 64.13% and 85.22%. All twelve point estimates exceeded the respective 60% and 75% goals. Some Ultimate intervals include 60%. These reused deals show no overall score improvement.

Only two Team Hidden histories changed. In both cases the host found a forcing reply to every legal choice at the first divergence. At seed 47,018 against Expert, side 0 at ply 74 had 40 legal moves. At seed 49,013 against Ultimate, side 0 at ply 52 had 24. Both games still ended four moves later.

## Verification

The existing suite passed 79 positions across 19,785 related layouts, in addition to the 12 safety checks. All 55 Junqi and 35 benchmark package tests passed in Release. The paired games checked rank evidence on 345,243 candidate decisions. All 144 lower-level replays matched byte for byte across the two team modes, using 12 pairs per adjacent matchup from Easy through Expert at offset 10.

Run the [rotation commands](TeamRotation.md#verification) at this revision for the tactical suite, paired reruns and package tests. For the new safety checks alone, run from the repository root.

```sh
lab=QA/BoardGames/Benchmark/Junqi
out=$(mktemp -d)
bash "$lab/build.sh" "$out"
"$out/junqi" --team-safety
```

The seed ranges 47,001–47,256, 48,001–48,256 and 49,001–49,256 have all been used. Reserve other deals for future independent validation.
