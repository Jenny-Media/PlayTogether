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
Once the action count reaches the number of intersections, the opponent
skips moves inside enclosed territory unless they capture. It passes after
a human pass and accepts the human's scoring proposal. Play out uncertain
groups before scoring. The opponent cannot adjudicate life and death.

Run the engine tests with `swift test --package-path Games/Board/Go` or the
app's `BoardGamesCI` scheme. Saved positions replay confirmed actions to
rebuild captures, proposals and superko history.
