# Junqi hidden deployment sampling

December 27, 2026 · optimized arm64 macOS · Swift 6.4.4 · model `7039307`

Run from the repository root with the [frozen simulator reference](README.md)
available in Git.

```sh
set -e
out=$(mktemp -d)
bash QA/BoardGames/Benchmark/Junqi/Simulator/build.sh "$out"
"$out/check" --information
```

## Independent replay

The pre-simulator host at `229a151` generates 64 games per mode, rotating
the starting seat. Half the games prefer captures. The others choose
uniformly from legal plays. At deployment completion and every 13 plays
thereafter, the driver passes only the active player's serialized view
to the model. The sampler uses a separate random stream. It draws four
deals and repeats the first draw with the same seed.

For each draw, the driver recovers complete armies from the hypothetical
owners' opening views. A new frozen host validates those deployments and
replays the public actions. The entire actor history must match the original
observation. Current synthetic views for all seats and spectators must
also agree with the new frozen host on that deal.

| Mode | First seed | Views | Late views | Deals | Build model p95 | Sample median | Sample p95 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Hidden | 150001 | 809 | 154 | 3236 | 0.108 ms | 0.143 ms | 0.386 ms |
| Team Hidden | 160001 | 1866 | 278 | 7464 | 0.306 ms | 0.443 ms | 0.944 ms |
| Team Open | 170001 | 1855 | 283 | 7420 | 0.203 ms | 0.353 ms | 0.805 ms |

All 18,120 draws passed independent replay. At each of the 4,530 observations
the four opening deals were distinct and at least two differed in the
ranks of surviving pieces. Late views start at 90 plays per seat. The
repeated first draw is excluded from the totals. Timings include model
construction or one full sample with the current simulator's validation.
The independent replay is outside both timers. Other local checks ran
concurrently. These measurements do not predict phone search latency.

## Coverage and limits

The package tests compare equivalent observations from different hidden
deals, preserve known partner ranks, enforce correlations between captured
pieces, and exercise engineer turns, commander deaths, impossible movement,
cancellation and work limits. The [team tests](../TeamSafety.md) also sample
the recorded endgames and check that both possible partner flag locations
still occur before disclosure.

The default limit of 128 nodes counts the root and each attempted assignment
at an unresolved cross-army contact. Each independent inventory has 25
physical copies. Sampling uses matching to keep every placement feasible.
The final replay rejects inconsistent deals. A search can exhaust its
budget even if a valid assignment exists. Observations in one game are
correlated. These checks establish consistency on the tested histories
and do not establish an unbiased distribution or stronger AI.

## Additional deals

An additional run used the same model and verification code with only
the three seed starts changed in a scratch driver to 180001, 190001 and
200001, respectively. All 18,024 draws across 4,506 views passed. The four
deals at each observation were distinct. Two Hidden positions had identical
surviving ranks across all four draws, so the variation there came entirely
from the opening identities of captured pieces. This does not establish
that the remaining ranks were uniquely determined.
