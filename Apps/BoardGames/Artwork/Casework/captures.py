"""Prepare fixed camera crops for gallery.py from existing simulator captures.
This script never selects, launches or changes a simulator.
"""

import argparse
import json
from pathlib import Path
import subprocess
import tempfile

from PIL import Image

from verify import CASES, require

# Centers and widths measured on the portrait 18 Pro and 13-inch iPad
# fixtures. Use the same framing for a given game on each run.
FRAMING = {
    "junqi":   ((.496, 1.15), (.462, .92)),
    "xiangqi": ((.503, 1.04), (.430, .78)),
    "star":    ((.511, 1.08), (.440, .79)),
    "gomoku":  ((.480, .955), (.403, .70)),
    "chess":   ((.480, .955), (.403, .70)),
    "go":      ((.480, .955), (.403, .70)),
}


def attachments(folder):
    result = {}
    for test in json.loads((folder / "manifest.json").read_text()):
        for entry in test["attachments"]:
            key = entry["suggestedHumanReadableName"].split("_")[0]
            if key.startswith("playing-set-") or key == "go-tabletop":
                require(key not in result, f"Ambiguous capture {key}")
                result[key] = folder / entry["exportedFileName"]
    return result


def export(source, dest, size, x, y, span):
    with Image.open(source) as im:
        require(im.size == size, f"{source.name}: expected {size}, got {im.size}")
    w, h = size
    crop = round(w * span) if w <= h else round(w * min(span, .396))
    width = min(round(w * span), w)
    top, left = round(h * y - crop / 2), round(w * x - width / 2)
    require(0 <= top <= h-crop and 0 <= left <= w-width, f"Out of bounds: {source}")
    # sips applies -Z before -c when combined, so crop at native resolution first.
    with tempfile.TemporaryDirectory() as tmp:
        frame = Path(tmp) / "frame.png"
        subprocess.run(["sips", "-c", str(crop), str(width), "--cropOffset", str(top), str(left),
                        str(source), "--out", str(frame)], check=True, stdout=subprocess.DEVNULL)
        subprocess.run(["sips", "-Z", "640", "-s", "format", "jpeg", "-s", "formatOptions", "90",
                        str(frame), "--out", str(dest)], check=True, stdout=subprocess.DEVNULL)


def prepare(args):
    args.output.mkdir(parents=True, exist_ok=True)
    for i, (device, folder, size) in enumerate([("phone", args.phone, (1206, 2622)),
                                                ("ipad", args.ipad, (2064, 2752))]):
        files = attachments(folder)
        for game in CASES:
            key = "go-tabletop" if game == "go" else "playing-set-" + game
            export(files[key], args.output / f"{device}-{game}.jpg", size, .5, *FRAMING[game][i])
    export(attachments(args.teams or args.phone)["playing-set-junqi-teams"],
           args.output / "teams.jpg", (1080, 1080), .5, .5, 1)
    export(args.vision / "vision-junqiTeams.png", args.output / "spatial-teams.jpg",
           (3840, 2160), .5, .55, .60)
    for game in CASES:
        # Leave room for the controls below the longer boards.
        board_y = {"xiangqi": .63, "chess": .61, "star": .59, "junqi": .59}.get(game, .55)
        for prefix, x, y, span in [("home", .50, .48, .201), ("vision", .50, board_y, .62)]:
            source = args.vision / f"{prefix}-{game}.png"
            export(source, args.output / f"{prefix}-{game}.jpg", (3840, 2160), x, y, span)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("phone", "ipad", "vision", "output"):
        parser.add_argument("--" + name, required=True, type=Path)
    parser.add_argument("--teams", type=Path, help="Separate exported four-seat test attachment directory")
    prepare(parser.parse_args())
