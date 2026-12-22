"""마켓 부스 둘레 눈밭 장식 부품 (make_booth_yards.py가 쓴다).

- 부품 함수는 모두 자기 자리 기준으로 그린다: 바닥 가운데가 원점, 앞이 -Y, 위가 +Z, 단위 스터드.
- 놓는 자리·방향·크기는 Yard.put이 b.m(행렬)으로 정한다.
"""
import math
import random

import booth_kit as K
from booth_kit import COLORS, MATERIAL, TRANSPARENCY, Builder, S, T, rot_x, rot_y, rot_z, star_outline, circle_outline
import bpy
import bmesh
from mathutils import Matrix, Vector

COLORS.update({
    "Snow2": (222, 232, 250), "CandyRed": (214, 34, 44), "CandyWhite": (252, 246, 238), "CandyPink": (255, 150, 186),
    "CandyMint": (140, 222, 190), "CandyYellow": (255, 206, 84), "CandyBlue": (112, 178, 246), "CandyPurple": (176, 128, 232),
    "Ginger": (190, 112, 52), "GingerDark": (142, 78, 36), "Icing": (255, 250, 242), "Choco": (92, 52, 34),
    "PineGreen": (44, 104, 66), "PineDark": (30, 78, 52), "Ribbon": (222, 40, 46), "RibbonGold": (255, 200, 74),
    "Black2": (38, 38, 48), "Navy": (44, 62, 122), "Teal": (30, 126, 124), "Plum": (120, 62, 140),
    "SkinToy": (246, 206, 170), "Blush": (240, 140, 130), "HorseTan": (214, 160, 96), "HorseMane": (130, 82, 44),
    "Steel": (128, 134, 148), "Stone": (134, 136, 152), "StoneDark": (96, 98, 116),
    "Crystal": (120, 150, 255), "CrystalLight": (186, 206, 255), "CrystalPurple": (178, 116, 255),
    "GlobeGlass": (206, 232, 255), "BulbRed": (255, 70, 66), "BulbGreen": (80, 220, 120), "BulbBlue": (84, 160, 255),
    "BulbPink": (255, 120, 210), "PurpleCloth": (124, 66, 176), "BearBrown": (176, 116, 68), "BearLight": (232, 194, 146),
    "Moon": (255, 238, 170), "PurpleDark": (78, 34, 118), "FrameGreen": (34, 78, 52), "Carrot": (240, 130, 44),
})
MATERIAL.update({
    "Snow2": "Snow", "PineGreen": "Grass", "PineDark": "Grass", "Steel": "Metal", "Stone": "Slate", "StoneDark": "Slate",
    "GlobeGlass": "Glass", "Crystal": "Glass", "CrystalLight": "Neon", "CrystalPurple": "Glass",
    "BulbRed": "Neon", "BulbGreen": "Neon", "BulbBlue": "Neon", "BulbPink": "Neon", "PurpleCloth": "Fabric",
    "BearBrown": "Fabric", "BearLight": "Fabric", "Moon": "Neon", "PurpleDark": "Fabric", "FrameGreen": "Metal",
})
TRANSPARENCY.update({"GlobeGlass": 0.72, "Crystal": 0.12, "CrystalPurple": 0.12})
PI = math.pi
MAX_TRIS = 18000  # Roblox 메시 한 개 한도 20,000보다 조금 작게


class YB(Builder):
    """Builder + 현재 자리 행렬 m + 둥근 모서리 도형. finish는 부드러운 면으로 만들고 큰 메시는 나눈다."""

    def __init__(self, name):
        super().__init__(name)
        self.m = Matrix.Identity(4)

    def add(self, color, verts, faces):
        super().add(color, [self.m @ Vector(v) for v in verts], faces)

    def merge(self, color, src, matrix=None):
        super().merge(color, src, self.m @ (matrix if matrix is not None else Matrix.Identity(4)))

    def rbox(self, color, c, size, r=0.1, rot=None, seg=2):
        """모서리가 둥근 상자. c는 가운데."""
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        for v in bm.verts:
            v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
        r = min(r, min(size) * 0.49)
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=r, segments=seg, profile=0.5, affect="EDGES")
        self.merge(color, bm, T(*c) @ (rot if rot is not None else Matrix.Identity(4)))
        bm.free()

    def plate(self, color, outline, depth, matrix=None, bevel=0.06, seg=2):
        """xz 외곽선을 두께 depth로 민 판. 앞뒤 모서리를 둥글린다. y = -depth/2 ~ depth/2."""
        bm = bmesh.new()
        f = [bm.verts.new((x, -depth / 2, z)) for x, z in outline]
        k = [bm.verts.new((x, depth / 2, z)) for x, z in outline]
        n = len(outline)
        caps = [bm.faces.new(f), bm.faces.new(list(reversed(k)))]
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((f[i], f[j], k[j], k[i]))
        if bevel:
            edges = list({e for c in caps for e in c.edges})
            bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=seg, profile=0.5, affect="EDGES")
        bmesh.ops.triangulate(bm, faces=[x for x in bm.faces if len(x.verts) > 4])
        self.merge(color, bm, matrix)
        bm.free()

    def tube(self, color, pts, r, seg=8):
        pts = [Vector(p) for p in pts]
        verts, faces = [], []
        up = None
        for i, p in enumerate(pts):
            t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            if up is None:
                up = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((0, 1, 0))
            x = t.cross(up).normalized()
            up = x.cross(t).normalized()
            for j in range(seg):
                a = 2 * PI * j / seg
                verts.append(p + (x * math.cos(a) + up * math.sin(a)) * r)
        for i in range(len(pts) - 1):
            for j in range(seg):
                q = (j + 1) % seg
                faces.append((i * seg + j, i * seg + q, (i + 1) * seg + q, (i + 1) * seg + j))
        faces.append(tuple(range(seg - 1, -1, -1)))
        faces.append(tuple(range((len(pts) - 1) * seg, len(pts) * seg)))
        self.add(color, verts, faces)

    def dome(self, color, c, rx, ry, rz, seed=0, seg=11, rings=3, rough=0.08):
        """바닥에 놓인 둥근 눈 덩이 (아래 면 없음)."""
        rnd = random.Random(seed)
        verts, faces = [], []
        ph = rnd.uniform(0, 6)
        for i in range(rings):
            a = (PI / 2) * i / rings
            for j in range(seg):
                th = 2 * PI * j / seg
                k = 1 + rough * math.sin(3 * th + ph) + rough * 0.6 * math.sin(5 * th + ph * 2)
                verts.append((c[0] + math.cos(th) * math.cos(a) * rx * k, c[1] + math.sin(th) * math.cos(a) * ry * k,
                              c[2] + math.sin(a) ** 0.85 * rz))
        verts.append((c[0], c[1], c[2] + rz))
        for i in range(rings - 1):
            for j in range(seg):
                q = (j + 1) % seg
                faces.append((i * seg + j, i * seg + q, (i + 1) * seg + q, (i + 1) * seg + j))
        for j in range(seg):
            faces.append(((rings - 1) * seg + j, (rings - 1) * seg + (j + 1) % seg, rings * seg))
        self.add(color, verts, faces)

    def lathe(self, color, prof, seg=16, matrix=None):
        """(반지름, 높이) 목록을 z축으로 돌린다."""
        m = matrix if matrix is not None else Matrix.Identity(4)
        verts, faces = [], []
        for r, z in prof:
            for j in range(seg):
                a = 2 * PI * j / seg
                verts.append(m @ Vector((math.cos(a) * r, math.sin(a) * r, z)))
        for i in range(len(prof) - 1):
            for j in range(seg):
                q = (j + 1) % seg
                faces.append((i * seg + j, i * seg + q, (i + 1) * seg + q, (i + 1) * seg + j))
        if prof[0][0] > 1e-3:
            faces.append(tuple(range(seg - 1, -1, -1)))
        if prof[-1][0] > 1e-3:
            faces.append(tuple(range((len(prof) - 1) * seg, len(prof) * seg)))
        self.add(color, verts, faces)

    def finish(self):
        objs = []
        for color, bm in sorted(self.bms.items()):
            bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
            bmesh.ops.dissolve_degenerate(bm, edges=bm.edges[:], dist=1e-5)
            bmesh.ops.triangulate(bm, faces=bm.faces[:])
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            faces = [([v.co.copy() for v in f.verts]) for f in bm.faces]
            bm.free()
            # 한 메시에 삼각형이 너무 많으면 앞에서부터 나눈다 (도형 순서대로라 이음매가 도형 사이에 생긴다)
            n = max(1, math.ceil(len(faces) / MAX_TRIS))
            step = math.ceil(len(faces) / n)
            for i in range(n):
                part = faces[i * step:(i + 1) * step]
                name = f"{self.name}_{color}" if n == 1 else f"{self.name}_P{i + 1}_{color}"
                me = bpy.data.meshes.new(name)
                nb = bmesh.new()
                for tri in part:
                    nb.faces.new([nb.verts.new(p) for p in tri])
                bmesh.ops.remove_doubles(nb, verts=nb.verts, dist=1e-4)
                nb.to_mesh(me)
                nb.free()
                me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
                me.set_sharp_from_angle(angle=math.radians(38))
                ob = bpy.data.objects.new(name, me)
                me.materials.append(K.material(color))
                bpy.context.scene.collection.objects.link(ob)
                objs.append(ob)
        return objs


# ================================================================ 공통 조각
def cap(b, c, sx, sy, h=0.3, over=0.12):
    """물건 위에 얹힌 두툼한 눈. c는 눈 밑면 가운데."""
    b.rbox("Snow", (c[0], c[1], c[2] + h * 0.42), (sx + over * 2, sy + over * 2, h), h * 0.46, seg=2)


def clump(b, r=1.0, seed=0, n=3, h=0.5):
    rnd = random.Random(seed)
    for i in range(n):
        a = rnd.uniform(0, 2 * PI)
        d = r * 0.55 * (i > 0)
        k = rnd.uniform(0.6, 1.0) if i else 1.0
        b.dome("Snow" if i % 3 else "Snow2", (math.cos(a) * d, math.sin(a) * d, -0.03), r * k * rnd.uniform(0.8, 1.1), r * k * 0.85,
               r * h * k, seed=seed * 13 + i)


def bow(b, c, s=1.0, color="Ribbon", tails=True, facing=0.0):
    m = T(*c) @ rot_z(facing) @ S(s)
    for sx in (-1, 1):
        lp = [(0.05, 0.12), (0.45, 0.5), (0.95, 0.62), (1.15, 0.3), (1.12, -0.25), (0.9, -0.5), (0.45, -0.38), (0.05, -0.12)]
        o = [(sx * x, z) for x, z in lp]
        b.plate(color, o if sx > 0 else o[::-1], 0.36, m @ rot_z(sx * 0.18), bevel=0.13)
        if tails:
            tl = [(0.02, -0.05), (0.3, -0.1), (0.8, -1.35), (0.5, -1.2), (0.28, -1.5)]
            o = [(sx * x, z) for x, z in tl]
            b.plate(color, o if sx > 0 else o[::-1], 0.16, m @ T(0, 0.02, 0), bevel=0.04, seg=1)
    b.rbox(color, tuple(m @ Vector((0, -0.08, 0))), (0.42 * s, 0.5 * s, 0.44 * s), 0.14 * s, rot_z(facing))


def topbow(b, z, s, color):
    """선물 상자 위 입체 리본 (고리 여섯)."""
    for i in range(6):
        a = 2 * PI * i / 6 + 0.3
        m = T(0, 0, z) @ rot_z(a) @ rot_y(-0.55) @ T(s * 0.5, 0, s * 0.1)
        b.sphere(color, (0, 0, 0), s * 0.5, seg=6, rings=4, scale=(1, 0.5, 0.42), matrix=m)
    b.sphere(color, (0, 0, z + s * 0.35), s * 0.3, seg=8, rings=5)


def bulb(b, p, color="GlowWarm", r=0.17):
    b.sphere(color, (p[0], p[1], p[2] - r * 0.9), r, seg=6, rings=4)
    b.cylinder("Black2", (p[0], p[1], p[2] - r * 0.25), (p[0], p[1], p[2] + r * 0.5), r * 0.5, seg=4)


WARM = ("GlowWarm",)
MULTI = ("GlowWarm", "BulbRed", "BulbGreen", "BulbBlue", "BulbPink")


def wire(b, p0, p1, sag=0.6, gap=1.0, colors=WARM, r=0.17, seed=0):
    """처지는 전구 줄."""
    p0, p1 = Vector(p0), Vector(p1)
    L = (p1 - p0).length
    n = max(4, int(L / 1.0))
    at = lambda t: p0.lerp(p1, t) - Vector((0, 0, sag * 4 * t * (1 - t)))
    b.tube("Black2", [at(i / n) for i in range(n + 1)], 0.045, seg=3)
    k = max(2, int(L / gap))
    for i in range(k):
        bulb(b, at((i + 0.5) / k), colors[(i + seed) % len(colors)], r)


def fence(b, pts, colors=WARM, seed=0, post_h=2.1):
    """기둥(눈 모자) + 가로대 둘 + 전구 줄. pts는 바닥 점들."""
    for i, (x, y) in enumerate(pts):
        nx, ny = pts[min(i + 1, len(pts) - 1)]
        px, py = pts[max(i - 1, 0)]
        a = math.atan2(ny - py, nx - px)
        R = rot_z(a)
        b.rbox("Wood", (x, y, post_h / 2), (0.62, 0.62, post_h), 0.07, R, seg=1)
        b.rbox("WoodDark", (x, y, 0.18), (0.76, 0.76, 0.36), 0.06, R, seg=1)
        b.rbox("Snow", (x, y, post_h + 0.16), (0.98, 0.98, 0.46), 0.2, R)
        if i:
            qx, qy = pts[i - 1]
            L = math.hypot(x - qx, y - qy)
            a2 = math.atan2(y - qy, x - qx)
            for z in (0.72, 1.42):
                b.rbox("Wood" if z > 1 else "WoodDark", ((x + qx) / 2, (y + qy) / 2, z), (L, 0.16, 0.3), 0.05, rot_z(a2), seg=1)
            b.rbox("Snow", ((x + qx) / 2, (y + qy) / 2, 1.62), (L - 0.7, 0.24, 0.15), 0.07, rot_z(a2), seg=1)
            nx_, ny_ = math.sin(a2) * 0.36, -math.cos(a2) * 0.36
            for sd in (1, -1):  # 안팎 양쪽에서 전구가 보인다
                wire(b, (qx + nx_ * sd, qy + ny_ * sd, 1.95), (x + nx_ * sd, y + ny_ * sd, 1.95), 0.55, 0.85, colors, 0.15, seed + i)


# ---------------------------------------------------------------- 사탕
def cane(b, h=8.0, r=0.6, R=None, c0="CandyRed", c1="CandyWhite", bow_z=None, bow_s=1.3, seg=14):
    """입체 지팡이 사탕. 줄무늬가 나선으로 감긴다. 갈고리는 +X 쪽."""
    R = R or r * 2.5
    straight, arc = h - R - r, PI * R * 1.12
    L = straight + arc
    w = r * 1.45  # 줄 하나 폭
    k = 3
    def frame(s):
        if s <= straight:
            return Vector((0, 0, s)), Vector((-1, 0, 0))
        a = (s - straight) / R
        return Vector((R - math.cos(a) * R, 0, straight + math.sin(a) * R)), Vector((-math.cos(a), 0, math.sin(a)))
    rows = int((L + 2 * w) / w * k) + 1
    def v(i, j):
        s = min(L, max(0, i / k * w + j / seg * 2 * w - 2 * w))
        p, n = frame(s)
        a = 2 * PI * j / seg
        return p + (n * math.cos(a) + Vector((0, 1, 0)) * math.sin(a)) * r
    for i in range(rows):
        col = c0 if (i // k) % 2 == 0 else c1
        vs, fs = [], []
        for j in range(seg + 1):
            vs += [v(i, j), v(i + 1, j)]
        for j in range(seg):
            quad = (2 * j, 2 * j + 2, 2 * j + 3, 2 * j + 1)
            if len({tuple(round(c, 4) for c in vs[q]) for q in quad}) >= 3:
                fs.append(quad)
        if fs:
            b.add(col, vs, fs)
    p, n = frame(L)
    d = Vector((0, 1, 0)).cross(n)
    b.sphere(c0, tuple(p), r * 0.995, seg=seg, rings=8, scale=(1, 1, 0.55), matrix=d.to_track_quat("Z", "Y").to_matrix().to_4x4())
    if bow_z:
        bow(b, (0, -r - 0.15, bow_z), bow_s)
        bow(b, (0, r + 0.15, bow_z), bow_s, facing=PI)
        b.lathe("Ribbon", [(r + 0.1, bow_z - 0.25), (r + 0.16, bow_z - 0.15), (r + 0.16, bow_z + 0.15), (r + 0.1, bow_z + 0.25)], 14)
    b.dome("Snow", (0, 0, -0.03), r * 2.3, r * 2.0, r * 0.9, seed=int(h * 10))


def swirl(b, r, depth, colors=("CandyRed", "CandyWhite"), n=12, twist=0.9, matrix=None, sub=2, both=False):
    """소용돌이 무늬 원판 (xy 평면, 윗면이 +z). both면 아랫면도 무늬."""
    m = matrix if matrix is not None else Matrix.Identity(4)
    rho = [0.0, 0.22, 0.45, 0.68, 0.88, 0.97, 1.0]
    zz = [1.0, 1.0, 0.99, 0.96, 0.9, 0.7, 0.35]
    for sec in range(n):
        vs, fs = [], []
        for side in ((1, -1) if both else (1,)):
            base = len(vs)
            for i, q in enumerate(rho):
                for j in range(sub + 1):
                    a = 2 * PI * (sec + j / sub) / n + twist * q
                    vs.append(m @ Vector((math.cos(a) * q * r, math.sin(a) * q * r, depth * (zz[i] if side > 0 else (-zz[i] if both else 0)))))
            for i in range(len(rho) - 1):
                for j in range(sub):
                    p = base + i * (sub + 1) + j
                    f = (p, p + sub + 1, p + sub + 2, p + 1)
                    fs.append(f)
        e = (len(rho) - 1) * (sub + 1)
        for j in range(sub):  # 옆면
            a0, a1 = 2 * PI * (sec + j / sub) / n + twist, 2 * PI * (sec + (j + 1) / sub) / n + twist
            zlo = -depth * zz[-1] if both else 0
            q0, q1 = len(vs), len(vs) + 1
            vs.append(m @ Vector((math.cos(a0) * r, math.sin(a0) * r, zlo)))
            vs.append(m @ Vector((math.cos(a1) * r, math.sin(a1) * r, zlo)))
            fs.append((e + j, q0, q1, e + j + 1))
        b.add(colors[sec % len(colors)], vs, fs)


def peppermint(b, r=2.0):
    swirl(b, r, 0.3, n=16, twist=0.8)
    b.dome("Snow", (r * 0.8, r * 0.55, -0.02), 0.7, 0.5, 0.3, seed=3)
    b.dome("Snow", (-r * 0.9, -r * 0.3, -0.02), 0.6, 0.5, 0.26, seed=5)


def lollipop(b, h=6.0, r=1.5, colors=("CandyRed", "CandyWhite"), n=8, twist=4.2, ribbon="Ribbon"):
    b.cylinder("CandyWhite", (0, 0, 0), (0, 0, h - r * 0.7), 0.15, seg=8)
    swirl(b, r, 0.34, colors, n=n, twist=twist, matrix=T(0, 0, h - r) @ rot_x(PI / 2), sub=3, both=True)
    bow(b, (0, -0.24, h - 2 * r - 0.25), 0.55, ribbon)
    clump(b, 0.8, seed=int(h * 7), n=2)


def lollipops(b):
    for x, y, h, r, cs in ((-0.9, 0.2, 6.6, 1.45, ("CandyRed", "CandyWhite")), (1.1, -0.2, 5.2, 1.2, ("CandyPink", "CandyWhite")),
                           (0.2, -1.1, 3.6, 0.95, ("CandyMint", "CandyWhite", "CandyYellow", "CandyWhite"))):
        keep = b.m.copy()
        b.m = b.m @ T(x, y, 0)
        lollipop(b, h, r, cs)
        b.m = keep


def wrapped(b, s=1.0, c0="CandyRed", c1="CandyWhite", tilt=0.0):
    """포장 사탕: 줄무늬 공 + 양쪽 포장지 날개."""
    m = T(0, 0, 0.6 * s) @ rot_y(tilt)
    n = 12
    for sec in range(n):
        vs, fs = [], []
        for i in range(7):
            ph = -PI / 2 + PI * i / 6
            for j in (0, 1):
                a = 2 * PI * (sec + j) / n + ph * 0.5
                vs.append(m @ Vector((math.sin(ph) * 0.62 * s, math.cos(ph) * math.cos(a) * 0.6 * s, math.cos(ph) * math.sin(a) * 0.6 * s)))
        for i in range(6):
            fs.append((2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2))
        b.add(c0 if sec % 2 else c1, vs, fs)
    for sx in (-1, 1):
        vs = [m @ Vector((sx * 0.58 * s, 0, 0))]
        for j in range(12):
            a = 2 * PI * j / 12
            vs.append(m @ Vector(((sx * (1.15 + 0.1 * (j % 2))) * s, math.cos(a) * (0.5 - 0.12 * (j % 2)) * s, math.sin(a) * (0.5 - 0.12 * (j % 2)) * s)))
        b.add(c0, vs, [(0, 1 + j, 1 + (j + 1) % 12) for j in range(12)] + [tuple(range(1, 13))])


def gumdrop(b, color="CandyMint", s=1.0):
    b.lathe(color, [(0.55 * s, 0), (0.62 * s, 0.12 * s), (0.56 * s, 0.5 * s), (0.4 * s, 0.85 * s), (0.18 * s, 1.0 * s), (0.001, 1.03 * s)], 12)
    rnd = random.Random(int(s * 100) + len(color))
    for _ in range(12):
        a, h = rnd.uniform(0, 6.28), rnd.uniform(0.15, 0.8)
        rr = (0.6 - 0.3 * h * h) * s
        b.sphere("CandyWhite", (math.cos(a) * rr, math.sin(a) * rr, h * s), 0.045 * s, seg=4, rings=3)


def gumdrops(b, seed=0):
    rnd = random.Random(seed)
    cs = ["CandyMint", "CandyPink", "CandyYellow", "CandyRed", "CandyPurple", "CandyBlue"]
    rnd.shuffle(cs)
    keep = b.m.copy()
    for i, (x, y, s) in enumerate(((-0.55, 0.2, 1.15), (0.6, 0.25, 0.95), (0.1, -0.65, 0.8))):
        b.m = keep @ T(x, y, 0)
        gumdrop(b, cs[i], s)
    b.m = keep


def candy_jar(b, s=1.0, fill=("CandyRed", "CandyPink", "CandyWhite")):
    b.lathe("Glass", [(0.75 * s, 0.05), (0.85 * s, 0.2 * s), (0.85 * s, 1.35 * s), (0.6 * s, 1.65 * s), (0.6 * s, 1.8 * s)], 14)
    rnd = random.Random(int(s * 50))
    for i in range(26):
        a, d = rnd.uniform(0, 6.28), rnd.uniform(0, 0.55) * s
        b.sphere(fill[i % len(fill)], (math.cos(a) * d, math.sin(a) * d, (0.22 + 0.95 * i / 26) * s), 0.2 * s, seg=5, rings=3)
    b.lathe("CandyRed", [(0.7 * s, 1.78 * s), (0.72 * s, 1.85 * s), (0.72 * s, 2.02 * s), (0.5 * s, 2.12 * s)], 14)
    b.sphere("CandyWhite", (0, 0, 2.22 * s), 0.16 * s, seg=8, rings=5)


def capsule(b, color, p, q, r, depth, y=0.0, bevel=0.12):
    """xz 평면의 납작한 알약 모양 판."""
    a = math.atan2(q[1] - p[1], q[0] - p[0])
    o = []
    for i in range(9):
        t = a - PI / 2 + PI * i / 8
        o.append((q[0] + math.cos(t) * r, q[1] + math.sin(t) * r))
    for i in range(9):
        t = a + PI / 2 + PI * i / 8
        o.append((p[0] + math.cos(t) * r, p[1] + math.sin(t) * r))
    b.plate(color, o, depth, T(0, y, 0), bevel=bevel)


def ginger_man(b, h=5.0, scarf=True):
    s = h / 5.0
    limbs = [((0, 1.9), (0, 2.6), 0.95), ((-0.35, 1.6), (-0.8, 0.6), 0.52), ((0.35, 1.6), (0.8, 0.6), 0.52),
             ((-0.3, 2.75), (-1.55, 2.55), 0.44), ((0.3, 2.75), (1.55, 2.55), 0.44)]
    keep = b.m.copy()
    b.m = b.m @ S(s)
    for p, q, r in limbs:
        capsule(b, "Icing", p, q, r + 0.13, 0.42, bevel=0.1)
        capsule(b, "Ginger", p, q, r, 0.72, bevel=0.16)
    for r, d, c in ((1.2, 0.42, "Icing"), (1.07, 0.72, "Ginger")):
        b.plate(c, circle_outline(r, 0, 4.05, 24), d, bevel=0.12)
    for sd in (-1, 1):  # 앞뒤 얼굴
        y = sd * 0.4
        for x in (-0.38, 0.38):
            b.sphere("Icing", (x, y, 4.25), 0.15, seg=8, rings=6, scale=(1, 0.6, 1.15))
        for i in range(9):
            a = PI + PI * (i + 1) / 10
            b.sphere("Icing", (math.cos(a) * 0.5, y, 4.05 + math.sin(a) * 0.42), 0.085, seg=5, rings=3)
        for x in (-0.68, 0.68):
            b.sphere("Blush", (x, y * 0.92, 3.95), 0.15, seg=8, rings=5, scale=(1, 0.3, 0.8))
        for z, c in ((2.55, "Icing"), (2.05, "CandyRed"), (1.55, "CandyMint")):
            b.sphere(c, (0, y, z), 0.17, seg=8, rings=6, scale=(1, 0.7, 1))
        for (x0, z0, x1, z1) in ((-1.62, 2.95, -1.42, 2.15), (1.42, 2.15, 1.62, 2.95), (-1.25, 0.75, -0.42, 0.55), (0.42, 0.55, 1.25, 0.75)):
            pts = [(x0 + (x1 - x0) * t / 8 + (0.07 if t % 2 else -0.07) * (abs(z1 - z0) > abs(x1 - x0)), y * 0.94,
                    z0 + (z1 - z0) * t / 8 + (0.07 if t % 2 else -0.07) * (abs(z1 - z0) <= abs(x1 - x0))) for t in range(9)]
            b.tube("Icing", pts, 0.055, seg=5)
        bow(b, (0, y * 1.1, 3.05), 0.55, "Ribbon", tails=False, facing=0 if sd < 0 else PI)
    b.m = keep
    clump(b, 1.3 * s, seed=8, n=3, h=0.4)


def ginger_house(b, s=1.0):
    keep = b.m.copy()
    b.m = b.m @ S(s)
    w, d, h, rz = 2.1, 1.8, 2.7, 5.0  # 반쪽 폭·깊이, 벽 높이, 용마루
    b.plate("Ginger", [(-w, 0), (w, 0), (w, h), (0, rz), (-w, h)], d * 2, bevel=0.08)
    a = math.atan2(rz - h, w)
    L = math.hypot(rz - h, w) + 0.75
    for sx in (-1, 1):
        rm = T(sx * 0.0, 0, rz + 0.12) @ rot_y(sx * a) @ T(sx * L / 2, 0, 0)
        b.rbox("GingerDark", tuple(rm @ Vector((0, 0, 0.05))), (L, d * 2 + 0.9, 0.24), 0.08, rot_y(sx * a))
        b.rbox("Snow", tuple(rm @ Vector((-sx * 0.12, 0, 0.27))), (L - 0.35, d * 2 + 0.7, 0.3), 0.14, rot_y(sx * a))
        for sy in (-1, 1):
            for i in range(9):  # 지붕 끝 아이싱 물결 + 사탕
                p = rm @ Vector((sx * (-L / 2 + 0.2 + i * (L - 0.3) / 8), sy * (d + 0.42), 0.02))
                b.sphere("Icing", tuple(p), 0.2, seg=6, rings=4, scale=(1.1, 0.7, 1.2))
                if i % 2:
                    b.sphere(("CandyRed", "CandyMint", "CandyYellow", "CandyPink")[i // 2 % 4], tuple(p + Vector((0, sy * 0.12, 0.12))), 0.14, seg=6, rings=4)
        for i in range(6):  # 옆 처마
            p = rm @ Vector((sx * L / 2, -d + 0.1 + i * (2 * d - 0.2) / 5, -0.06))
            b.sphere("Icing", tuple(p), 0.22, seg=7, rings=5, scale=(0.8, 1.25, 1.3))
    for sy in (-1, 1):
        y = sy * d
        o = [(-0.55, 0), (0.55, 0)] + [(math.cos(t * PI / 8) * 0.55, 1.3 + math.sin(t * PI / 8) * 0.55) for t in range(9)]
        b.plate("Icing", [(x * 1.25, z * 1.1) for x, z in o], 0.16, T(0, y, 0), bevel=0.05)
        b.plate("Choco", o, 0.3, T(0, y, 0), bevel=0.05)
        b.sphere("RibbonGold", (0.32, y + sy * 0.18, 0.9), 0.08, seg=6, rings=4)
        for x in (-1.32, 1.32):
            b.rbox("Icing", (x, y, 1.45), (0.98, 0.2, 0.98), 0.08)
            b.rbox("GlowWarm", (x, y, 1.45), (0.74, 0.28, 0.74), 0.05)
            b.rbox("Icing", (x, y, 1.45), (0.09, 0.34, 0.76), 0.03, seg=1)
            b.rbox("Icing", (x, y, 1.45), (0.76, 0.34, 0.09), 0.03, seg=1)
        K.heart_cookie(b, (0, y - 0.05 * 0, 3.4), 1.0, 0 if sy < 0 else PI)
        for i, x in enumerate((-1.8, -0.9, 0.9, 1.8)):
            b.sphere(("CandyRed", "CandyMint", "CandyYellow", "CandyPink")[i], (x, y + sy * 0.05, 2.5), 0.17, seg=7, rings=5)
        for sx in (-1, 1):
            keep2 = b.m.copy()
            b.m = b.m @ T(sx * 0.98, y + sy * 0.45, 0) @ (rot_z(PI) if sx > 0 else rot_z(0))
            cane(b, 1.9, 0.11, seg=8)
            b.m = keep2
    b.rbox("GingerDark", (1.15, 0.5, 4.6), (0.75, 0.75, 1.7), 0.06, seg=1)
    cap(b, (1.15, 0.5, 5.4), 0.75, 0.75, 0.4)
    for x, y in ((w, -d), (w, d), (-w, -d), (-w, d)):
        b.cylinder("Icing", (x, y, 0), (x, y, h - 0.1), 0.14, seg=8)
    b.m = keep
    clump(b, 1.2 * s, seed=2, n=1)
    for i, (x, y) in enumerate(((-2.4, -1.9), (2.4, 1.8), (2.5, -1.7), (-2.5, 1.7))):
        b.dome("Snow", (x * s, y * s, -0.03), 0.9 * s, 0.7 * s, 0.45 * s, seed=i + 40)


# ---------------------------------------------------------------- 선물·나무·등
GIFT_STYLES = (("CandyRed", "RibbonGold"), ("Green", "RibbonGold"), ("CandyWhite", "Ribbon"), ("Teal", "CandyWhite"),
               ("RibbonGold", "Ribbon"), ("Navy", "RibbonGold"), ("CandyPink", "CandyWhite"), ("Plum", "RibbonGold"))


def gift(b, w=1.8, d=1.8, h=1.6, style=0, snow=False):
    box, rib = GIFT_STYLES[style % len(GIFT_STYLES)]
    b.rbox(box, (0, 0, h * 0.42), (w, d, h * 0.84), 0.06, seg=1)
    b.rbox(box, (0, 0, h * 0.88), (w + 0.14, d + 0.14, h * 0.24), 0.06, seg=1)
    rw = min(w, d) * 0.19
    b.rbox(rib, (0, 0, h * 0.5), (rw, d + 0.19, h + 0.05), 0.03, seg=1)
    b.rbox(rib, (0, 0, h * 0.5), (w + 0.19, rw, h + 0.05), 0.03, seg=1)
    if style % 3 == 2:  # 점무늬
        for i in range(3):
            for k in range(2):
                for sy in (-1, 1):
                    b.sphere(rib, ((-0.36 + 0.36 * i) * w + (0.06 if k else -0.0), sy * d / 2, h * (0.25 + 0.32 * k)), 0.085, seg=6, rings=4, scale=(1, 0.4, 1))
    topbow(b, h, min(w, d) * 0.32, rib)
    if snow:
        b.dome("Snow", (w * 0.28, d * 0.26, h), w * 0.25, d * 0.22, 0.16, seed=style)


def gifts(b, seed=0, big=1.0):
    """선물 더미."""
    rnd = random.Random(seed)
    keep = b.m.copy()
    st = rnd.randrange(8)
    for i, (x, y, w, h) in enumerate(((-0.95, 0.35, 1.9, 2.1), (0.95, 0.5, 1.6, 1.45), (0.15, -1.05, 1.5, 1.1), (1.55, -0.85, 1.0, 0.85), (-1.6, -1.0, 0.95, 1.0))):
        b.m = keep @ S(big) @ T(x, y, 0) @ rot_z(rnd.uniform(-0.35, 0.35))
        gift(b, w, w * rnd.uniform(0.85, 1.05), h, st + i, snow=i == 1)
    b.m = keep @ S(big) @ T(-0.95, 0.35, 2.1) @ rot_z(0.5)
    b.m = keep @ S(big) @ T(0.98, 0.5, 1.75) @ rot_z(rnd.uniform(0.3, 0.8))
    b.m = keep
    clump(b, 0.9 * big, seed=seed + 5, n=2, h=0.3)


def tier(b, z0, z1, r, seed, green="PineGreen", snow=True, seg=20):
    """나무 한 층: 물결 치는 자락 + 그 위에 눈."""
    rnd = random.Random(seed)
    ph = rnd.uniform(0, 6)
    waves = 7
    def ring(rr, z, amp, dz):
        out = []
        for j in range(seg):
            a = 2 * PI * j / seg
            k = math.sin(waves * a + ph)
            out.append((math.cos(a) * rr * (1 + amp * k), math.sin(a) * rr * (1 + amp * k), z - dz * k))
        return out
    def skin(color, prof):
        vs, fs = [], []
        for p in prof:
            vs += ring(*p)
        n = len(prof)
        for i in range(n - 1):
            for j in range(seg):
                q = (j + 1) % seg
                fs.append((i * seg + j, i * seg + q, (i + 1) * seg + q, (i + 1) * seg + j))
        b.add(color, vs, fs + [tuple(range(seg - 1, -1, -1)), tuple(range((n - 1) * seg, n * seg))])
    H = z1 - z0
    skin(green, [(r * 0.55, z0 + H * 0.12, 0, 0), (r * 0.96, z0, 0.06, 0.1 * H), (r, z0 + H * 0.1, 0.06, 0.1 * H),
                 (r * 0.62, z0 + H * 0.5, 0.03, 0.02 * H), (r * 0.16, z1, 0, 0)])
    if snow:
        skin("Snow", [(r * 0.6, z0 + H * 0.42, 0.05, 0.02 * H), (r * 0.86, z0 + H * 0.26, 0.09, 0.09 * H), (r * 0.88, z0 + H * 0.36, 0.08, 0.08 * H),
                      (r * 0.62, z0 + H * 0.62, 0.03, 0.02 * H), (r * 0.2, z1 + H * 0.06, 0, 0)])


def pine(b, h=9.0, seed=0, snow=True, green="PineGreen"):
    r = h * 0.3
    b.cylinder("WoodDark", (0, 0, 0), (0, 0, h * 0.2), h * 0.055, seg=10, r2=h * 0.045)
    n = 4
    for i in range(n):
        z0 = h * (0.13 + 0.2 * i)
        tier(b, z0, z0 + h * (0.33 if i < n - 1 else 0.27), r * (1 - 0.2 * i), seed * 9 + i, green, snow)
    if snow:
        b.sphere("Snow", (0, 0, h * 0.985), h * 0.035, seg=8, rings=5, scale=(1, 1, 1.4))
    clump(b, r * 0.62, seed=seed, n=3, h=0.35)


BAUBLES = ("CandyRed", "RibbonGold", "CandyWhite", "BulbRed", "Teal")


def deco_tree(b, h=7.0, seed=0, baubles=BAUBLES, star="GlowWarm", snow=True):
    pine(b, h * 0.93, seed, snow=False)
    rnd = random.Random(seed)
    r = h * 0.28
    for i in range(4):
        z0 = h * 0.93 * (0.13 + 0.2 * i)
        rr = r * (1 - 0.2 * i)
        n = 9 - 2 * i
        off = rnd.uniform(0, 1)
        for j in range(n):
            a = 2 * PI * (j + off) / n
            b.sphere(baubles[(i + j) % len(baubles)], (math.cos(a) * rr * 0.97, math.sin(a) * rr * 0.97, z0 + 0.12), h * 0.028, seg=6, rings=5)
        m = 14 - 3 * i  # 가랜드 전구
        for j in range(m):
            a = 2 * PI * j / m
            k = 0.74 + 0.04 * math.sin(a * 3)
            b.sphere("GlowWarm", (math.cos(a) * rr * k, math.sin(a) * rr * k, z0 + h * 0.105), h * 0.013, seg=4, rings=3)
        if snow:
            for j in range(3):
                a = rnd.uniform(0, 6.28)
                b.sphere("Snow", (math.cos(a) * rr * 0.74, math.sin(a) * rr * 0.74, z0 + h * 0.1), h * 0.055, seg=8, rings=5, scale=(1.3, 1.3, 0.5))
    K.star3d(b, (0, 0, h * 0.97), h * 0.075, h * 0.03, star)


def lamp(b, h=4.4, light=None):
    """검은 쇠 등: 받침 + 기둥 + 네모 유리등 + 눈 모자."""
    b.rbox("Black2", (0, 0, 0.35), (1.05, 1.05, 0.7), 0.1, seg=1)
    b.rbox("Black2", (0, 0, 0.8), (0.78, 0.78, 0.3), 0.08, seg=1)
    b.cylinder("Black2", (0, 0, 0.8), (0, 0, h - 1.6), 0.24, seg=8)
    b.lathe("Black2", [(0.24, h - 2.0), (0.4, h - 1.8), (0.4, h - 1.7), (0.24, h - 1.6)], 10)
    b.rbox("Black2", (0, 0, h - 1.5), (1.0, 1.0, 0.18), 0.05, seg=1)
    b.rbox("GlowWarm", (0, 0, h - 0.9), (0.74, 0.74, 1.05), 0.06, seg=1)
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.rbox("Black2", (sx * 0.42, sy * 0.42, h - 0.9), (0.12, 0.12, 1.15), 0.03, seg=1)
    for sy in (-1, 1):
        b.rbox("Black2", (0, sy * 0.39, h - 0.9), (0.07, 0.07, 1.1), 0.02, seg=1)
        b.rbox("Black2", (sy * 0.39, 0, h - 0.9), (0.07, 0.07, 1.1), 0.02, seg=1)
    b.rbox("Black2", (0, 0, h - 0.32), (1.2, 1.2, 0.16), 0.05, seg=1)
    b.cylinder("Black2", (0, 0, h - 0.26), (0, 0, h + 0.05), 0.72, seg=4, r2=0.3)
    b.rbox("Snow", (0, 0, h), (1.12, 1.12, 0.42), 0.19)
    b.sphere("Snow", (0, 0, h + 0.2), 0.3, seg=8, rings=5, scale=(1, 1, 0.7))
    K.wreath(b, (0, -0.32, h - 2.4), 0.36, 5)
    clump(b, 0.85, seed=int(h * 9), n=3, h=0.4)


def pole(b, h=10.5, base="Wood"):
    """전구 줄 거는 나무 기둥: 사탕 줄무늬 띠 + 별."""
    b.cylinder(base, (0, 0, 0), (0, 0, h), 0.24, seg=8, r2=0.19)
    b.rbox("WoodDark", (0, 0, 0.3), (0.9, 0.9, 0.6), 0.08, seg=1)
    b.rbox("Snow", (0, 0, h + 0.1), (0.66, 0.66, 0.36), 0.16)
    K.garland_run(b, [(math.cos(t) * 0.3, math.sin(t) * 0.3, 1.0 + t * 0.32) for t in [i * 0.5 for i in range(int((h - 2) / 0.16))]][:: 2],
                  3, bulbs=False, baubles=("CandyRed", "RibbonGold"), blob_r=0.15, step=0.45)
    bow(b, (0, -0.4, h * 0.42), 0.6)
    clump(b, 0.9, seed=int(h), n=3, h=0.4)


def striped_post(b, h=3.4, c0="CandyRed", c1="CandyWhite"):
    """줄무늬 짧은 기둥 + 둥근 등."""
    n, k = 8, int(h / 0.4)
    for i in range(k):
        vs, fs = [], []
        for j in range(n * 1 + 1):
            a = 2 * PI * j / n
            for q in (0, 1):
                z = min(h, max(0, (i + q) * 0.4 + (j / n) * 0.8 - 0.8 + 0.4))
                vs.append((math.cos(a) * 0.3, math.sin(a) * 0.3, z))
        for j in range(n):
            fs.append((2 * j, 2 * j + 2, 2 * j + 3, 2 * j + 1))
        b.add(c0 if i % 2 else c1, vs, fs)
    b.cylinder(c0, (0, 0, h - 0.5), (0, 0, h), 0.305, seg=8)
    b.lathe("RibbonGold", [(0.36, h - 0.05), (0.42, h), (0.42, h + 0.1), (0.3, h + 0.16)], 10)
    b.sphere("GlowWarm", (0, 0, h + 0.5), 0.42, seg=12, rings=8)
    b.dome("Snow", (0, 0, h + 0.72), 0.32, 0.32, 0.24, seed=1, seg=8, rings=3)
    clump(b, 0.75, seed=9, n=2, h=0.35)


# ---------------------------------------------------------------- 상자·통
def barrel(b, r=1.05, h=2.3, snow=True):
    b.lathe("Wood", [(r * 0.84, 0), (r * 0.97, h * 0.25), (r, h * 0.5), (r * 0.97, h * 0.75), (r * 0.84, h), (r * 0.7, h)], 16)
    for z, k in ((0.12, 0.92), (0.33, 1.0), (0.67, 1.0), (0.88, 0.92)):
        b.lathe("Steel", [(r * k, h * z - 0.1), (r * k + 0.06, h * z - 0.08), (r * k + 0.06, h * z + 0.08), (r * k, h * z + 0.1)], 16)
    for i in range(16):
        a = 2 * PI * (i + 0.5) / 16
        b.rbox("WoodDeep", (math.cos(a) * r * 0.985, math.sin(a) * r * 0.985, h * 0.5), (0.03, 0.05, h * 0.28), 0.01, rot_z(a), seg=1)
    if snow:
        b.dome("Snow", (0, 0, h - 0.04), r * 0.95, r * 0.95, 0.36, seed=int(r * 10))


def crate(b, w=2.0, d=2.0, h=1.8, snow=True, color="Wood"):
    b.rbox("WoodDark", (0, 0, h / 2), (w - 0.14, d - 0.14, h - 0.05), 0.03, seg=1)
    n = 3
    for i in range(n):
        z = h * (i + 0.5) / n
        for sy in (-1, 1):
            b.rbox(color, (0, sy * (d / 2 - 0.05), z), (w - 0.1, 0.13, h / n - 0.07), 0.03, seg=1)
            b.rbox(color, (sy * (w / 2 - 0.05), 0, z), (0.13, d - 0.1, h / n - 0.07), 0.03, seg=1)
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.rbox("WoodLight", (sx * (w / 2 - 0.08), sy * (d / 2 - 0.08), h / 2), (0.3, 0.3, h), 0.04, seg=1)
    if snow:
        cap(b, (0, 0, h), w, d, 0.36, 0.06)


def stack(b, seed=0):
    """나무 상자·통 더미."""
    keep = b.m.copy()
    b.m = keep @ T(-1.0, 0.2, 0) @ rot_z(0.1)
    crate(b, 2.3, 2.1, 1.9, snow=False)
    b.m = keep @ T(-0.9, 0.25, 1.9) @ rot_z(-0.2)
    barrel(b, 0.85, 1.8)
    b.m = keep @ T(1.2, 0.1, 0)
    barrel(b, 1.05, 2.3)
    b.m = keep @ T(0.3, -1.5, 0) @ rot_z(0.3)
    crate(b, 1.4, 1.3, 1.1)
    b.m = keep
    clump(b, 1.2, seed=seed, n=3, h=0.3)


# ---------------------------------------------------------------- 오너먼트
def flake(b, c, r, m, th=0.09, color="CandyWhite"):
    """눈꽃 (m 기준 xz 평면, 앞 -y)."""
    for k in range(3):
        rm = m @ T(*c) @ rot_y(PI * k / 3)
        b.box(color, (-r, -th, -r * 0.055), (r, th, r * 0.055), rm)
        for sg in (-1, 1):
            for q, l in ((0.5, 0.34), (0.76, 0.24)):
                for t in (0.85, -0.85):
                    b.box(color, (0, -th, -r * 0.045), (r * l, th, r * 0.045), rm @ T(sg * r * q, 0, 0) @ rot_y(t if sg > 0 else PI - t))


def ornament(b, r=2.4, color="CandyRed", deco="flake", tilt=0.0):
    m = T(0, 0, r * 0.97) @ rot_y(tilt)
    b.sphere(color, (0, 0, 0), r, seg=24, rings=16, matrix=m)
    for (z0, rr) in ((0.93, 0.36),):
        b.lathe("RibbonGold", [(r * rr, r * z0), (r * (rr + 0.03), r * (z0 + 0.03)), (r * (rr + 0.03), r * (z0 + 0.17)), (r * rr * 0.8, r * (z0 + 0.2))], 14, m)
    ring = [(math.cos(t) * r * 0.16, 0, r * 1.26 + math.sin(t) * r * 0.16) for t in [2 * PI * i / 12 for i in range(13)]]
    b.tube("RibbonGold", [m @ Vector(p) for p in ring], r * 0.045, seg=6)
    if deco == "flake":
        for a in (0, 2 * PI / 3, 4 * PI / 3):
            sm = m @ rot_z(a)
            # 공 겉면을 따라 휘게: 눈꽃 점을 공에 붙인다
            tmp = Builder("t")
            flake(tmp, (0, 0, 0), r * 0.62, Matrix.Identity(4), 0.03)
            src = tmp.bms["CandyWhite"]
            bmesh.ops.subdivide_edges(src, edges=[e for e in src.edges if e.calc_length() > r * 0.3], cuts=3)
            for v in src.verts:
                d = Vector((v.co.x, 0, v.co.z))
                y = -math.sqrt(max(0.0, r * r - d.length_squared))
                k = 0.045 * r if v.co.y < 0 else -0.05 * r
                n = Vector((d.x, y, d.z)).normalized()
                v.co = n * (r + k)
            b.merge("CandyWhite", src, sm)
            src.free()
    else:
        for z, c in ((0.28, "RibbonGold"), (0.0, "CandyWhite"), (-0.28, "RibbonGold")):
            pts = [m @ Vector((math.cos(t) * r * math.sqrt(1 - z * z) * 1.0, math.sin(t) * r * math.sqrt(1 - z * z), r * (z + (0.07 * (1 if i % 2 else -1) if c == "CandyWhite" else 0))))
                   for i, t in enumerate([2 * PI * i / 28 for i in range(29)])]
            b.tube(c, pts, r * 0.045, seg=5)
    b.sphere("Snow", tuple(m @ Vector((r * 0.12, 0.1, r * 0.83))), r * 0.5, seg=12, rings=7, scale=(1.05, 1.0, 0.42))
    clump(b, r * 0.85, seed=int(r * 10), n=3, h=0.28)


def ornament_pile(b, seed=0):
    rnd = random.Random(seed)
    cs = ["CandyRed", "RibbonGold", "Teal", "Green", "CandyPink", "Plum"]
    rnd.shuffle(cs)
    keep = b.m.copy()
    for i, (x, y, r) in enumerate(((-1.0, 0.2, 1.15), (0.95, 0.35, 0.95), (0.05, -1.05, 0.8), (1.45, -0.95, 0.55), (-1.6, -1.05, 0.55))):
        b.m = keep @ T(x, y, 0)
        ornament_lite(b, r, cs[i % 6], i % 2)
    b.m = keep


def ornament_lite(b, r, color, stripe=False):
    b.sphere(color, (0, 0, r * 0.97), r, seg=16, rings=10)
    b.lathe("RibbonGold", [(r * 0.3, r * 1.9), (r * 0.3, r * 2.06), (r * 0.2, r * 2.1)], 10)
    b.tube("RibbonGold", [(math.cos(2 * PI * i / 8) * r * 0.14, 0, r * 2.2 + math.sin(2 * PI * i / 8) * r * 0.14) for i in range(9)], r * 0.045, seg=4)
    if stripe:
        for z in (0.2, -0.2):
            b.tube("CandyWhite", [(math.cos(2 * PI * i / 20) * r * 0.985, math.sin(2 * PI * i / 20) * r * 0.985, r * 0.97 + r * z) for i in range(21)], r * 0.05, seg=4)


def light_reindeer(b, s=1.0):
    """전구 감은 금빛 사슴."""
    keep = b.m.copy()
    b.m = b.m @ S(s)
    g = "RibbonGold"
    b.sphere(g, (0, 0, 2.9), 0.85, seg=12, rings=8, scale=(0.78, 1.55, 0.85))
    for x in (-0.42, 0.42):
        for y in (-0.85, 0.9):
            b.cylinder(g, (x, y, 0), (x, y, 2.7), 0.13, seg=8, r2=0.24)
            b.cylinder("Choco", (x, y, 0), (x, y, 0.25), 0.17, seg=8)
    b.cylinder(g, (0, -0.95, 3.2), (0, -1.6, 4.6), 0.42, seg=10, r2=0.28)
    b.sphere(g, (0, -1.95, 4.85), 0.46, seg=10, rings=7, scale=(0.85, 1.35, 0.85))
    b.sphere("BulbRed", (0, -2.58, 4.85), 0.17, seg=8, rings=6)
    for sx in (-1, 1):
        b.sphere("Black2", (sx * 0.33, -2.15, 5.0), 0.08, seg=6, rings=4)
        b.sphere(g, (sx * 0.5, -1.62, 5.15), 0.22, seg=8, rings=5, scale=(1.5, 0.5, 0.8))
        b.tube("Choco", [(sx * 0.18, -1.7, 5.15), (sx * 0.5, -1.55, 5.8), (sx * 0.95, -1.5, 6.3), (sx * 1.0, -1.55, 6.9)], 0.09, seg=6)
        b.tube("Choco", [(sx * 0.5, -1.55, 5.8), (sx * 0.4, -1.85, 6.4)], 0.08, seg=6)
        b.tube("Choco", [(sx * 0.95, -1.5, 6.3), (sx * 1.45, -1.6, 6.6)], 0.08, seg=6)
    for k in range(26):
        t = k / 25
        a = t * 2 * PI * 4
        b.sphere("GlowWarm", (math.cos(a) * 0.7, -1.2 + 2.4 * t, 2.9 + math.sin(a) * 0.76 * (1 - 0.35 * abs(2 * t - 1))), 0.085, seg=5, rings=4)
    b.lathe("Ribbon", [(0.42, -0.14), (0.47, -0.1), (0.47, 0.1), (0.42, 0.14)], 12, T(0, -1.22, 3.8) @ rot_x(0.42))
    b.sphere("GlowWarm", (0, -1.72, 3.6), 0.17, seg=8, rings=5)
    b.sphere("CandyWhite", (0, 1.35, 3.2), 0.24, seg=8, rings=5)
    b.m = keep
    clump(b, 1.3 * s, seed=4, n=3, h=0.28)


def poinsettia(b, s=1.0, seed=0):
    b.lathe("RibbonGold" if seed % 2 else "CandyRed", [(0.5 * s, 0), (0.7 * s, 0.75 * s), (0.78 * s, 0.75 * s), (0.78 * s, 0.95 * s), (0.6 * s, 0.95 * s)], 12)
    for k, (n, r, z, c) in enumerate(((7, 1.15, 1.05, "Garland"), (7, 0.95, 1.35, "CandyRed"), (5, 0.6, 1.55, "Ribbon"))):
        for i in range(n):
            a = 2 * PI * i / n + k * 0.4
            m = rot_z(a) @ T(0.1 * s, 0, z * s) @ rot_y(-0.25 - 0.15 * k)
            L = r * s
            vs = [m @ Vector(p) for p in ((0, 0, 0), (L * 0.45, -L * 0.24, 0.02), (L, 0, -0.06 * s), (L * 0.45, L * 0.24, 0.02), (L * 0.5, 0, 0.1 * s), (L * 0.5, 0, -0.06 * s))]
            b.add(c, vs, [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (1, 0, 5), (2, 1, 5), (3, 2, 5), (0, 3, 5)])
    for i in range(4):
        a = i * 1.57
        b.sphere("RibbonGold", (math.cos(a) * 0.13 * s, math.sin(a) * 0.13 * s, 1.68 * s), 0.08 * s, seg=5, rings=4)


def snowman(b, s=1.0, scarf="CandyRed", hat="Black2", gift_=False):
    keep = b.m.copy()
    b.m = b.m @ S(s)
    b.sphere("Snow", (0, 0, 1.15), 1.4, seg=18, rings=12, scale=(1, 1, 0.92))
    b.sphere("Snow", (0, 0, 2.9), 1.0, seg=16, rings=10)
    b.sphere("Snow", (0, 0, 4.25), 0.8, seg=16, rings=10)
    for z in (2.55, 3.0, 3.4):
        b.sphere("Black2", (0, -0.98 + abs(z - 2.9) * 0.18, z), 0.11, seg=7, rings=5)
    for x in (-0.28, 0.28):
        b.sphere("Black2", (x, -0.7, 4.45), 0.1, seg=7, rings=5)
        b.sphere("Blush", (x * 1.75, -0.63, 4.15), 0.13, seg=7, rings=5, scale=(1, 0.4, 0.8))
    b.cylinder("Carrot", (0, -0.7, 4.25), (0, -1.45, 4.2), 0.16, seg=8, r2=0.03)
    for i in range(5):
        a = PI + PI * (i + 1) / 6
        b.sphere("Black2", (math.cos(a) * 0.34, -0.72, 4.08 + math.sin(a) * 0.18), 0.055, seg=5, rings=4)
    b.lathe(scarf, [(0.68, 3.45), (0.86, 3.5), (0.9, 3.65), (0.8, 3.82), (0.6, 3.85)], 16)
    b.rbox(scarf, (0.45, -0.85, 3.0), (0.36, 0.17, 1.15), 0.07, rot_y(-0.12))
    b.rbox("CandyWhite", (0.4, -0.86, 2.65), (0.38, 0.19, 0.14), 0.04, rot_y(-0.12), seg=1)
    b.lathe(hat, [(1.0, 4.82), (1.0, 4.94), (0.64, 4.96), (0.6, 5.85), (0.5, 5.9)], 16)
    b.lathe(scarf, [(0.63, 4.97), (0.67, 5.0), (0.665, 5.2), (0.62, 5.22)], 16)
    b.dome("Snow", (0, 0, 5.86), 0.5, 0.5, 0.18, seed=2, seg=10, rings=3)
    for sx in (-1, 1):
        b.tube("WoodDark", [(sx * 0.85, -0.1, 3.1), (sx * 1.5, -0.2, 3.5), (sx * 2.0, -0.25, 4.0)], 0.07, seg=5)
        b.tube("WoodDark", [(sx * 1.6, -0.2, 3.6), (sx * 2.05, -0.2, 3.5)], 0.05, seg=5)
    b.m = keep
    clump(b, 1.6 * s, seed=11, n=3, h=0.25)


def sled(b):
    for sx in (-1, 1):
        b.tube("CandyRed", [(sx * 0.75, 1.9, 0.15), (sx * 0.75, -1.4, 0.15), (sx * 0.75, -2.0, 0.35), (sx * 0.75, -2.3, 0.8), (sx * 0.75, -2.15, 1.2), (sx * 0.75, -1.8, 1.25)], 0.09, seg=6)
        for y in (-1.0, 1.2):
            b.cylinder("Steel", (sx * 0.75, y, 0.15), (sx * 0.75, y, 0.75), 0.07, seg=6)
    for x in (-0.68, -0.23, 0.23, 0.68):
        b.rbox("WoodLight", (x, 0.1, 0.8), (0.4, 3.7, 0.13), 0.05, seg=1)
    keep = b.m.copy()
    for x, y, w, h, st in ((0, 0.9, 1.4, 1.3, 0), (-0.25, -0.65, 1.1, 0.9, 5), (0.55, -0.55, 0.6, 0.6, 2)):
        b.m = keep @ T(x, y, 0.86) @ rot_z(x)
        gift(b, w, w, h, st)
    b.m = keep
    clump(b, 0.8, seed=6, n=2, h=0.2)


# ---------------------------------------------------------------- 장난감
def nutcracker(b, h=8.0, coat="CandyRed", trim="RibbonGold", legs="CandyWhite", hat="Black2"):
    keep = b.m.copy()
    b.m = b.m @ S(h / 8.0)
    b.lathe("Green", [(1.45, 0), (1.5, 0.1), (1.5, 0.42), (1.4, 0.5)], 18)
    b.lathe(trim, [(1.5, 0.18), (1.55, 0.2), (1.55, 0.32), (1.5, 0.34)], 18)
    for sx in (-1, 1):
        b.lathe(hat, [(0.42, 0.5), (0.46, 0.6), (0.44, 1.5), (0.5, 1.65)], 12, T(sx * 0.5, 0, 0))
        b.sphere(hat, (sx * 0.5, -0.32, 0.68), 0.38, seg=10, rings=6, scale=(0.95, 1.4, 0.65))
        b.lathe(trim, [(0.5, 1.58), (0.54, 1.62), (0.54, 1.72), (0.5, 1.76)], 12, T(sx * 0.5, 0, 0))
        b.cylinder(legs, (sx * 0.5, 0, 1.7), (sx * 0.48, 0, 2.75), 0.4, seg=12, r2=0.45)
        b.rbox(trim, (sx * 0.93, 0, 2.2), (0.06, 0.16, 1.0), 0.02, seg=1)
    b.lathe(coat, [(1.12, 2.55), (1.16, 2.7), (0.98, 3.4), (1.0, 4.2), (1.12, 4.7), (0.95, 5.0), (0.5, 5.1)], 18)
    b.lathe(trim, [(1.14, 2.56), (1.2, 2.62), (1.19, 2.74), (1.13, 2.78)], 18)
    b.lathe(hat, [(1.0, 3.25), (1.05, 3.3), (1.05, 3.58), (1.0, 3.62)], 18)
    b.rbox(trim, (0, -1.04, 3.44), (0.46, 0.14, 0.42), 0.06, seg=1)
    b.rbox(coat, (0, -1.1, 3.44), (0.24, 0.1, 0.2), 0.03, seg=1)
    for z in (3.9, 4.25, 4.6):
        for x in (-0.32, 0.32):
            b.sphere(trim, (x, -1.0 - (z - 3.9) * 0.1, z), 0.1, seg=7, rings=5)
        b.rbox(trim, (0, -1.0 - (z - 3.9) * 0.1, z), (0.62, 0.07, 0.07), 0.02, seg=1)
    for sx in (-1, 1):
        b.cylinder(coat, (sx * 1.18, 0, 4.7), (sx * 1.38, -0.05, 3.35), 0.34, seg=12, r2=0.29)
        b.lathe(trim, [(0.31, 0), (0.36, 0.03), (0.36, 0.2), (0.31, 0.23)], 12, T(sx * 1.38, -0.05, 3.2))
        b.sphere("CandyWhite", (sx * 1.4, -0.08, 3.02), 0.3, seg=10, rings=7)
        b.sphere(trim, (sx * 1.15, 0, 4.86), 0.46, seg=12, rings=6, scale=(1.05, 1.05, 0.38))
        for i in range(8):
            a = 2 * PI * i / 8
            b.cylinder(trim, (sx * 1.15 + math.cos(a) * 0.42, math.sin(a) * 0.42, 4.84), (sx * 1.15 + math.cos(a) * 0.46, math.sin(a) * 0.46, 4.56), 0.06, seg=5)
    # 머리
    b.rbox("SkinToy", (0, 0, 5.75), (1.5, 1.4, 1.45), 0.42, seg=3)
    b.sphere("CandyWhite", (0, 0.25, 5.65), 0.86, seg=14, rings=9, scale=(1.05, 0.85, 1.0))
    for sx in (-1, 1):
        b.sphere("CandyWhite", (sx * 0.72, 0.05, 5.55), 0.3, seg=9, rings=6, scale=(0.7, 1, 1.6))
        b.sphere("Icing", (sx * 0.32, -0.68, 6.02), 0.17, seg=10, rings=7, scale=(1, 0.5, 1.1))
        b.sphere("Black2", (sx * 0.31, -0.76, 6.02), 0.1, seg=8, rings=6, scale=(1, 0.5, 1.1))
        b.rbox("Black2", (sx * 0.33, -0.71, 6.28), (0.38, 0.1, 0.09), 0.03, rot_y(sx * 0.2), seg=1)
        b.sphere("Blush", (sx * 0.5, -0.66, 5.7), 0.16, seg=8, rings=5, scale=(1, 0.35, 0.8))
        b.tube("Black2", [(0, -0.78, 5.62), (sx * 0.25, -0.82, 5.52), (sx * 0.5, -0.76, 5.55), (sx * 0.68, -0.66, 5.74)], 0.1, seg=6)
    b.sphere("Blush", (0, -0.78, 5.82), 0.15, seg=8, rings=6, scale=(1, 1, 0.9))
    b.rbox("Icing", (0, -0.7, 5.36), (0.5, 0.12, 0.16), 0.03, seg=1)
    for x in (-0.12, 0, 0.12):
        b.box("Black2", (x - 0.012, -0.765, 5.29), (x + 0.012, -0.74, 5.43))
    b.sphere("CandyWhite", (0, -0.62, 5.0), 0.36, seg=10, rings=7, scale=(1, 0.6, 1.25))
    # 모자
    b.lathe(hat, [(0.86, 6.38), (0.9, 6.45), (0.86, 7.3), (0.98, 7.95), (0.9, 8.05), (0.3, 8.1)], 18)
    b.lathe(trim, [(0.9, 6.42), (0.95, 6.46), (0.95, 6.62), (0.89, 6.66)], 18)
    b.lathe(trim, [(0.95, 7.78), (1.02, 7.85), (1.02, 7.97), (0.96, 8.0)], 18)
    b.sphere(hat, (0, -0.72, 6.44), 0.6, seg=12, rings=5, scale=(1.05, 0.7, 0.16))
    K.star3d(b, (0, -0.93, 7.2), 0.34, 0.12, trim)
    b.dome("Snow", (0, 0, 8.02), 0.92, 0.92, 0.34, seed=3)
    b.m = keep
    for i, (x, y) in enumerate(((-1.4, -0.9), (1.3, 1.0), (1.5, -0.6))):
        b.dome("Snow", (x * h / 8, y * h / 8, -0.02), 0.8, 0.65, 0.4, seed=i)


def rocking_horse(b, s=1.0):
    keep = b.m.copy()
    b.m = b.m @ S(s)
    w = "HorseTan"
    for sx in (-1, 1):
        pts = [(sx * 0.72, -2.6 * math.cos(t), 2.3 - 2.15 * math.sin(t)) for t in [PI * (0.16 + 0.68 * i / 12) for i in range(13)]]
        for p, q in zip(pts, pts[1:]):
            c = (Vector(p) + Vector(q)) / 2
            L = (Vector(q) - Vector(p)).length + 0.08
            a = math.atan2(q[2] - p[2], q[1] - p[1])
            b.rbox("CandyRed", tuple(c), (0.24, L, 0.36), 0.06, rot_x(a), seg=1)
        for y in (-0.95, 1.05):
            b.cylinder(w, (sx * 0.72, y * 1.15, 0.45), (sx * 0.4, y * 0.85, 2.2), 0.19, seg=9, r2=0.3)
            b.sphere("HorseMane", (sx * 0.71, y * 1.13, 0.6), 0.24, seg=8, rings=5)
    for y in (-1.3, 1.3):
        b.rbox("WoodLight", (0, y, 0.42), (1.6, 0.34, 0.16), 0.05, seg=1)
    b.sphere(w, (0, 0.05, 2.55), 0.78, seg=14, rings=10, scale=(0.82, 1.6, 0.9))
    b.cylinder(w, (0, -0.95, 2.7), (0, -1.55, 4.1), 0.55, seg=12, r2=0.36)
    b.sphere(w, (0, -1.6, 4.2), 0.46, seg=12, rings=8)
    b.sphere(w, (0, -2.05, 3.95), 0.4, seg=12, rings=8, scale=(0.82, 1.45, 0.82), matrix=rot_x(0.45))
    b.sphere("HorseMane", (0, -2.5, 3.78), 0.24, seg=9, rings=6)
    for i in range(7):
        t = i / 6
        b.sphere("HorseMane", (0, -1.35 + 0.75 * t, 4.6 - 1.45 * t), 0.27, seg=8, rings=6, scale=(0.75, 1.1, 1.1))
    for sx in (-1, 1):
        b.cylinder(w, (sx * 0.24, -1.45, 4.5), (sx * 0.3, -1.45, 4.95), 0.15, seg=7, r2=0.03)
        b.sphere("Black2", (sx * 0.37, -1.86, 4.3), 0.08, seg=7, rings=5)
    b.tube("CandyRed", [(0.42, -1.7, 4.0), (0.62, -1.0, 3.7), (0.5, -0.4, 3.35)], 0.05, seg=5)
    b.tube("CandyRed", [(-0.42, -1.7, 4.0), (-0.62, -1.0, 3.7), (-0.5, -0.4, 3.35)], 0.05, seg=5)
    b.lathe("CandyRed", [(0.36, -0.05), (0.42, 0), (0.36, 0.05)], 12, T(0, -2.1, 3.95) @ rot_x(PI / 2 + 0.45))
    b.rbox("CandyRed", (0, 0.1, 3.15), (1.15, 1.3, 0.3), 0.13)
    b.rbox("RibbonGold", (0, 0.1, 3.02), (1.3, 1.45, 0.14), 0.05)
    b.tube("HorseMane", [(0, 1.2, 2.9), (0, 1.65, 2.8), (0, 1.9, 2.3), (0, 1.95, 1.7)], 0.2, seg=7)
    b.m = keep
    clump(b, 0.9 * s, seed=21, n=2, h=0.25)


def blocks(b, seed=0):
    """글자 나무 블록 더미."""
    keep = b.m.copy()
    data = ((-0.85, 0, 0, "T", "CandyRed"), (0.85, 0.1, 0, "O", "CandyBlue"), (0.05, 0.05, 1.55, "Y", "CandyYellow"))
    for i, (x, y, z, t, c) in enumerate(data):
        b.m = keep @ T(x, y, z) @ rot_z((-0.2, 0.25, 0.1)[i])
        b.rbox("WoodLight", (0, 0, 0.77), (1.52, 1.52, 1.52), 0.12)
        for a in range(4):
            r = rot_z(a * PI / 2)
            p = r @ Vector((0, -0.76, 0.77))
            b.rbox(c, tuple(p), (1.22, 0.1, 1.22), 0.05, r, seg=1)
            tm = K.text_mesh(t, 1.0, 0.06)
            b.merge("CandyWhite", tm, r @ T(0, -0.82, 0.77) @ rot_x(PI / 2))
            tm.free()
        if i == 2:
            b.dome("Snow", (0.1, 0.1, 1.5), 0.55, 0.5, 0.2, seed=1)
    b.m = keep


def drum(b, s=1.0):
    b.lathe("CandyRed", [(1.15 * s, 0.2 * s), (1.15 * s, 1.5 * s)], 20)
    for z in (0.12, 1.58):
        b.lathe("RibbonGold", [(1.15 * s, (z - 0.14) * s), (1.24 * s, (z - 0.1) * s), (1.24 * s, (z + 0.1) * s), (1.15 * s, (z + 0.14) * s)], 20)
    b.lathe("CandyWhite", [(1.13 * s, 1.55 * s), (1.13 * s, 1.68 * s), (1.0 * s, 1.7 * s)], 20)
    n = 8
    for i in range(n):
        a0, a1, a2 = (2 * PI * (i + k) / n for k in (0, 0.5, 1))
        p = [(math.cos(a) * 1.19 * s, math.sin(a) * 1.19 * s, z * s) for a, z in ((a0, 0.25), (a1, 1.45), (a2, 0.25))]
        b.tube("CandyWhite", p, 0.045 * s, seg=4)
    for x, a in ((-0.3, 0.5), (0.35, -0.4)):
        m = T(x * s, 0, 1.8 * s) @ rot_z(a)
        b.cylinder("WoodLight", tuple(m @ Vector((0, -0.9 * s, 0))), tuple(m @ Vector((0, 0.8 * s, 0.06))), 0.07 * s, seg=6)
        b.sphere("WoodLight", tuple(m @ Vector((0, -0.9 * s, 0))), 0.14 * s, seg=7, rings=5)


def bear(b, s=1.0, scarf="CandyRed"):
    keep = b.m.copy()
    b.m = b.m @ S(s)
    c, l = "BearBrown", "BearLight"
    b.sphere(c, (0, 0.1, 1.05), 1.05, seg=14, rings=10, scale=(0.95, 0.85, 1.0))
    b.sphere(l, (0, -0.42, 1.0), 0.66, seg=12, rings=8, scale=(1, 0.7, 1))
    b.sphere(c, (0, -0.05, 2.55), 0.88, seg=14, rings=10, scale=(1.05, 0.95, 0.92))
    b.sphere(l, (0, -0.75, 2.35), 0.38, seg=10, rings=7, scale=(1.1, 0.8, 0.85))
    b.sphere("Black2", (0, -1.05, 2.5), 0.13, seg=8, rings=5, scale=(1.3, 0.8, 0.9))
    for sx in (-1, 1):
        b.sphere(c, (sx * 0.68, 0, 3.2), 0.34, seg=10, rings=7, scale=(1, 0.6, 1))
        b.sphere(l, (sx * 0.68, -0.14, 3.2), 0.2, seg=8, rings=6, scale=(1, 0.6, 1))
        b.sphere("Black2", (sx * 0.34, -0.8, 2.72), 0.09, seg=7, rings=5)
        b.sphere(c, (sx * 0.98, -0.25, 1.35), 0.36, seg=10, rings=7, scale=(0.85, 0.95, 1.6), matrix=rot_y(sx * 0.5))
        b.sphere(c, (sx * 0.62, -0.95, 0.38), 0.42, seg=10, rings=7, scale=(0.95, 1.45, 0.9))
        b.sphere(l, (sx * 0.66, -1.5, 0.42), 0.27, seg=9, rings=6, scale=(1, 0.35, 1))
    b.lathe(scarf, [(0.62, 1.72), (0.82, 1.78), (0.84, 1.92), (0.6, 2.0)], 14)
    bow(b, (0, -0.86, 1.75), 0.42, scarf, tails=True)
    b.m = keep


def gear(b, r=1.6, color="RibbonGold", th=0.4, lean=0.2):
    m = T(0, 0, r * 0.98) @ rot_x(-lean)
    pts = []
    n = 10
    for i in range(n):
        a = 2 * PI * i / n
        for da, rr in ((-0.17, 0.8), (-0.11, 1.0), (0.11, 1.0), (0.17, 0.8)):
            pts.append((math.cos(a + da) * r * rr, math.sin(a + da) * r * rr))
    b.plate(color, pts, th, m, bevel=0.06)
    b.lathe("Black2", [(r * 0.26, -th * 0.62), (r * 0.26, th * 0.62)], 14, m @ rot_x(PI / 2))
    b.lathe("Wood" if color != "Wood" else "WoodLight", [(r * 0.62, -th * 0.55), (r * 0.62, th * 0.55)], 18, m @ rot_x(PI / 2))
    for i in range(5):
        a = 2 * PI * i / 5
        b.sphere(color, tuple(m @ Vector((math.cos(a) * r * 0.45, 0, math.sin(a) * r * 0.45))), r * 0.09, seg=6, rings=5, scale=(1, th * 7 / r * 0.45, 1))


def gears(b, seed=0):
    keep = b.m.copy()
    for x, y, r, c in ((-0.8, 0.3, 1.7, "RibbonGold"), (1.2, 0.0, 1.15, "Steel"), (0.3, -0.7, 0.75, "CandyRed")):
        b.m = keep @ T(x, y, 0)
        gear(b, r, c)
    b.m = keep
    clump(b, 1.1, seed=31 + seed, n=3, h=0.3)


def workbench(b):
    """엘프 작업대: 연장 + 만들다 만 장난감."""
    b.rbox("WoodLight", (0, 0, 2.3), (4.2, 1.8, 0.28), 0.06, seg=1)
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.rbox("WoodDark", (sx * 1.8, sy * 0.65, 1.1), (0.32, 0.32, 2.2), 0.05, seg=1)
        b.rbox("WoodDark", (sx * 1.8, 0, 0.7), (0.2, 1.3, 0.22), 0.04, seg=1)
    b.rbox("Wood", (0, 0, 0.72), (3.5, 1.2, 0.16), 0.04, seg=1)
    keep = b.m.copy()
    b.m = keep @ T(-1.35, 0.1, 2.44) @ S(0.42)
    bear(b, 1.0, "Teal")
    b.m = keep @ T(1.4, 0.2, 2.44) @ S(0.5)
    drum(b)
    b.m = keep @ T(-0.9, 0, 0.8) @ S(0.55)
    gift(b, 1.8, 1.6, 1.4, 1)
    b.m = keep @ T(0.8, 0, 0.8) @ S(0.55)
    gift(b, 2.2, 1.6, 1.2, 4)
    b.m = keep
    K.hammer(b, (0.05, -0.35, 2.55), 1.2, PI / 2 - 0.1, "Steel", "CandyRed")
    b.cylinder("CandyBlue", (0.2, 0.45, 2.44), (0.2, 0.45, 2.95), 0.22, seg=10)
    b.cylinder("CandyYellow", (-0.3, 0.5, 2.44), (-0.3, 0.5, 2.85), 0.2, seg=10)
    b.cylinder("WoodLight", (0.2, 0.45, 2.9), (0.35, 0.4, 3.5), 0.04, seg=5)
    cap(b, (1.9, 0.75, 2.42), 0.4, 0.3, 0.18)


def sack(b, s=1.0):
    """산타 선물 자루."""
    keep = b.m.copy()
    b.m = b.m @ S(s)
    b.lathe("CandyRed", [(1.2, 0), (1.5, 0.35), (1.5, 1.2), (1.2, 2.0), (0.95, 2.35)], 16)
    b.lathe("CandyWhite", [(0.95, 2.25), (1.2, 2.35), (1.24, 2.6), (1.0, 2.75), (0.7, 2.6)], 16)
    b.lathe("RibbonGold", [(1.0, 2.05), (1.12, 2.1), (1.1, 2.24), (0.97, 2.28)], 16)
    bow(b, (0, -1.1, 2.1), 0.5, "RibbonGold")
    k2 = b.m.copy()
    for x, y, w, st, a in ((-0.35, 0.2, 0.9, 1, 0.3), (0.45, 0.1, 0.8, 5, -0.4), (0.05, -0.35, 0.65, 2, 0.1)):
        b.m = k2 @ T(x, y, 2.45) @ rot_z(a) @ rot_y(a * 0.5)
        gift(b, w, w, w, st)
    b.m = k2 @ T(0.1, 0.55, 2.3) @ rot_z(0.5)
    cane(b, 2.2, 0.13, seg=8)
    b.m = keep
    clump(b, 1.1 * s, seed=17, n=2, h=0.25)


def soldier_ball(b, r=0.9):
    for sec in range(6):
        vs, fs = [], []
        for i in range(9):
            ph = -PI / 2 + PI * i / 8
            for j in range(4):
                a = 2 * PI * (sec + j / 3) / 6
                vs.append((math.cos(ph) * math.cos(a) * r, math.cos(ph) * math.sin(a) * r, r + math.sin(ph) * r))
        for i in range(8):
            for j in range(3):
                p = i * 4 + j
                fs.append((p, p + 1, p + 5, p + 4))
        b.add(("CandyRed", "CandyWhite", "CandyBlue", "CandyWhite", "CandyYellow", "CandyWhite")[sec], vs, fs)


# ---------------------------------------------------------------- 마법
def globe(b, r=2.2, base="barrel", inner="house"):
    """스노글로브: 통·상자 위 유리 공, 안에 작은 마을."""
    keep = b.m.copy()
    if base == "barrel":
        barrel(b, r * 0.86, r * 0.95, snow=False)
        top = r * 0.95
    else:
        crate(b, r * 1.7, r * 1.7, r * 0.8, snow=False)
        top = r * 0.8
    b.lathe("WoodDark", [(r * 0.86, top), (r * 0.9, top + 0.08), (r * 0.8, top + r * 0.17), (r * 0.66, top + r * 0.22)], 20)
    b.lathe("RibbonGold", [(r * 0.86, top + r * 0.05), (r * 0.91, top + r * 0.06), (r * 0.88, top + r * 0.12), (r * 0.84, top + r * 0.12)], 20)
    cz = top + r * 1.02
    b.sphere("GlobeGlass", (0, 0, cz), r, seg=24, rings=16)
    # 눈 바닥
    prof = [(r * 0.62, cz - r * 0.76), (r * 0.86, cz - r * 0.48), (r * 0.9, cz - r * 0.36), (r * 0.6, cz - r * 0.26), (r * 0.25, cz - r * 0.2), (0.001, cz - r * 0.19)]
    b.lathe("Snow", prof, 18)
    b.m = keep @ T(0, 0, cz - r * 0.24) @ S(r * 0.42)
    if inner == "house":
        b.plate("CandyRed", [(-0.6, 0), (0.6, 0), (0.6, 0.75), (0, 1.35), (-0.6, 0.75)], 1.0, bevel=0.03, seg=1)
        for sx in (-1, 1):
            b.rbox("Snow", (sx * 0.36, 0, 1.15), (1.02, 1.3, 0.2), 0.09, rot_y(sx * 0.785))
        for sy in (-1, 1):
            b.rbox("WoodDark", (0, sy * 0.5, 0.28), (0.3, 0.1, 0.56), 0.03, seg=1)
            for x in (-0.36, 0.36):
                b.rbox("GlowWarm", (x, sy * 0.5, 0.5), (0.2, 0.1, 0.24), 0.02, seg=1)
        b.rbox("Stone", (0.35, 0.2, 1.3), (0.22, 0.22, 0.6), 0.03, seg=1)
        k2 = b.m.copy()
        for x, y, h in ((-1.15, 0.3, 1.5), (1.1, -0.2, 1.2), (0.2, 1.15, 1.3)):
            b.m = k2 @ T(x, y, -0.12)
            for i in range(3):
                tier(b, h * (0.1 + 0.27 * i), h * (0.5 + 0.25 * i), h * 0.3 * (1 - 0.25 * i), i, seg=10)
    else:
        deco_tree(b, 2.3, 5)
        k2 = b.m.copy()
        for x, y, st in ((-0.9, -0.5, 0), (0.95, -0.3, 1), (0.6, 0.8, 5)):
            b.m = k2 @ T(x, y, 0) @ S(0.3)
            gift(b, 1.6, 1.6, 1.4, st)
    b.m = keep
    rnd = random.Random(int(r * 10))
    for i in range(26):  # 떠 있는 눈
        a, t, d = rnd.uniform(0, 6.28), rnd.uniform(-0.1, 0.85), rnd.uniform(0.3, 0.9)
        q = math.sqrt(max(0, 1 - t * t)) * d
        b.sphere("Icing", (math.cos(a) * q * r, math.sin(a) * q * r, cz + t * r * 0.9), 0.05, seg=4, rings=3)
    clump(b, r * 0.75, seed=int(r * 7), n=3, h=0.25)


def shard(b, color, p, h, r, tilt, az, seg=6):
    m = T(*p) @ rot_z(az) @ rot_y(tilt)
    prof = [(r * 0.75, -0.2), (r, h * 0.22), (r * 0.86, h * 0.74), (0.001, h)]
    b.lathe(color, prof, seg, m)


def crystals(b, s=1.0, seed=0, main="Crystal", accent="CrystalPurple"):
    rnd = random.Random(seed)
    keep = b.m.copy()
    b.m = b.m @ S(s)
    shard(b, main, (0, 0.2, 0), 5.6, 0.85, 0.05, 0)
    data = [(1.0, 0.1, 4.0, 0.62, 0.35), (-1.0, 0.2, 4.3, 0.66, 0.3), (0.3, -0.9, 3.0, 0.52, 0.42), (-0.6, -0.8, 2.3, 0.45, 0.55),
            (1.6, -0.5, 2.2, 0.42, 0.7), (-1.7, -0.3, 2.3, 0.42, 0.7), (0.5, 1.1, 3.2, 0.5, 0.45), (-0.7, 1.1, 2.4, 0.42, 0.6)]
    for i, (x, y, h, r, t) in enumerate(data):
        shard(b, (accent, main, "CrystalLight")[i % 3], (x, y, 0), h * rnd.uniform(0.9, 1.1), r, t, math.atan2(y, x))
    for i in range(6):
        a = 2 * PI * i / 6 + 0.3
        b.blob("StoneDark" if i % 2 else "Stone", (math.cos(a) * 1.9, math.sin(a) * 1.6, 0.15), 0.55, scale=(1.2, 1, 0.75), seed=seed + i, rough=0.12)
    b.m = keep
    for i in range(4):
        a = 2 * PI * i / 4 + 0.8
        b.dome("Snow", (math.cos(a) * 2.0 * s, math.sin(a) * 1.8 * s, -0.03), 1.0 * s, 0.8 * s, 0.45 * s, seed=seed + i)


def mushrooms(b, seed=0, caps=("PurpleCloth", "CandyRed", "Teal")):
    for i, (x, y, h, r) in enumerate(((0, 0.2, 2.4, 1.15), (1.15, -0.3, 1.5, 0.8), (-0.95, -0.5, 1.2, 0.65))):
        c = caps[(i + seed) % len(caps)]
        b.lathe("Cream", [(r * 0.34, 0), (r * 0.26, h * 0.4), (r * 0.3, h * 0.85)], 10, T(x, y, 0))
        b.lathe(c, [(r * 0.75, h * 0.72), (r, h * 0.78), (r * 0.94, h * 0.95), (r * 0.62, h * 1.18), (0.001, h * 1.28)], 14, T(x, y, 0))
        b.lathe("GlowBlue" if seed % 2 else "PotionPink", [(r * 0.3, h * 0.75), (r * 0.74, h * 0.735)], 14, T(x, y, 0))
        for k in range(6):
            a = 2 * PI * k / 6 + i
            q = 0.72 if k % 2 else 0.45
            zz = h * (1.08 if k % 2 else 1.2)
            b.sphere("CandyWhite", (x + math.cos(a) * r * q, y + math.sin(a) * r * q, zz), r * 0.13, seg=7, rings=4, scale=(1, 1, 0.45))
    clump(b, 0.9, seed=seed, n=2, h=0.25)


def cauldron(b, s=1.0, liquid="PotionPurple"):
    keep = b.m.copy()
    b.m = b.m @ S(s)
    b.lathe("Black2", [(0.7, 0.55), (1.35, 0.95), (1.6, 1.7), (1.4, 2.4), (1.2, 2.6), (1.45, 2.7), (1.48, 2.88), (1.2, 2.9), (1.15, 2.6)], 18)
    b.lathe(liquid, [(1.2, 2.6), (0.7, 2.7), (0.001, 2.72)], 18)
    rnd = random.Random(3)
    for i in range(11):
        a, d = rnd.uniform(0, 6.28), rnd.uniform(0, 0.95)
        b.sphere(liquid if i % 2 else "PotionPink", (math.cos(a) * d, math.sin(a) * d, 2.72 + rnd.uniform(0, 0.25) + (0.6 * (i % 4 == 0))), rnd.uniform(0.13, 0.32), seg=8, rings=6)
    for i in range(3):
        a = 2 * PI * i / 3 + 0.5
        b.cylinder("Black2", (math.cos(a) * 1.1, math.sin(a) * 1.1, 0), (math.cos(a) * 0.9, math.sin(a) * 0.9, 0.95), 0.16, seg=6)
    for sx in (-1, 1):
        b.tube("Steel", [(sx * 1.5, math.cos(t) * 0.35, 2.3 + math.sin(t) * -0.35) for t in [PI * i / 6 for i in range(7)]], 0.08, seg=5)
    for i in range(5):
        a = 2 * PI * i / 5
        b.cylinder("WoodDark", (math.cos(a) * 1.1, math.sin(a) * 1.1, 0.12), (-math.cos(a) * 0.2, -math.sin(a) * 0.2, 0.42), 0.14, seg=6)
        b.cylinder("GlowRed" if i % 2 else "GlowWarm", (math.cos(a) * 0.45, math.sin(a) * 0.45, 0.25), (math.cos(a) * 0.35, math.sin(a) * 0.35, 0.95), 0.2, seg=6, r2=0.02)
    b.m = keep


def big_potion(b, s=1.0, liquid="PotionPurple", shape=0):
    keep = b.m.copy()
    b.m = b.m @ S(s)
    if shape == 0:
        b.sphere("Glass", (0, 0, 1.1), 1.15, seg=16, rings=11)
        b.sphere(liquid, (0, 0, 1.0), 0.98, seg=14, rings=9, scale=(1, 1, 0.85))
        t = 2.15
    else:
        b.lathe("Glass", [(1.05, 0), (1.1, 0.15), (0.42, 2.05)], 14)
        b.lathe(liquid, [(0.95, 0.08), (0.98, 0.2), (0.6, 1.4)], 14)
        t = 2.0
    b.lathe("Glass", [(0.4, t - 0.15), (0.36, t + 0.55), (0.48, t + 0.6), (0.48, t + 0.72)], 12)
    b.cylinder("Cork", (0, 0, t + 0.55), (0, 0, t + 1.05), 0.32, seg=10, r2=0.38)
    b.lathe("RibbonGold", [(0.41, t + 0.1), (0.46, t + 0.14), (0.46, t + 0.26), (0.41, t + 0.3)], 12)
    K.star3d(b, (0, -0.46 if shape == 0 else -0.5, t + 0.0), 0.3, 0.1, "RibbonGold")
    b.m = keep


def potions(b, seed=0):
    cs = ["PotionPurple", "PotionPink", "PotionBlue", "PotionGreen", "PotionYellow"]
    keep = b.m.copy()
    for i, (x, y, s) in enumerate(((-0.95, 0.3, 1.0), (0.95, 0.4, 0.8), (0.1, -0.9, 0.62))):
        b.m = keep @ T(x, y, 0)
        big_potion(b, s, cs[(seed + i) % 5], (seed + i) % 2)
    b.m = keep
    clump(b, 0.9, seed=seed + 60, n=2, h=0.25)


def moon_post(b, h=8.0, kind="moon"):
    """달·별 등 거는 휜 기둥."""
    b.tube("PurpleDark",
           [(0, 0, 0), (0, 0, h * 0.7), (0.15, 0, h * 0.86), (0.7, 0, h * 0.97), (1.4, 0, h * 0.97), (1.8, 0, h * 0.88), (1.65, 0, h * 0.8)], 0.17, seg=8)
    b.rbox("StoneDark", (0, 0, 0.25), (1.0, 1.0, 0.5), 0.12)
    b.cylinder("RibbonGold", (1.45, 0, h * 0.965), (1.45, 0, h * 0.76), 0.03, seg=4)
    c = (1.45, 0, h * 0.62)
    if kind == "moon":
        R = h * 0.15
        o = [(math.cos(t) * R, math.sin(t) * R) for t in [math.radians(50 + 260 * i / 20) for i in range(21)]]
        q = [(math.cos(t) * R * 0.78 + R * 0.45, math.sin(t) * R * 0.78) for t in [math.radians(282 - 204 * i / 16) for i in range(17)]]
        b.plate("Moon", o + q, 0.4, T(*c), bevel=0.1)
    else:
        K.star3d(b, c, h * 0.15, 0.34, "Moon")
    for i, z in enumerate((0.45, 0.6)):
        K.star3d(b, (0, -0.25, h * z), 0.32, 0.12, "RibbonGold")
        K.star3d(b, (0, 0.25, h * z), 0.32, 0.12, "RibbonGold")
    clump(b, 0.85, seed=int(h * 3), n=3, h=0.4)


def books(b, seed=0):
    rnd = random.Random(seed)
    cs = ["PurpleCloth", "BookRed", "BookBlue", "BookGreen", "Plum"]
    z = 0
    for i in range(4):
        w = 2.1 - 0.22 * i
        K.book(b, (rnd.uniform(-0.12, 0.12), rnd.uniform(-0.1, 0.1), z), (w, w * 0.75, 0.42), cs[(i + seed) % 5], rnd.uniform(-0.35, 0.35))
        z += 0.42
    for x, y, h in ((-0.35, 0.1, 0.85), (0.3, 0.2, 0.55), (0.1, -0.25, 0.4)):
        b.cylinder("Cream", (x, y, z), (x, y, z + h), 0.17, seg=8)
        b.sphere("GlowWarm", (x, y, z + h + 0.17), 0.12, seg=7, rings=5, scale=(0.8, 0.8, 1.6))
    clump(b, 0.9, seed=seed + 3, n=2, h=0.2)


# ---------------------------------------------------------------- 길바닥
def stone_star(b, r=1.9, body="Stone", glow="CrystalLight"):
    b.lathe(body, [(r * 0.98, 0), (r, 0.08), (r * 0.94, 0.26), (r * 0.8, 0.28)], 9)
    b.add(glow, [(x, z, 0.33) for x, z in star_outline(r * 0.58)] + [(0, 0, 0.36)], [(i, (i + 1) % 10, 10) for i in range(10)])
    b.dome("Snow", (r * 0.8, r * 0.5, -0.02), 0.7, 0.5, 0.35, seed=2)


def wood_disc(b, r=1.9):
    b.lathe("WoodDark", [(r * 0.98, 0), (r, 0.06), (r, 0.22), (r * 0.95, 0.27)], 18)
    b.lathe("WoodLight", [(r * 0.9, 0.27), (r * 0.9, 0.3), (r * 0.6, 0.31)], 18)
    for q in (0.72, 0.5, 0.28):
        b.tube("Wood", [(math.cos(2 * PI * i / 18) * r * q, math.sin(2 * PI * i / 18) * r * q, 0.31) for i in range(19)], 0.035, seg=4)
    b.dome("Snow", (-r * 0.8, r * 0.5, -0.02), 0.7, 0.5, 0.33, seed=7)


def flake_disc(b, r=1.9):
    b.lathe("FrameGreen", [(r * 0.98, 0), (r, 0.06), (r, 0.2), (r * 0.95, 0.27)], 20)
    b.lathe("CandyRed", [(r * 0.88, 0.27), (r * 0.88, 0.3), (r * 0.5, 0.31)], 20)
    flake(b, (0, 0, 0), r * 0.68, T(0, 0, 0.32) @ rot_x(PI / 2), 0.05)
    b.dome("Snow", (r * 0.8, -r * 0.5, -0.02), 0.7, 0.5, 0.33, seed=12)


# ---------------------------------------------------------------- 기차 (앞 -Y, 바퀴 밑이 z = 0)
# ---------------------------------------------------------------- 리더보드: 시상식 축제
COLORS.update({"TrGold": (250, 192, 60), "TrGoldDark": (204, 140, 34), "TrSilver": (212, 218, 232), "TrBronze": (216, 134, 80),
               "FanGrey": (150, 156, 176), "FanFox": (232, 128, 58)})
MATERIAL.update({"TrGold": "Metal", "TrGoldDark": "Metal", "TrSilver": "Metal", "TrBronze": "Metal", "FanGrey": "Fabric", "FanFox": "Fabric"})
UP = lambda: rot_x(PI / 2)  # z축으로 돌린 그릇·원판을 앞(-Y)을 보게 세운다
PARTY = ("CandyRed", "RibbonGold", "Green", "CandyWhite", "CandyBlue", "CandyPink")


def laurel(b, c, r, color="TrGold", n=8, leaf=0.3):
    """월계수: 아래에서 양쪽으로 올라가는 잎. c는 가운데, 앞이 -Y."""
    for sx in (-1, 1):
        arc = [(-PI / 2 + sx * (0.12 + 2.35 * i / 8)) for i in range(9)]
        b.tube(color, [(c[0] + math.cos(a) * r, c[1], c[2] + math.sin(a) * r) for a in arc], leaf * 0.16, seg=4)
        for i in range(n):
            a = -PI / 2 + sx * (0.3 + 2.15 * i / (n - 1))
            for side in (-1, 1):
                q = r + side * leaf * 0.55
                b.sphere(color, (c[0] + math.cos(a) * q, c[1] - 0.03, c[2] + math.sin(a) * q), leaf, seg=4, rings=3, scale=(0.4, 0.25, 1.0),
                         matrix=rot_y(-(a + sx * PI / 2 - sx * side * 0.5) + PI / 2))


def trophy(b, h=8.0, color="TrGold", dark="TrGoldDark", base=True, detail=1.0):
    """큰 우승컵: 빨간 받침, 손잡이 둘, 앞뒤 별과 월계수, 리본."""
    keep = b.m.copy()
    b.m = b.m @ S(h / 8.0)
    sg = max(10, int(22 * detail))
    if base:
        b.lathe("CandyRed", [(1.75, 0), (1.75, 0.95), (1.6, 1.05)], sg)
        for z in (0.1, 0.9):
            b.lathe(color, [(1.76, z - 0.1), (1.86, z - 0.06), (1.86, z + 0.06), (1.76, z + 0.1)], sg)
        b.lathe("Snow", [(1.7, 1.0), (1.78, 1.1), (1.6, 1.3), (0.9, 1.4)], sg)
    b.lathe(dark, [(1.15, 1.2), (1.15, 1.6), (0.95, 1.72), (0.6, 1.8)], sg)
    b.lathe(color, [(0.62, 1.78), (0.4, 2.1), (0.3, 2.7), (0.36, 2.95), (0.62, 3.05), (0.62, 3.2), (0.34, 3.3), (0.6, 3.6), (1.25, 4.1),
                    (1.7, 4.9), (1.95, 6.0), (2.05, 7.1), (2.2, 7.3), (2.2, 7.45), (1.98, 7.45), (1.85, 7.1), (0.0, 6.9)], sg)
    for sx in (-1, 1):
        b.tube(color, [(sx * x, 0, z) for x, z in ((1.9, 6.85), (2.5, 7.05), (3.0, 6.7), (3.05, 6.0), (2.7, 5.3), (2.15, 4.85), (1.6, 4.75))], 0.17, seg=7)
        b.sphere(color, (sx * 3.08, 0, 6.35), 0.27, seg=7, rings=5)
    for f in ((0, PI) if detail >= 1 else (0,)):
        m = b.m.copy()
        b.m = m @ rot_z(f)
        K.star3d(b, (0, -1.98, 5.75), 0.72, 0.3, "CandyWhite")
        laurel(b, (0, -1.98, 5.7), 1.1, dark, n=6, leaf=0.28)
        bow(b, (0, -0.5, 3.1), 0.8)
        b.m = m
    for i in range(int(9 * detail)):  # 컵에 담긴 별과 공
        a = i * 2.4
        b.sphere(PARTY[i % 6], (math.cos(a) * 1.2, math.sin(a) * 1.2, 7.25), 0.5, seg=8, rings=5)
    K.star3d(b, (0, 0, 8.25), 0.95, 0.4, "GlowWarm", facing=PI / 4)
    b.m = keep
    if base:
        clump(b, 1.6 * h / 8, seed=3, n=4, h=0.35)


def medal(b, n="1", color="TrGold", dark="TrGoldDark", ribbon=("CandyRed", "CandyWhite"), r=1.65):
    """큰 메달 판: 받침, 리본 두 갈래, 숫자와 월계수 (앞뒤 같은 모양)."""
    b.rbox("WoodDark", (0, 0, 0.3), (2.6, 1.3, 0.6), 0.1, seg=1)
    b.rbox("Snow", (0, 0, 0.62), (2.7, 1.4, 0.24), 0.11)
    b.cylinder("Wood", (0, 0.0, 0.5), (0, 0.0, 6.3), 0.15, seg=7)
    b.rbox("Wood", (0, 0, 6.2), (3.0, 0.3, 0.3), 0.08, seg=1)
    b.rbox("Snow", (0, 0, 6.42), (3.1, 0.44, 0.24), 0.11)
    z = r + 0.95
    for sx in (-1, 1):
        for k, (w, c, d) in enumerate(((0.95, ribbon[0], 0.34), (0.34, ribbon[1], 0.4))):
            x0, x1 = 0.22 * sx, 0.98 * sx
            o = [(x0 - w / 2, z + r * 0.7), (x0 + w / 2, z + r * 0.7), (x1 + w / 2, 6.2), (x1 - w / 2, 6.2)]
            b.plate(c, o, d + 0.02 * (sx > 0), bevel=0)
    b.lathe(dark, [(0, -0.3), (r * 0.98, -0.3), (r * 1.04, -0.2), (r * 1.04, 0.2), (r * 0.98, 0.3), (0, 0.3)], 26, T(0, 0, z) @ UP())
    for f in (0, PI):
        m = b.m.copy()
        b.m = m @ rot_z(f)
        b.lathe(color, [(r * 0.96, 0.28), (r * 0.94, 0.42), (r * 0.82, 0.42), (r * 0.8, 0.32), (0, 0.32)], 26, T(0, 0, z) @ UP())
        tm = K.text_mesh(n, r * 1.05, 0.1)
        b.merge("CandyWhite", tm, T(0, -0.38, z + 0.05) @ rot_x(PI / 2))
        tm.free()
        laurel(b, (0, -0.36, z), r * 0.64, dark, n=6, leaf=0.2)
        b.m = m
    clump(b, 1.2, seed=ord(n[0]), n=3, h=0.4)


def crown_stand(b, h=5.0):
    """빨간 방석 위 왕관."""
    b.lathe("CandyRed", [(1.3, 0), (1.3, 0.35), (0.85, 0.55), (0.7, 0.9), (0.7, 1.7), (0.95, 2.0), (1.25, 2.1), (1.25, 2.35), (0, 2.35)], 8)
    for r, z in ((1.33, 0.32), (0.74, 1.3), (1.28, 2.22)):
        b.lathe("TrGold", [(r - 0.04, z - 0.1), (r + 0.06, z - 0.06), (r + 0.06, z + 0.06), (r - 0.04, z + 0.1)], 8)
    b.rbox("CandyRed", (0, 0, 2.68), (2.5, 2.5, 0.66), 0.32, rot_z(PI / 8), seg=2)
    for i in range(4):
        a = PI / 8 + PI / 4 + i * PI / 2
        b.sphere("TrGold", (math.cos(a) * 1.65, math.sin(a) * 1.65, 2.62), 0.18, seg=6, rings=4)
        b.cylinder("RibbonGold", (math.cos(a) * 1.65, math.sin(a) * 1.65, 2.6), (math.cos(a) * 1.7, math.sin(a) * 1.7, 2.1), 0.1, seg=5, r2=0.17)
    b.lathe("TrGold", [(0.95, 3.0), (1.05, 3.05), (1.05, 3.35), (0.98, 3.42), (0.9, 3.35), (0.9, 3.0)], 20)
    b.lathe("Ribbon", [(0.9, 3.2), (0.98, 3.7), (0.8, 4.1), (0.35, 4.3), (0, 4.32)], 14)
    for i in range(8):
        a = 2 * PI * i / 8
        m = rot_z(a) @ T(0, -1.02, 3.3)
        b.plate("TrGold", [(-0.38, 0), (0.38, 0), (0.12, 0.62), (0, 0.95), (-0.12, 0.62)], 0.12, m @ rot_x(0.14), bevel=0.03, seg=1)
        b.sphere("CandyWhite" if i % 2 else "BulbRed", tuple(m @ Vector((0, 0.13, 1.02))), 0.14, seg=7, rings=5)
        b.sphere(("BulbRed", "BulbGreen", "BulbBlue")[i % 3], tuple(m @ Vector((0, -0.05, -0.1))), 0.12, seg=6, rings=4)
    b.sphere("TrGold", (0, 0, 4.42), 0.22, seg=8, rings=6)
    clump(b, 1.3, seed=8, n=3, h=0.35)


def banner_pole(b, h=9.6, color="CandyRed", mark="star"):
    """금 별이 달린 높은 깃대와 긴 깃발 (앞뒤 같은 무늬)."""
    b.lathe("StoneDark", [(0.75, 0), (0.75, 0.3), (0.45, 0.5), (0.25, 0.6)], 10)
    b.cylinder("TrGold", (0, 0, 0.4), (0, 0, h - 0.5), 0.15, seg=8)
    b.sphere("TrGold", (0, 0, h - 0.5), 0.26, seg=8, rings=6)
    K.star3d(b, (0, 0, h + 0.15), 0.62, 0.28, "GlowWarm")
    b.cylinder("TrGold", (-1.25, 0, h - 1.3), (1.25, 0, h - 1.3), 0.1, seg=6)
    top, bot, w = h - 1.35, h - 6.0, 1.08
    o = [(-w, top), (-w, bot), (0, bot + 0.75), (w, bot), (w, top)]
    b.plate("RibbonGold", o, 0.42, T(0, 0, 0), bevel=0)
    k = 0.84
    zc = (top + bot) / 2 + 0.15
    b.plate(color, [(x * k, zc + (z - zc) * 0.93) for x, z in o], 0.5, bevel=0)
    for sx in (-1, 1):
        b.sphere("TrGold", (sx * 1.3, 0, h - 1.3), 0.17, seg=6, rings=4)
        b.sphere("TrGold", (sx * w, 0, bot - 0.1), 0.15, seg=6, rings=4)
    for f in (0, PI):
        m = b.m.copy()
        b.m = m @ rot_z(f)
        if mark == "star":
            K.star3d(b, (0, -0.26, zc + 0.75), 0.6, 0.14, "TrGold")
        else:
            for i in range(3):
                z, r = zc + 0.2 + i * 0.42, 0.62 - i * 0.14
                b.plate("TrGold", [(-r, z), (r, z), (0, z + 0.75)], 0.1, T(0, -0.27 - 0.03 * i, 0), bevel=0)
        laurel(b, (0, -0.28, zc + 0.75), 0.8, "TrGold", n=5, leaf=0.17)
        b.m = m
    clump(b, 1.0, seed=int(h * 3), n=3, h=0.4)


def spotlight(b):
    """시상대를 비추는 무대 조명 (앞 = 비추는 쪽)."""
    for i in range(3):
        a = PI / 2 + 2 * PI * i / 3
        b.cylinder("Black2", (0, 0, 1.9), (math.cos(a) * 0.95, math.sin(a) * 0.95, 0), 0.09, seg=6)
    b.cylinder("Black2", (0, 0, 1.2), (0, 0, 2.5), 0.11, seg=6)
    m = T(0, 0, 2.95) @ rot_x(PI / 2 - 0.5)  # 살짝 위로
    b.lathe("Black2", [(0, -0.85), (0.45, -0.8), (0.6, -0.5), (0.66, 0.5), (0.76, 0.75), (0.7, 0.75), (0.62, 0.55)], 14, m)
    b.lathe("TrGold", [(0.66, 0.36), (0.72, 0.4), (0.72, 0.52), (0.67, 0.55)], 14, m)
    b.lathe("GlowWarm", [(0.66, 0.6), (0.4, 0.68), (0, 0.7)], 14, m)
    for sx in (-1, 1):
        b.rbox("Black2", (sx * 0.78, 0, 2.7), (0.1, 0.3, 0.9), 0.04, seg=1)
        b.rbox("Black2", tuple(m @ Vector((sx * 0.86, 0, 1.0))), (0.06, 1.0, 0.7), 0.02, rot_x(PI / 2 - 0.5) @ rot_y(sx * 0.45), seg=1)
    b.dome("Snow", (0, 0.1, 3.5), 0.55, 0.5, 0.22, seed=2)


def confetti(b, n, spread, z0, z1, seed=0, size=0.24):
    rnd = random.Random(seed)
    for i in range(n):
        x, y, z = rnd.uniform(-1, 1) * spread, rnd.uniform(-1, 1) * spread, rnd.uniform(z0, z1)
        rot = rot_z(rnd.uniform(0, 6)) @ rot_x(rnd.uniform(-1.2, 1.2) if z1 > 0.3 else 0)
        b.cbox(PARTY[i % 6], (x, y, z), (size, size * 0.6, 0.05), rot)


def popper(b, seed=0, color="CandyRed"):
    """축포: 줄무늬 고깔에서 리본과 색종이가 터져 나온다."""
    b.rbox("Wood", (0, 0.2, 0.25), (1.3, 1.5, 0.5), 0.08, seg=1)
    m = T(0, 0.35, 0.5) @ rot_x(0.42)
    b.lathe(color, [(0.12, 0), (0.95, 2.6)], 14, m)
    for t in (0.25, 0.55, 0.85):
        r = 0.12 + 0.83 * t
        b.lathe("RibbonGold", [(r + 0.0, 2.6 * t - 0.12), (r + 0.06, 2.6 * t - 0.1), (r + 0.1, 2.6 * t + 0.12), (r + 0.04, 2.6 * t + 0.14)], 14, m)
    b.lathe("TrGold", [(0.93, 2.5), (1.08, 2.55), (1.08, 2.72), (0.9, 2.72), (0.7, 2.5), (0, 2.45)], 14, m)
    rnd = random.Random(seed)
    for i in range(6):
        a = 2 * PI * i / 6 + seed
        ln = rnd.uniform(1.8, 2.8)
        pts = []
        for j in range(12):
            t = j / 11
            out = 0.3 + t * 1.15
            w = 0.2 * math.sin(t * 13 + i)
            pts.append(m @ Vector((math.cos(a) * out - math.sin(a) * w, math.sin(a) * out + math.cos(a) * w, 2.5 + ln * math.sin(t * 2.2) * 0.9)))
        b.tube(PARTY[i], pts, 0.07, seg=4)
    for i in range(16):
        a, r, z = rnd.uniform(0, 6.3), rnd.uniform(0.1, 1.5), rnd.uniform(3.0, 5.0)
        b.cbox(PARTY[i % 6], tuple(m @ Vector((math.cos(a) * r, math.sin(a) * r, z))), (0.26, 0.16, 0.05), rot_z(a) @ rot_x(r))
    for i in range(2):
        K.star3d(b, tuple(m @ Vector((-0.5 + i, 0, 4.0 + i * 0.7))), 0.34, 0.14, "GlowWarm")
    clump(b, 1.0, seed=seed, n=3, h=0.35)


def balloons(b, seed=0, colors=("CandyRed", "TrGold", "Green", "CandyWhite", "CandyRed", "Teal", "TrGold")):
    """선물에 묶인 풍선 다발."""
    gift(b, 1.7, 1.7, 1.4, seed % 6)
    rnd = random.Random(seed)
    for i, c in enumerate(colors):
        a = 2 * PI * i / (len(colors) - 1)
        r = 0 if i == len(colors) - 1 else 1.25
        z = 8.9 if r == 0 else 6.4 + (i % 2) * 1.15 + rnd.uniform(-0.2, 0.2)
        x, y = math.cos(a) * r, math.sin(a) * r
        b.sphere(c, (x, y, z), 0.88, seg=11, rings=7, scale=(1, 1, 1.18))
        b.cylinder(c, (x, y, z - 1.2), (x, y, z - 1.0), 0.17, seg=6, r2=0.05)
        b.tube("CandyWhite", [(x, y, z - 1.15), (x * 0.45, y * 0.45, z * 0.5), (0, 0, 1.7)], 0.03, seg=3)


def fan(b, kind="penguin", scarf="CandyRed", s=1.0, flag=None):
    """응원하는 작은 동물 (키 약 2.2)."""
    keep = b.m.copy()
    b.m = b.m @ S(s)
    body, belly, ear = {"penguin": ("Black2", "CandyWhite", None), "bear": ("BearBrown", "BearLight", "round"), "bunny": ("CandyWhite", "Blush", "long"),
                        "fox": ("FanFox", "CandyWhite", "point"), "cat": ("FanGrey", "CandyWhite", "point")}[kind]
    b.sphere(body, (0, 0, 0.72), 0.68, seg=9, rings=6, scale=(1, 0.9, 1.08))
    b.sphere(belly, (0, -0.2, 0.7), 0.52, seg=8, rings=5, scale=(1, 0.9, 1.05))
    b.sphere(body, (0, 0, 1.72), 0.58, seg=9, rings=6, scale=(1.08, 0.98, 0.95))
    if kind == "penguin":
        for sx in (-1, 1):
            b.sphere(belly, (sx * 0.22, -0.3, 1.74), 0.32, seg=8, rings=5, scale=(1, 0.95, 1.1))
        b.cylinder("Carrot", (0, -0.55, 1.62), (0, -0.88, 1.58), 0.14, seg=6, r2=0.02)
    else:
        b.sphere("CandyWhite" if kind != "bear" else belly, (0, -0.46, 1.58), 0.24, seg=7, rings=5, scale=(1.2, 0.8, 0.8))
        b.sphere("Black2", (0, -0.65, 1.66), 0.08, seg=5, rings=4)
    for sx in (-1, 1):
        b.sphere("Black2", (sx * 0.24, -0.56 - 0.04 * (kind == "penguin"), 1.82), 0.075, seg=5, rings=3)
        b.sphere("Carrot" if kind == "penguin" else body, (sx * 0.3, -0.35, 0.1), 0.22, seg=6, rings=4, scale=(1, 1.5, 0.6))
        b.cylinder(body, (sx * 0.55, 0, 1.05), (sx * 0.98, -0.12, 1.75), 0.2, seg=7, r2=0.13)  # 번쩍 든 팔
        if ear == "round":
            b.sphere(body, (sx * 0.42, 0, 2.2), 0.22, seg=7, rings=5, scale=(1, 0.6, 1))
        elif ear == "long":
            b.sphere(body, (sx * 0.24, 0, 2.6), 0.18, seg=7, rings=6, scale=(1, 0.6, 2.8), matrix=rot_y(sx * 0.16))
        elif ear == "point":
            b.cylinder(body, (sx * 0.36, 0, 2.05), (sx * 0.46, 0, 2.55), 0.24, seg=4, r2=0.02)
    b.lathe(scarf, [(0.42, 1.18), (0.58, 1.22), (0.58, 1.36), (0.42, 1.42)], 10)
    b.rbox(scarf, (0.28, -0.56, 0.98), (0.24, 0.12, 0.6), 0.05, seg=1)
    if flag:
        b.cylinder("WoodLight", (0.98, -0.12, 1.45), (1.12, -0.12, 3.05), 0.05, seg=5)
        b.plate(flag, [(1.1, 2.3), (1.95, 2.5), (1.12, 3.0)], 0.07, T(0, -0.12, 0), bevel=0)
    b.m = keep


FANS = ("penguin", "bear", "bunny", "fox", "cat")


def bleachers(b, seed=0):
    """두 줄 응원석과 동물 관중."""
    b.rbox("CandyRed", (0, -0.7, 0.35), (4.7, 1.4, 0.7), 0.08, seg=1)
    b.rbox("Green", (0, 0.7, 0.75), (4.7, 1.4, 1.5), 0.08, seg=1)
    for y, z in ((-1.4, 0.62), (0.0, 1.42)):
        b.rbox("TrGold", (0, y, z), (4.76, 0.1, 0.14), 0.03, seg=1)
    for x in (-1.5, 0, 1.5):
        K.star3d(b, (x, -1.42, 0.3), 0.22, 0.1, "TrGold")
    keep = b.m.copy()
    k = 0
    for y, z, xs in ((-0.65, 0.7, (-1.45, 0.05, 1.5)), (0.75, 1.5, (-1.5, 0.0, 1.45))):
        for x in xs:
            b.m = keep @ T(x, y, z) @ rot_z(((k * 7) % 5 - 2) * 0.1)
            fan(b, FANS[(k * 2 + seed + k // 5) % 5], PARTY[(k + seed) % 3], 0.82, PARTY[(k + 1) % 6] if k % 2 == 0 else None)
            k += 1
    b.m = keep
    for sx in (-1, 1):
        b.dome("Snow", (sx * 2.2, 0.3, -0.03), 0.9, 1.2, 0.5, seed=seed + sx + 2)


def trumpeter(b, h=7.0, coat="CandyRed", flag="Green"):
    """나팔 부는 호두까기 병정."""
    nutcracker(b, h, coat)
    keep = b.m.copy()
    b.m = b.m @ S(h / 8.0) @ T(0, -0.85, 5.38) @ rot_x(-0.2)
    b.cylinder("TrGold", (0, 0, 0), (0, -2.3, 0), 0.1, seg=7)
    b.lathe("TrGold", [(0.1, 2.1), (0.2, 2.6), (0.42, 2.95), (0.7, 3.15), (0.62, 3.12), (0.15, 2.7)], 14, UP())
    b.tube("TrGold", [(0, -0.6, 0), (0, -0.75, -0.42), (0, -1.6, -0.42), (0, -1.75, 0)], 0.08, seg=6)
    b.plate(flag, [(0.45, -0.45), (0.45, -1.75), (1.1, -1.35), (1.75, -1.75), (1.75, -0.45)], 0.1, rot_z(-PI / 2), bevel=0)
    for sx in (-1, 1):
        K.star3d(b, (sx * 0.06, -1.1, -0.92), 0.3, 0.1, "TrGold", facing=PI / 2)
    b.m = keep


def rosette(b, n=0, h=2.6):
    """꽃 리본 상장 팻말."""
    c = PARTY[n % 5]
    b.cylinder("CandyWhite", (0, 0, 0), (0, 0, h), 0.09, seg=6)
    for sx in (-1, 1):
        b.plate(c, [(sx * 0.05, h), (sx * 0.55, h - 1.45), (sx * 0.32, h - 1.3), (sx * 0.1, h - 1.5)][::sx], 0.1, T(0, -0.08, 0), bevel=0)
    o = []
    for i in range(24):
        a = 2 * PI * i / 24
        r = 0.86 if i % 2 else 0.7
        o.append((math.cos(a) * r, h + math.sin(a) * r))
    b.plate(c, o, 0.24, bevel=0.05, seg=1)
    b.lathe("CandyWhite", [(0.52, -0.2), (0.56, 0), (0.52, 0.2), (0, 0.2)], 14, T(0, 0, h) @ UP())
    K.star3d(b, (0, -0.2, h), 0.38, 0.14, "TrGold")
    clump(b, 0.55, seed=n, n=2, h=0.25)


def star_post(b, h=3.6, c0="CandyRed"):
    """꼭대기에 빛나는 별이 달린 줄무늬 기둥."""
    striped_post(b, h, c0)
    K.star3d(b, (0, 0, h + 0.55), 0.72, 0.34, "GlowWarm")


def medal_disc(b, r=1.9):
    b.lathe("TrGoldDark", [(r * 0.98, 0), (r, 0.08), (r * 0.96, 0.24), (r * 0.86, 0.27)], 22)
    b.lathe("CandyRed", [(r * 0.87, 0.26), (r * 0.6, 0.28), (0, 0.29)], 22)
    b.add("TrGold", [(x, z, 0.33) for x, z in star_outline(r * 0.62)] + [(0, 0, 0.4)], [(i, (i + 1) % 10, 10) for i in range(10)])
    for i in range(10):
        a = 2 * PI * i / 10
        b.sphere("GlowWarm", (math.cos(a) * r * 0.92, math.sin(a) * r * 0.92, 0.26), 0.11, seg=6, rings=3)
    b.dome("Snow", (r * 0.85, r * 0.45, -0.02), 0.65, 0.5, 0.33, seed=4)


def bunting(b, p0, p1, sag=0.9, gap=1.15, colors=("CandyRed", "RibbonGold", "Green", "CandyWhite")):
    """세모 깃발 줄."""
    p0, p1 = Vector(p0), Vector(p1)
    at = lambda t: p0.lerp(p1, t) - Vector((0, 0, sag * 4 * t * (1 - t)))
    b.tube("CandyWhite", [at(i / 10) for i in range(11)], 0.045, seg=3)
    n = max(2, int((p1 - p0).length / gap))
    face = math.atan2(p1.y - p0.y, p1.x - p0.x)
    for i in range(n):
        b.plate(colors[i % len(colors)], [(-0.42, 0), (0, -0.95), (0.42, 0)], 0.07, T(*at((i + 0.5) / n)) @ rot_z(face), bevel=0)


def wheels(b, ys, r=0.42, x=0.72, color="CandyRed"):
    for y in ys:
        b.cylinder("Steel", (-x, y, r), (x, y, r), 0.08, seg=6)
        for sx in (-1, 1):
            m = T(sx * x, y, r) @ rot_y(PI / 2)
            b.lathe("Black2", [(r, -0.11), (r, 0.11)], 16, m)
            b.lathe(color, [(r * 0.74, -0.14), (r * 0.74, 0.14)], 14, m)
            b.lathe("RibbonGold", [(r * 0.28, -0.19), (r * 0.28, 0.19)], 8, m)


def loco(b):
    """기관차. 길이 약 4.2, 높이 약 3.7."""
    b.rbox("Black2", (0, 0.05, 0.78), (1.5, 4.0, 0.3), 0.06, seg=1)
    wheels(b, (-1.25, -0.35), 0.44)
    wheels(b, (1.05,), 0.6)
    for sx in (-1, 1):
        b.rbox("RibbonGold", (sx * 0.93, -0.35, 0.5), (0.07, 2.3, 0.14), 0.03, seg=1)
    fm = T(0, 0, 1.55) @ rot_x(PI / 2)
    b.lathe("CandyRed", [(0.74, -0.55), (0.74, 1.62)], 18, fm)
    b.lathe("Black2", [(0.78, 1.6), (0.8, 1.66), (0.8, 1.86), (0.7, 1.96), (0.001, 2.0)], 18, fm)
    for y in (-0.35, 0.45, 1.2):
        b.lathe("RibbonGold", [(0.74, y - 0.07), (0.79, y - 0.05), (0.79, y + 0.05), (0.74, y + 0.07)], 18, fm)
    b.lathe("RibbonGold", [(0.34, 1.98), (0.36, 2.02), (0.36, 2.2), (0.28, 2.24)], 12, fm @ T(0, 0.12, 0))
    b.sphere("GlowWarm", (0, -2.2, 1.67), 0.26, seg=10, rings=6, scale=(1, 0.5, 1))
    b.lathe("Black2", [(0.2, 2.15), (0.22, 2.75), (0.42, 3.15), (0.46, 3.3), (0.34, 3.32)], 14, T(0, -1.2, 0))
    b.lathe("RibbonGold", [(0.42, 3.1), (0.49, 3.15), (0.49, 3.25), (0.44, 3.3)], 14, T(0, -1.2, 0))
    b.dome("Snow", (0.12, -1.2, 3.28), 0.34, 0.3, 0.16, seed=1, seg=8, rings=3)
    b.lathe("RibbonGold", [(0.32, 2.2), (0.32, 2.45), (0.2, 2.65), (0.001, 2.7)], 12, T(0, -0.3, 0))
    # 운전실
    b.rbox("Green", (0, 1.25, 1.6), (1.75, 1.5, 1.4), 0.08, seg=1)
    for sx in (-1, 1):
        for y in (0.6, 1.9):
            b.rbox("Green", (sx * 0.78, y, 2.6), (0.18, 0.18, 0.9), 0.04, seg=1)
        b.rbox("RibbonGold", (sx * 0.88, 1.25, 2.28), (0.08, 1.5, 0.1), 0.03, seg=1)
        K.star3d(b, (sx * 0.9, 1.25, 1.6), 0.36, 0.09, "RibbonGold", facing=sx * PI / 2)
    b.rbox("GlowWarm", (0, 1.25, 2.62), (1.3, 1.1, 0.6), 0.05, seg=1)
    b.rbox("CandyRed", (0, 1.25, 3.12), (2.1, 1.95, 0.22), 0.09)
    b.rbox("Snow", (0, 1.25, 3.32), (1.95, 1.8, 0.32), 0.15)
    # 앞 배장기
    for i in range(7):
        x = -0.66 + 0.22 * i
        b.cylinder("CandyRed" if i % 2 else "RibbonGold", (x * 0.8, -1.95, 0.75), (x * 1.15, -2.45 + abs(x) * 0.35, 0.12), 0.07, seg=5)
    b.rbox("CandyRed", (0, -1.95, 0.75), (1.5, 0.18, 0.28), 0.05, seg=1)
    K.wreath(b, (0, -2.02, 1.15), 0.3, 9)
    b.cylinder("Steel", (0, 2.0, 0.7), (0, 2.5, 0.7), 0.09, seg=6)


def car_base(b, L=3.4, color="CandyRed"):
    b.rbox("Black2", (0, 0, 0.72), (1.45, L, 0.26), 0.05, seg=1)
    wheels(b, (-L * 0.3, L * 0.3), 0.4, 0.72, color)
    b.cylinder("Steel", (0, L / 2, 0.7), (0, L / 2 + 0.45, 0.7), 0.09, seg=6)


def car_people(b):
    """객차: 불 켜진 창."""
    car_base(b, 3.4, "RibbonGold")
    b.rbox("CandyRed", (0, 0, 1.3), (1.75, 3.4, 0.95), 0.08, seg=1)
    b.rbox("CandyWhite", (0, 0, 1.8), (1.8, 3.45, 0.12), 0.04, seg=1)
    b.rbox("GlowWarm", (0, 0, 2.2), (1.55, 3.15, 0.75), 0.04, seg=1)
    for sx in (-1, 1):
        for y in (-1.6, -0.55, 0.55, 1.6):
            b.rbox("CandyRed", (sx * 0.79, y, 2.2), (0.18, 0.2, 0.8), 0.03, seg=1)
        for y in (-1.05, 0, 1.05):
            K.wreath(b, (sx * 0.92, y, 1.35), 0.22, 3 + int(y), facing=sx * PI / 2)
    b.rbox("Green", (0, 0, 2.68), (2.0, 3.7, 0.22), 0.09)
    b.rbox("Snow", (0, 0, 2.88), (1.85, 3.5, 0.34), 0.16)


def car_cargo(b, color="Green", load="gift", seed=0):
    car_base(b, 3.4, "CandyRed")
    b.rbox(color, (0, 0, 0.98), (1.7, 3.3, 0.24), 0.05, seg=1)
    for sx in (-1, 1):
        b.rbox(color, (sx * 0.82, 0, 1.45), (0.14, 3.3, 0.8), 0.05, seg=1)
        b.rbox(color, (0, sx * 1.6, 1.45), (1.7, 0.14, 0.8), 0.05, seg=1)
        b.rbox("RibbonGold", (sx * 0.84, 0, 1.85), (0.2, 3.4, 0.12), 0.04, seg=1)
        b.rbox("RibbonGold", (0, sx * 1.6, 1.85), (1.8, 0.2, 0.12), 0.04, seg=1)
        for y in (-0.95, 0, 0.95):
            K.star3d(b, (sx * 0.92, y, 1.42), 0.24, 0.07, "RibbonGold", facing=sx * PI / 2)
    keep = b.m.copy()
    if load == "gift":
        for i, (x, y, z, w, st) in enumerate(((-0.3, -0.95, 1.1, 1.0, 2), (0.3, -0.1, 1.1, 0.95, 4), (-0.25, 0.85, 1.1, 1.05, 5), (0.42, 1.1, 1.1, 0.7, 0), (0.42, -1.1, 1.1, 0.65, 3), (-0.1, 0.35, 2.0, 0.7, 6))):
            b.m = keep @ T(x, y, z) @ rot_z(0.3 * (i % 3 - 1))
            gift(b, w, w, w * 1.05, st)
    elif load == "candy":
        rnd = random.Random(seed)
        for i in range(34):
            b.sphere(("CandyRed", "CandyPink", "CandyMint", "CandyYellow", "CandyBlue", "CandyWhite")[i % 6],
                     (rnd.uniform(-0.55, 0.55), rnd.uniform(-1.3, 1.3), 1.55 + rnd.uniform(0, 0.45)), 0.27, seg=6, rings=4)
        for y, a in ((-0.8, 0.3), (0.7, -0.3)):
            b.m = keep @ T(0.1, y, 1.4) @ rot_z(a)
            cane(b, 1.9, 0.12, seg=8)
        b.m = keep @ T(-0.2, 0, 1.0)
        swirl(b, 0.6, 0.14, n=8, twist=3.5, matrix=T(0, 0, 1.9) @ rot_x(PI / 2), sub=2, both=True)
        b.cylinder("CandyWhite", (0, 0, 0.5), (0, 0, 1.4), 0.06, seg=6)
    else:
        b.m = keep @ T(0, -0.7, 1.05) @ S(0.62)
        bear(b, 1.0, "Teal")
        b.m = keep @ T(0, 0.85, 1.05) @ S(0.42)
        deco_tree(b, 5.0, 3)
    b.m = keep


def caboose(b):
    car_base(b, 3.2, "Green")
    b.rbox("Navy", (0, 0.1, 1.65), (1.7, 2.6, 1.6), 0.08, seg=1)
    for sx in (-1, 1):
        for y in (-0.55, 0.75):
            b.rbox("RibbonGold", (sx * 0.86, y, 1.85), (0.08, 0.78, 0.72), 0.03, seg=1)
            b.rbox("GlowWarm", (sx * 0.88, y, 1.85), (0.1, 0.58, 0.52), 0.02, seg=1)
    b.rbox("CandyRed", (0, 0.1, 2.5), (2.0, 3.2, 0.2), 0.08)
    b.rbox("Snow", (0, 0.1, 2.68), (1.85, 3.0, 0.3), 0.14)
    b.rbox("Navy", (0, 0.1, 3.0), (1.0, 1.0, 0.6), 0.06, seg=1)
    b.rbox("Snow", (0, 0.1, 3.36), (1.2, 1.2, 0.3), 0.14)
    b.sphere("BulbRed", (0, 1.72, 2.1), 0.15, seg=8, rings=6)
    K.wreath(b, (0, 1.48, 1.7), 0.42, 4, facing=PI)
    bow(b, (0, 1.65, 1.3), 0.4, facing=PI, tails=False)


TRAIN = (("loco", loco), ("people", car_people), ("gift", lambda b: car_cargo(b, "Green", "gift")),
         ("candy", lambda b: car_cargo(b, "CandyRed", "candy", 4)), ("toy", lambda b: car_cargo(b, "Navy", "toy")), ("caboose", caboose))


class RoundRect:
    """둥근 네모 길 (기차 선로). s는 길이, 반시계 방향(위에서 볼 때). Luau 쪽 계산과 같다(src/client/BoothTrain.luau)."""

    def __init__(self, hx, hy, r, cx=0.0, cy=0.0):
        self.hx, self.hy, self.r, self.cx, self.cy = hx, hy, r, cx, cy
        a, c, q = 2 * (hx - r), 2 * (hy - r), PI * r / 2
        self.segs = [a, q, c, q, a, q, c, q]
        self.length = sum(self.segs)

    def at(self, s):
        s %= self.length
        hx, hy, r = self.hx, self.hy, self.r
        starts = ((-(hx - r), -hy, 0), (hx, -(hy - r), PI / 2), (hx - r, hy, PI), (-hx, hy - r, 1.5 * PI))
        corners = ((hx - r, -(hy - r), -PI / 2), (hx - r, hy - r, 0), (-(hx - r), hy - r, PI / 2), (-(hx - r), -(hy - r), PI))
        for i, L in enumerate(self.segs):
            if s <= L or i == 7:
                break
            s -= L
        k = i // 2
        if i % 2 == 0:
            x, y, a = starts[k]
            return self.cx + x + math.cos(a) * s, self.cy + y + math.sin(a) * s
        x, y, a = corners[k]
        a += s / r
        return self.cx + x + math.cos(a) * r, self.cy + y + math.sin(a) * r


RAIL_TOP = 0.42


def track(b, path, gauge=0.72):
    n = int(path.length / 1.15)
    for i in range(n):
        s = i * path.length / n
        x, y = path.at(s)
        x1, y1 = path.at(s + 0.1)
        a = math.atan2(y1 - y, x1 - x)
        b.cbox("WoodDark" if i % 2 else "Wood", (x, y, 0.13), (0.42, 2.3, 0.22), rot_z(a))
    m = int(path.length / 0.75)
    for sd in (-1, 1):
        pts = []
        for i in range(m + 1):
            s = i * path.length / m
            x, y = path.at(s)
            x1, y1 = path.at(s + 0.05)
            a = math.atan2(y1 - y, x1 - x)
            pts.append((x - math.sin(a) * gauge * sd, y + math.cos(a) * gauge * sd))
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            L = math.hypot(x1 - x0, y1 - y0)
            b.box("Steel", (-L / 2 - 0.02, -0.08, 0.2), (L / 2 + 0.02, 0.08, RAIL_TOP), T((x0 + x1) / 2, (y0 + y1) / 2, 0) @ rot_z(math.atan2(y1 - y0, x1 - x0)))
    rnd = random.Random(4)
    for i in range(int(path.length / 3.2)):  # 선로 옆 눈
        s = i * 3.2 + rnd.uniform(-0.8, 0.8)
        x, y = path.at(s)
        x1, y1 = path.at(s + 0.05)
        a = math.atan2(y1 - y, x1 - x) + PI / 2
        sd = rnd.choice((-1, 1))
        b.dome("Snow", (x + math.cos(a) * 1.35 * sd, y + math.sin(a) * 1.35 * sd, -0.03), rnd.uniform(0.6, 0.95), rnd.uniform(0.5, 0.7), rnd.uniform(0.2, 0.34), seed=i)
