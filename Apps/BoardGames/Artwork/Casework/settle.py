"""Settle both bowls using Bullet via Blender. Values are in case millimeters."""

import json
import random
import sys
from math import cos, pi, sin
from pathlib import Path

import bpy
from mathutils import Vector

seed = int(sys.argv[1]) if len(sys.argv) > 1 else 716
S = 0.003
rng = random.Random(seed)
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.fps = 30
sc.gravity.z = -15
sc.frame_end = 200
bpy.ops.rigidbody.world_add()
rw = sc.rigidbody_world
rw.substeps_per_frame = 8
rw.solver_iterations = 15
rw.point_cache.frame_end = 210


def lathe(name, profile, n):
    mesh = bpy.data.meshes.new(name)
    v = [
        (S * r * cos(i * 2 * pi / n), S * r * sin(i * 2 * pi / n), S * z)
        for r, z in profile
        for i in range(n)
    ]
    faces = [
        (k * n + i, k * n + (i + 1) % n, (k + 1) * n + (i + 1) % n, (k + 1) * n + i)
        for k in range(len(profile) - 1)
        for i in range(n)
    ]
    mesh.from_pydata(v, [], faces)
    mesh.update()
    return mesh


def solid(name, mesh, p, is_static=False):
    ob = bpy.data.objects.new(name, mesh)
    sc.collection.objects.link(ob)
    ob.location = Vector(p) * S
    with bpy.context.temp_override(object=ob, active_object=ob):
        bpy.ops.rigidbody.object_add()
    rb = ob.rigid_body
    rb.type = "PASSIVE" if is_static else "ACTIVE"
    rb.collision_shape = "MESH" if is_static else "CONVEX_HULL"
    rb.use_margin = True
    rb.collision_margin = 0.0007
    rb.friction = 0.57 if is_static else 0.49
    rb.restitution = 0.055
    rb.linear_damping = 0.34
    rb.angular_damping = 0.57
    rb.use_deactivation = True
    rb.deactivate_linear_velocity = 0.012
    rb.deactivate_angular_velocity = 0.065
    return ob


# The temporary pouring sleeve keeps otherwise viable stones from spilling.
surface = [
    (165, 210),
    (168, 193),
    (175, 178),
    (177, 166),
    (173, 149),
    (160, 133),
    (138, 120),
    (107, 114),
    (84, 112),
    (0.01, 112),
]
bowl = lathe("Pouring guide", [(0.01, 74), (200, 74), (190, 1210), (165, 1210)] + surface, 48)
stoneShape = [
    (0.01, -11.8),
    (9, -10.9),
    (16, -8.8),
    (21.5, -6.1),
    (24.3, -3.3),
    (25, 0),
    (24.3, 3.3),
    (21.5, 6.1),
    (16, 8.8),
    (9, 10.9),
    (0.01, 11.8),
]
pebble = lathe("Biconvex", stoneShape, 14)
stones = []
for sign, num in [(-1, 181), (1, 180)]:
    x = sign * 222
    solid("Bowl", bowl, (x, 0, 0), True)
    for i in range(num):
        j, k = divmod(i, 17)
        a = rng.uniform(-0.025, 0.025) + j * 2.3
        if k < 11:
            r = rng.uniform(112, 126)
            a += k * 2 * pi / 11
        else:
            r = 57 if k < 16 else 0
            a += k * 2 * pi / 5
        ob = solid(
            "Slate" if sign < 0 else "Shell",
            pebble,
            (x + r * cos(a), r * sin(a), 255 + j * 57 + rng.uniform(-2, 2)),
        )
        ob.rotation_euler = (rng.uniform(-1.1, 1.1), rng.uniform(-1.2, 1.2), rng.uniform(0, 6))
        stones.append((sign, ob))


def positions():
    data = []
    for s, o in stones:
        m = o.matrix_world
        c = m.translation / S
        data.append([s, list(c), list(m.to_quaternion())])
    return data


for f in range(1, 121):
    sc.frame_set(f)
    if f % 30 == 0:
        rows = positions()
        print(f, [(s, round(max(p[2] for i, p, r in rows if i == s), 2)) for s in [-1, 1]], flush=True)
        if f == 120:
            Path("pour-%s.json" % seed).write_text(
                json.dumps(dict(bowl=surface, profile=stoneShape, poses=rows))
            )
