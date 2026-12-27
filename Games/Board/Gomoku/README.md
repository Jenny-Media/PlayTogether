# Gomoku

Two players take turns placing stones on the intersections of a 15 × 15 board.
Black opens anywhere, including the edges and corners. Each turn places one
stone on an empty intersection. Stones stay in place.

The first player with five or more consecutive stones horizontally, vertically
or diagonally wins. Longer lines count for either color. A full board without
a winning line is a draw. Either player can resign at any time during play.
The players swap colors for a rematch, so the other player opens.

## GomokuCore

Rows and columns run from 0 through 14. Seat 0 starts as black. The game records
the black seat, the ordered placements and any resignation. Decoding replays
the moves to reconstruct the board and reject illegal histories. Undo reverses
one placement or resignation. The caller decides when to offer undo.

All levels open in the center and take an immediate win. Easy builds its
own lines and blocks straight fours. Medium also blocks broken fours and looks for moves
that create or prevent two winning replies. On both levels Black spreads
play across the board when extending or blocking a line. Medium gives
defense extra weight for both colors. Hard looks for forcing fours
up to four attacking moves deep, with a budget of 14 search positions.
It compares replies to the eight leading candidates in quiet positions.
Expert searches up to seven attacks with a 48-position budget. It checks
the twelve leading candidates for forcing counterattacks, budgeting up to
24 positions and four opposing attacks per candidate.
Equal initial scores favor the center, then the first point in row order.

Run `swift test` from this directory to test the package.
