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
defense extra weight for both colors and recognizes open-three pressure.
Through the fifth placement, Hard and Expert compare replies to eight
and twelve opening candidates respectively. After that they use the
same forcing-line search as Ultimate. Hard budgets 160 nodes as Black
and 320 as White. Expert uses 1,600 and 3,200. White has more work
to do to defend against Black's initiative. Ultimate keeps its full
90,000 and 240,000 node budgets. Thermal limits apply to all three searches.

Run `swift test` from this directory to test the package.
