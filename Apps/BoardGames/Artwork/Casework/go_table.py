"""Playing set for 围棋. Use casework.py go-table to run this source."""

from math import radians, sin, cos
import bpy
from mathutils import Matrix, Vector


def build(c):
    c.parts[:] = ["Goban", "GoSlate", "GoShell", "GoSlateBowl", "GoShellBowl"]
    c.go_set(separate=True)
    # One unit is the board width. Top surface at 0, feet at -0.096.
    # Keep the sides darker than the playing surface, with a narrow bead at the join.
    kaya = c.surface("GoldenKaya", "e9b271", 0.47, grain=("wood", "c1844c", "ffd597"), coat=0.055)
    nodes = kaya.node_tree.nodes
    nodes.get("Vector Math").inputs[1].default_value = (64, 1.3, 26)
    nodes.get("Noise Texture").inputs["Distortion"].default_value = 0.09
    nodes.get("Bump").inputs["Strength"].default_value = 0.12
    c.box("Goban", kaya, (0, 0, -15), (1000, 1000, 30), 24, 0.52)
    c.box("Goban", c.lip, (0, 0, -32), (998, 998, 6), 24, 0.18)
    c.box("Goban", c.walnut, (0, 0, -50), (995, 995, 32), 24, 0.34)
    for x in [-425, 425]:
        for y in [-425, 425]:
            c.turn("Goban", c.lip, (x, y, 0), [(0, -96), (34, -96), (39, -95), (40, -91),
                   (37, -89), (42, -86), (46, -80), (47, -75), (46, -71), (41, -65), (0, -65)], 40)


def arrange(groups):
    for ob in groups:
        if ob.name.endswith("Bowl"):
            sign = -1 if ob.name == "GoSlateBowl" else 1
            ob.data.transform(Matrix.Translation((-sign * 0.222, 0, -0.0476)))
            ob.data.transform(Matrix.Scale(1 / 0.411, 4))
            ob.location = (-sign * 0.688, -0.110, -0.096)
            ob.scale = (0.32,) * 3
        if ob.name in ("GoSlate", "GoShell"):
            ob.data.transform(Matrix.Scale(0.93 / 0.05, 4))
            ob.location = ((-1 if ob.name == "GoSlate" else 1) * 0.11, -0.63, 0)
            ob.scale = (0.084,) * 3
    bpy.context.view_layer.update()


def render_go(c, groups):
    arrange(groups)
    scene = c.sc
    scene.cycles.samples = c.opt.samples
    slate, shell = [bpy.data.objects[name] for name in ("GoSlate", "GoShell")]
    scene.view_settings.view_transform = "Khronos PBR Neutral"
    scene.view_settings.look = "None"
    if c.opt.mobile:
        camera = bpy.data.cameras.new("Overhead")
        eye = bpy.data.objects.new("Overhead", camera)
        scene.collection.objects.link(eye)
        scene.camera = eye
        camera.type = "ORTHO"
        scene.render.film_transparent = True
        scene.render.image_settings.color_mode = "RGBA"
        for name, stem in [("Goban", "GoKaya"), ("GoSlate", "GoSlate"), ("GoShell", "GoShell")]:
            for ob in groups:
                ob.hide_render = ob.name != name
            ob = bpy.data.objects[name]
            eye.location = ob.location + Vector((0, 0, 2))
            camera.ortho_scale = 1 if name == "Goban" else ob.scale.x * 0.94
            scene.render.resolution_x = scene.render.resolution_y = c.opt.width if name == "Goban" else 256
            scene.render.filepath = str(c.out / (stem + ".png"))
            bpy.ops.render.render(write_still=True)
        return

    # Same 30-move fixture as YashiCapture. Lines and stones are for the
    # comparison render only. Gameplay draws the live position from GoCore.
    slate.hide_render = shell.hide_render = True
    step = 1 / 13.6
    moves = [14,15,27,16,28,29,41,30,42,53,22,37,62,49,76,63,75,89,118,102,132,120,131,145,144,133,68,140,35,154]
    for i, point in enumerate(moves):
        stone = (slate if i % 2 == 0 else shell).copy()
        stone.hide_render = False
        stone.location = ((point % 13 - 6) * step, (6 - point // 13) * step, 0.0002)
        stone.scale = (step,) * 3
        scene.collection.objects.link(stone)
    ink = c.surface("Sumi", "452814", 0.55)
    for i in range(-6, 7):
        width = 3.25 if abs(i) == 6 else 2.2
        for vertical in (False, True):
            offset, length = i * step * 1000, step * 12000 + 2.95
            x, y, w, h = (offset, 0, width, length) if vertical else (0, offset, length, width)
            c.box("Grid", ink, (x, y, 0.045), (w, h, 0.09), 0.02)
    for x, y in [(3,3),(3,-3),(-3,3),(-3,-3),(0,0)]:
        c.turn("Grid", ink, (x * step * 1000, y * step * 1000, 0), [(8,0),(8,0.15),(0,0.15)])
    slot, plane = c.studio()
    # Align the plate's back edge with the rear of the virtual tabletop.
    nodes = plane.active_material.node_tree
    uv = nodes.nodes.new("ShaderNodeVectorMath")
    uv.operation = "MULTIPLY_ADD"
    uv.inputs[1].default_value = (1, 0.73, 1)
    uv.inputs[2].default_value = (0, 0.075, 0)
    nodes.links.new(slot.inputs[0].links[0].from_socket, uv.inputs[0])
    nodes.links.new(uv.outputs[0], slot.inputs[0])
    plane.location.z = -0.0965
    eye = scene.camera
    phi = radians(40)
    target = Vector((0, 0.075, 0.01))
    eye.location = target + Vector((0, -cos(phi), sin(phi))) * 2.00
    eye.rotation_euler = (target - eye.location).to_track_quat("-Z", "Y").to_euler()
    eye.data.lens = 36 * 2.0 / 1.91
    eye.data.shift_y = -0.025
    scene.render.resolution_x = c.opt.width
    scene.render.resolution_y = round(c.opt.width * 0.711)
    for mode in (["pass", "study"] if c.opt.render == "both" else [c.opt.render]):
        study = mode == "study"
        c.sky.inputs[0].default_value = (0.76, 0.89, 1, 1) if study else (1, 0.945, 0.86, 1)
        bpy.data.lights["Lake"].energy = 28 if study else 16
        bpy.data.lights["Lake"].color = (0.67, 0.82, 1) if study else (0.98, 0.955, 0.91)
        slot.image = bpy.data.images.load(str(c.opt.art / ("lake.png" if study else "loft.png")))
        slot.image.use_fake_user = True
        scene.render.filepath = str(c.out / f"go-{mode}.png")
        bpy.ops.render.render(write_still=True)
    if c.opt.save:
        for image in bpy.data.images:
            if image.source == "FILE" and image.users:
                image.pack()
        bpy.context.preferences.filepaths.file_preview_type = "NONE"
        bpy.ops.wm.save_as_mainfile(filepath=str(c.out / "GoTable.blend"))
