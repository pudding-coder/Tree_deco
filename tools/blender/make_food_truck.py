"""빙어 체험 존의 포장마차 트럭(FoodTruck)을 만든다. 떡볶이·빙어튀김을 파는 한국 겨울 축제 푸드트럭.

모양 기준: 사용자가 준 푸드트럭 그림(빨강·흰색 트럭, 파란 기와 차양, 지붕 위 큰 국수 그릇과 젓가락, 빨간 등,
옆 판매대와 의자 두 개)을 떡볶이 버전으로 바꿨다.
  - 지붕 위: 큰 떡볶이 그릇 (빨간 양념, 가래떡, 어묵 꼬치, 삶은 달걀, 파, 젓가락이 떡을 집고 있다) + 김
  - 옆(판매 창): 파란 기와 차양, 빨간 등 다섯 개, 따뜻한 노란 전구 줄, "떡볶이 · 빙어튀김" 간판
  - 판매대: 튀김기(기름과 빙어튀김 바구니), 김이 나는 떡볶이 냄비, 빙어 바구니
  - 안: 겨울옷(빨간 털모자·목도리·패딩·앞치마)을 입은 주인
  - 앞: 빨간 둥근 의자 두 개

단위는 스터드. 판매 창이 Blender의 -Y(Front)를 본다 → Roblox의 -Z. 트럭 길이는 X(운전석이 +X), 바닥 z = 0.
FBX로 들이면 Roblox x = -Blender x 가 된다 (운전석이 Roblox의 -X 쪽).
- 색마다 물체 하나: FoodTruck_<색 이름>. 색·재질은 FoodTruck_colors.json (tools/deploy/place_food_truck.luau가 칠한다).
- 크기 되찾기: Roblox가 FBX를 들일 때 크기를 바꾸므로 FoodTruck_Chassis(차대 상자 하나)의 길이 CHASSIS_L로 되돌린다.

실행:
  python tools/blender/make_food_truck.py -- <저장할 폴더> [--render]
출력: FoodTruck.fbx, FoodTruck.blend, FoodTruck_colors.json, (--render면) FoodTruck_preview.png, FoodTruck_counter.png
한글 글꼴: 간판은 마켓 부스 간판과 같은 assets/fonts/BlackHanSans-Regular.ttf (OFL)를 쓴다.
"""
import json
import math
import os
import random
import sys

import bpy  # bpy를 먼저 불러야 bmesh가 있다
import bmesh
from mathutils import Matrix, Vector

NAME = "FoodTruck"
HANGUL_FONT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "fonts", "BlackHanSans-Regular.ttf")

# ---------------------------------------------------------------- 치수 (스터드)
BODY_X0, BODY_X1 = -9.0, 7.0   # 짐칸(가게) 앞뒤
CAB_X1 = 11.0                  # 운전석 앞 끝
HALF_W = 3.75                  # 차 폭 절반
FLOOR_Z = 1.6                  # 짐칸 바닥 (바퀴 위)
BODY_TOP = 9.6                 # 짐칸 지붕
CAB_TOP = 7.4
WIN_X0, WIN_X1 = -6.6, 4.6     # 판매 창
WIN_Z0, WIN_Z1 = 4.6, 8.5
CHASSIS_L = 19.6               # 차대 길이 (크기 되찾기 기준)

COLORS = {
    "Red": (214, 40, 44),          # 트럭 아래쪽·지붕 테두리
    "White": (246, 244, 238),      # 트럭 위쪽
    "Cream": (255, 240, 214),      # 가게 안 벽
    "Chassis": (50, 52, 58),       # 차대
    "Tire": (34, 34, 38),
    "Hub": (190, 194, 202),
    "Glass": (120, 170, 210),      # 운전석 유리
    "Light": (255, 224, 120),      # 전조등
    "Steel": (176, 182, 192),      # 범퍼·튀김기·냄비·의자 다리
    "Tile": (52, 112, 204),        # 파란 기와
    "TileDark": (34, 80, 160),     # 기와 줄·용마루
    "Wood": (160, 110, 64),        # 판매대·간판 틀·젓가락
    "SignBoard": (255, 214, 92),   # 간판 바탕
    "SignInk": (200, 30, 36),      # 간판 글자
    "Lantern": (226, 34, 40),      # 빨간 등
    "Gold": (232, 180, 60),        # 등 뚜껑·술
    "Bulb": (255, 226, 140),       # 전구 (네온)
    "Wire": (40, 36, 34),
    "Bowl": (250, 250, 246),       # 큰 그릇
    "BowlRed": (204, 40, 40),      # 그릇 무늬 띠
    "Sauce": (222, 60, 30),        # 떡볶이 양념
    "RiceCake": (242, 112, 64),    # 가래떡 (빨간 양념이 묻은 색)
    "FishCake": (232, 182, 110),   # 어묵
    "Skewer": (214, 180, 120),     # 꼬치 막대
    "Egg": (255, 252, 240),
    "Yolk": (255, 196, 40),
    "Onion": (90, 180, 70),        # 파
    "Steam": (255, 255, 255),      # 김
    "Oil": (240, 170, 50),         # 튀김 기름
    "Fried": (214, 150, 60),       # 빙어튀김
    "Smelt": (210, 222, 234),      # 생 빙어
    "Basket": (176, 128, 72),      # 바구니
    "Skin": (255, 214, 182),
    "Cheek": (250, 150, 150),
    "Eye": (30, 30, 36),
    "Beanie": (210, 40, 50),       # 주인 털모자
    "Jacket": (40, 90, 160),       # 주인 패딩
    "Scarf": (250, 200, 60),
    "Apron": (250, 250, 250),
    "StoolRed": (220, 50, 50),
}
MATERIAL = {"Glass": "Glass", "Bulb": "Neon", "Light": "Neon", "Steel": "Metal", "Hub": "Metal", "Oil": "Glass"}
EMIT = {"Bulb": 4.0, "Light": 2.0}

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
RENDER = "--render" in argv
argv = [a for a in argv if not a.startswith("--")]
OUT_DIR = os.path.abspath(argv[0]) if argv else os.path.join(os.path.dirname(__file__), "..", "..", "assets", "models", "map")
os.makedirs(OUT_DIR, exist_ok=True)

scene = bpy.context.scene
rng = random.Random(3)


# ================================================================ 도구
def clear_scene():
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)


def material(color):
    m = bpy.data.materials.get(color)
    if m:
        return m
    m = bpy.data.materials.new(color)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    rgba = [c / 255 for c in COLORS[color]] + [1.0]
    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Roughness"].default_value = 0.2 if MATERIAL.get(color) in ("Metal", "Glass") else 0.55
    bsdf.inputs["Metallic"].default_value = 0.7 if MATERIAL.get(color) == "Metal" else 0.0
    if color in EMIT:
        bsdf.inputs["Emission Color"].default_value = rgba
        bsdf.inputs["Emission Strength"].default_value = EMIT[color]
    return m


def active():
    return bpy.context.view_layer.objects.active


def rad(x, y, z):
    return (math.radians(x), math.radians(y), math.radians(z))


def bake(obj):
    if obj.type != "MESH":
        dg = bpy.context.evaluated_depsgraph_get()
        mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(dg))
        new = bpy.data.objects.new(obj.name, mesh)
        new.matrix_world = obj.matrix_world
        scene.collection.objects.link(new)
        bpy.data.objects.remove(obj, do_unlink=True)
        obj = new
    if obj.modifiers:
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        for mod in list(obj.modifiers):
            bpy.ops.object.modifier_apply(modifier=mod.name)
    obj.data.transform(obj.matrix_world)
    obj.matrix_world = Matrix.Identity(4)
    return obj


class Builder:
    def __init__(self):
        self.parts = {}

    def add(self, obj, color, smooth=True):
        obj = bake(obj)
        for p in obj.data.polygons:
            p.use_smooth = smooth
        obj.data.materials.clear()
        obj.data.materials.append(material(color))
        self.parts.setdefault(color, []).append(obj)
        return obj

    def box(self, color, lo, hi, bevel=0.0, rot=None):
        size = Vector(hi) - Vector(lo)
        c = (Vector(lo) + Vector(hi)) / 2
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, 0))
        o = active()
        o.data.transform(Matrix.Diagonal(size.to_4d()))
        if bevel > 0:
            m = o.modifiers.new("bevel", "BEVEL")
            m.width = bevel
            m.segments = 2
            m.limit_method = "NONE"
            bake(o)
        if rot:
            o.data.transform(Matrix.Rotation(math.radians(rot[1]), 4, rot[0]))
        o.data.transform(Matrix.Translation(c))
        return self.add(o, color, smooth=False)

    def sphere(self, color, r, loc, scale=(1, 1, 1), seg=16, rings=8):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=rings, radius=r, location=loc)
        o = active()
        o.data.transform(Matrix.Diagonal(Vector(scale).to_4d()))  # 물체 크기가 아니라 메시에 곱한다 (굳힐 때 빠지지 않게)
        return self.add(o, color)

    def cyl(self, color, r, depth, loc, rot=(0, 0, 0), verts=16, r2=None, smooth=True):
        if r2 is None:
            bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc, rotation=rad(*rot))
        else:
            bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r, radius2=r2, depth=depth, location=loc, rotation=rad(*rot))
        return self.add(active(), color, smooth=smooth)

    def torus(self, color, R, r, loc, rot=(0, 0, 0), major=24, minor=8):
        bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, major_segments=major, minor_segments=minor,
                                         location=loc, rotation=rad(*rot))
        return self.add(active(), color)

    def tube(self, color, points, r, res=2):
        curve = bpy.data.curves.new("tube", "CURVE")
        curve.dimensions = "3D"
        curve.bevel_depth = r
        curve.bevel_resolution = res
        curve.use_fill_caps = True
        sp = curve.splines.new("POLY")
        sp.points.add(len(points) - 1)
        for i, p in enumerate(points):
            sp.points[i].co = (p[0], p[1], p[2], 1.0)
        o = bpy.data.objects.new("tube", curve)
        scene.collection.objects.link(o)
        return self.add(o, color)

    def text(self, color, s, size, depth, loc, rot=(90, 0, 0)):
        curve = bpy.data.curves.new("text", "FONT")
        curve.body = s
        curve.font = bpy.data.fonts.load(HANGUL_FONT, check_existing=True)
        curve.size = size
        curve.extrude = depth / 2
        curve.align_x = "CENTER"
        curve.align_y = "CENTER"
        o = bpy.data.objects.new("text", curve)
        o.location = loc
        o.rotation_euler = rad(*rot)
        scene.collection.objects.link(o)
        return self.add(o, color, smooth=False)

    def lathe(self, color, profile, center, segs=40):
        """(r, z) 단면을 Z축으로 돌린 그릇·냄비"""
        bm = bmesh.new()
        rings = []
        for r, z in profile:
            rings.append([bm.verts.new((center[0] + r * math.cos(2 * math.pi * i / segs),
                                        center[1] + r * math.sin(2 * math.pi * i / segs), center[2] + z))
                          for i in range(segs)])
        for a, b in zip(rings, rings[1:]):
            for i in range(segs):
                bm.faces.new((a[i], a[(i + 1) % segs], b[(i + 1) % segs], b[i]))
        bm.faces.new(list(reversed(rings[0])))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        mesh = bpy.data.meshes.new("lathe")
        bm.to_mesh(mesh)
        bm.free()
        o = bpy.data.objects.new("lathe", mesh)
        scene.collection.objects.link(o)
        return self.add(o, color)

    def finish(self):
        out = []
        for color, objs in self.parts.items():
            bpy.ops.object.select_all(action="DESELECT")
            for o in objs:
                o.select_set(True)
            bpy.context.view_layer.objects.active = objs[0]
            if len(objs) > 1:
                bpy.ops.object.join()
            o = active()
            o.name = f"{NAME}_{color}"
            o.data.name = o.name
            out.append(o)
        return out


# ================================================================ 트럭
def make_truck():
    b = Builder()
    y0, y1 = -HALF_W, HALF_W

    # --- 차대·바퀴
    b.box("Chassis", (BODY_X0, -HALF_W + 0.6, 0.9), (BODY_X0 + CHASSIS_L, HALF_W - 0.6, FLOOR_Z))
    for x in (-5.6, 8.4):
        for s in (-1, 1):
            b.cyl("Tire", 1.25, 0.9, (x, s * (HALF_W - 0.35), 1.25), rot=(90, 0, 0), verts=24)
            b.cyl("Hub", 0.55, 0.95, (x, s * (HALF_W - 0.33), 1.25), rot=(90, 0, 0), verts=16)
    # 바퀴 덮개 (빨간 반원 테)
    for x in (-5.6, 8.4):
        for s in (-1, 1):
            pts = [(x + 1.6 * math.cos(math.radians(a)), s * (HALF_W + 0.02), 1.25 + 1.6 * math.sin(math.radians(a)))
                   for a in range(0, 181, 15)]
            b.tube("Red" if x < 7 else "White", pts, 0.14)

    # --- 짐칸(가게) 벽: 아래 빨강, 위 흰색. 앞(-Y)에는 판매 창 구멍을 남긴다
    MID = 4.6  # 빨강·흰색 경계 (= 판매대 높이)
    T = 0.25   # 벽 두께
    def wall_band(color, z0, z1, with_window):
        # 뒤(+Y), 양 끝(X), 앞(-Y)
        b.box(color, (BODY_X0, y1 - T, z0), (BODY_X1, y1, z1))
        b.box(color, (BODY_X0, y0, z0), (BODY_X0 + T, y1, z1))
        b.box(color, (BODY_X1 - T, y0, z0), (BODY_X1, y1, z1))
        if with_window:
            b.box(color, (BODY_X0, y0, z0), (WIN_X0, y0 + T, z1))
            b.box(color, (WIN_X1, y0, z0), (BODY_X1, y0 + T, z1))
        else:
            b.box(color, (BODY_X0, y0, z0), (BODY_X1, y0 + T, z1))
    wall_band("Red", FLOOR_Z, MID, False)
    wall_band("White", MID, WIN_Z1, True)
    wall_band("White", WIN_Z1, BODY_TOP - 0.4, False)
    # 지붕과 빨간 테
    b.box("White", (BODY_X0 - 0.1, y0 - 0.1, BODY_TOP - 0.4), (BODY_X1 + 0.1, y1 + 0.1, BODY_TOP), bevel=0.08)
    b.box("Red", (BODY_X0 - 0.15, y0 - 0.15, BODY_TOP - 0.55), (BODY_X1 + 0.15, y1 + 0.15, BODY_TOP - 0.3))
    b.box("Red", (BODY_X0 - 0.05, y0 - 0.05, MID - 0.2), (BODY_X1 + 0.05, y1 + 0.05, MID + 0.05))  # 허리 띠
    # 가게 안: 크림색 안벽과 바닥
    b.box("Cream", (BODY_X0 + T, y1 - T - 0.05, FLOOR_Z), (BODY_X1 - T, y1 - T, BODY_TOP - 0.4))
    b.box("Wood", (BODY_X0 + T, y0 + T, FLOOR_Z), (BODY_X1 - T, y1 - T, FLOOR_Z + 0.1))
    # 안쪽 선반과 양념통
    b.box("Wood", (WIN_X0 + 0.5, y1 - 1.0, 6.9), (WIN_X1 - 0.5, y1 - T, 7.05))
    for i in range(9):
        x = WIN_X0 + 1.0 + i * 1.1
        color = ("SignInk", "Yolk", "Onion")[i % 3]
        b.cyl(color, 0.22, 0.7, (x, y1 - 0.6, 7.4), verts=10)
    # 안쪽 조리대 (창 아래, 가게 안)
    b.box("Steel", (WIN_X0, y0 + T, MID - 0.15), (WIN_X1, y0 + 2.0, MID), bevel=0.03)
    b.box("Steel", (WIN_X0, y0 + 1.8, FLOOR_Z), (WIN_X1, y0 + 2.0, MID))

    # --- 판매대 (창 밖으로 내민 나무 판) + 받침
    b.box("Wood", (WIN_X0 - 0.3, y0 - 1.5, MID - 0.05), (WIN_X1 + 0.3, y0 + T, MID + 0.2), bevel=0.05)
    for x in (WIN_X0 + 0.4, (WIN_X0 + WIN_X1) / 2, WIN_X1 - 0.4):
        b.tube("Wood", [(x, y0, MID - 1.4), (x, y0 - 1.3, MID - 0.05)], 0.09)

    # --- 운전석
    cab0 = BODY_X1
    b.box("Red", (cab0, y0, FLOOR_Z), (CAB_X1 - 0.6, y1, MID), bevel=0.1)
    b.box("White", (cab0, y0, MID), (CAB_X1 - 1.4, y1, CAB_TOP), bevel=0.1)
    # 앞쪽 경사 유리와 보닛
    b.box("Red", (CAB_X1 - 1.6, y0 + 0.05, FLOOR_Z), (CAB_X1, y1 - 0.05, 3.6), bevel=0.25)
    b.box("Glass", (CAB_X1 - 1.6, y0 + 0.3, MID), (CAB_X1 - 1.35, y1 - 0.3, CAB_TOP - 0.4), rot=("Y", -18))
    for s in (-1, 1):
        b.box("Glass", (cab0 + 0.5, s * HALF_W - 0.06, MID + 0.4), (CAB_X1 - 1.8, s * HALF_W + 0.06, CAB_TOP - 0.5))
        b.sphere("Light", 0.4, (CAB_X1 + 0.02, s * 2.4, 2.9), scale=(0.4, 1, 1))
    b.box("Steel", (CAB_X1 - 0.2, y0 + 0.1, 1.5), (CAB_X1 + 0.35, y1 - 0.1, 2.1), bevel=0.1)  # 범퍼
    for k in range(4):  # 그릴
        b.box("Chassis", (CAB_X1 + 0.01, -1.4, 2.4 + k * 0.28), (CAB_X1 + 0.06, 1.4, 2.55 + k * 0.28))

    # --- 파란 기와 차양 (판매 창 위로 비스듬히)
    out_y = y0 - 3.2
    z_in, z_out = BODY_TOP - 0.2, 8.0
    ax0, ax1 = WIN_X0 - 1.6, WIN_X1 + 1.6
    slope = math.degrees(math.atan2(z_in - z_out, (y0 - out_y)))
    length = math.hypot(z_in - z_out, y0 - out_y)
    # 기와 한 줄 = 반원기둥처럼 볼록한 띠 (X로 늘어선 기와를 Y로 여러 줄)
    rows = 7
    for r in range(rows):
        t0 = r / rows
        yy = y0 + (out_y - y0) * (t0 + 0.5 / rows)
        zz = z_in + (z_out - z_in) * (t0 + 0.5 / rows)
        b.box("Tile", (ax0, yy - length / rows * 0.55, zz - 0.12), (ax1, yy + length / rows * 0.55, zz + 0.12),
              rot=("X", -slope))
        b.cyl("TileDark", 0.12, ax1 - ax0, ((ax0 + ax1) / 2, yy - length / rows * 0.5, zz + 0.12),
              rot=(0, 90, 0), verts=8)
    # 기와 세로 골 (볼록한 기와가 늘어선 느낌)
    for k in range(int((ax1 - ax0) / 0.9) + 1):
        x = ax0 + 0.45 + k * 0.9
        if x > ax1 - 0.2:
            break
        b.tube("TileDark", [(x, y0 + 0.1, z_in + 0.17), (x, out_y, z_out + 0.17)], 0.07, res=1)
    # 용마루(벽에 붙은 쪽)와 처마 끝 (위로 살짝 들린 한옥 처마 느낌)
    b.box("TileDark", (ax0 - 0.2, y0 - 0.35, z_in - 0.1), (ax1 + 0.2, y0 + 0.15, z_in + 0.4), bevel=0.06)
    b.tube("TileDark", [(ax0 - 0.6, out_y - 0.1, z_out + 0.7), (ax0 + 0.6, out_y, z_out + 0.1),
                        (ax1 - 0.6, out_y, z_out + 0.1), (ax1 + 0.6, out_y - 0.1, z_out + 0.7)], 0.2)
    # 차양 기둥 두 개
    for x in (ax0 + 0.4, ax1 - 0.4):
        b.cyl("Wood", 0.16, z_out, (x, out_y + 0.3, z_out / 2), verts=10)

    # --- 빨간 등 다섯 개 (차양 끝에 매달림). 주인 얼굴(x = 1.9) 앞은 비운다
    for x in (-7.4, -4.8, -2.2, 0.2, 4.4):
        top = z_out - 0.1
        b.cyl("Wire", 0.03, 0.5, (x, out_y + 0.25, top - 0.25), verts=6)
        b.sphere("Lantern", 0.55, (x, out_y + 0.25, top - 1.05), scale=(1, 1, 0.82), seg=18, rings=10)
        for dz in (-0.42, 0.42):
            b.cyl("Gold", 0.28, 0.12, (x, out_y + 0.25, top - 1.05 + dz), verts=12)
        b.cyl("Gold", 0.05, 0.35, (x, out_y + 0.25, top - 1.7), verts=6)

    # --- 따뜻한 노란 전구 줄 (차양 처마를 따라 늘어진다)
    pts = []
    for k in range(25):
        t = k / 24
        x = ax0 + 0.2 + (ax1 - ax0 - 0.4) * t
        sag = 0.35 * math.sin(math.pi * ((t * 4) % 1))
        pts.append((x, out_y - 0.05, z_out + 0.15 - sag))
    b.tube("Wire", pts, 0.03, res=1)
    for k, p in enumerate(pts):
        if k % 2 == 0:
            b.sphere("Bulb", 0.13, (p[0], p[1], p[2] - 0.15), seg=8, rings=5)

    # --- 간판: 지붕 앞 끝에 서 있는 노란 판 "떡볶이 · 빙어튀김"
    sx0, sx1 = BODY_X0 + 0.4, BODY_X1 - 0.4
    sz0, sz1 = BODY_TOP + 0.1, BODY_TOP + 1.9
    b.box("Wood", (sx0 - 0.2, y0 + 0.1, sz0 - 0.1), (sx1 + 0.2, y0 + 0.5, sz1 + 0.15), bevel=0.06)
    b.box("SignBoard", (sx0, y0 + 0.02, sz0 + 0.05), (sx1, y0 + 0.12, sz1), bevel=0.04)
    # 가운데 점(·)은 글꼴에 없어서 글자 두 덩이 사이에 빨간 동그라미를 넣는다
    mx, mz = (sx0 + sx1) / 2, (sz0 + sz1) / 2 - 0.05
    for face_y, rot, sign in ((y0 - 0.02, (90, 0, 0), 1), (y0 + 0.62, (90, 0, 180), -1)):
        b.text("SignInk", "떡볶이", 1.3, 0.12, (mx - sign * 3.1, face_y, mz), rot=rot)
        b.text("SignInk", "빙어튀김", 1.3, 0.12, (mx + sign * 2.45, face_y, mz), rot=rot)
        b.sphere("SignInk", 0.2, (mx - sign * 0.6, face_y, mz), scale=(1, 0.4, 1), seg=12, rings=6)
    # 뒤쪽에서도 보이게 같은 간판 (뒤를 본다)
    b.box("SignBoard", (sx0, y0 + 0.48, sz0 + 0.05), (sx1, y0 + 0.58, sz1), bevel=0.04)

    # --- 지붕 위 큰 떡볶이 그릇
    bx, by = (BODY_X0 + BODY_X1) / 2 + 0.6, 0.9
    b.cyl("BowlRed", 1.7, 1.0, (bx, by, BODY_TOP + 0.5), verts=28)  # 굽 (간판 위로 그릇이 보이게 높인다)
    bz = BODY_TOP + 0.6
    R = 3.4
    prof = [(1.5, 0.5), (2.2, 0.7), (2.8, 1.1), (3.2, 1.7), (3.4, 2.5), (3.45, 2.75)]
    b.lathe("Bowl", prof, (bx, by, bz), segs=40)
    b.lathe("Bowl", [(3.25, 2.75), (3.2, 1.8), (2.6, 1.0), (1.4, 0.75)], (bx, by, bz), segs=40)  # 안쪽 면
    b.torus("BowlRed", 3.38, 0.12, (bx, by, bz + 2.75), major=40, minor=8)
    b.torus("BowlRed", 3.22, 0.09, (bx, by, bz + 1.6), major=40, minor=8)
    # 그릇 옆 빨간 구름 무늬 점
    for k in range(10):
        a = 2 * math.pi * k / 10
        b.sphere("BowlRed", 0.22, (bx + 3.42 * math.cos(a), by + 3.42 * math.sin(a), bz + 2.15), scale=(1, 1, 0.6), seg=10, rings=6)
    # 양념 (살짝 볼록한 원판)
    b.cyl("Sauce", 3.15, 0.3, (bx, by, bz + 2.5), verts=40)
    b.sphere("Sauce", 3.0, (bx, by, bz + 2.55), scale=(1, 1, 0.3), seg=32, rings=12)
    # 가래떡: 양념 위에 쌓인 원기둥
    for i in range(14):
        a = rng.uniform(0, 2 * math.pi)
        d = rng.uniform(0.2, 2.3)
        x, y = bx + d * math.cos(a), by + d * math.sin(a)
        z = bz + 2.75 + 0.85 * math.sqrt(max(0.0, 1 - (d / 3.0) ** 2)) + rng.uniform(-0.05, 0.2)
        b.cyl("RiceCake", 0.34, 2.0, (x, y, z), rot=(rng.uniform(-15, 15), 90, rng.uniform(0, 180)), verts=12)
    # 어묵 꼬치: 물결 모양 판을 막대에 꿴 것이 비스듬히 꽂혀 있다
    for i, (a, tilt) in enumerate(((0.4, 25), (2.3, -20), (4.2, 18))):
        x, y = bx + 1.4 * math.cos(a), by + 1.4 * math.sin(a)
        dirv = Vector((math.cos(a), math.sin(a), 0))
        base = Vector((x, y, bz + 2.7))
        topv = base + dirv * 0.9 + Vector((0, 0, 3.2))
        b.tube("Skewer", [tuple(base), tuple(topv + dirv * 0.4 + Vector((0, 0, 0.6)))], 0.07, res=1)
        for k in range(3):
            c = base.lerp(topv, 0.35 + k * 0.28)
            sheet = b.box("FishCake", (-0.55, -0.12, -0.38), (0.55, 0.12, 0.38))
            m = Matrix.Translation(c) @ Matrix.Rotation(a + (0.25 if k % 2 else -0.25), 4, "Z") @ Matrix.Rotation(math.radians(tilt), 4, "X")
            sheet.data.transform(m)
    # 삶은 달걀 두 개 (반 잘라 노른자가 보인다)
    for a in (1.2, 3.3):
        x, y = bx + 1.9 * math.cos(a), by + 1.9 * math.sin(a)
        b.sphere("Egg", 0.6, (x, y, bz + 2.95), scale=(1, 0.8, 0.6), seg=16, rings=8)
        b.sphere("Yolk", 0.3, (x, y, bz + 3.28), scale=(1, 0.8, 0.35), seg=12, rings=6)
    # 파 (초록 고리)
    for i in range(12):
        a = rng.uniform(0, 2 * math.pi)
        d = rng.uniform(0.3, 2.6)
        b.torus("Onion", 0.16, 0.05, (bx + d * math.cos(a), by + d * math.sin(a), bz + 3.25 + rng.uniform(0, 0.3)),
                rot=(rng.uniform(0, 60), rng.uniform(0, 60), 0), major=10, minor=4)
    # 젓가락: 떡 하나를 집어 들어 올린 모양
    lift = Vector((bx - 0.6, by - 1.0, bz + 4.5))
    b.cyl("RiceCake", 0.36, 1.9, tuple(lift), rot=(0, 90, 20), verts=12)
    b.sphere("Sauce", 0.4, tuple(lift + Vector((0, 0, 0.05))), scale=(2.6, 0.9, 0.55), seg=12, rings=6)
    for off in (-0.28, 0.28):
        p0 = lift + Vector((off, -0.2, 0.42))
        p1 = p0 + Vector((1.7, 1.1, 3.4))
        b.cyl("Wood", 0.13, (p1 - p0).length, tuple((p0 + p1) / 2), rot=_rot_to(p1 - p0), verts=8, r2=0.08)
    # 떨어지는 양념 방울
    for k in range(3):
        b.sphere("Sauce", 0.14 - k * 0.02, tuple(lift + Vector((0.3 * k - 0.3, 0, -0.55 - k * 0.6))), seg=8, rings=5)
    # 김 (그릇 위로 피어오르는 흰 뭉게)
    for k in range(5):
        a = k * 1.3
        b.sphere("Steam", 0.45 + 0.1 * k, (bx + 1.6 * math.cos(a) + 0.8, by + 1.2 * math.sin(a), bz + 3.6 + k * 0.6),
                 scale=(1, 1, 0.75), seg=12, rings=6)

    # --- 판매대 위 (가게 안 조리대): 튀김기 · 떡볶이 냄비 · 빙어 바구니
    cy = y0 + 1.0
    # 튀김기: 스테인리스 통 + 기름 + 철망 바구니에 빙어튀김
    fx = WIN_X0 + 1.8
    b.box("Steel", (fx - 1.2, cy - 0.7, MID), (fx + 1.2, cy + 0.7, MID + 0.9), bevel=0.05)
    b.box("Oil", (fx - 1.05, cy - 0.55, MID + 0.8), (fx + 1.05, cy + 0.55, MID + 0.86))
    b.box("Steel", (fx - 0.8, cy - 1.2, MID + 1.0), (fx + 0.2, cy - 0.3, MID + 1.15))  # 건져 둔 바구니 바닥
    for i in range(6):
        b.sphere("Fried", 0.2, (fx - 0.65 + (i % 3) * 0.3, cy - 0.95 + (i // 3) * 0.32, MID + 1.25), scale=(2.0, 0.55, 0.5), seg=10, rings=6)
    b.tube("Steel", [(fx + 0.2, cy - 0.75, MID + 1.1), (fx + 1.0, cy - 0.75, MID + 1.6)], 0.05, res=1)
    # 떡볶이 냄비 (넓은 철판 냄비) + 김
    px = (WIN_X0 + WIN_X1) / 2 - 2.4
    b.lathe("Steel", [(1.5, 0.0), (1.6, 0.1), (1.6, 0.7), (1.7, 0.75)], (px, cy, MID), segs=28)
    b.cyl("Sauce", 1.5, 0.12, (px, cy, MID + 0.6), verts=28)
    for i in range(9):
        a = rng.uniform(0, 2 * math.pi)
        d = rng.uniform(0.2, 1.1)
        b.cyl("RiceCake", 0.16, 0.9, (px + d * math.cos(a), cy + d * math.sin(a), MID + 0.72), rot=(0, 90, rng.uniform(0, 180)), verts=8)
    for k in range(3):
        b.sphere("Steam", 0.35 + 0.1 * k, (px + 0.2 * k, cy, MID + 1.3 + k * 0.55), scale=(1, 1, 0.75), seg=10, rings=6)
    # 빙어 바구니 (판매대 밖쪽 판 위)
    kx = WIN_X1 - 1.4
    ky = y0 - 0.75
    b.lathe("Basket", [(0.75, 0.0), (0.85, 0.05), (1.0, 0.5), (1.05, 0.55)], (kx, ky, MID + 0.2), segs=20)
    b.torus("Basket", 1.02, 0.06, (kx, ky, MID + 0.75), major=20, minor=5)
    for i in range(7):
        a = i * 2 * math.pi / 7
        b.sphere("Smelt", 0.24, (kx + 0.45 * math.cos(a), ky + 0.45 * math.sin(a), MID + 0.7), scale=(2.0, 0.6, 0.6), seg=10, rings=6)
    # 빙어튀김 접시 (판매대 밖)
    b.cyl("Bowl", 0.7, 0.1, (WIN_X0 + 1.6, y0 - 0.75, MID + 0.27), verts=20)
    for i in range(4):
        b.sphere("Fried", 0.2, (WIN_X0 + 1.3 + i * 0.2, y0 - 0.75 + (i % 2) * 0.22, MID + 0.42), scale=(2.0, 0.55, 0.5), seg=10, rings=6)

    # --- 주인 (겨울옷). 가게 안 창 뒤에 서 있다
    nx, ny = 1.9, y0 + 2.6
    feet = FLOOR_Z + 1.0  # 가게 안 디딤판 위에 서서 판매대 위로 상체가 보인다
    b.box("Wood", (nx - 1.2, ny - 0.8, FLOOR_Z), (nx + 1.2, ny + 0.8, feet), bevel=0.05)
    b.box("Jacket", (nx - 0.55, ny - 0.4, feet), (nx + 0.55, ny + 0.4, feet + 1.9), bevel=0.15)  # 다리(긴 패딩)
    b.sphere("Jacket", 1.0, (nx, ny, feet + 2.8), scale=(1.0, 0.75, 1.05), seg=18, rings=10)       # 몸통(통통한 패딩)
    b.box("Apron", (nx - 0.62, ny - 0.82, feet + 1.6), (nx + 0.62, ny - 0.6, feet + 3.2), bevel=0.08)
    b.torus("Scarf", 0.55, 0.22, (nx, ny, feet + 3.75), major=18, minor=8)
    b.box("Scarf", (nx + 0.15, ny - 0.75, feet + 2.6), (nx + 0.5, ny - 0.55, feet + 3.6), bevel=0.05)
    head_z = feet + 4.45
    b.sphere("Skin", 0.72, (nx, ny, head_z), scale=(1, 0.95, 0.95), seg=20, rings=12)
    for s in (-1, 1):
        b.sphere("Eye", 0.1, (nx + s * 0.25, ny - 0.66, head_z + 0.05), scale=(1, 0.5, 1.3), seg=8, rings=5)
        b.sphere("Cheek", 0.13, (nx + s * 0.42, ny - 0.58, head_z - 0.2), scale=(1, 0.4, 0.7), seg=8, rings=5)
        b.sphere("Jacket", 0.32, (nx + s * 1.0, ny - 0.15, feet + 3.0), scale=(1, 1, 1.4), seg=10, rings=6)  # 어깨
        # 팔: 조리대 위로 뻗는다
        b.tube("Jacket", [(nx + s * 1.0, ny - 0.15, feet + 2.8), (nx + s * 1.1, ny - 1.2, feet + 2.4)], 0.3)
        b.sphere("Skin", 0.22, (nx + s * 1.1, ny - 1.35, feet + 2.4), seg=8, rings=5)
    smile = [(nx - 0.22 + 0.44 * k / 6, ny - 0.69, head_z - 0.25 - 0.08 * math.sin(math.pi * k / 6)) for k in range(7)]
    b.tube("Eye", smile, 0.035, res=1)
    b.sphere("Beanie", 0.76, (nx, ny, head_z + 0.25), scale=(1, 1, 0.7), seg=18, rings=10)
    b.torus("Apron", 0.7, 0.14, (nx, ny, head_z + 0.2), major=18, minor=6)
    b.sphere("Apron", 0.22, (nx, ny, head_z + 0.85), seg=10, rings=6)

    # --- 빨간 둥근 의자 두 개 (판매대 앞)
    for x in (WIN_X0 + 2.5, WIN_X1 - 2.5):
        sy = y0 - 3.8
        b.cyl("StoolRed", 0.85, 0.3, (x, sy, 2.4), verts=20)
        for k in range(3):
            a = k * 2 * math.pi / 3
            b.tube("Steel", [(x + 0.5 * math.cos(a), sy + 0.5 * math.sin(a), 2.3), (x + 0.75 * math.cos(a), sy + 0.75 * math.sin(a), 0.0)], 0.07, res=1)
        b.torus("Steel", 0.6, 0.05, (x, sy, 0.9), major=16, minor=4)

    return b.finish()


def _rot_to(v):
    """기본 원기둥(Z축)을 방향 v로 돌리는 오일러 각(도)"""
    q = Vector((0, 0, 1)).rotation_difference(v.normalized())
    e = q.to_euler()
    return (math.degrees(e.x), math.degrees(e.y), math.degrees(e.z))


# ================================================================ 저장·미리보기
def export(objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_DIR, NAME + ".blend"))
    bpy.ops.export_scene.fbx(
        filepath=os.path.join(OUT_DIR, NAME + ".fbx"),
        use_selection=True,
        axis_forward="-Z",
        axis_up="Y",
        apply_unit_scale=True,
        apply_scale_options="FBX_SCALE_NONE",
        mesh_smooth_type="FACE",
        object_types={"MESH"},
    )
    colors = {k: list(v) for k, v in COLORS.items()}
    with open(os.path.join(OUT_DIR, NAME + "_colors.json"), "w") as f:
        json.dump({"colors": colors, "materials": MATERIAL}, f, indent=1)
    worst = 0
    for o in objs:
        tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
        worst = max(worst, tris)
        if tris > 10000:
            print(f"  [주의] {o.name}: 삼각형 {tris} (Roblox 메시 한 개 상한에 가깝다)")
    print(f"[{NAME}] 물체 {len(objs)}개, 가장 큰 메시 삼각형 {worst}개")
    lo = Vector((1e9,) * 3)
    hi = Vector((-1e9,) * 3)
    for o in objs:
        for v in o.data.vertices:
            for i in range(3):
                lo[i] = min(lo[i], v.co[i])
                hi[i] = max(hi[i], v.co[i])
    print(f"[{NAME}] 크기 x {lo.x:.2f}~{hi.x:.2f}, y {lo.y:.2f}~{hi.y:.2f}, z {lo.z:.2f}~{hi.z:.2f}")


def render(objs):
    world = bpy.data.worlds.new("w")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.62, 0.8, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.8
    ground = bpy.data.meshes.new("ground")
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=60)
    bm.to_mesh(ground)
    g = bpy.data.objects.new("ground", ground)
    gm = bpy.data.materials.new("snow")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.86, 0.89, 0.96, 1)
    g.data.materials.append(gm)
    scene.collection.objects.link(g)
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 3.0
    so = bpy.data.objects.new("sun", sun)
    so.rotation_euler = (math.radians(50), math.radians(10), math.radians(-35))
    scene.collection.objects.link(so)
    scene.view_settings.view_transform = "Standard"
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 32
    scene.cycles.device = "CPU"
    scene.render.resolution_x = 900
    scene.render.resolution_y = 700
    cam_data = bpy.data.cameras.new("cam")
    cam_data.lens = 35
    cam = bpy.data.objects.new("cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    shots = {
        "preview": ((-14, -30, 13), (0.5, -1, 6.5)),
        "counter": ((2, -15, 5.2), (0, 0, 6.2)),
        "back": ((18, 26, 14), (1, 0, 6)),
    }
    for shot, (loc, look) in shots.items():
        cam.location = loc
        cam.rotation_euler = (Vector(look) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(OUT_DIR, f"{NAME}_{shot}.png")
        bpy.ops.render.render(write_still=True)


clear_scene()
objs = make_truck()
export(objs)
if RENDER:
    render(objs)
print("완료:", OUT_DIR)
