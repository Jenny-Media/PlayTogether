# Junqi Ultimate team flag defenses

December 27, 2026 · arm64 macOS · optimized Swift · candidate `d95fe6d`

## Tactical regressions

The [regression fixtures](variants.json) recreate three legal games. On the original boards the engine at `b2aaa78` missed all three defenses. The corrected engine removes the flag attacker in both orientations and on all equivalent layouts tested.

| Case | Mode and ply | Earlier choice | Flag attack | New defense | Layouts per orientation |
| --- | --- | --- | --- | --- | ---: |
| last-ally | Team Open 176 | 194→193 | 262→279 | 263→262 | 383 |
| open-rear | Team Open 133 | 245→262 | 154→153 | 120→154 | 239 |
| hidden-rear | Team Hidden 138 | 23→24 | 24→7 | 41→24 | 402 |

The first position has two threats. A high enough rank on 112 can take the partner's last mobile unit on 95. Stopping there missed the certain flag capture from 262. The search now keeps checking after a possible loss and ranks a guaranteed defeat below a risky escape. A hidden rank change can still make the position unwinnable.

The other two positions have an opposing move and a partner turn before the flag falls. The search checks whether the partner can remove the attacker or win by taking a flag first. It rechecks the last successful defense first on each projected board. It skips fourth-seat threats if the game will end before that seat acts. A traded bomb no longer incurs a second penalty for leaving a unit exposed on an empty square.

The host checked the full reply cycle on each recorded board and its rotation. Against every reply the partner had an answer that survived the fourth seat. The 2,048 related layouts test the same decision and trade under equivalent observations. A possible escape under inferred ranks can still fail in the actual deal. The engine does not search full rotations for unrelated moves.

## Paired games

Each row covers 256 deals played from both sides against an opponent frozen at `8ff41cc`. Draws count as half. Intervals resample whole deals 5,000 times. Times include the candidate's player projection and move selection under concurrent Mac load.

| Batch | Mode | Opponent | Wins / draws / losses | Score | 95% interval | Side 0 / 1 | Mac p95 ms |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: |
| Original | Team Open | Ultimate | 343/2/167 | 67.19% | 63.18%–71.09% | 66.02% / 68.36% | 11.833 |
| Original | Team Open | Expert | 428/0/84 | 83.59% | 80.27%–86.72% | 85.55% / 81.64% | 7.771 |
| Original | Team Hidden | Ultimate | 325/3/184 | 63.77% | 59.86%–67.68% | 61.13% / 66.41% | 10.758 |
| Original | Team Hidden | Expert | 432/0/80 | 84.38% | 81.05%–87.50% | 84.77% / 83.98% | 6.480 |
| Second | Team Open | Ultimate | 317/0/195 | 61.91% | 57.81%–65.82% | 62.11% / 61.72% | 7.541 |
| Second | Team Open | Expert | 423/0/89 | 82.62% | 79.30%–85.94% | 82.81% / 82.42% | 8.149 |
| Second | Team Hidden | Ultimate | 314/4/194 | 61.72% | 57.81%–65.82% | 62.70% / 60.74% | 8.884 |
| Second | Team Hidden | Expert | 439/0/73 | 85.74% | 82.62%–88.67% | 85.16% / 86.33% | 7.379 |

The first batch repeats [earlier team measurements](VariantResults.md) on seeds 47,001–47,256, including the two fourth-seat regressions. The second batch uses disjoint team deals on seeds 48,001–48,256. Both batches were run before and after optimizing the search. Reserve different deals for future validation.

All point estimates exceed the goals of 60% against the frozen Ultimate and 75% against Expert. Both second-batch intervals against Ultimate include 60%. On the original deals, 330 of 2,048 games changed their move history. Five results improved and three worsened. The score changes ranged from −0.20 to +0.39 percentage points. The two fourth-seat examples both ended in losses after new attacks, 20 moves later in Team Open and two moves later in Team Hidden. In Team Open at ply 153, none of the 32 legal moves could take the new attacker. In Team Hidden at ply 142, the sole counterattack among 29 moves failed against the new piece on 24. Neither player had an immediate win.

The optimized build matched all 4,096 complete histories and scores from the first run. All 230,573 candidate decisions retained the real ranks in the before and after exchange checks. The full tactical run passed 30 Hidden and 23 team and Flip positions across 2,777 and 5,912 legal layouts respectively. The Junqi and benchmark Release suites passed 47 and 35 tests. Across both team modes, 144 adjacent-level replays through Expert matched the previous local build byte for byte at offset 10 (12 pairs per matchup). These are Mac measurements. No simulator or mobile device tests were run.

## Reproduction

Run from the repository root on macOS. Use an empty build directory and new results directories.

```sh
lab=QA/BoardGames/Benchmark/Junqi
out=$(mktemp -d)
bash "$lab/build.sh" "$out"
"$out/junqi"
for start in 47001 48001; do
    for mode in teamOpen teamHidden; do
        python3 "$lab/compare.py" "$out/junqi" "$start" 256 "$out/$mode-$start" --variant "$mode" --jobs 7
    done
done
swift test -c release --package-path Games/Board/Junqi
swift test -c release --package-path QA/BoardGames/Benchmark
```
