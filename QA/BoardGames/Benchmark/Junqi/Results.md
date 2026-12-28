# Hidden Junqi Ultimate redesign

December 27, 2026 · arm64 macOS · Swift 6.4.4, optimized · candidate `9c6488a`

## Paired games

The result exceeded the goals of 60% against the earlier Ultimate and 75% against Expert. Each comparison used the same 1,024 reserved deals, seeds 45,001–46,024, in both seats. None of the deployments overlapped the 3,072 older deals used to compare the previous versions. Those older batches also supplied development trials. Count a win as one point and a draw as half. The intervals resample whole pairs 5,000 times.

| Frozen opponent | Wins / draws / losses | Score | 95% interval | Seat 0 / seat 1 | Median / p95 / max ms |
| --- | ---: | ---: | ---: | ---: | ---: |
| Ultimate on PR #109, `8ff41cc` | 1,020 / 554 / 474 | 63.33% | 61.69–64.92% | 63.82 / 62.84% | 0.726 / 1.310 / 44.717 |
| Ultimate merged in #99, `3b91022` | 1,024 / 552 / 472 | 63.48% | 61.82–65.06% | 63.92 / 63.04% | 0.723 / 1.309 / 35.629 |
| Expert, `8ff41cc` | 1,784 / 80 / 184 | 89.06% | 87.82–90.28% | 89.40 / 88.72% | 0.657 / 1.213 / 11.847 |

Only nine game histories differed between the two Ultimate references. Treat them as related comparisons. The candidate won 49.8% of games outright against #109 and drew 27.1%. Times include the candidate's masked projection and decision, measured with six benchmark workers on the Mac. No phone timings or human ratings were measured.

## What changed

[HiddenArmy](../../../../Games/Board/Junqi/Sources/JunqiCore/HiddenArmy.swift) follows all 25 opposing identities through public moves, battles and commander disclosures, including captured pieces. Matching assigns one legal rank copy to each original deployment slot. An alternating cycle check keeps all assignments supported by those constraints. The engine has no opponent projection. When an exchange is hypothetical, the solver conditions the possible replies on its outcome.

[HiddenDuel](../../../../Games/Board/Junqi/Sources/JunqiCore/HiddenDuel.swift) searches our move and one opposing reply. It groups equivalent combat outcomes, checks the flag, mobility and move cap, and scores exchanges, routes, repetition and nearby threats. It considers a possible winning reply conservatively. The exchange and mine probabilities are estimates. The search does not solve longer forced sequences.

## Tactical and regression checks

The [suite](README.md) was committed first in `789040e` with the original engine. The candidate passed 28/28 positions and 2,645/2,645 legal deployments, up from 25/28 and 2,537/2,645. These are correlated cases deliberately selected to exercise known failure modes. The two review positions now choose 51→56 to preserve the only winning chance and 7→8 to stop an attack while keeping the bomb. In trapped-6901, 21→16 avoids the immediate reply on all 73 layouts. Changing concealed ranks while keeping the player view fixed never changed the decision.

An offline replay audit checked the case where two enemy pieces can only be the army and commander but a third still lists the commander. On the previous 6,144 games, the count dropped from 487 to zero across 279,019 Ultimate turns. On the 4,096 new games against #109's opponents, all 223,411 candidate turns retained the true ranks among the possibilities, with no instance of the same contradiction or missed certain flag capture. The audit alone reads both sides to verify the player inference.

All 43 Junqi and 35 benchmark Release tests passed. Compared with #109, 2,336 control replays were byte-identical. Those included Hidden Expert vs Hard (1,024 pairs at offset 5,120), Hidden Medium vs Easy and Hard vs Medium (64 pairs each at offset 10), and Ultimate vs Expert in Flip, Open, Team Hidden and Team Open (four pairs each at offset 10).

## Repeat the measurements

From the repository root, use the [driver instructions](README.md). The following seeds have already been used. Keep future independent evaluations separate.

```sh
set -eu
lab=QA/BoardGames/Benchmark/Junqi
out=$(mktemp -d)
bash "$lab/build.sh" "$out/candidate"
"$out/candidate/junqi"
python3 "$lab/compare.py" "$out/candidate/junqi" 45001 1024 "$out/results" --jobs 6
# Additional comparison against the version that landed in #99.
sed 's/^rev=.*/rev=3b910228a7c96af9138942d359887e60099d0b89/' "$lab/build.sh" > "$out/merged.sh"
bash "$out/merged.sh" "$out/merged"
python3 "$lab/compare.py" "$out/merged/junqi" 45001 1024 "$out/merged-results" --jobs 6
```

The last command also reruns Expert. Its implementation is unchanged between the two references.
