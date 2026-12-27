# Go Ultimate against KataGo

December 27, 2026 · Swift Release · arm64 macOS

All three win-rate targets passed on both opening sets against the same two-visit KataGo profile. The second set was held out from Ultimate tuning but had already appeared in the [Expert color check](GoExpert.md#equal-level-color-check).

The [later input correction](UltimateCorrections.md#go) reran these openings. The [subsequent validation](ReviewFollowup.md#go) used a third set checked against the available replay archive.

| Board | Target | Previous, original | New, original | Previous, second | New, second |
| --- | ---: | ---: | ---: | ---: | ---: |
| 9×9 | 75% | 27/64 (42.2%) | 58/64 (90.6%) | 21/64 (32.8%) | 64/64 (100%) |
| 13×13 | 65% | 14/64 (21.9%) | 59/64 (92.2%) | 18/64 (28.1%) | 62/64 (96.9%) |
| 19×19 | 60% | 8/64 (12.5%) | 64/64 (100%) | 9/64 (14.1%) | 57/64 (89.1%) |

| Board and opening set | New 95% interval | Wins as Black / White out of 32 each | Mean point margin, previous → new |
| --- | ---: | ---: | ---: |
| 9×9 original | 82.8–96.9% | 29 / 29 | −5.6 → +9.4 |
| 9×9 second | 100–100% | 32 / 32 | −8.9 → +7.4 |
| 13×13 original | 85.9–98.4% | 28 / 31 | −28.3 → +14.5 |
| 13×13 second | 92.2–100% | 32 / 30 | −19.7 → +15.0 |
| 19×19 original | 100–100% | 32 / 32 | −59.8 → +32.9 |
| 19×19 second | 81.2–95.3% | 25 / 32 | −52.4 → +30.3 |

All seven 19×19 losses were as Black on the second set. Its 78.1% win rate in that seat still beat the 60% target. The 21.9 percentage point color gap on this set warrants monitoring. Across both sets the gap was 10.9 points.

## Effect of playing on after a pass

Ultimate continued after an opponent pass in 57 of 384 games. Replaying the unmarked area score confirmed it was behind each time it declined a pass. It won 50 of those games. An immediate pass in those positions would have ended the game with a loss under these benchmark rules.

| Board | Continued, original + second | Won after continuing | Longest consecutive replies to passes |
| --- | ---: | ---: | ---: |
| 9×9 | 23 | 21 | 4 |
| 13×13 | 19 | 16 | 10 |
| 19×19 | 15 | 13 | 7 |

This can lengthen the endgame. In the longest example, 13×13 seed 28009, KataGo passed ten times while Ultimate took eight stones in several groups and eventually won by 1½ points. A human may also choose to play during this sequence. Verify that the endgame feels clear in a human playtest.

## Development trials

The first four trials used the same 12 paired openings at offset 4,096. Ladder features alone won 10, 8 and 10 games out of 24 on the three sizes. Moving to the ten-block network won 11, 11 and 11. Increasing capture priority directly sometimes sacrificed winning leads. Evaluating proposed cleanup moves before switching won 17, 21 and 19 with 40/14/9 visits. The deeper 9×9 search won 47/64 over 32 development pairs before the change to pass replies. These are tuning samples with multiple variables changing between trials.

## What changed

The new opponent reads ladders, their escape moves and two prior positions. Its Swift evaluator uses the [extended ten-block g170 network](../../../Games/Board/Go/Weights.md). The app keeps one copy of the new weights and uses Accelerate offline. No KataGo executable, source, or third-party runtime is bundled.

The search evaluates up to eight legal continuations per position. It starts the policy normalization at the best legal move, combines win probability with expected point lead and stops once no remaining simulation can change the visit winner. The maximum visit counts increased from 12/8/6 to 64/14/9. The existing cancellation, thermal, power and eight-second cooperative time limits still apply. Search and ladder reading are bounded, so ko, long ladders and life-and-death judgments can remain uncertain.

The network may expect a human to remove dead stones. The benchmark accepts the board without edits. To reduce this discrepancy, Ultimate uses ownership estimates to identify trapped groups and checks the expected cost of finishing a capture. When the other player passes, Ultimate can close a liberty or capture if it is behind on the unmarked board. It passes back when ahead or without a clear continuation. The human can play normally or pass again. Two consecutive passes still start review. Players retain control of marks and resumption. Easy through Expert still pass back immediately.

A regression test replays opening seed 21212 on 9×9. Black trailed by 3½ points. After two White passes interleaved with Black plays at intersections 0 and 19, Black captured seven stones and led by 13½. The test verifies the actual capture after two save round trips.

## Comparison design

For each opening set and size, both players took both colors from 32 distinct four-stone openings. We rebuilt the previous Ultimate at `4e95db5`. All 192 previous games at offset 16,384 reproduced the original replay files byte for byte. The second set at offsets 20,000–20,031 was disjoint from the first. All 32 layouts per size were repeats from the Expert comparison at offsets 19,968–20,223 with the same generator. Both builds played both sets, totaling 768 games. The win targets apply separately to each board size. There were no draws.

The opponent was the same KataGo 1.19.0 Eigen CPU executable, one thread, two visits, six-block network, fixed symmetry and both seeds set to `BoardBenchmark`. There was no resignation or pondering. Rules were area scoring, positional superko, no suicide and 7½ komi. We checked the hashes against the [original benchmark](Ultimate.md) artifacts.

- Engine SHA-256 `84a6475ae33278ad160900ca2367cc84d0a204c14d500c6ecf7db11fc6b293ab`
- Reference network SHA-256 `f5d32604e3675c480c7c8f6aa579a1ea857135628a0afccc8fa56330fbacd38d`

This measures practical progress against a deliberately limited opponent. Our player uses a larger model and more computation. These results cannot establish a human rank or strength against unrestricted KataGo. Intervals are 95% paired bootstrap estimates with 5,000 resamples. A 64/64 sample gives a degenerate 100–100 interval because every sampled pair was won. The true win probability remains uncertain.

## Native checks and resources

Ultimate faced Expert on another 32 opening pairs per size at offset 21,400. Times below are the highest batch median, highest batch p95 and single slowest decision in milliseconds, on a Mac with other matches running concurrently.

| Board | Wins | 95% interval | Black / White wins | Median / p95 / max (ms) |
| --- | ---: | ---: | ---: | ---: |
| 9×9 | 64/64 | 100.0–100.0% | 32 / 32 | 361.1 / 611.4 / 1223.0 |
| 13×13 | 64/64 | 100.0–100.0% | 32 / 32 | 134.6 / 261.6 / 749.0 |
| 19×19 | 64/64 | 100.0–100.0% | 32 / 32 | 172.4 / 326.7 / 958.8 |

- The maximum batch p95 across external games was 521 ms. A separate one-pair run per board against Expert at offset 5,500 peaked at 52,494,336 bytes resident for the entire host process, measured with `/usr/bin/time -l`.
- The unsigned generic iOS Release bundle with Xcode 27.3 grew from 25,549,538 to 33,490,902 bytes, a 7.94 MB increase. We checked the packaged network hash and confirmed the old file was absent. The increase since the pre-Ultimate app was 12.37 MB in total. Actual App Store download size varies.
- All 23 GoCore and 21 benchmark Release tests passed. BoardGamesCI passed all 295 tests on the existing iPad Pro 13-inch M5 simulator running iOS 27.3. The 72 lower-level games (36 opening pairs) at offset 10 produced identical replay bytes for both builds.
- The Mac results are within the working memory and timing budgets. Physical device latency, battery use, cancellation under load and sustained thermal performance still require device testing.

## Reproduce

Run from the repository root. Set `katago` and `go_net` to the absolute paths in the [KataGo instructions](External.md). Build the previous player at `4e95db5` and the new player at `7d624c9` with their respective bundled weights. Later changes to Go search and inputs affect the scores. Each run below keeps an entire 32-pair range in one folder.

```sh
set -eu
work=$(mktemp -d)
for revision in 4e95db5 7d624c9
do
  src="$work/$revision"
  mkdir "$src"
  git archive "$revision" Games/Board Packages/BoardKit QA/BoardGames/Benchmark |
    tar -x -C "$src"
  package="$src/QA/BoardGames/Benchmark"
  swift build -c release --package-path "$package"
  bench="$package/.build/release/BoardBenchmark"
  for game in go9 go13 go19
  do
    for start in 16384 20000
    do
      "$bench" external --game "$game" --engine katago --binary "$katago" \
        --network "$go_net" --visits 2 --level ultimate --pairs 32 --skip "$start" \
        --output "$src/$game-$start"
    done
    if [ "$revision" = 7d624c9 ]; then
      "$bench" --match ultimate --games "$game" --pairs 32 --skip 21400 \
        --check --check-target --max-go-gap 15 --output "$src/$game-expert"
    fi
  done
done
# Only the second archived runner includes check-go. Verify both sets with it.
verifier="$work/7d624c9/QA/BoardGames/Benchmark/.build/release/BoardBenchmark"
for revision in 4e95db5 7d624c9
do
  for game in go9 go13 go19
  do
    for start in 16384 20000
    do
      run="$work/$revision/$game-$start"
      "$verifier" external report "$run"
      result_code=0
      "$verifier" external check-go "$run" || result_code=$?
      if [ "$revision" = 4e95db5 ]; then
        test "$result_code" -eq 1
      else
        test "$result_code" -eq 0
      fi
    done
  done
done
```

The older player missed all three targets on both sets (exit 1). A validation error (exit 2) stops the script. Both builds predate native and replay hashes. With the current runner inspect each full folder separately using `external report --allow-legacy "$run"` and `external check-go --allow-legacy "$run"`.

The original comparison divided the new player’s external runs into contiguous batches of four pairs on 9×9 and 13×13 and two on 19×19. Native matches used four pairs per batch. Only the historical verifier pools these legacy batches. As a control, restarting the prior engine at offsets 16,392 and 20,008 reproduced the 24 corresponding games across the three sizes byte for byte. Reserve different openings for future validation.
