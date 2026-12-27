# How approachable are Easy and Medium?

This is the original evaluation at `978326c`. See [the follow-up](BeginnerTuning.md) for the changes and matched comparisons, and [the current Chess results](PracticeDefense.md#chess-beginner-benchmark) for the en passant correction.

December 27, 2026 · Six games · 15 modes · 52,480 simulated games

**Start with Chess and multiplayer Chinese Checkers.** Neither level consistently gave the scripted learner a chance to win those games. Check color balance separately in Gomoku and Go. Junqi Flip and Hidden look the most forgiving. Keep the current settings available while testing a gentler introduction with new players. Medium is currently the initial practice setting.

## What the learner scored

Every cell shows **against Easy / against Medium**, in percent. Higher is easier for the learner. A draw earns half a point. The mixed player usually follows Easy, switching to a simpler rule on a seeded one in five decisions. The simple player always follows that rule. A simpler choice can coincide with Easy or even be better. These are two ways to test how opponents respond to limited tactics. Neither represents a measured human skill level.

| Mode | Mixed, normal start | Mixed, benchmark start | Simple, normal start | Simple, benchmark start |
| --- | ---: | ---: | ---: | ---: |
| Chess | 15.4 / 4.1 | 18.8 / 5.5 | 1.2 / 0.0 | 1.6 / 0.0 |
| Xiangqi | 31.1 / 23.6 | 24.8 / 17.8 | 18.4 / 15.6 | 13.9 / 9.4 |
| Gomoku | 34.8 / 31.3 | 38.7 / 25.4 | 10.2 / 6.3 | 10.2 / 9.4 |
| Go 9×9 | 47.7 / 19.5 | 46.5 / 34.8 | 47.7 / 13.3 | 45.7 / 12.9 |
| Go 13×13 | 34.0 / 27.7 | 35.5 / 30.9 | 70.7 / 27.7 | 37.5 / 21.9 |
| Go 19×19 | 25.0 / 33.6 | 36.3 / 27.0 | 17.2 / 14.8 | 18.8 / 22.3 |
| Chinese Checkers · 2 | 18.0 / 10.2 | 20.3 / 9.4 | 8.4 / 12.1 | 9.0 / 9.6 |
| Chinese Checkers · 3 | 3.9 / 0.3 | 12.5 / 1.3 | 0.0 / 0.0 | 0.0 / 0.0 |
| Chinese Checkers · 4 | 7.0 / 0.0 | 8.0 / 0.2 | 0.0 / 0.6 | 0.7 / 0.1 |
| Chinese Checkers · 6 | 8.5 / 0.0 | 4.9 / 0.1 | 0.1 / 0.1 | 0.0 / 0.1 |
| Junqi Flip | 49.2 / 38.7 | 51.6 / 38.7 | 49.2 / 37.5 | 51.2 / 39.5 |
| Junqi Hidden | 49.8 / 43.2 | 56.3 / 35.5 | 53.9 / 45.1 | 55.3 / 46.7 |
| Junqi Open | 42.4 / 32.8 | 41.2 / 30.9 | 13.3 / 15.8 | 12.3 / 15.6 |
| Junqi Team Hidden | 52.0 / 44.9 | 50.2 / 44.9 | 51.4 / 43.4 | 50.8 / 47.3 |
| Junqi Team Open | 52.0 / 44.9 | 50.2 / 44.9 | 51.4 / 43.4 | 50.8 / 47.3 |

## Interpretation

- **Chess** is the clearest two-player concern. From normal starts the mixed player won only 14 of 256 games against Easy and 5 against Medium. The 51 draws against Easy lift the score from a 5.5% outright win rate to 15.4%. Both levels punish loose pieces, even though Easy looks ahead only one move. Try giving learners opportunities to recover after losing material.
- **Xiangqi** offers more chances. Easy still punished the simple player, and the mixed player's score against Medium varied with the opening. Playtest Easy with new players before adjusting Medium.
- **Gomoku** averages hide a strong color effect. Against Easy the mixed player won 80/128 as Black and 9/128 as White from the normal start. Against Medium it won 70 and 10. The same direction held on benchmark openings. Test both the first game and a color-swapped rematch before changing the whole level.
- **Go** needs separate checks by color and size. From normal 9×9 starts the mixed player won 18/128 as Black versus 104/128 as White against Easy. From benchmark openings that split was 31/128 versus 88/128. On 19×19 the mixed player did better against Medium than Easy from normal starts, but the ordering reversed on benchmark openings. The simple rule's 13×13 result also varied substantially. Treat these as signs of opening and style sensitivity. The scripted player does not understand life and death or negotiate dead stones.
- **Chinese Checkers** gets much harder when every opponent plays Medium. From normal starts the mixed player won 1 of 384 three-player games and none of 512 four-player or 768 six-player games. The same panel from benchmark openings produced 5, 1 and 1 wins. Even steady Easy won only 5.7%, 1.2% and 0.4% against all-Medium fields on the benchmark starts. A neutral share is roughly 33%, 25% and 17% respectively. The usual ladder test compares two players and gives a half point if a bystander wins. Here, losing the race to anyone scores zero. Prioritize a gentler field for new players and check whether they can spot multi-jump routes.
- **Junqi** Flip and Hidden offered competitive scores with both scripts. Open is less forgiving when a novice takes visible losing exchanges. In team modes a strong partner can mask individual mistakes. The two team modes produced identical scores because these probe policies make no use of the extra teammate ranks. Test Open separately with actual beginners.

## Method and limits

The first panel used 128 distinct benchmark setups per mode starting at offset 1,400. We ran the two scripted players and a steady Easy control against both levels from every seat, for 31,488 games. The other panel started at move zero with 128 seeds per mode and just the two scripted players, for 20,992 games. In Junqi both panels use new deals or seeded legal deployments. No deployment skill is measured. A normal deterministic board can produce repeated games across seeds. The two levels receive the same starts and random streams. In each game only one seat uses the scripted player. All other seats, including a Junqi partner, use the selected level.

| Game | Simpler rule |
| --- | --- |
| Chess and Xiangqi | Prefer the most valuable immediate capture, then a forward move. Ignore the reply. |
| Gomoku | Take a win, block an immediate loss, otherwise favor the longest connected line. |
| Go | Extend groups toward contact with open space. Pass after a pass or one board area of moves and accept scoring. |
| Chinese Checkers | Take one step or jump toward an unfilled goal hole. |
| Junqi | Take visible flags, seek captures, flip or approach enemy goals using only the player view. |

Ties use a seeded generator. All matches enforce legal actions, the existing turn limit and a save round trip. The tool reports W/D/L and a 95% interval by resampling whole seeds, keeping seats together. This interval captures variation under the scripted policy only. It cannot quantify uncertainty about human behavior. No Easy, Medium, Hard or Expert policy changed.

For human validation, let people who know only the rules play without coaching. Counterbalance level order and sides, including second-player rematches. Record wins, draws, abandoned games, how often players felt able to recover, and whether they wanted another game. Compare races against the fair share for their seat count. Separate a confusing rule or missed input from a loss to a stronger opponent.

## Reproduce

Use revision `978326c` for the original table. Later revisions changed the Easy policies and the Chess learner.

```sh
swift test -c release --package-path QA/BoardGames/Benchmark
bench=QA/BoardGames/Benchmark/.build/release/BoardBenchmark
out=$(mktemp -d)
"$bench" beginner --games all --pairs 128 --skip 1400 --output "$out/openings"
"$bench" beginner --games all --pairs 128 --from-start --output "$out/normal"
```

Here `--pairs` is the number of setups or seeds. Each is played from every seat. Each JSON file contains the mode, seed, learner seat, policy, opponent level, outcome and decision counts. A win in team Junqi belongs to both teammates. Use `--skip` for non-overlapping batches. Normal starts vary the learner's tie breaking and decision schedule, with legal deals for Junqi. The default progression command remains separate.
