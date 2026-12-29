# Go endgame regression

December 28, 2026 · Swift 6.4.4 · arm64 macOS · Release

Medium, Hard and Expert could restart a fight after the local policy
had excluded a placement. Now a network suggestion has to pass the same
endgame filter. The local choice stands if it fails. This change keeps the
existing confidence thresholds, rules, network and Ultimate search.

## Checking the moves

We replayed the [previous panel](StrengthResults.md) and the rerun, 2,232
games each. For each Medium, Hard or Expert placement after at least one
play per intersection, we reconstructed the board from the opening and
moves. We counted a placement as eligible if it took stones or met all
three conditions below.

* The empty region was neutral before the move.
* The point touched a friendly stone.
* The connected group had at least two liberties after the move.

At twice the board area, only captures qualified. The count includes
placements and passes. It excludes scoring actions. The audit skips the
opening moves and the external opponent's turns.

| Board | Old placements | Old violations | New placements | Captures | Supported extensions | New violations |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 9×9 | 1,234 | 28 | 1,289 | 506 | 783 | 0 |
| 13×13 | 3,282 | 54 | 3,450 | 1,967 | 1,483 | 0 |
| 19×19 | 3,235 | 22 | 3,276 | 1,970 | 1,306 | 0 |
| Total | 7,751 | 104 | 8,015 | 4,443 | 3,572 | 0 |

The old policy violated the rule 104 times across 67 games. We restored
each position immediately before the offending move and asked the same
level to play again. The original code repeated all 104 moves. The fix
chose 52 captures and 52 supported extensions. This checks positions that
a full replay can skip once an earlier move changes.

## Adjacent levels

The table gives the higher level's score in percent. Each opening was
played with both colors. Draws count half. The 95% intervals use 5,000
bootstrap samples of whole opening pairs. Black and White refer to the
higher level's color. The old column uses the final Go rows in
[ProgressionResults.csv](ProgressionResults.csv).

| Size | Match | Pairs | Old | New W/D/L | New | 95% interval | Black/White |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 9×9 | Medium vs Easy | 32 | 71.9 | 47/0/17 | 73.4 | 60.9–84.4 | 65.6/81.2 |
| 9×9 | Hard vs Medium | 64 | 61.7 | 79/0/49 | 61.7 | 53.1–70.3 | 68.8/54.7 |
| 9×9 | Expert vs Hard | 64 | 75.0 | 96/0/32 | 75.0 | 67.2–82.8 | 68.8/81.2 |
| 9×9 | Ultimate vs Expert | 32 | 100.0 | 64/0/0 | 100.0 | 100.0–100.0 | 100.0/100.0 |
| 13×13 | Medium vs Easy | 32 | 75.0 | 46/0/18 | 71.9 | 59.4–84.4 | 75.0/68.8 |
| 13×13 | Hard vs Medium | 64 | 67.2 | 89/0/39 | 69.5 | 60.9–78.1 | 64.1/75.0 |
| 13×13 | Expert vs Hard | 64 | 79.7 | 103/0/25 | 80.5 | 72.7–87.5 | 89.1/71.9 |
| 13×13 | Ultimate vs Expert | 32 | 100.0 | 64/0/0 | 100.0 | 100.0–100.0 | 100.0/100.0 |
| 19×19 | Medium vs Easy | 32 | 81.2 | 51/0/13 | 79.7 | 68.8–90.6 | 75.0/84.4 |
| 19×19 | Hard vs Medium | 64 | 72.7 | 93/0/35 | 72.7 | 64.8–80.5 | 75.0/70.3 |
| 19×19 | Expert vs Hard | 64 | 82.8 | 106/0/22 | 82.8 | 76.6–88.3 | 95.3/70.3 |
| 19×19 | Ultimate vs Expert | 32 | 100.0 | 64/0/0 | 100.0 | 100.0–100.0 | 100.0/100.0 |

Of 1,152 games, 66 diverged. In every case the first change replaced
a placement that failed the filter. Twelve winners changed. The largest
score shift was Medium vs Easy on 13×13, down 3.125 percentage points.
Expert vs Hard on 13×13 crossed just above the [65–80% target](StrengthLadder.md#native-progression).
Ultimate still won all 192 games against Expert.

Eligible moves can prolong play. Mean length increased by less than
half a play on each size, counting placements and passes. The longest
9×9 game went from 122 to 161 plays across the two panels. Nine games
exceeded twice the board area in each panel, five on 13×13 and four on
19×19. Captures remain available after that threshold.

## KataGo

We replayed all five levels against g170-b6c96 at 1, 2 and 12 visits
with fixed symmetry. Each of the 45 settings used 12 openings with
both colors, totaling 1,080 games. All outcomes, scores by color and
mean signed margins matched [StrengthResults.csv](StrengthResults.csv).
Use the `Rebalanced` rows for 9×9 and 13×13 and `Revised 19x19` for 19×19.

Only one game changed moves. As Black on 9×9 against two visits, Hard
played point 1 instead of 0 on play 85 of seed 17,946. It still lost.
The rerun shows no gain against KataGo. In particular, the middle levels
still won very few games. One- and twelve-visit runs can vary even with
the same settings, so use two visits for the main comparison.

## Reproducing the comparison

These are repeat openings for regression testing. Use different offsets
for an independent strength estimate. The native runs used four pairs per
batch starting at 8,768. Hard and Expert continued for another 32 pairs
starting at 8,800. We checked the seeds, seats and results against the
replays and pooled the pairs before computing the intervals. To get the
same sample in one run per matchup, build the Release executable and set
`qa`, `bench`, `out`, `KATAGO` and `GO_NET` as in the
[ladder instructions](StrengthLadder.md#reproduce-a-panel), then run

```sh
for level in medium hard expert ultimate; do
  case "$level" in
    hard|expert) pairs=64 ;;
    *) pairs=32 ;;
  esac
  "$bench" --games go9,go13,go19 --match "$level" --skip 8768 \
    --pairs "$pairs" --output "$out/go-$level"
done

python3 -B "$qa/ladder.py" "$bench" "$out/go-external" --games go19 go13 go9 \
  --skip 14336 --pairs 12 --batch-pairs 2 --jobs 9
python3 -B "$qa/ladder.py" "$bench" "$out/go-external" --games go19 go13 go9 \
  --skip 14336 --pairs 12 --batch-pairs 2 --verify --summary "$out/go.csv"
```

The external reporter verified the openings, replays, results and binary
identities. These concurrent runs do not measure device latency.

| Binary | SHA-256 |
| --- | --- |
| BoardBenchmark at `71114cf` | `09c4e2ccae0be4a3fdf8844586552e9bd71e4c383e4a55588be9f8245567c01a` |
| KataGo | `84a6475ae33278ad160900ca2367cc84d0a204c14d500c6ecf7db11fc6b293ab` |
| g170-b6c96 | `f5d32604e3675c480c7c8f6aa579a1ea857135628a0afccc8fa56330fbacd38d` |
