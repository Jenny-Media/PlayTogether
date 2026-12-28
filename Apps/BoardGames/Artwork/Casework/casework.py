"""Blender source for the six Vision Pro home cases. Distances below are mm
in a normalized 1 m-wide model. The live view supplies physical scale.
Run with Blender's bpy module from an empty working directory. See README.
"""

import argparse
import math
import random
import sys
import zipfile
from math import cos, pi, sin
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

parser = argparse.ArgumentParser()
titles = {
    "go": "围棋",
    "chess": "国际象棋",
    "gomoku": "五子棋",
    "xiangqi": "中国象棋",
    "star": "跳棋",
    "junqi": "军棋",
}
parser.add_argument("game", choices=list(titles) + ["pieces", "go-table"])
parser.add_argument("--art", type=Path, help="loft.png and lake.png for an optional Cycles comparison")
parser.add_argument("--width", type=int, default=2048)
parser.add_argument("--threads", type=int, default=8)
parser.add_argument("--render", choices=["pass", "study", "both"])
parser.add_argument("--mobile", action="store_true", help="Render the playing surface or transparent mobile pieces")
parser.add_argument("--save", action="store_true")
parser.add_argument("--size", type=int, default=2048)
parser.add_argument("--samples", type=int, default=13)
opt = parser.parse_args()
if opt.mobile and (opt.game not in ("go-table", "pieces") or opt.render):
    parser.error("--mobile requires go-table or pieces without --render")
if opt.game == "go-table" and opt.render and not opt.art:
    parser.error("Go comparison renders require an --art directory")
SINGLE_LID = opt.game != "chess"
tag = "GoTable" if opt.game == "go-table" else dict(
    pieces="BoardAtelier",
    go="JuniperGo",
    chess="RegentChess",
    gomoku="MapleFive",
    xiangqi="Vermilion",
    star="AgateStars",
    junqi="FieldBox",
)[opt.game]
out = Path.cwd()
D = 590.0
H = 164.0
ANGLE = -1.78
PIVOT = Vector((0, D / 2000, H / 1000))
rng = random.Random(294)
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.cycles.use_denoising = True
sc.cycles.max_bounces = 5
sc.cycles.diffuse_bounces = 3
sc.cycles.glossy_bounces = 2
sc.cycles.sample_clamp_indirect = 3.0
sc.cycles.use_adaptive_sampling = True
sc.cycles.adaptive_threshold = 0.035
sc.cycles.adaptive_min_samples = 4
sc.render.threads_mode = "FIXED"
sc.render.threads = opt.threads
sc.render.resolution_percentage = 100
sc.render.image_settings.file_format = "PNG"
sc.render.image_settings.color_mode = "RGB"
sc.view_settings.view_transform = "AgX"
sc.view_settings.look = "AgX - Medium High Contrast"
sc.world = bpy.data.worlds.new("Sky fill")
sc.world.use_nodes = True
sky = sc.world.node_tree.nodes.get("Background")
sky.inputs[0].default_value = (0.83, 0.9, 1, 1)
sky.inputs[1].default_value = 0.32


def tint(web):
    def lin(i):
        f = i / 255
        return ((f + 0.055) / 1.055) ** 2.4 if f > 0.04045 else f / 12.92

    return tuple(lin(int(web[i : i + 2], 16)) for i in [0, 2, 4]) + (1,)


finishes = {}


def surface(name, value, rough, metal=0, grain=None, coat=0.12):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    ns = mat.node_tree.nodes
    link = mat.node_tree.links.new
    p = ns.get("Principled BSDF")
    p.inputs["Base Color"].default_value = tint(value)
    p.inputs["Roughness"].default_value = rough
    p.inputs["Metallic"].default_value = metal
    p.inputs["Coat Weight"].default_value = coat
    p.inputs["Coat Roughness"].default_value = rough * 0.92
    if grain:
        # Three dimensional grain follows the turned profile, including the lip.
        pattern, low, high = grain
        geo = ns.new("ShaderNodeTexCoord")
        vec = ns.new("ShaderNodeVectorMath")
        vec.operation = "MULTIPLY"
        link(geo.outputs["Object"], vec.inputs[0])
        silk = pattern == "felt"
        vec.inputs[1].default_value = (375, 375, 410) if silk else (3.4, 8, 38)
        noise = ns.new("ShaderNodeTexNoise")
        link(vec.outputs[0], noise.inputs[0])
        for k, v in [
            ("Scale", 1.85 if silk else 3.75),
            ("Detail", 3 if silk else 6),
            ("Roughness", 0.64),
            ("Distortion", 0.12 if silk else 0.38),
        ]:
            noise.inputs[k].default_value = v
        ramp = ns.new("ShaderNodeValToRGB")
        link(noise.outputs[0], ramp.inputs[0])
        cr = ramp.color_ramp
        cr.elements[0].position = 0.27
        cr.elements[0].color = tint(low)
        cr.elements[1].position = 0.73
        cr.elements[1].color = tint(high)
        cr.elements.new(0.5).color = tint(value)
        link(ramp.outputs[0], p.inputs["Base Color"])
        bump = ns.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = 0.28
        bump.inputs["Distance"].default_value = 0.0006
        link(noise.outputs[0], bump.inputs["Height"])
        link(bump.outputs[0], p.inputs["Normal"])
        if silk:
            p.inputs["Sheen Weight"].default_value = 0.05
            p.inputs["Specular IOR Level"].default_value = 0.12
    finishes[name] = (mat, rough, metal, coat)
    return mat


walnut = surface("OilWalnut", "703920", 0.345, grain=("wood", "471e0c", "975832"))
wood = walnut if SINGLE_LID else surface("Macassar", "321f19", 0.3, grain=("wood", "100d0c", "533526"))
lip = surface(
    "Moulding",
    "774428" if SINGLE_LID else "64422a",
    0.32,
    grain=("wood", "341a10", "985a39" if SINGLE_LID else "855935"),
)
lining = surface(
    "Velvet",
    "492619" if SINGLE_LID else "402323",
    0.92,
    grain=("felt", "160b08", "5f3528" if SINGLE_LID else "563429"),
    coat=0,
)
tray = surface("Suede", "321911", 0.95, grain=("felt", "180c07", "532e21"), coat=0)
gold = surface("Brass", "e4aa52", 0.26, 0.69, coat=0.22)
shine = surface("Highlight", "ffda81", 0.2, 0.63)
bronze = surface("Antique", "80501d", 0.36, 0.52)
recess = surface("Seam", "21100c", 0.56)
ebony = surface("Obsidian", "151518", 0.32, coat=0.24)
milk = surface("Shell", "f5ebdb", 0.255, coat=0.18)
dark = surface("Blackwood", "302728", 0.27, grain=("wood", "1c1515", "49403b"), coat=0.16)
silk = surface("Boxwood", "eed1a2", 0.26, grain=("wood", "c99764", "fff1ce"), coat=0.12)

# Satin grain and cool shell in a deep warm lining.
bowls = surface("Turned walnut", "6b3720", 0.38, grain=("wood", "381909", "a66743"), coat=0.16)
obs = ebony.node_tree.nodes.get("Principled BSDF")
obs.inputs["Specular IOR Level"].default_value = 0.32
obs.inputs["Coat Weight"].default_value = 0.065
obs.inputs["Roughness"].default_value = 0.325
obs.inputs["Coat Roughness"].default_value = 0.29
white = milk.node_tree.nodes.get("Principled BSDF")
white.inputs["Roughness"].default_value = 0.225
white.inputs["Coat Weight"].default_value = 0.10
white.inputs["Specular IOR Level"].default_value = 0.44
for m in [lining, tray]:
    ns = m.node_tree.nodes
    link = m.node_tree.links.new
    p = ns.get("Principled BSDF")
    p.inputs["Sheen Weight"].default_value = 0.115
    p.inputs["Sheen Roughness"].default_value = 0.62
    p.inputs["Sheen Tint"].default_value = tint("a46e58")


# Woven diamond pattern in the recessed lining
def brocade(fabric):
    ns = fabric.node_tree.nodes
    link = fabric.node_tree.links.new
    p = ns.get("Principled BSDF")
    pos = ns.new("ShaderNodeTexCoord").outputs["Object"]
    waves = []
    for dir in [-1, 1]:
        dot = ns.new("ShaderNodeVectorMath")
        dot.operation = "DOT_PRODUCT"
        dot.inputs[1].default_value = (294, dir * 242, 0)
        link(pos, dot.inputs[0])
        wave = ns.new("ShaderNodeMath")
        wave.operation = "SINE"
        link(dot.outputs[1], wave.inputs[0])
        waves.append(wave.outputs[0])
    prod = ns.new("ShaderNodeMath")
    prod.operation = "MULTIPLY"
    link(waves[0], prod.inputs[0])
    link(waves[1], prod.inputs[1])
    gain = ns.new("ShaderNodeMapRange")
    for i, v in enumerate([-1, 1, 0.88, 1.12]):
        gain.inputs[i + 1].default_value = v
    link(prod.outputs[0], gain.inputs[0])
    ramp = ns.get("Color Ramp") or next(k for k in ns if k.type == "VALTORGB")
    blend = ns.new("ShaderNodeVectorMath")
    blend.operation = "SCALE"
    link(ramp.outputs[0], blend.inputs[0])
    link(gain.outputs[0], blend.inputs[3])
    link(blend.outputs[0], p.inputs["Base Color"])


brocade(lining)
white.inputs["Base Color"].default_value = tint("ede3d5")
# Fine, nearly parallel shell bands with a different orientation per rigid body.
ns = milk.node_tree.nodes
link = milk.node_tree.links.new
grain = ns.new("ShaderNodeTexWave")
grain.bands_direction = "X"
grain.inputs["Scale"].default_value = 185
grain.inputs["Distortion"].default_value = 1.5
link(ns.new("ShaderNodeTexCoord").outputs["Object"], grain.inputs[0])
variation = ns.new("ShaderNodeValToRGB")
variation.color_ramp.elements[0].color = tint("ebdfcf")
variation.color_ramp.elements[1].color = tint("f1e8de")
link(grain.outputs[0], variation.inputs[0])
link(variation.outputs[0], white.inputs["Base Color"])

charts = []
objects = []
parts = ["Case", "Lid", "Set"] + ([] if SINGLE_LID else ["Upper"])


def cumulative(a):
    offsets = [0.0]
    for x, y in zip(a, a[1:]):
        offsets.append(offsets[-1] + (y - x).length)
    return offsets


def sweep(part, name, mat, loops, density=1, wrap=True, flip=False):
    n = len(loops[0])
    m = len(loops)
    v = [Vector(q) for row in loops for q in row]
    indices = []
    uv = []
    middle = max(loops, key=lambda row: sum((Vector(b) - Vector(a)).length for a, b in zip(row, row[1:])))
    U = cumulative([Vector(x) for x in middle + ([middle[0]] if wrap else [])])
    V = [0.0]
    for r in range(1, m):
        V.append(V[-1] + max(0.07, max((v[r * n + i] - v[(r - 1) * n + i]).length for i in range(n))))
    for r in range(m - 1):
        for i in range(n if wrap else n - 1):
            j = (i + 1) % n
            coords = [(U[i], V[r]), (U[i + 1], V[r]), (U[i + 1], V[r + 1]), (U[i], V[r + 1])]
            face = [r * n + i, r * n + j, (r + 1) * n + j, (r + 1) * n + i]
            if flip:
                coords.reverse()
                face.reverse()
            indices.append(face)
            uv.extend(coords)
    mesh = bpy.data.meshes.new(name)
    if part == "Lid":
        v = [Vector((p.x, -p.y - D / 2, 130 - p.z)) for p in v]
    mesh.from_pydata([p * 0.001 for p in v], [], indices)
    mesh.update()
    mesh.materials.append(mat)
    ob = bpy.data.objects.new(name, mesh)
    sc.collection.objects.link(ob)
    if part == "Lid":
        ob.location = PIVOT
        ob.rotation_euler.x = ANGLE
    ob["assembly"] = part
    mesh.polygons.foreach_set("use_smooth", [True] * len(indices))
    objects.append(ob)
    charts.append((ob, U[-1], V[-1], density, uv))
    return ob


def layout():
    # Ordered shelf packing keeps curved profiles in a single continuous strip.
    def fit(scale):
        shelves = []
        loc = []
        for ob, u, v, den, coords in charts:
            w, h = [min(0.985, max(0.0035, z * den * scale)) for z in (u, v)]
            loc.append((ob, min(w, h), max(w, h), w < h, u, v, coords))
        y = 0
        rows = []
        g = 3 / opt.size
        for ob, h, w, rot, u, v, coords in sorted(loc, key=lambda i: -i[1]):
            chosen = next((s for s in shelves if s[0] + w + 2 * g < 1 and s[2] >= h), None)
            if chosen is None:
                chosen = [0, y, h]
                shelves.append(chosen)
                y += h + 2 * g
            rows.append((ob, chosen[0] + g, chosen[1] + g, w, h, rot, u, v, coords))
            chosen[0] += w + 2 * g
        return y, rows

    a, b = 0.00001, 0.001
    for _ in range(15):
        mid = (a + b) / 2
        if fit(mid)[0] < 1:
            a = mid
        else:
            b = mid
    for ob, x, y, w, h, rot, u, v, coords in fit(a)[1]:
        attr = ob.data.uv_layers.new(name="st")
        values = []
        for i, j in coords:
            s, t = i / u, j / v
            if rot:
                s, t = 1 - t, s
            values.extend([x + w * s, y + h * t])
        attr.data.foreach_set("uv", values)
    print("Charts", len(charts), "density", a * opt.size, flush=True)


def rim(w, d, r, z, k=7):
    row = []
    r = min(r, w / 2 - 0.001, d / 2 - 0.001)
    for j, (sx, sy) in enumerate([(1, 1), (-1, 1), (-1, -1), (1, -1)]):
        for i in range(k + 1):
            t = pi * 0.5 * (j + i / k)
            row.append((sx * (w / 2 - r) + r * cos(t), sy * (d / 2 - r) + r * sin(t), z))
    return row


def molding(part, mat, profile, baseR=44, density=1):
    return sweep(
        part,
        "Bentwood",
        mat,
        [rim(1000 - 2 * a, D - 2 * a, max(6, baseR - a * 0.65), z) for a, z in profile],
        density,
    )


def box(part, mat, center, size, rad, density=0.67, rot=None):
    w, d, h = size
    tr = rot or Matrix.Identity(3)
    b = min(rad, h * 0.45, w * 0.21, d * 0.21)
    seq = [
        (b, 0),
        (0.38 * b, 0.09 * b),
        (0.08 * b, 0.44 * b),
        (0, b),
        (0, h - b),
        (0.08 * b, h - 0.44 * b),
        (0.38 * b, h - 0.09 * b),
        (b, h),
    ]
    rows = [
        [tr @ Vector(p) + Vector(center) for p in rim(w - 2 * i, d - 2 * i, max(rad - i, 0.12), z - h / 2, 4)]
        for i, z in seq
    ]
    sweep(part, "Edging", mat, rows, density)
    for j in [0, -1]:
        row = rows[j]
        if j == 0:
            row = list(reversed(row))
        if part == "Lid":
            row = [Vector((p.x, -p.y - D / 2, 130 - p.z)) for p in row]
        mesh = bpy.data.meshes.new("Endgrain")
        mesh.from_pydata([p * 0.001 for p in row], [], [list(range(len(row)))])
        mesh.materials.append(mat)
        ob = bpy.data.objects.new("Endgrain", mesh)
        sc.collection.objects.link(ob)
        if part == "Lid":
            ob.location = PIVOT
            ob.rotation_euler.x = ANGLE
        ob["assembly"] = part
        objects.append(ob)
        uv = [(x + w / 2, y + d / 2) for x, y, z in rim(w - 2 * b, d - 2 * b, max(rad - b, 0.12), 0, 4)]
        if j == 0:
            uv.reverse()
        charts.append((ob, w, d, density, uv))


def turn(part, mat, c, profile, n=40, rot=None, density=1, oval=1):
    tr = rot or Matrix.Identity(3)
    row = [Vector((cos(i * 2 * pi / n), sin(i * 2 * pi / n) * oval, 0)) for i in range(n)]
    loops = [[Vector(c) + tr @ (p * max(0.02, r) + Vector((0, 0, z))) for p in row] for r, z in profile]
    return sweep(part, "Lathe", mat, loops, density)


def cord(part, mat, path, r, axis=(0, 1, 0), width=8):
    rings = []
    pts = [Vector(p) for p in path]
    for i, p in enumerate(pts):
        t = (pts[min(len(pts) - 1, i + 1)] - pts[max(0, i - 1)]).normalized()
        b = t.cross(Vector(axis)).normalized()
        a = b.cross(t)
        rings.append(
            [p + r * (a * cos(2 * pi * j / width) + b * sin(2 * pi * j / width)) for j in range(width)]
        )
    sweep(part, "Filigree", mat, rings, 0.75)


def spin(t, ax="X"):
    return Matrix.Rotation(t, 3, ax)


def dot(part, mat, c, r, depth=0.5, rot=None):
    return turn(
        part,
        mat,
        c,
        [(cos(i * pi / 10) * r, r * depth * sin(i * pi / 10)) for i in range(-5, 6)],
        20,
        rot,
        0.64,
    )


def hardware():
    # Paired rolled brass hinges with two slim bands around each knuckle.
    for sign in (-1, 1):
        x = sign * 368
        for part, y, z in [("Case", 268, H), ("Lid", -268, 130)]:
            box(part, gold, (x, y, z - 2), (87, 42, 7), 6)
            for side in (-1, 1):
                dot(part, shine, (x + side * 29, y, z + 1), 3.7)
        for a, w in [(-46, 22), (-23, 46), (24, 22)]:
            turn(
                "Case",
                gold,
                (x + a, 292, H),
                [(0, 0), (9, 0), (11, 2), (11, w - 2), (9, w), (0, w)],
                24,
                spin(pi / 2, "Y"),
            )
        for shift in [-46, -23, 23, 46]:
            turn(
                "Case",
                shine,
                (x + shift, 292, H),
                [(10, -0.6), (11.5, -0.3), (11.5, 0.3), (10, 0.6)],
                24,
                spin(pi / 2, "Y"),
            )
    # A ruyi outline, double return scrolls and shallow escutcheon.
    front = spin(pi / 2)

    def cloud(s, offset, r, material):
        points = [
            (0, 106),
            (7, 107),
            (17, 105),
            (24, 101),
            (26, 94),
            (34, 96),
            (43, 96),
            (52, 93),
            (60, 87),
            (63, 79),
            (61, 73),
            (55, 67),
            (45, 65),
            (35, 66),
            (30, 72),
            (31, 78),
            (37, 81),
            (43, 80),
            (44, 77),
        ]
        cord("Case", material, [(s * x, -D / 2 - offset, z) for x, z in points], r)

    if not SINGLE_LID:
        for k in [-1, 1]:
            x = k * 242
            box("Lid", gold, (x, D / 2 - 12, 111), (83, 31, 40), 6)
            box("Case", bronze, (x, -D / 2 - 1, 81), (81, 8, 39), 7)
            box("Case", gold, (x, -D / 2 - 5, 82), (76, 6, 35), 6)
            for s in [-1, 1]:
                dot("Lid", shine, (x + s * 29, D / 2 - 13, 131), 3)
                dot("Case", bronze, (x + s * 27, -D / 2 - 9, 81), 3, 0.46, front)
            box("Case", bronze, (x, -D / 2 - 10, 82), (29, 5, 22), 3)
            box("Case", shine, (x, -D / 2 - 13, 81), (25, 4, 18), 3)
        return
    for s in (-1, 1):
        cloud(s, 4, 8.0, bronze)
        cloud(s, 9, 5.7, gold)
        cloud(s, 14, 1.15, shine)
        dot("Case", gold, (s * 43, -D / 2 - 5, 80), 20, 0.27, front)
        dot("Case", bronze, (s * 43, -D / 2 - 13, 79), 3, 0.38, front)
    turn("Case", bronze, (0, -D / 2, 81), [(0, 0), (28, 0), (31, 3), (31, 8), (29, 10), (0, 10)], 48, front)
    turn(
        "Case",
        gold,
        (0, -D / 2 - 10, 81),
        [(0, 0), (29, 0), (29, 2), (26, 5), (21, 6), (19, 3), (0, 3)],
        48,
        front,
    )
    dot("Case", shine, (0, -D / 2 - 14, 82), 17, 0.37, front)
    dot("Case", recess, (0, -D / 2 - 20, 84), 6, 0.19, front)
    box("Case", recess, (0, -D / 2 - 20, 78), (6, 2, 11), 1)
    box("Lid", gold, (0, D / 2 - 13, 104), (153, 33, 53), 6)
    for s in (-1, 1):
        dot("Lid", shine, (s * 60, D / 2 - 15, 131), 4)
        dot("Lid", bronze, (s * 58, D / 2 + 4, 105), 4, 0.4, front)


def frame():
    # Rounded mitred rim profiles. Real shallow chamfers catch the key light.
    for part, h in [("Case", H), ("Lid", 130)]:
        molding(
            part,
            wood,
            [
                (39, 0),
                (22, 0),
                (12, 1),
                (6, 4),
                (2, 9),
                (0, 18),
                (0, h - 20),
                (1, h - 12),
                (4, h - 6),
                (10, h - 2),
                (16, h),
                (34, h),
                (39, h - 1),
                (43, h - 4),
                (45, h - 9),
                (45, 10),
                (39, 0),
            ],
        )
        molding(part, lip, [(1, h - 27), (-0.2, h - 24), (-0.3, h - 22), (1, h - 19)], density=0.7)
        molding(part, gold, [(17, h - 0.12), (18, h + 0.55), (20, h + 0.55), (21, h - 0.12)], density=0.6)
        molding(part, bronze, [(31, h - 0.15), (32, h + 0.4), (34, h + 0.35), (35, h - 0.4)], density=0.55)
        box(part, wood, (0, 0, 12), (947, D - 47, 23), 24, 0.23)
    molding(
        "Case", tray, [(52, 20), (45, 21), (44, 127), (45, 135), (49, 139), (51, 138), (52, 134), (52, 20)]
    )
    box("Case", tray, (0, 0, 34), (918, 506, 27), 24, 0.84)
    # Inset velvet panel, stepped frame and sewn welt.
    molding("Lid", lip, [(45, 9), (42, 32), (43, 40), (46, 44), (51, 45), (56, 43), (58, 39), (58, 10)])
    molding("Lid", gold, [(54, 42), (55, 45), (57, 45), (58, 39)], density=0.58)
    box("Lid", lining, (0, 0, 26), (897, 488, 24), 21, 1.29)
    molding("Lid", lining, [(56, 32), (57, 37), (61, 41), (64, 40), (66, 38), (68, 36)], density=0.76)
    if not SINGLE_LID:
        # Gold fillets, mirrored acanthus scrollwork on the ebonized front.
        for z in [31, 131]:
            box("Case", gold, (0, -295, z), (903, 4, 5), 2, 0.62)
        for side in [-1, 1]:
            box("Case", gold, (side * 450, -295, 81), (5, 4, 101), 2, 0.62)
            for vert in [-1, 1]:
                pts = [
                    (0, 0),
                    (12, 6),
                    (24, 7),
                    (39, 2),
                    (47, -6),
                    (50, -16),
                    (47, -24),
                    (39, -28),
                    (33, -23),
                    (36, -18),
                ]
                cord("Case", gold, [(side * (376 + x), -299, 81 + vert * (8 - z)) for x, z in pts], 4)
                for x, z, r in [(378, 13, 5), (368, 22, 3), (357, 27, 2)]:
                    dot("Case", shine, (side * x, -298, 81 + vert * z), r, 0.48, spin(pi / 2))
            box("Case", gold, (side * 392, -298, 81), (65, 3, 2), 1)
    hardware()
    if not SINGLE_LID:
        for edge in (-1, 1):
            box("Case", shine, (edge * 145, -299, 81), (50, 1.6, 1.6), 0.6)
            dot("Case", gold, (edge * 107, -299, 81), 4, 0.43, spin(pi / 2))


def go_set(separate=False):
    import json

    from mathutils import Quaternion

    data = json.loads((Path(__file__).parent / "pour-716.json").read_text())
    for sign in (-1, 1):
        part = ("GoSlateBowl" if sign < 0 else "GoShellBowl") if separate else "Set"
        x = sign * 222
        # Turned walnut bowls with a slim foot and an unslipped lip.
        profile = [
            (0, 48),
            (99, 48),
            (103, 47.6),
            (112, 47.6),
            (117, 49),
            (120, 52),
            (120, 56),
            (114, 60),
            (116, 62),
            (133, 67),
            (150, 74),
            (167, 84),
            (179, 94),
            (190, 106),
            (196, 116),
            (201, 128),
            (204, 141),
            (205.5, 155),
            (205, 169),
            (201, 183),
            (196, 196),
            (190, 207),
            (184, 215),
            (181, 218),
            (177, 220),
            (172, 220),
            (168, 218),
            (166, 215),
        ] + [tuple(q) for q in data["bowl"]]
        turn(part, bowls, (x, 0, 0), profile, 96)
        for r, z in [(195.3, 197.2), (193.5, 200.4), (121, 54)]:
            turn(
                part,
                lip,
                (x, 0, 0),
                [(r - 0.9, z - 1), (r + 0.6, z - 0.3), (r + 0.6, z + 0.25), (r - 0.9, z + 1)],
                80,
            )
    # Every placement is from the settled rigid-body simulation. Coarsen
    # only the stones away from the opening, keeping all 361 silhouettes.
    for sign, mat in [(-1, ebony), (1, milk)]:
        profile = [
            (0.015, -11.8),
            (4, -11.65),
            (9, -10.9),
            (13, -9.85),
            (16, -8.8),
            (19.4, -7.3),
            (21.5, -6.1),
            (23.25, -4.8),
            (24.3, -3.3),
            (24.86, -1.48),
            (25, 0),
            (24.86, 1.48),
            (24.3, 3.3),
            (23.25, 4.8),
            (21.5, 6.1),
            (19.4, 7.3),
            (16, 8.8),
            (13, 9.85),
            (9, 10.9),
            (4, 11.65),
            (0.015, 11.8),
        ]
        part = ("GoSlateBowl" if sign < 0 else "GoShellBowl") if separate else "Set"
        if separate:
            # Use the complete biconvex profile for the playing pieces.
            turn("GoSlate" if sign < 0 else "GoShell", mat, (0, 0, 11.8), profile, 48, density=2)
        placed = [row for row in data["poses"] if row[0] == sign]
        assert len(placed) == (181 if sign < 0 else 180)
        for _, pos, q in placed:
            exposed = pos[2] > 169
            visibleProfile = profile[::2] if exposed else [profile[i] for i in (0, 5, 10, 15, 20)]
            turn(
                part,
                mat,
                pos,
                visibleProfile,
                18 if exposed else 10,
                Quaternion(q).to_matrix(),
                1.0 if exposed else 0.25,
            )


leather = surface("Oxblood suede", "512624", 0.87, grain=("felt", "2b1715", "804439"), coat=0.012)
inside = surface("Pocket velvet", "2d1614", 0.95, grain=("felt", "1a0c09", "452319"), coat=0)
foot = surface("Baize", "352320", 0.94, grain=("felt", "201714", "48332b"), coat=0)
dark.node_tree.nodes.get("Principled BSDF").inputs["Roughness"].default_value = 0.32


def carve(kind, mat, reverse, tilt):
    c = Vector((0, 0, 0))
    tr = spin(-pi / 2 + tilt) @ spin(pi if reverse else 0, "Z")

    def pt(a, b, z):
        return c + tr @ Vector((a, b, z))

    def spindle(profile, finish=mat, n=28, density=1.15):
        turn("Set", finish, c, profile, n, tr, density)

    def ball(v, r, stretch, finish=mat, angle=0):
        turn(
            "Set",
            finish,
            pt(*v),
            [(r * cos(j * pi / 16), stretch * sin(j * pi / 16)) for j in range(-8, 9, 2)],
            16,
            tr @ spin(angle, "Y"),
            0.88,
        )

    def stroke(path, r, finish=mat):
        cord("Set", finish, [pt(*q) for q in path], r, (0, 0, 1))

    spindle([(0, -2.5), (59, -2.5), (61, -1), (61, 1), (0, 1)], foot, 48)
    spindle(
        [
            (0, 0),
            (58, 0),
            (65, 2),
            (70, 6),
            (72, 11),
            (72, 17),
            (70, 22),
            (65, 27),
            (57, 32),
            (54, 35),
            (53, 40),
            (57, 43),
            (60, 47),
            (60, 52),
            (58, 56),
            (52, 59),
            (47, 60),
            (44, 62),
            (44, 67),
            (47, 69),
            (47, 73),
            (44, 75),
            (0, 75),
        ]
    )
    spindle([(69, 5), (71, 6), (72, 8), (72, 10), (71, 11)], gold, density=0.65)
    spindle([(55, 34), (56, 36), (56, 39), (54, 40)], bronze, density=0.55)
    spindle([(45, 62), (46, 64), (46, 66), (44, 67)], gold, density=0.57)

    if kind == "P":
        spindle(
            [
                (0, 74),
                (46, 74),
                (43, 80),
                (32, 96),
                (26, 111),
                (23, 133),
                (23, 144),
                (28, 149),
                (41, 155),
                (45, 160),
                (44, 165),
                (32, 168),
                (0, 168),
            ]
        )
        spindle([(42, 157), (46, 159), (46, 162), (45, 163)], bronze)
        ball((0, 0, 201), 46, 46)
        return
    if kind == "R":
        spindle(
            [
                (0, 74),
                (47, 74),
                (47, 81),
                (42, 88),
                (39, 116),
                (37, 160),
                (39, 191),
                (44, 198),
                (50, 203),
                (52, 208),
                (52, 215),
                (55, 220),
                (57, 222),
                (57, 232),
                (38, 232),
                (37, 225),
                (0, 225),
            ]
        )
        spindle([(51, 208), (53, 209), (53, 212), (51, 214)], gold)
        spindle([(0, 225), (36, 225), (36, 226), (0, 226)], bronze)
        # Six individually carved merlons.
        for i in range(6):
            r = 2 * pi * i / 6
            box("Set", mat, pt(46 * cos(r), 46 * sin(r), 245), (20, 29, 30), 2, 0.6, tr @ spin(r, "Z"))
        return
    if kind == "B":
        spindle(
            [
                (0, 73),
                (46, 73),
                (44, 83),
                (37, 95),
                (29, 121),
                (25, 155),
                (23, 184),
                (24, 206),
                (30, 220),
                (42, 224),
                (47, 229),
                (49, 234),
                (46, 240),
                (39, 242),
                (31, 245),
                (28, 251),
                (34, 257),
                (40, 267),
                (45, 280),
                (44, 291),
                (39, 302),
                (30, 314),
                (18, 327),
                (8, 341),
                (0, 341),
            ]
        )
        spindle([(42, 224), (47, 226), (47, 228), (45, 230)], gold)
        ball((0, 0, 343), 13, 14)
        # Recessed diagonal mitre detail.
        for side in [-1, 1]:
            stroke(
                [
                    (-30, side * 11, 316),
                    (-24, side * 15, 315),
                    (-16, side * 25, 310),
                    (-6, side * 35, 305),
                    (4, side * 41, 298),
                    (11, side * 42, 291),
                    (18, side * 41, 286),
                ],
                3.6,
                recess,
            )
        return
    if kind == "Q":
        spindle(
            [
                (0, 73),
                (46, 73),
                (46, 76),
                (43, 81),
                (37, 91),
                (32, 106),
                (27, 125),
                (23, 151),
                (21, 173),
                (21, 193),
                (22, 208),
                (26, 219),
                (33, 226),
                (43, 230),
                (48, 234),
                (49, 239),
                (47, 243),
                (43, 246),
                (35, 246),
                (34, 249),
                (35, 253),
                (38, 255),
                (38, 260),
                (34, 264),
                (24, 267),
                (22, 277),
                (25, 291),
                (34, 304),
                (42, 312),
                (45, 318),
                (45, 328),
                (0, 328),
            ]
        )
        spindle([(34, 248), (36, 249), (36, 252), (34, 253)], gold)
        spindle([(42, 312), (45, 314), (46, 319), (44, 320)], gold)
        ball((0, 0, 324), 35, 32)
        ball((0, 0, 359), 12, 14, gold)
        for i in range(9):
            a = i * 2 * pi / 9
            r = spin(a, "Z") @ spin(0.34, "Y")
            turn(
                "Set",
                mat,
                pt(37 * cos(a), 37 * sin(a), 317),
                [(9, 0), (9, 10), (6, 24), (3, 32), (0, 33)],
                16,
                tr @ r,
            )
            ball((48 * cos(a), 48 * sin(a), 346), 5, 6, gold)
        return
    if kind == "K":
        spindle(
            [
                (0, 73),
                (46, 73),
                (46, 76),
                (43, 81),
                (37, 91),
                (32, 106),
                (27, 125),
                (23, 151),
                (21, 173),
                (21, 193),
                (22, 208),
                (26, 219),
                (33, 226),
                (43, 230),
                (48, 234),
                (49, 239),
                (47, 243),
                (43, 246),
                (35, 246),
                (34, 249),
                (35, 253),
                (38, 255),
                (38, 260),
                (34, 264),
                (27, 267),
                (24, 272),
                (25, 278),
                (29, 287),
                (35, 301),
                (44, 317),
                (49, 322),
                (50, 327),
                (48, 330),
                (41, 334),
                (31, 338),
                (19, 340),
                (0, 340),
            ]
        )
        spindle([(34, 248), (36, 249), (36, 252), (34, 253)], gold)
        spindle([(47, 320), (51, 322), (51, 325), (50, 326)], gold)
        ball((0, 0, 340), 17, 11)
        box("Set", mat, pt(0, 0, 373), (15, 17, 71), 4, 0.88, tr)
        box("Set", mat, pt(0, 0, 387), (53, 17, 15), 4, 0.88, tr)
        for side in [-1, 1]:
            ball((0, side * 8, 387), 3.6, 3.6, gold)
            box("Set", gold, pt(0, side * 8.6, 387), (39, 1.6, 2), 0.7, 0.65, tr)
            box("Set", gold, pt(0, side * 8.6, 381), (2, 1.6, 43), 0.7, 0.65, tr)
        return
    spindle(
        [
            (0, 72),
            (46, 72),
            (50, 78),
            (52, 87),
            (55, 92),
            (58, 95),
            (58, 99),
            (54, 103),
            (50, 104),
            (54, 108),
            (55, 113),
            (53, 117),
            (42, 120),
            (0, 120),
        ]
    )
    # Contour of the breast, arched poll, forehead and muzzle. Vary the
    # section normal as the head turns, avoiding a stack of straight rings.
    profile = [
        (0, 116, 51, 43, 0),
        (0, 123, 52, 43, 0),
        (-4, 139, 48, 41, -13),
        (-12, 159, 42, 37, -17),
        (-20, 178, 37, 33, -13),
        (-24, 198, 34, 31, -3),
        (-23, 219, 32, 29, 6),
        (-19, 235, 31, 28, 17),
        (-12, 249, 31, 27, 32),
        (-2, 260, 31, 26, 52),
        (8, 265, 32, 25, 72),
        (18, 267, 33, 25, 89),
        (28, 266, 31, 24, 108),
        (39, 263, 27, 21, 120),
        (51, 253, 22, 18, 126),
        (63, 244, 18, 16, 125),
        (77, 234, 17, 15, 124),
        (83, 230, 19, 16, 120),
        (90, 225, 19, 16, 122),
        (96, 219, 15, 13, 128),
        (99, 215, 9, 8, 131),
        (101, 213, 0.1, 0.1, 130),
    ]

    def carving(profiles, n=24):
        rows = []
        for a, z, rx, ry, theta in profiles:
            angle = math.radians(theta)
            rows.append(
                [
                    pt(
                        a + cos(angle) * rx * cos(j * 2 * pi / n),
                        ry * sin(j * 2 * pi / n),
                        z - sin(angle) * rx * cos(j * 2 * pi / n),
                    )
                    for j in range(n)
                ]
            )
        sweep("Set", "Carving", mat, rows, 1.45)

    carving(profile)
    for s in [-1, 1]:
        ball((17, s * 13, 247), 19, 25, mat, 0.44)
        ball((37, s * 18, 269), 6.9, 9.3, mat, 0.86)
        ball((39, s * 23, 267), 3.4, 3.6, recess)
        ball((39, s * 25, 268), 1.7, 1.7, gold)
        ball((87, s * 14, 229), 3.6, 4.8, recess, 0.74)
        stroke([(98, s * 7, 210), (90, s * 14, 212), (81, s * 16, 214), (74, s * 14, 215)], 1.3, recess)
        stroke([(51, s * 17, 251), (64, s * 14, 243), (75, s * 14, 236), (85, s * 14, 232)], 2.2)
        # Tapered, pointed ears rise just above the poll.
        ears = []
        for a, b, z, u, v in [
            (11, 12, 288, 11, 8),
            (10, 14, 303, 11, 7),
            (8, 17, 314, 8, 5),
            (5, 20, 323, 4, 3),
            (1, 21, 330, 0.2, 0.2),
        ]:
            ears.append([pt(a + u * cos(j * pi / 8), s * b + v * sin(j * pi / 8), z) for j in range(16)])
        sweep("Set", "Ear", mat, ears, 1.2)
        stroke(
            [(32, s * 20, 135), (8, s * 30, 161), (-9, s * 31, 185), (-14, s * 27, 208), (-3, s * 23, 229)],
            3.8,
        )
        # Individual flowing locks trail down the crest on both sides.
        for xx, z, d, tilt in [
            (-38, 201, 27, 0.15),
            (-42, 224, 26, 0.08),
            (-39, 245, 25, 0.04),
            (-34, 263, 24, 0),
            (-25, 277, 22, 0),
            (-11, 289, 20, 0),
            (1, 295, 16, 0),
        ]:
            rows = []
            for a, b, h, u, v in [
                (1, 0, 0, 7, 4),
                (-10, 2, 0, 11, 6),
                (-22, 0, -6, 13, 7),
                (-31, -2, -14, 12, 7),
                (-37, -4, -25, 10, 6),
                (-40, -10, -35, 7, 5),
                (-41, -14, -43, 4, 3),
                (-39, -17, -50, 0.1, 0.1),
            ]:
                angle = 1.50 if h == 0 else min(1.32, max(0.08, 1.38 + h * 0.036 + tilt))
                row = []
                for j in range(14):
                    q = j * 2 * pi / 14
                    row.append(
                        pt(
                            xx + a - u * cos(q) * cos(angle),
                            s * (d + b) + v * sin(q),
                            z + h + u * cos(q) * sin(angle),
                        )
                    )
                rows.append(row)
            sweep("Set", "Mane", mat, rows, 1.1)


FIGURE_LENGTHS = dict(K=409, Q=373, B=357, N=330, R=260, P=247)


def figure(side, kind, mat, x, y, z, scale, reverse=False):
    # Apply each figure's tray transform before batching the pieces.
    start = len(charts)
    on_lid = side == "Lid"
    carve(kind, mat, reverse, 0.017 if on_lid else 0.078)
    origin = Vector((x, -y - D / 2, 130 - z) if on_lid else (x, y, z)) * 0.001
    transform = Matrix.Translation(origin) @ Matrix.Scale(scale, 4)
    if on_lid:
        transform = transform @ Matrix.Rotation(pi, 4, "X")
    for i in range(start, len(charts)):
        ob, u, v, den, uv = charts[i]
        ob.data.transform(transform)
        charts[i] = (ob, u, v, den * scale, uv)
        if on_lid:
            ob["assembly"] = "Upper"
            ob.location = PIVOT
            ob.rotation_euler.x = ANGLE


def pocket(side, kind, x, y, z, scale, near, far):
    # Fitted suede cutouts. The pocket follows the turning profile with a
    # rounded mouth and a thumb relief on both sides of the narrow stem.
    end = FIGURE_LENGTHS[kind]

    def segment(u, r):
        return (y + u * scale, min(48, r * scale + 3.4))

    curve = [(near, 0), (y - 13, 0), (y - 12, 31 * scale), (y - 11, 60 * scale), (y - 7, 71 * scale)]
    curve.extend(segment(u, r) for u, r in [(0, 74), (23, 75), (45, 67), (59, 60), (88, 54)])
    if kind == "N":
        profile = [(133, 67), (176, 66), (250, 74), (275, 68), (305, 43), (325, 29)]
    elif kind == "P":
        profile = [(109, 41), (124, 64), (156, 55), (174, 48), (200, 51), (224, 49), (238, 38)]
    elif kind == "R":
        profile = [(125, 49), (145, 58), (168, 51), (185, 51), (209, 62), (258, 62)]
    elif kind == "B":
        profile = [
            (130, 37),
            (156, 46),
            (170, 62),
            (194, 44),
            (223, 52),
            (244, 53),
            (258, 46),
            (281, 51),
            (304, 46),
            (339, 26),
            (355, 21),
        ]
    elif kind == "Q":
        profile = [
            (130, 37),
            (156, 46),
            (170, 62),
            (194, 44),
            (232, 52),
            (250, 49),
            (275, 33),
            (299, 44),
            (320, 58),
            (350, 60),
            (371, 22),
        ]
    else:
        profile = [
            (130, 37),
            (156, 46),
            (170, 62),
            (194, 44),
            (223, 52),
            (249, 54),
            (274, 36),
            (305, 48),
            (326, 57),
            (344, 42),
            (352, 21),
            (372, 23),
            (384, 34),
            (400, 33),
            (407, 17),
        ]
    curve.extend(segment(u, r) for u, r in profile)
    tip = y + end * scale
    curve.extend([(tip + 3, curve[-1][1] * 0.8), (tip + 5, curve[-1][1] * 0.5), (tip + 6, 0), (far, 0)])
    low = z + 13
    top = z + (33 if kind == "P" else 42)
    for sideSign in (-1, 1):
        rows = []
        for u, r in curve:
            edge = 51.76
            r = min(r, 47)
            gap = min(r * 0.6, 2.25)
            r *= 0.955
            line = [
                (r - gap, low),
                (r - gap * 0.9, top - 6),
                (r - gap * 0.7, top - 3),
                (r, top - 1.0),
                (r + gap, top),
                (edge - 0.75, top),
                (edge, top),
            ]
            rows.append([(x + sideSign * w, u, h) for w, h in line])
        sweep(side, "Velour", leather, rows, wrap=False, flip=sideSign < 0)


def insert(side, mat):
    # Each of the two removable carriers has its own gilded edge and finger loops.
    lid = side == "Lid"
    deck = 44 if lid else 69
    depth = 452
    box(side, inside, (0, 0, deck - 6), (867, depth + 12, 12), 13)
    for direction in [-1, 1]:
        x = direction * 424
        box(side, leather, (x, 0, deck + 23), (21, depth + 15, 38), 4)
        box(side, gold, (direction * 431, 0, deck + 42), (2, depth + 8, 2), 0.9)
        box(side, wood, (0, direction * (depth / 2 + 9), deck + 25), (866, 14, 38), 6)
        box(side, gold, (0, direction * (depth / 2 + 9), deck + 44), (839, 2.9, 1.6), 0.5)
        box(side, bronze, (x, 0, deck + 42), (13, 43, 4), 2)
        cord(
            side,
            gold,
            [
                (x, -18, deck + 43),
                (x, -23, deck + 45),
                (x, -22, deck + 55),
                (x, -19, deck + 59),
                (x, -13, deck + 60),
                (x, 13, deck + 60),
                (x, 19, deck + 59),
                (x, 22, deck + 55),
                (x, 23, deck + 45),
                (x, 18, deck + 43),
            ],
            2.5,
            (1, 0, 0),
            10,
        )
        for y in [-18, 18]:
            dot(side, shine, (x, y, deck + 45), 3, 0.8)
    border = -72 if lid else -47
    box(side, wood, (0, border, deck + 21), (837, 7, 39), 2)
    box(side, gold, (0, border, deck + 40), (825, 1.3, 1.4), 0.45)
    major = "RNBQKBNR"
    for i, kind in enumerate(major):
        x = (i - 3.5) * 103.5
        m = mat
        scale = 0.54 * dict(K=1, Q=0.975, N=0.923, R=0.936, B=0.93)[kind]
        base = -54 if lid else -24
        pocket(side, kind, x, base, deck, scale, border + 4, depth / 2)
        figure(side, kind, m, x, base, deck + scale * 71, scale, i > 3)
        scale = 0.447
        pawnbase = -207 if lid else -178
        pocket(side, "P", x, pawnbase, deck, scale, -depth / 2, border - 4)
        figure(side, "P", m, x, pawnbase, deck + scale * 71, scale)
    # Paired twist catches hold the removable insert in place.
    for sign in [-1, 1]:
        y = sign * (depth / 2 + 9)
        for x in [-307, 307]:
            box(side, gold, (x, y, deck + 45), (43, 14, 5), 4)
            dot(side, shine, (x, y, deck + 48), 4, 0.4)


def chess_set():
    insert("Case", silk)
    insert("Lid", dark)


def lights():
    def area(name, loc, power, size, rgb, target=(0, 0, 0.2)):
        lamp = bpy.data.lights.new(name, "AREA")
        lamp.energy = power * 0.39
        lamp.shape = "DISK"
        lamp.size = size
        lamp.color = rgb
        ob = bpy.data.objects.new(name, lamp)
        sc.collection.objects.link(ob)
        ob.location = loc
        ob.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        return ob

    strip = area("Bounce card", (-0.56, -0.35, 1.57), 21, 0.32, (1, 0.97, 0.93))
    strip.data.shape = "RECTANGLE"
    strip.data.size_y = 0.68
    strip.visible_diffuse = False
    panel = area("Ivory card", (-0.15, -1.1, 0.85), 16, 0.57, (1, 0.94, 0.91))
    panel.data.shape = "RECTANGLE"
    panel.data.size_y = 1.15
    panel.visible_diffuse = False
    area("Window", (-1.2, -0.57, 1.95), 124, 1.65, (1, 0.91, 0.78))
    area("Silk", (1.15, -1.05, 1.02), 20, 1.9, (1, 0.92, 0.87))
    area("Lake", (0.67, 0.95, 1.62), 46, 1.65, (0.92, 0.94, 1))
    area("Edge", (-0.87, -0.54, 0.54), 5, 0.54, (1, 0.84, 0.72))


def assemble():
    layout()
    assemblies = []
    for part in parts:
        group = [o for o in sc.objects if o.get("assembly") == part]
        bpy.ops.object.select_all(action="DESELECT")
        for ob in group:
            ob.select_set(True)
        bpy.context.view_layer.objects.active = group[0]
        if len(group) > 1:
            bpy.ops.object.join()
        joined = bpy.context.object
        joined.name = part
        joined.data.name = part + "Woodwork"
        assemblies.append(joined)
        print(part, len(joined.data.polygons), flush=True)
    return assemblies


def package(groups):
    sc.cycles.samples = opt.samples
    sc.cycles.max_bounces = 2
    sky.inputs[0].default_value = (1, 0.967, 0.935, 1)
    for light in bpy.data.lights:
        light.energy *= 1.45
    atlas = bpy.data.images.new(tag, width=opt.size * 2, height=opt.size * 2, alpha=False)
    for mat, _, _, _ in finishes.values():
        ns = mat.node_tree.nodes
        p = ns.get("Principled BSDF")
        for k in ["Metallic", "Coat Weight", "Sheen Weight"]:
            p.inputs[k].default_value = 0
        tex = ns.new("ShaderNodeTexImage")
        tex.image = atlas
        ns.active = tex
    bpy.ops.object.select_all(action="DESELECT")
    for ob in groups:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = groups[0]
    print("Baking", flush=True)
    bpy.ops.object.bake(
        type="DIFFUSE",
        pass_filter={"DIRECT", "INDIRECT", "COLOR"},
        use_clear=True,
        margin=6,
        margin_type="EXTEND",
    )
    atlas.scale(opt.size, opt.size)
    atlas.filepath_raw = str(out / f"{tag}.png")
    atlas.file_format = "PNG"
    atlas.save()
    painted = bpy.data.images.load(atlas.filepath_raw)
    for mat, rough, metal, _ in finishes.values():
        ns = mat.node_tree.nodes
        ns.clear()
        tex = ns.new("ShaderNodeTexImage")
        tex.image = painted
        p = ns.new("ShaderNodeBsdfPrincipled")
        p.inputs["Roughness"].default_value = rough
        p.inputs["Metallic"].default_value = metal
        link = mat.node_tree.links.new
        link(tex.outputs[0], p.inputs["Base Color"])
        link(p.outputs[0], ns.new("ShaderNodeOutputMaterial").inputs[0])
    for ob in groups:
        if opt.game == "pieces":
            ob.scale = (1, 1, 1)
            normalize(ob)
        if opt.game == "go-table":
            ob.scale = (1, 1, 1)
        ob.location = (0, 0, 0)
        ob.rotation_euler = (0, 0, 0)
    bpy.context.view_layer.update()
    (out / "Art").mkdir(exist_ok=True)
    bpy.ops.wm.usd_export(
        filepath=str(out / "Art" / f"{tag}.usdz"),
        selected_objects_only=True,
        export_uvmaps=True,
        export_materials=True,
        export_textures_mode="NEW",
        generate_preview_surface=True,
        convert_orientation=False,
        export_cameras=False,
        export_lights=False,
    )


# The four companion cases share the rear hinge, but have different joinery,
# liners and trays. Each display is independent of an active game.
def companion_finish():
    global wood, lip, lining, tray
    base, low, high, cloth, shade, accent = {
        "gomoku": ("cc8c4c", "965228", "ffc888", "6d3921", "351607", "ac6a44"),
        "xiangqi": ("8a3021", "4b130d", "b73d1e", "7b1513", "380705", "ab3127"),
        "star": ("245856", "092726", "286664", "153d42", "03191d", "366767"),
        "junqi": ("454b2b", "172512", "5a6233", "43442a", "171d0c", "747344"),
    }[opt.game]
    wood = surface("Cabinet", base, 0.32, grain=("wood", low, high))
    lip = surface("Rail", high, 0.36, grain=("wood", low, high))
    lining = surface("Satin", cloth, 0.82, grain=("felt", shade, accent), coat=0.01)
    brocade(lining)
    tray = surface("Tray", shade, 0.9, grain=("felt", shade, cloth), coat=0)


def dividers(xs, ys, top):
    for x in xs:
        box("Case", wood, (x, 0, (top + 46) / 2), (14, 480, top - 46), 4)
        box("Case", gold, (x, 0, top), (2, 465, 1.8), 0.7)
    for y in ys:
        box("Case", wood, (0, y, (top + 46) / 2), (878, 14, top - 46), 4)
        box("Case", gold, (0, y, top), (858, 2, 1.8), 0.7)


def corners():
    for x in [-1, 1]:
        for y in [-1, 1]:
            c = (448 * x, 243 * y, 165)
            box("Case", gold, c, (95, 29, 5), 6, rot=spin(-x * y * pi / 4, "Z"))
            for d in [-26, 26]:
                dot("Case", shine, (448 * x + d * x * 0.707, 243 * y - d * y * 0.707, 168), 4, 0.55)


def gomoku_set():
    box("Case", wood, (0, -89, 95), (886, 15, 94), 4)
    box("Case", wood, (0, 75, 95), (15, 318, 94), 4)
    box("Case", wood, (0, -166, 73), (888, 138, 50), 12)
    for j in range(-2, 3):
        turn(
            "Case",
            bronze,
            (j * 161, -164, 98),
            [(0.02, 0), (61, 0), (62, 1), (61, 4), (56, 4), (55, 2), (0.02, 2)],
            48,
        )

    def slate(x, y, z, r, mat, tilt):
        profile = [
            (0.01, -0.395),
            (0.35, -0.39),
            (0.62, -0.35),
            (0.81, -0.285),
            (0.94, -0.177),
            (1, -0.04),
            (1, 0.05),
            (0.95, 0.17),
            (0.82, 0.29),
            (0.61, 0.374),
            (0.31, 0.414),
            (0.01, 0.427),
        ]
        turn("Set", mat, (x, y, z), [(a * r, b * r) for a, b in profile], 28, tilt, 1.25)

    for i in range(-2, 3):
        slate(i * 161, -164, 123, 55, ebony, None)
    toss = random.Random(777)
    for sign, mat in [(-1, ebony), (1, milk)]:
        for row in range(4):
            for i in range(5):
                x = sign * (222 + (i - 2) * 81 + (-6 if row % 2 else 6))
                y = 72 + (row - 1.5) * 76.5
                slate(x, y, 67, 38, mat, spin(0.08))
        for row in range(3):
            for i in range(4):
                x = sign * (222 + (i - 1.5) * 91 + toss.uniform(-4, 4))
                y = 74 + (row - 1) * 89 + toss.uniform(-3, 3)
                slate(
                    x,
                    y,
                    98 + toss.uniform(-3, 3),
                    41,
                    mat,
                    spin(toss.uniform(-0.53, 0.53)) @ spin(toss.uniform(-0.37, 0.37), "Y"),
                )
        for x, y in [(-127, 132), (-26, 91), (101, 55), (47, -10), (-65, -4)]:
            slate(
                sign * (222 + x),
                y + 53,
                133,
                40,
                mat,
                spin(toss.uniform(-0.63, 0.63)) @ spin(toss.uniform(-0.55, 0.55), "Y"),
            )


def enamel_star(part, x, y, z, radius):
    # Convex facets on a five-pointed insignia, with a narrow turned lip.
    def ring(scale, level):
        return [
            (
                x + cos(i * pi / 5 + pi / 2) * radius * scale * (0.46 if i % 2 else 1),
                y + sin(i * pi / 5 + pi / 2) * radius * scale * (0.46 if i % 2 else 1),
                z + level,
            )
            for i in range(10)
        ]

    sweep(part, "Badge", gold, [ring(1, 0), ring(0.99, 1.8), ring(0.86, 3), ring(0.01, 6.3)], 2)


def army_set():
    corners()
    dividers([0], [], 131)
    war = [surface("Vermilion", "a62b21", 0.34, coat=0.14), surface("Forest", "29604a", 0.31, coat=0.16)]
    for k, mat in enumerate(war):
        sign = k * 2 - 1
        for j in range(5):
            for i in range(3):
                x = sign * (222 + (i - 1) * 138)
                y = (j - 2) * 88
                # Ten concealed reverses and fifteen top tiles per side.
                if i != 1:
                    box("Set", mat, (x, y, 68), (128, 77, 39), 7)
                else:
                    box("Case", tray, (x, y, 68), (125, 75, 39), 7)
                box("Set", mat, (x, y, 109), (128, 77, 40), 7, 1)
                for yy in [-1, 1]:
                    box("Set", bronze, (x, y + yy * 32, 129), (110, 1.7, 1), 0.4)
                enamel_star("Set", x, y, 129, 26)


def star_set():
    corners()
    dividers([-148, 148], [0], 131)
    colors = ["933ac1", "f39c11", "134fcd", "148463", "c42234", "12a3bd"]
    for idx, color in enumerate(colors):
        mat = surface("Agate" + str(idx), color, 0.21, coat=0.32)
        x = (idx % 3 - 1) * 295
        y = 121 if idx < 3 else -121
        box("Case", tray, (x, y, 61), (272, 218, 26), 13)
        # Ten polished marbles. Offset the middle row to
        # nest the marbles closely in the lined wells.
        for j in range(3):
            n = 4 if j == 1 else 3
            for i in range(n):
                cx = x + (i - (n - 1) * 0.5) * 67
                cy = y + (j - 1) * 60
                turn(
                    "Set",
                    mat,
                    (cx, cy, 106),
                    [(32.5 * max(0.001, cos(a * pi / 14)), 32.5 * sin(a * pi / 14)) for a in range(-7, 8)],
                    24,
                    density=1.2,
                )


def glyph(text, x, y, z, mat):
    # Outline the face inscription once. No font is included in the USDZ.
    font = bpy.data.fonts.load("/System/Library/Fonts/STHeiti Medium.ttc", check_existing=True)
    data = bpy.data.curves.new("Inscription", "FONT")
    data.font = font
    data.body = text
    data.resolution_u = 3
    data.align_x = data.align_y = "CENTER"
    data.size = 1.0
    ob = bpy.data.objects.new("Calligraphy", data)
    sc.collection.objects.link(ob)
    bpy.context.view_layer.update()
    mesh = bpy.data.meshes.new_from_object(ob)
    bpy.data.objects.remove(ob, do_unlink=True)
    lo = [min(v.co[k] for v in mesh.vertices) for k in (0, 1)]
    hi = [max(v.co[k] for v in mesh.vertices) for k in (0, 1)]
    scale = 64 / max(b - a for a, b in zip(lo, hi))
    for v in mesh.vertices:
        v.co = (
            Vector(
                (x + (v.co.x - (lo[0] + hi[0]) / 2) * scale, y + (v.co.y - (lo[1] + hi[1]) / 2) * scale, z)
            )
            * 0.001
        )
    mesh.materials.append(mat)
    ob = bpy.data.objects.new("Seal", mesh)
    sc.collection.objects.link(ob)
    ob["assembly"] = "Set"
    objects.append(ob)
    uv = [
        (
            mesh.vertices[l.vertex_index].co.x * 1000 - x + 34,
            mesh.vertices[l.vertex_index].co.y * 1000 - y + 34,
        )
        for l in mesh.loops
    ]
    charts.append((ob, 68, 68, 2.2, uv))


def chinese_set():
    corners()
    dividers([], [0], 132)
    body = surface("Pearwood", "daa463", 0.38, grain=("wood", "b16c38", "ffd894"), coat=0.12)
    cinnabar = surface("Cinnabar", "97140e", 0.54, coat=0)
    ink = surface("Ink", "190e08", 0.54, coat=0)
    for sign, mat, names in [
        (1, ink, "車馬象士象士馬車炮卒卒將卒卒卒炮"),
        (-1, cinnabar, "俥傌相仕相仕傌俥炮兵兵帥兵兵兵炮"),
    ]:
        for j, letter in enumerate(names):
            x = (j % 8 - 3.5) * 105
            y = sign * (175 if j < 8 else 65)
            turn(
                "Set",
                body,
                (x, y, 49),
                [
                    (0, 0),
                    (44, 0),
                    (49, 4),
                    (50, 10),
                    (50, 54),
                    (49, 59),
                    (46, 62),
                    (42, 62),
                    (40, 59),
                    (37, 58),
                    (0.01, 58),
                ],
                36,
                density=1.65,
            )
            turn("Set", mat, (x, y, 108), [(40, 0), (41, 2), (43, 3), (43.8, 3), (44, 2)], 40)
            glyph(letter, x, y, 107.55, mat)


def add_text():
    font = bpy.data.fonts.load("/System/Library/Fonts/Supplemental/Songti.ttc")
    text = bpy.data.curves.new("Title", "FONT")
    text.body = " ".join(titles[opt.game])
    text.font = font
    text.align_x = "CENTER"
    text.align_y = "CENTER"
    text.size = 0.043
    text.extrude = 0.0005
    text.materials.append(shine)
    ob = bpy.data.objects.new("Render title", text)
    sc.collection.objects.link(ob)
    ob.location = PIVOT + spin(ANGLE) @ Vector((0, -D / 2000, 0.089))
    if opt.game == "chess":
        ob.location = Vector((0, -0.299, 0.081))
        ob.rotation_euler.x = pi / 2
        text.size = 0.039
        return ob
    ob.rotation_euler.x = ANGLE + pi
    return ob


def ornament():
    # Only the Cycles preview has fixed Chinese text. SwiftUI draws the current
    # translation over the same plane on the device.
    for s in [-1, 1]:
        gap = 36 + 22 * len(titles[opt.game])
        box("Lid", gold, (s * (gap + 56), 0, 39), (85, 1.6, 1.5), 0.5)
        box("Lid", shine, (s * gap, 0, 39), (7, 7, 2), 1, rot=spin(pi / 4, "Z"))


def studio():
    # D's original plates appear only in the Cycles presentation, never
    # on the exported objects. Real cast shadows come from these meshes.
    cam = bpy.data.cameras.new("Product")
    co = bpy.data.objects.new("Product", cam)
    sc.collection.objects.link(co)
    sc.camera = co
    phi = math.radians(43.5)
    target = Vector((0, 0, 0.318))
    co.location = target + Vector((0, -cos(phi), sin(phi))) * 3.85
    co.rotation_euler = (target - co.location).to_track_quat("-Z", "Y").to_euler()
    cam.lens = 36 * 3.85 / 1.94
    cam.shift_y = -0.012
    bpy.ops.mesh.primitive_plane_add(size=30, location=(0, 0, -0.001))
    plane = bpy.context.object
    plane.name = "Studio shadow surface"
    mat = bpy.data.materials.new("Studio only")
    mat.use_nodes = True
    plane.data.materials.append(mat)
    ns = mat.node_tree.nodes
    link = mat.node_tree.links.new
    img = ns.new("ShaderNodeTexImage")
    xyz = ns.new("ShaderNodeTexCoord").outputs["Window"]
    link(xyz, img.inputs[0])
    separate = ns.new("ShaderNodeSeparateXYZ")
    link(xyz, separate.inputs[0])
    grad = ns.new("ShaderNodeMapRange")
    grad.inputs[1].default_value = 0.52
    grad.inputs[2].default_value = 0.57
    link(separate.outputs[1], grad.inputs[0])
    incident = ns.new("ShaderNodeBsdfDiffuse")
    occlusion = ns.new("ShaderNodeAmbientOcclusion")
    occlusion.inputs["Distance"].default_value = 0.175
    occlusion.samples = 3
    link(img.outputs[0], occlusion.inputs[0])
    link(occlusion.outputs[0], incident.inputs[0])
    emission = ns.new("ShaderNodeEmission")
    link(img.outputs[0], emission.inputs[0])
    emission.inputs[1].default_value = 1.25
    switch = ns.new("ShaderNodeMixShader")
    link(grad.outputs[0], switch.inputs[0])
    link(incident.outputs[0], switch.inputs[1])
    link(emission.outputs[0], switch.inputs[2])
    bounce = ns.new("ShaderNodeBsdfDiffuse")
    bounce.inputs[0].default_value = tint("9a684b")
    camOnly = ns.new("ShaderNodeMixShader")
    link(ns.new("ShaderNodeLightPath").outputs[0], camOnly.inputs[0])
    link(bounce.outputs[0], camOnly.inputs[1])
    link(switch.outputs[0], camOnly.inputs[2])
    link(camOnly.outputs[0], ns.get("Material Output").inputs[0])
    return img, plane


def render():
    title = add_text()
    slot, plane = studio()
    sc.cycles.samples = opt.samples
    sc.render.resolution_x = opt.width
    sc.render.resolution_y = round(opt.width * 49 / 62)
    for mode in ["pass", "study"] if opt.render == "both" else [opt.render]:
        sky.inputs[0].default_value = (0.76, 0.89, 1, 1) if mode == "study" else (1, 0.945, 0.86, 1)
        bpy.data.lights["Lake"].energy = 29 if mode == "study" else 14
        bpy.data.lights["Lake"].color = (0.67, 0.82, 1) if mode == "study" else (0.98, 0.955, 0.91)
        bpy.data.lights["Window"].energy = 42 if mode == "study" else 53
        bpy.data.lights["Window"].color = (1, 0.91, 0.8) if mode == "study" else (1, 0.91, 0.81)
        slot.image = bpy.data.images.load(str(opt.art / ("lake.png" if mode == "study" else "loft.png")))
        slot.image.use_fake_user = True
        sc.render.filepath = str(out / f"cycles-{opt.game}-{mode}.png")
        bpy.ops.render.render(write_still=True)
    if opt.save:
        # Convert preview lettering to outlines to avoid embedding a system font.
        bpy.ops.object.select_all(action="DESELECT")
        bpy.context.view_layer.objects.active = title
        title.select_set(True)
        bpy.ops.object.convert(target="MESH")
        for img in bpy.data.images:
            if img.source == "FILE" and img.users > 0:
                img.pack()
        bpy.context.preferences.filepaths.file_preview_type = "NONE"
        bpy.ops.wm.save_as_mainfile(filepath=str(out / f"{tag}.blend"))
    plane.hide_render = title.hide_render = True


displays = dict(
    go=go_set, chess=chess_set, gomoku=gomoku_set, star=star_set, xiangqi=chinese_set, junqi=army_set
)


# Author the playing pieces in millimetres, bake them side by side, then
# deliver one local, Z-up prototype per part. A piece occupies one grid
# pitch, and the same three base profiles accept every supported ruleset.
def board_body(name):
    if name == "SquareBoard":
        outline = [(x, y) for x, y, _ in rim(1, 1, 0.029, 0)]
    else:
        h, s = 0.5, 0.158
        if name == "CrossBoard":
            points = [
                (-s, h),
                (s, h),
                (s, s),
                (h, s),
                (h, -s),
                (s, -s),
                (s, -h),
                (-s, -h),
                (-s, -s),
                (-h, -s),
                (-h, s),
                (-s, s),
            ]
        else:
            points = []
            for i in range(12):
                r = 0.642 if i % 2 else 1.052
                points.append((0.57735 * r * sin(i * pi / 6), 0.5 * r * cos(i * pi / 6)))
        outline = []
        for i, p in enumerate(map(Vector, points)):
            radius = 0.065 if name == "StarBoard" and not i % 2 else 0.023
            a = (Vector(points[i - 1]) - p).normalized() * radius
            b = (Vector(points[(i + 1) % 12]) - p).normalized() * radius
            for j in range(7):
                t = j / 6
                outline.append(p + a * (1 - t) ** 2 + b * t * t)
        outline.reverse()
    for mat, profile in [
        (
            bowls,
            [
                (0.0001, -24),
                (0.956, -24),
                (0.980, -23),
                (0.987, -21),
                (0.987, -16),
                (0.997, -14),
                (0.997, -13),
            ],
        ),
        (gold, [(0.997, -13), (1, -12.8), (1, -11.8), (0.997, -11.6)]),
        (silk, [(0.997, -11.6), (1.009, -10.5), (1.009, -2), (1.005, -0.9), (0.997, -0.3), (0.0001, -0.3)]),
    ]:
        sweep(
            name,
            "Veneer",
            mat,
            [[(240 * x * r, 240 * y * r, z) for x, y in outline] for r, z in profile],
            density=0.55,
        )


def kit():
    parts.clear()

    def record(name, start):
        parts.append(name)
        for ob, *_ in charts[start:]:
            ob["assembly"] = name

    for name in ["SquareBoard", "CrossBoard", "StarBoard"]:
        parts.append(name)
        board_body(name)
    for color, mat in [("Light", silk), ("Dark", dark)]:
        for kind in "KQRBNP":
            start = len(charts)
            carve(kind, mat, False, pi / 2)
            record(color + kind, start)
    for name, mat in [("Slate", ebony), ("ShellStone", milk)]:
        parts.append(name)
        turn(
            name,
            mat,
            (0, 0, 0),
            [
                (0, 0),
                (12, 0.3),
                (20, 2),
                (26, 5),
                (29, 9),
                (30, 12),
                (29, 15),
                (26, 18),
                (21, 20.5),
                (12, 22.5),
                (0, 23.3),
            ],
            40,
        )
    parts.append("PearDisk")
    turn(
        "PearDisk",
        silk,
        (0, 0, 0),
        [
            (0, 0),
            (27, 0),
            (29, 1),
            (30, 3),
            (30, 6),
            (30, 11),
            (29, 13),
            (28, 14),
            (26, 14),
            (25, 13),
            (0, 13),
        ],
        44,
    )
    turn("PearDisk", gold, (0, 0, 0), [(30, 5), (30.2, 5.2), (30.2, 6.3), (30, 6.5)], 44)
    for i, color in enumerate(["b91e21", "125ab8", "0e8052", "f08112", "8933b5", "009ba9"]):
        name = "Marble" + str(i)
        parts.append(name)
        mat = surface("Agate" + str(i), color, 0.21, coat=0.32)
        turn(
            name, mat, (0, 0, 23), [(30 * cos(a * pi / 18), 30 * sin(a * pi / 18)) for a in range(-9, 10)], 32
        )
        tile = "Block" + str(i)
        parts.append(tile)
        box(tile, mat, (0, 0, 6.5), (60, 54, 13), 4)
    parts.append("Concealed")
    box("Concealed", surface("Forest", "174533", 0.35), (0, 0, 6.5), (60, 54, 13), 4)


def spread(groups):
    for i, ob in enumerate(groups):
        if i < 3:
            ob.location = ((i - 1) * 0.32, 0.29, 0)
        else:
            # Match the case scale before baking. Raw chess turnings are
            # wider than the pitch and would shadow the adjacent carving.
            if ob.name.startswith(("Light", "Dark")):
                ob.scale = (0.30, 0.30, 0.30)
            n = i - 3
            ob.location = (((n % 8) - 3.5) * 0.128, 0.05 - (n // 8) * 0.14, 0)


def normalize(ob):
    name = ob.name
    lo, hi = [Vector([fn(v.co[k] for v in ob.data.vertices) for k in range(3)]) for fn in (min, max)]
    extent = hi - lo
    if name.endswith("Board"):
        depth = 1.192 if name == "SquareBoard" else 1.10
        scales = (1 / 0.24, 1 / 0.24, depth / 0.024)
    elif name.startswith(("Dark", "Light")):
        width = 0.59 if name[-1] == "P" else 0.74
        scale = width / max(extent.x, extent.y)
        height = dict(K=1.60, Q=1.48, R=1.05, N=1.21, B=1.39, P=0.88)[name[-1]]
        scales = (scale, scale, height / extent.z)
        ob.data.transform(Matrix.Translation((0, 0, -lo.z)))
    elif name.startswith("Block") or name == "Concealed":
        scales = (0.88 / 0.060, 0.8 / 0.054, 0.19 / 0.013)
    elif name == "PearDisk":
        scales = (0.87 / 0.0604,) * 3
    elif name.startswith("Marble"):
        scales = (0.77 / 0.060,) * 3
    else:
        scales = (0.93 / 0.060,) * 3
    ob.data.transform(Matrix.Diagonal((*scales, 1)))


if opt.game == "go-table":
    from go_table import build

    build(sys.modules[__name__])
elif opt.game == "pieces":
    if opt.render:
        parser.error("Tray renders require a game title")
    kit()
else:
    if opt.game not in ("go", "chess"):
        companion_finish()
    frame()
    displays[opt.game]()
lights()
if opt.game == "pieces" and opt.mobile:
    from mobile_pieces import render_pieces

    render_pieces(sys.modules[__name__], assemble())
elif opt.game == "go-table" and (opt.render or opt.mobile):
    from go_table import render_go

    render_go(sys.modules[__name__], assemble())
elif opt.render:
    if SINGLE_LID:
        ornament()
    render()
else:
    groups = assemble()
    if opt.game == "pieces":
        spread(groups)
    if opt.game == "go-table":
        from go_table import arrange

        arrange(groups)
    package(groups)
    with zipfile.ZipFile(out / "Art" / f"{tag}.usdz") as bundle:
        if bundle.read("textures/" + tag + ".png") != (out / f"{tag}.png").read_bytes():
            raise RuntimeError("The packaged texture does not match the bake.")
    print("Verified texture", tag)
