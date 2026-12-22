"""마켓 부스 Blender 스크립트들이 같이 쓰는 도우미 (색 표, 색마다 메시 모으기, 3D 글자, 작은 장식, 슬롯머신 가져오기).

- 단위는 스터드 (1 Blender 단위 = 1 스터드). 바닥 가운데가 원점, 정면이 -Y, 위가 +Z.
- 색마다 물체 하나: <이름>_<색 이름>. 색·Roblox 재질은 COLORS·MATERIAL (배치 스크립트가 칠한다).
- 쓰는 곳: tools/blender/make_market_booths2.py
"""
import math
import os
import random

import bpy  # noqa: E402  (PyPI bpy는 bmesh보다 먼저 불러야 한다)
import bmesh
from mathutils import Matrix, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
FONT_PATH = os.path.join(ROOT, "assets", "fonts", "BlackHanSans-Regular.ttf")
SLOT_BLEND = os.path.join(ROOT, "assets", "models", "map", "SlotMachine.blend")
SLOT_SCRIPT = os.path.join(ROOT, "tools", "blender", "make_slot_machine.py")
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



# ---------------------------------------------------------------- 슬롯머신 (룰렛 부스 안)
# make_slot_machine.py로 만든 SlotMachine.blend를 가져와 면마다 팔레트 칸 색으로 나눈다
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


def slot_machine(b, offset, scale, max_top=None, turn=0.0, decimate=1.0, reel_builder=None):
    """turn: z축 회전(라디안). 0이면 앞(화면·레버)이 -Y를 본다.
    reel_builder: 주면 릴 세 개(SlotMachine_Reel1~3)를 b가 아니라 reel_builder(n)이 돌려준 Builder에 따로 모으고,
    릴마다 {"center": 축 가운데, "axis": 축 방향}을 돌려준다 (게임에서 릴을 돌릴 때 쓴다).
    decimate: 1보다 작으면 면 수를 그 비율로 줄인다 (같은 색 칸 경계는 지킨다). 여러 대를 놓을 때 휴대폰 성능용."""
    names = list(SLOT_PALETTE)
    with bpy.data.libraries.load(SLOT_BLEND, link=False) as (src, dst):
        dst.objects = [n for n in src.objects if n.startswith("SlotMachine_")]
    move = T(*offset) @ rot_z(turn) @ S(scale)
    counts = {}
    top = 0.0
    reels = []
    for o in dst.objects:
        if o.type != "MESH":
            continue
        target = b
        if reel_builder is not None and o.name.startswith("SlotMachine_Reel"):
            n = int(o.name[len("SlotMachine_Reel"):])
            target = reel_builder(n)
            c = (move @ o.matrix_basis).to_translation()
            reels.append({"n": n, "center": [round(v, 4) for v in c], "axis": [round(math.cos(turn), 4), round(math.sin(turn), 4), 0.0]})
        bm = bmesh.new()
        if decimate < 1.0:
            tmp = bpy.data.objects.new("slot_tmp", o.data.copy())
            bpy.context.scene.collection.objects.link(tmp)
            mod = tmp.modifiers.new("dec", "DECIMATE")
            mod.ratio = decimate
            mod.delimit = {"UV", "SEAM"}
            dg = bpy.context.evaluated_depsgraph_get()
            ev = tmp.evaluated_get(dg)
            bm.from_mesh(ev.to_mesh())
            ev.to_mesh_clear()
            me = tmp.data
            bpy.data.objects.remove(tmp)
            bpy.data.meshes.remove(me)
        else:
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
            target.merge(color, part)
            part.free()
            counts[color] = counts.get(color, 0) + len(faces)
        bm.free()
    for o in list(dst.objects):
        bpy.data.objects.remove(o)
    if max_top is not None:
        assert top < max_top, f"슬롯머신 꼭대기 {top:.2f}가 {max_top}에 닿는다"
    print(f"  [룰렛] 슬롯머신 면 {sum(counts.values())}개, 꼭대기 높이 {top:.2f}")
    if reel_builder is not None:
        return sorted(reels, key=lambda r: r["n"])
    return top


