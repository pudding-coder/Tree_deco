"""빙어 낚시 도구: 낚싯대(손잡이 + 세 마디), 찌, 빙어가 든 금속 양동이, 접이식 나무 의자.

사용법: python tools/blender/make_fishing_kit.py -- assets/models/map [--render <폴더>]
- 단위 스터드, 앞이 -Y, 위가 +Z. 낚싯대는 원점이 손에 쥐는 곳이고 앞(-Y)으로 뻗는다.
- 메시 이름 <모델>_<묶음>_<색>. 낚싯대 묶음 Handle·Seg1~3은 게임에서 마디마다 휜다 (src/server/FishingService.luau).
- 표: FishingKit.json (메시 크기, 색, 재질). 맵에 넣기 tools/deploy/place_fishing_kit.luau
"""
import json
import math
import os
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import booth_kit as K  # noqa: E402
from booth_kit import COLORS, MATERIAL, T, rot_x, rot_y  # noqa: E402
from yard_kit import YB  # noqa: E402

PI = math.pi
argv = sys.argv[sys.argv.index("--") + 1:]
OUT = os.path.abspath(argv[0])
RENDER = argv[argv.index("--render") + 1] if "--render" in argv else None

COLORS.update({
    "RodWood": (150, 94, 52), "RodWoodDark": (96, 58, 32), "RodCork": (206, 160, 108), "RodSteel": (168, 176, 190),
    "BobRed": (214, 40, 42), "BobWhite": (248, 246, 240), "PailGray": (138, 146, 160), "PailDark": (92, 98, 112),
    "PailInside": (64, 70, 84), "StoolWood": (172, 112, 62), "StoolDark": (112, 70, 40),
    "SmeltBack": (112, 132, 118), "SmeltSilver": (206, 218, 232), "SmeltEye": (30, 34, 44),
})
MATERIAL.update({
    "RodWood": "Wood", "RodWoodDark": "Wood", "RodCork": "Wood", "RodSteel": "Metal", "PailGray": "Metal", "PailDark": "Metal",
    "StoolWood": "WoodPlanks", "StoolDark": "Wood",
})


class GB(YB):
    """묶음(group)마다 메시를 나눠 담는 YB."""

    def __init__(self, name):
        super().__init__(name)
        self.group = "Body"
        self.keyed = {}

    def bm(self, color):
        key = (self.group, color)
        if key not in self.keyed:
            self.keyed[key] = bmesh.new()
        return self.keyed[key]

    def finish(self):
        objs, base = [], self.name
        for (group, color), bm in sorted(self.keyed.items()):
            self.name, self.bms = f"{base}_{group}", {color: bm}
            objs += super().finish()
        self.name = base
        return objs


def along_y(b, color, prof, seg=10, x=0.0, z=0.0):
    """(반지름, y) 옆모습을 y축 둘레로 돌린다 (앞이 -y인 막대)."""
    b.lathe(color, prof, seg, matrix=T(x, 0, z) @ rot_x(-PI / 2))


# 낚싯대 마디 이음새의 앞쪽 거리 (FishingService의 ROD_JOINTS와 같아야 한다)
JOINTS = [0.7, 2.4, 3.9, 5.3]


def rod(b):
    b.group = "Handle"
    along_y(b, "RodWoodDark", [(0.02, 0.66), (0.17, 0.6), (0.17, 0.46), (0.12, 0.42)], 10)
    along_y(b, "RodCork", [(0.12, 0.44), (0.16, 0.3), (0.14, 0.0), (0.155, -0.25), (0.11, -0.34)], 10)
    along_y(b, "RodWood", [(0.095, -0.3), (0.085, -JOINTS[0])], 10)
    along_y(b, "RodSteel", [(0.11, -0.3), (0.12, -0.36), (0.11, -0.42)], 10)
    # 릴: 손잡이 아래의 둥근 얼레
    b.rbox("RodSteel", (0, -0.5, -0.13), (0.07, 0.12, 0.16), 0.02, seg=1)
    drum = T(0, -0.5, -0.3) @ rot_y(PI / 2)
    b.lathe("RodSteel", [(0.04, -0.09), (0.19, -0.08), (0.19, -0.04), (0.11, -0.03), (0.11, 0.03), (0.19, 0.04), (0.19, 0.08), (0.04, 0.09)], 12, matrix=drum)
    b.tube("RodSteel", [(0.09, -0.5, -0.3), (0.16, -0.5, -0.3), (0.16, -0.5, -0.43)], 0.022, seg=5)
    b.sphere("RodWoodDark", (0.17, -0.5, -0.45), 0.05, seg=8, rings=5)
    radii = [0.078, 0.058, 0.04, 0.024]
    for i in range(3):
        b.group = f"Seg{i + 1}"
        a, c = JOINTS[i], JOINTS[i + 1]
        along_y(b, "RodWood" if i < 2 else "BobRed", [(radii[i], -a + 0.03), (radii[i + 1], -c)], 8)
        along_y(b, "RodSteel", [(radii[i + 1] + 0.012, -c + 0.09), (radii[i + 1] + 0.016, -c + 0.05), (radii[i + 1] + 0.012, -c + 0.01)], 8)
        b.sphere("RodSteel", (0, -c + 0.05, -radii[i + 1] - 0.02), 0.028, seg=6, rings=4)


def bobber(b):
    """찌: 물에 잠기는 가운데가 원점."""
    b.lathe("BobWhite", [(0.02, -0.34), (0.16, -0.26), (0.27, -0.1), (0.29, 0.02)], 14)
    b.lathe("BobRed", [(0.29, 0.02), (0.27, 0.15), (0.18, 0.28), (0.05, 0.33)], 14)
    b.lathe("BobWhite", [(0.295, -0.01), (0.3, 0.03), (0.295, 0.07)], 14)
    b.lathe("BobRed", [(0.05, 0.3), (0.04, 0.58), (0.015, 0.6)], 6)


def smelt_head(b, at, tilt, yaw):
    """양동이 밖으로 비죽 나온 빙어 (머리가 위)."""
    keep = b.m
    b.m = keep @ T(*at) @ K.rot_z(yaw) @ rot_y(tilt)
    b.sphere("SmeltSilver", (0, 0, 0), 0.19, seg=10, rings=8, scale=(1.0, 0.62, 3.0))
    b.sphere("SmeltBack", (-0.06, 0, 0.0), 0.165, seg=10, rings=8, scale=(0.85, 0.66, 2.95))
    for sy in (-1, 1):
        b.sphere("SmeltEye", (0.04, sy * 0.11, 0.38), 0.035, seg=6, rings=4)
    b.m = keep


def pail(b):
    """금속 양동이: 바닥 가운데가 원점, 높이 1.6."""
    H, r0, r1 = 1.6, 0.68, 0.88
    n = 18
    prof = [(r0, 0.0), (r1, H), (r1 - 0.09, H), (r0 - 0.08, 0.14)]
    verts = [(math.cos(2 * PI * j / n) * r, math.sin(2 * PI * j / n) * r, z) for r, z in prof for j in range(n)]
    faces = [(i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j) for i in range(3) for j in range(n)]
    b.add("PailGray", verts, faces)
    b.lathe("PailInside", [(0.02, 0.12), (r0 - 0.08, 0.13), (r0 - 0.08, 0.16), (0.02, 0.17)], n)
    b.lathe("PailInside", [(0.02, H - 0.42), (r1 - 0.17, H - 0.42), (r1 - 0.17, H - 0.39), (0.02, H - 0.39)], n)
    for z, r in ((0.07, r0 + 0.012), (H * 0.55, r0 + (r1 - r0) * 0.55), (H - 0.02, r1)):
        K_torus(b, "PailDark", r + 0.005, 0.04, z, n)
    b.tube("PailDark", [(-r1, 0, H - 0.14), (-r1 - 0.08, 0.3, H - 0.3), (-0.55, 0.92, H - 0.55), (0, 1.02, H - 0.62), (0.55, 0.92, H - 0.55), (r1 + 0.08, 0.3, H - 0.3), (r1, 0, H - 0.14)], 0.035, seg=5)
    for x, y, tilt, yaw in ((-0.3, 0.12, -0.32, 0.3), (0.22, -0.2, 0.36, -0.5), (0.12, 0.3, 0.12, 1.3), (-0.12, -0.3, -0.16, -1.2)):
        smelt_head(b, (x, y, H - 0.1), tilt, yaw)


def K_torus(b, color, R, r, z, seg):
    rs = 5
    verts = [(math.cos(2 * PI * i / seg) * (R + math.cos(2 * PI * j / rs) * r), math.sin(2 * PI * i / seg) * (R + math.cos(2 * PI * j / rs) * r),
              z + math.sin(2 * PI * j / rs) * r) for i in range(seg) for j in range(rs)]
    faces = [(i * rs + j, (i + 1) % seg * rs + j, (i + 1) % seg * rs + (j + 1) % rs, i * rs + (j + 1) % rs) for i in range(seg) for j in range(rs)]
    b.add(color, verts, faces)


def stool(b):
    """접이식 나무 낚시 의자: 바닥 가운데가 원점, 앉는 면 윗면 높이 1.95."""
    H = 1.95
    for i in range(4):  # 앉는 판 (널 네 장)
        b.rbox("StoolWood", (0, -0.78 + i * 0.52, H - 0.11), (2.2, 0.48, 0.22), 0.05, seg=1)
    for sx in (-1, 1):
        b.rbox("StoolDark", (sx * 0.9, 0, H - 0.29), (0.18, 1.9, 0.16), 0.03, seg=1)
    run, rise = 1.3, H - 0.34
    length = math.hypot(run, rise)
    for sx in (-1, 1):  # 옆에서 보면 X자
        for k, sg in enumerate((-1, 1)):
            x = sx * (0.93 - 0.13 * k)
            b.tube("StoolWood", [(x, -sg * run / 2, 0.06), (x, sg * run / 2, rise)], 0.085, seg=6)
        b.sphere("RodSteel", (sx * 1.01, 0, rise / 2 + 0.03), 0.08, seg=8, rings=5)
    for y, z in ((-run / 2 + 0.12, 0.3), (run / 2 - 0.12, 0.3)):
        b.tube("StoolDark", [(-0.86, y, z), (0.86, y, z)], 0.06, seg=6)


MAKERS = {"FishRod": rod, "FishBobber": bobber, "FishPail": pail, "FishStool": stool}


def build(name):
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    b = GB(name)
    MAKERS[name](b)
    return b.finish()


table = {"colors": {}, "materials": {}, "models": {}}
os.makedirs(OUT, exist_ok=True)
for name in MAKERS:
    objs = build(name)
    meshes = {}
    for o in objs:
        lo = [min(v.co[i] for v in o.data.vertices) for i in range(3)]
        hi = [max(v.co[i] for v in o.data.vertices) for i in range(3)]
        meshes[o.name] = round(max(h - l for h, l in zip(hi, lo)), 5)
        color = o.name.rsplit("_", 1)[1]
        table["colors"][color] = list(COLORS[color])
        if color in MATERIAL:
            table["materials"][color] = MATERIAL[color]
    table["models"][name] = {"meshes": meshes}
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.fbx(
        filepath=os.path.join(OUT, name + ".fbx"), use_selection=True, axis_forward="-Z", axis_up="Y",
        apply_unit_scale=True, apply_scale_options="FBX_SCALE_NONE", mesh_smooth_type="FACE", object_types={"MESH"},
    )
    print(f"[{name}] 메시 {len(objs)}개, 삼각형 {sum(len(p.vertices) - 2 for o in objs for p in o.data.polygons)}개")

with open(os.path.join(OUT, "FishingKit.json"), "w", encoding="utf-8") as f:
    json.dump(table, f, ensure_ascii=False, indent=1)

if RENDER:
    os.makedirs(RENDER, exist_ok=True)
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for name, offset in (("FishRod", (-3.4, 2.4, 2.6)), ("FishBobber", (-0.6, 0, 0.8)), ("FishPail", (1.3, 0, 0)), ("FishStool", (4.2, 0, 0))):
        b = GB(name)
        MAKERS[name](b)
        yaw = K.rot_z(PI / 2) if name == "FishRod" else Matrix.Identity(4)
        for o in b.finish():
            o.data.transform(Matrix.Translation(offset) @ yaw)
    sc = bpy.context.scene
    for o in sc.collection.all_objects:
        if o.type == "MESH":
            mat = bpy.data.materials.new(o.name)
            mat.use_nodes = True
            c = [(v / 255) ** 2.2 for v in COLORS[o.name.rsplit("_", 1)[1]]]
            mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*c, 1)
            o.data.materials.clear()
            o.data.materials.append(mat)
    sc.world = sc.world or bpy.data.worlds.new("w")
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.3, 0.34, 0.5, 1)
    sc.view_settings.view_transform = "Standard"
    sc.render.engine = "CYCLES"
    sc.cycles.samples, sc.cycles.device = 16, "CPU"
    sc.render.resolution_x, sc.render.resolution_y = 1400, 700
    for loc, e in (((-3, -4, 5), 3.5), ((4, -2, 2), 1.2)):
        ld = bpy.data.lights.new("s", "SUN")
        ld.energy = e
        l = bpy.data.objects.new("s", ld)
        l.rotation_euler = (-Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(l)
    cd = bpy.data.cameras.new("c")
    cd.type, cd.ortho_scale = "ORTHO", 11.5
    cam = bpy.data.objects.new("c", cd)
    target = Vector((0.4, 0, 1.4))
    cam.location = target + Vector((3, -14, 6))
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(cam)
    sc.camera = cam
    sc.render.filepath = os.path.join(RENDER, "fishing_kit.png")
    bpy.ops.render.render(write_still=True)
