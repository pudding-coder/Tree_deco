"""크리스마스 마켓 리뉴얼 미리보기 그림 (Blender 렌더). Studio 화면이 아니다.

make_christmas_market.py 로 만든 키트(.blend)와 기존 맵 FBX(별 기둥·가로등·트리)를 불러와,
Studio 배치 스크립트(christmas_market_layout.lua)와 같은 계산으로 맵을 흉내 내 찍는다.
맵 치수는 docs/MAP.md 기본값을 쓴다: 트리 자리 12개(매트 지름 50, 반지름 약 110), 투명벽 = 바깥 자리 + 45.
실제 플레이스의 자리·벽·부스 위치는 다를 수 있다.

실행: python3 tools/blender/render_market_preview.py -- assets/models/map [샘플 수]
출력: <폴더>/previews/*.png
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: E402
import bmesh  # noqa: E402
import json  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import market_kit_lib as K  # noqa: E402
import market_layout as L  # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
KIT_DIR = os.path.abspath(argv[0] if argv else "assets/models/map")
SAMPLES = int(argv[1]) if len(argv) > 1 else 24
ONLY = argv[2].split(",") if len(argv) > 2 else None
REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
MAP_DIR = os.path.join(REPO, "assets", "models", "map")
OUT = os.path.join(KIT_DIR, "previews")
os.makedirs(OUT, exist_ok=True)

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)
scene = bpy.context.scene

# ---------------------------------------------------------------- 맵 치수 (docs/MAP.md 기본값)
COUNT, PAD, SPACING, PHOTO_GAP = 12, 50, 4, 50
TREE_R = ((COUNT - 1) * (PAD + SPACING) + PHOTO_GAP + PAD) / (2 * math.pi)
WALL_R = TREE_R + 45
PHOTO = 0.0  # 포토존 방향(라디안). Roblox 각도 0 = 가운데에서 -Z = Blender +Y
RING_R = TREE_R - PAD / 2 - 8 - 14 / 2
PLAZA_R = 30
STALL_R = PLAZA_R + 14


def bdir(a):  # Roblox 각도 -> Blender 방향
    return Vector((math.sin(a), math.cos(a), 0))


# ---------------------------------------------------------------- 키트 불러오기
kit_json = json.load(open(os.path.join(KIT_DIR, "ChristmasMarketKit.json")))
KIT = {}
for group in kit_json.values():
    for name, e in group.items():
        fp = e["footprint"]
        KIT[name] = {"width": fp[1] - fp[0], "front": -fp[2]}

with bpy.data.libraries.load(os.path.join(KIT_DIR, "ChristmasMarketKit.blend")) as (src, dst):
    dst.objects = list(src.objects)
templates = {}
for o in dst.objects:
    name, part = o.name.split("__")
    templates.setdefault(name, {})[part] = o
GLOWMAT = bpy.data.materials.new("PreviewGlow")
GLOWMAT.use_nodes = True
bsdf = GLOWMAT.node_tree.nodes["Principled BSDF"]
bsdf.inputs["Base Color"].default_value = (*K.rgb("GlowWarm"), 1)
bsdf.inputs["Emission Color"].default_value = (*K.rgb("GlowWarm"), 1)
bsdf.inputs["Emission Strength"].default_value = 6.0

col_main = bpy.data.collections.new("Preview")
scene.collection.children.link(col_main)


def place(name, pos, theta, scale=1.0):
    """모듈 원점을 pos(Blender)에 두고 z축으로 theta 돌린다"""
    made = []
    for part, t in templates[name].items():
        o = t.copy()
        if part == "Glow":
            o.data = t.data.copy()
            o.data.materials.clear()
            o.data.materials.append(GLOWMAT)
        origin = t.location.copy()
        o.matrix_world = (Matrix.Translation(pos) @ Matrix.Rotation(theta, 4, "Z") @ Matrix.Scale(scale, 4)
                          @ Matrix.Translation(-origin) @ t.matrix_basis)  # 씬에 없는 원본은 matrix_world가 갱신되지 않는다
        col_main.objects.link(o)
        made.append(o)
    return made


def face_center_theta(a):
    return -a  # 정면(-Y)이 가운데를 보게 (market_layout.py 설명)


def face_out_theta(a):
    return -a + math.pi


# ---------------------------------------------------------------- 재질
def flat_mat(name, color, rough=0.9, emit=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    if emit:
        b.inputs["Emission Color"].default_value = (*color, 1)
        b.inputs["Emission Strength"].default_value = emit
    return m


SNOW = flat_mat("Snow", K.rgb("Snow"))
SNOW_IN = flat_mat("SnowIn", (0.86, 0.89, 0.95))
PATH = flat_mat("Path", (150 / 255, 108 / 255, 80 / 255))
PLAZA = flat_mat("Plaza", (170 / 255, 92 / 255, 82 / 255))
DIRT = flat_mat("Dirt", (110 / 255, 78 / 255, 52 / 255))
STONE = flat_mat("Stone", (150 / 255, 148 / 255, 145 / 255))


def mesh_obj(name, bm, mat):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    o = bpy.data.objects.new(name, me)
    col_main.objects.link(o)
    return o


def disc(name, r, z, mat, segs=96, thick=0.2, center=(0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r, radius2=r, depth=thick,
                          matrix=Matrix.Translation((center[0], center[1], z - thick / 2)))
    return mesh_obj(name, bm, mat)


def annulus(name, r0, r1, z, mat, segs=128):
    bm = bmesh.new()
    inner, outer = [], []
    for i in range(segs):
        a = 2 * math.pi * i / segs
        inner.append(bm.verts.new((math.cos(a) * r0, math.sin(a) * r0, z)))
        outer.append(bm.verts.new((math.cos(a) * r1, math.sin(a) * r1, z)))
    for i in range(segs):
        j = (i + 1) % segs
        bm.faces.new((inner[i], outer[i], outer[j], inner[j]))
    return mesh_obj(name, bm, mat)


def strip(name, a, r0, r1, w, z, mat):
    d = bdir(a)
    n = Vector((d.y, -d.x, 0))
    bm = bmesh.new()
    pts = [d * r0 + n * w / 2, d * r1 + n * w / 2, d * r1 - n * w / 2, d * r0 - n * w / 2]
    bm.faces.new([bm.verts.new((p.x, p.y, z)) for p in pts])
    return mesh_obj(name, bm, mat)


# ---------------------------------------------------------------- 바닥·길·매트
# Studio 스크립트는 벽 조각 바깥 모서리(안쪽 면 + 두께 4 + 조각 끝 약 0.4)부터 잰다
layout, radii = L.layout(KIT, WALL_R + 4.4, PHOTO)
disc("OuterGround", radii["ground"] + 60, -0.25, SNOW, thick=2)
disc("InnerGround", WALL_R + 6, 0.0, SNOW_IN, thick=2)
annulus("RingPath", RING_R - 7, RING_R + 7, 0.05, PATH)
for k in range(3):
    strip("Spoke%d" % k, PHOTO + k * 2 * math.pi / 3, PLAZA_R - 2, (TREE_R + 30) if k == 0 else RING_R, 12, 0.06, PATH)
disc("Plaza", PLAZA_R, 0.08, PLAZA, thick=0.2)

step = (PAD + SPACING) / TREE_R
first = PHOTO + (PHOTO_GAP + PAD) / 2 / TREE_R
spots = []
for i in range(COUNT):
    a = first + i * step
    p = bdir(a) * TREE_R
    spots.append((a, p))
    disc("Dirt%d" % i, PAD / 2 - 1.6, 0.75, DIRT, thick=0.3, center=(p.x, p.y))
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=48, radius1=PAD / 2, radius2=PAD / 2, depth=0.7,
                          matrix=Matrix.Translation((p.x, p.y, 0.35)))
    mesh_obj("Rim%d" % i, bm, STONE)

# ---------------------------------------------------------------- 기존 에셋 (트리·별 기둥·가로등)
COLORS = {"Coal": (24, 24, 28), "Cream": (246, 241, 231), "GlowWarm": (255, 213, 138), "Gold": (238, 196, 119),
          "Green": (43, 155, 92), "GreenDark": (32, 107, 74), "Iron": (39, 43, 55), "Snow": (244, 248, 255),
          "Stone": (142, 128, 135), "Wood": (139, 85, 46), "WoodDark": (95, 55, 26), "Foliage": (40, 110, 70),
          "Bark": (95, 60, 35)}


def import_fbx(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=path)
    objs = [o for o in bpy.data.objects if o not in before]
    for o in objs:
        if o.type != "MESH":
            continue
        key = o.name.split("_")[-1].split(".")[0]
        if o.name.startswith("StarPole"):
            continue  # 별 기둥은 그림 색 그대로
        if key in COLORS or (o.data.materials and o.data.materials[0].name.split(".")[0] in COLORS):
            k = key if key in COLORS else o.data.materials[0].name.split(".")[0]
            emit = 4.0 if k.startswith("Glow") else 0
            o.data.materials.clear()
            o.data.materials.append(flat_mat(k, tuple(c / 255 for c in COLORS[k]), emit=emit))
    for o in objs:
        for c in o.users_collection:
            c.objects.unlink(o)
        col_main.objects.link(o)
    return objs


pole = import_fbx(os.path.join(MAP_DIR, "StarPole.fbx"))
tree = [o for o in import_fbx(os.path.join(REPO, "assets", "models", "ChristmasTree.fbx")) if o.name != "Cube"]
for o in list(bpy.data.objects):
    if o.name.startswith("Cube") and o.type == "MESH" and o not in tree and o.name not in [x.name for x in pole]:
        bpy.data.objects.remove(o)
orn_cols = [flat_mat("Orn%d" % i, K.rgb(c), rough=0.3) for i, c in enumerate(("Red", "Gold", "Cream", "Purple", "Pink"))]
bulb_mat = flat_mat("TreeBulb", K.rgb("GlowWarm"), emit=5)
for i, (a, p) in enumerate(spots):
    for t in tree:
        o = t.copy()
        o.matrix_world = Matrix.Translation((p.x, p.y, 0.3)) @ Matrix.Scale(2.8, 4) @ t.matrix_world
        col_main.objects.link(o)
    # 유저가 꾸민 트리 느낌: 오너먼트 몇 개
    for k in range(10 + i % 4):
        h = 3 + (k * 1.37) % 11
        rr = (16 - h) / 16 * 6.2 + 0.4
        ang = k * 2.39 + i
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=8, v_segments=6, radius=0.75,
                                  matrix=Matrix.Translation((p.x + math.cos(ang) * rr, p.y + math.sin(ang) * rr, h + 0.3)))
        mesh_obj("Orn", bm, bulb_mat if k % 3 == 0 else orn_cols[(k + i) % 5])
for t in tree:
    bpy.data.objects.remove(t)
lamp = import_fbx(os.path.join(MAP_DIR, "LampPost.fbx"))
for k in range(12):
    a = PHOTO + (k + 0.5) * 2 * math.pi / 12
    p = bdir(a) * (RING_R - 7 - 2.5)
    for t in lamp:
        o = t.copy()
        o.matrix_world = Matrix.Translation((p.x, p.y, 0)) @ t.matrix_world
        col_main.objects.link(o)
    lt = bpy.data.lights.new("LampLight", "POINT")
    lt.energy = 900
    lt.color = K.rgb("GlowWarm")
    lo = bpy.data.objects.new("LampLight", lt)
    lo.location = (p.x, p.y, 11.5)
    col_main.objects.link(lo)
for t in lamp:
    bpy.data.objects.remove(t)

# ---------------------------------------------------------------- 리뉴얼 배치 (Studio 스크립트와 같은 계산)
for name, a, r, s, row in layout:
    place(name, bdir(a) * r, face_center_theta(a), s)
stall_pos = {}
for nm, off in (("Stall_Roulette", math.pi), ("Stall_Potion", math.pi / 3), ("Stall_Upgrade", -math.pi / 3)):
    a = PHOTO + off
    p = bdir(a) * STALL_R
    stall_pos[nm] = (a, p)
    place(nm, p, face_out_theta(a))
    lt = bpy.data.lights.new("StallLight", "POINT")
    lt.energy = 1500
    lt.color = K.rgb("GlowWarm")
    lo = bpy.data.objects.new("StallLight", lt)
    lo.location = p + bdir(a) * 6 + Vector((0, 0, 7))
    col_main.objects.link(lo)
a, p = stall_pos["Stall_Roulette"]
place("RouletteMachine", p + bdir(a) * 2.6 + Vector((0, 0, 1.2)), face_out_theta(a))  # Machine 자리 (정면 쪽 2.6, 받침 위 1.2)
pa = bdir(PHOTO) * (TREE_R + 4)
place("WreathArch", pa, face_center_theta(PHOTO))
side = Vector((math.cos(PHOTO), -math.sin(PHOTO), 0))
place("GiftStack", pa + side * 15 - bdir(PHOTO) * 2, face_center_theta(PHOTO) + 0.4)
place("GiftStack", pa - side * 15 - bdir(PHOTO) * 1, face_center_theta(PHOTO) - 0.3, 0.8)
place("Snowman_A", pa - side * 20 + bdir(PHOTO) * 2, face_center_theta(PHOTO) + 0.2)
lt = bpy.data.lights.new("ArchLight", "POINT")
lt.energy = 1500
lt.color = K.rgb("GlowWarm")
lo = bpy.data.objects.new("ArchLight", lt)
lo.location = pa - bdir(PHOTO) * 6 + Vector((0, 0, 9))
col_main.objects.link(lo)

# 사람 크기 비교용 (키 5)
avatar_mat = flat_mat("Avatar", K.rgb("Navy"))


def avatar(p, face_a):
    bm = bmesh.new()
    rot = Matrix.Rotation(face_center_theta(face_a), 4, "Z")
    for pos, size in (((0, 0, 1), (0.9, 0.9, 2)), ((0, 0, 3), (2, 1, 2)), ((0, 0, 4.6), (1.1, 1.1, 1.1))):
        bmesh.ops.create_cube(bm, size=1, matrix=Matrix.Translation(p) @ rot @ Matrix.Translation(pos) @ Matrix.Diagonal((*size, 1)))
    return mesh_obj("Avatar", bm, avatar_mat)


# ---------------------------------------------------------------- 하늘·빛
world = bpy.data.worlds.new("Dusk")
scene.world = world
world.use_nodes = True
nt = world.node_tree
nt.nodes.clear()
tc = nt.nodes.new("ShaderNodeTexCoord")
sep = nt.nodes.new("ShaderNodeSeparateXYZ")
ramp = nt.nodes.new("ShaderNodeValToRGB")
bg = nt.nodes.new("ShaderNodeBackground")
outn = nt.nodes.new("ShaderNodeOutputWorld")
nt.links.new(tc.outputs["Generated"], sep.inputs[0])
nt.links.new(sep.outputs["Z"], ramp.inputs[0])
nt.links.new(ramp.outputs[0], bg.inputs[0])
nt.links.new(bg.outputs[0], outn.inputs[0])
cr = ramp.color_ramp
cr.elements[0].position = 0.0
cr.elements[0].color = (0.95, 0.55, 0.45, 1)  # 지평선: 노을 분홍
cr.elements[1].position = 0.5
cr.elements[1].color = (*K.rgb("Navy"), 1)
mid = cr.elements.new(0.1)
mid.color = (0.80, 0.45, 0.62, 1)
mid2 = cr.elements.new(0.25)
mid2.color = (*K.rgb("Purple"), 1)
bg.inputs[1].default_value = 1.0
sun = bpy.data.lights.new("Sun", "SUN")
sun.energy = 1.1
sun.color = (1.0, 0.82, 0.7)
sun.angle = 0.2
so = bpy.data.objects.new("Sun", sun)
so.rotation_euler = (math.radians(68), 0, math.radians(200))
col_main.objects.link(so)
fill = bpy.data.lights.new("Fill", "SUN")
fill.energy = 0.5
fill.color = K.rgb("Purple")
fo = bpy.data.objects.new("Fill", fill)
fo.rotation_euler = (math.radians(40), 0, math.radians(20))
col_main.objects.link(fo)

scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = SAMPLES
scene.cycles.use_denoising = True
scene.cycles.max_bounces = 4
scene.render.resolution_x = 1600
scene.render.resolution_y = 900
scene.view_settings.view_transform = "AgX"
scene.view_settings.exposure = -0.35
scene.view_settings.look = "AgX - Medium High Contrast" if "AgX - Medium High Contrast" in [
    i.identifier for i in scene.view_settings.bl_rna.properties["look"].enum_items] else "None"
cam_data = bpy.data.cameras.new("Cam")
cam = bpy.data.objects.new("Cam", cam_data)
col_main.objects.link(cam)
scene.camera = cam


def shoot(fname, pos, target, lens=28, ortho=None):
    if ONLY and fname not in ONLY:
        return
    cam.location = Vector(pos)
    d = Vector(target) - Vector(pos)
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    square = fname.startswith("02_")
    scene.render.resolution_x = 1400 if square else 1600
    scene.render.resolution_y = 1400 if square else 900
    if ortho:
        cam_data.type = "ORTHO"
        cam_data.ortho_scale = ortho
    else:
        cam_data.type = "PERSP"
        cam_data.lens = lens
    cam_data.clip_end = 3000
    scene.render.filepath = os.path.join(OUT, fname + ".png")
    bpy.ops.render.render(write_still=True)
    print("[preview]", fname)


def at(a, r, z):
    v = bdir(a) * r
    return (v.x, v.y, z)


# 조감도: 포토존 반대편 위에서 광장 쪽으로 (컨셉 아트 구도)
shoot("01_aerial", at(PHOTO + math.pi, 330, 230), (0, 30, -10), lens=24)
shoot("02_topdown", (0, 0, 900), (0, 0, 0), ortho=2 * (radii["R3"] + 30))
# 플레이어 시점: 둘레길 위 아바타 뒤 3인칭
pa_ = PHOTO + math.pi + 0.25
avatar(Vector(at(pa_, RING_R, 0.1)), pa_)
shoot("03_player_to_stalls", at(pa_ + 0.05, RING_R + 16, 10), at(pa_ - 0.1, STALL_R - 10, 5), lens=22)
# 바깥 360도: 둘레 사이에서 바깥 방향, 기본 카메라 높이
for k, deg in enumerate((45, 135, 225, 315)):
    a = PHOTO + math.radians(deg)
    shoot("04_outward_%03d" % deg, at(a, TREE_R - 20, 9), at(a, WALL_R + 60, 18), lens=20)
# 최대 줌: 벽 가까운 플레이어 + 128 뒤 카메라에서 바깥 방향
a = PHOTO + math.radians(100)
shoot("05_maxzoom_outward", at(a, WALL_R - 10 - 128 * math.cos(math.radians(28)), 128 * math.sin(math.radians(28))),
      at(a, WALL_R - 10, 0), lens=22)
# 부스
for nm, fn in (("Stall_Roulette", "06_booth_roulette"), ("Stall_Potion", "07_booth_potion"), ("Stall_Upgrade", "08_booth_upgrade")):
    a, p = stall_pos[nm]
    tgt = p + bdir(a) * 0 + Vector((0, 0, 7))
    cp = p + bdir(a + 0.18) * 30 + Vector((0, 0, 9))
    shoot(fn, cp, tgt, lens=35)
# 포토존
shoot("09_photozone", at(PHOTO, TREE_R - 34, 10), at(PHOTO, TREE_R + 4, 9), lens=26)
# 외곽 건물 가까이 (벽 안쪽에서 높이 20)
a = PHOTO + math.radians(150)
shoot("10_outer_buildings", at(a - 0.25, WALL_R - 20, 22), at(a + 0.05, WALL_R + 40, 18), lens=24)
# 룰렛 기계 가까이
a, p = stall_pos["Stall_Roulette"]
shoot("11_roulette_machine", p + bdir(a + 0.05) * 16 + Vector((0, 0, 7)), p + bdir(a) * 2.6 + Vector((0, 0, 5.5)), lens=40)
# 키트 모음: 맵에서 멀리 떨어진 곳에 건물 모듈을 한 줄로 세워 찍는다
KX, KY = 0, -1500
disc("KitGround", 200, 0.0, SNOW, thick=1, center=(KX, KY))
names = ["House_TimberA", "House_TimberB", "House_TimberC", "House_BrickA", "House_BrickB", "Shop_A", "Shop_B",
         "Windmill_A", "Townhouse_A", "Townhouse_B", "Townhouse_C", "Townhouse_D", "Cottage_A", "Cottage_B", "Pine_A", "Pine_B"]
x = KX - 170
for i, nm in enumerate(names):
    w = KIT[nm]["width"]
    row = 0 if i < 8 else 1
    if i == 8:
        x = KX - 120
    x += w / 2
    place(nm, Vector((x, KY + row * 45, 0)), 0)
    x += w / 2 + 4
shoot("12_kit_buildings", (KX - 35, KY - 175, 105), (KX - 35, KY + 22, 8), lens=30)
print("[preview] done", OUT)
