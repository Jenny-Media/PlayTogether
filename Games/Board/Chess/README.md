# 国际象棋 · Chess

ChessCore implements untimed, two-player chess. Seat 0 takes White in the
opening game. White moves first. Players switch colors each rematch.

## Rules

- Move one piece per turn. A move must leave your king out of check. The
  king moves one square in any direction. The queen slides along a file,
  rank or diagonal. The rook slides along a file or rank and the bishop along
  a diagonal. Intervening pieces stop these moves. A knight jumps two squares
  along one axis and one along the other.
- A pawn advances one empty square, or two from its initial rank if both
  squares are clear. It captures one square diagonally forward. Immediately
  after a two-square advance, an opposing pawn may capture it on the crossed
  square *en passant*. Both pawns vacate their original squares before the
  king safety check. Reaching the last rank requires an explicit choice of
  queen, rook, bishop or knight, including on a capture.
- To castle, move the king two squares toward the rook. The rook lands on the
  square the king crossed. Both pieces must still have their original rights,
  with no pieces between them. The king cannot start, cross or land in check.
  A rook may be under attack. For example, queenside castling requires b1
  empty, but b1 may be attacked. Moving a rook home does not restore its right.
- Checkmate wins. No legal move without check is stalemate and draws. A player
  may resign and the players may agree to a draw.
- This casual ruleset automatically draws on a third occurrence or after
  100 consecutive half-moves without a pawn move or capture. No separate
  claim is needed. Checkmate takes precedence. A repeated position must
  have the same pieces, side to move, castling rights and legal en passant
  options. A double advance that offers no legal capture leaves repetition
  unchanged.
- The insufficient material rule covers bare kings, one minor piece against
  a bare king and bishop-only material with all bishops on one square color.
  With two knights against a bare king play continues. Rare blocked positions
  beyond these cases can be drawn by agreement.

## Integration and verification

`ChessPoint` uses row 0 for rank 8, column 0 for file a. For example,
e2–e4 moves from (6, 4) to (4, 4). Rotation is local to each screen. Pick
from `legalMoves(from:)` to show all promotion choices for one destination.
The host checks the sender's seat and submits the corresponding side to
`play(_:by:)`, which rejects invalid moves without changing the game.

Saves contain White's seat, validated moves including promotions and optional
resignation or draw agreement. Decoding replays from the standard opening to
recover turn, castling rights, en passant, move counters, repetition history
and result. Replay at zero shows the opening. Replay at the final half-move
includes any resignation or agreement. Undo reverses one action, so an
agreement or resignation can be reversed separately from the preceding move.
Clock settings are absent because all games are untimed.

Easy looks one half-move ahead and discounts material exposed to immediate
capture, giving partial credit for defenders. When it starts a turn at least
four pawns ahead in material, Easy applies 15% of that risk penalty to give
the learner chances to recover. Medium searches three half-moves. At the
horizon it discounts a queen capture of a lesser piece by half a pawn if
the opponent can take the queen in reply.

Hard, Expert and Ultimate use the shared [tactical search](../../../Packages/BoardKit/Sources/BoardKit/TacticalSearch.swift)
with 1,100, 5,500 and 48,000 nodes respectively. It checks for an immediate
win, then screens candidate moves for a winning reply before searching
deeper. A reply that refuted one candidate is tried first against other
candidates where it is legal. If time or nodes run out, the search keeps
a verified defense when available. It may have to play an unchecked move
when the budget is too small to verify one. Low Power Mode and thermal
pressure reduce the limits. All levels use the same rules and game history.

Run `swift test` here. The move generation tests count legal continuations
through three half-moves in the opening (8,902), Kiwipete (97,862), a
rook endgame (2,812) and a promotion position (9,467). Further fixtures
cover move legality, pins, end conditions, save validation, resume, replay,
undo, a complete computer game and color swaps.
