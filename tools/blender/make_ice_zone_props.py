"""빙어 체험 존 소품 여섯 가지를 만들어 .blend / .fbx 로 저장한다.

  FishCrate   빙어 상자: 파란 플라스틱 상자에 빙어가 가득, 얼음 조각 섞임 (낚시 자리·산장 앞)
  IceBlocks   얼음 블록: 눈 둔덕 위 얼음 기둥과 얼음 덩어리 (입구 기둥 아래·연못 가장자리)
  Penguin     펭귄 조형물: 빨간 털모자·목도리, 눈 받침 (게임에는 쓰지 않는다: Creator Store 펭귄 1248547871로 바꿈)
  WoodSled    나무 썰매: 앞이 말려 올라간 날, 나무 판자, 끈 (산장 옆 빈 곳)
  DryingRack  빙어 건조대: 나뭇가지 A자 틀 둘과 가로대, 매단 빙어 (산장 외벽 주변)
  SnowBench   휴식 벤치: 붉은 나무 판자 벤치에 눈이 쌓임 (울타리 안쪽)

모양은 "실사 비율의 로우폴리": 실제 물건 크기·비율을 따르되 면을 적게 나누고 면마다 평평하게 칠한다
(FBX를 면 단위 노멀로 내보내 Roblox에서도 각진 면이 보인다). 나뭇가지·눈·얼음은 꼭짓점을 조금씩 흔들어 손으로 깎은 느낌을 낸다.
색은 텍스처 대신 색마다 물체 하나(<모델>_<색>)이고, Roblox 재질(나무·얼음·눈·플라스틱)을 입혀 산장·포장마차와 같은 방식으로 칠한다.

실행 (Blender 또는 PyPI의 bpy 모듈):
  python tools/blender/make_ice_zone_props.py -- <저장할 폴더> [--render]
출력: <폴더>/<모델>.fbx, IceZoneProps.blend, IceZoneProps_colors.json,
      (--render면) <모델>_preview.png 와 여섯 개를 산장 앞에 늘어놓은 IceZoneProps_lineup.png

- 단위는 스터드 그대로다 (1 Blender 단위 = 1 스터드). 바닥 가운데가 원점, 정면이 -Y, 위가 +Z.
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

COLORS = {
    # 빙어 상자
    "CrateBlue": (28, 92, 196),
    "CrateRib": (22, 74, 168),
    "FishFill": (70, 78, 86),
    "FishBelly": (214, 222, 228),
    "FishBack": (84, 106, 124),
    "FishFin": (150, 162, 170),
    "FishEye": (24, 24, 28),
    "IceChip": (196, 226, 245),
    # 얼음 블록
    "IceLight": (176, 218, 246),
    "IceDeep": (112, 172, 228),
    "Snow": (236, 242, 250),
    # 펭귄
    "PenguinBlack": (36, 40, 48),
    "PenguinWhite": (238, 240, 242),
    "Beak": (242, 138, 38),
    "WoolRed": (196, 38, 40),
    "WoolWhite": (240, 238, 232),
    # 썰매·건조대
    "Wood": (156, 114, 74),
    "WoodDark": (112, 80, 52),
    "Bark": (104, 80, 58),
    "Rope": (186, 156, 108),
    "Iron": (58, 58, 62),
    "DriedBelly": (156, 150, 128),
    "DriedBack": (84, 78, 64),
    # 벤치
    "BenchWood": (124, 58, 40),
    "BenchFrame": (82, 36, 28),
}

MATERIAL = {  # Roblox 재질 (맵에 넣는 스크립트가 쓴다). 없으면 SmoothPlastic
    "CrateBlue": "Plastic",
    "CrateRib": "Plastic",
    "IceChip": "Ice",
    "IceLight": "Ice",
    "IceDeep": "Ice",
    "Snow": "Snow",
    "WoolRed": "Fabric",
    "WoolWhite": "Fabric",
    "Wood": "WoodPlanks",
    "WoodDark": "Wood",
    "Bark": "Wood",
    "Rope": "Fabric",
    "Iron": "Metal",
    "BenchWood": "WoodPlanks",
    "BenchFrame": "Wood",
}

rng = random.Random(20261221)


def jit(v, amount):
    return Vector((v[0] + rng.uniform(-amount, amount), v[1] + rng.uniform(-amount, amount), v[2] + rng.uniform(-amount, amount)))


# ---------------------------------------------------------------- 메시 도우미
class Builder:
    """색 이름마다 bmesh 하나에 면을 모은다. 면 하나 = 색 하나."""

    def __init__(self, name):
        self.name = name
        self.bms = {}

    def face(self, color, pts):
        if color not in self.bms:
            self.bms[color] = bmesh.new()
        bm = self.bms[color]
        vs = [bm.verts.new(tuple(p)) for p in pts]
        try:
            bm.faces.new(vs)
        except ValueError:
            pass

    def face2(self, color, pts):
        """양면 (얇은 지느러미·끈 끝처럼 뒤에서도 보여야 하는 면)."""
        self.face(color, pts)
        self.face(color, list(reversed(pts)))

    def box(self, color, lo, hi, m=None, top=None):
        x0, y0, z0 = lo
        x1, y1, z1 = hi
        v = [Vector(p) for p in ((x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
                                 (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1))]
        if m is not None:
            v = [m @ p for p in v]
        for f in ((0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)):
            c = top if (top and f == (4, 5, 6, 7)) else color
            self.face(c, [v[i] for i in f])

    def hull(self, color_of, verts, faces):
        """꼭짓점 목록과 면(번호) 목록. color_of(면 가운데, 면 노멀) -> 색."""
        for f in faces:
            pts = [verts[i] for i in f]
            c = sum(pts, Vector()) / len(pts)
            n = (pts[1] - pts[0]).cross(pts[2] - pts[0])
            n = n.normalized() if n.length > 1e-9 else Vector((0, 0, 1))
            self.face(color_of(c, n) if callable(color_of) else color_of, pts)

    def cyl(self, color, a, b, r, seg=6, r2=None, jitter=0.0, caps=True, rot=0.0):
        a, b = Vector(a), Vector(b)
        axis = (b - a)
        q = axis.normalized().to_track_quat("Z", "Y").to_matrix()
        r2 = r if r2 is None else r2
        ring0, ring1 = [], []
        for i in range(seg):
            t = rot + 2 * math.pi * i / seg
            d = q @ Vector((math.cos(t), math.sin(t), 0))
            ring0.append(jit(a + d * r, jitter))
            ring1.append(jit(b + d * r2, jitter))
        for i in range(seg):
            j = (i + 1) % seg
            self.face(color, [ring0[i], ring0[j], ring1[j], ring1[i]])
        if caps:
            self.face(color, list(reversed(ring0)))
            self.face(color, ring1)

    def branch(self, color, pts, r0, r1, seg=6, jitter=0.0):
        """꺾인 나뭇가지: 점 목록을 따라 굵기가 r0 -> r1로 줄어드는 마디 원기둥."""
        n = len(pts) - 1
        for i in range(n):
            ra = r0 + (r1 - r0) * i / n
            rb = r0 + (r1 - r0) * (i + 1) / n
            self.cyl(color, pts[i], pts[i + 1], ra * 1.03, seg=seg, r2=rb, jitter=jitter, rot=0.3 * i)

    def ellipsoid(self, color_of, center, radii, seg=10, rings=7, jitter=0.0, m=None, z_min=-1.0, z_max=1.0):
        """타원 공. z_min~z_max(-1~1)로 위·아래를 잘라 반구도 만든다 (잘린 쪽은 열려 있다)."""
        cx, cy, cz = center
        rows = []
        lo, hi = math.asin(max(-1.0, z_min)), math.asin(min(1.0, z_max))
        for k in range(rings + 1):
            phi = lo + (hi - lo) * k / rings
            row = []
            for i in range(seg):
                th = 2 * math.pi * (i + 0.5 * (k % 2)) / seg
                p = Vector((math.cos(phi) * math.cos(th) * radii[0], math.cos(phi) * math.sin(th) * radii[1], math.sin(phi) * radii[2]))
                if abs(abs(phi) - math.pi / 2) < 1e-6:
                    p = Vector((0, 0, math.sin(phi) * radii[2]))
                p = jit(p, jitter) if jitter else p
                if m is not None:
                    p = m @ p
                row.append(p + Vector((cx, cy, cz)))
            rows.append(row)
        verts, faces = [], []
        for row in rows:
            verts.extend(row)
        for k in range(rings):
            for i in range(seg):
                j = (i + 1) % seg
                a, b2, c, d = k * seg + i, k * seg + j, (k + 1) * seg + j, (k + 1) * seg + i
                if (verts[a] - verts[b2]).length < 1e-6:
                    faces.append((a, c, d))
                elif (verts[c] - verts[d]).length < 1e-6:
                    faces.append((a, b2, c))
                else:
                    faces.append((a, b2, d))
                    faces.append((b2, c, d))
        self.hull(color_of, verts, faces)

    def mound(self, color, rx, ry, h, n=12, z0=0.0, cx=0.0, cy=0.0, jitter=0.12):
        """눈 둔덕: 가운데가 볼록한 납작한 덩어리 (바닥은 열려 있다)."""
        rings = [(1.0, 0.0), (0.72, 0.55), (0.36, 0.9)]
        rows = []
        for k, (s, hz) in enumerate(rings):
            row = []
            for i in range(n):
                t = 2 * math.pi * (i + 0.5 * (k % 2)) / n
                wob = 1 + rng.uniform(-jitter, jitter)
                row.append(Vector((cx + math.cos(t) * rx * s * wob, cy + math.sin(t) * ry * s * wob, z0 + hz * h + rng.uniform(0, 0.06))))
            rows.append(row)
        top = Vector((cx, cy, z0 + h))
        for k in range(len(rows) - 1):
            for i in range(n):
                j = (i + 1) % n
                a, b2, c, d = rows[k][i], rows[k][j], rows[k + 1][j], rows[k + 1][i]
                self.face(color, [a, b2, d])
                self.face(color, [b2, c, d])
        for i in range(n):
            self.face(color, [rows[-1][i], rows[-1][(i + 1) % n], top])

    def snow_cap(self, lo, hi, h, m=None, nx=4, ny=2):
        """판 위에 쌓인 눈: 가운데가 도톰하고 가장자리가 얇은 판."""
        x0, y0, z = lo
        x1, y1, _ = hi
        grid = []
        for j in range(ny + 1):
            row = []
            for i in range(nx + 1):
                edge = i in (0, nx) or j in (0, ny)
                x = x0 + (x1 - x0) * i / nx + (rng.uniform(-0.04, 0.04) if 0 < i < nx else 0)
                y = y0 + (y1 - y0) * j / ny
                zz = z + (h * 0.25 if edge else h * rng.uniform(0.75, 1.1))
                row.append(Vector((x, y, zz)))
            grid.append(row)
        low = lambda p: Vector((p.x, p.y, z - 0.01))
        tr = (lambda p: m @ p) if m is not None else (lambda p: p)
        for j in range(ny):
            for i in range(nx):
                a, b2, c, d = grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]
                self.face("Snow", [tr(a), tr(b2), tr(d)])
                self.face("Snow", [tr(b2), tr(c), tr(d)])
        ring = grid[0] + [grid[j][nx] for j in range(1, ny + 1)] + list(reversed(grid[ny][:nx])) + [grid[j][0] for j in range(ny - 1, 0, -1)]
        for i in range(len(ring)):
            a, b2 = ring[i], ring[(i + 1) % len(ring)]
            self.face("Snow", [tr(b2), tr(a), tr(low(a)), tr(low(b2))])

    def finish(self):
        objs = []
        for color, bm in sorted(self.bms.items()):
            bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
            me = bpy.data.meshes.new(f"{self.name}_{color}")
            bm.to_mesh(me)
            bm.free()
            obj = bpy.data.objects.new(f"{self.name}_{color}", me)
            obj.data.materials.append(material(color))
            bpy.context.scene.collection.objects.link(obj)
            objs.append(obj)
        return objs


_mats = {}


def lin(c):
    return tuple(((v / 255) ** 2.2) for v in c)


def material(color):
    if color not in _mats:
        r, g, b = lin(COLORS[color])
        m = bpy.data.materials.new(color)
        m.use_nodes = True
        nt = m.node_tree
        bsdf = nt.nodes["Principled BSDF"]
        bsdf.inputs["Base Color"].default_value = (r, g, b, 1)
        kind = MATERIAL.get(color, "SmoothPlastic")
        bsdf.inputs["Roughness"].default_value = {"Ice": 0.12, "Plastic": 0.45, "SmoothPlastic": 0.35, "Metal": 0.4, "Snow": 0.9}.get(kind, 0.8)
        if color in ("FishBelly", "FishFin"):
            bsdf.inputs["Metallic"].default_value = 0.55  # 비늘 반짝임 (Roblox에서는 Reflectance)
        if kind in ("WoodPlanks", "Wood", "Snow", "Fabric"):
            # 미리보기용 결: Roblox 재질의 나뭇결·눈 결 느낌만 흉내 낸다
            noise = nt.nodes.new("ShaderNodeTexNoise")
            noise.inputs["Scale"].default_value = 18.0 if kind != "Snow" else 6.0
            if kind in ("WoodPlanks", "Wood"):
                mapping = nt.nodes.new("ShaderNodeMapping")
                mapping.inputs["Scale"].default_value = (1.0, 1.0, 9.0)
                coord = nt.nodes.new("ShaderNodeTexCoord")
                nt.links.new(coord.outputs["Object"], mapping.inputs["Vector"])
                nt.links.new(mapping.outputs["Vector"], noise.inputs["Vector"])
            ramp = nt.nodes.new("ShaderNodeMix")
            ramp.data_type = "RGBA"
            ramp.inputs["A"].default_value = (r * 0.8, g * 0.8, b * 0.8, 1)
            ramp.inputs["B"].default_value = (min(1, r * 1.12), min(1, g * 1.12), min(1, b * 1.12), 1)
            nt.links.new(noise.outputs["Fac"], ramp.inputs["Factor"])
            nt.links.new(ramp.outputs["Result"], bsdf.inputs["Base Color"])
        _mats[color] = m
    return _mats[color]


def R(x=0.0, y=0.0, z=0.0):
    """도(degree) 단위 회전 행렬 (X -> Y -> Z 순서)."""
    return (Matrix.Rotation(math.radians(z), 4, "Z") @ Matrix.Rotation(math.radians(y), 4, "Y")
            @ Matrix.Rotation(math.radians(x), 4, "X"))


def T(x, y, z):
    return Matrix.Translation((x, y, z))


# ---------------------------------------------------------------- 빙어 (상자·건조대에 같이 쓴다)
# 몸 단면: (머리에서 꼬리 방향 위치 0~1, 반 높이, 반 폭) — 길이에 곱한다. 가늘고 긴 빙어 비율
SMELT = [(0.0, 0.0, 0.0), (0.06, 0.045, 0.032), (0.18, 0.07, 0.05), (0.42, 0.078, 0.052),
         (0.68, 0.058, 0.038), (0.86, 0.034, 0.022), (0.93, 0.026, 0.016)]
RING = [90, 30, -30, -90, -150, 150]  # 단면 육각형 (위에서부터 시계 방향)


def smelt(b, m, length, belly="FishBelly", back="FishBack", fin="FishFin", eye=True):
    """빙어 한 마리. 지역 좌표: 머리가 +X, 위가 +Z, 원점은 몸 가운데."""
    L = length
    rings = []
    for t, hh, hw in SMELT:
        x = (0.5 - t) * L
        row = []
        for a in RING:
            ar = math.radians(a)
            row.append(m @ Vector((x, math.cos(ar) * hw * L, math.sin(ar) * hh * L)))
        rings.append(row)
    nose = rings[0][0]
    for i in range(6):
        j = (i + 1) % 6
        top = RING[i] > 0 and RING[j] > 0 or (RING[i] == 90 or RING[j] == 90)
        b.face(back if top else belly, [nose, rings[1][j], rings[1][i]])
        for k in range(1, len(rings) - 1):
            b.face(back if top else belly, [rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]])
    b.face(belly, rings[-1])
    # 꼬리지느러미 (두 갈래)
    xt = (0.5 - 0.93) * L
    pts = [(xt + 0.02 * L, 0.02 * L), (xt - 0.15 * L, 0.11 * L), (xt - 0.10 * L, 0.0), (xt - 0.15 * L, -0.11 * L), (xt + 0.02 * L, -0.02 * L)]
    P = [m @ Vector((x, 0, z)) for x, z in pts]
    b.face2(fin, [P[0], P[1], P[2]])
    b.face2(fin, [P[2], P[3], P[4]])
    b.face2(fin, [P[0], P[2], P[4]])
    # 등지느러미
    b.face2(fin, [m @ Vector((0.02 * L, 0, 0.07 * L)), m @ Vector((-0.1 * L, 0, 0.07 * L)), m @ Vector((-0.06 * L, 0, 0.12 * L))])
    if eye:
        for s in (-1, 1):
            c = Vector((0.4 * L, s * 0.037 * L, 0.012 * L))
            e = 0.016 * L
            q = [c + Vector((0, 0, e)), c + Vector((e, 0, 0)), c + Vector((0, 0, -e)), c + Vector((-e, 0, 0))]
            q = [m @ p for p in q]
            b.face("FishEye", q if s < 0 else list(reversed(q)))


# ---------------------------------------------------------------- 1. 빙어 상자
def make_fish_crate():
    b = Builder("FishCrate")
    X, Y, H, t = 2.1, 1.4, 1.9, 0.12  # 반 길이, 반 폭, 높이, 벽 두께
    b.box("CrateBlue", (-X + t, -Y + t, 0), (X - t, Y - t, t))  # 바닥 (벽 사이에 끼워 면이 겹치지 않게)
    # 긴 벽 (앞뒤)
    for s in (-1, 1):
        y0, y1 = (s * Y - t, s * Y) if s > 0 else (s * Y, s * Y + t)
        b.box("CrateBlue", (-X, y0, 0), (X, y1, H))
        # 세로 갈비 (밖으로 조금 나온 보강대)
        for k in range(7):
            x = -X + 0.3 + k * (2 * X - 0.6) / 6
            yo = s * (Y + 0.06)
            b.box("CrateRib", (x - 0.07, min(s * Y, yo), 0.12), (x + 0.07, max(s * Y, yo), H - 0.2))
    # 짧은 벽 (양옆): 손잡이 구멍을 뚫어 네 조각으로
    hy, hz0, hz1 = 0.55, 1.32, 1.62
    for s in (-1, 1):
        x0, x1 = (s * X - t, s * X) if s > 0 else (s * X, s * X + t)
        yi = Y - t  # 긴 벽 사이에 끼운다
        b.box("CrateBlue", (x0, -yi, 0), (x1, yi, hz0))
        b.box("CrateBlue", (x0, -yi, hz1), (x1, yi, H))
        b.box("CrateBlue", (x0, -yi, hz0), (x1, -hy, hz1))
        b.box("CrateBlue", (x0, hy, hz0), (x1, yi, hz1))
        xo = s * (X + 0.06)
        for yy in (-0.9, 0.9):
            b.box("CrateRib", (min(s * X, xo), yy - 0.07, 0.12), (max(s * X, xo), yy + 0.07, H - 0.2))
    # 윗테두리 (두툼한 테)와 가운데 가로 띠
    for z0, z1, o in ((H - 0.2, H, 0.08), (0.75, 0.9, 0.07)):
        b.box("CrateRib", (-X - o, -Y - o, z0), (X + o, -Y, z1))
        b.box("CrateRib", (-X - o, Y, z0), (X + o, Y + o, z1))
        b.box("CrateRib", (-X - o, -Y, z0), (-X, Y, z1))
        b.box("CrateRib", (X, -Y, z0), (X + o, Y, z1))
    # 안: 빙어 더미 바닥 (사이사이 어두운 그림자 색)
    b.box("FishFill", (-X + t, -Y + t, t), (X - t, Y - t, 1.48))
    # 빙어: 두 겹으로 아무렇게나 쌓는다
    n = 0
    for layer, (zc, count) in enumerate(((1.5, 44), (1.62, 40), (1.74, 30))):
        for _ in range(count):
            L = rng.uniform(0.78, 0.98)
            x = rng.uniform(-X + t + 0.35, X - t - 0.35)
            y = rng.uniform(-Y + t + 0.22, Y - t - 0.22)
            # 옆으로 누운 빙어 (넓은 옆면이 위)
            m = T(x, y, zc + rng.uniform(-0.03, 0.06)) @ R(90 + rng.uniform(-25, 25), rng.uniform(-10, 10), rng.uniform(0, 360))
            smelt(b, m, L, eye=True)
            n += 1
    # 얼음 조각
    for _ in range(22):
        s = rng.uniform(0.06, 0.1)
        m = T(rng.uniform(-X + 0.3, X - 0.3), rng.uniform(-Y + 0.3, Y - 0.3), 1.72) @ R(rng.uniform(0, 90), rng.uniform(0, 90), rng.uniform(0, 90))
        b.box("IceChip", (-s, -s, -s), (s, s, s), m=m)
    print(f"  FishCrate: 빙어 {n}마리")
    return b.finish()


# ---------------------------------------------------------------- 2. 얼음 블록
def crystal(b, base, h, r, tilt=(0, 0), sides=6, tip=0.35):
    m = T(*base) @ R(tilt[0], tilt[1], rng.uniform(0, 60))
    bot, top = [], []
    for i in range(sides):
        a = 2 * math.pi * i / sides
        rr = r * rng.uniform(0.85, 1.1)
        bot.append(m @ Vector((math.cos(a) * rr, math.sin(a) * rr, -0.4)))
        top.append(m @ Vector((math.cos(a) * rr * 0.92, math.sin(a) * rr * 0.92, h * (1 - tip) * rng.uniform(0.92, 1.05))))
    apex = m @ Vector((rng.uniform(-0.15, 0.15) * r, rng.uniform(-0.15, 0.15) * r, h))
    for i in range(sides):
        j = (i + 1) % sides
        b.face("IceLight" if i % 2 == 0 else "IceDeep", [bot[i], bot[j], top[j], top[i]])
        b.face("IceDeep" if i % 2 == 0 else "IceLight", [top[i], top[j], apex])


def chunk(b, center, size, snow=False):
    """얼음 덩어리: 꼭짓점을 흔든 상자. 위는 밝게, 옆은 짙게."""
    sx, sy, sz = size
    m = T(*center) @ R(rng.uniform(-8, 8), rng.uniform(-8, 8), rng.uniform(0, 90))
    v = [m @ jit(Vector((x * sx, y * sy, z * sz)), 0.07 * min(sx, sy, sz) * 2)
         for x, y, z in ((-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1), (-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1))]
    faces = ((0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7))
    for k, f in enumerate(faces):
        pts = [v[i] for i in f]
        b.face("IceLight" if k in (1, 2, 4) else "IceDeep", [pts[0], pts[1], pts[2]])
        b.face("IceLight" if k in (1, 3) else "IceDeep", [pts[0], pts[2], pts[3]])
    if snow:
        b.snow_cap((-sx * 0.85, -sy * 0.85, sz), (sx * 0.85, sy * 0.85, sz), min(0.22, sz * 0.4), m=m, nx=3, ny=3)


def make_ice_blocks():
    b = Builder("IceBlocks")
    b.mound("Snow", 3.6, 3.0, 0.7, n=14)
    crystal(b, (0.2, 0.5, 0.5), 4.8, 0.95, tilt=(-4, 3))
    crystal(b, (-1.3, 0.3, 0.4), 3.2, 0.72, tilt=(0, -16))
    crystal(b, (1.5, -0.1, 0.35), 2.6, 0.62, tilt=(6, 18))
    crystal(b, (-0.4, 1.6, 0.3), 2.1, 0.55, tilt=(14, -6))
    crystal(b, (1.0, 1.5, 0.3), 1.7, 0.45, tilt=(10, 14))
    crystal(b, (-2.1, -0.7, 0.2), 1.3, 0.4, tilt=(-10, -20))
    for c, s, snow in (((-0.6, -1.5, 0.45), (0.7, 0.6, 0.45), True), ((1.2, -1.6, 0.35), (0.5, 0.55, 0.38), True),
                       ((2.6, 0.6, 0.3), (0.55, 0.5, 0.35), True), ((-2.5, 0.9, 0.3), (0.6, 0.55, 0.4), True),
                       ((0.3, -2.4, 0.15), (0.38, 0.35, 0.25), False), ((-1.8, -2.0, 0.15), (0.35, 0.3, 0.22), False),
                       ((2.6, -1.2, 0.15), (0.3, 0.32, 0.22), False), ((-3.1, -0.3, 0.12), (0.3, 0.28, 0.2), False)):
        chunk(b, c, s, snow)
    return b.finish()


# ---------------------------------------------------------------- 3. 펭귄 조형물
def make_penguin():
    b = Builder("Penguin")
    S = 1.25  # 전체 크기 (마지막에 곱하는 대신 좌표에 직접 곱한다)
    base = Matrix.Scale(S, 4)

    def col_body(c, n):
        return "PenguinWhite" if (n.y < -0.45 and abs(c.x) < 1.05 * S and c.z < 3.4 * S) else "PenguinBlack"

    def col_head(c, n):
        # 얼굴: 눈 둘레와 볼이 흰 무늬, 이마 가운데와 정수리는 검다
        dz = c.z - (0.32 + 4.15) * S
        cheek = n.y < -0.35 and abs(c.x) > 0.18 * S and -0.75 * S < dz < 0.42 * S
        chin = n.y < -0.6 and dz < -0.2 * S
        return "PenguinWhite" if (cheek or chin) else "PenguinBlack"

    b.mound("Snow", 2.8 * S, 2.5 * S, 0.45 * S, n=12)
    sc = 0.32 * S  # 받침 높이 위에서 시작
    b.ellipsoid(col_body, (0, 0, sc + 1.9 * S), (1.55 * S, 1.35 * S, 1.95 * S), seg=12, rings=8, jitter=0.03)
    b.ellipsoid(col_head, (0, -0.05 * S, sc + 4.15 * S), (1.08 * S, 1.0 * S, 0.98 * S), seg=12, rings=7, jitter=0.02)
    # 눈 (검은 눈동자에 흰 반짝임)
    for s in (-1, 1):
        b.ellipsoid("PenguinBlack", (s * 0.38 * S, -0.93 * S, sc + 4.3 * S), (0.13 * S, 0.06 * S, 0.17 * S), seg=6, rings=3)
        b.ellipsoid("PenguinWhite", (s * 0.34 * S, -0.99 * S, sc + 4.37 * S), (0.045 * S, 0.02 * S, 0.05 * S), seg=4, rings=2)
        # 볼 근처 흰 무늬 경계를 부드럽게: 눈 위 흰 점 (펭귄 눈썹 무늬)
    # 부리 (사각뿔)
    tip = Vector((0, -1.65 * S, sc + 3.98 * S))
    bq = [Vector((x * S, -0.92 * S, sc + z * S)) for x, z in ((-0.24, 4.12), (0.24, 4.12), (0.2, 3.9), (-0.2, 3.9))]
    for i in range(4):
        b.face("Beak", [bq[i], bq[(i + 1) % 4], tip])
    # 날개 (납작한 타원, 바깥으로 벌림)
    for s in (-1, 1):
        m = T(s * 1.45 * S, 0.1 * S, sc + 2.15 * S) @ R(0, s * 10, s * -6)
        b.ellipsoid("PenguinBlack", (0, 0, 0), (0.22 * S, 0.55 * S, 1.15 * S), seg=8, rings=5, m=m)
    # 발
    for s in (-1, 1):
        m = R(0, 0, s * 12)
        b.ellipsoid("Beak", (s * 0.6 * S, -0.75 * S, sc + 0.08 * S), (0.42 * S, 0.62 * S, 0.14 * S), seg=8, rings=4, m=m, z_min=-0.2)
    # 털모자: 빨간 반구 + 흰 접은 단 + 흰 방울
    hz = sc + 4.82 * S  # 모자는 눈썹 위에 얹는다 (눈을 가리지 않게)
    b.ellipsoid("WoolRed", (0, -0.05 * S, hz), (1.13 * S, 1.06 * S, 1.15 * S), seg=12, rings=5, z_min=0.0, jitter=0.02)
    b.cyl("WoolWhite", (0, -0.05 * S, hz - 0.22 * S), (0, -0.05 * S, hz + 0.2 * S), 1.12 * S, seg=12, r2=1.15 * S)
    b.ellipsoid("WoolWhite", (0, -0.05 * S, hz + 1.25 * S), (0.36 * S, 0.36 * S, 0.34 * S), seg=8, rings=5, jitter=0.03)
    # 목도리: 목둘레 고리 + 앞으로 늘어진 끝 두 개
    nz = sc + 3.35 * S
    n, R0, r0 = 12, 1.2 * S, 0.24 * S
    ring = []
    for i in range(n):
        a = 2 * math.pi * i / n
        c = Vector((math.cos(a) * R0, math.sin(a) * R0 * 0.92 - 0.03 * S, nz))
        out = Vector((math.cos(a), math.sin(a), 0))
        ring.append([c + out * r0, c + Vector((0, 0, r0)), c - out * r0 * 0.6, c - Vector((0, 0, r0))])
    for i in range(n):
        j = (i + 1) % n
        for k in range(4):
            l2 = (k + 1) % 4
            b.face("WoolRed", [ring[i][k], ring[j][k], ring[j][l2], ring[i][l2]])
    for s, ang, ln in ((1, 8, 1.35), (-1, -4, 1.0)):
        m = T(s * 0.42 * S, -1.2 * S, nz - 0.05 * S) @ R(-14 if s > 0 else -24, 0, ang)
        b.box("WoolRed", (-0.26 * S, -0.06 * S, -ln * S), (0.26 * S, 0.06 * S, 0.0), m=m)
        for f in range(4):  # 술
            x = (-0.2 + f * 0.13) * S
            b.box("WoolRed", (x - 0.035 * S, -0.05 * S, -ln * S - 0.18 * S), (x + 0.035 * S, 0.05 * S, -ln * S), m=m)
        b.box("WoolWhite", (-0.265 * S, -0.065 * S, -ln * S * 0.72), (0.265 * S, 0.065 * S, -ln * S * 0.6), m=m)
    return b.finish()


# ---------------------------------------------------------------- 4. 나무 썰매
def sweep(b, color, pts_yz, x, wx, h, close_ends=True):
    """yz 평면의 선을 따라 x 폭 wx, 두께 h인 각진 띠를 민다 (썰매 날)."""
    secs = []
    for i, (y, z) in enumerate(pts_yz):
        p_prev = Vector(pts_yz[max(0, i - 1)])
        p_next = Vector(pts_yz[min(len(pts_yz) - 1, i + 1)])
        d = (p_next - p_prev).normalized()
        nrm = Vector((-d.y, d.x)) * (h / 2)  # 선에 수직 (yz 평면)
        secs.append([Vector((x - wx / 2, y + nrm.x, z + nrm.y)), Vector((x + wx / 2, y + nrm.x, z + nrm.y)),
                     Vector((x + wx / 2, y - nrm.x, z - nrm.y)), Vector((x - wx / 2, y - nrm.x, z - nrm.y))])
    for i in range(len(secs) - 1):
        for k in range(4):
            l2 = (k + 1) % 4
            b.face(color, [secs[i][k], secs[i][l2], secs[i + 1][l2], secs[i + 1][k]])
    if close_ends:
        b.face(color, list(reversed(secs[0])))
        b.face(color, secs[-1])


def make_sled():
    b = Builder("WoodSled")
    runner = [(2.7, 0.22), (1.5, 0.16), (0.0, 0.15), (-1.6, 0.16), (-2.35, 0.24), (-2.8, 0.5), (-3.0, 0.88), (-2.9, 1.2), (-2.62, 1.36), (-2.35, 1.3)]
    for s in (-1, 1):
        x = s * 1.0
        sweep(b, "WoodDark", runner, x, 0.24, 0.24)
        # 날 밑 쇠띠 (평평한 부분과 앞 말림)
        sweep(b, "Iron", [(2.65, 0.07), (0.0, 0.05), (-2.3, 0.12), (-2.75, 0.42)], x, 0.26, 0.08)
        sweep(b, "Iron", [(-2.98, 0.86), (-2.88, 1.2), (-2.6, 1.37)], x, 0.27, 0.27)
        # 기둥 (날 -> 바닥틀)
        for y in (-1.75, 0.15, 2.0):
            b.cyl("Wood", (x, y, 0.22), (x * 0.92, y + 0.12, 0.98), 0.1, seg=5)
        # 바닥틀 (세로 각목)
        b.box("Wood", (x - 0.13, -2.35, 0.96), (x + 0.13, 2.6, 1.14))
    # 앞 가로대
    b.box("WoodDark", (-1.15, -2.42, 0.7), (1.15, -2.2, 0.92))
    # 판자 6장 (조금씩 비뚤게)
    for i in range(6):
        y = -1.95 + i * 0.8
        m = T(0, y, 1.14) @ R(0, rng.uniform(-1.5, 1.5), rng.uniform(-2, 2))
        b.box("Wood", (-1.35 + rng.uniform(-0.05, 0.05), -0.31, 0), (1.35 + rng.uniform(-0.05, 0.05), 0.31, 0.15), m=m)
    # 끈: 앞 말림 두 끝을 잇고 앞으로 늘어진 고리
    rope = [Vector((-1.0, -2.5, 1.2)), Vector((-0.6, -3.05, 0.75)), Vector((0.0, -3.4, 0.35)), Vector((0.6, -3.05, 0.75)), Vector((1.0, -2.5, 1.2))]
    for i in range(len(rope) - 1):
        b.cyl("Rope", rope[i], rope[i + 1], 0.05, seg=4)
    rope2 = [Vector((0.0, -3.4, 0.35)), Vector((-0.3, -4.1, 0.05)), Vector((0.25, -4.8, 0.04))]
    for i in range(len(rope2) - 1):
        b.cyl("Rope", rope2[i], rope2[i + 1], 0.05, seg=4)
    # 판자 위 눈
    b.snow_cap((-1.0, 0.3, 1.29), (0.6, 2.1, 1.29), 0.14, nx=4, ny=3)
    return b.finish()


# ---------------------------------------------------------------- 5. 빙어 건조대
def make_drying_rack():
    b = Builder("DryingRack")
    top = 5.8
    for x in (-3.0, 3.0):
        for s in (-1, 1):
            a = Vector((x + rng.uniform(-0.1, 0.1), s * 1.5, 0))
            e = Vector((x + rng.uniform(-0.1, 0.1), -s * 0.45, top))
            pts = [a + (e - a) * k / 3 + Vector((rng.uniform(-0.08, 0.08), rng.uniform(-0.06, 0.06), 0)) * (0 < k < 3) for k in range(4)]
            b.branch("Bark", pts, 0.14, 0.09, seg=6, jitter=0.015)
        # 엇갈린 자리를 묶은 끈
        cz = top * (1.5 / 1.95)
        b.cyl("Rope", (x - 0.2, 0, cz - 0.1), (x + 0.2, 0, cz - 0.1), 0.17, seg=6)
    bar_z = top * (1.5 / 1.95) + 0.12
    bar = [Vector((-3.7, 0.02, bar_z)), Vector((-1.2, -0.03, bar_z + 0.04)), Vector((1.3, 0.03, bar_z + 0.02)), Vector((3.7, -0.02, bar_z - 0.02))]
    b.branch("Bark", bar, 0.12, 0.1, seg=6, jitter=0.01)
    # 매단 빙어: 꼬리를 끈에 묶어 머리가 아래로
    xs = [-2.2, -1.35, -0.45, 0.45, 1.35, 2.2]
    for i, x in enumerate(xs):
        drop = 0.3 + 0.2 * (i % 2)
        L = rng.uniform(1.5, 1.75)
        tail_z = bar_z - 0.1 - drop
        b.cyl("Rope", (x, 0, bar_z - 0.08), (x, 0, tail_z + 0.05), 0.025, seg=4)
        b.cyl("Rope", (x - 0.06, 0, bar_z), (x + 0.06, 0, bar_z), 0.14, seg=5)
        # 지역 +X(머리) -> 아래, 몸 가운데가 꼬리에서 L/2 아래
        m = T(x, 0, tail_z - L * 0.5 + 0.05 * L) @ R(0, 0, rng.uniform(-25, 25)) @ R(0, 90, 0) @ R(rng.uniform(-10, 10), 0, 0)
        smelt(b, m, L, belly="DriedBelly", back="DriedBack", fin="DriedBack")
    # 발치에 쌓인 눈
    for x in (-3.0, 3.0):
        b.mound("Snow", 1.1, 2.0, 0.28, n=10, cx=x)
    return b.finish()


# ---------------------------------------------------------------- 6. 휴식 벤치
def make_bench():
    b = Builder("SnowBench")
    W = 3.2  # 반 폭
    seat_z = 1.75
    # 옆 틀 (나무, 굵은 각재): 앞다리, 뒷다리(등받이까지), 좌판 받침, 팔걸이, 팔걸이 기둥
    for s in (-1, 1):
        x = s * 2.75
        b.cyl("BenchFrame", (x, -0.95, 0), (x, -0.85, seat_z), 0.17, seg=4, rot=math.pi / 4, r2=0.15)
        b.cyl("BenchFrame", (x, 0.75, 0), (x, 0.95, seat_z), 0.17, seg=4, rot=math.pi / 4, r2=0.15)
        b.cyl("BenchFrame", (x, 0.95, seat_z), (x, 1.35, 4.0), 0.15, seg=4, rot=math.pi / 4, r2=0.13)
        b.box("BenchFrame", (x - 0.14, -1.05, seat_z - 0.32), (x + 0.14, 1.0, seat_z - 0.06))
        b.box("BenchFrame", (x - 0.12, -1.0, 0.45), (x + 0.12, 0.9, 0.62))  # 아래 가로대
        # 팔걸이: 끝이 둥근 판 + 굽은 기둥
        ax = x + s * 0.15
        b.box("BenchFrame", (ax - 0.2, -1.35, 2.62), (ax + 0.2, 1.2, 2.84))
        b.cyl("BenchFrame", (ax, -1.35, 2.73), (ax, -1.12, 2.73), 0.24, seg=6, rot=0.0)
        b.cyl("BenchFrame", (x, -1.0, seat_z - 0.05), (ax, -1.15, 2.64), 0.12, seg=4, rot=math.pi / 4)
    # 좌판 4장, 등받이 3장
    for i in range(4):
        y0 = -1.0 + i * 0.5
        b.box("BenchWood", (-W, y0, seat_z - 0.06), (W, y0 + 0.4, seat_z + 0.12))
    back = T(0, 1.15, seat_z) @ R(-14, 0, 0)
    for i in range(3):
        z0 = 0.75 + i * 0.62
        b.box("BenchWood", (-W, -0.08, z0), (W, 0.1, z0 + 0.48), m=back)
    # 눈: 좌판·팔걸이·등받이 위
    b.snow_cap((-2.4, -1.0, seat_z + 0.12), (1.4, 0.35, seat_z + 0.12), 0.22, nx=6, ny=3)
    b.snow_cap((1.8, -0.4, seat_z + 0.12), (2.55, 0.85, seat_z + 0.12), 0.12, nx=2, ny=2)
    for s in (-1, 1):
        ax = s * 2.9
        b.snow_cap((ax - 0.2, -1.4, 2.84), (ax + 0.2, 1.15, 2.84), 0.18, nx=1, ny=4)
    b.snow_cap((-W - 0.05, -0.1, 0.75 + 2 * 0.62 + 0.48), (W + 0.05, 0.12, 0.75 + 2 * 0.62 + 0.48), 0.2, m=back, nx=8, ny=1)
    b.mound("Snow", 3.7, 1.9, 0.18, n=12, cy=-0.1)
    return b.finish()


MODELS = [
    ("FishCrate", make_fish_crate),
    ("IceBlocks", make_ice_blocks),
    ("Penguin", make_penguin),
    ("WoodSled", make_sled),
    ("DryingRack", make_drying_rack),
    ("SnowBench", make_bench),
]


# ---------------------------------------------------------------- 저장·미리보기
def bounds(objs):
    lo = Vector((1e9, 1e9, 1e9))
    hi = -lo
    for o in objs:
        for v in o.data.vertices:
            p = o.matrix_world @ v.co
            lo = Vector(map(min, lo, p))
            hi = Vector(map(max, hi, p))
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
    lo, hi = bounds(objs)
    tris = 0
    for o in objs:
        tris += sum(len(p.vertices) - 2 for p in o.data.polygons)
    print(f"[{name}] 물체 {len(objs)}개, 삼각형 {tris}, 크기 {tuple(round(v, 2) for v in (hi - lo))}")
    return {"size": [round(v, 3) for v in (hi - lo)], "tris": tris, "parts": [o.name for o in objs]}


def setup_scene():
    scene = bpy.context.scene
    world = bpy.data.worlds.new("w")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.62, 0.74, 0.92, 1)  # 맑은 겨울 낮 하늘
    bg.inputs[1].default_value = 0.85
    ground = bpy.data.meshes.new("ground")
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=200)
    bm.to_mesh(ground)
    g = bpy.data.objects.new("ground", ground)
    gm = bpy.data.materials.new("groundsnow")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.82, 0.86, 0.93, 1)
    gm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.95
    g.data.materials.append(gm)
    scene.collection.objects.link(g)
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 3.2
    sun.angle = math.radians(3)
    so = bpy.data.objects.new("sun", sun)
    so.rotation_euler = (math.radians(48), math.radians(12), math.radians(-38))
    scene.collection.objects.link(so)
    scene.view_settings.view_transform = "Standard"
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 48
    scene.cycles.device = "CPU"
    try:
        scene.cycles.use_denoising = True
    except Exception:
        pass
    cam_data = bpy.data.cameras.new("cam")
    cam_data.lens = 40
    cam = bpy.data.objects.new("cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    return scene, cam


def person(x, y):
    """크기 비교용 회색 사람 (키 약 5.2스터드, Roblox 기본 몸 비율)."""
    b = Builder("Person")
    COLORS["Person"] = (150, 150, 156)
    for lx in (-0.5, 0.5):
        b.box("Person", (x + lx - 0.45, y - 0.45, 0), (x + lx + 0.45, y + 0.45, 2.0))
    b.box("Person", (x - 1.0, y - 0.5, 2.0), (x + 1.0, y + 0.5, 4.0))
    for ax in (-1.5, 1.5):
        b.box("Person", (x + ax - 0.45, y - 0.45, 2.05), (x + ax + 0.45, y + 0.45, 3.95))
    b.box("Person", (x - 0.6, y - 0.6, 4.0), (x + 0.6, y + 0.6, 5.2))
    return b.finish()


def look(cam, loc, target):
    cam.location = loc
    cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()


def render_all(groups):
    scene, cam = setup_scene()
    scene.render.resolution_x = 760
    scene.render.resolution_y = 620
    # 하나씩: 다른 모델은 숨긴다
    for name, objs in groups.items():
        for other, os_ in groups.items():
            for o in os_:
                o.hide_render = other != name
        lo, hi = bounds(objs)
        c = (lo + hi) / 2
        d = (hi - lo).length * 1.25 + 1.0
        dirv = Vector((-0.55, -0.8, 0.38)).normalized()
        look(cam, c + dirv * d, c)
        scene.render.filepath = os.path.join(OUT_DIR, f"{name}_preview.png")
        bpy.ops.render.render(write_still=True)
    # 늘어놓기: 산장 앞에 여섯 개와 사람
    for os_ in groups.values():
        for o in os_:
            o.hide_render = False
    spots = {"FishCrate": (-12.5, -3, 15), "IceBlocks": (-3.5, 1, 0), "Penguin": (3.5, 0, 0),
             "WoodSled": (10, -3, 30), "DryingRack": (17.5, 3, 0), "SnowBench": (26, -1, -10)}
    for name, (x, y, rz) in spots.items():
        for o in groups[name]:
            o.matrix_world = T(x, y, 0) @ R(0, 0, rz) @ o.matrix_world
    person(-8.5, -4)
    cabin = os.path.join(OUT_DIR, "LogCabin.fbx")
    if os.path.exists(cabin):
        before = set(bpy.data.objects)
        bpy.ops.import_scene.fbx(filepath=cabin)
        with open(os.path.join(OUT_DIR, "LogCabin_colors.json")) as f:
            cc = json.load(f)["colors"]
        new = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
        lo, hi = bounds(new)
        k = 16.0 / max(0.001, (hi - lo).x - 2.0) if (hi - lo).x < 5 else 1.0  # FBX가 0.01배로 들어오면 되돌린다
        for o in new:
            o.matrix_world = T(8, 22, 0) @ Matrix.Scale(k, 4) @ o.matrix_world
            key = o.name.split("_", 1)[-1].split(".")[0]
            if key in cc:
                COLORS["Cabin" + key] = tuple(cc[key])
                o.data.materials.clear()
                o.data.materials.append(material("Cabin" + key))
    scene.render.resolution_x = 1400
    scene.render.resolution_y = 760
    cam.data.lens = 34
    look(cam, (6.5, -44, 14), (6.5, 4, 3.0))
    scene.render.filepath = os.path.join(OUT_DIR, "IceZoneProps_lineup.png")
    bpy.ops.render.render(write_still=True)


bpy.ops.wm.read_factory_settings(use_empty=True)
groups, info = {}, {}
for name, fn in MODELS:
    objs = fn()
    groups[name] = objs
    info[name] = export(name, objs)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_DIR, "IceZoneProps.blend"))
with open(os.path.join(OUT_DIR, "IceZoneProps_colors.json"), "w") as f:
    json.dump({"colors": {k: list(v) for k, v in COLORS.items()}, "materials": MATERIAL, "models": info}, f, indent=1, ensure_ascii=False)
if RENDER:
    render_all(groups)
