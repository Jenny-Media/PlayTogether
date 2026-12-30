"""Designs shared by the display cases, playing models and overhead renders.

Keep this module importable without Blender. Indices are gameplay seats.
A case can rearrange pieces, but never reassign a player's seat.
"""

from pathlib import Path
import re

# Satin enamel, not the polished agate used for marbles. The last two
# variants keep the names in the spatial library, which supports six seats.
ENAMEL = (
    ("Vermilion", "a62b21"),
    ("Indigo", "1a4984"),
    ("Forest", "29604a"),
    ("Amber", "98400c"),
    ("Plum", "703985"),
    ("Peacock", "146573"),
)
ARMY_TRAYS = (0, 1)
NEUTRAL_BACK = ("Covered", "174533")
AGATE = ("c42234", "134fcd", "147453", "bd5a09", "933ac1", "087686")
XIANGQI_STAMPS = "帥仕相傌俥炮兵將士象馬車砲卒"
MARBLE_TRAYS = (4, 3, 1, 2, 0, 5)

# Radii and heights of a stone in units of its radius. Only the case
# centers a stone at its origin. A playable stone rests on z = 0.
GOMOKU = (
    (0.01, -0.395), (0.35, -0.39), (0.62, -0.35), (0.81, -0.285),
    (0.94, -0.177), (1, -0.04), (1, 0.05), (0.95, 0.17),
    (0.82, 0.29), (0.61, 0.374), (0.31, 0.414), (0.01, 0.427),
)
PEARWOOD = (
    (0, 0), (44, 0), (49, 4), (50, 10), (50, 54), (49, 59),
    (46, 62), (42, 62), (40, 59), (37, 58), (0.01, 58),
)


def stone_profile(radius, *, resting):
    base = GOMOKU[0][1] if resting else 0
    # On the small overhead artwork both polar rings must taper to the
    # axis. A hole even 1% of the radius wide lets a grid line show through.
    return [(0 if resting and r == 0.01 else r * radius, (z - base) * radius)
            for r, z in GOMOKU]


def disk_profile(radius, height):
    # Keep the same raised lip. A shallow disk keeps the next intersection
    # visible at a grazing angle and sits under the live SwiftUI lettering.
    return [(0 if r == 0.01 else r * radius / 50, z * height / 62) for r, z in PEARWOOD]


def case_labels():
    """Use the live game's canonical black/red glyphs when engraving the case."""
    source = Path(__file__).resolve().parents[2] / "App/XiangqiBoard.swift"
    switch = source.read_text().split("var glyph: String {", 1)[1].split("}", 1)[0]
    pairs = re.findall(r'case \.(\w+): side == \.red \? "(.)" : "(.)"', switch)
    rack = ("chariot horse elephant advisor elephant advisor horse chariot "
            "cannon soldier soldier general soldier soldier soldier cannon").split()
    if len(pairs) != 7 or {name for name, _, _ in pairs} != set(rack):
        raise ValueError("Cannot find all seven Xiangqi inscriptions in the app")
    letters = {name: (black, red) for name, red, black in pairs}
    return tuple("".join(letters[piece][side] for piece in rack) for side in (0, 1))
