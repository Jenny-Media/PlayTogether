# GoCore

The 9×9, 13×13 and 19×19 boards share one local engine. Black starts.
Connected stones share orthogonal liberties. Captures happen before the
suicide check. A placement may never recreate an earlier stone position.
Passes are exempt from this positional superko rule.

Two passes enter scoring. The player to move can toggle connected dead
groups, accept the proposed score or resume play. A change clears the
other player's approval. Resume restores the turn after the second pass,
keeping the original stones and the full repetition history.

Scoring awards one point per live stone and per empty intersection bordered
by only one color after removing marked groups. Neutral points and capture
counts add nothing. White receives 7.5 points. The same rule applies on all
three sizes. A rematch swaps the seats and preserves the size.

Easy favors captures and avoids unnecessary self-atari. Medium also
saves endangered chains and threatens adjacent groups. Hard applies
pressure to groups with two liberties and checks immediate recaptures.
Expert also rescues groups with two liberties when a move brings them to
four or more, favors open space and increases pressure on 9×9.
A per-turn chain index shares liberty counts between candidate moves.
The rules engine checks captures and validates the selected move against superko.
To account for White's komi, Black contests space earlier on 9×9.
On Easy, Black prefers supported fights on that board and White gives
no bonus for contact alone. Easy White also gives less weight to contact
on 13×13 during the first 56 actions. Captures keep their full value.
On larger boards Black adjusts the priority of connections and contact.
On 19×19, Medium restores its usual connection priority after 241 actions.
Legal moves and scoring rules are identical at every level.

To avoid repeated invasions, Easy through Expert restrict placements after
81 plays on 9×9, 169 on 13×13 and 361 on 19×19. A move must capture or
extend a friendly chain into neutral space with at least two liberties
after the move. After twice that many plays, only captures and passes
remain. Placements and passes count toward these limits. Scoring edits
and resuming play do not. These levels always reply to a pass with a pass.

Medium, Hard and Expert can use a confident recommendation from the
bundled network. If the top placement fails the same endgame checks,
the computer keeps its local choice. It still passes when the local
policy finds no eligible play. Human moves follow the usual Go rules.

Ultimate uses the [ten-block network](Weights.md) and a bounded tree search.
It reads ladders, considers the expected lead and ranks captures by ownership.
A proposed cleanup move is evaluated again before it can replace a preferred
move. The search has up to 64, 14 and 9 visits on 9×9, 13×13 and 19×19,
respectively. Low Power Mode and thermal pressure reduce these limits.

If a human passes, Ultimate passes back when ahead on the current board.
When behind, it may take a legal capture or close a liberty of an opposing
group it expects to capture. Play then returns to the human. It passes back
if no such move exists or the game reaches twice the board area in actions.
No computer level marks stones dead. Two consecutive passes still start
review and the computer accepts the human's proposal. Players can still
make any legal move, revise marks or resume play.

Run the engine tests with `swift test --package-path Games/Board/Go` or the
app's `BoardGamesCI` scheme. Saved positions replay confirmed actions to
rebuild captures, proposals and superko history.
