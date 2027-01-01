"""Validate the *packaged* game sets. Works without Blender, Xcode or a GPU."""

import argparse
import colorsys
import hashlib
import json
import math
from pathlib import Path
import re
import statistics
import zipfile

from PIL import Image, ImageChops, ImageStat
from pxr import Usd, UsdGeom, UsdShade

import playing_sets as sets

ROOT = Path(__file__).resolve().parent
BOARD = ROOT.parents[1]
VISION = BOARD / "Vision"
CATALOG = BOARD / "Resources/Assets.xcassets"
CASES = {"junqi": "FieldBox", "xiangqi": "Vermilion", "star": "AgateStars",
         "gomoku": "MapleFive", "chess": "RegentChess", "go": "JuniperGo"}
CHESS = [side + kind for side in ("Light", "Dark") for kind in "KQRBNP"]
ART = {
    "junqi": ["AtelierConcealed", *(f"AtelierBlock{i}" for i in range(4))],
    "xiangqi": ["AtelierPearDisk"],
    "star": [f"AtelierMarble{i}" for i in range(6)],
    "gomoku": ["AtelierSlate", "AtelierShellStone"],
    "chess": ["Atelier" + name for name in CHESS],
    "go": ["GoSlate", "GoShell", "GoKaya"],
}
LOCK = ROOT / "approved.json"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def model(name):
    return VISION / f"{name}.usdz"


def image(name):
    return CATALOG / f"{name}.imageset" / f"{name}.png"


def inspect(name):
    path = model(name)
    with zipfile.ZipFile(path) as archive:
        require(archive.testzip() is None, f"{name}: damaged USDZ")
        with archive.open(f"textures/{name}.png") as data, Image.open(data) as atlas:
            require(atlas.size == (2048, 2048), f"{name}: unexpected atlas resolution")
            atlas.verify()
    stage = Usd.Stage.Open(str(path))
    parts = {}
    checked = set()
    for prim in stage.Traverse():
        if not prim.IsA(UsdGeom.Mesh):
            continue
        part = prim.GetParent().GetName()
        require(part not in parts, f"{name}: duplicate mesh for {part}")
        names = set()
        for node in Usd.PrimRange(prim):
            binding = node.GetRelationship("material:binding")
            if not binding:
                continue
            for target in binding.GetTargets():
                if target not in checked:
                    material = UsdShade.Material(stage.GetPrimAtPath(target))
                    require(material, f"{part}: missing material {target}")
                    shader = material.ComputeSurfaceSource()[0]
                    color = shader.GetInput("diffuseColor").GetConnectedSource() if shader else None
                    require(color, f"{part}: missing color texture on {target}")
                    texture = color[0].GetInput("file").Get()
                    require(texture and texture.resolvedPath.endswith(f"[textures/{name}.png]"),
                            f"{part}: wrong or unbound atlas on {target}")
                    checked.add(target)
                names.add(target.name)
        require(names, f"{name}/{part}: missing material")
        bounds = UsdGeom.Mesh(prim).GetExtentAttr().Get()
        parts[part] = names, bounds
    return parts


def check_models():
    home = {game: inspect(name) for game, name in CASES.items()}
    play = inspect("BoardAtelier")
    go = inspect("GoTable")
    require({"SquareBoard", "CrossBoard", "StarBoard"} <= play.keys(), "Missing board outline")
    require({"Goban", "GoSlateBowl", "GoShellBowl"} <= go.keys(), "Missing Go board or bowl")
    for game, parts in home.items():
        require({"Case", "Lid", "Set"} <= parts.keys(), f"{game}: incomplete display case")

    def match(game, part, finish, *, rack="Set", library=play):
        require(finish in home[game][rack][0], f"{game}: missing {finish} in case")
        require(finish in library[part][0], f"{game}: {part} must use {finish}")

    match("xiangqi", "PearDisk", "Pearwood")
    require(play["PearDisk"][0] == {"Pearwood"}, "Unexpected Xiangqi trim")
    match("chess", "ChessMedallion", "Boxwood")
    for piece in CHESS:
        if piece.startswith("Light"):
            match("chess", piece, "Boxwood")
        else:
            match("chess", piece, "Blackwood", rack="Upper")
    for piece, go_piece, finish in [("Slate", "GoSlate", "Obsidian"), ("ShellStone", "GoShell", "Shell")]:
        match("gomoku", piece, finish)
        match("go", go_piece, finish, library=go)
    for i in range(6):
        match("star", f"Marble{i}", f"Agate{i}")
        expected = sets.ENAMEL[i][0]
        require(play[f"Block{i}"][0] == {expected}, f"Army seat {i}: expected {expected} enamel")
        if i in sets.ARMY_TRAYS:
            match("junqi", f"Block{i}", expected)
    require(play["Concealed"][0] == {sets.NEUTRAL_BACK[0]}, "Concealed tile must be neutral")

    # Grid-relative dimensions. Lettering, hit targets and last-move dots
    # depend on these. Do not enforce case height on a playing Xiangqi disk.
    sizes = {"PearDisk": (0.87, 0.87, 0.203), "ChessMedallion": (0.87, 0.87, 0.202),
             "Slate": (0.93, 0.93, 0.382), "ShellStone": (0.93, 0.93, 0.382),
             "Concealed": (0.88, 0.80, 0.19)}
    for i in range(6):
        sizes[f"Block{i}"] = sizes["Concealed"]
        sizes[f"Marble{i}"] = (0.77, 0.77, 0.77)
    for part, target in sizes.items():
        low, high = play[part][1]
        require(all(math.isclose(a, b, abs_tol=0.002) for a, b in zip(high-low, target)),
                f"{part}: dimensions {high-low} differ from {target}")
        if not part.startswith("Marble"):
            require(abs(low[2]) < 0.001, f"{part}: no longer rests on the board")


def check_design():
    require(sets.case_labels() == ("車馬象士象士馬車砲卒卒將卒卒卒砲", "俥傌相仕相仕傌俥炮兵兵帥兵兵兵炮"),
            "Review the cannon, general and other Xiangqi lettering")
    require(sorted(sets.MARBLE_TRAYS) == list(range(6)), "Duplicate or missing marble tray")
    require(sets.ARMY_TRAYS == (0, 1), "Case must show two-player army seats")
    require(len(set(sets.AGATE)) == len({color for _, color in sets.ENAMEL}) == 6, "Duplicate seat finish")
    source = (VISION / "YashiCase.swift").read_text()
    require(f"let marbleTrays = {list(sets.MARBLE_TRAYS)}" in source, "Selector and case marble seats differ")
    for key, colors in [("tileColors", [color for _, color in sets.ENAMEL]), ("marbleColors", sets.AGATE)]:
        palette = ", ".join("0x" + value for value in colors)
        require(f"let {key} = [{palette}]" in source, f"Fallback {key} drifted from Blender")
    require("let coveredColor = 0x" + sets.NEUTRAL_BACK[1] in source, "Fallback back differs")


def luminance(rgb):
    def linear(byte):
        c = byte / 255
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b = map(linear, rgb)
    return 0.2126*r + 0.7152*g + 0.0722*b


def xiangqi_ink():
    source = (BOARD / "App/XiangqiBoard.swift").read_text()
    red = re.search(r"static let red = Color\(red:\s*([\d.]+),\s*green:\s*([\d.]+),\s*blue:\s*([\d.]+)\)", source)
    require(red, "Update contrast sampling for the Xiangqi lettering")
    return tuple(round(float(value) * 255) for value in red.groups())


def check_xiangqi_case():
    """Match each baked face in its real tray slot to the live board stamp."""
    with Image.open(image("XiangqiPair")) as pair:
        require(pair.size == (519, 343) and "A" in pair.getbands(), "Check Xiangqi shelf emblem")
    path = image("XiangqiInk")
    with Image.open(path) as sheet:
        require(sheet.size == (2048, 2048) and "A" in sheet.getbands(), "Missing Xiangqi alpha sheet")
        alpha = sheet.getchannel("A")
    source = (BOARD / "App/XiangqiBoard.swift").read_text()
    require(f'Array("{sets.XIANGQI_STAMPS}")' in source, "Board and case disagree on stamp order")
    stamps = {}
    for i, label in enumerate([*sets.XIANGQI_STAMPS, "楚河", "漢界"]):
        x, y = (i % 4) * 512, (i // 4) * 512
        # Compare the inner 68% only. The double ring is common to all faces.
        crop = alpha.crop((x + 82, y + 82, x + 430, y + 430))
        require(8 < ImageStat.Stat(crop).mean[0] < 100, f"Empty or filled stamp {label}")
        stamps[label] = crop
    require(len({im.tobytes() for im in stamps.values()}) == 16, "Duplicate Xiangqi stamp")

    case = model(CASES["xiangqi"])
    with zipfile.ZipFile(case) as archive, archive.open("textures/Vermilion.png") as f:
        atlas = Image.open(f).convert("RGB")
    stage = Usd.Stage.Open(str(case))
    mesh = UsdGeom.Mesh(stage.GetPrimAtPath("/root/Set/SetWoodwork"))
    indices = mesh.GetFaceVertexIndicesAttr().Get()
    points = mesh.GetPointsAttr().Get()
    uv = UsdGeom.PrimvarsAPI(mesh).GetPrimvar("st").ComputeFlattened()
    # Each cap is one circular polygon. Read each camp from its back rank toward the divider.
    caps = []
    start = 0
    for count in mesh.GetFaceVertexCountsAttr().Get():
        if count == 48:
            right, top, left, bottom = range(start, start + count, count // 4)
            x, y, _ = (points[indices[right]] + points[indices[left]]) * 0.5
            require(uv[right][0] > uv[left][0] and uv[top][1] > uv[bottom][1], "Reversed Xiangqi stamp")
            # The face radius is 46 mm on a 100 mm stamp chart.
            u = (uv[right][0] + uv[left][0]) * 0.5
            v = (uv[top][1] + uv[bottom][1]) * 0.5
            r = (uv[right][0] - u) * 34 / 46
            face = atlas.crop(((u-r)*atlas.width, (1-v-r)*atlas.height,
                               (u+r)*atlas.width, (1-v+r)*atlas.height))
            caps.append((y < 0, -round(abs(y), 4), x, face))
        start += count
    require(len(caps) == 32, "Expected 32 Xiangqi faces")
    labels = "".join(sets.case_labels())
    for i, (_, _, _, face) in enumerate(sorted(caps, key=lambda cap: cap[:3])):
        label = labels[i]
        expected = stamps[label].resize(face.size).point(lambda a: 255 if a >= 128 else 0)
        ink = face.getchannel("G").point(lambda g: 255 if g < 123 else 0)
        common = ImageStat.Stat(ImageChops.darker(ink, expected)).sum[0]
        total = ImageStat.Stat(ImageChops.lighter(ink, expected)).sum[0]
        require(common > 0.80 * total, f"Wrong Xiangqi stamp at slot {i}: expected {label}")
        red = ImageStat.Stat(face, expected).median[0] > 115
        require(red == (i >= 16), f"Wrong ink for {label} in slot {i}")


def check_face(name, pixels):
    w, h = pixels.size
    center = pixels.crop((w//4, h//4, 3*w//4, 3*h//4))
    # A subpixel edge sample at the pole of a lathed stone is harmless.
    # Bound the total missing coverage rather than a single pixel's alpha.
    missing = sum((255 - a) * n for a, n in enumerate(center.getchannel("A").histogram()))
    require(missing < 0.25 * 255, f"{name}: transparent hole in face")
    if name.startswith("AtelierBlock"):
        ink, minimum = 1, 4.5
    elif name.startswith("AtelierMarble"):
        ink, minimum = 1, 3.0
    elif name == "AtelierPearDisk":
        ink, minimum = luminance(xiangqi_ink()), 4.5
    else:
        return
    # Project thresholds on median baked color, before live highlights/shadows.
    light = statistics.median(luminance(color) for color in center.convert("RGB").get_flattened_data())
    contrast = (max(light, ink)+0.05) / (min(light, ink)+0.05)
    require(contrast >= minimum, f"{name}: {contrast:.2f} below {minimum} contrast")
    print(f"{name} contrast {contrast:.2f}")


def check_rendition(game, name, pixels):
    w, h = pixels.size
    require((w, h) == ((1536, 1536) if name == "GoKaya" else
                      (256, 230) if game == "junqi" else (256, 256)), f"{name}: unexpected framing")
    alpha = pixels.getchannel("A")
    coverage = ImageStat.Stat(alpha).mean[0] / 255
    lower, upper = (0.10, 0.35) if game == "chess" else (
        (0.95, 1.0) if game == "junqi" or name == "GoKaya" else (0.70, 0.82))
    require(lower <= coverage <= upper, f"{name}: invalid silhouette coverage {coverage:.2f}")
    if game == "chess":
        lightness = ImageStat.Stat(pixels.convert("L"), alpha).mean[0]
        require(lightness > 120 if "Light" in name else lightness < 95, f"{name}: chess side reversed")
        return

    check_face(name, pixels)
    center = pixels.crop((w//4, h//4, 3*w//4, 3*h//4))
    rgb = ImageStat.Stat(center).median[:3]
    if game in ("go", "gomoku") and name != "GoKaya":
        require(max(rgb) < 95 if "Slate" in name else min(rgb) > 165, f"{name}: stone color reversed")
    if game in ("junqi", "star"):
        if name == "AtelierConcealed":
            color = sets.NEUTRAL_BACK[1]
        else:
            seat = int(name[-1])
            color = sets.ENAMEL[seat][1] if game == "junqi" else sets.AGATE[seat]
        # Compare hue, allowing for the studio fill and highlights.
        hue, saturation, _ = colorsys.rgb_to_hsv(*rgb)
        expected = colorsys.rgb_to_hsv(*bytes.fromhex(color))[0]
        error = abs(hue - expected)
        require(saturation > 0.25 and min(error, 1-error) < 0.03, f"{name}: wrong seat color")


def check_images():
    seen = set()
    army_light = {}
    for game, names in ART.items():
        for name in names:
            path = image(name)
            catalog = json.loads((path.parent / "Contents.json").read_text())
            require([e.get("filename") for e in catalog["images"] if e.get("filename")] == [path.name],
                    f"{name}: unexpected catalog binding")
            with Image.open(path) as im:
                pixels = im.convert("RGBA")
                check_rendition(game, name, pixels)
                if game == "junqi":
                    w, h = pixels.size
                    center = pixels.crop((w//4, h//4, 3*w//4, 3*h//4))
                    army_light[name] = luminance(ImageStat.Stat(center).median[:3])
                digest = hashlib.sha256(pixels.tobytes()).digest()
                require(digest not in seen, f"{name}: duplicate artwork")
                seen.add(digest)
    # These two enamels have the same hue. Verify their relative brightness
    # so the neutral back cannot silently trade places with the green team.
    require(army_light["AtelierConcealed"] + 0.03 <= army_light["AtelierBlock2"],
            "Concealed tile must be darker than the green team")


def fingerprint():
    files = [ROOT / file for file in ("casework.py", "playing_sets.py", "go_table.py",
                                      "mobile_pieces.py", "pour-716.json")]
    files.append(ROOT / "xiangqi_ink.swift")
    for name in ("XiangqiInk", "XiangqiPair"):
        files += [image(name), image(name).parent / "Contents.json"]
    files += [model(name) for name in [*CASES.values(), "BoardAtelier", "GoTable"]]
    files += [image(name) for names in ART.values() for name in names]
    # Include new spatial rendering helpers automatically, even when a
    # material, mesh or lighting recipe moves to a different source file.
    files += sorted(VISION.rglob("*.swift"))
    files += sorted(VISION.glob("*.png"))
    files += [image(name).parent / "Contents.json" for names in ART.values() for name in names]
    files += [BOARD / "App" / f"{name}.swift" for name in (
        "BoardFinish", "ChessArtwork", "ChessBoard", "JunqiRailBoard", "JunqiSurface",
        "HomeIllustration", "XiangqiBoard", "GomokuBoard", "StarBoardView", "GoBoard")]
    files += list((ROOT / "References").glob("*.jpg"))
    return {str(p.relative_to(BOARD)): hashlib.sha256(p.read_bytes()).hexdigest() for p in files}


def check_references():
    names = ["teams", "spatial-teams"] + [f"{device}-{game}" for device in ("phone", "ipad", "home", "window", "vision") for game in CASES]
    missing = [f"{name}.jpg" for name in names if not (ROOT / "References" / f"{name}.jpg").is_file()]
    require(not missing, "Native references need review before recording: " + ", ".join(missing))
    for name in names:
        with Image.open(ROOT / "References" / f"{name}.jpg") as shot:
            require(max(shot.size) == 640 and min(shot.size) >= 390, f"{name}: check framing")
            require(ImageStat.Stat(shot.convert("L")).stddev[0] > 15, f"{name}: blank capture")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--record", action="store_true", help="Record reviewed inputs and exports")
    options = parser.parse_args()
    check_design()
    check_models()
    check_xiangqi_case()
    check_images()
    check_references()
    snapshot = fingerprint()
    if options.record:
        LOCK.write_text(json.dumps(snapshot, indent=2, sort_keys=True) + "\n")
    expected = json.loads(LOCK.read_text())
    changed = sorted(k for k in expected.keys() | snapshot.keys() if expected.get(k) != snapshot.get(k))
    require(not changed, "Artwork changed. Regenerate and review together before recording:\n" + "\n".join(changed))
    print("Checked six sets, eight models and 29 mobile images plus the Xiangqi stamps and emblem.")
