# 军棋 · Junqi

These untimed family rules use one battle table for five variants. Choose
the variant before anyone joins. The following describes the rules engine.
Physical device acceptance and distribution are tracked in the
[milestone log](../../../QA/PlayTogetherMilestone.md).

## Seating and visibility

Seat 0 starts the first round. On a fresh rematch, the next seat starts.
Turns follow seat order, wrapping to 0. In duels, seats 0 and 1 sit at
the bottom and top. In 四国军棋, seats 0, 1, 2 and 3 sit at the bottom,
left, top and right. Opposite seats are partners.

| Variant | Seats | Opening | Ranks visible during play |
| --- | ---: | --- | --- |
| 翻棋 | 2 | The host shuffles both armies together, face down on the 50 stations outside the camps. Each player has a fixed color. | Everyone sees the owner and rank of each piece as it is turned over. |
| 暗棋 | 2 | Each player privately deploys an army. | Each player sees their own ranks. |
| 明棋 | 2 | Each player privately deploys an army. | Once both players confirm, all ranks are public. |
| 四暗 | 4 | All four players privately deploy. | Each player sees their own ranks. Partners' ranks stay hidden. |
| 双明 | 4 | All four players privately deploy. | Once all four confirm, partners see each other's ranks. |

In 翻棋 spend a turn either revealing any face-down piece or moving an
already revealed piece of your own color. A covered piece blocks movement
and cannot be attacked. The hidden owner and rank become public together.
For example, the first player can reveal their commander, the second
player can reveal their own flag next to it, and the commander can capture
the flag on the third turn.

In the other variants, the starting seat deploys first. Each player can
shuffle their own layout or swap two pieces and confirm the full army.
All drafts and swaps stay on the player's device. Until every deployment
is confirmed, each player sees only their own ranks. Other players can
see which armies have been submitted. Deployment never consumes a play
turn. The first player to deploy also makes the first move.

## Deployment

Each army occupies 25 stations on its own six rows. Leave the five camps
empty. Put the flag in one of the two rear headquarters, the mines in
the back two rows, and the bombs behind the front row.

| Piece | Count | Combat strength |
| --- | ---: | --- |
| 司令 · Commander | 1 | 9 |
| 军长 · Army | 1 | 8 |
| 师长 · Division | 2 | 7 |
| 旅长 · Brigade | 2 | 6 |
| 团长 · Regiment | 2 | 5 |
| 营长 · Battalion | 2 | 4 |
| 连长 · Company | 3 | 3 |
| 排长 · Platoon | 3 | 2 |
| 工兵 · Engineer | 3 | 1 |
| 炸弹 · Bomb | 2 | Special attack |
| 地雷 · Mine | 3 | Immobile |
| 军旗 · Flag | 1 | Immobile |

## Roads, railways and combat

- Move one connection along a road, including a diagonal road to or from
  a camp. An occupied camp is safe. A piece inside headquarters stays
  there for the rest of the game, including in 翻棋.
- A mobile piece can travel any clear distance along one straight rail.
  Engineers may turn at rail junctions. On an empty duel board, using
  zero-based row-major indices, a platoon can travel from 50 to 5 on
  the left rail. An engineer can also turn at 5 and continue to 9.
- Stop upon reaching a piece. You can attack an exposed enemy on the
  last station of a legal route. You cannot cross a blocker, attack a
  partner, or pass through an occupied camp. Duels have three crossings.
  Four-player games have three rail entrances per arm into a central
  three-by-three rail grid.
- The stronger rank survives on the contested square. Equal ranks remove
  both pieces. For example, a company defeats a platoon and loses to a
  battalion. The attacker always leaves the starting square.
- An engineer disarms a mine and takes its square. A bomb and a mine
  remove one another. Any other attacker loses against a mine. In combat
  with a mobile rank a bomb removes both pieces.
- Capture of a flag takes precedence over the bomb rule. Any moving
  attacker, including a bomb, can capture it and occupy the flag's square.
  Mines elsewhere do not have to be cleared. Losing a commander publicly
  reveals that army's flag in every variant with private deployment.
  In 翻棋 a covered flag stays covered until flipped.

## End of a game

The first flag capture ends the game for everyone. A player can resign
on their own turn, including during deployment. If the next player has
no legal action their side loses. In a four-person game a win belongs
to both partners. There is no individual elimination phase. Draw after
120 play turns per seat, counting flips, with a win taking priority on
the last turn.

## Host, replay and tests

Only the host stores `JunqiGame`, including its shuffled deck, confirmed
deployments and moves. Send a `JunqiView` for the recipient's actual game
seat. A spectator view uses `nil` and contains only public information.
A waiting room can withhold the entire position. The host resolves
battles and announces the result without sending private casualty ranks.
Computer decisions use the acting seat's projection. Easy prefers nearby
captures and avoids known losing battles in Open. Medium weighs visible
battles, considers recaptures in Open and protects approaches to the flag.
In Open the nominal search depths for Hard, Expert and Ultimate are one,
two and four plies, with tactical extensions. Medium, Hard and Expert
check the opponent's immediate winning replies before accepting an
Open move. An interrupted Expert search retains the last completed
safe choice. Flip Medium checks legal attacks from revealed pieces and
can block a flag attack before capturing elsewhere. A piece locked in
headquarters cannot attack an adjacent flag. Flip Hard checks for newly
exposed lines to the flag and discounts follow-up attacks more than Expert.
Flip Expert retains its existing evaluation.

In Hidden and both team modes Hard uses public flag deductions, guards
the rear and favors repositioning over uncertain exchanges. In team games,
Hard first takes a known winning flag capture. If the next opponent has
one piece threatening a known allied flag, Hard prefers a capture or
trade that stops it against every rank consistent with the player's view.
In Hidden, the repositioning bonus fades during quiet play. Hard also
discounts routes taken since the last battle. Hidden Medium and Hard use the same safety
check before preferring a flag defense or a higher positional score.
Using only public history and the player's own ranks, they reject a move
when every feasible outcome allows a certain winning reply and there is
an alternative. They keep possible flag captures and respect the turn limit.
Expert also
estimates unknown defenders and looks for follow-up attacks. With 38 or
fewer pieces in Hidden or 84 or fewer across four armies, Expert switches
to the same public-information reply search that Ultimate uses throughout.
In a Hidden duel, Expert also uses that search to reconsider repeated
quiet moves before the armies have thinned out.
Reconnecting players get the same projection as a continuously connected player.

Move zero is the opening after deployment. The replay contains the
viewer's permitted opening and public events. A flag revealed on turn 8
is still hidden from opponents on turn 7, even after the game ends.
Finished games keep the same visibility rules. Hidden ranks have no
persistent identifier in guest data.

Run `swift test` in this directory. Fixtures cover legal full games in
all five variants, a three-turn 翻棋 win, a 13-turn 暗棋 and 明棋 win,
movement and combat, team visibility, hidden alternatives with identical
guest data, save validation, public replay and the turn limit. These
package tests use in-memory game states without network discovery.

## Simulating a deal

The host keeps a private `JunqiSimulator` and a log of accepted actions.
The simulator owns the transitions for all five variants, including setup,
resignation, public flag disclosures and Flip reveals. It is a Swift value.
Copy a position before playing a different line. `legalPlays` lists moves
and flips for the acting seat. Deployment and resignation are separate
commands checked by `play(_:by:)`.

A policy starts with its own `JunqiView`. After setup,
`simulation(armies:deck:)` accepts a proposed full deal. Supply armies in
deployment order from the starting seat, or a Flip deck in the combined
home order of seats 0 and 1. It returns a branch only if replaying the
actions produces the exact observed history and current view. Pass only the
acting seat's projection to each simulated player. Never use the live host
or its save to construct a policy input.

The [simulator comparison](../../../QA/BoardGames/Benchmark/Junqi/Simulator/README.md)
checks the shared rules against the pre-extraction host.

## Sampling concealed deployments

`HiddenInformation(view:)` accepts the active player's projection after
deployment in Hidden, Team Hidden and Team Open. Construct it once per
decision. Use `sample(using:nodeLimit:budget:)` for each proposed deal,
passing a generator independent of the actual deployment and a shared
decision budget. Each successful call returns a separate simulator. Only
the current player's projection should reach a policy in that branch.

The model tracks the original 25 slots per army, including casualties.
It uses movement, surviving and eliminated ranks, and commander disclosures
to constrain them. In Team Hidden a battle can join two unknown ranks.
The sampler resolves those dependencies before drawing the remaining
pieces without replacement. It then replays the deal and checks the
entire projected history. A cancelled, exhausted or inconsistent request
can return nil. Discard the attempt and never substitute the real layout.

Samples represent possible worlds. Their frequencies are approximate,
especially after exchanges between concealed pieces. They provide no
guarantee of optimal play or calibrated probabilities. The active app
policies do not use the sampler. Flip has its own reveal inventory, and
Open already shows all deployed ranks.

See [the model checks](../../../QA/BoardGames/Benchmark/Junqi/Simulator/Information.md)
for the independent replay procedure and measured costs.

## Team Ultimate prototype

The opt-in search accepts the acting player's Team Hidden or Team Open
projection after deployment. Team Open keeps the visible partner fixed.
Team Hidden balances the two possible partner flags until one can be ruled
out. Use a separate random stream for search, independent of the deal and
the other players. The Junqi QA driver can call it this way.

~~~swift
var search = DealGenerator(seed: 42)
let decision = TeamUltimate(view: actor)?.choose(using: &search)
~~~

Each legal candidate starts from the same sampled position. Three replies
complete the rotation unless the game ends sooner. Each reply uses the
new actor's own projection. In a defensive position, the initial move
considers both possible partner flags and remains in place until the
entire batch finishes. In other positions, a completed comparison can
update the move. A hidden partner flag requires a pair of deals.
The app and the ordinary benchmark still use the existing Ultimate policy.

See [the prototype checks](../../../QA/BoardGames/Benchmark/Junqi/Prototype.md)
for sampling, limits, commands and tactical results.

## Two-player Ultimate prototypes

The [two-player QA driver](../../../QA/BoardGames/Benchmark/Junqi/Duels.md)
can call the Open or Hidden search using the acting seat's observation.
Open reconstructs the entire public game. It checks wins and emergency
replies before searching deeper. Hidden starts from its deterministic
tactical move, then compares the legal choices across the same sampled
deployments. Before changing the move, it checks for immediate wins,
losing replies and recaptures using publicly supported ranks.
Interrupted batches leave the tactical move in place.
Use an independent random stream for Hidden. Both policies use the
shared simulator and remain separate from the app selector.

The [Flip prototype](../../../QA/BoardGames/Benchmark/Junqi/Flip.md)
reconstructs the remaining cards from public reveals, including units
that have left the board. Each simulated reveal requires an explicit
outcome drawn from that inventory. Only the opt-in QA driver selects
this search. See the [results by variant](../../../QA/BoardGames/Benchmark/Junqi/Ultimate.md).
