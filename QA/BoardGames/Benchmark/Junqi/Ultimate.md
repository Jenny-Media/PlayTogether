# Junqi Ultimate results through Phase 7

The five simulation candidates are opt-in. The app and default benchmark
use the tactical policies, including the [Flip Ultimate camp defense
fix](Flip.md#active-flip-ultimate-at-51720c2). All candidates use the same offline
Swift rules simulator. No third-party engine, online service or download
is required.

## Strength

The point targets are at least 55% against frozen Ultimate and 80% against
frozen Expert. Each column gives the candidate's score and a paired 95%
bootstrap interval. Each deal counts twice per opponent with seats swapped.
Draws count half. In team games the candidate controls a pair of partners,
each using its own view. All reference players use `229a151`.

| Variant | Evaluated build | Deals | vs Ultimate | vs Expert | Median / p95 / max ms |
| --- | --- | ---: | --- | --- | ---: |
| [Team Hidden](TeamOpen.md#paired-validation-of-b425203) | `b425203` | 128 | 58.98% (53.12–64.45) | 86.33% (82.03–90.23) | 197 / 993 / 4,074 |
| [Team Open](TeamOpen.md#paired-validation-of-b425203) | `b425203` | 128 | 62.11% (56.25–67.97) | 85.94% (81.64–89.84) | 203 / 1,061 / 4,873 |
| [Hidden](Duels.md#hidden-recapture-threshold-at-9f43acf) | `9f43acf` | 128 | 55.27% (49.61–60.74) | 87.30% (83.59–90.82) | 59.5 / 130 / 320 |
| [Open](Duels.md) | `42fb5e5` | 128 | 72.27% (66.80–77.54) | 93.75% (91.02–96.48) | 162 / 290 / 893 |
| [Flip](Flip.md#known-endings-at-7a33548) | `7a33548` | 1,024 | 52.34% (50.56–54.13) | 62.30% (60.40–64.16) | 6.91 / 30.88 / 93 |

Four variants reached both point targets. Team Hidden's interval against
Ultimate includes values below 55%. Hidden's interval also includes 50%.
The Hidden row repeats the locked validation on the final integer
threshold implementation. Flip scored above even against Ultimate but
missed both targets. Its gain against Expert over the current policy is
uncertain. Keep the current app policy. Measure on a physical device
before a rollout decision. These timings were collected under varying
concurrent load on a Mac. None of the matches estimates human difficulty.

## What changed

- **Phase 5.** After the [initial comparison](TeamHiddenMatches.md),
  the driver gained interruption handling and corrected usage messages. Replaying the 256
  original games exposed costly early attacks and ineffective camp
  occupation. [Route planning](TeamRoutes.md) and [prediction of the
  next three replies](TeamReplies.md) compare moves over the same
  possible deployments with separate opponent and partner evaluations.
- **Phase 6.** [Team Open](TeamOpen.md) retains visible partner ranks.
  Both team variants check threats and mobility in actual turn order,
  including the last playable turns. [Open and Hidden](Duels.md) use
  full public reconstruction or constrained sampling respectively.
  The logs distinguish completed comparisons from fallback choices.
- **Phase 7.** [Flip](Flip.md) evaluates weighted reveals using the
  public history and considers replies after observing each draw.
  Protected reveal locations performed better than deeper sampled
  continuations in development. First-flag exposure remains a major
  source of losses.

## Final regression checks

The last prototype change was `7a33548`. It changed one game history
and no outcomes on the locked Flip deals. The four earlier rows use
previously frozen results. The final report revalidated all 2,048 prior
records and 86,838 decision logs. A separate repeat used the first
deployment per mode against both opponents in both seats. All 16 game
histories, outcomes and work counts matched across 756 decisions.

After the active Flip fix at `51720c2` the [simulator](Simulator/README.md)
replayed 500,618 actions across all five modes. Of 500 decisions, only one
Flip Ultimate move changed relative to `229a151`. The
[information checks](Simulator/Information.md) passed on all 18,120
sampled deployments. The default tactical suite passed all 30 Hidden
and 49 team and Flip positions. The Junqi and benchmark Release packages
passed 104 and 35 tests, including a Flip position where entering
a protected camp would let the opponent capture the flag by rail.
All 24 Python checks ran with both dedicated match binaries. They cover
background signals and a worker failure during replay validation. No
rules or information discrepancies were observed.

| Prototype | Mandatory positions | Additional checks |
| --- | ---: | --- |
| Team Hidden | 40 | 19,864 related layouts, 672 urgent cutoffs and 12 terminal positions |
| Team Open | 40 | 13,520 related layouts, 672 urgent cutoffs and 24 terminal positions |
| Hidden | 60 | 5,554 layouts and 136 permitted replacements |
| Open | 60 | 45,040 host replies |
| Flip | 18 | 13,876 reveal branches and 607,182 replies |

The position counts include rotated fixtures. Related layouts and
repeated thermal budgets are correlated. For commands and details see
the [QA guide](README.md) and the per-variant reports above.
