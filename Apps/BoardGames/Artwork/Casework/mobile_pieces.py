"""Orthographic passes of the playing models. No glyphs, ranks or game state."""

import bpy
from mathutils import Vector


def render_pieces(c, groups):
    scene = c.sc
    scene.cycles.samples = c.opt.samples
    scene.view_settings.view_transform = "Khronos PBR Neutral"
    scene.view_settings.look = "None"
    camera = bpy.data.cameras.new("Playing set")
    eye = bpy.data.objects.new("Playing set", camera)
    scene.collection.objects.link(eye)
    scene.camera = eye
    camera.type = "ORTHO"
    scene.render.film_transparent = True
    scene.render.image_settings.color_mode = "RGBA"
    for model in groups:
        model.hide_render = True
    for model in groups:
        name = model.name
        if name.endswith("Board") or name in ("Block4", "Block5", "ChessMedallion"):
            continue
        chess = name.startswith(("Dark", "Light"))
        tile = name.startswith("Block") or name == "Concealed"
        model.hide_render = False
        # Chess silhouettes need a low viewing angle on a small flat screen.
        # Keep top views for the disks, covered ranks, bowls and marbles.
        direction = Vector((0, -1, 0.23) if chess else (0, 0, 1)).normalized()
        rotation = (-direction).to_track_quat("-Z", "Y")
        eye.rotation_euler = rotation.to_euler()
        points = [rotation.inverted() @ (model.matrix_world @ v.co) for v in model.data.vertices]
        lo, hi = (Vector([f(v[k] for v in points) for k in range(3)]) for f in (min, max))
        extent = hi - lo
        center = rotation @ ((hi + lo) * 0.5)
        eye.location = center + direction * 2
        camera.ortho_scale = max(extent.x, extent.y) * (1.10 if chess else 1.007)
        scene.render.resolution_x = 256
        scene.render.resolution_y = round(256 * extent.y / extent.x) if tile else 256
        scene.render.filepath = str(c.out / ("Atelier" + name + ".png"))
        bpy.ops.render.render(write_still=True)
        model.hide_render = True
