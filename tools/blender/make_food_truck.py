"""빙어 체험 존의 포장마차 트럭(FoodTruck)을 만든다. 떡볶이·빙어튀김을 파는 한국 겨울 축제 푸드트럭.

모양 기준: 사용자가 준 푸드트럭 그림(빨강·흰색 트럭, 파란 기와 차양, 지붕 위 큰 국수 그릇과 젓가락, 빨간 등,
옆 판매대와 의자)을 떡볶이 버전으로 바꿨다.
  - 지붕 위: 큰 떡볶이 그릇 (빨간 양념, 가래떡, 어묵 꼬치, 삶은 달걀, 파, 젓가락이 떡을 집고 있다) + 김
  - 옆(판매 창): 파란 기와 차양, 빨간 등 두 개(차양 양 끝만. 앉은 손님 시야를 가리지 않게), 전구 줄, "포장마차" 간판
  - 가게 안: 사용자가 준 분식 트럭 사진처럼 스테인리스 줄무늬 철판 벽, 형광등, 노란 메뉴 현수막·메뉴판, 음료 냉장고,
    조리대(튀김기, 떡볶이 철판, 어묵 국물 통, 빙어꼬치 굽는 판). 눈부시지 않게 빛나는 재질은 전조등만 쓴다
  - Creator Store 음식 소품 자리는 비워 둔다 (tools/deploy/place_food_truck.luau의 PROPS)
  - 안: 주인이 서는 디딤판 (주인은 게임이 Roblox NPC로 세운다: src/server/FoodService.luau)
  - 앞: 빨간 둥근 높은 의자 세 개 (앉으면 요리를 앞에 놓고 먹는다)

단위는 스터드. 판매 창이 Blender의 -Y(Front)를 본다 → Roblox의 -Z. 트럭 길이는 X(운전석이 +X), 바닥 z = 0.
FBX로 들이면 Roblox x = -Blender x 가 된다 (운전석이 Roblox의 -X 쪽).
- 색마다 물체 하나: FoodTruck_<색 이름>. 색·재질은 FoodTruck_colors.json (tools/deploy/place_food_truck.luau가 칠한다).
- 크기 되찾기: Roblox가 FBX를 들일 때 크기를 바꾸므로 FoodTruck_Chassis(차대 상자 하나)의 길이 CHASSIS_L로 되돌린다.

실행:
  python tools/blender/make_food_truck.py -- <저장할 폴더> [--render]
출력: FoodTruck.fbx, FoodTruck.blend, FoodTruck_colors.json, (--render면) FoodTruck_preview.png, FoodTruck_counter.png, FoodTruck_back.png, FoodTruck_seat.png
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
STOOL_XS = (-4.4, -1.2, 2.0)   # 판매대 앞 의자 세 개 (가운데 x). 2.0은 주인(1.9) 바로 앞
STOOL_Y = -6.75                # 의자 가운데 y (판매대 바깥 끝 -5.25에서 1.5)
STOOL_TOP = 3.4                # 의자 윗면 높이 (판매대 윗면 4.85)

COLORS = {
    "Red": (214, 40, 44),          # 트럭 아래쪽·지붕 테두리
    "White": (246, 244, 238),      # 트럭 위쪽
    "SteelWall": (150, 156, 164),  # 가게 안 벽: 스테인리스 줄무늬 철판 (DiamondPlate)
    "Ceiling": (64, 66, 72),       # 가게 안 천장
    "Tube": (232, 238, 236),       # 형광등 (빛나지 않는 흰 관. 빛은 place_food_truck.luau의 InsideLight)
    "MenuYellow": (255, 204, 40),  # 노란 메뉴 현수막·메뉴판
    "MenuInk": (36, 30, 30),       # 메뉴 글자 (검정)
    "Fridge": (46, 50, 58),        # 음료 냉장고 틀
    "Soju": (70, 170, 100),        # 초록 병
    "CanRed": (210, 44, 44),
    "CanBlue": (44, 96, 200),
    "CanYellow": (240, 196, 44),
    "Broth": (196, 150, 90),       # 어묵 국물
    "Grill": (40, 40, 44),         # 꼬치 굽는 판
    "Glazed": (170, 80, 30),       # 양념 바른 빙어꼬치
    "Bucket": (206, 34, 34),       # 빨간 양동이
    "Sunflower": (252, 200, 30),
    "SunCenter": (96, 58, 22),
    "Stem": (64, 130, 52),
    "Napkin": (248, 248, 244),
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
    "Tteok": (240, 132, 84),       # 철판 떡볶이 떡 (양념 바탕과 구별되게 조금 밝게)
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
    "StoolRed": (220, 50, 50),
}
# 가게 안이 눈부시지 않게 빛나는(Neon) 재질은 전조등만 쓴다. 전구·형광등은 색만 밝다
MATERIAL = {"Glass": "Glass", "Light": "Neon", "Steel": "Metal", "Hub": "Metal", "Oil": "Glass",
            "SteelWall": "DiamondPlate", "Ceiling": "Metal", "Fridge": "Metal", "Grill": "Metal", "Soju": "Glass"}
EMIT = {"Light": 2.0}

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
    # 가게 안: 스테인리스 줄무늬 철판 벽(뒤·양 끝), 어두운 천장, 나무 바닥 (레퍼런스 분식 트럭처럼)
    IN = BODY_TOP - 0.4
    b.box("SteelWall", (BODY_X0 + T, y1 - T - 0.05, FLOOR_Z), (BODY_X1 - T, y1 - T, IN))
    b.box("SteelWall", (BODY_X0 + T, y0 + T, FLOOR_Z), (BODY_X0 + T + 0.05, y1 - T, IN))
    b.box("SteelWall", (BODY_X1 - T - 0.05, y0 + T, FLOOR_Z), (BODY_X1 - T, y1 - T, IN))
    b.box("Ceiling", (BODY_X0 + T, y0 + T, IN - 0.06), (BODY_X1 - T, y1 - T, IN))
    b.box("Wood", (BODY_X0 + T, y0 + T, FLOOR_Z), (BODY_X1 - T, y1 - T, FLOOR_Z + 0.1))
    # 형광등 두 줄 (천장에 붙은 흰 관과 받침)
    for ty in (-1.2, 1.4):
        b.box("Steel", (-5.2, ty - 0.18, IN - 0.14), (3.2, ty + 0.18, IN - 0.06))
        b.cyl("Tube", 0.09, 8.0, (-1.0, ty, IN - 0.24), rot=(0, 90, 0), verts=10)
    # 뒤 벽: 양념 선반과 노란 메뉴판 넷
    b.box("Steel", (-6.0, y1 - 0.9, 6.1), (1.0, y1 - T, 6.2))
    for i in range(8):
        x = -5.6 + i * 0.85
        color = ("SignInk", "Yolk", "Onion", "Napkin")[i % 4]
        b.cyl(color, 0.2, 0.6, (x, y1 - 0.55, 6.5), verts=10)
    for i, word in enumerate(("떡볶이", "튀김", "어묵", "빙어탕")):
        mx0 = -6.4 + i * 2.35
        b.box("MenuYellow", (mx0, y1 - T - 0.12, 6.75), (mx0 + 2.15, y1 - T - 0.06, 7.75))
        b.text("SignInk", word, 0.55, 0.05, (mx0 + 1.075, y1 - T - 0.14, 7.25), rot=(90, 0, 0))
    # 음료 냉장고 (왼쪽 뒤 구석): 어두운 틀, 유리문, 선반마다 초록 병·캔
    fx0, fx1 = BODY_X0 + T + 0.08, BODY_X0 + 2.2
    fy0, fy1 = y1 - T - 1.6, y1 - T - 0.02
    b.box("Fridge", (fx0, fy0, FLOOR_Z + 0.1), (fx1, fy1, 7.6), bevel=0.05)
    b.box("Steel", (fx0 + 0.15, fy0 - 0.02, FLOOR_Z + 0.4), (fx1 - 0.15, fy0 + 0.05, 7.3))   # 안쪽 밝은 면
    b.box("Glass", (fx0 + 0.1, fy0 - 0.1, FLOOR_Z + 0.35), (fx1 - 0.1, fy0 - 0.04, 7.35))
    for k, z in enumerate((2.3, 3.5, 4.7, 5.9)):
        b.box("Fridge", (fx0 + 0.15, fy0 + 0.05, z - 0.05), (fx1 - 0.15, fy1 - 0.1, z))
        for n in range(5):
            x = fx0 + 0.35 + n * 0.33
            if k % 2 == 0:
                b.cyl("Soju", 0.12, 0.6, (x, fy0 + 0.35, z + 0.3), verts=10)
                b.cyl("Soju", 0.05, 0.25, (x, fy0 + 0.35, z + 0.72), verts=8)
            else:
                b.cyl(("CanRed", "CanBlue", "CanYellow")[n % 3], 0.12, 0.45, (x, fy0 + 0.35, z + 0.23), verts=10)
    b.box("MenuYellow", (fx0 + 0.1, fy0 - 0.06, 7.0), (fx1 - 0.1, fy0 - 0.02, 7.3))
    # 안쪽 조리대 (창 아래, 가게 안)
    b.box("Steel", (WIN_X0, y0 + T, MID + 0.15), (WIN_X1, y0 + 2.0, MID + 0.3), bevel=0.03)
    b.box("Steel", (WIN_X0, y0 + 1.8, FLOOR_Z), (WIN_X1, y0 + 2.0, MID + 0.3))

    # 노란 메뉴 현수막: 판매 창 위쪽 안에 가로로 건다 (주인 머리 위, 앉은 손님 눈에 보이는 높이)
    b.box("MenuYellow", (WIN_X0 + 0.1, y0 + T + 0.02, 7.85), (WIN_X1 - 0.1, y0 + T + 0.08, 8.5))
    for i, word in enumerate(("떡볶이", "빙어튀김", "빙어꼬치", "빙어탕", "어묵")):
        x = WIN_X0 + 1.2 + i * 2.2
        b.text("SignInk" if i % 2 == 0 else "MenuInk", word, 0.42, 0.04, (x, y0 + T + 0.0, 8.17), rot=(90, 0, 0))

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

    # --- 빨간 등 두 개: 차양 양 끝 기둥 옆에만 짧게 단다 (의자에 앉은 손님 시야를 가리지 않게)
    for x in (ax0 + 0.4, ax1 - 0.4):
        top = z_out - 0.1
        lx, ly = x, out_y + 0.75
        b.cyl("Wire", 0.03, 0.25, (lx, ly, top - 0.12), verts=6)
        b.sphere("Lantern", 0.45, (lx, ly, top - 0.65), scale=(1, 1, 0.82), seg=18, rings=10)
        for dz in (-0.34, 0.34):
            b.cyl("Gold", 0.23, 0.1, (lx, ly, top - 0.65 + dz), verts=12)
        b.cyl("Gold", 0.05, 0.25, (lx, ly, top - 1.15), verts=6)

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
            b.sphere("Bulb", 0.1, (p[0], p[1], p[2] - 0.13), seg=8, rings=5)

    # --- 간판: 지붕 앞 끝에 서 있는 노란 판 "포장마차"
    sx0, sx1 = BODY_X0 + 0.4, BODY_X1 - 0.4
    sz0, sz1 = BODY_TOP + 0.1, BODY_TOP + 1.9
    b.box("Wood", (sx0 - 0.2, y0 + 0.1, sz0 - 0.1), (sx1 + 0.2, y0 + 0.5, sz1 + 0.15), bevel=0.06)
    b.box("SignBoard", (sx0, y0 + 0.02, sz0 + 0.05), (sx1, y0 + 0.12, sz1), bevel=0.04)
    mx, mz = (sx0 + sx1) / 2, (sz0 + sz1) / 2 - 0.05
    for face_y, rot in ((y0 - 0.02, (90, 0, 0)), (y0 + 0.62, (90, 0, 180))):
        b.text("SignInk", "포장마차", 1.45, 0.12, (mx, face_y, mz), rot=rot)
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

    # --- 가게 안 조리대 (창 바로 안쪽): 튀김기 · 떡볶이 철판 · 어묵 국물 · 빙어꼬치 굽는 판
    #     Creator Store 모델을 놓는 자리는 비워 둔다 (place_food_truck.luau의 PROPS):
    #     조리대 오른쪽 끝(x 3.2~4.4) 찌개 냄비, 어묵 통 오른쪽 어묵 꼬치 둘, 굽는 판 오른쪽 미트볼 꼬치 둘,
    #     판매대 오른쪽 끝 떡볶이 그릇, 왼쪽 끝 통의 핫도그 셋
    #     김(연기)은 메시로 만들지 않는다 (시야를 가려서). place_food_truck.luau의 파티클만 쓴다
    cy = y0 + 1.05
    TOPZ = MID + 0.3  # 조리대를 판매대보다 조금 높여 앉은 손님에게 음식이 보이게
    # 튀김기: 스테인리스 통 + 기름 + 건져 둔 철망 바구니의 빙어튀김
    fx = WIN_X0 + 1.1
    b.box("Steel", (fx - 0.85, cy - 0.65, TOPZ), (fx + 0.85, cy + 0.65, TOPZ + 0.6), bevel=0.04)
    b.box("Oil", (fx - 0.72, cy - 0.52, TOPZ + 0.5), (fx + 0.72, cy + 0.52, TOPZ + 0.56))
    b.box("Steel", (fx - 0.6, cy - 0.5, TOPZ + 0.62), (fx + 0.2, cy + 0.2, TOPZ + 0.7))
    for i in range(6):
        b.sphere("Fried", 0.17, (fx - 0.45 + (i % 3) * 0.25, cy - 0.3 + (i // 3) * 0.28, TOPZ + 0.78), scale=(2.0, 0.55, 0.5), seg=10, rings=6)
    b.tube("Steel", [(fx + 0.2, cy - 0.15, TOPZ + 0.66), (fx + 0.8, cy - 0.15, TOPZ + 1.0)], 0.04, res=1)
    # 떡볶이 철판: 앞으로 살짝 기운 넓은 사각 철판에 빨간 떡볶이와 어묵, 국자
    tx0, tx1 = -4.3, -1.5
    # 뒤를 들어 손님 쪽으로 기울인다
    tilt = Matrix.Translation((0, cy, TOPZ)) @ Matrix.Rotation(math.radians(18), 4, "X") @ Matrix.Translation((0, -cy, -TOPZ))
    tray = [b.box("Steel", (tx0, cy - 0.75, TOPZ), (tx1, cy + 0.75, TOPZ + 0.08))]
    for s_ in (-1, 1):
        wall_h = 0.14 if s_ < 0 else 0.4  # 손님 쪽 턱은 낮게 (안의 떡볶이가 보이게)
        tray.append(b.box("Steel", (tx0, cy + s_ * 0.75 - 0.05, TOPZ), (tx1, cy + s_ * 0.75 + 0.05, TOPZ + wall_h)))
        tray.append(b.box("Steel", ((tx0 if s_ < 0 else tx1) - 0.05, cy - 0.75, TOPZ), ((tx0 if s_ < 0 else tx1) + 0.05, cy + 0.75, TOPZ + 0.4)))
    tray.append(b.box("Sauce", (tx0 + 0.05, cy - 0.7, TOPZ + 0.08), (tx1 - 0.05, cy + 0.7, TOPZ + 0.26)))
    for i in range(34):
        x = rng.uniform(tx0 + 0.25, tx1 - 0.25)
        y = rng.uniform(cy - 0.55, cy + 0.55)
        tray.append(b.cyl("Tteok", 0.12, 0.55, (x, y, TOPZ + 0.32), rot=(0, 90, rng.uniform(0, 180)), verts=8))
    for i in range(7):
        x = rng.uniform(tx0 + 0.3, tx1 - 0.3)
        y = rng.uniform(cy - 0.5, cy + 0.5)
        tray.append(b.box("FishCake", (x - 0.28, y - 0.2, TOPZ + 0.29), (x + 0.28, y + 0.2, TOPZ + 0.33)))
    for i in range(10):
        tray.append(b.torus("Onion", 0.07, 0.025, (rng.uniform(tx0 + 0.3, tx1 - 0.3), rng.uniform(cy - 0.5, cy + 0.5), TOPZ + 0.38), major=8, minor=4))
    for o in tray:
        o.data.transform(tilt)
    b.sphere("Steel", 0.22, (tx1 - 0.6, cy + 0.2, TOPZ + 0.42), scale=(1, 1, 0.5), seg=12, rings=6)       # 국자
    b.tube("Steel", [(tx1 - 0.6, cy + 0.2, TOPZ + 0.45), (tx1 - 0.2, cy + 0.6, TOPZ + 1.3)], 0.035, res=1)
    # 어묵 국물: 긴 사각 통에 꼬치 어묵이 비스듬히 꽂혀 있다
    ox0, ox1 = -1.3, 0.5
    b.box("Steel", (ox0, cy - 0.6, TOPZ), (ox1, cy + 0.6, TOPZ + 0.55), bevel=0.03)
    b.box("Broth", (ox0 + 0.08, cy - 0.52, TOPZ + 0.45), (ox1 - 0.08, cy + 0.52, TOPZ + 0.5))
    for k in range(4):  # 오른쪽 두 자리는 Creator Store 어묵 꼬치 (PROPS)
        x = ox0 + 0.25 + k * 0.27
        base = Vector((x, cy - 0.1 + (k % 2) * 0.2, TOPZ + 0.45))
        top = base + Vector((0.0, 0.35, 0.9))
        b.tube("Skewer", [tuple(base - Vector((0, 0.1, 0.25))), tuple(top + Vector((0, 0.08, 0.2)))], 0.025, res=1)
        for n in range(3):
            c = base.lerp(top, 0.2 + n * 0.3)
            sheet = b.box("FishCake", (-0.12, -0.02, -0.08), (0.12, 0.02, 0.08), bevel=0.015)
            sheet.data.transform(Matrix.Translation(c) @ Matrix.Rotation(math.radians(-20 if n % 2 else 20), 4, "Z") @ Matrix.Rotation(math.radians(-22), 4, "X"))
    # 빙어꼬치 굽는 판: 낮은 검은 판 위 쇠살, 양념 바른 빙어꼬치가 줄지어 있다 (주인 바로 앞, 낮게)
    gx0, gx1 = 0.8, 3.0
    b.box("Grill", (gx0, cy - 0.6, TOPZ), (gx1, cy + 0.6, TOPZ + 0.3), bevel=0.03)
    for k in range(9):
        y = cy - 0.5 + k * 0.125
        b.box("Steel", (gx0 + 0.08, y - 0.015, TOPZ + 0.3), (gx1 - 0.08, y + 0.015, TOPZ + 0.33))
    for k in range(3):  # 오른쪽 두 자리는 Creator Store 미트볼 꼬치 (PROPS)
        x = gx0 + 0.3 + k * 0.4
        b.tube("Skewer", [(x, cy - 0.85, TOPZ + 0.4), (x, cy + 0.45, TOPZ + 0.4)], 0.02, res=1)
        for n in range(3):
            b.sphere("Glazed", 0.17, (x, cy - 0.35 + n * 0.3, TOPZ + 0.42), scale=(0.45, 1.6, 0.45), seg=10, rings=6)

    # --- 판매대 위 (손님 쪽): 의자 앞 접시 자리(Blender x -4.4·-1.2·2.0)는 비우고 사이에 젓가락 통·휴지 상자
    for x in (-2.8, 0.4):
        b.cyl("Steel", 0.16, 0.45, (x, y0 - 1.1, MID + 0.42), verts=12)
        for n in range(7):
            a = n * 2 * math.pi / 7
            b.cyl("Wood", 0.02, 0.8, (x + 0.07 * math.cos(a), y0 - 1.1 + 0.07 * math.sin(a), MID + 0.75), verts=6)
    b.box("Napkin", (3.45, y0 - 1.4, MID + 0.2), (3.85, y0 - 1.05, MID + 0.45), bevel=0.03)
    # 핫도그 꽂는 통 (왼쪽 끝). 핫도그는 Creator Store 모델 (PROPS)
    b.lathe("Steel", [(0.2, 0.0), (0.22, 0.02), (0.24, 0.5), (0.25, 0.52)], (-6.1, y0 - 0.75, MID + 0.2), segs=16)
    b.cyl("Wood", 0.22, 0.04, (-6.1, y0 - 0.75, MID + 0.6), verts=16)

    # --- 빨간 양동이와 해바라기 (트럭 왼쪽 앞 땅), 엎어 쌓은 양동이 (오른쪽 운전석 옆)
    bx_, by_ = BODY_X0 - 0.2, y0 - 1.2
    b.lathe("Bucket", [(0.45, 0.0), (0.5, 0.05), (0.6, 0.9), (0.62, 0.95)], (bx_, by_, 0), segs=20)
    b.cyl("Wood", 0.55, 0.05, (bx_, by_, 0.8), verts=20)
    for k, (dx, dy, h) in enumerate(((0.0, 0.0, 3.6), (0.25, 0.15, 3.0), (-0.22, 0.1, 3.3))):
        top = (bx_ + dx * 2, by_ + dy * 2 - 0.3, h)
        b.tube("Stem", [(bx_ + dx, by_ + dy, 0.8), top], 0.05, res=1)
        b.cyl("Sunflower", 0.42, 0.06, top, rot=(70, 0, 0), verts=16)
        b.cyl("SunCenter", 0.2, 0.1, (top[0], top[1] - 0.03, top[2]), rot=(70, 0, 0), verts=12)
    for k in range(3):
        b.lathe("Bucket", [(0.62, 0.0), (0.6, 0.05), (0.5, 0.9), (0.45, 0.95)], (BODY_X1 + 0.6, y0 - 0.9, k * 0.22), segs=20)

    # --- 주인이 서는 디딤판. 주인은 Blender로 만들지 않고 게임이 Roblox NPC로 세운다
    #     (src/server/FoodService.luau, 자리 VendorNpcSpot = place_food_truck.luau)
    nx, ny = 1.9, y0 + 2.6
    feet = FLOOR_Z + 1.0  # 디딤판 위에 서서 판매대 위로 상체가 보인다
    b.box("Wood", (nx - 1.2, ny - 0.8, FLOOR_Z), (nx + 1.2, ny + 0.8, feet), bevel=0.05)

    # --- 빨간 둥근 의자 세 개 (판매대 앞, 앉으면 판매대에 팔을 올릴 수 있는 높은 의자)
    #     자리는 STOOL_XS·STOOL_Y·STOOL_TOP. place_food_truck.luau가 같은 자리에 Seat(FoodSeat)를 얹는다
    for x in STOOL_XS:
        sy = STOOL_Y
        b.cyl("StoolRed", 0.85, 0.3, (x, sy, STOOL_TOP - 0.15), verts=20)
        for k in range(3):
            a = k * 2 * math.pi / 3
            b.tube("Steel", [(x + 0.5 * math.cos(a), sy + 0.5 * math.sin(a), STOOL_TOP - 0.25), (x + 0.8 * math.cos(a), sy + 0.8 * math.sin(a), 0.0)], 0.07, res=1)
        b.torus("Steel", 0.62, 0.05, (x, sy, 1.2), major=16, minor=4)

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
        "seat": ((-1.2, -6.9, 6.1), (-1.2, 0, 5.6)),   # 가운데 의자에 앉은 손님 눈높이
        "seat_cam": ((-2.6, -10.5, 8.6), (-2.2, 0, 5.2)),   # 앉은 손님 뒤 위의 3인칭 카메라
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
