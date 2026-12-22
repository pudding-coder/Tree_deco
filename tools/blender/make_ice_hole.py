"""빙어 낚시 얼음 구멍: 깨진 얼음 테두리, 깊이감 있는 물, 헤엄치는 빙어 그림자, 물결, 떠 있는 얼음 조각.

  python tools/blender/make_ice_hole.py -- <저장할 폴더> [--render]

단위는 스터드, z = 0이 얼음 윗면. 메시 이름은 IceHole_<묶음>_<색>. 묶음 Fish1~3·Ripple1~2·Chip1~3은
게임 화면(src/client/IceWater.luau)이 움직인다. 색·재질 표는 IceHole_colors.json.
맵에 넣기는 tools/deploy/place_ice_holes.luau.
"""
import json
import math
import os
import random
import sys

import bpy
import bmesh
from mathutils import Vector

ARGS = sys.argv[sys.argv.index("--") + 1:]
OUT = os.path.abspath(ARGS[0])
random.seed(7)

# 색: (sRGB, Roblox 재질, 투명도)
COLORS = {
    "Snow": ((242, 247, 255), "Snow", 0),
    "SnowShade": ((206, 224, 245), "Snow", 0),
    "Ice": ((176, 222, 244), "Ice", 0),
    "IceDeep": ((112, 180, 222), "Ice", 0),
    "Water1": ((52, 140, 188), "SmoothPlastic", 0),
    "Water2": ((27, 96, 148), "SmoothPlastic", 0),
    "Water3": ((13, 60, 108), "SmoothPlastic", 0),
    "Water4": ((6, 34, 72), "SmoothPlastic", 0),
    "Surface": ((110, 200, 236), "Glass", 0.7),
    "Fish": ((214, 240, 248), "SmoothPlastic", 0),
    "FishDark": ((74, 128, 160), "SmoothPlastic", 0),
    "Eye": ((14, 24, 40), "SmoothPlastic", 0),
    "Foam": ((226, 246, 255), "SmoothPlastic", 0.35),
}

WATER_R = 2.55  # 물 반지름 (옛 Hole 2.5)
SURFACE_Z = 0.27  # 물 위 (옛 Hole 윗면과 같아 찌가 그대로 뜬다)
SEG = 40

meshes = {}


def face(group, color, pts):
    bm = meshes.setdefault((group, color), bmesh.new())
    try:
        bm.faces.new([bm.verts.new(tuple(p)) for p in pts])
    except ValueError:
        pass


def polar(r, a, z):
    return Vector((math.cos(a) * r, math.sin(a) * r, z))


def ring(group, color, r0, r1, z0, z1, wob0=None, wob1=None, seg=SEG):
    """안쪽(r0, z0)에서 바깥(r1, z1)으로 이어지는 띠. r0 = 0이면 원판."""
    for i in range(seg):
        a, b = math.tau * i / seg, math.tau * (i + 1) / seg
        i0, i1 = i % seg, (i + 1) % seg
        ra0 = r0 + (wob0[i0] if wob0 else 0)
        rb0 = r0 + (wob0[i1] if wob0 else 0)
        ra1 = r1 + (wob1[i0] if wob1 else 0)
        rb1 = r1 + (wob1[i1] if wob1 else 0)
        if r0 <= 0:
            face(group, color, [Vector((0, 0, z0)), polar(ra1, a, z1), polar(rb1, b, z1)])
        else:
            face(group, color, [polar(ra0, a, z0), polar(ra1, a, z1), polar(rb1, b, z1), polar(rb0, b, z0)])


def lump(group, color, top_color, center, sx, sy, sz, yaw, tilt, jitter=0.22):
    """모서리를 친 얼음·눈 덩이."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1)
    co, si = math.cos(yaw), math.sin(yaw)
    pts = {}
    for v in bm.verts:
        k = 1 + random.uniform(-jitter, jitter)
        x, y, z = v.co.x * sx * k, v.co.y * sy * k, v.co.z * sz * k
        z += x * tilt
        pts[v.index] = Vector(center) + Vector((x * co - y * si, x * si + y * co, z))
    for f in bm.faces:
        ps = [pts[v.index] for v in f.verts]
        n = (ps[1] - ps[0]).cross(ps[2] - ps[0]).normalized()
        face(group, top_color if n.z > 0.55 else color, ps)
    bm.free()


def make_water():
    for r0, r1, z, color in ((0, 0.85, 0.04, "Water4"), (0.85, 1.5, 0.05, "Water3"),
                             (1.5, 2.1, 0.06, "Water2"), (2.1, WATER_R + 0.15, 0.07, "Water1")):
        ring("Base", color, r0, r1, z, z)
    # 반투명 물 위: 살짝 출렁이는 면
    steps = [0, 0.7, 1.4, 2.0, WATER_R + 0.05]

    def height(r, a):
        if r > WATER_R - 0.1 or r == 0:
            return SURFACE_Z
        return SURFACE_Z + 0.018 * math.sin(3 * a + r * 4) + 0.01 * math.sin(7 * a - r * 3)

    for r0, r1 in zip(steps, steps[1:]):
        for i in range(SEG):
            a, b = math.tau * i / SEG, math.tau * (i + 1) / SEG
            p = [polar(r0, a, height(r0, a)), polar(r1, a, height(r1, a)),
                 polar(r1, b, height(r1, b)), polar(r0, b, height(r0, b))]
            face("Base", "Surface", p[:3] if r0 == 0 else p)


def make_rim():
    wob_in = [random.uniform(-0.1, 0.16) for _ in range(SEG)]
    wob_top = [random.uniform(-0.08, 0.22) for _ in range(SEG)]
    wob_out = [random.uniform(-0.15, 0.35) for _ in range(SEG)]
    # 잘린 얼음 벽(물 아래로 갈수록 진하게) → 두툼한 눈 둔덕 → 얼음 위로 얇게 퍼지는 눈
    ring("Base", "IceDeep", WATER_R, WATER_R + 0.06, 0.06, 0.3, wob_in, wob_in)
    ring("Base", "Ice", WATER_R + 0.06, WATER_R + 0.22, 0.3, 0.47, wob_in, wob_in)
    ring("Base", "Snow", WATER_R + 0.22, WATER_R + 0.6, 0.47, 0.55, wob_in, wob_top)
    ring("Base", "Snow", WATER_R + 0.6, WATER_R + 1.0, 0.55, 0.28, wob_top, wob_top)
    ring("Base", "SnowShade", WATER_R + 1.0, WATER_R + 1.55, 0.28, 0.02, wob_top, wob_out)
    # 끌로 깬 얼음 조각들
    for i in range(17):
        a = math.tau * i / 17 + random.uniform(-0.12, 0.12)
        big = i % 4 == 0
        r = WATER_R + random.uniform(0.3, 0.75)
        s = random.uniform(0.42, 0.55) if big else random.uniform(0.2, 0.34)
        lump("Base", "Ice", "Snow" if i % 3 == 0 else "Ice", polar(r, a, 0.45 + s * 0.25),
             s, s * 0.7, s * (0.8 if big else 0.6), a + math.pi / 2 + random.uniform(-0.5, 0.5),
             random.uniform(-0.3, 0.3))
    for i in range(22):  # 흩어진 작은 눈덩이
        a = random.uniform(0, math.tau)
        r = WATER_R + random.uniform(1.0, 1.9)
        s = random.uniform(0.08, 0.2)
        lump("Base", "SnowShade", "Snow", polar(r, a, 0.08 + s * 0.4), s, s, s * 0.7, a, 0)


def make_fish(group, a, r, length):
    """반지름 r 원을 따라 반시계로 헤엄치는 빙어 (위에서 본 모양, 살짝 휜 몸)."""
    spine = []
    n = 9
    for i in range(n):
        t = i / (n - 1)  # 0 = 머리, 1 = 꼬리자루
        ang = a - t * length / r
        rr = r + 0.07 * math.sin(t * math.pi * 1.6)
        width = 0.03 + 0.25 * math.sin(math.pi * min(1, t * 0.78 + 0.1)) * (1 - t * 0.45)
        spine.append((ang, rr, width))
    z = 0.13
    for (a0, r0, w0), (a1, r1, w1) in zip(spine, spine[1:]):
        for side, color in ((1, "Fish"), (-1, "Fish")):
            face(group, color, [polar(r0, a0, z + 0.07), polar(r1, a1, z + 0.07),
                                polar(r1 + side * w1, a1, z), polar(r0 + side * w0, a0, z)][::side])
        face(group, "FishDark", [polar(r0 - w0 * 0.3, a0, z + 0.075), polar(r0 + w0 * 0.3, a0, z + 0.075),
                                 polar(r1 + w1 * 0.3, a1, z + 0.075), polar(r1 - w1 * 0.3, a1, z + 0.075)])
    a1, r1, w1 = spine[-1]
    tail = a1 - 0.34 / r1
    for side in (1, -1):  # 갈라진 꼬리
        face(group, "FishDark", [polar(r1, a1, z + 0.02), polar(r1 + side * 0.28, tail, z + 0.02),
                                 polar(r1, a1 - 0.1 / r1, z + 0.02)])
    a0, r0, w0 = spine[1]
    for side in (1, -1):
        lump(group, "Eye", "Eye", polar(r0 + side * w0 * 0.75, a0, z + 0.07), 0.04, 0.04, 0.035, 0, 0, 0)


def make_ripple(group, center, r):
    cx, cy = center
    for i in range(24):
        a, b = math.tau * i / 24, math.tau * (i + 1) / 24
        o = Vector((cx, cy, 0))
        face(group, "Foam", [o + polar(r - 0.025, a, 0.305), o + polar(r + 0.025, a, 0.305),
                             o + polar(r + 0.025, b, 0.305), o + polar(r - 0.025, b, 0.305)])


def build():
    make_water()
    make_rim()
    make_fish("Fish1", 0.4, 1.45, 1.5)
    make_fish("Fish2", 2.7, 1.72, 1.25)
    make_fish("Fish3", 4.6, 0.95, 1.05)
    make_ripple("Ripple1", (0.55, -0.35), 0.55)
    make_ripple("Ripple2", (-0.8, 0.6), 0.4)
    for i, (x, y, s) in enumerate(((-1.7, -0.9, 0.3), (1.6, 1.1, 0.22), (0.2, 1.9, 0.17))):
        lump(f"Chip{i + 1}", "Ice", "Snow", (x, y, SURFACE_Z + 0.04), s, s * 0.75, s * 0.35, i * 1.3, 0.05)


def material(color):
    rgb, kind, transparency = COLORS[color]
    m = bpy.data.materials.new(color)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*[(v / 255) ** 2.2 for v in rgb], 1)
    bsdf.inputs["Roughness"].default_value = {"Snow": 0.9, "Ice": 0.15, "Glass": 0.05}.get(kind, 0.4)
    bsdf.inputs["Alpha"].default_value = 1 - transparency
    return m


def main():
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    build()
    mats, objs = {}, []
    lo, hi = Vector((1e9,) * 3), Vector((-1e9,) * 3)
    tris = 0
    for (group, color), bm in sorted(meshes.items()):
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
        me = bpy.data.meshes.new(f"IceHole_{group}_{color}")
        bm.to_mesh(me)
        obj = bpy.data.objects.new(me.name, me)
        me.materials.append(mats.setdefault(color, material(color)))
        bpy.context.scene.collection.objects.link(obj)
        objs.append(obj)
        tris += sum(len(p.vertices) - 2 for p in me.polygons)
        for v in me.vertices:
            lo, hi = Vector(map(min, lo, v.co)), Vector(map(max, hi, v.co))
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, "IceHole.fbx"), use_selection=True, axis_forward="-Z",
                             axis_up="Y", apply_unit_scale=True, apply_scale_options="FBX_SCALE_NONE",
                             mesh_smooth_type="FACE", object_types={"MESH"})
    table = {
        "size": [round(v, 3) for v in (hi - lo)],
        "colors": {k: list(v[0]) for k, v in COLORS.items()},
        "materials": {k: v[1] for k, v in COLORS.items()},
        "transparency": {k: v[2] for k, v in COLORS.items() if v[2]},
        "parts": [o.name for o in objs],
    }
    json.dump(table, open(os.path.join(OUT, "IceHole_colors.json"), "w"), indent=1)
    print(f"[IceHole] 물체 {len(objs)}개, 삼각형 {tris}, 크기 {table['size']}")
    if "--render" in ARGS:
        render()


def render():
    scene = bpy.context.scene
    world = bpy.data.worlds.new("w")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.55, 0.7, 0.92, 1)
    bg.inputs[1].default_value = 0.55
    bpy.ops.mesh.primitive_cylinder_add(radius=9, depth=0.4, vertices=64, location=(0, 0, -0.2))
    ice = bpy.data.materials.new("pond")
    ice.use_nodes = True
    ice.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.4, 0.66, 0.85, 1)
    ice.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.25
    bpy.context.object.data.materials.append(ice)
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 1.8
    so = bpy.data.objects.new("sun", sun)
    so.rotation_euler = (math.radians(42), math.radians(15), math.radians(-35))
    scene.collection.objects.link(so)
    cam_data = bpy.data.cameras.new("cam")
    cam_data.lens = 52
    cam = bpy.data.objects.new("cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.location = (0, -10.5, 9.5)
    cam.rotation_euler = (Vector((0, -0.2, 0)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.view_settings.view_transform = "Standard"
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 24
    scene.render.resolution_x = 1100
    scene.render.resolution_y = 800
    scene.render.filepath = os.path.join(OUT, "IceHole_preview.png")
    bpy.ops.render.render(write_still=True)


main()
