"""트리 장난 아이템 4종(마법 성냥·중력봉·휴지 폭탄·양동이), 트리에 감기는 휴지, 거치대 4종을 만든다.

사용법: python tools/blender/make_prank_items.py -- assets/models/map [--render <폴더>] [--only PrankWand,...]
- 단위 스터드, 바닥 가운데가 원점, 앞이 -Y, 위가 +Z. 손에 드는 아이템은 **쥐는 곳이 원점**이다 (Tool.Grip이 그대로 맞는다).
- 메시 이름 <모델>_<묶음>_<색>. 게임에서 따로 움직이는 것만 묶음을 나눈다(중력봉 고리 Ring, 양동이 물 Water, 휴지 조각 S01~·늘어진 끝 T01~).
- 휴지 감김(PrankWrap)은 assets/models/ChristmasTree.fbx 겉면에 광선을 쏘아 나뭇가지 끝에 걸치게 만든다.
- 표: PrankItems.json (메시 크기, 색, 재질, 충돌 상자, 불빛, 버튼 자리). 맵에 넣기 tools/deploy/place_pranks.luau
"""
import json
import math
import os
import random
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import booth_kit as K  # noqa: E402
import yard_kit as Y  # noqa: E402
from booth_kit import COLORS, MATERIAL, TRANSPARENCY, S, T, rot_x, rot_y, rot_z, star_outline  # noqa: E402
from yard_kit import YB, bow, clump, flake, gift  # noqa: E402

PI = math.pi
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
OUT = os.path.abspath(argv[0]) if argv else os.path.join(K.ROOT, "assets", "models", "map")
RENDER = argv[argv.index("--render") + 1] if "--render" in argv else None
ONLY = argv[argv.index("--only") + 1].split(",") if "--only" in argv else None

COLORS.update({
    "Burgundy": (146, 26, 38), "BurgundyDark": (98, 18, 28), "Ivory": (250, 236, 210), "PrGold": (228, 172, 62),
    "MatchHead": (206, 32, 40), "MatchWood": (232, 192, 136), "PrRibbon": (190, 26, 38), "CaneRed": (188, 28, 40),
    "Orb": (150, 156, 255), "StarGold": (255, 208, 84), "Tissue": (250, 245, 234), "TissueShade": (214, 206, 196),
    "TissueFlake": (228, 231, 240), "LiqPurple": (150, 84, 214), "LiqPink": (232, 110, 180), "LiqBlue": (84, 158, 226), "CrystalPale": (206, 196, 250), "TissueCore": (150, 100, 60), "TissueCoreDark": (92, 58, 34),
    "Stave": (142, 88, 50), "StaveLight": (170, 110, 64), "StaveDark": (84, 50, 30), "Band": (74, 76, 86),
    "Water": (118, 190, 232), "WaterLight": (206, 236, 250), "SignBlue": (96, 176, 232),
})
MATERIAL.update({
    "PrGold": "Metal", "MatchWood": "Wood", "PrRibbon": "Fabric", "Orb": "Glass", "Tissue": "Fabric", "TissueShade": "Fabric",
    "Stave": "Wood", "StaveLight": "Wood", "StaveDark": "Wood", "Band": "Metal", "Water": "Glass",
})
TRANSPARENCY.update({"Orb": 0.5, "Water": 0.2})


CALM = {"PotionPurple": "LiqPurple", "PotionPink": "LiqPink", "PotionBlue": "LiqBlue", "CrystalLight": "CrystalPale"}  # 빛나지 않는 색으로


class PB(YB):
    """묶음(group)을 나눠 담는 YB. 묶음 이름이 메시 이름에 들어간다."""

    def __init__(self, name):
        super().__init__(name)
        self.group = "Body"
        self.keyed = {}
        self.solids, self.lights, self.spot = [], [], None

    def bm(self, color):
        color = CALM.get(color, color)
        key = (self.group, color)
        if key not in self.keyed:
            self.keyed[key] = bmesh.new()
        return self.keyed[key]

    def at(self, m):
        return _At(self, m)

    def finish(self):
        objs = []
        for (group, color), bm in sorted(self.keyed.items()):
            keep, self.bms, base = self.name, {color: bm}, self.name
            self.name = f"{base}_{group}"
            objs += super().finish()
            self.name = keep
        return objs


class _At:
    def __init__(self, b, m):
        self.b, self.m = b, m

    def __enter__(self):
        self.keep = self.b.m
        self.b.m = self.keep @ self.m

    def __exit__(self, *_):
        self.b.m = self.keep


# ================================================================ 부품
def tree_shape(w, h):
    """세 단 크리스마스트리 외곽선 (xz, 아래가 0)."""
    t = [(-0.09, 0), (0.09, 0), (0.09, 0.13), (0.5, 0.13), (0.3, 0.4), (0.41, 0.4), (0.21, 0.66), (0.3, 0.66), (0, 1.0),
         (-0.3, 0.66), (-0.21, 0.66), (-0.41, 0.4), (-0.3, 0.4), (-0.5, 0.13), (-0.09, 0.13)]
    return [(x * w, z * h) for x, z in t]


def frame_rect(b, color, w, h, t, d, y):
    """앞면(y)의 네모 테두리: w x h, 굵기 t, 두께 d."""
    for sz in (-1, 1):
        b.rbox(color, (0, y, sz * (h - t) / 2), (w, d, t), t * 0.3, seg=1)
    for sx in (-1, 1):
        b.rbox(color, (sx * (w - t) / 2, y, 0), (t * 0.96, d * 0.92, h - t * 1.3), t * 0.25, seg=1)


def match(b, length=1.0, r=0.055, seg=6):
    """성냥 한 개. 아래 끝이 원점, 위가 머리."""
    b.rbox("MatchWood", (0, 0, length / 2), (r * 1.7, r * 1.7, length), r * 0.25, seg=1)
    b.sphere("MatchHead", (0, 0, length + r * 0.6), r * 1.75, seg=seg + 2, rings=6, scale=(1, 1, 1.35))


def matchbox(b, w=0.95, h=1.3, d=0.46, out=0.4, matches=5):
    """성냥갑: 가운데가 원점, 위로 속서랍이 out만큼 나와 있다."""
    b.rbox("Burgundy", (0, 0, 0), (w, d, h), 0.05, seg=2)
    for sy in (-1, 1):
        frame_rect(b, "PrGold", w + 0.05, h + 0.05, 0.1, 0.07, sy * d / 2)
        for sx in (-1, 1):
            for sz in (-1, 1):
                b.sphere("PrGold", (sx * (w / 2 - 0.15), sy * (d / 2 + 0.015), sz * (h / 2 - 0.15)), 0.035, seg=6, rings=4)
        with b.at(T(0, sy * (d / 2 + 0.012), -0.33 * h) @ (rot_z(PI) if sy > 0 else Matrix.Identity(4))):
            b.plate("Ivory", tree_shape(w * 0.58, h * 0.62), 0.05, bevel=0.012, seg=1)
            K.star3d(b, (0, -0.02, h * 0.64), 0.085, 0.05, "PrGold")
    for sx in (-1, 1):
        for sz in (-1, 1):
            b.rbox("PrGold", (sx * w / 2, 0, sz * h / 2), (0.075, d - 0.02, 0.075), 0.022, seg=1)
        b.rbox("BurgundyDark", (sx * (w / 2 + 0.005), 0, 0), (0.02, d * 0.55, h * 0.74), 0.005, seg=1)
    if out > 0:  # 속서랍: 바닥판 + 옆벽 + 성냥
        iw, idp, z0, z1 = w - 0.12, d - 0.12, h / 2 - 0.1, h / 2 + out
        zc, zh = (z0 + z1) / 2, z1 - z0
        b.rbox("Ivory", (0, idp / 2 - 0.02, zc + 0.05), (iw, 0.04, zh + 0.1), 0.012, seg=1)
        b.rbox("Ivory", (0, -idp / 2 + 0.02, zc - 0.07), (iw, 0.04, zh - 0.14), 0.012, seg=1)
        for sx in (-1, 1):
            b.rbox("Ivory", (sx * (iw / 2 - 0.021), 0, zc - 0.005), (0.038, idp - 0.05, zh - 0.012), 0.008, seg=1)
        b.box("BurgundyDark", (-iw / 2 + 0.03, -idp / 2 + 0.03, z0), (iw / 2 - 0.03, idp / 2 - 0.03, z0 + 0.12))
        for i in range(matches):
            x = (i - (matches - 1) / 2) * (iw - 0.2) / max(1, matches - 1)
            with b.at(T(x, 0.02 * (-1) ** i, z0 - 0.02) @ rot_y(0.03 * (i % 3 - 1))):
                match(b, 0.27 + out * 0.45 + 0.03 * (i % 2), 0.052)


def helix_rod(b, z0, z1, r, bands=4, turns=1.6, sub=3, colors=("CaneRed", "Ivory")):
    """사탕 지팡이 줄무늬 봉 (줄 경계가 나선을 따라 매끈하다)."""
    rows = 14
    n = bands * sub
    for band in range(bands):
        verts, faces = [], []
        for i in range(rows + 1):
            t = i / rows
            for j in range(sub + 1):
                a = 2 * PI * ((band * sub + j) / n + turns * t)
                verts.append((math.cos(a) * r, math.sin(a) * r, z0 + (z1 - z0) * t))
        for i in range(rows):
            for j in range(sub):
                k = i * (sub + 1) + j
                faces.append((k, k + 1, k + sub + 2, k + sub + 1))
        b.add(colors[band % 2], verts, faces)


def loop_lathe(b, color, prof, seg=16, matrix=None):
    """닫힌 옆모습을 z축으로 돌린 고리 (가운데가 뚫린다. YB.lathe는 위아래를 막는다)."""
    m = matrix if matrix is not None else Matrix.Identity(4)
    n = len(prof)
    verts = [m @ Vector((math.cos(2 * PI * j / seg) * r, math.sin(2 * PI * j / seg) * r, z)) for r, z in prof for j in range(seg)]
    faces = [(i * seg + j, i * seg + (j + 1) % seg, (i + 1) % n * seg + (j + 1) % seg, (i + 1) % n * seg + j) for i in range(n) for j in range(seg)]
    b.add(color, verts, faces)


def torus(b, color, R, r, m, seg=28, rs=6, flat=1.0):
    verts, faces = [], []
    for i in range(seg):
        a = 2 * PI * i / seg
        for j in range(rs):
            q = 2 * PI * j / rs
            rr = R + math.cos(q) * r
            verts.append(m @ Vector((math.cos(a) * rr, math.sin(a) * rr, math.sin(q) * r * flat)))
    for i in range(seg):
        for j in range(rs):
            i2, j2 = (i + 1) % seg, (j + 1) % rs
            faces.append((i * rs + j, i2 * rs + j, i2 * rs + j2, i * rs + j2))
    b.add(color, verts, faces)


def wand(b, grip=0.75, split=True):
    """중력봉. 원점은 쥐는 곳(아래 끝에서 grip 위). 위 끝까지 약 3.6."""
    z = -grip
    b.lathe("PrGold", [(0.02, z - 0.12), (0.15, z - 0.05), (0.21, z + 0.08), (0.17, z + 0.22), (0.1, z + 0.29), (0.17, z + 0.33), (0.17, z + 0.4),
                       (0.11, z + 0.43)], 10)
    helix_rod(b, z + 0.4, z + 1.95, 0.105)
    b.lathe("PrGold", [(0.11, z + 1.9), (0.17, z + 1.93), (0.17, z + 2.0), (0.12, z + 2.05), (0.15, z + 2.14), (0.3, z + 2.24), (0.33, z + 2.32), (0.24, z + 2.35)], 12)
    bow(b, (0, -0.1, z + 1.83), 0.38, "PrRibbon")
    b.rbox("PrGold", (0, -0.24, z + 1.83), (0.15, 0.12, 0.17), 0.04, seg=1)
    c = z + 2.78
    keep = b.group
    b.sphere("Orb", (0, 0, c), 0.52, seg=16, rings=11)
    for i in range(2):
        with b.at(T(0, 0, c) @ rot_z(PI / 2 * i)):
            K.star3d(b, (0, 0, 0), 0.34, 0.16, "StarGold")
    b.lathe("PrGold", [(0.2, c + 0.47), (0.21, c + 0.52), (0.08, c + 0.58), (0.05, c + 0.7), (0.02, c + 0.72)], 10)
    for sx in (-1, 1):  # 꼭대기 초승달 장식
        b.tube("PrGold", [(0, 0, c + 0.66), (sx * 0.12, 0, c + 0.63), (sx * 0.2, 0, c + 0.68), (sx * 0.23, 0, c + 0.79)], 0.032, seg=5)
    K.star3d(b, (0, 0, c + 0.88), 0.17, 0.07, "StarGold")
    if split:
        b.group = "Ring"
    m = T(0, 0, c) @ rot_y(math.radians(17)) @ rot_x(math.radians(10))
    torus(b, "PrGold", 0.82, 0.055, m, flat=1.5)
    for i in range(4):
        a = PI / 4 + PI / 2 * i
        b.sphere("StarGold", tuple(m @ Vector((math.cos(a) * 0.82, math.sin(a) * 0.82, 0))), 0.085, seg=6, rings=4)
    b.group = keep


def paper_strip(b, pts, ups, w, th=0.02, tear_end=True, tear_start=False, perf=1.5, normals=None, flakes=0, seed=0, color="Tissue"):
    """얇은 종이 띠. pts = 가운데 선, ups = 폭 방향(단위 벡터). 앞뒤 두 면을 만든다. 끝은 톱니로 찢긴 모양, perf마다 점선 자국."""
    rnd = random.Random(seed)
    pts = [Vector(p) for p in pts]
    n = len(pts)
    ups = [Vector(u).normalized() for u in ups]
    tang = [(pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized() for i in range(n)]
    nor = [tang[i].cross(ups[i]).normalized() for i in range(n)]
    if normals is not None:
        nor = [q if q.dot(Vector(normals[i])) >= 0 else -q for i, q in enumerate(nor)]
    cols = [-0.5, -0.17, 0.17, 0.5]
    for side in (1, -1):
        verts, faces = [], []
        for i in range(n):
            for c in cols:
                verts.append(pts[i] + ups[i] * (c * w) + nor[i] * (th * side))
        m = len(cols)
        for i in range(n - 1):
            for j in range(m - 1):
                f = (i * m + j, i * m + j + 1, (i + 1) * m + j + 1, (i + 1) * m + j)
                faces.append(f if side > 0 else f[::-1])
        for end, on in ((n - 1, tear_end), (0, tear_start)):  # 찢긴 톱니
            if on:
                sg = 1 if end else -1
                teeth = 7
                for k in range(teeth):
                    a, c2 = -0.5 + k / teeth, -0.5 + (k + 1) / teeth
                    tip = (a + c2) / 2 + rnd.uniform(-0.03, 0.03)
                    base = len(verts)
                    for q, ln in ((a, 0), (c2, 0), (tip, w * rnd.uniform(0.07, 0.15))):
                        verts.append(pts[end] + ups[end] * (q * w) + tang[end] * (sg * ln) + nor[end] * (th * side))
                    faces.append((base, base + 1, base + 2) if side * sg > 0 else (base, base + 2, base + 1))
        b.add_raw(color, verts, faces)
    # 점선 자국
    acc = rnd.uniform(0.3, 1.0) * perf
    for i in range(n - 1):
        ln = (pts[i + 1] - pts[i]).length
        acc += ln
        if acc >= perf:
            acc -= perf
            p, u, t = pts[i], ups[i], tang[i]
            for side in (1, -1):
                off = nor[i] * ((th + 0.012) * side)
                for k in range(6):
                    a = -0.46 + 0.92 * k / 6
                    q = [p + u * (a * w) + off - t * 0.018, p + u * ((a + 0.1) * w) + off - t * 0.018,
                         p + u * ((a + 0.1) * w) + off + t * 0.018, p + u * (a * w) + off + t * 0.018]
                    b.add_raw("TissueShade", q, [(0, 1, 2, 3) if side < 0 else (3, 2, 1, 0)])


def _add_raw(self, color, verts, faces):
    """면 방향을 그대로 지키는 add (얇은 두 면 종이는 법선을 다시 계산하면 뒤집힌다)."""
    self.raw = getattr(self, "raw", {})
    vs, fs = self.raw.setdefault((self.group, color), ([], []))
    base = len(vs)
    vs += [self.m @ Vector(v) for v in verts]
    fs += [tuple(base + i for i in f) for f in faces]


PB.add_raw = _add_raw


def roll(b, r=0.62, h=1.05, flakes=5, seed=0, axis_up=True):
    """두루마리 휴지: 가운데가 원점, 축이 z. 겹겹이 감긴 옆면 결, 갈색 심지 구멍."""
    ri = r * 0.33
    loop_lathe(b, "Tissue", [(ri + 0.03, -h / 2 + 0.03), (r * 0.93, -h / 2), (r, -h / 2 + 0.05), (r, h / 2 - 0.05), (r * 0.93, h / 2), (ri + 0.03, h / 2 - 0.03)], 20)
    loop_lathe(b, "TissueCore", [(ri, -h / 2 - 0.012), (ri + 0.055, -h / 2 - 0.012), (ri + 0.055, h / 2 + 0.012), (ri, h / 2 + 0.012)], 14)
    for sz in (-1, 1):  # 심지 안쪽 그늘
        c = [(math.cos(2 * PI * j / 14) * ri * 0.96, math.sin(2 * PI * j / 14) * ri * 0.96, sz * h * 0.32) for j in range(14)]
        b.add_raw("TissueCoreDark", c, [tuple(range(14)) if sz > 0 else tuple(range(13, -1, -1))])
    q = [(math.cos(2 * PI * j / 14) * ri * 0.96, math.sin(2 * PI * j / 14) * ri * 0.96, z) for z in (-h / 2, h / 2) for j in range(14)]
    b.add_raw("TissueCoreDark", q, [(j, 14 + j, 14 + (j + 1) % 14, (j + 1) % 14) for j in range(14)])
    for sz in (-1, 1):  # 감긴 결
        for k in (0.55, 0.76):
            torus(b, "TissueShade", r * k, 0.012, T(0, 0, sz * (h / 2 - 0.022 + 0.012 * k)), seg=20, rs=3)
    rnd = random.Random(seed)
    for i in range(flakes):
        a = 2 * PI * (i + 0.2) / flakes
        with b.at(rot_z(a) @ T(0, -r - 0.004, rnd.uniform(-0.2, 0.2) * h)):
            mini_flake(b, 0.17 + 0.05 * (i % 2), rnd.uniform(0, 1))


def mini_flake(b, r, rot=0.0):
    """옅은 눈꽃 무늬 (삼각형 적게)."""
    for k in range(3):
        rm = rot_y(rot + PI * k / 3)
        b.box("TissueFlake", (-r, -0.01, -r * 0.07), (r, 0.01, r * 0.07), rm)
        for sg in (-1, 1):
            for t in (0.9, -0.9):
                b.box("TissueFlake", (0, -0.01, -r * 0.055), (r * 0.36, 0.01, r * 0.055), rm @ T(sg * r * 0.58, 0, 0) @ rot_y(t if sg > 0 else PI - t))


def tissue_bomb(b):
    """손에 드는 휴지: 가운데가 원점. 끝자락이 풀려 늘어지고 앞에 큰 리본."""
    roll(b, 0.66, 1.1, 5, 3)
    pts, ups = [], []
    for i in range(16):  # 겉에서 풀려 나오는 자락
        t = i / 15
        pts.append((0.66 * math.cos(-0.5) + 0.02 + 1.25 * t, -0.32 + 0.34 * t + 0.1 * math.sin(t * 6), 0.02 - 0.62 * t * t + 0.07 * math.sin(t * 7)))
        ups.append((0.45 * t, 0.0, 1))
    paper_strip(b, pts, ups, 1.02, perf=0.62, seed=5)
    with b.at(rot_z(-0.35)):
        torus(b, "PrRibbon", 0.675, 0.05, T(0, 0, 0.05), seg=20, rs=4, flat=1.8)
        bow(b, (0, -0.78, 0.08), 0.56, "PrRibbon")


def bucket(b, water=False, snow=True, grip=True, up=True):
    """양동이. grip이면 쥐는 나무 손잡이 가운데가 원점(통은 아래로 늘어진다), 아니면 바닥이 원점."""
    H, r0, r1, n = 1.45, 0.66, 0.92, 14
    arc = 1.02
    with b.at(T(0, 0, -(H - 0.16 + arc)) if grip else Matrix.Identity(4)):
        for i in range(n):  # 판자
            a0, a1 = 2 * PI * (i + 0.035) / n, 2 * PI * (i + 0.965) / n
            top = H + 0.02 * ((i * 5) % 3 - 1)
            ring = []
            for z, r in ((0, r0), (top, r1)):
                for rr in (r, r - 0.11):
                    for a in (a0, a1):
                        ring.append((math.cos(a) * rr, math.sin(a) * rr, z))
            b.add(("Stave", "StaveLight", "Stave")[i % 3], ring, [(0, 1, 5, 4), (3, 2, 6, 7), (4, 5, 7, 6), (1, 0, 2, 3), (0, 4, 6, 2), (5, 1, 3, 7)])
        b.lathe("StaveDark", [(0.01, 0.1), (r0 - 0.04, 0.1), (r0 - 0.03, 0.02), (0.01, 0.02)], 14)
        loop_lathe(b, "StaveDark", [(r0 - 0.09, 0.08), (r1 - 0.14, H - 0.06), (r1 - 0.1, H - 0.06), (r0 - 0.05, 0.08)], 14)
        for z in (0.26, 1.02):  # 쇠 띠와 못
            r = r0 + (r1 - r0) * z / H
            dr = (r1 - r0) / H * 0.17
            loop_lathe(b, "Band", [(r - 0.02, z), (r + 0.045, z), (r + 0.045 + dr, z + 0.17), (r - 0.02 + dr, z + 0.17)], 20)
            for i in range(6):
                a = 2 * PI * i / 6 + 0.26
                b.sphere("PrGold" if z > 1 else "Band", (math.cos(a) * (r + 0.07), math.sin(a) * (r + 0.07), z + 0.085), 0.045, seg=6, rings=4)
        for sx in (-1, 1):  # 손잡이 귀
            b.rbox("Band", (sx * (r1 + 0.02), 0, H - 0.16), (0.09, 0.26, 0.34), 0.03, seg=1)
            b.cylinder("Band", (sx * (r1 - 0.02), 0, H - 0.16), (sx * (r1 + 0.16), 0, H - 0.16), 0.075, seg=8)
        R = r1 + 0.1
        m = T(0, 0, H - 0.16) @ (Matrix.Identity(4) if up else rot_x(math.radians(74)))
        with b.at(m):
            b.tube("Band", [(math.cos(t) * R, 0, math.sin(t) * arc) for t in [PI * i / 16 for i in range(17)]], 0.045, seg=6)
            b.lathe("StaveLight", [(0.05, -0.34), (0.1, -0.3), (0.115, 0), (0.1, 0.3), (0.05, 0.34)], 9, T(0, 0, arc) @ rot_y(PI / 2))
        if snow:  # 테두리 눈
            rnd = random.Random(4)
            for i in range(7):
                a = 2 * PI * i / 7 + rnd.uniform(-0.25, 0.25)
                with b.at(rot_z(a) @ T(r1 - 0.06, 0, H + 0.01)):
                    b.sphere("Snow", (0, 0, 0), 0.13, seg=8, rings=5, scale=(1.0, rnd.uniform(1.3, 2.6), 0.62))
        if water:
            keep, b.group = b.group, "Water"
            rw = r0 + (r1 - r0) * 0.84 - 0.1
            b.lathe("Water", [(rw - 0.09, H * 0.84 - 0.34), (rw, H * 0.84 - 0.02), (rw - 0.03, H * 0.84), (0.01, H * 0.84)], 18)
            for k, (x, y, rr) in enumerate(((0.12, -0.1, 0.4), (-0.24, 0.22, 0.2))):
                torus(b, "WaterLight", rr, 0.016, T(x, y, H * 0.84 + 0.004), seg=18, rs=3, flat=0.5)
            b.group = keep


def lantern(b, s=1.0):
    """작은 쇠 등. 바닥 가운데가 원점."""
    with b.at(S(s)):
        b.rbox("StaveDark", (0, 0, 0.07), (0.74, 0.74, 0.14), 0.04, seg=1)
        b.rbox("GlowWarm", (0, 0, 0.5), (0.4, 0.4, 0.6), 0.06, seg=1)
        for sx in (-1, 1):
            for sy in (-1, 1):
                b.rbox("Iron", (sx * 0.27, sy * 0.27, 0.51), (0.07, 0.07, 0.78), 0.015, seg=1)
        b.rbox("Iron", (0, 0, 0.92), (0.74, 0.74, 0.08), 0.03, seg=1)
        b.cylinder("Iron", (0, 0, 0.94), (0, 0, 1.2), 0.42, seg=4, r2=0.14)
        torus(b, "Iron", 0.12, 0.028, T(0, 0, 1.3) @ rot_x(PI / 2), seg=12, rs=4)
        b.sphere("Snow", (0, 0, 1.08), 0.34, seg=8, rings=5, scale=(1, 1, 0.42))


def plank_box(b, w, d, z0, z1, color="Wood", dark="WoodDark", th=0.12, rows=3):
    """판자를 가로로 쌓은 상자 벽 넷."""
    h = (z1 - z0) / rows
    for i in range(rows):
        z = z0 + h * (i + 0.5)
        for sy in (-1, 1):
            b.rbox(color, (0, sy * (d / 2 - th / 2), z), (w, th, h * 0.93), 0.03, seg=1)
        for sx in (-1, 1):
            b.rbox(color, (sx * (w / 2 - th / 2), 0, z), (th, d - th * 1.2, h * 0.93), 0.03, seg=1)
    b.box(dark, (-w / 2 + th, -d / 2 + th, z0), (w / 2 - th, d / 2 - th, z0 + 0.1))


# ================================================================ 거치대
def stand_match(b):
    """룰렛 부스 옆 성냥 보물상자."""
    W, D, H = 2.9, 1.75, 1.15
    with b.at(T(0.25, 0.25, 0)):
        plank_box(b, W, D, 0.12, H, "Burgundy", "BurgundyDark", 0.13, 3)
        for sy in (-1, 1):
            for z in (0.16, H - 0.02):
                b.rbox("PrGold", (0, sy * (D / 2 - 0.02), z), (W + 0.12, 0.16, 0.16), 0.04, seg=1)
            for x in (-0.72, 0.72):
                b.rbox("PrGold", (x, sy * (D / 2), H / 2 + 0.05), (0.17, 0.06, H - 0.1), 0.02, seg=1)
                for z in (0.42, 0.8):
                    b.sphere("StarGold", (x, sy * (D / 2 + 0.035), z), 0.045, seg=6, rings=4)
        for sx in (-1, 1):
            for z in (0.16, H - 0.02):
                b.rbox("PrGold", (sx * (W / 2 - 0.02), 0, z), (0.16, D + 0.1, 0.16), 0.04, seg=1)
            for sy in (-1, 1):  # 모서리쇠와 발
                b.rbox("PrGold", (sx * (W / 2), sy * (D / 2), H / 2 + 0.05), (0.2, 0.2, H), 0.05, seg=1)
                b.sphere("PrGold", (sx * (W / 2 - 0.02), sy * (D / 2 - 0.02), 0.06), 0.16, seg=8, rings=5, scale=(1, 1, 0.7))
            torus(b, "PrGold", 0.2, 0.04, T(sx * (W / 2 + 0.1), 0, 0.62) @ rot_y(PI / 2), seg=14, rs=5)
        b.plate("PrGold", K.banner_outline(0.5, 0.3, 0.42, 0.14), 0.08, T(0, -D / 2 - 0.06, H - 0.24), bevel=0.025, seg=1)
        torus(b, "StarGold", 0.12, 0.035, T(0, -D / 2 - 0.13, H - 0.36) @ rot_x(PI / 2), seg=14, rs=5)
        # 뒤로 젖힌 둥근 뚜껑: 경첩(뒤 위 모서리)에서 돌린다
        with b.at(T(0, D / 2 - 0.02, H + 0.05) @ rot_x(math.radians(-104)) @ T(0, -D / 2, 0)):
            seg = 7
            for i in range(seg):
                a0, a1 = PI * i / seg, PI * (i + 1) / seg
                p = lambda a, k: (math.cos(a) * D / 2 * k, 0.06 + math.sin(a) * 0.7 * k)  # noqa: E731
                o = [p(a0, 1), p(a1, 1), p(a1, 0.88), p(a0, 0.88)]
                vs = [(x, y, z) for x in (-W / 2, W / 2) for y, z in o]
                b.add("Burgundy", vs, [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)])
            for x in (-W / 2, -0.72, 0.72, W / 2):
                b.tube("PrGold", [(x, math.cos(PI * i / 10) * (D / 2 + 0.02), 0.06 + math.sin(PI * i / 10) * 0.73) for i in range(11)], 0.075, seg=5)
            for x in (-W / 2 + 0.03, W / 2 - 0.03):
                pts = [(math.cos(PI * i / 10) * D / 2 * 0.95, 0.06 + math.sin(PI * i / 10) * 0.66) for i in range(11)]
                b.prism("BurgundyDark", pts, -0.03, 0.03, T(x, 0, 0) @ rot_z(PI / 2))
            for sy in (-1, 1):
                b.rbox("PrGold", (0, sy * (D / 2 - 0.02), 0.03), (W + 0.12, 0.14, 0.14), 0.04, seg=1)
        for i, (x, y, tilt, yaw) in enumerate(((-0.95, -0.3, -0.22, 0.1), (-0.02, -0.38, -0.3, -0.06), (0.92, -0.3, -0.2, -0.14),
                                               (-0.55, 0.3, -0.12, -0.1), (0.45, 0.32, -0.1, 0.1))):
            with b.at(T(x, y, 1.02 + 0.2 * (i > 2)) @ rot_z(yaw) @ rot_x(tilt)):
                matchbox(b, 0.84, 1.12, 0.38, 0.24 if i in (1, 3) else 0, 4)
    with b.at(T(-1.95, -0.55, 0) @ rot_z(0.25)):
        gift(b, 0.95, 0.95, 0.85, 1, snow=True)
    with b.at(T(-1.75, 0.6, 0) @ rot_z(-0.2)):
        gift(b, 0.8, 0.8, 1.25, 0, snow=True)
    with b.at(T(2.1, -0.75, 0) @ rot_z(0.3)):
        lantern(b, 0.95)
    with b.at(T(2.2, 0.75, 0) @ rot_z(-0.5)):
        Y.cane(b, 2.6, 0.17, bow_z=1.25, bow_s=0.27, seg=8)
    snow_bits(b, ((-1.2, -0.95, 0.34), (1.5, -1.05, 0.3), (2.2, 0.7, 0.42), (-2.3, 0.2, 0.32), (0.3, 1.25, 0.45)), 11)
    b.solids += [(0.25, 0.45, 0, 3.2, 2.3, 2.6), (-1.9, 0.05, 0, 1.1, 2.1, 1.2), (2.12, 0, 0, 0.8, 2.2, 1.6)]
    b.lights.append((2.1, -0.75, 0.55, 8, 0.8, (255, 206, 130)))
    b.spot = (0.25, -1.0, 1.9)


def snow_bits(b, spots, seed):
    for i, (x, y, r) in enumerate(spots):
        b.dome("Snow" if i % 2 else "Snow2", (x, y, -0.03), r, r * 0.85, r * 0.6, seed=seed + i, seg=9)


def stand_wand(b):
    """물약 부스 옆 지팡이 진열대: 두 단 받침에 중력봉 셋."""
    for sx in (-1, 1):  # 옆 다리판
        b.plate("Wood", [(-0.62, 0), (0.62, 0), (0.62, 0.2), (0.42, 0.34), (0.38, 1.2), (0.5, 1.3), (-0.5, 1.3), (-0.38, 1.2), (-0.42, 0.34), (-0.62, 0.2)],
                0.2, T(sx * 1.4, 0, 0) @ rot_z(PI / 2), bevel=0.04, seg=1)
        with b.at(T(sx * 1.52, 0, 0.78) @ rot_z(sx * PI / 2)):
            K.star3d(b, (0, 0, 0), 0.22, 0.07, "StarGold")
    b.rbox("WoodLight", (0, 0, 1.38), (3.2, 1.25, 0.16), 0.05)
    b.rbox("WoodLight", (0, 0, 0.42), (2.75, 1.05, 0.14), 0.04)
    b.rbox("WoodDark", (0, -0.6, 1.24), (2.7, 0.1, 0.18), 0.03, seg=1)
    # 보라 천: 윗판 가운데를 앞으로 덮고 늘어진다
    b.rbox("PurpleCloth", (0, 0, 1.475), (1.9, 1.28, 0.05), 0.02, seg=1)
    b.plate("PurpleCloth", [(-0.95, 0), (-0.95, -0.42), (-0.5, -0.6), (0, -0.8), (0.5, -0.6), (0.95, -0.42), (0.95, 0)], 0.05, T(0, -0.655, 1.5), bevel=0.012, seg=1)
    K.star3d(b, (0, -0.69, 1.13), 0.2, 0.05, "StarGold")
    for i, (x, s, g) in enumerate(((-0.98, 0.86, 0), (0, 1.0, 1), (0.98, 0.72, 2))):
        for z in (1.5, 0.5):
            loop_lathe(b, "PrGold", [(0.13, z - 0.02), (0.25, z - 0.02), (0.22, z + 0.07), (0.13, z + 0.07)], 12, T(x, 0.02, 0))
        with b.at(T(x, 0.02, 0.62 + 0.75 * s) @ rot_z((-0.25, 0, 0.3)[i]) @ S(s)):
            wand(b, split=False)
    with b.at(T(-1.62, 0.42, 0) @ rot_z(0.5)):
        Y.crystals(b, 0.3, seed=5, main="CrystalPurple", accent="Crystal")
    with b.at(T(0.62, -0.3, 0.49)):
        Y.big_potion(b, 0.26, "PotionPurple", 0)
    with b.at(T(-0.55, -0.32, 0.49)):
        Y.big_potion(b, 0.24, "PotionBlue", 1)
    with b.at(T(1.52, -0.42, 0)):
        Y.big_potion(b, 0.36, "PotionPink", 0)
    with b.at(T(1.25, 0.5, 0) @ rot_z(0.3)):
        for i, c in enumerate(("PurpleCloth", "Burgundy", "GreenDark")):
            b.rbox(c, (0.03 * i, 0, 0.12 + 0.2 * i), (0.78 - 0.06 * i, 0.6, 0.18), 0.04, seg=1)
            b.rbox("Ivory", (0.03 * i + 0.03, -0.02, 0.12 + 0.2 * i), (0.76 - 0.06 * i, 0.58, 0.12), 0.01, seg=1)
    snow_bits(b, ((-1.75, -0.45, 0.32), (1.1, -0.85, 0.24), (-0.8, -0.85, 0.26), (0.2, 0.75, 0.3)), 31)
    b.dome("Snow", (-1.35, 0.35, 1.45), 0.26, 0.3, 0.13, seed=3, seg=9)
    b.dome("Snow", (1.42, 0.3, 1.45), 0.2, 0.3, 0.12, seed=4, seg=9)
    b.solids += [(0, 0, 0, 3.3, 1.35, 1.5), (0, 0, 0, 2.6, 0.5, 4.2)]
    b.spot = (0, -0.75, 2.2)


def wheel(b, r=0.62, th=0.14):
    """바큇살 여덟 개 나무 바퀴 (축이 y)."""
    m = rot_x(PI / 2)
    loop_lathe(b, "WoodDark", [(r - 0.13, -th / 2), (r, -th / 2), (r, th / 2), (r - 0.13, th / 2)], 18, m)
    loop_lathe(b, "Band", [(r - 0.005, -th * 0.42), (r + 0.03, -th * 0.42), (r + 0.03, th * 0.42), (r - 0.005, th * 0.42)], 18, m)
    for i in range(8):
        with b.at(rot_y(2 * PI * i / 8)):
            b.rbox("WoodLight", (0, 0, r * 0.47), (0.09, 0.08, r * 0.86), 0.02, seg=1)
    b.lathe("PrGold", [(0.02, -th * 0.95), (0.12, -th * 0.8), (0.15, 0), (0.12, th * 0.8), (0.02, th * 0.95)], 10, m)


def stand_tissue(b):
    """업그레이드 부스 옆 휴지 수레 (긴 쪽이 x, 자락은 앞 -y로 풀린다)."""
    W, D = 2.7, 1.5
    plank_box(b, W, D, 0.68, 1.3, "Wood", "WoodDark", 0.12, 2)
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.rbox("WoodDark", (sx * (W / 2 - 0.05), sy * (D / 2 - 0.05), 0.98), (0.17, 0.17, 0.78), 0.04, seg=1)
    for sy in (-1, 1):  # 윗테와 별
        b.rbox("WoodLight", (0, sy * (D / 2 - 0.05), 1.34), (W + 0.16, 0.2, 0.1), 0.03, seg=1)
        for x in (-0.85, 0.85):
            K.star3d(b, (x, sy * (D / 2 + 0.01), 1.0), 0.17, 0.05 if sy < 0 else -0.05, "PrGold")
    for sx in (-1, 1):
        b.rbox("WoodLight", (sx * (W / 2 - 0.05), 0, 1.338), (0.19, D - 0.12, 0.09), 0.025, seg=1)
    b.rbox("WoodDark", (0, 0, 0.62), (2.1, 0.16, 0.14), 0.03, seg=1)
    b.cylinder("Iron", (-0.45, -D / 2 - 0.2, 0.62), (-0.45, D / 2 + 0.2, 0.62), 0.06, seg=8)
    for sy in (-1, 1):
        with b.at(T(-0.45, sy * (D / 2 + 0.12), 0.62)):
            wheel(b)
        b.rbox("WoodDark", (1.05, sy * 0.55, 0.33), (0.15, 0.15, 0.66), 0.03, seg=1)  # 받침 다리
        with b.at(T(W / 2 - 0.05, sy * 0.55, 0.86) @ rot_y(math.radians(-10))):  # 손잡이
            b.rbox("WoodLight", (0.36, 0, 0), (0.8, 0.12, 0.13), 0.04, seg=1)
    b.cylinder("Wood", (W / 2 + 0.63, -0.68, 1.0), (W / 2 + 0.63, 0.68, 1.0), 0.07, seg=8)
    # 휴지 더미: 눕힌 것·세운 것을 섞어 높낮이를 다르게
    r, h = 0.41, 0.66
    up = ((-0.88, -0.28, 1.25), (-0.02, -0.3, 1.2), (0.85, -0.26, 1.28), (-0.88, 0.33, 1.4), (0.0, 0.34, 1.32), (0.86, 0.34, 1.36))
    for i, (x, y, z) in enumerate(up):
        with b.at(T(x, y, z + h / 2 - 0.05) @ rot_z(i * 0.7) @ rot_x(0.04 * (i % 3 - 1))):
            roll(b, r, h, 3, i)
    for i, (x, y, z, rz) in enumerate(((-0.45, 0.02, 2.21, 0.25), (0.43, 0.05, 2.25, -0.2))):
        with b.at(T(x, y, z) @ rot_z(rz) @ rot_x(PI / 2)):
            roll(b, r, h, 3, i + 9)
    with b.at(T(-0.02, 0.05, 2.62 + h / 2) @ rot_z(0.4)):
        roll(b, r, h, 3, 21)
    with b.at(T(-0.02, 0.05, 2.62 + h / 2)):
        torus(b, "PrRibbon", r + 0.012, 0.035, Matrix.Identity(4), seg=18, rs=4, flat=1.8)
        bow(b, (0, -r - 0.09, 0.02), 0.36, "PrRibbon")
    bow(b, (-0.05, -D / 2 - 0.12, 1.16), 0.4, "PrRibbon")
    # 앞으로 길게 풀린 한 롤: 수레 앞 테두리를 넘어 바닥까지
    with b.at(T(0.86, -0.42, 1.92) @ rot_y(PI / 2)):
        roll(b, 0.36, 0.62, 0, 30)
    pts = []
    path = [(-0.62, 2.2), (-0.8, 2.02), (-0.86, 1.72), (-0.87, 1.42), (-0.9, 1.1), (-0.93, 0.75), (-0.96, 0.42), (-1.03, 0.18), (-1.2, 0.07), (-1.42, 0.05),
            (-1.62, 0.12), (-1.8, 0.07), (-1.98, 0.04)]
    for i, (y, z) in enumerate(path):
        pts.append((0.86 + 0.05 * math.sin(i * 0.8), y, z))
    paper_strip(b, pts, [(1, 0.03 * i, 0) for i in range(len(pts))], 0.6, perf=0.55, seed=8)
    b.dome("Snow", (-1.1, 0.6, 1.36), 0.3, 0.17, 0.14, seed=1, seg=9)
    b.dome("Snow", (1.22, 0.45, 1.36), 0.16, 0.3, 0.13, seed=2, seg=9)
    snow_bits(b, ((-0.95, -1.0, 0.3), (-0.2, 1.05, 0.32), (1.15, 0.75, 0.26), (0.05, -1.05, 0.22)), 51)
    b.solids += [(0.05, 0, 0, 2.9, 1.9, 2.5)]
    b.spot = (0, -0.9, 1.9)


def drop_outline(r, cz):
    pts = [(math.cos(a) * r, cz + math.sin(a) * r) for a in [math.radians(-215 + 250 * i / 14) for i in range(15)]]
    return pts + [(0.36 * r, cz + 1.25 * r), (0, cz + 2.0 * r), (-0.36 * r, cz + 1.25 * r)]


def stand_bucket(b):
    """빙어 연못 양동이 선반."""
    W = 5.0
    for x in (-W / 2 + 0.25, W / 2 - 0.25):
        for y in (-0.62, 0.62):
            b.rbox("WoodDark", (x, y, 0.6), (0.24, 0.24, 1.3), 0.05, seg=1)
        b.rbox("Wood", (x, 0, 0.42), (0.16, 1.1, 0.16), 0.03, seg=1)
    for z, w, d in ((1.32, W, 1.56), (0.42, W - 0.45, 1.2)):
        for i in range(3):
            b.rbox(("Wood", "WoodLight", "Wood")[i], (0, (i - 1) * d / 3, z), (w - 0.06 * (i % 2), d / 3 - 0.03, 0.14), 0.035, seg=1)
    b.rbox("WoodDark", (0, -0.7, 1.18), (W - 0.6, 0.1, 0.2), 0.03, seg=1)
    # 뒤 기둥 둘과 지붕보, 물방울 간판
    for x in (-W / 2 + 0.3, W / 2 - 0.3):
        b.rbox("Wood", (x, 0.82, 2.2), (0.26, 0.26, 4.4), 0.06, seg=1)
        b.rbox("Snow", (x, 0.82, 4.46), (0.42, 0.42, 0.24), 0.11)
        with b.at(T(x - 0.32 * (1 if x > 0 else -1), 0.82, 3.72) @ rot_y(PI / 4 * (1 if x > 0 else -1))):
            b.rbox("WoodDark", (0, 0, 0), (0.13, 0.15, 0.85), 0.03, seg=1)
    b.rbox("WoodDark", (0, 0.82, 4.06), (W + 0.2, 0.24, 0.26), 0.05, seg=1)
    b.rbox("Snow", (0, 0.82, 4.27), (W + 0.1, 0.42, 0.26), 0.12)
    for x in (-0.62, 0.62):
        b.cylinder("Iron", (x, 0.68, 3.95), (x, 0.68, 3.62), 0.03, seg=5)
    for i in range(3):
        b.rbox(("WoodLight", "Wood", "WoodLight")[i], (0, 0.66, 3.44 - 0.36 * i), (1.9, 0.14, 0.34), 0.04, seg=1)
    with b.at(T(0, 0.58, 3.08)):
        frame_rect(b, "WoodDark", 2.0, 1.16, 0.11, 0.12, 0)
        b.plate("Ivory", drop_outline(0.31, -0.14), 0.05, T(0, 0.0, 0), bevel=0.012, seg=1)
        b.plate("SignBlue", drop_outline(0.24, -0.14), 0.07, T(0, -0.02, 0), bevel=0.015, seg=1)
        for sx in (-1, 1):
            b.plate("SignBlue", drop_outline(0.1, -0.12), 0.05, T(sx * 0.62, 0, 0), bevel=0.01, seg=1)
    b.dome("Snow", (0.2, 0.64, 3.62), 0.75, 0.14, 0.12, seed=2, seg=10)
    for i, x in enumerate((-1.62, 0.02, 1.62)):
        with b.at(T(x, -0.05, 1.39) @ rot_z(0.12 * (i - 1)) @ S(0.8)):
            bucket(b, grip=False, up=i != 1)
    # 왼쪽 기둥에 걸린 등
    b.rbox("Iron", (-W / 2 + 0.3, 0.45, 3.5), (0.07, 0.6, 0.07), 0.02, seg=1)
    with b.at(T(-W / 2 + 0.3, 0.2, 2.42)):
        lantern(b, 0.78)
    b.dome("Snow", (-0.8, 0.45, 1.39), 0.5, 0.26, 0.14, seed=5, seg=10)
    b.dome("Snow", (2.3, -0.3, 1.39), 0.2, 0.36, 0.13, seed=6, seg=9)
    b.dome("Snow", (-2.35, -0.4, 1.39), 0.16, 0.3, 0.13, seed=7, seg=9)
    b.dome("Snow", (0.6, 0.0, 0.49), 0.9, 0.4, 0.16, seed=8, seg=10)
    snow_bits(b, ((-2.3, -0.8, 0.42), (2.3, 0.8, 0.5), (1.4, -0.85, 0.3), (-1.9, 0.95, 0.45)), 71)
    b.solids += [(0, 0, 0, 5.1, 1.7, 1.45), (0, 0.8, 0, 5.1, 0.35, 4.4), (0, -0.05, 0, 4.7, 1.3, 2.5)]
    b.lights.append((-W / 2 + 0.3, 0.2, 2.85, 9, 0.8, (255, 206, 130)))
    b.spot = (0, -0.9, 2.1)


# ================================================================ 트리에 감기는 휴지
TREE_H = 13.6  # 게임 안 트리 높이(스터드, 밑동 포함). 여기 맞춰 폭·처짐을 정하고 게임에서 나뭇잎 크기에 맞춰 늘린다


def load_tree():
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=os.path.join(K.ROOT, "assets", "models", "ChristmasTree.fbx"))
    objs = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
    parts = {}
    for o in objs:
        me = o.data
        vs = [o.matrix_world @ v.co for v in me.vertices]
        parts[o.name] = (vs, [tuple(p.vertices) for p in me.polygons])
    for o in [o for o in bpy.data.objects if o not in before]:
        bpy.data.objects.remove(o)
    return parts


def make_wrap(b):
    parts = load_tree()
    allv = [v for vs, _ in parts.values() for v in vs]
    zlo, zhi = min(v.z for v in allv), max(v.z for v in allv)
    k = TREE_H / (zhi - zlo)
    fol = next(n for n in parts if "Foliage" in n or "foliage" in n.lower())
    fv = [v * k for v in parts[fol][0]]
    lo = Vector([min(v[i] for v in fv) for i in range(3)])
    hi = Vector([max(v[i] for v in fv) for i in range(3)])
    c = (lo + hi) / 2
    fv = [v - c for v in fv]  # 나뭇잎 메시 가운데가 원점
    b.ref = [round(x, 4) for x in (hi - lo)]
    trunk = next(n for n in parts if n != fol)
    tv = [v * k - c for v in parts[trunk][0]]
    b.trunk = [round((min(v[i] for v in tv) + max(v[i] for v in tv)) / 2, 4) for i in range(3)]
    tree = BVHTree.FromPolygons(fv, parts[fol][1])
    H2 = (hi.z - lo.z) / 2
    base = -H2

    def surf(a, z):
        o = Vector((math.cos(a) * 20, math.sin(a) * 20, z))
        hit = tree.ray_cast(o, Vector((-math.cos(a), -math.sin(a), 0)))
        return Vector((hit[0].x, hit[0].y, 0)).length if hit[0] else 0.0

    rnd = random.Random(12)
    W = 1.12
    # 가닥 = 시작 각도, 바퀴 수, 높이 아래→위, 기울기, 물결
    strands = [dict(a0=0.4, turns=3.0, z0=1.9, z1=9.6, tilt=0.6, w=W, ph=0.0, dirn=1),
               dict(a0=2.9, turns=1.45, z0=8.2, z1=3.2, tilt=1.15, w=W * 0.92, ph=1.7, dirn=1),
               dict(a0=5.0, turns=1.1, z0=10.3, z1=8.0, tilt=0.45, w=W * 0.8, ph=3.1, dirn=-1)]
    order = 0
    tails = []
    for si, s in enumerate(strands):
        n = int(s["turns"] * 44)
        ang, zz = [], []
        for i in range(n + 1):
            t = i / n
            a = s["a0"] + s["dirn"] * 2 * PI * s["turns"] * t
            z = s["z0"] + (s["z1"] - s["z0"]) * t + s["tilt"] * math.sin(a * 1.0 + s["ph"]) + 0.22 * math.sin(a * 2.7 + s["ph"] * 2)
            ang.append(a)
            zz.append(base + z)

        def edge(off, lift):
            raw = [max(surf(a, z + off + q) for q in (-0.12, 0.12)) for a, z in zip(ang, zz)]
            # 가지 끝에 걸쳐 팽팽하게: 앞뒤 몇 칸의 바깥값을 이어 준다
            m = [max(raw[max(0, i - 2):i + 3]) for i in range(n + 1)]
            return [sum(m[max(0, i - 3):i + 4]) / len(m[max(0, i - 3):i + 4]) + lift for i in range(n + 1)]

        lift = 0.14 + 0.07 * si
        rt, rb = edge(s["w"] * 0.42, lift), edge(-s["w"] * 0.42, lift)
        pts, ups, nors = [], [], []
        for i in range(n + 1):
            a, z = ang[i], zz[i]
            d = Vector((math.cos(a), math.sin(a), 0))
            top = d * (rt[i] + 0.035 * math.sin(i * 1.9)) + Vector((0, 0, z + s["w"] / 2))
            bot = d * (min(rb[i], rt[i] + 0.75) + 0.05 * math.sin(i * 1.3 + 1)) + Vector((0, 0, z - s["w"] / 2))
            pts.append((top + bot) / 2)
            ups.append(top - bot)
            nors.append(d + Vector((0, 0, 0.3)))
        step = 18
        cuts = list(range(0, n, step))
        for ci, i0 in enumerate(cuts):
            i1 = min(n, i0 + step)
            order += 1
            b.group = f"S{order:02d}"
            paper_strip(b, pts[i0:i1 + 1], ups[i0:i1 + 1], s["w"], th=0.022, tear_end=i1 == n, tear_start=i0 == 0, perf=1.45,
                        normals=nors[i0:i1 + 1], seed=order)
            if (ci + si) % 2 == 1 and i0 + 5 <= n and len(tails) < 6:
                tails.append((pts[i0 + 5], ang[i0 + 5], ups[i0 + 5].normalized(), s["w"] * rnd.uniform(0.72, 0.9), rnd.uniform(1.7, 3.1)))
    for i, (p, a, u, w, ln) in enumerate(tails):  # 가지에 걸려 아래로 늘어진 끝자락
        b.group = f"T{i + 1:02d}"
        d, side = Vector((math.cos(a), math.sin(a), 0)), Vector((-math.sin(a), math.cos(a), 0))
        pts, ups, nors = [], [], []
        for q in range(15):
            t = q / 14
            z = 0.35 - ln * t
            rr = max(surf(a, p.z + z), 0) + 0.24
            r = max(Vector((p.x, p.y, 0)).length + 0.1 - 0.12 * t, rr) + 0.13 * math.sin(t * 7 + i) * t
            pts.append(d * r + side * (0.22 * math.sin(t * 3 + i * 2) * t) + Vector((0, 0, p.z + z)))
            ups.append(side + Vector((0, 0, 0.35 * math.sin(t * 5 + i) * t)) + d * (0.3 * math.sin(t * 4.2 + i) * t))
            nors.append(d)
        paper_strip(b, pts, ups, w, th=0.022, perf=0.95, normals=nors, seed=40 + i)
    b.group = "Body"


# ================================================================ 실행
def match_item(b):
    """손에 드는 성냥 한 개(원점 = 쥐는 곳)와 왼손 성냥갑."""
    with b.at(T(0, 0, -0.35)):
        match(b, 1.55, 0.085, 8)
    b.group = "Box"
    matchbox(b)
    b.group = "Body"


def bucket_item(b):
    bucket(b, water=True)


MODELS = {
    "PrankMatch": match_item, "PrankWand": wand, "PrankTissue": tissue_bomb, "PrankBucket": bucket_item, "PrankWrap": make_wrap,
    "PrankStandMatch": stand_match, "PrankStandWand": stand_wand, "PrankStandTissue": stand_tissue, "PrankStandBucket": stand_bucket,
}


def flush_raw(b):
    """add_raw로 모은 종이 면을 물체로 만든다."""
    objs = []
    for (group, color), (vs, fs) in sorted(getattr(b, "raw", {}).items()):
        me = bpy.data.meshes.new("raw")
        me.from_pydata([tuple(v) for v in vs], [], fs)
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        bm.to_mesh(me)
        bm.free()
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        me.materials.append(K.material(color))
        same = f"{b.name}_{group}_{color}"
        name = same if (group, color) not in b.keyed else f"{b.name}_{group}Sheet_{color}"
        me.name = name
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        objs.append(ob)
    return objs


def main():
    os.makedirs(OUT, exist_ok=True)
    table_path = os.path.join(OUT, "PrankItems.json")
    table = json.load(open(table_path)) if os.path.exists(table_path) else {}
    table.setdefault("models", {})
    bpy.ops.wm.read_factory_settings(use_empty=True)
    made = {}
    used = set()
    for name, fn in MODELS.items():
        if ONLY and name not in ONLY:
            continue
        b = PB(name)
        fn(b)
        objs = b.finish() + flush_raw(b)
        bpy.ops.object.select_all(action="DESELECT")
        sizes, tris = {}, 0
        for o in objs:
            o.select_set(True)
            sizes[o.name] = round(max(o.dimensions), 4)
            tris += len(o.data.polygons)
            used.add(o.name.split("_")[-1])
        bpy.context.view_layer.objects.active = objs[0]
        bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, name + ".fbx"), use_selection=True, axis_forward="-Z", axis_up="Y",
                                 apply_unit_scale=True, apply_scale_options="FBX_SCALE_NONE", mesh_smooth_type="FACE", object_types={"MESH"})
        entry = {"meshes": sizes, "solids": b.solids, "lights": b.lights, "spot": b.spot}
        if hasattr(b, "ref"):
            entry["foliage"], entry["trunk"] = b.ref, b.trunk
        table["models"][name] = entry
        made[name] = objs
        print(f"[{name}] 메시 {len(objs)}개, 삼각형 {tris}")
    for key, src in (("colors", COLORS), ("materials", MATERIAL), ("transparency", TRANSPARENCY)):
        table.setdefault(key, {}).update({c: (list(src[c]) if key == "colors" else src[c]) for c in sorted(used) if c in src})
    json.dump(table, open(table_path, "w"), indent=1)
    if RENDER:
        render(made)


def render(made):
    os.makedirs(RENDER, exist_ok=True)
    sc = bpy.context.scene
    world = bpy.data.worlds.new("w")
    sc.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.62, 0.72, 0.9, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.7
    bpy.ops.mesh.primitive_plane_add(size=200)
    ground = bpy.context.object
    ground.data.materials.append(K.material("Snow"))
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 2.4
    sun.rotation_euler = (math.radians(48), math.radians(12), math.radians(-30))
    sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.lens = 50
    sc.collection.objects.link(cam)
    sc.camera = cam
    sc.view_settings.view_transform = "Standard"
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 16
    sc.render.resolution_x, sc.render.resolution_y = 760, 640
    for name, objs in made.items():
        for n2, o2 in made.items():
            for o in o2:
                o.hide_render = n2 != name
        extra = []
        if name == "PrankWrap":
            parts = load_tree()
            vs = [v for p in parts.values() for v in p[0]]
            k = TREE_H / (max(v.z for v in vs) - min(v.z for v in vs))
            fol = next(n for n in parts if "oliage" in n)
            fv = parts[fol][0]
            c = Vector([(min(v[i] for v in fv) + max(v[i] for v in fv)) / 2 for i in range(3)]) * k
            for n, (pv, pf) in parts.items():
                me = bpy.data.meshes.new(n)
                me.from_pydata([v * k - c for v in pv], [], pf)
                me.materials.append(K.material("PineGreen" if n == fol else "Wood"))
                o = bpy.data.objects.new(n, me)
                sc.collection.objects.link(o)
                extra.append(o)
        pts = [o.matrix_world @ Vector(q) for o in objs + extra for q in o.bound_box]
        lo = Vector([min(p[i] for p in pts) for i in range(3)])
        hi = Vector([max(p[i] for p in pts) for i in range(3)])
        c, size = (lo + hi) / 2, (hi - lo).length
        ground.location.z = lo.z - 0.01 if "Stand" not in name else 0
        d = Vector((-0.45, -1, 0.5 if name != "PrankBucket" else 0.75)).normalized() * size * 1.75
        cam.location = c + d
        cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(RENDER, name + ".png")
        bpy.ops.render.render(write_still=True)
        for o in extra:
            bpy.data.objects.remove(o)


main()
