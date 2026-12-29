# Comparing the shared Junqi simulator with the frozen host

The reference is `229a151d79b3ec268d788bdfb314c7d77577d7bc`, locally tagged
`junqi-ultimate-229a151`. The driver archives this exact commit and compiles
its unmodified Junqi sources as a separate Swift module. It also verifies
that both versions use identical BoardKit difficulty and budget sources.
Only the test executable links the references. The existing strength matches
keep their original opponents. For Flip Ultimate decisions alone, the driver
also builds `51720c29bf2413473c4fa8c5e61feb5a9435824c`, which includes the
[camp defense fix](../Flip.md#active-flip-ultimate-at-51720c2). It passes
the same frozen player projection to both policies, reports every change
from `229a151` and requires the current move to match the corrected policy.
Every rule check still uses `229a151`. All five levels must return a move
on the frozen host's legal list. Easy, Ultimate and Flip Expert also
have to match their frozen decisions. This allows intentional changes
to Medium, Hard and the other Expert policies without losing coverage
of rules, projections and saves. The [practice ladder](../../PracticeLadder.md)
and [tactical checks](../README.md) measure those policies separately.

Run from the repository root with Swift 6 on macOS and both reference commits
available locally. The output directories must be empty.

```sh
set -e
lab=QA/BoardGames/Benchmark/Junqi
out=$(mktemp -d)
bash "$lab/Simulator/build.sh" "$out"
for mode in flip hidden open teamHidden teamOpen; do
    "$out/check" "$mode"
done
swift test -c release --package-path Games/Board/Junqi
swift test -c release --package-path QA/BoardGames/Benchmark
tactics=$(mktemp -d)
bash "$lab/build.sh" "$tactics"
"$tactics/junqi"
```

## What the comparison checks

For each seed the reference host supplies the legal actions. The driver
repeats its choice on the current host and on a copy of the simulator.
Every other game favors captures. Openers rotate, and the driver finishes
the game that crosses 100,000 board actions. Deployments are verified
separately and excluded from this total. The driver compares the acting
player's legal plays, turns, battle events, winners and all player and
spectator projections, including after setup and the final action.

Full host saves and every projected record are decoded and compared in
both directions at the end of each game and at 20 live positions per mode.
Those live positions also test reconstruction from the observed history
and supplied deal, plus decisions at all five difficulty levels. The
comparison rotates the acting seat and retries on another deal if play
ends before a scheduled probe. Only the projected view goes to the policy.
Seeds reproduce the sequence with the same Swift toolchain. A reported
mismatch includes the mode, seed, starting seat and ply.

## Practice rebalance

All five modes passed 500,618 plays in 2,982 games. All 500 decisions
were legal. The 220 exact comparisons passed too, with 60 in Flip and
40 in each other mode. The separate `--information` run checked 18,120
sampled deployments across 4,530 views in Hidden, Team Hidden and Team Open.

## December 28, 2026 comparison before the practice rebalance

Across the same 500,618 actions and 500 decisions, the rules, projections
and all 400 Easy through Expert decisions matched `229a151`. Only one
Ultimate probe changed. At Flip seed 100026, ply 102, the corrected policy
chose 20→21 over 33→38. All 20 Flip Ultimate probes matched `51720c2`.

## December 27, 2026 results

Optimized arm64 macOS build at `f3fa108`, Apple Swift 6.4.4. No differences
in 500,618 plays across 2,982 games. All 500 sampled decisions agreed.
The time columns measure applying one action to a copied simulator,
including copy-on-write and validation. Move enumeration, projection,
deal reconstruction and AI search are outside that timer.

| Mode | First seed | Games | Plays | Battles | Flag wins | Immobilizations | Draws | Median µs | p95 µs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Flip | 100001 | 1234 | 100008 | 17203 | 1122 | 87 | 25 | 0.459 | 1.500 |
| Hidden | 110001 | 610 | 100044 | 16506 | 46 | 295 | 269 | 1.292 | 2.416 |
| Open | 120001 | 614 | 100088 | 16594 | 48 | 293 | 273 | 1.333 | 2.417 |
| Team Hidden | 130001 | 262 | 100362 | 12520 | 17 | 122 | 123 | 2.125 | 4.666 |
| Team Open | 140001 | 262 | 100116 | 12651 | 11 | 129 | 122 | 2.375 | 5.458 |

Flip included 45,155 reveals. The package tests exercise invalid commands,
branch isolation, covered railway squares, alternative concealed layouts
and combat with identical casualties but different flag disclosures.
The tactical driver also checks two Team Hidden lines independently of
the policy's chosen move. A commander trade reveals a capturable flag
after all 25 partner answers on either layout. Two of 89 replies block
the railway defense on the exposed line, compared with zero of 99 after
the protected retreat.

These checks measure agreement with the frozen rules on the sampled games.
Errors common to both versions can still escape the comparison. Timings
depend on machine load and do not measure mobile performance or playing
strength. No AI policy changes are part of this stage.

## Hidden information

Run `"$out/check" --information` with the same build to verify sampled
deployments against the independent frozen rules. The [sampling report](Information.md)
includes the seeds, timing scope and limitations. Record comparison errors
include the conversion direction and the affected host save or viewer.
