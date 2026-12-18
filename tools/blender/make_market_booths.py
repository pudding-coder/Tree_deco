"""광장 크리스마스 마켓 부스 세 개(룰렛·물약·업그레이드)를 만들어 .blend / .fbx 로 저장한다.

실행 (Blender 또는 PyPI의 bpy 모듈):
  blender -b -P tools/blender/make_market_booths.py -- <저장할 폴더> [--render]
  python tools/blender/make_market_booths.py -- <저장할 폴더> [--render]
출력: <폴더>/BoothRoulette.fbx, BoothPotion.fbx, BoothUpgrade.fbx, MarketBooths.blend,
      MarketBooths_colors.json, (--render면) Booth*_preview.png, MarketBooths_preview.png, MarketBooths_sign.png

- 시안: 크리스마스 마켓 부스 리디자인 컨셉보드(눈 쌓인 지붕, 줄무늬 차양, 가랜드+전구, 등불, 입체 간판).
- 간판 글자는 SurfaceGui·텍스처가 아니라 두께가 있는 3D 메시다. 글꼴은 assets/fonts/BlackHanSans-Regular.ttf (OFL).
  글자 앞면(크림색)과 그보다 조금 굵은 테두리 층(진한 색)을 겹쳐 시안처럼 테두리 있는 글자로 보이게 한다.
- 룰렛 부스는 계산대(앞 판자·걸개·가랜드)가 없어 앞이 열려 있고, 손님이 안에 들어가 슬롯머신 앞에 선다.
  슬롯머신은 tools/blender/make_slot_machine.py가 만든 assets/models/map/SlotMachine.blend를 그대로 가져와
  (색 그림 칸 -> 색마다 메시) 뒷벽 앞에 세운 것이다.
- 단위는 스터드 (1 Blender 단위 = 1 스터드). 바닥 가운데가 원점, 정면(손님 쪽)이 -Y, 위가 +Z.
- 색마다 물체 하나: Booth<종류>_<색 이름>. 색·Roblox 재질은 MarketBooths_colors.json
  (tools/deploy/place_market_booths.luau가 칠한다). 텍스처 없이 색·재질만 쓴다(나뭇결은 Roblox Wood 재질).
"""
import json
import math
import os
import random
import sys

import bpy  # noqa: E402  (PyPI bpy는 bmesh보다 먼저 불러야 한다)
import bmesh
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT_DIR = os.path.abspath(argv[0] if argv else "assets/models/map")
RENDER = "--render" in argv
os.makedirs(OUT_DIR, exist_ok=True)
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
FONT_PATH = os.path.join(ROOT, "assets", "fonts", "BlackHanSans-Regular.ttf")
SLOT_BLEND = os.path.join(ROOT, "assets", "models", "map", "SlotMachine.blend")
SLOT_SCRIPT = os.path.join(ROOT, "tools", "blender", "make_slot_machine.py")

# ---------------------------------------------------------------- 크기 (스터드)
HW = 7.4  # 기둥 중심 반쪽 폭 (x: -7.4 ~ 7.4)
FRONT_Y = -3.6  # 앞 기둥 y
BACK_Y = 3.6  # 뒷벽 y
POST = 0.7  # 기둥 굵기
COUNTER_TOP = 3.6  # 계산대 윗면 높이 (캐릭터 가슴 높이)
COUNTER_FRONT = -3.5  # 계산대 앞판 y
FLOOR_TOP = 0.25  # 부스 마루 윗면
AWN_X = 8.3  # 차양 반쪽 폭
AWN_BACK = (-0.6, 11.6)  # 차양 뒤 끝 (y, z) - 지붕 밑
AWN_FRONT = (-5.6, 9.7)  # 차양 앞 끝 (y, z)
AWN_BULGE = 0.55  # 차양 가운데가 볼록 솟은 높이
AWN_THICK = 0.2
STRIPES = 8  # 차양 줄무늬 수
FLAP_TOP = 0.2  # 차양 앞 자락 네모 부분 높이
FLAP_ROUND = 0.34  # 자락 아래 둥근 부분 깊이 (줄무늬 폭에 곱함)
ROOF_Z = (11.6, 12.2)  # 지붕 판 아래·위
ROOF_Y = (-1.2, 4.4)
ROOF_X = 8.5
SIGN_Y = -1.25  # 간판 판 앞면 y
SIGN_Z0 = 12.45  # 간판 아래 끝
SIGN_H = 3.0  # 간판 네모 부분 높이
SIGN_ARCH = 1.05  # 간판 위 둥근 부분 높이
SEG = 12

COLORS = {
    # 나무
    "Wood": (150, 94, 54),
    "WoodLight": (196, 138, 82),
    "WoodDark": (96, 58, 32),
    "WoodDeep": (62, 38, 22),
    # 눈·크림
    "Snow": (246, 249, 255),
    "Cream": (255, 240, 205),
    "White": (246, 240, 232),
    # 차양·판 색
    "Red": (196, 36, 44),
    "RedDark": (140, 24, 32),
    "RedPlank": (176, 40, 44),
    "Green": (38, 120, 70),
    "GreenDark": (24, 84, 50),
    "GreenPlank": (44, 112, 66),
    # 장식
    "Gold": (238, 182, 58),
    "Iron": (40, 40, 46),
    "Garland": (34, 96, 52),
    "GarlandLight": (60, 132, 70),
    "Cookie": (184, 112, 56),
    "Cork": (176, 132, 86),
    "Glass": (214, 236, 246),
    "Paper": (240, 222, 180),
    "BookBlue": (52, 82, 140),
    "BookGreen": (46, 110, 72),
    "BookRed": (160, 40, 44),
    "Burlap": (190, 156, 108),
    # 빛나는 것 (Neon)
    "GlowWarm": (255, 214, 130),
    "GlowBlue": (90, 161, 240),
    "GlowGreen": (121, 231, 191),
    "GlowRed": (233, 63, 57),
    "PotionPink": (255, 96, 190),
    "PotionPurple": (168, 84, 255),
    "PotionGreen": (96, 230, 96),
    "PotionBlue": (70, 170, 255),
    "PotionYellow": (255, 214, 64),
    "PotionRed": (240, 52, 64),
}

MATERIAL = {  # Roblox 재질 (place_market_booths.luau가 쓴다). 없으면 SmoothPlastic
    "Wood": "Wood", "WoodLight": "Wood", "WoodDark": "Wood", "WoodDeep": "Wood",
    "RedPlank": "Wood", "GreenPlank": "Wood",
    "Snow": "Snow",
    "Red": "Fabric", "RedDark": "Fabric", "Green": "Fabric", "GreenDark": "Fabric", "White": "Fabric",
    "Burlap": "Fabric",
    "Gold": "Metal", "Iron": "Metal",
    "Garland": "Grass", "GarlandLight": "Grass",
    "Glass": "Glass",
    "GlowWarm": "Neon", "GlowBlue": "Neon", "GlowGreen": "Neon", "GlowRed": "Neon",
    "PotionPink": "Neon", "PotionPurple": "Neon", "PotionGreen": "Neon", "PotionBlue": "Neon",
    "PotionYellow": "Neon", "PotionRed": "Neon",
}
TRANSPARENCY = {"Glass": 0.45}

KINDS = {
    "Roulette": {  # 계산대(앞 판자·걸개·가랜드) 없이 앞이 열려 있고, 안에 슬롯머신이 있다
        "text": "룰렛 부스", "sign_w": 10.6, "counter": False,
        "awning": ("Red", "White"), "plank": "RedPlank", "panel": "Red", "panel_edge": "RedDark",
        "outline": "RedDark", "banner": "Red", "icon": "star",
    },
    "Potion": {
        "text": "물약 부스", "sign_w": 10.0,
        "awning": ("Green", "White"), "plank": "GreenPlank", "panel": "GreenDark", "panel_edge": "Gold",
        "outline": "GreenDark", "banner": "Green", "icon": "flask",
    },
    "Upgrade": {
        "text": "업그레이드 부스", "sign_w": 13.4,
        "awning": ("Green", "White", "Red", "White"), "plank": "Wood", "panel": "WoodDark", "panel_edge": "Gold",
        "outline": "WoodDeep", "banner": "Red", "icon": "hammers",
    },
}


# ---------------------------------------------------------------- 메시 도우미
def rot_x(a):
    return Matrix.Rotation(a, 4, "X")


def rot_y(a):
    return Matrix.Rotation(a, 4, "Y")


def rot_z(a):
    return Matrix.Rotation(a, 4, "Z")


def T(x, y, z):
    return Matrix.Translation((x, y, z))


def S(sx, sy=None, sz=None):
    sy = sx if sy is None else sy
    sz = sx if sz is None else sz
    m = Matrix.Identity(4)
    m[0][0], m[1][1], m[2][2] = sx, sy, sz
    return m


class Builder:
    """색 이름마다 bmesh 하나에 모양을 모은다."""

    def __init__(self, name):
        self.name = name
        self.bms = {}

    def bm(self, color):
        assert color in COLORS, color
        if color not in self.bms:
            self.bms[color] = bmesh.new()
        return self.bms[color]

    def add(self, color, verts, faces):
        bm = self.bm(color)
        vs = [bm.verts.new(v) for v in verts]
        for f in faces:
            try:
                bm.faces.new([vs[i] for i in f])
            except ValueError:
                pass

    def merge(self, color, src, matrix=None):
        """다른 bmesh(src)를 matrix로 옮겨 color에 붙인다."""
        bm = self.bm(color)
        m = matrix if matrix is not None else Matrix.Identity(4)
        src.verts.index_update()
        vmap = {}
        for v in src.verts:
            vmap[v.index] = bm.verts.new(m @ v.co)
        for f in src.faces:
            try:
                nf = bm.faces.new([vmap[v.index] for v in f.verts])
                nf.smooth = f.smooth
            except ValueError:
                pass

    def box(self, color, lo, hi, matrix=None):
        x0, y0, z0 = lo
        x1, y1, z1 = hi
        verts = [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
                 (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)]
        if matrix is not None:
            verts = [tuple(matrix @ Vector(v)) for v in verts]
        faces = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
        self.add(color, verts, faces)

    def cbox(self, color, center, size, matrix=None):
        """가운데와 크기로 상자. matrix는 상자 가운데 기준."""
        cx, cy, cz = center
        sx, sy, sz = size[0] / 2, size[1] / 2, size[2] / 2
        m = T(cx, cy, cz) @ (matrix if matrix is not None else Matrix.Identity(4))
        self.box(color, (-sx, -sy, -sz), (sx, sy, sz), m)

    def prism(self, color, outline, y0, y1, matrix=None):
        """xz 평면의 다각형을 y0~y1로 밀어낸 판 (볼록하지 않아도 된다: 앞뒤 면은 삼각형으로 나눈다)."""
        n = len(outline)
        bm = bmesh.new()
        front = [bm.verts.new((x, y0, z)) for x, z in outline]
        back = [bm.verts.new((x, y1, z)) for x, z in outline]
        f0 = bm.faces.new(front)
        f1 = bm.faces.new(list(reversed(back)))
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((front[i], front[j], back[j], back[i]))
        bmesh.ops.triangulate(bm, faces=[f0, f1])
        self.merge(color, bm, matrix)
        bm.free()

    def cylinder(self, color, a, b, r, seg=SEG, r2=None):
        a, b = Vector(a), Vector(b)
        axis = (b - a).normalized()
        q = axis.to_track_quat("Z", "Y")
        m = Matrix.Translation(a) @ q.to_matrix().to_4x4()
        length = (b - a).length
        r2 = r if r2 is None else r2
        ring0, ring1 = [], []
        for i in range(seg):
            t = 2 * math.pi * i / seg
            ring0.append(m @ Vector((math.cos(t) * r, math.sin(t) * r, 0)))
            ring1.append(m @ Vector((math.cos(t) * r2, math.sin(t) * r2, length)))
        verts = [tuple(v) for v in ring0 + ring1]
        faces = [tuple(range(seg - 1, -1, -1)), tuple(range(seg, 2 * seg))]
        for i in range(seg):
            j = (i + 1) % seg
            faces.append((i, j, seg + j, seg + i))
        self.add(color, verts, faces)

    def sphere(self, color, c, r, seg=10, rings=6, scale=(1, 1, 1), matrix=None):
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=r)
        m = T(*c) @ (matrix if matrix is not None else Matrix.Identity(4)) @ S(*scale)
        self.merge(color, bm, m)
        bm.free()

    def blob(self, color, c, r, scale=(1, 1, 1), seed=0, subdiv=1, rough=0.18):
        """울퉁불퉁한 덩어리(가랜드 잎·눈 덩이)."""
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=r)
        rnd = random.Random(seed)
        for v in bm.verts:
            v.co *= 1 + rnd.uniform(-rough, rough)
        self.merge(color, bm, T(*c) @ S(*scale))
        bm.free()

    def finish(self):
        objs = []
        for color, bm in sorted(self.bms.items()):
            bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            me = bpy.data.meshes.new(f"{self.name}_{color}")
            bm.to_mesh(me)
            bm.free()
            obj = bpy.data.objects.new(f"{self.name}_{color}", me)
            obj.data.materials.append(material(color))
            bpy.context.scene.collection.objects.link(obj)
            objs.append(obj)
        return objs


_mats = {}


def material(color):
    if color not in _mats:
        r, g, b = ((c / 255) ** 2.2 for c in COLORS[color])
        m = bpy.data.materials.new(color)
        m.use_nodes = True
        bsdf = m.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Base Color"].default_value = (r, g, b, 1)
        bsdf.inputs["Roughness"].default_value = 0.75
        mat = MATERIAL.get(color)
        if mat == "Neon":
            bsdf.inputs["Emission Color"].default_value = (r, g, b, 1)
            bsdf.inputs["Emission Strength"].default_value = 4.0
        elif mat == "Metal":
            bsdf.inputs["Metallic"].default_value = 0.8
            bsdf.inputs["Roughness"].default_value = 0.35
        elif mat == "Glass":
            bsdf.inputs["Transmission Weight"].default_value = 0.85
            bsdf.inputs["Roughness"].default_value = 0.05
        _mats[color] = m
    return _mats[color]


# ---------------------------------------------------------------- 모양 (xz 평면 외곽선)
def arch_outline(w, h, arch, z0, steps=14):
    """아래가 평평하고 위가 둥근 간판 모양."""
    pts = [(-w / 2, z0), (w / 2, z0), (w / 2, z0 + h)]
    for i in range(1, steps):
        t = i / steps
        x = w / 2 - w * t
        pts.append((x, z0 + h + arch * math.sin(math.pi * t)))
    pts.append((-w / 2, z0 + h))
    return pts


def shrink(outline, d):
    """외곽선을 가운데 쪽으로 d만큼 줄인다 (볼록에 가까운 모양용)."""
    cx = sum(p[0] for p in outline) / len(outline)
    cz = sum(p[1] for p in outline) / len(outline)
    xs = [p[0] for p in outline]
    zs = [p[1] for p in outline]
    w, h = max(xs) - min(xs), max(zs) - min(zs)
    kx, kz = (w - 2 * d) / w, (h - 2 * d) / h
    return [(cx + (x - cx) * kx, cz + (z - cz) * kz) for x, z in outline]


def star_outline(r, inner=0.45, n=5, cx=0.0, cz=0.0, rot=math.pi / 2):
    pts = []
    for i in range(2 * n):
        rr = r if i % 2 == 0 else r * inner
        a = rot + math.pi * i / n
        pts.append((cx + math.cos(a) * rr, cz + math.sin(a) * rr))
    return pts


def circle_outline(r, cx=0.0, cz=0.0, seg=16, sx=1.0):
    return [(cx + math.cos(2 * math.pi * i / seg) * r * sx, cz + math.sin(2 * math.pi * i / seg) * r) for i in range(seg)]


def heart_outline(r, cx=0.0, cz=0.0, seg=24):
    pts = []
    for i in range(seg):
        t = 2 * math.pi * i / seg
        x = 16 * math.sin(t) ** 3
        z = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append((cx + x * r / 16, cz + z * r / 16))
    return pts


def banner_outline(w, top, h, point):
    """위가 평평하고 아래가 뾰족한 걸개(방패) 모양."""
    return [(-w / 2, top), (-w / 2, top - h), (0, top - h - point), (w / 2, top - h), (w / 2, top)]


def gear_outline(r, teeth=8, depth=0.22):
    pts = []
    n = teeth * 4
    for i in range(n):
        a = 2 * math.pi * i / n
        k = i % 4
        rr = r if k in (1, 2) else r - depth
        pts.append((math.cos(a) * rr, math.sin(a) * rr))
    return pts


def flask_outline(s, cx=0.0, cz=0.0):
    """둥근 물약병 옆모습 (아이콘용)."""
    pts = []
    for i in range(18):
        a = -math.pi / 2 + math.radians(-55) + 2 * math.pi * i / 18 * (290 / 360)
        pts.append((cx + math.cos(a) * s, cz + math.sin(a) * s))
    pts = [(cx + 0.28 * s, cz + 0.95 * s), (cx + 0.28 * s, cz + 1.55 * s), (cx + 0.42 * s, cz + 1.7 * s),
           (cx - 0.42 * s, cz + 1.7 * s), (cx - 0.28 * s, cz + 1.55 * s), (cx - 0.28 * s, cz + 0.95 * s)]
    body = []
    for i in range(20):
        a = math.radians(105) + math.radians(330) * i / 19
        body.append((cx + math.cos(a) * s, cz + math.sin(a) * s))
    return [pts[5]] + body + [pts[0], pts[1], pts[2], pts[3], pts[4]]


# ---------------------------------------------------------------- 3D 글자
_font = None


def text_mesh(body, size, extrude, offset=0.0, bevel=0.0):
    """글자를 메시로 바꾼 bmesh. xy 평면, 가운데 정렬, 두께는 z ±extrude."""
    global _font
    if _font is None:
        _font = bpy.data.fonts.load(FONT_PATH)
    cu = bpy.data.curves.new("txt", "FONT")
    cu.body = body
    cu.font = _font
    cu.size = size
    cu.extrude = extrude
    cu.offset = offset
    cu.bevel_depth = bevel
    cu.bevel_resolution = 0
    cu.resolution_u = 3
    cu.align_x = "CENTER"
    cu.align_y = "CENTER"
    cu.space_character = 1.02
    ob = bpy.data.objects.new("txt", cu)
    bpy.context.scene.collection.objects.link(ob)
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    me = ev.to_mesh()
    bm = bmesh.new()
    bm.from_mesh(me)
    ev.to_mesh_clear()
    bpy.data.objects.remove(ob)
    bpy.data.curves.remove(cu)
    return bm


def bm_bounds(bm):
    xs = [v.co.x for v in bm.verts]
    ys = [v.co.y for v in bm.verts]
    return min(xs), max(xs), min(ys), max(ys)


def lettering(b, text, cx, cz, front_y, max_w, max_h, front, outline):
    """간판 글자: 테두리 층(outline 색, 조금 굵게) + 앞면(front 색). front_y는 간판 판 앞면."""
    probe = text_mesh(text, 1.0, 0.1)
    x0, x1, y0, y1 = bm_bounds(probe)
    probe.free()
    size = min(max_w / (x1 - x0), max_h / (y1 - y0))
    e_back, e_front = 0.09, 0.15
    # 테두리 층: 글자보다 굵게(offset), 판에서 e_back*2 만큼 나온다
    back = text_mesh(text, size, e_back, offset=0.055 * size)
    # 앞면: 테두리보다 더 나오고, 가장자리를 살짝 깎는다
    face = text_mesh(text, size, e_front, offset=0.0, bevel=0.025 * size)
    for bm, e, color in ((back, e_back, outline), (face, e_front + 0.02, front)):
        bx0, bx1, by0, by1 = bm_bounds(bm)
        ox, oz = (bx0 + bx1) / 2, (by0 + by1) / 2
        # xy 평면의 글자를 xz 평면(앞이 -y)으로 세운다
        m = T(cx, front_y - e, cz) @ rot_x(math.pi / 2) @ T(-ox, -oz, 0)
        b.merge(color, bm, m)
        bm.free()
    return size


# ---------------------------------------------------------------- 작은 장식
def garland_run(b, pts, seed, bulbs=True, baubles=("Red", "Gold"), blob_r=0.32, step=0.42):
    """점들을 잇는 가랜드(초록 덩어리) + 전구 + 방울."""
    rnd = random.Random(seed)
    path = [Vector(p) for p in pts]
    total = sum((path[i + 1] - path[i]).length for i in range(len(path) - 1))
    n = max(2, int(total / step))
    def at(t):
        d = t * total
        for i in range(len(path) - 1):
            seg = (path[i + 1] - path[i]).length
            if d <= seg or i == len(path) - 2:
                return path[i].lerp(path[i + 1], min(1.0, d / seg if seg else 0))
            d -= seg
        return path[-1]
    for i in range(n + 1):
        p = at(i / n)
        jitter = Vector((rnd.uniform(-0.08, 0.08), rnd.uniform(-0.08, 0.08), rnd.uniform(-0.08, 0.08)))
        color = "Garland" if rnd.random() < 0.65 else "GarlandLight"
        b.blob(color, tuple(p + jitter), blob_r * rnd.uniform(0.85, 1.15), seed=seed * 1000 + i)
    if bulbs:
        nb = max(2, int(total / 1.1))
        for i in range(nb):
            p = at((i + 0.5) / nb) + Vector((0, -blob_r * 0.9, rnd.uniform(-0.1, 0.1)))
            b.sphere("GlowWarm", tuple(p), 0.13, seg=6, rings=4)
    if baubles:
        nb = max(1, int(total / 2.6))
        for i in range(nb):
            p = at((i + 0.25 + rnd.uniform(-0.1, 0.1)) / nb) + Vector((0, -blob_r * 0.6, -blob_r * 0.9))
            b.sphere(baubles[i % len(baubles)], tuple(p), 0.2, seg=8, rings=6)


def sag(x0, x1, y, z, depth, n=12):
    return [(x0 + (x1 - x0) * i / n, y, z - depth * math.sin(math.pi * i / n)) for i in range(n + 1)]


def bauble(b, c, r, color):
    x, y, z = c
    b.sphere(color, c, r, seg=10, rings=7)
    b.cylinder("Gold", (x, y, z + r * 0.85), (x, y, z + r * 1.2), r * 0.28, seg=8)


def hang(b, x, y, z_top, z_obj):
    """끈 (얇은 막대)."""
    b.cylinder("WoodDeep", (x, y, z_top), (x, y, z_obj), 0.03, seg=4)


def gift(b, c, size, box, ribbon, rot=0.0):
    sx, sy, sz = size
    m = T(*c) @ rot_z(rot)
    b.box(box, (-sx / 2, -sy / 2, 0), (sx / 2, sy / 2, sz), m)
    rw = min(sx, sy) * 0.16
    b.box(ribbon, (-rw / 2, -sy / 2 - 0.02, -0.01), (rw / 2, sy / 2 + 0.02, sz + 0.02), m)
    b.box(ribbon, (-sx / 2 - 0.02, -rw / 2, -0.01), (sx / 2 + 0.02, rw / 2, sz + 0.02), m)
    lr = min(sx, sy) * 0.2
    for a in (0.6, -0.6):
        b.sphere(ribbon, (0, 0, 0), lr, seg=8, rings=5, scale=(1.0, 0.45, 0.7),
                 matrix=m @ T(math.sin(a) * lr, 0, sz + lr * 0.5) @ rot_y(a) @ rot_z(math.pi / 2))


def star3d(b, c, r, depth, color, facing=0.0, inner=0.45):
    """통통한 입체 별: 외곽선 꼭짓점과 앞뒤 가운데 꼭짓점을 잇는다. facing: z축 회전(0이면 -y를 본다)."""
    pts = star_outline(r, inner)
    m = T(*c) @ rot_z(facing)
    verts = [tuple(m @ Vector((x, 0, z))) for x, z in pts]
    verts.append(tuple(m @ Vector((0, -depth, 0))))
    verts.append(tuple(m @ Vector((0, depth, 0))))
    n = len(pts)
    faces = []
    for i in range(n):
        j = (i + 1) % n
        faces.append((i, j, n))
        faces.append((j, i, n + 1))
    b.add(color, verts, faces)


def gingerbread(b, c, s, facing=0.0):
    m = T(*c) @ rot_z(facing)
    th = 0.12 * s
    b.prism("Cookie", circle_outline(0.32 * s, 0, 0.55 * s, 12), -th, th, m)
    body = [(-0.22 * s, 0.25 * s), (-0.62 * s, 0.2 * s), (-0.62 * s, 0.02 * s), (-0.26 * s, 0.0), (-0.36 * s, -0.55 * s),
            (-0.14 * s, -0.6 * s), (0, -0.25 * s), (0.14 * s, -0.6 * s), (0.36 * s, -0.55 * s), (0.26 * s, 0.0),
            (0.62 * s, 0.02 * s), (0.62 * s, 0.2 * s), (0.22 * s, 0.25 * s)]
    b.prism("Cookie", body, -th, th, m)
    for x, z in ((-0.1 * s, 0.6 * s), (0.1 * s, 0.6 * s)):
        b.sphere("WoodDeep", tuple(m @ Vector((x, -th - 0.01, z))), 0.045 * s, seg=6, rings=4)
    for z in (0.12 * s, -0.08 * s):
        b.sphere("Red", tuple(m @ Vector((0, -th - 0.01, z))), 0.06 * s, seg=6, rings=4)
    for x0, x1, z in ((-0.6 * s, -0.42 * s, 0.11 * s), (0.42 * s, 0.6 * s, 0.11 * s)):
        b.box("Cream", (x0, -th - 0.03, z - 0.025 * s), (x1, -th, z + 0.025 * s), m)
    b.box("Cream", (-0.14 * s, -th - 0.03, 0.43 * s), (0.14 * s, -th, 0.47 * s), m)


def heart_cookie(b, c, s, facing=0.0):
    m = T(*c) @ rot_z(facing)
    b.prism("Cookie", heart_outline(0.5 * s), -0.1 * s, 0.1 * s, m)
    b.prism("Cream", heart_outline(0.38 * s), -0.13 * s, -0.09 * s, m)
    b.prism("Red", heart_outline(0.3 * s), -0.15 * s, -0.12 * s, m)


def snowflake(b, c, r, facing=0.0):
    m = T(*c) @ rot_z(facing)
    for k in range(3):
        a = math.pi * k / 3
        rm = m @ rot_y(a)
        b.box("Snow", (-r, -0.05, -0.06), (r, 0.05, 0.06), rm)
        for sgn in (-1, 1):
            for br in (0.55, 0.8):
                bm_ = rm @ T(sgn * r * br, 0, 0)
                for t in (0.7, -0.7):
                    b.box("Snow", (0, -0.04, -0.04), (r * 0.28, 0.04, 0.04), bm_ @ rot_y(t if sgn > 0 else math.pi - t))


def lantern(b, x, y, z, side):
    """기둥에 단 등불. side: -1 왼쪽, 1 오른쪽 (팔이 바깥으로)."""
    ax = x + side * 0.75
    b.box("Iron", (min(x, ax) - 0.05, y - 0.06, z + 1.15), (max(x, ax) + 0.05, y + 0.06, z + 1.27))
    b.cylinder("Iron", (ax, y, z + 1.2), (ax, y, z + 0.95), 0.04, seg=6)
    # 지붕(피라미드) + 고리
    b.cylinder("Iron", (ax, y, z + 0.55), (ax, y, z + 0.95), 0.42, seg=4, r2=0.06)
    b.box("Iron", (ax - 0.36, y - 0.36, z + 0.48), (ax + 0.36, y + 0.36, z + 0.58))
    # 유리(빛) + 모서리 살
    b.box("GlowWarm", (ax - 0.26, y - 0.26, z - 0.42), (ax + 0.26, y + 0.26, z + 0.48))
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.box("Iron", (ax + sx * 0.29 - 0.04, y + sy * 0.29 - 0.04, z - 0.45), (ax + sx * 0.29 + 0.04, y + sy * 0.29 + 0.04, z + 0.5))
    b.box("Iron", (ax - 0.34, y - 0.34, z - 0.55), (ax + 0.34, y + 0.34, z - 0.42))
    b.cylinder("Iron", (ax, y, z - 0.55), (ax, y, z - 0.75), 0.12, seg=6, r2=0.02)


def snow_cap(b, x0, x1, y0, y1, z, thick, seed, drips=True):
    """둥근 모서리 눈 덮개 + 고드름처럼 흘러내린 눈."""
    rnd = random.Random(seed)
    r = thick / 2
    b.box("Snow", (x0, y0 + r, z), (x1, y1 - r, z + thick))
    for yy in (y0 + r, y1 - r):
        b.cylinder("Snow", (x0, yy, z + r), (x1, yy, z + r), r, seg=10)
    for xx in (x0, x1):
        b.sphere("Snow", (xx, (y0 + y1) / 2, z + r), r, seg=8, rings=5, scale=(1, (y1 - y0) / (2 * r), 1))
    # 위가 살짝 봉긋하게
    n = int((x1 - x0) / 1.4)
    for i in range(n):
        x = x0 + (i + 0.5) * (x1 - x0) / n + rnd.uniform(-0.2, 0.2)
        b.sphere("Snow", (x, (y0 + y1) / 2 + rnd.uniform(-0.3, 0.3), z + thick * 0.85), thick * rnd.uniform(0.6, 0.9),
                 seg=8, rings=5, scale=(1.6, (y1 - y0) * 0.35 / thick, 0.55))
    if drips:  # 앞 가장자리로 둥글게 흘러내린 눈 (겹쳐서 물결처럼)
        n = int((x1 - x0) / 1.25)
        for i in range(n):
            x = x0 + 0.5 + (i + 0.5 + rnd.uniform(-0.2, 0.2)) * (x1 - x0 - 1.0) / n
            h = rnd.uniform(0.0, 0.5)
            b.sphere("Snow", (x, y0 + r * 0.75, z + r * 0.35 - h * 0.35), r * rnd.uniform(0.85, 1.0), seg=10, rings=6,
                     scale=(1.9, 0.85, 1 + h))


def snow_pile(b, c, r, seed):
    rnd = random.Random(seed)
    for i in range(3):
        b.blob("Snow", (c[0] + rnd.uniform(-r, r) * 0.5, c[1] + rnd.uniform(-r, r) * 0.5, c[2] - 0.1),
               r * rnd.uniform(0.6, 1.0), scale=(1.3, 1.1, 0.4), seed=seed * 7 + i, subdiv=2, rough=0.05)


def hammer(b, c, length, angle, color_head="Iron", color_handle="WoodLight", facing_y=0.0):
    """xz 평면에 비스듬히 놓인 망치. angle: z축에서 기운 각(라디안)."""
    m = T(*c) @ rot_y(angle)
    w = length * 0.09
    b.box(color_handle, (-w / 2, facing_y - w / 2, -length / 2), (w / 2, facing_y + w / 2, length / 2), m)
    hw, hh = length * 0.42, length * 0.18
    b.box(color_head, (-hw / 2, facing_y - hh / 2, length / 2 - hh * 0.4), (hw / 2, facing_y + hh / 2, length / 2 + hh * 0.6), m)


def book(b, c, size, color, rot=0.0, lying=True):
    sx, sy, sz = size
    m = T(*c) @ rot_z(rot)
    b.box(color, (-sx / 2, -sy / 2, 0), (sx / 2, sy / 2, sz), m)
    b.box("Paper", (-sx / 2 + 0.05, -sy / 2 - 0.02, 0.05), (sx / 2 + 0.02, sy / 2 - 0.08, sz - 0.05), m)
    b.box("Gold", (-sx / 2 - 0.01, -sy / 2 + 0.08, sz * 0.35), (-sx / 2 + 0.02, sy / 2 - 0.08, sz * 0.45), m)


def scroll(b, c, length, r, rot=0.0, tilt=0.0):
    m = T(*c) @ rot_z(rot) @ rot_y(tilt)
    a, e = m @ Vector((-length / 2, 0, 0)), m @ Vector((length / 2, 0, 0))
    b.cylinder("Paper", tuple(a), tuple(e), r, seg=10)
    for t in (0.0, 1.0):
        p0 = a.lerp(e, t)
        d = (e - a).normalized() * 0.08 * (1 if t == 0 else -1)
        b.cylinder("Cookie", tuple(p0 - d), tuple(p0 + d * 0.1), r * 1.2, seg=8)
    mid0, mid1 = a.lerp(e, 0.45), a.lerp(e, 0.55)
    b.cylinder("Red", tuple(mid0), tuple(mid1), r * 1.08, seg=10)


def flask(b, c, r, liquid, round_body=True, h=None):
    """물약병: 유리 몸통 + 빛나는 물약 + 목 + 코르크."""
    x, y, z = c  # 바닥 가운데
    if round_body:
        b.sphere("Glass", (x, y, z + r), r, seg=10, rings=7)
        b.sphere(liquid, (x, y, z + r * 0.9), r * 0.82, seg=10, rings=7, scale=(1, 1, 0.92))
        top = z + 2 * r
    else:
        hh = h or r * 2.4
        b.cylinder("Glass", (x, y, z), (x, y, z + hh), r, seg=10)
        b.cylinder(liquid, (x, y, z + 0.04), (x, y, z + hh * 0.72), r * 0.84, seg=10)
        top = z + hh
    b.cylinder("Glass", (x, y, top - r * 0.15), (x, y, top + r * 0.55), r * 0.36, seg=8)
    b.cylinder("Cork", (x, y, top + r * 0.5), (x, y, top + r * 0.85), r * 0.32, seg=8, r2=r * 0.36)


def crate(b, c, size):
    sx, sy, sz = size
    x, y, z = c
    b.box("WoodDark", (x - sx / 2, y - sy / 2, z), (x + sx / 2, y + sy / 2, z + 0.1))
    for k in range(2):
        z0 = z + 0.1 + k * (sz - 0.1) / 2
        z1 = z0 + (sz - 0.1) / 2 - 0.05
        b.box("WoodLight", (x - sx / 2, y - sy / 2, z0), (x + sx / 2, y - sy / 2 + 0.08, z1))
        b.box("WoodLight", (x - sx / 2, y + sy / 2 - 0.08, z0), (x + sx / 2, y + sy / 2, z1))
        b.box("WoodLight", (x - sx / 2, y - sy / 2, z0), (x - sx / 2 + 0.08, y + sy / 2, z1))
        b.box("WoodLight", (x + sx / 2 - 0.08, y - sy / 2, z0), (x + sx / 2, y + sy / 2, z1))
    for sx_ in (-1, 1):
        for sy_ in (-1, 1):
            b.box("WoodDark", (x + sx_ * sx / 2 - 0.1, y + sy_ * sy / 2 - 0.1, z), (x + sx_ * sx / 2 + 0.1, y + sy_ * sy / 2 + 0.1, z + sz))


def wreath(b, c, r, seed, facing=0.0):
    m = T(*c) @ rot_z(facing)
    for i in range(14):
        a = 2 * math.pi * i / 14
        p = m @ Vector((math.cos(a) * r, 0, math.sin(a) * r))
        b.blob("Garland" if i % 3 else "GarlandLight", tuple(p), r * 0.38, seed=seed + i)
    for i in range(4):
        a = 2 * math.pi * (i + 0.5) / 4 + 0.3
        p = m @ Vector((math.cos(a) * r, -r * 0.3, math.sin(a) * r))
        b.sphere("Red", tuple(p), r * 0.16, seg=6, rings=4)
    p = m @ Vector((0, -r * 0.35, -r))
    b.sphere("Red", tuple(p + Vector((-r * 0.22, 0, 0))), r * 0.2, seg=8, rings=5, scale=(1.3, 0.6, 0.9))
    b.sphere("Red", tuple(p + Vector((r * 0.22, 0, 0))), r * 0.2, seg=8, rings=5, scale=(1.3, 0.6, 0.9))


# ---------------------------------------------------------------- 부스 공통 뼈대
def awning_z(y):
    t = (y - AWN_BACK[0]) / (AWN_FRONT[0] - AWN_BACK[0])
    return AWN_BACK[1] + (AWN_FRONT[1] - AWN_BACK[1]) * t + AWN_BULGE * math.sin(math.pi * t)


def frame(b, k):
    counter = k.get("counter", True)
    # 바닥 판·뒷벽·옆벽 (계산대 없는 부스는 앞 기둥 앞까지 마루를 깐다: 들어가서 설 자리)
    b.box("WoodDark", (-HW, COUNTER_FRONT if counter else FRONT_Y - 0.5, 0), (HW, BACK_Y, FLOOR_TOP))
    n = 16
    for i in range(n):  # 뒷벽 세로 판자
        x0 = -HW + 2 * HW * i / n
        x1 = x0 + 2 * HW / n - 0.06
        b.box("WoodDark" if i % 2 else "Wood", (x0, BACK_Y - 0.3, 0), (x1, BACK_Y, ROOF_Z[0]))
    b.box("WoodDeep", (-HW, BACK_Y - 0.1, 0), (HW, BACK_Y + 0.1, ROOF_Z[0]))
    for sx in (-1, 1):  # 옆벽 가로 판자 (뒤쪽 절반은 지붕까지, 앞쪽은 계산대 높이까지)
        z = 0.0
        row = 0
        while z < ROOF_Z[0] - 0.1:
            z1 = min(z + 0.85, ROOF_Z[0])
            y0 = COUNTER_FRONT if (counter and z < COUNTER_TOP) else -0.4
            color = "Wood" if row % 2 == 0 else "WoodLight"
            b.box(color, (sx * HW - 0.17, y0, z), (sx * HW + 0.17, BACK_Y, z1 - 0.05))
            z = z1
            row += 1
        b.box("WoodDeep", (sx * HW - 0.12, -0.4, 0), (sx * HW + 0.12, BACK_Y, ROOF_Z[0]))
    # 기둥 4개 + 차양 받침 까치발
    top_front = awning_z(FRONT_Y) - AWN_THICK
    for sx in (-1, 1):
        b.box("WoodDark", (sx * HW - POST / 2, FRONT_Y - POST / 2, 0), (sx * HW + POST / 2, FRONT_Y + POST / 2, top_front))
        b.box("WoodDark", (sx * HW - POST / 2, BACK_Y - POST / 2, 0), (sx * HW + POST / 2, BACK_Y + POST / 2, ROOF_Z[0]))
        # 기둥 머리 장식
        b.box("WoodDeep", (sx * HW - 0.45, FRONT_Y - 0.45, top_front - 0.4), (sx * HW + 0.45, FRONT_Y + 0.45, top_front))
        # 앞 기둥에서 지붕 앞 보까지 가로 보
        b.box("WoodDark", (sx * HW - 0.25, FRONT_Y, top_front - 0.5), (sx * HW + 0.25, ROOF_Y[0] + 0.3, top_front - 0.15))
    # 차양 밑 가로 보 (앞 기둥 사이)
    b.box("WoodDark", (-HW, FRONT_Y - 0.25, top_front - 0.55), (HW, FRONT_Y + 0.25, top_front - 0.1))

    if counter:
        counter_front(b, k)
    roof_awning(b, k)


def counter_front(b, k):
    # 계산대: 몸통 + 앞판 세로 판자 + 윗판 + 아래 띠
    b.box("WoodDark", (-HW + 0.2, COUNTER_FRONT + 0.15, 0), (HW - 0.2, -0.8, COUNTER_TOP - 0.3))
    plank = k["plank"]
    n = 15
    for i in range(n):
        x0 = -HW + 0.35 + (2 * HW - 0.7) * i / n
        x1 = x0 + (2 * HW - 0.7) / n - 0.07
        z_top = COUNTER_TOP - 0.3
        b.box(plank if i % 3 else ("WoodLight" if plank == "Wood" else plank), (x0, COUNTER_FRONT, 0.55), (x1, COUNTER_FRONT + 0.2, z_top))
    b.box("WoodDeep", (-HW + 0.2, COUNTER_FRONT - 0.05, 0), (HW - 0.2, COUNTER_FRONT + 0.25, 0.55))
    b.box("WoodDeep", (-HW + 0.2, COUNTER_FRONT - 0.05, COUNTER_TOP - 0.45), (HW - 0.2, COUNTER_FRONT + 0.25, COUNTER_TOP - 0.3))
    b.box("WoodLight", (-HW - 0.3, COUNTER_FRONT - 0.45, COUNTER_TOP - 0.3), (HW + 0.3, -0.5, COUNTER_TOP))
    b.box("Wood", (-HW - 0.3, COUNTER_FRONT - 0.45, COUNTER_TOP - 0.38), (HW + 0.3, COUNTER_FRONT - 0.3, COUNTER_TOP - 0.3))

    # 계산대 가운데 걸개(방패) + 금테 + 아이콘
    top = COUNTER_TOP - 0.45
    bw, bh, bp = 3.3, 2.0, 0.7
    by = COUNTER_FRONT - 0.04
    b.prism("Gold", banner_outline(bw + 0.24, top + 0.05, bh + 0.05, bp + 0.12), by - 0.08, by)
    b.prism(k["banner"], banner_outline(bw, top, bh, bp), by - 0.16, by - 0.07)
    b.box("WoodDeep", (-bw / 2 - 0.25, by - 0.25, top - 0.12), (bw / 2 + 0.25, by, top + 0.12))
    icon(b, k["icon"], 0.0, top - 1.05, by - 0.16, 0.85)

    # 계산대 앞 가랜드 + 전구 + 방울
    garland_run(b, sag(-HW - 0.2, HW + 0.2, COUNTER_FRONT - 0.55, COUNTER_TOP - 0.25, 0.35, 16), seed=11)
    # 계산대 위 양 끝 눈
    for x in (-HW + 0.6, HW - 0.6):
        b.sphere("Snow", (x, (COUNTER_FRONT - 0.45 - 0.5) / 2 - 0.2, COUNTER_TOP), 0.45, seg=8, rings=5, scale=(1.4, 1.0, 0.4))


def roof_awning(b, k):
    # 지붕 판 + 눈
    b.box("WoodDeep", (-ROOF_X, ROOF_Y[0], ROOF_Z[0]), (ROOF_X, ROOF_Y[1], ROOF_Z[1]))
    b.box("RedDark" if k["banner"] == "Red" else "GreenDark", (-ROOF_X - 0.05, ROOF_Y[0] - 0.05, ROOF_Z[0] + 0.15), (ROOF_X + 0.05, ROOF_Y[0] + 0.1, ROOF_Z[1] - 0.1))
    snow_cap(b, -ROOF_X - 0.15, ROOF_X + 0.15, ROOF_Y[0] - 0.3, ROOF_Y[1] + 0.3, ROOF_Z[1] - 0.05, 0.6, seed=21)

    # 차양: 줄무늬마다 볼록한 띠 + 앞 끝 물결 자락
    colors = k["awning"]
    steps_y = 10
    for i in range(STRIPES):
        x0 = -AWN_X + 2 * AWN_X * i / STRIPES
        x1 = x0 + 2 * AWN_X / STRIPES
        color = colors[i % len(colors)]
        verts, faces = [], []
        nu = 4
        for j in range(steps_y + 1):
            t = j / steps_y
            y = AWN_BACK[0] + (AWN_FRONT[0] - AWN_BACK[0]) * t
            z = awning_z(y)
            for u in range(nu + 1):
                x = x0 + (x1 - x0) * u / nu
                puff = 0.12 * math.sin(math.pi * u / nu) * math.sin(math.pi * min(1.0, t * 1.3))
                verts.append((x, y, z + puff))
                verts.append((x, y, z + puff - AWN_THICK))
        row = 2 * (nu + 1)
        for j in range(steps_y):
            for u in range(nu):
                a = j * row + 2 * u
                b_ = a + 2
                c_ = a + row + 2
                d_ = a + row
                faces.append((a, d_, c_, b_))
                faces.append((a + 1, b_ + 1, c_ + 1, d_ + 1))
        for j in range(steps_y):  # 옆면
            for u in (0, nu):
                a = j * row + 2 * u
                faces.append((a, a + 1, a + row + 1, a + row))
        b.add(color, verts, faces)
        # 자락: 위 네모 + 아래 반원
        zf = awning_z(AWN_FRONT[0]) - AWN_THICK + 0.05
        w = x1 - x0
        flap = [(x0, zf), (x0, zf - FLAP_TOP)]
        for s in range(1, 10):
            a = math.pi + math.pi * s / 10
            flap.append(((x0 + x1) / 2 + math.cos(a) * w / 2, zf - FLAP_TOP + math.sin(a) * w * FLAP_ROUND))
        flap += [(x1, zf - FLAP_TOP), (x1, zf)]
        b.prism(color, flap, AWN_FRONT[0] - 0.08, AWN_FRONT[0] + 0.08)
        # 자락 끝 전구
        b.cylinder("Iron", ((x0 + x1) / 2, AWN_FRONT[0] - 0.1, zf - FLAP_TOP - w * FLAP_ROUND), ((x0 + x1) / 2, AWN_FRONT[0] - 0.1, zf - FLAP_TOP - w * FLAP_ROUND - 0.18), 0.03, seg=4)
        b.sphere("GlowWarm", ((x0 + x1) / 2, AWN_FRONT[0] - 0.1, zf - FLAP_TOP - w * FLAP_ROUND - 0.32), 0.16, seg=8, rings=5, scale=(1, 1, 1.3))
    # 차양 앞 테두리 끈 + 자락 사이 전구 줄
    zf = awning_z(AWN_FRONT[0]) - AWN_THICK + 0.05
    b.cylinder("Gold", (-AWN_X, AWN_FRONT[0] - 0.12, zf), (AWN_X, AWN_FRONT[0] - 0.12, zf), 0.07, seg=6)
    # 차양 위 눈 (뒤쪽만 살짝)
    rnd = random.Random(31)
    for i in range(9):
        x = -AWN_X + 0.9 + i * (2 * AWN_X - 1.8) / 8 + rnd.uniform(-0.3, 0.3)
        y = AWN_BACK[0] - rnd.uniform(0.6, 1.6)
        b.sphere("Snow", (x, y, awning_z(y) + 0.05), rnd.uniform(0.4, 0.65), seg=8, rings=5, scale=(1.5, 1.0, 0.35))

    # 등불 (앞 기둥 바깥)
    for sx in (-1, 1):
        lantern(b, sx * (HW + POST / 2), FRONT_Y, 7.3, sx)

    # 땅의 눈 무더기
    for i, (x, y) in enumerate(((-HW - 0.6, FRONT_Y - 0.4), (HW + 0.6, FRONT_Y - 0.4), (-HW - 0.5, BACK_Y), (HW + 0.5, BACK_Y))):
        snow_pile(b, (x, y, 0.05), 0.9, seed=40 + i)


def icon(b, kind, cx, cz, front_y, s):
    """걸개·간판 위 아이콘 (판 앞에 붙는 금색 입체)."""
    if kind == "star":
        star3d(b, (cx, front_y - 0.02, cz), s * 0.75, 0.22 * s, "Gold")
    elif kind == "flask":
        b.prism("Gold", flask_outline(0.45 * s, cx, cz - 0.4 * s), front_y - 0.12, front_y)
        b.prism("Cream", flask_outline(0.32 * s, cx, cz - 0.4 * s + 0.0), front_y - 0.16, front_y - 0.1)
    elif kind == "hammers":
        for a in (math.radians(40), math.radians(-40)):
            hammer(b, (cx, 0, cz), 1.3 * s, a, color_head="Gold", color_handle="Gold", facing_y=front_y - 0.12)


def sign(b, k):
    w = k["sign_w"]
    outer = arch_outline(w, SIGN_H, SIGN_ARCH, SIGN_Z0)
    # 받침 기둥 (지붕 위)
    for sx in (-1, 1):
        b.box("WoodDeep", (sx * w * 0.32 - 0.25, SIGN_Y + 0.4, ROOF_Z[1] - 0.2), (sx * w * 0.32 + 0.25, SIGN_Y + 0.9, SIGN_Z0 + 1.0))
    # 나무 테두리 판 → 금테 → 색 판 (앞으로 갈수록 작게)
    b.prism("WoodDark", outer, SIGN_Y, SIGN_Y + 0.5)
    b.prism("Wood", shrink(outer, 0.12), SIGN_Y - 0.06, SIGN_Y + 0.05)
    b.prism(k["panel_edge"], shrink(outer, 0.34), SIGN_Y - 0.1, SIGN_Y - 0.04)
    b.prism(k["panel"], shrink(outer, 0.46), SIGN_Y - 0.14, SIGN_Y - 0.08)
    face_y = SIGN_Y - 0.14
    # 위 눈 (아치 따라)
    rnd = random.Random(51)
    n = 16
    for i in range(n + 1):
        t = i / n
        x = -w / 2 + w * t
        z = SIGN_Z0 + SIGN_H + SIGN_ARCH * math.sin(math.pi * t)
        r = rnd.uniform(0.32, 0.45)
        b.sphere("Snow", (x, SIGN_Y + 0.2, z + 0.05), r, seg=8, rings=5, scale=(1.4, 1.3, 0.8))
        if 0 < i < n and rnd.random() < 0.45:
            b.sphere("Snow", (x + rnd.uniform(-0.2, 0.2), SIGN_Y - 0.12, z - 0.2), r * 0.6, seg=6, rings=4, scale=(0.9, 0.7, 1.4))
    for sx in (-1, 1):  # 옆 위 끝 눈
        b.sphere("Snow", (sx * w / 2, SIGN_Y + 0.2, SIGN_Z0 + SIGN_H + 0.05), 0.42, seg=8, rings=5, scale=(1.2, 1.3, 0.8))
    # 가랜드 (아치 따라, 앞쪽) + 전구
    pts = []
    for i in range(17):
        t = i / 16
        pts.append((-w / 2 + 0.1 + (w - 0.2) * t, SIGN_Y - 0.25, SIGN_Z0 + SIGN_H + SIGN_ARCH * math.sin(math.pi * t) - 0.12))
    garland_run(b, pts, seed=61, blob_r=0.26, step=0.38, baubles=("Red", "Gold"))
    # 아래 가장자리 짧은 가랜드 양쪽 끝
    for sx in (-1, 1):
        garland_run(b, sag(sx * w / 2 - 0.1, sx * (w / 2 - 2.2), SIGN_Y - 0.25, SIGN_Z0 + 0.15, 0.25, 5), seed=71 + sx, bulbs=False,
                    baubles=("Red",), blob_r=0.22)

    # 글자 (+ 양옆 아이콘)
    text_w = w - 1.6
    if k["icon"] == "star":
        text_w = w - 3.4
        for sx in (-1, 1):
            star3d(b, (sx * (w / 2 - 1.05), face_y - 0.02, SIGN_Z0 + SIGN_H * 0.5 + 0.1), 0.6, 0.22, "Gold")
    lettering(b, k["text"], 0.0, SIGN_Z0 + SIGN_H * 0.5 + 0.05, face_y, text_w, SIGN_H * 0.6, "Cream", k["outline"])

    # 꼭대기 장식
    top = SIGN_Z0 + SIGN_H + SIGN_ARCH
    if k["icon"] == "star":  # 빨간 리본
        cz = top + 0.25
        y = SIGN_Y - 0.35
        for sx in (-1, 1):
            b.sphere("Red", (sx * 0.55, y, cz + 0.05), 0.48, seg=10, rings=6, scale=(1.25, 0.45, 0.75), matrix=rot_y(sx * 0.35))
            tail = [(0, 0), (sx * 0.28, -0.05), (sx * 0.62, -1.0), (sx * 0.42, -0.86), (sx * 0.2, -1.02)]
            b.prism("RedDark", [(x + sx * 0.05, cz + z) for x, z in tail], y - 0.05, y + 0.08)
        b.sphere("RedDark", (0, y - 0.05, cz), 0.25, seg=8, rings=5, scale=(1, 0.8, 1))
        b.cylinder("Gold", (0, y - 0.1, top + 0.9), (0, y - 0.1, top + 1.15), 0.12, seg=6)
        b.sphere("Gold", (0, y - 0.1, top + 1.3), 0.25, seg=8, rings=5)
    else:  # 둥근 메달 + 아이콘
        mr = 1.0
        cz = top + 0.45
        y = SIGN_Y
        b.prism("WoodDark", circle_outline(mr + 0.15, 0, cz, 20), y - 0.05, y + 0.45)
        b.prism("Gold", circle_outline(mr, 0, cz, 20), y - 0.12, y)
        b.prism(k["panel"], circle_outline(mr - 0.12, 0, cz, 20), y - 0.16, y - 0.1)
        icon(b, k["icon"], 0.0, cz - 0.05, y - 0.16, 0.95)
        b.sphere("Snow", (0, y + 0.2, cz + mr + 0.1), 0.4, seg=8, rings=5, scale=(1.6, 1.2, 0.6))


# ---------------------------------------------------------------- 부스별 소품
def shelf(b, z, x0=-HW + 0.3, x1=HW - 0.3, depth=1.2):
    b.box("WoodLight", (x0, BACK_Y - 0.3 - depth, z - 0.15), (x1, BACK_Y - 0.3, z))
    b.box("WoodDark", (x0, BACK_Y - 0.3 - depth, z - 0.35), (x1, BACK_Y - 0.3 - depth + 0.12, z - 0.15))
    for x in (x0 + 0.6, (x0 + x1) / 2, x1 - 0.6):
        b.box("WoodDeep", (x - 0.08, BACK_Y - 0.45, z - 0.8), (x + 0.08, BACK_Y - 0.3, z - 0.15))


POTIONS = ["PotionPink", "PotionPurple", "PotionGreen", "PotionBlue", "PotionYellow", "PotionRed"]


def props_potion(b):
    rnd = random.Random(401)
    # 뒷벽 선반 두 단 + 병
    for row, z in enumerate((5.5, 7.6)):
        shelf(b, z)
        x = -HW + 0.9
        i = row * 2
        while x < HW - 0.8:
            r = rnd.uniform(0.32, 0.42)
            round_body = rnd.random() < 0.6
            flask(b, (x, BACK_Y - 0.95, z), r, POTIONS[i % len(POTIONS)], round_body=round_body, h=rnd.uniform(0.8, 1.1))
            x += 2 * r + rnd.uniform(0.2, 0.4)
            i += 1
    # 계산대: 병이 든 나무 상자 둘 + 가운데 큰 병 + 작은 병들 + 자루
    for cx, seed in ((-4.6, 0), (3.9, 3)):
        crate(b, (cx, -1.9, COUNTER_TOP), (2.6, 1.6, 0.9))
        for i in range(3):
            for j in range(2):
                flask(b, (cx - 0.85 + i * 0.85, -2.3 + j * 0.75, COUNTER_TOP + 0.12), 0.3, POTIONS[(i + j * 3 + seed) % 6],
                      round_body=(i + j) % 2 == 0, h=0.85)
    b.cylinder("WoodDark", (0, -1.6, COUNTER_TOP), (0, -1.6, COUNTER_TOP + 0.2), 0.95, seg=14)
    flask(b, (0, -1.6, COUNTER_TOP + 0.2), 0.85, "PotionPurple")
    for x, c in ((-1.6, "PotionPink"), (1.5, "PotionGreen"), (6.3, "PotionBlue"), (-6.6, "PotionYellow")):
        flask(b, (x, -2.4, COUNTER_TOP), 0.28, c, round_body=False, h=0.7)
    # 자루 (계산대 오른쪽 끝 바닥)
    b.blob("Burlap", (6.0, -0.6, 0.85), 0.9, scale=(1.0, 0.9, 1.0), seed=411)
    b.cylinder("Burlap", (6.0, -0.6, 1.6), (6.0, -0.6, 2.05), 0.35, seg=8, r2=0.5)
    b.cylinder("Red", (6.0, -0.6, 1.62), (6.0, -0.6, 1.75), 0.38, seg=8)
    # 매단 장식: 빨간 별, 눈송이, 작은 병
    z_hang = awning_z(-2.2) - AWN_THICK - 0.05
    hang(b, -5.0, -2.2, z_hang, 9.3)
    star3d(b, (-5.0, -2.2, 8.7), 0.62, 0.22, "Red")
    hang(b, -2.6, -2.0, z_hang, 9.5)
    snowflake(b, (-2.6, -2.0, 8.9), 0.55)
    hang(b, 4.6, -2.2, z_hang, 9.4)
    star3d(b, (4.6, -2.2, 8.8), 0.55, 0.2, "Gold")
    hang(b, 2.2, -2.0, z_hang, 9.6)
    snowflake(b, (2.2, -2.0, 9.05), 0.45)
    # 앞 기둥 화환
    for sx in (-1, 1):
        wreath(b, (sx * HW, FRONT_Y - 0.5, 5.2), 0.55, seed=420 + sx)


BOOK_COLORS = ["BookRed", "BookBlue", "BookGreen", "Wood", "BookRed", "BookBlue"]


def props_upgrade(b):
    rnd = random.Random(501)
    # 뒷벽 선반 두 단
    for z in (5.5, 7.8):
        shelf(b, z)
    # 위 선반: 세운 책들, 톱니바퀴, 금 별
    x = -HW + 0.8
    i = 0
    while x < -1.2:
        h = rnd.uniform(0.9, 1.3)
        t = rnd.uniform(0.28, 0.4)
        b.box(BOOK_COLORS[i % 6], (x, BACK_Y - 1.35, 7.8), (x + t, BACK_Y - 0.4, 7.8 + h))
        b.box("Gold", (x - 0.005, BACK_Y - 1.37, 7.8 + h * 0.7), (x + t + 0.005, BACK_Y - 1.33, 7.8 + h * 0.78))
        x += t + 0.04
        i += 1
    b.prism("Gold", gear_outline(0.8), BACK_Y - 1.0, BACK_Y - 0.7, T(1.3, 0, 8.65))
    b.prism("WoodDeep", circle_outline(0.3, 1.3, 8.65, 12), BACK_Y - 1.05, BACK_Y - 0.95)
    b.prism("Gold", gear_outline(0.5, teeth=7), BACK_Y - 1.1, BACK_Y - 0.85, T(2.5, 0, 8.35))
    star3d(b, (5.0, BACK_Y - 0.95, 8.75), 0.85, 0.25, "Gold")
    b.box("WoodDark", (4.6, BACK_Y - 1.2, 7.8), (5.4, BACK_Y - 0.7, 7.95))
    # 아래 선반: 누운 책 더미, 두루마리
    for k_, (x, n) in enumerate(((-5.4, 3), (3.6, 4))):
        z = 5.5
        for j in range(n):
            h = rnd.uniform(0.22, 0.32)
            book(b, (x + rnd.uniform(-0.15, 0.15), BACK_Y - 0.95, z), (1.5, 0.9, h), BOOK_COLORS[(j + k_) % 6], rot=rnd.uniform(-0.15, 0.15))
            z += h
    for j in range(3):
        scroll(b, (-1.6 + j * 0.15, BACK_Y - 0.95, 5.5 + 0.22 + j * 0.3), 1.8, 0.2, rot=rnd.uniform(-0.2, 0.2))
    # 계산대: 두루마리 더미, 보물상자, 액자 별, 책 더미, 별 배지
    for j, (dx, dz, rot) in enumerate(((0, 0, 0.3), (0.2, 0.36, 0.1), (-0.15, 0.36, 0.55), (0.05, 0.7, 0.35))):
        scroll(b, (-5.5 + dx, -2.0, COUNTER_TOP + 0.24 + dz), 2.0, 0.24, rot=rot)
    # 보물상자
    cx, cy = -2.7, -1.5
    b.box("Wood", (cx - 0.9, cy - 0.6, COUNTER_TOP), (cx + 0.9, cy + 0.6, COUNTER_TOP + 0.85))
    b.cylinder("Wood", (cx - 0.9, cy, COUNTER_TOP + 0.85), (cx + 0.9, cy, COUNTER_TOP + 0.85), 0.6, seg=12)
    for x in (cx - 0.75, cx + 0.75):
        b.box("Gold", (x - 0.08, cy - 0.63, COUNTER_TOP), (x + 0.08, cy + 0.63, COUNTER_TOP + 0.87))
        b.cylinder("Gold", (x - 0.09, cy, COUNTER_TOP + 0.85), (x + 0.09, cy, COUNTER_TOP + 0.85), 0.64, seg=12)
    b.box("Gold", (cx - 0.18, cy - 0.68, COUNTER_TOP + 0.55), (cx + 0.18, cy - 0.6, COUNTER_TOP + 0.95))
    # 액자에 든 별 (가운데, 계산대 위에 세움)
    fy = -1.3
    b.box("WoodDark", (-0.9 + 1.0, fy - 0.1, COUNTER_TOP + 0.15), (0.9 + 1.0, fy + 0.15, COUNTER_TOP + 2.0), rot_x(0))
    b.box("Red", (-0.72 + 1.0, fy - 0.14, COUNTER_TOP + 0.33), (0.72 + 1.0, fy - 0.05, COUNTER_TOP + 1.82))
    star3d(b, (1.0, fy - 0.16, COUNTER_TOP + 1.07), 0.55, 0.14, "Gold")
    b.box("WoodDeep", (0.3, fy + 0.15, COUNTER_TOP), (1.7, fy + 0.9, COUNTER_TOP + 0.12))
    b.box("WoodDeep", (0.95, fy + 0.1, COUNTER_TOP + 0.1), (1.05, fy + 0.8, COUNTER_TOP + 1.4), rot_x(0))
    # 책 더미 (오른쪽)
    z = COUNTER_TOP
    for j in range(4):
        h = 0.3
        book(b, (4.5 + rnd.uniform(-0.12, 0.12), -1.9, z), (1.7 - j * 0.1, 1.1, h), BOOK_COLORS[j + 1], rot=rnd.uniform(-0.2, 0.2))
        z += h
    star3d(b, (6.1, -2.3, COUNTER_TOP + 0.45), 0.45, 0.12, "Red")
    b.cylinder("Gold", (6.1, -2.2, COUNTER_TOP), (6.1, -2.2, COUNTER_TOP + 0.1), 0.35, seg=10)
    # 망치 둘 (계산대 위에 엇갈려 기대어 놓기)
    hammer(b, (-0.7, -2.6, COUNTER_TOP + 0.65), 1.2, math.radians(70), facing_y=0)
    # 매단 장식: 빨간 별, 금 별, 화환 (앞 기둥)
    z_hang = awning_z(-2.2) - AWN_THICK - 0.05
    hang(b, -4.6, -2.2, z_hang, 9.3)
    star3d(b, (-4.6, -2.2, 8.65), 0.65, 0.22, "Gold")
    hang(b, 4.8, -2.2, z_hang, 9.4)
    star3d(b, (4.8, -2.2, 8.75), 0.62, 0.22, "Red")
    for sx in (-1, 1):
        wreath(b, (sx * HW, FRONT_Y - 0.5, 5.2), 0.6, seed=520 + sx)




# ---------------------------------------------------------------- 룰렛 부스 안 슬롯머신
# 룰렛 부스는 계산대 없이 앞이 열려 있고, 안(뒷벽 앞)에 슬롯머신(tools/blender/make_slot_machine.py로 만든
# SlotMachine.blend)이 있다. 손님이 부스 안에 들어가 슬롯머신 앞에 선다.
# 슬롯머신은 색을 작은 그림(4x4 팔레트)으로 구워 두었으므로, 면마다 UV가 가리키는 칸의 색으로 나눠
# 다른 부스처럼 색마다 메시 하나(BoothRoulette_Slot<색>)로 만든다. 모양은 그대로.
SLOT_SCALE = 0.97  # 원래 높이 약 11.4 -> 지붕(밑면 ROOF_Z[0]) 밑에 들어가게
SLOT_Y = 1.45  # 슬롯머신 원점(바닥 가운데)의 y: 뒤가 뒷벽에 닿기 직전
SLOT_CELLS = 4
SLOT_MATERIAL = {"Chrome": "Metal", "ChromeDark": "Metal", "Bulb": "Neon"}


def slot_palette():
    """make_slot_machine.py의 PALETTE를 순서 그대로 읽는다 (팔레트 칸 순서 = 이 순서)."""
    import ast
    src = open(SLOT_SCRIPT, encoding="utf-8").read()
    for node in ast.parse(src).body:
        if isinstance(node, ast.Assign) and getattr(node.targets[0], "id", "") == "PALETTE":
            return ast.literal_eval(node.value)
    raise SystemExit("make_slot_machine.py에서 PALETTE를 찾지 못했습니다")


SLOT_PALETTE = slot_palette()
for _n, _rgb in SLOT_PALETTE.items():
    COLORS["Slot" + _n] = tuple(_rgb)
    if _n in SLOT_MATERIAL:
        MATERIAL["Slot" + _n] = SLOT_MATERIAL[_n]


def slot_machine(b, offset, scale):
    names = list(SLOT_PALETTE)
    with bpy.data.libraries.load(SLOT_BLEND, link=False) as (src, dst):
        dst.objects = [n for n in src.objects if n.startswith("SlotMachine_")]
    move = T(*offset) @ S(scale)
    counts = {}
    top = 0.0
    for o in dst.objects:
        if o.type != "MESH":
            continue
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bm.transform(move @ o.matrix_basis)  # 라이브러리로 읽은 물체는 matrix_world가 비어 있다 (부모 없음)
        top = max([top] + [v.co.z for v in bm.verts])
        uv = bm.loops.layers.uv.active
        by_color = {}
        for f in bm.faces:
            u, v = f.loops[0][uv].uv
            i = min(SLOT_CELLS - 1, int(u * SLOT_CELLS)) + SLOT_CELLS * min(SLOT_CELLS - 1, int(v * SLOT_CELLS))
            by_color.setdefault("Slot" + names[i], []).append(f)
        for color, faces in by_color.items():
            part = bm.copy()
            keep = {f.index for f in faces}
            part.faces.ensure_lookup_table()
            bmesh.ops.delete(part, geom=[f for f in part.faces if f.index not in keep], context="FACES")
            b.merge(color, part)
            part.free()
            counts[color] = counts.get(color, 0) + len(faces)
        bm.free()
    for o in list(dst.objects):
        bpy.data.objects.remove(o)
    assert top < ROOF_Z[0] - 0.05, f"슬롯머신 꼭대기 {top:.2f}가 지붕 밑면 {ROOF_Z[0]}에 닿는다"
    print(f"  [룰렛] 슬롯머신 면 {sum(counts.values())}개, 꼭대기 높이 {top:.2f}")


def props_roulette(b):
    slot_machine(b, (0.0, SLOT_Y, FLOOR_TOP), SLOT_SCALE)
    # 슬롯머신 양옆 바닥 선물
    gift(b, (-5.4, 1.6, FLOOR_TOP), (1.6, 1.4, 1.2), "Red", "Gold", 0.15)
    gift(b, (-5.3, 1.7, FLOOR_TOP + 1.2), (1.0, 0.9, 0.8), "Gold", "Red", -0.2)
    gift(b, (5.3, 1.6, FLOOR_TOP), (1.6, 1.3, 1.0), "Red", "Gold", -0.12)
    gift(b, (5.6, 0.0, FLOOR_TOP), (0.9, 0.9, 0.8), "GreenDark", "Gold", 0.3)
    # 땅의 선물 더미 (앞 왼쪽, 부스 밖)
    gift(b, (-8.6, -4.6, 0), (1.7, 1.6, 1.4), "Red", "Gold", 0.2)
    gift(b, (-8.5, -4.6, 1.4), (1.1, 1.0, 0.9), "Gold", "Red", -0.25)
    gift(b, (-7.1, -5.2, 0), (1.0, 1.0, 0.8), "GreenDark", "Red", 0.5)
    # 매단 장식: 진저브레드, 빨간 방울, 하트 쿠키 (사람 머리보다 위)
    z_hang = awning_z(-2.2) - AWN_THICK - 0.05
    hang(b, -5.2, -2.2, z_hang, 9.0)
    gingerbread(b, (-5.2, -2.2, 8.3), 1.25)
    hang(b, -3.2, -2.0, z_hang, 9.3)
    bauble(b, (-3.2, -2.0, 8.95), 0.4, "Red")
    hang(b, 4.4, -2.2, z_hang, 9.1)
    heart_cookie(b, (4.4, -2.2, 8.6), 1.1)
    hang(b, 2.8, -2.0, z_hang, 9.6)
    bauble(b, (2.8, -2.0, 9.25), 0.32, "Gold")
    # 뒷벽 화환 (슬롯머신 양옆)
    wreath(b, (-5.0, BACK_Y - 0.5, 7.4), 1.0, seed=301)
    wreath(b, (5.0, BACK_Y - 0.5, 7.4), 1.0, seed=311)


def make_booth(kind):
    k = KINDS[kind]
    b = Builder("Booth" + kind)
    frame(b, k)
    sign(b, k)
    {"Roulette": props_roulette, "Potion": props_potion, "Upgrade": props_upgrade}[kind](b)
    return b.finish()


# ---------------------------------------------------------------- 저장·미리보기
def bounds(objs):
    lo = Vector((1e9, 1e9, 1e9))
    hi = Vector((-1e9, -1e9, -1e9))
    for o in objs:
        for v in o.data.vertices:
            for i in range(3):
                lo[i] = min(lo[i], v.co[i])
                hi[i] = max(hi[i], v.co[i])
    return lo, hi


def export(name, objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.fbx(
        filepath=os.path.join(OUT_DIR, name + ".fbx"),
        use_selection=True,
        axis_forward="-Z",
        axis_up="Y",
        apply_unit_scale=True,
        apply_scale_options="FBX_SCALE_NONE",
        mesh_smooth_type="FACE",
        object_types={"MESH"},
    )
    total = 0
    sizes = {}
    for o in objs:
        tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
        total += tris
        assert tris < 20000, f"{o.name}: 삼각형 {tris} (Roblox 메시 한 개 한도 20,000)"
        lo, hi = bounds([o])
        sizes[o.name] = round(max(hi - lo), 4)
    lo, hi = bounds(objs)
    print(f"[{name}] 물체 {len(objs)}개, 삼각형 {total}, 크기 x {hi.x - lo.x:.2f} y {hi.y - lo.y:.2f} z {hi.z - lo.z:.2f}")
    return {"meshes": sizes, "lo": [round(v, 4) for v in lo], "hi": [round(v, 4) for v in hi]}


def render(groups):
    scene = bpy.context.scene
    world = bpy.data.worlds.new("w")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.32, 0.36, 0.55, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.55
    ground = bpy.data.meshes.new("ground")
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=120)
    bm.to_mesh(ground)
    g = bpy.data.objects.new("ground", ground)
    gm = bpy.data.materials.new("snowground")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.82, 0.86, 0.95, 1)
    g.data.materials.append(gm)
    scene.collection.objects.link(g)
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 2.2
    sun.color = (1.0, 0.9, 0.8)
    so = bpy.data.objects.new("sun", sun)
    so.rotation_euler = (math.radians(55), math.radians(8), math.radians(-30))
    scene.collection.objects.link(so)
    scene.view_settings.view_transform = "Standard"
    scene.render.engine = "CYCLES"
    scene.cycles.samples = int(os.environ.get("BOOTH_SAMPLES", "48"))
    scene.cycles.device = "CPU"
    cam_data = bpy.data.cameras.new("cam")
    cam_data.lens = 35
    cam = bpy.data.objects.new("cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    # 부스마다 등불 빛 (렌더용)
    for name, objs in groups.items():
        off = objs[0].location
        for sx in (-1, 1):
            pl = bpy.data.lights.new("lamp", "POINT")
            pl.energy = 60
            pl.color = (1, 0.8, 0.5)
            plo = bpy.data.objects.new("lamp", pl)
            plo.location = off + Vector((sx * 8.1, -3.6, 7.3))
            scene.collection.objects.link(plo)
        pl = bpy.data.lights.new("in", "POINT")
        pl.energy = 150
        pl.color = (1, 0.85, 0.6)
        plo = bpy.data.objects.new("in", pl)
        plo.location = off + Vector((0, -2.5, 8.5))
        scene.collection.objects.link(plo)

    def shoot(path, loc, look, res=(960, 860)):
        scene.render.resolution_x, scene.render.resolution_y = res
        cam.location = loc
        cam.rotation_euler = (Vector(look) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = path
        bpy.ops.render.render(write_still=True)

    for name, objs in groups.items():
        off = objs[0].location
        for o in bpy.context.scene.objects:
            o.hide_render = False
        for other, objs2 in groups.items():
            if other != name:
                for o in objs2:
                    o.hide_render = True
        shoot(os.path.join(OUT_DIR, f"{name}_preview.png"), off + Vector((-9, -27, 9.5)), off + Vector((0, 0, 8.2)))
        if name == "BoothPotion":  # 간판 글자 두께가 보이게 비스듬히 가까이
            shoot(os.path.join(OUT_DIR, "MarketBooths_sign.png"), off + Vector((-7.5, -9.5, 15.2)), off + Vector((-0.5, -1.4, 13.9)),
                  res=(960, 640))
    for o in bpy.context.scene.objects:
        o.hide_render = False
    shoot(os.path.join(OUT_DIR, "MarketBooths_preview.png"), (0, -62, 16), (0, 0, 8), res=(1600, 760))


bpy.ops.wm.read_factory_settings(use_empty=True)
info = {}
groups = {}
for i, kind in enumerate(("Roulette", "Potion", "Upgrade")):
    objs = make_booth(kind)
    name = "Booth" + kind
    info[name] = export(name, objs)
    groups[name] = objs
# .blend에는 세 부스를 나란히 둔다 (FBX는 각자 원점 기준으로 이미 저장됨)
for i, name in enumerate(("BoothRoulette", "BoothPotion", "BoothUpgrade")):
    for o in groups[name]:
        o.location = ((i - 1) * 22, 0, 0)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_DIR, "MarketBooths.blend"))
colors = {k: list(v) for k, v in COLORS.items()}
with open(os.path.join(OUT_DIR, "MarketBooths_colors.json"), "w") as f:
    json.dump({"colors": colors, "materials": MATERIAL, "transparency": TRANSPARENCY, "booths": info}, f, indent=1, ensure_ascii=False)
if RENDER:
    render(groups)
