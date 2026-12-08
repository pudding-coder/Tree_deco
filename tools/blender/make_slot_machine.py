"""크리스마스 슬롯머신(SlotMachine) 맵 에셋을 만들어 .blend / .fbx / 미리보기 그림으로 저장한다.

레퍼런스 4장을 섞은 모양:
  - 둥근 아치 지붕 + 위쪽 둥근 램프 (빈티지 슬롯머신)
  - 반짝이는 빨간 몸통, 은색 창틀, 오른쪽 레버(은색 막대 + 빨간 공)
  - 아치를 두른 빨강·크림 사탕 줄무늬 띠, 창 위아래 금색 별 줄
  - 아치를 따라 늘어뜨린 초록 가랜드 + 전구 + 오너먼트, 앞쪽 버튼 받침, 리본 달린 배너, 동전 받이
  - 릴 3개: 별·사탕지팡이·선물·트리·종·오너먼트 그림. 정면은 별 3개(잭팟)로 맞춰 둔다

파트 (Roblox에서 MeshPart 하나씩):
  SlotMachine_Cabinet   몸통(받침·아래 몸통·버튼 받침·위 몸통)
  SlotMachine_Trim      창틀·별·줄무늬 띠·간판·배너·버튼·리본·램프·레버 받침
  SlotMachine_Text      간판 글자 (필요 없으면 지우고 SurfaceGui로 한글을 써도 된다)
  SlotMachine_Reel1~3   릴 (가운데가 릴 축. 스크립트로 X축 기준 회전시키면 돌아간다)
  SlotMachine_Lever     레버 막대 + 공 (Blender 원점이 레버 축. Roblox에서는 Pivot을 축으로 옮겨서 쓴다)
  SlotMachine_Garland   가랜드 + 오너먼트
  SlotMachine_Lights    전구 (Studio에서 Material을 Neon으로 바꾸면 빛나 보인다)

색은 작은 그림(팔레트)으로 구워 FBX에 함께 넣는다. Studio에서 Import 3D로 불러오기만 하면 색이 보인다.
앞(릴 창)은 Blender의 -Y 쪽(Front 보기, 숫자패드 1)이고, 내보내면 Roblox의 Front(-Z)가 된다. 1단위 = 1스터드.

실행 (둘 중 하나):
  1) Blender 화면: 위쪽 Scripting 탭 -> Open -> 이 파일 -> Run Script (재생 버튼)
  2) 명령: blender -b -P tools/blender/make_slot_machine.py -- <저장할 폴더> [preview]
     (bpy 모듈로도 된다: python tools/blender/make_slot_machine.py -- assets/models/map preview)
출력: <폴더>/SlotMachine.fbx, SlotMachine.blend, SlotMachine_palette.png
     preview를 붙이면 SlotMachine_preview.png 도 그린다 (Cycles, 몇십 초)
     (폴더를 안 주면 assets/models/map)
주의: 실행하면 지금 장면의 물체를 모두 지우고 새로 만든다.
"""
import math
import os
import random
import sys

import bpy
import bmesh  # bpy 다음에 불러와야 한다 (bpy 모듈로 실행할 때)
from mathutils import Matrix, Vector

# ---------------------------------------------------------------- 색 (R, G, B) 0~255. 16칸까지
PALETTE = {
    "Red": (196, 30, 44),         # 몸통
    "DeepRed": (128, 18, 32),     # 문 판, 릴 테두리
    "Maroon": (84, 14, 24),       # 바닥 받침
    "Pink": (238, 156, 168),      # 선물 상자
    "Cream": (250, 240, 222),     # 릴, 간판, 버튼 받침
    "Gold": (244, 192, 72),       # 별, 종, 램프 받침
    "GoldDark": (186, 130, 36),   # 별 테두리
    "Chrome": (214, 218, 226),    # 창틀, 레버
    "ChromeDark": (124, 130, 144),
    "Black": (26, 20, 24),        # 릴 창 안쪽, 동전 구멍
    "Green": (44, 142, 76),       # 가랜드, 버튼, 트리
    "GreenDark": (22, 86, 48),
    "Bulb": (255, 232, 164),      # 전구
    "White": (255, 255, 255),
    "Brown": (122, 76, 40),       # 트리 줄기
    "RedBright": (232, 52, 60),   # 레버 공, 오너먼트
}

# ---------------------------------------------------------------- 크기 (스터드). 바꿔 보면서 다듬기
SCALE = 1.0           # 전체 크기 배율 (1이면 높이 약 11스터드, 플레이어 약 5스터드)
W = 2.8               # 위 몸통 반폭 = 아치 반지름
UP_Z0 = 4.3           # 위 몸통 바닥 높이 (버튼 받침 윗면)
ARCH_Z = 7.6          # 아치가 시작하는 높이 (아치 중심)
UP_D = 1.4            # 위 몸통 앞뒤 반두께
WIN_X = 2.22          # 릴 창 반폭
WIN_Z = (5.05, 6.75)  # 릴 창 아래·위
REEL_R = 1.0          # 릴 반지름
REEL_W = 1.24         # 릴 폭
REEL_GAP = 1.42       # 릴 사이 간격 (가운데끼리)
REEL_Y = -0.2         # 릴 축의 앞뒤 위치 (앞면이 -1.2)
SYMBOLS_PER_REEL = 8
STRIPES = 12          # 아치 줄무늬 칸 수
SEED = 12

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PREVIEW = "preview" in argv
argv = [a for a in argv if a != "preview"]
OUT_DIR = os.path.abspath(argv[0] if argv else "assets/models/map")
os.makedirs(OUT_DIR, exist_ok=True)
NAME = "SlotMachine"
rng = random.Random(SEED)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

# ---------------------------------------------------------------- 색 그림 (4x4칸)
CELLS = 4
SIZE = 64
names = list(PALETTE)
image = bpy.data.images.new(NAME + "_palette", SIZE, SIZE)
pixels = [0.0] * (SIZE * SIZE * 4)
cell = SIZE // CELLS
for i, name in enumerate(names):
    cx, cy = i % CELLS, i // CELLS
    for y in range(cy * cell, (cy + 1) * cell):
        for x in range(cx * cell, (cx + 1) * cell):
            j = (y * SIZE + x) * 4
            pixels[j:j + 4] = [c / 255 for c in PALETTE[name]] + [1.0]
image.pixels = pixels
image.filepath_raw = os.path.join(OUT_DIR, NAME + "_palette.png")
image.file_format = "PNG"
image.save()


def make_material(mat_name, glow=0.0):
    mat = bpy.data.materials.new(mat_name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = image
    tex.interpolation = "Closest"  # 칸 경계가 섞이지 않게
    bsdf = nodes["Principled BSDF"]
    mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.32
    if glow:  # 미리보기용. Roblox는 그림만 가져온다
        mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = glow
    return mat


material = make_material(NAME + "_Palette")
glow_material = make_material(NAME + "_Glow", glow=4.0)


def cell_uv(name):
    i = names.index(name)
    return ((i % CELLS + 0.5) / CELLS, (i // CELLS + 0.5) / CELLS)


# ---------------------------------------------------------------- 조각(bmesh) 도우미
def piece():
    bm = bmesh.new()
    bm.loops.layers.uv.new("UVMap")
    return bm


def paint(bm, color, smooth=False):
    """color: 팔레트 이름, 또는 면을 받아 이름을 돌려주는 함수"""
    uv = bm.loops.layers.uv.active
    for f in bm.faces:
        name = color(f) if callable(color) else color
        u, v = cell_uv(name)
        for loop in f.loops:
            loop[uv].uv = (u, v)
        f.smooth = smooth(f) if callable(smooth) else smooth
    return bm


def merge(dst, src):
    """src 조각을 dst에 붙인다 (색·매끈함 그대로)"""
    suv = src.loops.layers.uv.active
    duv = dst.loops.layers.uv.active
    vmap = {v: dst.verts.new(v.co) for v in src.verts}
    for f in src.faces:
        try:
            nf = dst.faces.new([vmap[v] for v in f.verts])
        except ValueError:
            continue
        nf.smooth = f.smooth
        for ls, ld in zip(f.loops, nf.loops):
            ld[duv].uv = ls[suv].uv
    src.free()


def move(bm, offset):
    bmesh.ops.translate(bm, verts=bm.verts, vec=Vector(offset))
    return bm


def rotate(bm, matrix, center=(0, 0, 0)):
    bmesh.ops.rotate(bm, verts=bm.verts, cent=Vector(center), matrix=matrix)
    return bm


def bevel_sharp(bm, offset, segments=2, min_angle=40):
    edges = [e for e in bm.edges if e.is_manifold and e.calc_face_angle(0) > math.radians(min_angle)]
    if edges:
        bmesh.ops.bevel(bm, geom=edges, offset=offset, segments=segments, affect="EDGES",
                        profile=0.5, clamp_overlap=True)
    return bm


def box(lo, hi, color, bevel=0.0, segments=2):
    lo, hi = Vector(lo), Vector(hi)
    bm = piece()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((
            lo.x + (v.co.x + 0.5) * (hi.x - lo.x),
            lo.y + (v.co.y + 0.5) * (hi.y - lo.y),
            lo.z + (v.co.z + 0.5) * (hi.z - lo.z),
        ))
    if bevel:
        bevel_sharp(bm, bevel, segments)
    return paint(bm, color)


def cylinder(center, r, h, axis, color, segments=24, cap=None, r2=None):
    """axis: 'X', 'Y', 'Z'. cap: 뚜껑 색 (없으면 옆면과 같은 색)"""
    bm = piece()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segments, radius1=r,
                          radius2=r if r2 is None else r2, depth=h)
    if axis == "X":
        rotate(bm, Matrix.Rotation(math.pi / 2, 3, "Y"))
    elif axis == "Y":
        rotate(bm, Matrix.Rotation(math.pi / 2, 3, "X"))
    move(bm, center)
    ax = {"X": 0, "Y": 1, "Z": 2}[axis]

    def is_cap(f):
        return abs(f.normal[ax]) > 0.9

    bm.normal_update()
    return paint(bm, lambda f: (cap or color) if is_cap(f) else color, smooth=lambda f: not is_cap(f))


def sphere(center, r, color, segments=16, rings=10, squash=(1, 1, 1)):
    bm = piece()
    bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=rings, radius=r)
    for v in bm.verts:
        v.co = Vector((v.co.x * squash[0], v.co.y * squash[1], v.co.z * squash[2]))
    move(bm, center)
    return paint(bm, color, smooth=True)


def lumpy_ball(center, r, color, jitter=0.25):
    bm = piece()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=r)
    for v in bm.verts:
        v.co *= 1 + rng.uniform(-jitter, jitter)
    move(bm, center)
    return paint(bm, color)


def tube(p0, p1, r, color, segments=10):
    p0, p1 = Vector(p0), Vector(p1)
    d = p1 - p0
    bm = piece()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segments, radius1=r, radius2=r, depth=d.length)
    rotate(bm, Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix())
    move(bm, (p0 + p1) / 2)
    return paint(bm, color, smooth=True)


def densify(poly, step=0.06):
    out = []
    for i, a in enumerate(poly):
        b = poly[(i + 1) % len(poly)]
        n = max(1, int(math.dist(a, b) / step))
        for k in range(n):
            t = k / n
            out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
    return out


def prism(poly, y0, y1, color, poke=False, side=None):
    """XZ 평면의 다각형 poly[(x, z)]를 y0(앞)~y1(뒤)로 두께를 준다. 앞이 -Y"""
    bm = piece()
    front = [bm.verts.new((x, y0, z)) for x, z in poly]
    back = [bm.verts.new((x, y1, z)) for x, z in poly]
    ff = bm.faces.new(front)
    bf = bm.faces.new(list(reversed(back)))
    n = len(poly)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((front[i], back[i], back[j], front[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if poke:  # 휘어 감을 때 가운데가 꺼지지 않게 가운데 점을 넣는다
        bmesh.ops.poke(bm, faces=[ff, bf])
    bm.normal_update()
    if side:
        return paint(bm, lambda f: side if abs(f.normal.y) < 0.5 else color)
    return paint(bm, color)


def circle(cx, cz, r, n=20, sx=1.0, sz=1.0, a0=0.0):
    return [(cx + math.cos(a0 + 2 * math.pi * k / n) * r * sx, cz + math.sin(a0 + 2 * math.pi * k / n) * r * sz)
            for k in range(n)]


def star_poly(cx, cz, r_out, r_in, points=5):
    return [(cx + math.cos(math.pi / 2 + k * math.pi / points) * (r_out if k % 2 == 0 else r_in),
             cz + math.sin(math.pi / 2 + k * math.pi / points) * (r_out if k % 2 == 0 else r_in))
            for k in range(points * 2)]


def ring_segment(cx, cz, r1, r2, a0, a1, y0, y1, color, steps=6):
    """(cx, cz)를 중심으로 한 고리 조각 (각도 a0~a1, 라디안)"""
    bm = piece()
    rows = []
    for s in range(steps + 1):
        a = a0 + (a1 - a0) * s / steps
        c, si = math.cos(a), math.sin(a)
        rows.append([bm.verts.new((cx + c * r, y, cz + si * r)) for r, y in ((r1, y0), (r2, y0), (r2, y1), (r1, y1))])
    for s in range(steps):
        a, b = rows[s], rows[s + 1]
        for k in range(4):
            m = (k + 1) % 4
            bm.faces.new((a[k], a[m], b[m], b[k]))
    bm.faces.new(rows[0])
    bm.faces.new(list(reversed(rows[-1])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return paint(bm, color)


def bm_from_object(obj):
    """모디파이어·글자까지 적용한 모양을 조각으로 가져온다"""
    dg = bpy.context.evaluated_depsgraph_get()
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(dg))
    bm = bmesh.new()
    bm.from_mesh(mesh)
    if not bm.loops.layers.uv:
        bm.loops.layers.uv.new("UVMap")
    bpy.data.meshes.remove(mesh)
    return bm


def to_object(bm, obj_name, origin=(0, 0, 0), mat=None):
    """조각을 물체로 만든다. origin: 물체 원점(돌리는 축 등)"""
    move(bm, -Vector(origin))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.normal_update()
    mesh = bpy.data.meshes.new(obj_name)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(mat or material)
    obj = bpy.data.objects.new(obj_name, mesh)
    obj.location = origin
    scene.collection.objects.link(obj)
    return obj


groups = {k: piece() for k in ("Cabinet", "Trim", "Text", "Garland", "Lights")}


def add(group, *bms):
    for b in bms:
        merge(groups[group], b)


# ================================================================ 몸통
FRONT = -UP_D  # 위 몸통 앞면 y
add("Cabinet", box((-3.25, -2.0, 0.0), (3.25, 1.85, 0.4), "Maroon", bevel=0.1))          # 바닥 받침
add("Cabinet", box((-3.0, -1.7, 0.4), (3.0, 1.6, 4.0), "Red", bevel=0.16, segments=3))    # 아래 몸통
add("Cabinet", box((-3.15, -2.4, 4.0), (3.15, 1.7, 4.3), "Cream", bevel=0.08))            # 버튼 받침

# 위 몸통: 아치 모양 판을 두껍게 하고, 릴 창 자리를 뚫는다
arch = [(-W, UP_Z0), (W, UP_Z0)]
for k in range(41):
    a = math.pi * k / 40
    arch.append((math.cos(a) * W, ARCH_Z + math.sin(a) * W))
upper = prism(arch, FRONT, UP_D, "Red")
bevel_sharp(upper, 0.14, segments=3)
upper_obj = to_object(upper, "_upper")
cutter = to_object(box((-WIN_X, -2.0, WIN_Z[0]), (WIN_X, 0.95, WIN_Z[1]), "Black"), "_cutter")
mod = upper_obj.modifiers.new("Window", "BOOLEAN")
mod.operation = "DIFFERENCE"
mod.solver = "EXACT"
mod.object = cutter
cut = bm_from_object(upper_obj)
for obj in (upper_obj, cutter):
    bpy.data.meshes.remove(obj.data)
add("Cabinet", cut)

# 릴 사이 칸막이
for sx in (-1, 1):
    add("Cabinet", box((sx * REEL_GAP / 2 - 0.035, -1.32, WIN_Z[0]), (sx * REEL_GAP / 2 + 0.035, 0.9, WIN_Z[1]), "Black"))

# 아래 몸통 문 판 + 동전 받이
add("Cabinet", box((-2.4, -1.78, 0.8), (2.4, -1.6, 2.65), "DeepRed", bevel=0.06))
add("Trim", box((-1.0, -1.88, 1.32), (1.0, -1.7, 1.88), "Chrome", bevel=0.05))
add("Trim", box((-0.84, -1.92, 1.45), (0.84, -1.84, 1.75), "Black", bevel=0.02))

# ================================================================ 장식(Trim)
# 은색 창틀
T = 0.15
for lo, hi in (
    ((-WIN_X - T, -1.52, WIN_Z[0] - T), (WIN_X + T, FRONT + 0.02, WIN_Z[0])),
    ((-WIN_X - T, -1.52, WIN_Z[1]), (WIN_X + T, FRONT + 0.02, WIN_Z[1] + T)),
    ((-WIN_X - T, -1.52, WIN_Z[0]), (-WIN_X, FRONT + 0.02, WIN_Z[1])),
    ((WIN_X, -1.52, WIN_Z[0]), (WIN_X + T, FRONT + 0.02, WIN_Z[1])),
):
    add("Trim", box(lo, hi, "Chrome", bevel=0.03))

# 창 위아래 금색 별 줄
for z in (4.64, 7.18):
    for k in range(9):
        x = -2.4 + 4.8 * k / 8
        add("Trim", prism(star_poly(x, z, 0.15, 0.065), FRONT - 0.07, FRONT + 0.01, "Gold", side="GoldDark"))

# 아치 줄무늬 띠 (빨강·크림)
for k in range(STRIPES):
    a0, a1 = math.pi * k / STRIPES, math.pi * (k + 1) / STRIPES
    add("Trim", ring_segment(0, ARCH_Z, 2.15, W + 0.04, a0, a1, FRONT - 0.15, UP_D + 0.15,
                             "RedBright" if k % 2 == 0 else "Cream", steps=4))

# 간판 (반달 크림 판) + 글자 + 별
sign = [(-2.12, ARCH_Z - 0.12), (2.12, ARCH_Z - 0.12)]
for k in range(31):
    a = math.pi * k / 30
    sign.append((math.cos(a) * 2.12, ARCH_Z + math.sin(a) * 2.0))
add("Trim", prism(sign, FRONT - 0.1, FRONT + 0.02, "Cream"))
add("Trim", prism(star_poly(0, 9.2, 0.32, 0.14), FRONT - 0.18, FRONT - 0.08, "Gold", side="GoldDark"))
add("Trim", prism(star_poly(-1.45, 8.75, 0.16, 0.07), FRONT - 0.16, FRONT - 0.08, "Gold", side="GoldDark"))
add("Trim", prism(star_poly(1.45, 8.75, 0.16, 0.07), FRONT - 0.16, FRONT - 0.08, "Gold", side="GoldDark"))


def text_piece(body, size, center, depth, color):
    curve = bpy.data.curves.new("_text", "FONT")
    curve.body = body
    curve.size = size
    curve.extrude = depth / 2
    curve.align_x = "CENTER"
    curve.align_y = "CENTER"
    curve.space_character = 1.05
    obj = bpy.data.objects.new("_text", curve)
    scene.collection.objects.link(obj)
    bm = bm_from_object(obj)
    bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.curves.remove(curve)
    rotate(bm, Matrix.Rotation(math.pi / 2, 3, "X"))  # 글자가 앞(-Y)을 보게 세운다
    bm.normal_update()
    move(bm, center)
    return paint(bm, color)


add("Text", text_piece("JACKPOT", 0.78, (0, FRONT - 0.13, 8.15), 0.08, "RedBright"))

# 위쪽 둥근 램프
TOP = ARCH_Z + W
add("Trim", cylinder((0, 0, TOP + 0.12), 0.62, 0.36, "Z", "Gold", segments=28, cap="GoldDark"))
add("Trim", cylinder((0, 0, TOP + 0.34), 0.5, 0.1, "Z", "Chrome", segments=28))
dome = sphere((0, 0, TOP + 0.38), 0.48, "RedBright", segments=24, rings=14)
bmesh.ops.delete(dome, geom=[v for v in dome.verts if v.co.z < TOP + 0.37], context="VERTS")
add("Trim", dome)
add("Trim", sphere((0, 0, TOP + 0.92), 0.09, "Gold", segments=10, rings=6))

# 버튼 받침 위: 초록 버튼 3개, 금색 동그란 버튼 2개, 작은 사탕지팡이 2개
for x in (-0.85, 0.0, 0.85):
    add("Trim", box((x - 0.3, -2.12, 4.3), (x + 0.3, -1.72, 4.36), "ChromeDark", bevel=0.02))
    add("Trim", box((x - 0.25, -2.08, 4.36), (x + 0.25, -1.76, 4.48), "Green", bevel=0.04))
for x in (-1.95, 1.95):
    add("Trim", cylinder((x, -1.92, 4.34), 0.26, 0.08, "Z", "ChromeDark", segments=20))
    add("Trim", cylinder((x, -1.92, 4.42), 0.19, 0.12, "Z", "Gold", segments=20, cap="Gold"))


def candy_cane_path(height, hook):
    """아래에서 위로 올라가다 오른쪽으로 갈고리. (x, z) 점들"""
    pts = [(0.0, height * k / 6) for k in range(7)]
    for k in range(1, 8):
        a = math.pi * k / 7
        pts.append((hook - math.cos(a) * hook, height + math.sin(a) * hook))
    return pts


def candy_cane_tube(origin, height, hook, r, flip=1, plane="XZ"):
    out = []
    pts = candy_cane_path(height, hook)
    for k in range(len(pts) - 1):
        (x0, z0), (x1, z1) = pts[k], pts[k + 1]
        p0 = Vector((origin[0] + x0 * flip, origin[1], origin[2] + z0))
        p1 = Vector((origin[0] + x1 * flip, origin[1], origin[2] + z1))
        d = (p1 - p0).normalized() * r * 0.6  # 이음매가 벌어지지 않게 조금 겹친다
        out.append(tube(p0 - d, p1 + d, r, "RedBright" if k % 2 == 0 else "White", segments=10))
    return out


for x, flip in ((-1.42, 1), (1.42, -1)):
    add("Trim", *candy_cane_tube((x, -1.92, 4.3), 0.42, 0.13, 0.045, flip=flip))

# 배너 (줄무늬 테두리 + 크림 판 + 글자) + 양쪽 리본과 호랑가시잎
BZ = (2.95, 3.75)
add("Trim", box((-2.05, -1.78, BZ[0]), (2.05, -1.66, BZ[1]), "White", bevel=0.03))
for k in range(26):  # 테두리 빨간 사선 무늬
    x = -2.05 + 4.1 * (k + 0.5) / 26
    add("Trim", prism([(x - 0.06, BZ[0] - 0.01), (x + 0.02, BZ[0] - 0.01), (x + 0.1, BZ[1] + 0.01), (x + 0.02, BZ[1] + 0.01)],
                      -1.8, -1.7, "RedBright"))
add("Trim", box((-1.88, -1.86, BZ[0] + 0.12), (1.88, -1.78, BZ[1] - 0.12), "Cream", bevel=0.02))
add("Text", text_piece("MERRY CHRISTMAS", 0.34, (0, -1.89, (BZ[0] + BZ[1]) / 2), 0.05, "DeepRed"))


def bow(center, size, color="RedBright", y_flat=0.4):
    """리본: 고리 두 개 + 매듭 + 꼬리 두 개 (앞에서 본 모양)"""
    cx, cy, cz = center
    out = []
    for sx in (-1, 1):
        loop = sphere((cx + sx * size * 0.55, cy, cz + size * 0.1), size * 0.5, color, segments=14, rings=8,
                      squash=(1.0, y_flat, 0.62))
        out.append(loop)
        out.append(prism([(cx + sx * size * 0.12, cz), (cx + sx * size * 0.45, cz - size * 1.0),
                          (cx + sx * size * 0.28, cz - size * 0.92), (cx + sx * size * 0.18, cz - size * 1.05),
                          (cx - sx * size * 0.05, cz)], cy - 0.03, cy + 0.03, color))
    out.append(sphere((cx, cy - 0.03, cz + size * 0.05), size * 0.24, "DeepRed", segments=12, rings=8))
    return out


def holly(center, size):
    cx, cy, cz = center
    out = []
    for a in (math.radians(200), math.radians(-20), math.radians(250)):
        leaf = []
        n = 9
        for k in range(n):  # 뾰족뾰족한 잎
            t = k / (n - 1)
            w = math.sin(math.pi * t) * size * 0.32 * (1.15 if k % 2 else 0.8)
            leaf.append((t * size, w))
        for k in range(n - 2, 0, -1):
            t = k / (n - 1)
            w = math.sin(math.pi * t) * size * 0.32 * (1.15 if k % 2 else 0.8)
            leaf.append((t * size, -w))
        c, s = math.cos(a), math.sin(a)
        poly = [(cx + u * c - v * s, cz + u * s + v * c) for u, v in leaf]
        out.append(prism(poly, cy, cy + 0.04, "Green", side="GreenDark"))
    for dx, dz in ((0.0, 0.05), (0.09, -0.04), (-0.08, -0.05)):
        out.append(sphere((cx + dx * size * 2.4, cy - 0.04, cz + dz * size * 2.4), size * 0.13, "RedBright", segments=10, rings=6))
    return out


for sx in (-1, 1):
    add("Trim", *holly((sx * 2.1, -1.84, BZ[1] - 0.12), 0.38))
    add("Trim", *bow((sx * 2.12, -1.92, BZ[0] + 0.42), 0.34))

# 레버 받침 (오른쪽 옆)
LEVER_HUB = Vector((W + 0.33, 0.0, 5.35))
add("Trim", box((W - 0.05, -0.48, 4.75), (W + 0.18, 0.48, 5.95), "ChromeDark", bevel=0.06))
add("Trim", cylinder((W + 0.28, 0, LEVER_HUB.z), 0.36, 0.26, "X", "Chrome", segments=28, cap="ChromeDark"))

# ================================================================ 가랜드 + 오너먼트 + 전구
GR = W + 0.16  # 가랜드가 지나는 반지름
G_Y = FRONT - 0.02
path = []
for k in range(0, 61):  # 아치
    a = math.pi * k / 60
    path.append(Vector((math.cos(a) * GR, G_Y, ARCH_Z + math.sin(a) * GR)))
side_steps = 14
for sx in (-1, 1):  # 양옆으로 늘어뜨린 부분 (살짝 물결)
    for k in range(1, side_steps + 1):
        t = k / side_steps
        path.append(Vector((sx * (GR - 0.06 * math.sin(t * math.pi * 3)), G_Y, ARCH_Z - (ARCH_Z - UP_Z0 - 0.15) * t)))

for p in path:
    for _ in range(2):
        jitter = Vector((rng.uniform(-0.12, 0.12), rng.uniform(-0.1, 0.12), rng.uniform(-0.12, 0.12)))
        add("Garland", lumpy_ball(p + jitter, rng.uniform(0.2, 0.27), "Green" if rng.random() < 0.6 else "GreenDark"))

# 전구: 가랜드 앞쪽에 띄엄띄엄
for i, p in enumerate(path):
    if i % 3 == 1:
        out = Vector((p.x, 0, p.z - ARCH_Z)).normalized() if p.z > ARCH_Z else Vector((math.copysign(1, p.x), 0, 0))
        q = p + out * 0.12 + Vector((0, -0.24, 0))
        add("Lights", sphere(q, 0.085, "Bulb", segments=10, rings=6, squash=(1, 1, 1.25)))
# 오너먼트: 금속 고리 + 공
ORN = ["RedBright", "Gold", "Chrome", "RedBright", "Gold"]
for n, i in enumerate(range(5, len(path), 9)):
    p = path[i]
    q = p + Vector((0, -0.28, -0.12))
    add("Garland", sphere(q, 0.17, ORN[n % len(ORN)], segments=16, rings=10))
    add("Garland", cylinder(q + Vector((0, 0, 0.17)), 0.06, 0.07, "Z", "GoldDark", segments=10))

# ================================================================ 릴 그림 (릴 겉면에 감는다)
# 그림은 x(가로)·z(세로) 평면에 그리고 y는 두께(음수 = 릴 밖으로 튀어나옴). 크기 약 0.6
def sym_star():
    return [prism(densify(star_poly(0, 0, 0.32, 0.14)), -0.035, 0.0, "GoldDark", poke=True),
            prism(densify(star_poly(0, 0, 0.25, 0.11)), -0.07, -0.03, "Gold", poke=True)]


def sym_cane():
    out = []
    pts = candy_cane_path(0.42, 0.12)
    for k in range(len(pts) - 1):
        (x0, z0), (x1, z1) = pts[k], pts[k + 1]
        p0 = Vector((x0 - 0.06, -0.05, z0 - 0.27))
        p1 = Vector((x1 - 0.06, -0.05, z1 - 0.27))
        d = (p1 - p0).normalized() * 0.03
        out.append(tube(p0 - d, p1 + d, 0.05, "RedBright" if k % 2 == 0 else "White", segments=8))
    return out


def sym_gift():
    rect = lambda x0, z0, x1, z1: densify([(x0, z0), (x1, z0), (x1, z1), (x0, z1)])
    return [
        prism(rect(-0.22, -0.26, 0.22, 0.1), -0.04, 0.0, "Pink", poke=True),
        prism(rect(-0.26, 0.1, 0.26, 0.2), -0.05, 0.0, "Pink", poke=True),
        prism(rect(-0.045, -0.26, 0.045, 0.2), -0.07, -0.03, "RedBright", poke=True),
        prism(rect(-0.22, -0.1, 0.22, -0.04), -0.065, -0.035, "RedBright", poke=True),
        prism(densify(circle(-0.09, 0.27, 0.09, n=12, sz=0.7)), -0.07, -0.02, "RedBright", poke=True),
        prism(densify(circle(0.09, 0.27, 0.09, n=12, sz=0.7)), -0.07, -0.02, "RedBright", poke=True),
    ]


def sym_tree():
    out = []
    for z0, w, h in ((-0.18, 0.27, 0.22), (-0.03, 0.21, 0.2), (0.11, 0.15, 0.18)):
        out.append(prism(densify([(-w, z0), (w, z0), (0, z0 + h)]), -0.05, 0.0, "Green", poke=True))
    out.append(prism(densify([(-0.05, -0.3), (0.05, -0.3), (0.05, -0.18), (-0.05, -0.18)]), -0.04, 0.0, "Brown"))
    out.append(prism(densify(star_poly(0, 0.3, 0.08, 0.035)), -0.07, -0.02, "Gold", poke=True))
    for x, z in ((-0.1, -0.1), (0.08, 0.04), (-0.04, 0.17)):
        out.append(prism(circle(x, z, 0.03, n=8), -0.075, -0.04, "RedBright"))
    return out


def sym_bell():
    prof = [(0.0, 0.26), (0.08, 0.25), (0.13, 0.18), (0.15, 0.05), (0.18, -0.08), (0.26, -0.17), (0.27, -0.21)]
    poly = [(x, z) for x, z in prof] + [(-x, z) for x, z in reversed(prof)]
    return [prism(densify(poly), -0.05, 0.0, "Gold", side="GoldDark", poke=True),
            prism(densify(circle(0, -0.25, 0.06, n=10)), -0.06, -0.01, "GoldDark", poke=True),
            prism(densify(circle(-0.06, 0.29, 0.06, n=10, sz=0.6)), -0.07, -0.02, "RedBright", poke=True),
            prism(densify(circle(0.06, 0.29, 0.06, n=10, sz=0.6)), -0.07, -0.02, "RedBright", poke=True)]


def sym_ornament():
    return [prism(densify(circle(0, -0.04, 0.24, n=24)), -0.05, 0.0, "RedBright", poke=True),
            prism(densify([(-0.07, 0.18), (0.07, 0.18), (0.07, 0.26), (-0.07, 0.26)]), -0.06, 0.0, "Gold", poke=True),
            prism(circle(-0.08, 0.04, 0.05, n=10, sz=1.3), -0.07, -0.04, "White"),
            prism(densify([(-0.23, -0.07), (0.23, -0.07), (0.23, -0.01), (-0.23, -0.01)]), -0.07, -0.03, "Gold", poke=True)]


SYMBOLS = {"star": sym_star, "cane": sym_cane, "gift": sym_gift, "tree": sym_tree, "bell": sym_bell, "ornament": sym_ornament}
# 정면(0번)이 별이라 세 릴이 별 3개로 맞춰져 있다. 위(1번)·아래(마지막)도 창에 조금 보인다
REEL_ORDERS = [
    ["star", "cane", "gift", "tree", "bell", "ornament", "cane", "gift"],
    ["star", "gift", "tree", "ornament", "cane", "bell", "gift", "tree"],
    ["star", "tree", "bell", "cane", "gift", "ornament", "bell", "cane"],
]


def wrap(bm, theta, lift=0.035):
    """그림을 릴 겉면(반지름 REEL_R)에 감는다. theta: 릴 위 자리(라디안, 0 = 정면, +는 위로)"""
    for v in bm.verts:
        x, y, z = v.co
        r = REEL_R + lift - y
        phi = theta + z / REEL_R
        v.co = Vector((x, -r * math.cos(phi), r * math.sin(phi)))


reels = []
for n, order in enumerate(REEL_ORDERS):
    center = Vector(((n - 1) * REEL_GAP, REEL_Y, (WIN_Z[0] + WIN_Z[1]) / 2))
    bm = cylinder((0, 0, 0), REEL_R, REEL_W, "X", "Cream", segments=48, cap="DeepRed")
    for sx in (-1, 1):  # 양 끝 진한 테두리
        merge(bm, cylinder((sx * (REEL_W / 2 - 0.03), 0, 0), REEL_R + 0.025, 0.06, "X", "DeepRed", segments=48))
    for k, sym in enumerate(order):
        theta = 2 * math.pi * k / len(order)
        for part in SYMBOLS[sym]():
            wrap(part, theta)
            merge(bm, part)
    move(bm, center)
    reels.append(to_object(bm, f"{NAME}_Reel{n + 1}", origin=center))

# ================================================================ 레버 (원점 = 레버 축)
lever = piece()
top = LEVER_HUB + Vector((0.28, 0, 3.0))
merge(lever, tube(LEVER_HUB + Vector((0, 0, -0.1)), top, 0.09, "Chrome", segments=14))
merge(lever, cylinder(LEVER_HUB + Vector((0.02, 0, 0)), 0.17, 0.3, "X", "ChromeDark", segments=20))
merge(lever, sphere(top + Vector((0.02, 0, 0.28)), 0.34, "RedBright", segments=24, rings=14))
lever_obj = to_object(lever, NAME + "_Lever", origin=LEVER_HUB)

# ================================================================ 물체로 만들고 저장
parts = [to_object(groups[g], f"{NAME}_{g}", mat=glow_material if g == "Lights" else None)
         for g in ("Cabinet", "Trim", "Text", "Garland", "Lights")]
parts += reels + [lever_obj]
for obj in parts:
    obj.location *= SCALE
    obj.data.transform(Matrix.Scale(SCALE, 4))

total = 0
for obj in parts:
    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    total += tris
    print(f"  {obj.name}: 삼각형 {tris}")
    assert tris < 20000, f"{obj.name}: Roblox MeshPart 한도(2만 삼각형)를 넘는다"

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_DIR, NAME + ".blend"))
fbx_path = os.path.join(OUT_DIR, NAME + ".fbx")
bpy.ops.export_scene.fbx(
    filepath=fbx_path,
    use_selection=False,
    axis_forward="-Z",
    axis_up="Y",
    apply_unit_scale=True,
    apply_scale_options="FBX_SCALE_NONE",
    mesh_smooth_type="FACE",
    path_mode="COPY",
    embed_textures=True,  # 색 그림을 FBX 안에 넣는다
    object_types={"MESH"},
)
print(f"[슬롯머신] 삼각형 {total}개. 저장: {fbx_path}")

# ================================================================ 미리보기 그림 (preview를 붙였을 때만)
if PREVIEW:
    world = bpy.data.worlds.new("Preview")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.012, 0.045, 0.03, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.0
    scene.world = world

    def light(kind, loc, energy, size=5.0, color=(1, 1, 1)):
        data = bpy.data.lights.new("_" + kind, kind)
        data.energy = energy
        data.color = color
        if kind == "AREA":
            data.size = size
        obj = bpy.data.objects.new("_" + kind, data)
        obj.location = loc
        obj.rotation_euler = (Vector((0, 0, 5.5 * SCALE)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        scene.collection.objects.link(obj)

    light("AREA", (8, -10, 12), 4000, size=8, color=(1.0, 0.95, 0.88))
    light("AREA", (-10, -6, 6), 1500, size=6, color=(0.85, 0.9, 1.0))
    light("AREA", (2, 8, 12), 1500, size=6)

    floor = to_object(paint(box((-30, -30, -0.2), (30, 30, 0.0), "Maroon"), "Black"), "_floor")
    cam_data = bpy.data.cameras.new("_cam")
    cam_data.lens = 50
    cam = bpy.data.objects.new("_cam", cam_data)
    cam.location = Vector((10.5, -21.0, 8.5)) * SCALE
    cam.rotation_euler = (Vector((0.4, 0, 5.6)) * SCALE - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(cam)
    scene.camera = cam

    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 96
    try:
        scene.cycles.use_denoising = True
    except AttributeError:
        pass
    scene.render.resolution_x = 1000
    scene.render.resolution_y = 1300
    scene.view_settings.view_transform = "AgX"
    scene.render.filepath = os.path.join(OUT_DIR, NAME + "_preview.png")
    bpy.ops.render.render(write_still=True)
    print("[슬롯머신] 미리보기:", scene.render.filepath)
