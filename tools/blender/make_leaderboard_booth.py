"""광장 리더보드 부스(순위 1~3위 판 + 시상대)를 만든다. 앞(광장)과 뒤(트리 구역)가 똑같은 정면이다.

실행 (Blender 또는 PyPI의 bpy 모듈):
  python tools/blender/make_leaderboard_booth.py -- <저장할 폴더> [--render]
출력: <폴더>/Booth2Leaderboard.fbx, LeaderboardBooth.blend, LeaderboardBooth_colors.json,
      (--render면) LeaderboardBooth_front·side·back.png

- 시안: 리더보드 부스 레퍼런스 그림 (2026-12-22). 눈 덮인 둥근 지붕, 금 테 초록 간판(글자 없이 빛나는 트리 + 월계수),
  빨강·하양 차양, 1~3위 판(왕관·월계수 숫자·트리·막대), 시상대와 트로피, 레드카펫, 벨벳 줄, 별·선물·스노볼.
- 단위는 스터드. 바닥 가운데가 원점, 정면(광장 쪽)이 -Y, 위가 +Z. half()가 앞 절반을 만들고 z축으로 180도 돌려 뒤를 만든다.
  그림에서 옮긴 자리: x = (그림 x - 835) * 0.02, z = (860 - 그림 y) * 0.0205 (앞으로 나온 것은 원근만큼 줄임).
- 순위 판 막대(BARS)에는 게임에서 이름과 값이 나온다 (src/server/LeaderboardBooth.luau, 자리는 색 표 json의 bars).
- 색마다 물체 하나, 너무 크면 나눈다: Booth2Leaderboard_M<번호>_<색>.
"""
import json
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import booth_kit as K  # noqa: E402
from booth_kit import COLORS, MATERIAL, TRANSPARENCY, T, S, rot_x, rot_y, rot_z  # noqa: E402
import bpy  # noqa: E402
import bmesh  # noqa: E402
from mathutils import Vector  # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT_DIR = os.path.abspath(argv[0] if argv else "assets/models/map")
RENDER = "--render" in argv
NAME = "Booth2Leaderboard"
SOFT = {"LbSnow", "LbGlow", "LbBerry"}  # 둥글기만 한 색: 각을 더 넓게 부드럽게
MAX_MESH_TRIS = 18000  # Roblox 메시 한 개 한도 20,000

OWN = {
    "LbWood": ((122, 70, 44), "Wood"), "LbWoodAlt": ((108, 60, 38), "Wood"), "LbWoodDark": ((78, 42, 28), "Wood"),
    "LbCrate": ((128, 78, 48), "Wood"), "LbCrateDark": ((92, 54, 34), "Wood"),
    "LbSnow": ((244, 246, 255), "Snow"),
    "LbGold": ((246, 188, 62), "Metal"), "LbGoldDark": ((206, 142, 38), "Metal"),
    "LbSilver": ((206, 212, 226), "Metal"), "LbSilverDark": ((150, 156, 176), "Metal"),
    "LbBronze": ((214, 130, 78), "Metal"), "LbBronzeDark": ((160, 88, 50), "Metal"),
    "LbGreen": ((22, 70, 48), None), "LbRow": ((26, 44, 40), None), "LbRowEdge": ((62, 88, 74), None),
    "LbRed": ((196, 30, 42), "Fabric"), "LbRedDark": ((142, 18, 32), "Fabric"), "LbCream": ((255, 240, 216), "Fabric"),
    "LbDrum": ((176, 24, 38), None), "LbCarpet": ((178, 24, 36), "Fabric"), "LbCarpetIn": ((160, 18, 32), "Fabric"),
    "LbLeaf": ((44, 118, 62), "Grass"), "LbLeafLight": ((84, 156, 82), "Grass"),
    "LbTree": ((62, 140, 78), "Grass"), "LbTreeDark": ((40, 110, 66), "Grass"),
    "LbGiftGreen": ((74, 116, 62), None), "LbGiftGold": ((232, 176, 84), None), "LbGiftRed": ((200, 34, 46), None),
    "LbRibbonCream": ((255, 232, 190), None), "LbRibbonRed": ((206, 30, 44), None), "LbRibbonGold": ((250, 200, 96), None),
    "LbBar": ((150, 134, 126), None), "LbBarFill": ((255, 240, 214), None), "LbWhite": ((250, 250, 246), None),
    "LbDigit": ((72, 48, 36), None), "LbIron": ((44, 40, 48), "Metal"), "LbStar": ((255, 224, 116), None),
    "LbGlow": ((255, 214, 130), "Neon"), "LbGlowStar": ((255, 240, 170), "Neon"), "LbGlowGold": ((255, 200, 84), "Neon"),
    "LbGlass": ((226, 238, 255), "Glass"), "LbBerry": ((214, 36, 44), None),
}
for _n, (_c, _m) in OWN.items():
    COLORS[_n] = _c
    if _m:
        MATERIAL[_n] = _m
TRANSPARENCY["LbGlass"] = 0.72

RX, RY = 15.6, 4.3  # 지붕 반쪽 폭, 앞뒤 반쪽
POST_X, POST_Y = 12.9, 2.7
SIGN_Y = -5.55
WALL_Y = -0.2
BOARD_Y = -0.75  # 순위 판 앞면
ROW_Z = (9.95, 8.55, 7.15)
BAR = (-0.25, 4.95, 0.78)  # 막대 x0, x1, 높이
BAR_Y = BOARD_Y - 0.22  # 막대 앞면


class Builder(K.Builder):
    def prism(self, color, outline, y0, y1, matrix=None):
        """booth_kit의 prism과 같되, 오목한 외곽선(트리·숫자 1·간판)도 겹치지 않게 삼각형으로 나눈다."""
        loft(self, color, [[(x, y, z) for x, z in outline] for y in (y0, y1)], matrix=matrix)


def roof_z(x):
    """지붕 밑면 높이."""
    return 12.0 + 3.9 * (1 - min(1.0, abs(x) / RX) ** 1.6)


# ---------------------------------------------------------------- 모양 도우미
def loft(b, color, rings, closed=True, cap0=True, cap1=True, matrix=None):
    """같은 점 수의 고리들을 차례로 잇는다."""
    bm = bmesh.new()
    vs = [[bm.verts.new(p) for p in r] for r in rings]
    n = len(rings[0])
    for i in range(len(rings) - 1):
        for j in range(n if closed else n - 1):
            k = (j + 1) % n
            bm.faces.new((vs[i][j], vs[i][k], vs[i + 1][k], vs[i + 1][j]))
    caps = []
    if closed and cap0:
        caps.append(bm.faces.new(list(reversed(vs[0]))))
    if closed and cap1:
        caps.append(bm.faces.new(vs[-1]))
    if caps:
        bm.normal_update()  # 오목한 면은 법선이 있어야 바르게 나뉜다
        bmesh.ops.triangulate(bm, faces=caps)
    b.merge(color, bm, matrix)
    bm.free()


def lathe(b, color, c, profile, seg=24, matrix=None, wob=None):
    """profile = [(반지름, z)]. wob(i, 각도) -> (반지름 더하기, z 더하기)."""
    rings = []
    for i, (r, z) in enumerate(profile):
        ring = []
        for j in range(seg):
            a = 2 * math.pi * j / seg
            dr, dz = wob(i, a) if wob else (0, 0)
            ring.append(((max(r + dr, 0.002)) * math.cos(a), max(r + dr, 0.002) * math.sin(a), z + dz))
        rings.append(ring)
    loft(b, color, rings, matrix=T(*c) @ (matrix or T(0, 0, 0)))


def tube(b, color, pts, r, seg=8, matrix=None):
    """점들을 잇는 둥근 관. r은 수 또는 r(0~1)."""
    pts = [Vector(p) for p in pts]
    rings = []
    prev = None
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        if prev is None:
            up = Vector((0, 1, 0)) if abs(d.y) < 0.9 else Vector((0, 0, 1))
            u = d.cross(up).normalized()
        else:
            u = (prev - d * prev.dot(d)).normalized()
        prev = u
        v = d.cross(u)
        rr = r(i / (len(pts) - 1)) if callable(r) else r
        rings.append([tuple(p + (u * math.cos(2 * math.pi * k / seg) + v * math.sin(2 * math.pi * k / seg)) * rr) for k in range(seg)])
    loft(b, color, rings, matrix=matrix)


def offset(outline, d):
    """닫힌 외곽선(xz, 반시계)을 안쪽으로 d만큼 옮긴다 (꼭짓점 법선)."""
    n = len(outline)
    area = sum(outline[i][0] * outline[(i + 1) % n][1] - outline[(i + 1) % n][0] * outline[i][1] for i in range(n))
    sg = 1 if area > 0 else -1
    out = []
    for i in range(n):
        p0, p, p1 = Vector(outline[i - 1]), Vector(outline[i]), Vector(outline[(i + 1) % n])
        e0, e1 = (p - p0).normalized(), (p1 - p).normalized()
        n0, n1 = Vector((-e0.y, e0.x)) * sg, Vector((-e1.y, e1.x)) * sg
        m = (n0 + n1)
        m = m.normalized() if m.length > 1e-6 else n0
        k = min(2.0, 1 / max(0.35, m.dot(n0)))
        out.append((p.x + m.x * d * k, p.y + m.y * d * k))
    return out


def rings_at(outline, steps):
    return [[(x, y, z) for x, z in offset(outline, d)] for d, y in steps]


def framed(b, outline, y, w, frame, dark, face, depth=0.3, matrix=None):
    """금 테를 두른 판: 바깥 옆면 -> 둥근 테 -> 안쪽 홈 -> 판. y는 판 앞면, 테는 앞으로 depth."""
    loft(b, frame, rings_at(outline, [(0, y + 0.35), (0, y - depth * 0.55), (w * 0.25, y - depth), (w * 0.7, y - depth), (w, y - depth * 0.45), (w, y + 0.05)]),
         cap1=False, matrix=matrix)
    loft(b, dark, rings_at(outline, [(w * 0.98, y + 0.04), (w * 0.98, y - 0.05), (w * 1.35, y - 0.05), (w * 1.35, y + 0.04)]), cap0=False, cap1=False, matrix=matrix)
    loft(b, face, rings_at(outline, [(w * 0.9, y + 0.1), (w * 0.9, y)]), matrix=matrix)


def smooth_closed(pts, it=2):
    """모서리 깎기(Chaikin)."""
    for _ in range(it):
        out = []
        for i in range(len(pts)):
            a, c = pts[i], pts[(i + 1) % len(pts)]
            out.append((a[0] * 0.75 + c[0] * 0.25, a[1] * 0.75 + c[1] * 0.25))
            out.append((a[0] * 0.25 + c[0] * 0.75, a[1] * 0.25 + c[1] * 0.75))
        pts = out
    return pts


def bevel_box(b, color, lo, hi, r=0.06, matrix=None):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    size = [hi[i] - lo[i] for i in range(3)]
    for v in bm.verts:
        v.co = Vector([(lo[i] + hi[i]) / 2 + v.co[i] * size[i] for i in range(3)])
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=min(r, min(size) * 0.45), segments=1, affect="EDGES")
    b.merge(color, bm, matrix)
    bm.free()


def ribbon(b, color, path, half_w, t, matrix=None):
    """xz 평면 경로를 따라 y로 half_w만큼 넓은 띠 (두께 t). half_w는 수 또는 half_w(0~1)."""
    n = len(path)
    rings = []
    for i, (x, z) in enumerate(path):
        x0, z0 = path[max(i - 1, 0)]
        x1, z1 = path[min(i + 1, n - 1)]
        d = Vector((x1 - x0, z1 - z0)).normalized()
        nx, nz = -d.y * t / 2, d.x * t / 2
        w = half_w(i / (n - 1)) if callable(half_w) else half_w
        rings.append([(x - nx, -w, z - nz), (x + nx, -w, z + nz), (x + nx, w, z + nz), (x - nx, w, z - nz)])
    loft(b, color, rings, matrix=matrix)


def bow(b, c, s, color="LbRed", dark="LbRedDark", tails=True, facing=0.0):
    """입체 리본: 고리 둘 + 매듭 + 꼬리 둘. s는 고리 하나의 길이."""
    m = T(*c) @ rot_z(facing)
    for sx in (-1, 1):
        path = []
        for i in range(15):
            a = 2 * math.pi * i / 14
            k = (1 - math.cos(a)) / 2
            path.append((sx * s * k * 1.0, s * (0.16 * k + 0.42 * math.sin(a) * (0.35 + 0.65 * k))))
        ribbon(b, color, path, lambda t: s * (0.13 + 0.17 * math.sin(math.pi * t)), 0.07 * s, m)
        # 고리 안쪽 어두운 면
        inner = [(x * 0.93 + sx * 0.03 * s, z * 0.8 + 0.02 * s) for x, z in path[1:-1]]
        b.prism(dark, inner, 0.0, s * 0.05, m)
        if tails:
            tail = [(0, 0.05), (sx * 0.24, 0.0), (sx * 0.46, -0.55), (sx * 0.62, -1.15), (sx * 0.4, -1.02), (sx * 0.2, -1.24), (sx * 0.12, -0.55)]
            b.prism(color, [(x * s, z * s) for x, z in tail], -0.05 * s, 0.05 * s, m @ T(0, 0.02 * s, 0))
    b.sphere(dark, (0, 0, 0), 0.2 * s, seg=10, rings=7, scale=(1.0, 1.1, 1.05), matrix=m @ T(0, -0.1 * s, 0.02 * s))


def leaf(b, color, p, d, length, w, t=0.05, normal=None):
    """길쭉한 잎 하나 (양 끝이 뾰족한 마름모꼴, 삼각형 8개)."""
    p, d = Vector(p), Vector(d).normalized()
    nrm = Vector(normal or (0, -1, 0))
    u = d.cross(nrm)
    u = u.normalized() if u.length > 0.05 else Vector((1, 0, 0))
    v = u.cross(d).normalized()
    mid = p + d * length * 0.45
    vs = [p, mid + u * w / 2, mid + v * t, mid - u * w / 2, mid - v * t, p + d * length]
    b.add(color, [tuple(q) for q in vs],
          [(0, 1, 2), (0, 2, 3), (0, 3, 4), (0, 4, 1), (5, 2, 1), (5, 3, 2), (5, 4, 3), (5, 1, 4)])


def laurel(b, color, c, h, sx, y, n=6, leaf_w=0.34):
    """월계수 가지 한쪽: 아래 가운데에서 위 바깥으로 굽은 줄기 + 잎 쌍. c = 가지 가운데 (x, z)."""
    pts = []
    for i in range(11):
        t = i / 10
        a = math.radians(-78 + 128 * t)
        pts.append((c[0] + sx * (math.cos(a) - 0.72) * h * 0.52, y, c[1] + math.sin(a) * h * 0.55 + 0.05 * h))
    tube(b, color, pts, lambda t: h * (0.022 - 0.01 * t), seg=5)
    for i in range(n):
        t = (i + 0.6) / n
        k = min(9, int(t * 10))
        p = Vector(pts[k]).lerp(Vector(pts[k + 1]), t * 10 - k)
        d = (Vector(pts[k + 1]) - Vector(pts[k])).normalized()
        side = Vector((d.z, 0, -d.x))
        ll = h * (0.27 - 0.07 * t)
        for sg in (-1, 1):
            leaf(b, color, p, d * 0.85 + side * sg * 0.75, ll * 1.12, ll * leaf_w * 1.75, t=ll * 0.13)
    leaf(b, color, pts[-1], Vector(pts[-1]) - Vector(pts[-2]), h * 0.2, h * 0.08, t=h * 0.03)


def tree_outline(s, cx=0.0, cz=0.0, trunk=True):
    """세 단 트리 아이콘. s = 전체 높이, (cx, cz) = 바닥 가운데."""
    half = [(0.0, 1.0), (0.21, 0.72), (0.13, 0.72), (0.31, 0.45), (0.2, 0.45), (0.42, 0.14)]
    half += [(0.08, 0.14), (0.08, 0.0)] if trunk else []
    pts = half + [(-x, z) for x, z in reversed(half) if x > 0]
    return [(cx + x * s, cz + z * s) for x, z in pts]


def tree_icon(b, color, cx, cz, s, y, d=0.06):
    b.prism(color, tree_outline(s, cx, cz), y - d, y + 0.02)


def glow_star(b, c, r, depth, tilt=0.0):
    """통통한 빛나는 별: 밝은 테(Neon) + 각진 앞뒤 면."""
    m = T(*c) @ rot_y(tilt)
    out = K.star_outline(r, 0.5)
    out = smooth_closed(out, 1)
    loft(b, "LbGlowStar", rings_at(out, [(r * 0.1, depth), (0, depth * 0.6), (0, -depth * 0.6), (r * 0.1, -depth), (r * 0.17, -depth * 0.8)]), cap1=False, matrix=m)
    inner = [(x * 1.0, z * 1.0) for x, z in K.star_outline(r * 0.8, 0.5)]
    for sg in (-1, 1):
        verts = [tuple(m @ Vector((x, sg * depth * 0.8, z))) for x, z in inner] + [tuple(m @ Vector((0, sg * depth * 1.75, 0)))]
        n = len(inner)
        b.add("LbStar", verts, [(i, (i + 1) % n, n) for i in range(n)])


def bulb(b, c, r=0.2, color="LbGlow"):
    b.sphere(color, c, r, seg=8, rings=6)


def snow_mound(b, c, r, h, seed, seg=22):
    """둥근 눈 언덕 (바닥에 붙는다)."""
    rnd = random.Random(seed)
    ph = [rnd.uniform(0, 6.28) for _ in range(3)]
    prof = [(1.0, -0.12), (0.97, 0.12), (0.86, 0.42), (0.68, 0.7), (0.45, 0.89), (0.2, 0.98), (0.0, 1.0)]
    lathe(b, "LbSnow", c, [(p * r, z * h) for p, z in prof], seg=seg,
          wob=lambda i, a: (prof[i][0] * r * (0.1 * math.sin(2 * a + ph[0]) + 0.05 * math.sin(3 * a + ph[1])), 0))


def snow_strip(b, pts, half_y, h, seed, drip=0.25, y0=0.0, freq=2.6):
    """외곽선(x, z 점들) 위에 얹힌 통통한 눈 띠. half_y = 앞뒤 반쪽, h = 두께, drip = 앞뒤로 흘러내린 물결."""
    rnd = random.Random(seed)
    ph = [rnd.uniform(0, 6.28) for _ in range(6)]
    cum = [0.0]
    for i in range(1, len(pts)):
        cum.append(cum[-1] + math.dist(pts[i], pts[i - 1]))
    total = cum[-1]
    n = max(8, int(total / 0.3))
    nseg = 20
    rings = []
    for i in range(n + 1):
        s = total * i / n
        k = max(1, next((q for q in range(1, len(cum)) if cum[q] >= s - 1e-9), len(cum) - 1))
        t = (s - cum[k - 1]) / max(1e-9, cum[k] - cum[k - 1])
        x = pts[k - 1][0] + (pts[k][0] - pts[k - 1][0]) * t
        z = pts[k - 1][1] + (pts[k][1] - pts[k - 1][1]) * t
        dx, dz = pts[k][0] - pts[k - 1][0], pts[k][1] - pts[k - 1][1]
        ln = math.hypot(dx, dz)
        nx, nz = -dz / ln, dx / ln
        if nz < 0:
            nx, nz = -nx, -nz
        nx *= 0.45  # 가파른 곳에서도 눈은 위로 쌓인다
        end = min(1.0, min(s, total - s) / (h * 1.1))
        cap = math.sqrt(max(0.0, 1 - (1 - end) ** 2))
        lump = 1 + 0.2 * math.sin(s * 1.25 + ph[0]) + 0.12 * math.sin(s * 2.3 + ph[1])
        ring = []
        for j in range(nseg):
            a = 2 * math.pi * j / nseg
            ca, sa = math.cos(a), math.sin(a)
            yy = math.copysign(abs(ca) ** 0.55, ca)
            zz = math.copysign(abs(sa) ** 0.8, sa)
            side = ph[2] if ca < 0 else ph[3]
            wave = 0.5 + 0.5 * math.sin(s * freq + side + 0.8 * math.sin(s * 0.9 + side))
            up = h * 0.62 * lump * (zz if zz > 0 else zz * 0.55)
            hang_ = -drip * (0.25 + wave) * (abs(yy) ** 6) * (1 if zz <= 0.35 else 0.35)
            yv = yy * (half_y + 0.12 * lump + 0.1 * wave) * (0.35 + 0.65 * cap)
            q = (up + h * 0.3) * (0.1 + 0.9 * cap) + hang_ * cap
            ring.append((x + nx * q, y0 + yv, z + nz * q))
        rings.append(ring)
    loft(b, "LbSnow", rings)


# ---------------------------------------------------------------- 지붕·기둥·벽 (앞뒤 같이 쓰는 것)
def structure(b):
    # 벽: 세로 판자 (앞뒤 양면)
    n = 26
    w = 2 * 12.5 / n
    for i in range(n):
        x0 = -12.5 + i * w
        xm = x0 + w / 2
        bevel_box(b, "LbWood" if i % 2 else "LbWoodAlt", (x0 + 0.02, WALL_Y, 0), (x0 + w - 0.02, -WALL_Y, roof_z(xm) - 0.05), 0.07)
    b.box("LbWoodDark", (-12.5, WALL_Y + 0.08, 0), (12.5, -WALL_Y - 0.08, 12.0))
    # 기둥 네 개 + 받침 + 벽 끝 기둥
    for sx in (-1, 1):
        for sy in (-1, 1):
            x, y = sx * POST_X, sy * POST_Y
            bevel_box(b, "LbWood", (x - 0.72, y - 0.72, 0), (x + 0.72, y + 0.72, roof_z(x) + 0.1), 0.1)
            bevel_box(b, "LbWoodDark", (x - 0.88, y - 0.88, 0), (x + 0.88, y + 0.88, 0.7), 0.1)
            bevel_box(b, "LbWoodDark", (x - 0.86, y - 0.86, 11.0), (x + 0.86, y + 0.86, 11.5), 0.08)
            # 안쪽 버팀목
            tube(b, "LbWoodDark", [(x - sx * 0.6, y, 9.3), (x - sx * 2.6, y, 11.6)], 0.26, seg=4)
        bevel_box(b, "LbWoodDark", (sx * 10.75 - 0.4, -0.5, 0), (sx * 10.75 + 0.4, 0.5, roof_z(10.75)), 0.08)
        bevel_box(b, "LbWoodDark", (sx * POST_X - 0.35, -RY + 0.3, 11.5), (sx * POST_X + 0.35, RY - 0.3, 12.1), 0.08)
    for sy in (-1, 1):
        bevel_box(b, "LbWoodDark", (-13.9, sy * POST_Y - 0.4, 11.45), (13.9, sy * POST_Y + 0.4, 12.15), 0.08)
    # 지붕 판 (굽은 널) + 앞뒤 끝 테
    xs = [-RX + 2 * RX * i / 40 for i in range(41)]
    for color, y0, y1, dn, up in (("LbWood", -RY, RY, 0.0, 0.45), ("LbWoodDark", -RY - 0.15, -RY + 0.2, -0.28, 0.5), ("LbWoodDark", RY - 0.2, RY + 0.15, -0.28, 0.5)):
        rings = [[(x, y0, roof_z(x) + dn), (x, y1, roof_z(x) + dn), (x, y1, roof_z(x) + up), (x, y0, roof_z(x) + up)] for x in xs]
        loft(b, color, rings)
    # 지붕 눈: 두껍고 둥글게
    snow_strip(b, [(x * 1.035, roof_z(x) + 0.42) for x in xs], RY + 0.5, 1.75, 5, drip=0.75, freq=2.2)
    # 간판 뒤로 한 단 더 높이 쌓인 눈
    snow_strip(b, [(x * 0.5, roof_z(x * 0.5) + 1.25 - 0.45 * (1 - abs(x) / RX)) for x in xs], RY + 0.42, 1.35, 12, drip=0.35, freq=2.0)


# ---------------------------------------------------------------- 간판
def sign(b):
    half = [(0.0, 17.75), (1.0, 17.6), (1.75, 17.1), (2.1, 16.55), (2.6, 16.35), (3.7, 16.2), (4.6, 16.1), (5.15, 15.9), (5.35, 15.4), (5.15, 14.95),
            (5.45, 14.6), (5.55, 14.1), (5.4, 13.5), (4.9, 13.3)]
    right = half + [(2.5, 13.3)]
    pts = right + [(-x, z) for x, z in reversed(right[1:])]
    out = [(x * 1.06, z) for x, z in smooth_closed(pts, 2)]
    y = SIGN_Y
    b.prism("LbWoodDark", offset(out, 0.2), y + 0.3, y + 1.3)
    framed(b, out, y, 0.3, "LbGold", "LbGoldDark", "LbGreen", 0.3)
    # 빛나는 트리: 밝은 테 + 금 면 + 별
    t_out = tree_outline(2.45, 0, 13.85)
    loft(b, "LbGlowStar", rings_at(t_out, [(-0.09, y + 0.02), (-0.09, y - 0.22), (0.04, y - 0.22)]))
    loft(b, "LbStar", rings_at(t_out, [(0.045, y - 0.2), (0.045, y - 0.27), (0.12, y - 0.31)]))
    K.star3d(b, (0, y - 0.18, 16.62), 0.46, 0.2, "LbGlowStar")
    for z0, w in ((14.6, 0.62), (15.32, 0.42)):  # 트리 위 전구 줄 무늬
        tube(b, "LbGlowGold", [(-w, y - 0.31, z0 + 0.13), (-w * 0.3, y - 0.33, z0 - 0.02), (w * 0.4, y - 0.33, z0 + 0.03), (w, y - 0.31, z0 + 0.2)], 0.035, seg=5)
    for sx in (-1, 1):
        laurel(b, "LbGlowGold", (sx * 1.95, 14.95), 1.95, sx, y - 0.1, n=6)
        # 모서리 작은 금 무늬
        for (cx, cz, a) in ((4.75, 13.85, 2.4), (4.5, 15.5, -2.3)):
            for da in (-0.6, 0, 0.6):
                leaf(b, "LbGoldDark", (sx * cx, y - 0.03, cz), (sx * math.cos(a + da), 0, math.sin(a + da)), 0.3, 0.1, 0.03)
        # 테 위 전구
        for bx, bz in ((5.65, 14.1), (4.75, 15.95)):
            bulb(b, (sx * bx, y - 0.36, bz), 0.2)
    # 간판 위 눈 (가운데 둥근 곳 + 어깨)
    top = [p for p in out if p[1] > 15.75]
    top.sort(key=lambda p: p[0])
    snow_strip(b, [(x, z + 0.02) for x, z in top], 0.62, 0.8, 9, drip=0.12, y0=y + 0.46)
    for sx in (-1, 1):
        bow(b, (sx * 6.75, y - 0.3, 15.25), 1.05)
        b.sphere("LbGold", (sx * 6.75, y - 0.57, 15.28), 0.23, seg=10, rings=7)


def garland(b, pts, seed, r=0.42, step=0.2, leaves=6):
    """솔잎 가랜드: 가느다란 잎 뭉치."""
    rnd = random.Random(seed)
    path = [Vector(p) for p in pts]
    lens = [(path[i + 1] - path[i]).length for i in range(len(path) - 1)]
    total = sum(lens)
    for i in range(int(total / step) + 1):
        d = min(total, i * step)
        k = 0
        while k < len(lens) - 1 and d > lens[k]:
            d -= lens[k]
            k += 1
        p = path[k].lerp(path[k + 1], min(1.0, d / lens[k]))
        fwd = (path[k + 1] - path[k]).normalized()
        for _ in range(leaves):
            a = rnd.uniform(0, 2 * math.pi)
            side = Vector((0, math.cos(a), math.sin(a)))
            if side.y > 0.5:
                side.y *= -1
            leaf(b, "LbLeaf" if rnd.random() < 0.62 else "LbLeafLight", p, side + fwd * rnd.uniform(-0.9, 0.9), r * rnd.uniform(1.0, 1.5), r * 0.36, r * 0.1,
                 normal=(rnd.uniform(-0.5, 0.5), -1, rnd.uniform(-0.5, 0.5)))


def roof_garland(b):
    y = -RY - 0.55
    for sx in (-1, 1):
        pts = [(sx * x, y, roof_z(x) - 0.3 - 0.12 * math.sin((x - 5) * 1.3)) for x in [5.2 + 0.6 * i for i in range(18)] if x < 15.4]
        garland(b, pts, seed=31 + sx, r=0.55, leaves=8)
        for x, dz in ((13.6, -0.45), (10.3, -0.3), (7.7, -0.5)):  # 큰 전구 세 개씩
            bulb(b, (sx * x, y - 0.5, roof_z(x) + dz), 0.31)
            b.cylinder("LbGoldDark", (sx * x, y - 0.45, roof_z(x) + dz + 0.24), (sx * x, y - 0.4, roof_z(x) + dz + 0.46), 0.13, seg=8)
        x = 12.05  # 열매 + 금 방울 + 호랑가시 잎
        z = roof_z(x) - 0.4
        for dx, dz, r, c in ((-0.2, 0.18, 0.2, "LbBerry"), (0.2, 0.22, 0.2, "LbBerry"), (0.0, 0.42, 0.18, "LbBerry"), (0.0, -0.18, 0.29, "LbGold"), (0.42, -0.1, 0.16, "LbBerry")):
            b.sphere(c, (sx * (x + dx), y - 0.55, z + dz), r, seg=10, rings=7)
        for a in (0.5, 2.6, 3.9, 5.5):
            leaf(b, "LbLeafLight", (sx * x, y - 0.42, z), (math.cos(a), -0.2, math.sin(a)), 0.75, 0.3, 0.06)
        x = 9.0
        for dx, dz in ((0, 0), (0.24, 0.12)):
            b.sphere("LbBerry", (sx * (x + dx), y - 0.45, roof_z(x) - 0.45 + dz), 0.15, seg=8, rings=6)


# ---------------------------------------------------------------- 차양
def awning(b):
    stripes, x_max = 12, 11.7
    y0, z0, y1, z1 = SIGN_Y + 0.55, 13.25, -6.9, 12.05
    sw = 2 * x_max / stripes
    for i in range(stripes):
        color = "LbRed" if i % 2 == 0 else "LbCream"
        xa = -x_max + sw * i
        rings = []
        nu = 6
        for j in range(9):
            t = j / 8
            y = y0 + (y1 - y0) * t
            z = z0 + (z1 - z0) * t + 0.2 * math.sin(math.pi * t)
            top = [(xa + sw * u / nu, y, z + 0.1 * math.sin(math.pi * u / nu)) for u in range(nu + 1)]
            rings.append(top + [(x, y + 0.03, zz - 0.14) for x, y, zz in reversed(top)])
        loft(b, color, rings)
        flap = [(xa, z1 + 0.02), (xa, z1 - 0.3)]
        for s in range(1, 14):
            a = math.pi + math.pi * s / 14
            flap.append((xa + sw / 2 + math.cos(a) * sw / 2, z1 - 0.3 + math.sin(a) * sw * 0.3))
        flap += [(xa + sw, z1 - 0.3), (xa + sw, z1 + 0.02)]
        b.prism(color, flap, y1 - 0.09, y1 + 0.07)
        # 자락 끝 금 실
        edge = [(x, y1 - 0.1, z - 0.02) for x, z in flap[1:-1]]
        tube(b, "LbGold", edge, 0.035, seg=5)
    tube(b, "LbGold", [(-x_max - 0.1, y1 - 0.1, z1 - 0.02), (x_max + 0.1, y1 - 0.1, z1 - 0.02)], 0.055, seg=6)
    tube(b, "LbGold", [(-x_max - 0.2, y0, z0 + 0.05), (x_max + 0.2, y0, z0 + 0.05)], 0.09, seg=6)
    for sx in (-1, 1):  # 옆 받침대
        tube(b, "LbGoldDark", [(sx * (x_max + 0.05), y0 + 0.2, z0), (sx * (x_max + 0.05), y1, z1 - 0.05)], 0.07, seg=6)
        tube(b, "LbIron", [(sx * (x_max - 0.1), -POST_Y - 0.6, 11.2), (sx * (x_max - 0.1), y1 + 0.2, z1 - 0.1)], 0.06, seg=6)
    for x in (-5.2, -2.2, 2.2, 5.2):  # 차양 밑 큰 전구
        b.cylinder("LbGoldDark", (x, y1 + 0.25, z1 - 0.65), (x, y1 + 0.25, z1 - 0.1), 0.09, seg=8)
        bulb(b, (x, y1 + 0.2, z1 - 0.85), 0.27)


# ---------------------------------------------------------------- 순위 판
def crown(b, color, dark, c, w, y):
    x, z = c
    pts = [(-0.42, 0.0), (0.42, 0.0), (0.5, 0.52), (0.25, 0.27), (0.0, 0.66), (-0.25, 0.27), (-0.5, 0.52)]
    b.prism(color, [(x + px * w, z + pz * w) for px, pz in pts], y - 0.12, y + 0.02)
    b.prism(dark, [(x - 0.42 * w, z + 0.06 * w), (x + 0.42 * w, z + 0.06 * w), (x + 0.43 * w, z + 0.14 * w), (x - 0.43 * w, z + 0.14 * w)], y - 0.15, y)
    for px, pz in ((0.5, 0.56), (0.0, 0.72), (-0.5, 0.56)):
        b.sphere(color, (x + px * w, y - 0.06, z + pz * w), 0.075 * w, seg=8, rings=6)


def digit(b, n, cx, cz, h, y, color, d=0.08):
    """숫자. 1은 시안처럼 받침이 있는 모양으로 직접 그리고, 2·3은 글꼴로."""
    if n == 1:
        pts = [(-0.27, 0.0), (0.27, 0.0), (0.27, 0.13), (0.13, 0.17), (0.13, 1.0), (-0.02, 1.0), (-0.3, 0.84), (-0.3, 0.7), (-0.11, 0.76), (-0.11, 0.17), (-0.27, 0.13)]
        b.prism(color, [(cx + x * h, cz - h / 2 + z * h) for x, z in pts], y - d, y + 0.02)
        return
    bm = K.text_mesh(str(n), 1.0, 0.5)
    x0, x1, y0, y1 = K.bm_bounds(bm)
    k = h / (y1 - y0)
    m = T(cx, y - d / 2 + 0.01, cz) @ rot_x(math.pi / 2) @ S(k * 1.05, k, d + 0.02) @ T(-(x0 + x1) / 2, -(y0 + y1) / 2, 0)
    b.merge(color, bm, m)
    bm.free()


def ring_disc(b, color, cx, cz, r, w, y, d=0.1, face=None, seg=28):
    circ = K.circle_outline(r, cx, cz, seg)
    loft(b, color, rings_at(circ, [(0, y + 0.03), (0, y - d * 0.6), (w * 0.3, y - d), (w * 0.8, y - d), (w, y - d * 0.5), (w, y + 0.03)]), cap0=False, cap1=False)
    if face:
        b.prism(face, K.circle_outline(r - w * 0.9, cx, cz, seg), y - d * 0.35, y + 0.03)


METALS = (("LbGold", "LbGoldDark"), ("LbSilver", "LbSilverDark"), ("LbBronze", "LbBronzeDark"))


def board(b):
    x0, z0, x1, z1, r = 6.95, 5.75, 6.95, 11.4, 0.95
    pts = []
    for cx, cz, a0 in ((x1, z0, 180), (x1, z1, 270), (-x0, z1, 0), (-x0, z0, 90)):  # 네 모서리 안으로 둥글게 파냄
        arc = [(cx + r * math.cos(math.radians(a0 - 90 * i / 8)), cz + r * math.sin(math.radians(a0 - 90 * i / 8))) for i in range(9)]
        pts += arc
    y = BOARD_Y
    b.prism("LbWoodDark", offset(pts, 0.15), y + 0.3, WALL_Y)
    framed(b, pts, y, 0.26, "LbGold", "LbGoldDark", "LbGreen", 0.3)
    for sx in (-1, 1):  # 모서리 금 무늬
        for sz, cz in ((1, 10.35), (-1, 6.8)):
            for a in (0.2, 0.8, 1.4):
                leaf(b, "LbGoldDark", (sx * 6.05, y - 0.03, cz), (-sx * math.cos(a), 0, sz * math.sin(a)), 0.38, 0.11, 0.03)
            b.sphere("LbGoldDark", (sx * 6.05, y - 0.03, cz), 0.07, seg=6, rings=4)
    for i, z in enumerate(ROW_Z):
        col, dark = METALS[i]
        row = smooth_closed([(-4.5, z - 0.62), (5.6, z - 0.62), (5.6, z + 0.62), (-4.5, z + 0.62)], 0)
        rr = []
        for cx, cz, a0 in ((5.4, z - 0.42, -90), (5.4, z + 0.42, 0), (-4.3, z + 0.42, 90), (-4.3, z - 0.42, 180)):
            rr += [(cx + 0.2 * math.cos(math.radians(a0 + 30 * k)), cz + 0.2 * math.sin(math.radians(a0 + 30 * k))) for k in range(4)]
        loft(b, "LbRowEdge", rings_at(rr, [(0, y + 0.02), (0, y - 0.09), (0.05, y - 0.09), (0.05, y)]), cap0=False, cap1=False)
        b.prism("LbRow", offset(rr, 0.04), y - 0.05, y + 0.02)
        crown(b, col, dark, (-5.3, z + 0.0), 0.86, y)
        bevel_box(b, dark, (-5.85, y - 0.05, z - 0.3), (-4.75, y + 0.02, z - 0.25), 0.01)
        ring_disc(b, col, -3.0, z, 0.5, 0.09, y - 0.05, 0.1)
        digit(b, i + 1, -3.0, z, 0.56, y - 0.05, "LbWhite", 0.07)
        for sx in (-1, 1):
            laurel(b, col, (-3.0 + sx * 0.72, z - 0.02), 0.95, sx, y - 0.1, n=5)
        tree_icon(b, "LbWhite", -1.08, z - 0.5, 1.02, y - 0.05, 0.08)
        # 막대: 어두운 바탕 + 밝은 앞부분
        bx0, bx1, bh = BAR
        bevel_box(b, "LbBar", (bx0, BAR_Y + 0.05, z - bh / 2), (bx1, y, z + bh / 2), 0.05)
        bevel_box(b, "LbBarFill", (bx0 + 0.05, BAR_Y + 0.01, z - bh / 2 + 0.05), (bx0 + (bx1 - bx0) * 0.47, y, z + bh / 2 - 0.05), 0.04)


# ---------------------------------------------------------------- 걸린 것
def pennant(b, sx):
    """금 막대에 건 빨간 걸개 + 금 트리."""
    x, y, top = sx * 10.45, -3.75, 11.0
    tube(b, "LbGold", [(x - 1.35, y, top + 0.1), (x + 1.35, y, top + 0.1)], 0.09, seg=8)
    for s in (-1, 1):
        b.sphere("LbGold", (x + s * 1.4, y, top + 0.1), 0.17, seg=8, rings=6)
        tube(b, "LbGoldDark", [(x + s * 1.0, y, top + 0.1), (x + s * 1.0, y + 0.2, 11.6)], 0.035, seg=5)
    out = [(-0.95, top), (-0.95, top - 2.85), (0, top - 2.2), (0.95, top - 2.85), (0.95, top)]
    out = [(x + px, pz) for px, pz in out]
    loft(b, "LbGold", rings_at(out, [(0, y + 0.08), (0, y - 0.1), (0.1, y - 0.1), (0.1, y)]), cap1=False)
    b.prism("LbRed", offset(out, 0.08), y - 0.06, y + 0.05)
    tree_icon(b, "LbGold", x, top - 1.95, 1.5, y - 0.06, 0.07)
    for s in (-1, 1):
        b.cylinder("LbGold", (x + s * 0.95, y, top - 2.85), (x + s * 0.95, y, top - 3.1), 0.05, seg=6, r2=0.02)


def flake(b, sx):
    """빛나는 눈꽃 (실에 매달림)."""
    x, y, z, r = sx * 7.95, -3.9, 9.9, 0.82
    tube(b, "LbGold", [(x, y, z + r), (x, y, 12.2)], 0.025, seg=5)
    m = T(x, y, z)
    for k in range(6):
        rm = m @ rot_y(math.pi * k / 3)
        bevel_box(b, "LbGlow", (-0.055, -0.07, 0.0), (0.055, 0.07, r), 0.02, rm)
        for d, ln in ((0.42, 0.3), (0.66, 0.2)):
            for s in (-1, 1):
                b.box("LbGlow", (-0.04, -0.06, 0), (0.04, 0.06, ln * r * 1.25), rm @ T(0, 0, d * r) @ rot_y(s * 0.9))
    b.prism("LbGlowStar", K.circle_outline(0.17, 0, 0, 6), -0.1, 0.1, m)


def lantern(b, sx):
    """기둥 바깥 무쇠 등: 굽은 팔 + 지붕 + 위가 넓은 유리."""
    x, y = sx * 14.4, -POST_Y - 0.4
    px = sx * (POST_X + 0.7)
    bevel_box(b, "LbIron", (min(px, px + sx * 0.12), y - 0.2, 10.4), (max(px, px + sx * 0.12), y + 0.2, 11.9), 0.03)
    tube(b, "LbIron", [(px, y, 10.7), (px + sx * 0.25, y, 11.35), (px + sx * 0.55, y, 11.6), (x, y, 11.5), (x + sx * 0.12, y, 11.25), (x, y, 11.1)], 0.075, seg=6)
    tube(b, "LbIron", [(px, y, 11.6), (px + sx * 0.3, y, 11.68), (px + sx * 0.55, y, 11.6)], 0.05, seg=5)
    m = T(x, y, 0) @ rot_z(math.pi / 4)
    q = math.sqrt(2)
    lathe(b, "LbIron", (0, 0, 0), [(0.02, 11.15), (0.13, 11.05), (0.13, 10.85), (0.3, 10.75), (0.42, 10.6), (0.92, 10.2), (1.0, 10.05), (0.85, 9.98)], seg=4, matrix=m)
    lathe(b, "LbGlow", (0, 0, 0), [(0.52, 8.2), (0.72, 9.98)], seg=4, matrix=m)
    for i in range(4):
        a = math.pi / 4 + i * math.pi / 2
        for t in (1.0,):
            tube(b, "LbIron", [(x + 0.56 * math.cos(a), y + 0.56 * math.sin(a), 8.15), (x + 0.77 * math.cos(a), y + 0.77 * math.sin(a), 10.02)], 0.06, seg=4)
        a2 = i * math.pi / 2
        tube(b, "LbIron", [(x + 0.4 * math.cos(a2), y + 0.4 * math.sin(a2), 8.15), (x + 0.54 * math.cos(a2), y + 0.54 * math.sin(a2), 10.02)], 0.03, seg=4)
    lathe(b, "LbIron", (0, 0, 0), [(0.4, 7.8), (0.62, 7.95), (0.72, 8.1), (0.62, 8.22)], seg=4, matrix=m)
    lathe(b, "LbIron", (x, y, 0), [(0.02, 7.45), (0.12, 7.6), (0.3, 7.82)], seg=8)


# ---------------------------------------------------------------- 트리·선물·상자
def xmas_tree(b, c, h, r, seed, star=True, gold=0.13, detail=1.0):
    """눈 쌓인 풍성한 트리: 처진 가지 잎 뭉치를 단마다 두르고, 가지 끝에 눈 덩이와 금·빨강 방울."""
    rnd = random.Random(seed)
    x, y, z = c
    b.cylinder("LbWoodDark", (x, y, z), (x, y, z + h * 0.2), r * 0.2, seg=8)
    layers = 6
    for i in range(layers):
        t = i / layers
        zb = z + h * (0.1 + 0.8 * t)
        zt = zb + h * (0.32 - 0.12 * t)
        rr = r * (1 - 0.8 * t ** 1.1)
        n = max(6, 12 - i)
        for sub, (kr, dz0, col) in enumerate(((1.0, 0.0, "LbTreeDark"), (0.84, 0.055, "LbTree"))):  # 단마다 겹친 치마 둘
            rot = rnd.uniform(0, 6.28)
            rings = [[], [], [], []]
            for j in range(3 * n):
                a = rot + 2 * math.pi * j / (3 * n)
                tipk = (1.04, 0.86, 0.86)[j % 3] * rnd.uniform(0.95, 1.05)
                dz = (-0.05 * h * (1 - 0.45 * t)) if j % 3 == 0 else 0.0
                for q, (k, zz) in enumerate(((0.35, zb + 0.03 * h), (tipk, zb + dz), (0.62, zb + (zt - zb) * 0.36), (0.02, zt))):
                    rad = rr * kr * k
                    rings[q].append((x + math.cos(a) * rad, y + math.sin(a) * rad, zz + dz0 * h))
            loft(b, col, rings)
            if sub == 0:
                for j in range(n):
                    a = rot + 2 * math.pi * j / n
                    if (j + i) % 2 == 0 and i < layers - 1:
                        b.sphere("LbSnow", (x + math.cos(a) * rr * 0.83, y + math.sin(a) * rr * 0.83, zb + 0.022 * h), max(0.1 * r, rr * 0.3), seg=8, rings=6,
                                 scale=(1.25, rnd.uniform(1.0, 1.45), 0.5), matrix=rot_z(a) @ rot_y(0.45))
                    else:
                        b.sphere("LbGold" if (i + j) % 4 else "LbBerry", (x + math.cos(a) * rr * 0.98, y + math.sin(a) * rr * 0.98, zb - 0.035 * h), gold, seg=6, rings=5)
                    if rnd.random() < 0.5:
                        a2 = a + math.pi / n
                        b.sphere("LbGlow", (x + math.cos(a2) * rr * 0.86, y + math.sin(a2) * rr * 0.86, zb + 0.035 * h), gold * 0.55, seg=5, rings=4)
    # 꼭대기 눈 모자
    lathe(b, "LbSnow", (x, y, z + h * 1.045), [(r * 0.17, -0.085 * h), (r * 0.19, -0.075 * h), (r * 0.13, -0.03 * h), (r * 0.06, 0.005 * h), (0.0, 0.015 * h)], seg=12,
          wob=lambda q, a: (0, -0.03 * h * (0.5 + 0.5 * math.sin(4 * a)) if q < 2 else 0))
    if star:
        K.star3d(b, (x, y, z + h * 1.13), h * 0.1, h * 0.045, "LbGlowGold")


def gift(b, c, size, box, rib, lid=None, rot=0.0, bow_s=None):
    """뚜껑 있는 선물 상자 + 십자 띠 + 입체 리본."""
    sx, sy, sz = size
    m = T(*c) @ rot_z(rot)
    lid = lid or box
    lh = min(0.42, sz * 0.26)
    bevel_box(b, box, (-sx / 2, -sy / 2, 0), (sx / 2, sy / 2, sz - lh * 0.6), 0.06, m)
    bevel_box(b, lid, (-sx / 2 - 0.08, -sy / 2 - 0.08, sz - lh), (sx / 2 + 0.08, sy / 2 + 0.08, sz), 0.07, m)
    w = min(sx, sy) * 0.1
    for a, bb in ((w, None), (None, w)):
        hx, hy = (a, sy / 2) if a else (sx / 2, bb)
        ex, ey = (0, 0.03) if a else (0.03, 0)
        b.box(rib, (-hx - ex, -hy - ey, 0), (hx + ex, hy + ey, sz - lh), m)
        ex, ey = (0, 0.115) if a else (0.115, 0)
        b.box(rib, (-hx - ex, -hy - ey, sz - lh - 0.02), (hx + ex, hy + ey, sz + 0.035), m)
    s = bow_s or min(sx, sy) * 0.46
    p = m @ Vector((0, 0, sz + 0.16 * s))
    bow(b, tuple(p), s, rib, rib, tails=False, facing=rot)


def crate(b, c, size, rot=0.0):
    """나무 상자: 판자 + 테두리 + 앞뒤 대각선 널."""
    sx, sy, sz = size
    m = T(*c) @ rot_z(rot)
    t = 0.24
    b.box("LbCrate", (-sx / 2 + 0.1, -sy / 2 + 0.1, 0.05), (sx / 2 - 0.1, sy / 2 - 0.1, sz - 0.12), m)
    n = 4
    for i in range(n):  # 윗판 널
        x0 = -sx / 2 + sx * i / n
        bevel_box(b, "LbCrate", (x0 + 0.02, -sy / 2, sz - 0.18), (x0 + sx / n - 0.02, sy / 2, sz), 0.03, m)
    for face, w, d in ((0, sx, sy), (1, sy, sx), (2, sx, sy), (3, sy, sx)):
        fm = m @ rot_z(face * math.pi / 2)
        y0, y1 = -d / 2 - 0.02, -d / 2 + 0.12
        for z0 in (0.0, sz - 0.18 - t):
            bevel_box(b, "LbCrateDark", (-w / 2, y0 - 0.03, z0), (w / 2, y1, z0 + t), 0.03, fm)
        for s in (-1, 1):
            a, e = sorted((s * w / 2, s * (w / 2 - t)))
            bevel_box(b, "LbCrateDark", (a, y0 - 0.02, 0), (e, y1, sz - 0.18), 0.03, fm)
        iw, ih = w - 2 * t, sz - 0.18 - 2 * t
        ln = math.hypot(iw, ih)
        ang = math.atan2(iw, ih)
        cm = fm @ T(0, y0 + 0.06, t + ih / 2)
        bevel_box(b, "LbCrateDark", (-0.1, -0.05, -ln / 2 + 0.08), (0.1, 0.05, ln / 2 - 0.08), 0.02, cm @ rot_y(ang))
        for k in range(1, 4):  # 판자 틈
            xx = -iw / 2 + iw * k / 4
            b.box("LbWoodDark", (xx - 0.015, -d / 2 + 0.085, t), (xx + 0.015, -d / 2 + 0.11, sz - t), fm)


def snow_globe(b, c):
    """유리 돔 안의 작은 트리."""
    x, y, z = c
    lathe(b, "LbRibbonCream", c, [(1.5, 0), (1.56, 0.08), (1.56, 0.26), (1.42, 0.34)], seg=28)
    lathe(b, "LbGold", c, [(1.4, 0.32), (1.46, 0.36), (1.46, 0.46), (1.36, 0.52), (1.2, 0.52)], seg=28)
    snow_mound(b, (x, y, z + 0.5), 1.15, 0.3, 77, seg=16)
    xmas_tree(b, (x, y, z + 0.65), 1.95, 0.75, 78, star=True, gold=0.07)
    for i in range(8):  # 바닥 전구
        a = 2 * math.pi * i / 8
        b.sphere("LbGlow", (x + 0.95 * math.cos(a), y + 0.95 * math.sin(a), z + 0.66), 0.09, seg=6, rings=4)
    prof = [(1.26, 0.5), (1.27, 1.9)] + [(1.27 * math.cos(a), 1.9 + 1.2 * math.sin(a)) for a in [math.pi / 2 * i / 8 for i in range(1, 9)]]
    lathe(b, "LbGlass", c, prof, seg=28)
    lathe(b, "LbGold", (x, y, z + 3.06), [(0.3, 0.0), (0.22, 0.09), (0.09, 0.13), (0.07, 0.3)], seg=12)
    K.star3d(b, (x, y, z + 3.62), 0.34, 0.13, "LbGold")


# ---------------------------------------------------------------- 시상대·트로피
def podium(b, i, c, r, h):
    col, dark = METALS[i]
    x, y = c
    seg = 36
    lathe(b, "LbGold", (x, y, 0), [(r + 0.12, 0.0), (r + 0.26, 0.06), (r + 0.26, 0.2), (r + 0.16, 0.28), (r + 0.16, 0.42), (r + 0.06, 0.52), (r - 0.1, 0.52)], seg=seg)
    lathe(b, "LbDrum", (x, y, 0), [(r, 0.4), (r, h - 0.1), (r - 0.1, h)], seg=seg)
    lathe(b, "LbGoldDark", (x, y, 0), [(r + 0.01, h - 0.42), (r + 0.05, h - 0.4), (r + 0.05, h - 0.3), (r + 0.01, h - 0.28)], seg=seg)
    n = 14 if i == 0 else 11
    for k in range(n):
        a = -math.pi / 2 + 2 * math.pi * k / n
        bulb(b, (x + (r + 0.21) * math.cos(a), y + (r + 0.21) * math.sin(a), 0.36), 0.15)
    # 눈 덮개: 물결로 흘러내림
    ph = i * 1.7
    def wob(j, a):
        w = 0.5 + 0.5 * math.sin(6 * a + ph + 0.9 * math.sin(3 * a + ph))
        return (0.05 * w if j in (0, 1, 2) else 0, -0.34 * w if j in (0, 1) else (-0.12 * w if j == 2 else 0))
    lathe(b, "LbSnow", (x, y, h), [(r - 0.05, -0.1), (r + 0.12, -0.08), (r + 0.2, 0.08), (r + 0.12, 0.24), (r - 0.12, 0.34), (r * 0.6, 0.38), (0.0, 0.4)], seg=48, wob=wob)
    # 메달
    mr = 0.86 if i == 0 else 0.68
    mz = 0.5 + (h - 0.62) * 0.52
    y0 = y - r + 0.05
    b.prism(dark, K.circle_outline(mr, x, mz, 32), y0 - 0.14, y0 + 0.3)
    ring_disc(b, col, x, mz, mr, 0.13, y0 - 0.14, 0.14, face=col)
    digit(b, i + 1, x, mz, mr * 1.08, y0 - 0.19, "LbDigit", 0.09)
    if i == 0:
        for sx in (-1, 1):  # 드럼 옆면 굽은 만큼 뒤로
            tmp = Builder("tmp")
            laurel(tmp, "LbGold", (0, mz - 0.05), 1.6, sx, 0.0, n=6)
            for color, bm in tmp.bms.items():
                for v in bm.verts:
                    vx = sx * 1.42 + v.co.x
                    v.co = Vector((x + vx, y - math.sqrt(max(0.01, r * r - vx * vx)) - 0.05 + v.co.y, v.co.z))
                b.merge(color, bm)
                bm.free()


def trophy(b, i, c, s):
    """컵 + 굽은 손잡이 둘 + 받침 + 트리 무늬 + 빨간 리본. s = 배율 (높이 약 2.7)."""
    col, dark = METALS[i]
    m = T(*c) @ S(s)
    lathe(b, col, (0, 0, 0), [(0.6, 0.0), (0.64, 0.06), (0.64, 0.16), (0.5, 0.24), (0.44, 0.36), (0.24, 0.48), (0.13, 0.62), (0.13, 0.78), (0.24, 0.84), (0.16, 0.92),
                              (0.3, 1.02), (0.62, 1.22), (0.8, 1.55), (0.88, 1.95), (0.92, 2.38), (1.0, 2.46), (1.0, 2.55), (0.9, 2.55), (0.82, 2.4), (0.3, 1.5)], seg=28, matrix=m)
    lathe(b, dark, (0, 0, 0), [(0.655, 0.02), (0.68, 0.06), (0.68, 0.12), (0.655, 0.15)], seg=28, matrix=m)
    for sx in (-1, 1):
        pts = [(sx * 0.86, 0, 2.2), (sx * 1.12, 0, 2.33), (sx * 1.38, 0, 2.27), (sx * 1.5, 0, 2.02), (sx * 1.42, 0, 1.7), (sx * 1.2, 0, 1.42), (sx * 0.92, 0, 1.28), (sx * 0.66, 0, 1.3)]
        fine = []
        for k in range(len(pts) - 1):
            p0, p1, p2, p3 = (Vector(pts[max(0, min(len(pts) - 1, q))]) for q in (k - 1, k, k + 1, k + 2))
            for u in (0, 0.33, 0.66):
                fine.append(tuple(0.5 * ((2 * p1) + (p2 - p0) * u + (2 * p0 - 5 * p1 + 4 * p2 - p3) * u * u + (3 * p1 - p0 - 3 * p2 + p3) * u ** 3)))
        fine.append(pts[-1])
        tube(b, col, fine, 0.095, seg=8, matrix=m)
    # 컵 앞 트리 무늬 (컵 굽은 면을 따라)
    tmp = Builder("tmp")
    tree_icon(tmp, "LbWhite" if i else "LbGlowStar", 0, 1.42, 0.82, 0, 0.05)
    for color, bm in tmp.bms.items():
        for v in bm.verts:
            rr = 0.72 + (v.co.z - 1.4) * 0.22
            v.co.y += -math.sqrt(max(0.01, rr * rr - v.co.x ** 2)) - 0.03
        b.merge(color, bm, m)
        bm.free()
    p = m @ Vector((0, -0.12, 0.82))
    bow(b, tuple(p), 0.92 * s, tails=True)


# ---------------------------------------------------------------- 레드카펫·벨벳 줄
def carpet(b):
    x, y0, y1 = 7.75, -12.0, -4.5
    def slab(color, hx, ya, yb, z0, z1):
        b.box(color, (-hx, ya, z0), (hx, yb, z1))
    slab("LbCarpet", x, y0, y1, 0.0, 0.14)
    for hx, w, col in ((x - 0.5, 0.26, "LbGold"),):  # 금 띠
        a, e = y0 + 0.5, y1
        b.box(col, (-hx, a, 0.1), (hx, a + w, 0.165))
        for sx in (-1, 1):
            p, q = sorted((sx * hx, sx * (hx - w)))
            b.box(col, (p, a + w, 0.1), (q, e, 0.165))
    slab("LbCarpetIn", x - 0.95, y0 + 0.95, y1, 0.1, 0.155)
    b.box("LbGoldDark", (-x - 0.05, y0 - 0.05, 0.0), (x + 0.05, y0 + 0.02, 0.1))
    m = T(0, -9.6, 0.165) @ rot_x(-math.pi / 2)  # 눈꽃 무늬 (바닥에 눕힘)
    for k in range(6):
        rm = m @ rot_y(math.pi * k / 3)
        b.box("LbGold", (-0.06, -0.02, 0.12), (0.06, 0.02, 1.35), rm)
        for d, ln in ((0.55, 0.5), (0.9, 0.38)):
            for s in (-1, 1):
                b.box("LbGold", (-0.05, -0.02, 0), (0.05, 0.02, ln), rm @ T(0, 0, d) @ rot_y(s * 0.85))
    b.prism("LbGold", K.circle_outline(0.24, 0, 0, 6), -0.02, 0.02, m)


def stanchions(b, sx):
    ends = ((sx * 8.75, -11.1), (sx * 7.75, -8.0))
    for x, y in ends:
        lathe(b, "LbGold", (x, y, 0), [(0.74, 0), (0.78, 0.06), (0.78, 0.16), (0.6, 0.24), (0.42, 0.3), (0.34, 0.42), (0.17, 0.5), (0.16, 2.75), (0.27, 2.8), (0.27, 2.92),
                                       (0.18, 2.98), (0.18, 3.1), (0.33, 3.14), (0.33, 3.22), (0.14, 3.28)], seg=18)
        b.sphere("LbGold", (x, y, 3.56), 0.36, seg=16, rings=11)
    (xa, ya), (xb, yb) = ends
    pts = [(xa + (xb - xa) * t, ya + (yb - ya) * t, 2.85 - 0.95 * math.sin(math.pi * t) ** 0.9) for t in [i / 16 for i in range(17)]]
    tube(b, "LbRed", pts, 0.17, seg=10)
    for p0, p1 in ((pts[0], pts[1]), (pts[-1], pts[-2])):
        e = tuple(Vector(p0).lerp(Vector(p1), 0.9))
        b.cylinder("LbGold", p0, e, 0.21, seg=10)


# ---------------------------------------------------------------- 앞 절반 (뒤는 돌려서 하나 더)
def half(b):
    sign(b)
    roof_garland(b)
    awning(b)
    board(b)
    for sx in (-1, 1):
        pennant(b, sx)
        flake(b, sx)
        lantern(b, sx)
        stanchions(b, sx)
        # 벽 앞 큰 트리 (나무 상자 위) + 바깥 작은 트리
        crate(b, (sx * 8.9, -2.35, 0), (2.7, 2.5, 1.9))
        xmas_tree(b, (sx * 8.9, -2.55, 1.9), 7.0, 2.2, 50 + sx, star=False)
        snow_mound(b, (sx * 16.0, -5.4, 0), 2.1, 0.7, 60 + sx)
        xmas_tree(b, (sx * 16.0, -5.2, 0.3), 7.0, 2.25, 55 + sx, star=True)
        # 눈 더미
        snow_mound(b, (sx * 16.6, -10.3, 0), 2.6, 1.5, 70 + sx)
        snow_mound(b, (sx * 17.0, -8.3, 0), 2.1, 1.7, 73 + sx)
        snow_mound(b, (sx * 11.6, -11.6, 0), 1.6, 0.4, 76 + sx)
        snow_mound(b, (sx * 14.4, -2.4, 0), 1.5, 0.6, 79 + sx)
    podium(b, 0, (0, -4.9), 2.8, 2.95)
    podium(b, 1, (-5.05, -4.75), 2.1, 2.15)
    podium(b, 2, (5.05, -4.75), 2.1, 1.95)
    trophy(b, 0, (0, -4.9, 3.32), 1.16)
    trophy(b, 1, (-5.05, -4.75, 2.52), 0.86)
    trophy(b, 2, (5.05, -4.75, 2.32), 0.82)
    carpet(b)
    # 왼쪽: 큰 빨간 선물(나무 상자 위), 별(나무 상자 위), 금 선물, 앞 빨간 선물
    crate(b, (-11.35, -5.2, 0), (2.5, 2.3, 3.1))
    gift(b, (-11.35, -5.2, 3.1), (2.35, 2.1, 1.95), "LbGiftRed", "LbRibbonCream", lid="LbCream", bow_s=0.05)
    bow(b, (-11.35, -5.3, 5.2), 1.0, "LbRibbonRed", "LbRedDark", tails=False)
    crate(b, (-13.1, -7.9, 0), (3.0, 2.6, 2.6))
    glow_star(b, (-13.1, -7.9, 3.92), 1.5, 0.34)
    gift(b, (-9.0, -5.6, 0), (1.75, 1.75, 2.75), "LbGiftGold", "LbGiftGreen", lid="LbRibbonCream", bow_s=0.05)
    bow(b, (-9.0, -5.65, 2.95), 0.8, "LbRibbonGold", "LbRibbonGold", tails=False)
    gift(b, (-14.0, -10.55, 0), (2.1, 2.0, 1.85), "LbGiftRed", "LbRibbonGold", lid="LbCream", rot=0.12, bow_s=0.05)
    bow(b, (-14.0, -10.6, 2.0), 0.85, "LbRibbonCream", "LbRibbonCream", tails=False, facing=0.12)
    # 오른쪽: 스노볼(나무 상자 위), 별(나무 상자 위), 선물 더미
    crate(b, (11.35, -5.2, 0), (3.1, 2.7, 3.5))
    snow_globe(b, (11.35, -5.2, 3.5))
    crate(b, (13.2, -8.4, 0), (2.8, 2.4, 2.2))
    glow_star(b, (13.2, -8.4, 3.46), 1.44, 0.34)
    gift(b, (8.35, -5.0, 0), (1.55, 1.5, 2.1), "LbGiftGreen", "LbRibbonGold", bow_s=0.05)
    gift(b, (8.35, -5.0, 2.14), (1.65, 1.5, 1.05), "LbGiftGold", "LbRibbonCream", bow_s=0.05)
    bow(b, (8.35, -5.05, 3.32), 0.7, "LbRibbonGold", "LbRibbonGold", tails=False)
    gift(b, (9.4, -7.4, 0), (1.5, 1.4, 1.55), "LbGiftGreen", "LbRibbonGold", bow_s=0.05)
    gift(b, (9.4, -7.4, 1.59), (1.5, 1.4, 1.3), "LbGiftRed", "LbRibbonCream", bow_s=0.05)
    bow(b, (9.4, -7.45, 3.02), 0.72, "LbRibbonCream", "LbRibbonCream", tails=False)


# ---------------------------------------------------------------- 저장
def finish(b):
    """색마다 물체로. 앞·뒤로 나누고, 그래도 크면 x로 더 나눈다. 부드러운 음영(각진 모서리만 날카롭게)."""
    objs, num = [], 0
    for color, bm in sorted(b.bms.items()):
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
        bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-4)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        total = sum(len(f.verts) - 2 for f in bm.faces)
        parts = max(1, math.ceil(total / MAX_MESH_TRIS))
        order = sorted(bm.faces, key=lambda f: (f.calc_center_median().y > 0, f.calc_center_median().x)) if parts > 1 else list(bm.faces)
        group, acc = {}, 0
        for f in order:
            group[f] = min(parts - 1, int(acc / (total / parts)))
            acc += len(f.verts) - 2
        bm.faces.index_update()
        gidx = {f.index: g for f, g in group.items()}
        for g in range(parts):
            part = bm.copy()
            part.faces.ensure_lookup_table()
            if parts > 1:
                bmesh.ops.delete(part, geom=[f for f in part.faces if gidx[f.index] != g], context="FACES")
            num += 1
            name = f"{NAME}_M{num}_{color}"
            me = bpy.data.meshes.new(name)
            for f in part.faces:
                f.smooth = True
            part.to_mesh(me)
            part.free()
            me.set_sharp_from_angle(angle=math.radians(75 if color in SOFT else 40))
            o = bpy.data.objects.new(name, me)
            o.data.materials.append(K.material(color))
            bpy.context.scene.collection.objects.link(o)
            objs.append(o)
        bm.free()
    return objs


def bounds(objs):
    lo, hi = Vector((1e9,) * 3), Vector((-1e9,) * 3)
    for o in objs:
        for v in o.data.vertices:
            for i in range(3):
                lo[i], hi[i] = min(lo[i], v.co[i]), max(hi[i], v.co[i])
    return lo, hi


def export(objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.fbx(filepath=os.path.join(OUT_DIR, NAME + ".fbx"), use_selection=True, axis_forward="-Z", axis_up="Y",
                             apply_unit_scale=True, apply_scale_options="FBX_SCALE_NONE", mesh_smooth_type="FACE", object_types={"MESH"})
    sizes, total, by = {}, 0, {}
    for o in objs:
        l, h = bounds([o])
        sizes[o.name] = round(max(h - l), 4)
        tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
        total += tris
        by[o.name.split("_")[2]] = by.get(o.name.split("_")[2], 0) + tris
        assert tris < 20000, f"{o.name}: 삼각형 {tris}"
    lo, hi = bounds(objs)
    print(f"[{NAME}] 물체 {len(objs)}개, 삼각형 {total}, x {lo.x:.2f}~{hi.x:.2f} y {lo.y:.2f}~{hi.y:.2f} 꼭대기 {hi.z:.2f}")
    print("  " + ", ".join(f"{k} {v}" for k, v in sorted(by.items(), key=lambda q: -q[1])[:14]))
    return {"lo": [round(v, 3) for v in lo], "hi": [round(v, 3) for v in hi], "tris": total, "meshes": sizes}


def render():
    scene = bpy.context.scene
    world = bpy.data.worlds.new("w")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.035, 0.06, 0.24, 1)
    bg.inputs[1].default_value = 1.1
    me = bpy.data.meshes.new("ground")
    bm = bmesh.new()
    bmesh.ops.create_circle(bm, cap_ends=True, segments=64, radius=80)
    bm.to_mesh(me)
    g = bpy.data.objects.new("ground", me)
    g.data.materials.append(K.material("LbSnow"))
    scene.collection.objects.link(g)
    def light(kind, loc, energy, color, size=0.5, rot=None):
        d = bpy.data.lights.new("l", kind)
        d.energy, d.color = energy, color
        if kind == "POINT":
            d.shadow_soft_size = size
        o = bpy.data.objects.new("l", d)
        o.location = loc
        if rot:
            o.rotation_euler = rot
        scene.collection.objects.link(o)
    light("SUN", (0, 0, 0), 0.9, (0.7, 0.78, 1.0), rot=(math.radians(48), 0, math.radians(-22)))
    light("SUN", (0, 0, 0), 0.8, (0.7, 0.78, 1.0), rot=(math.radians(48), 0, math.radians(158)))
    warm = (1, 0.72, 0.4)
    for s in (-1, 1):
        for x, y, z, e in ((-7, -8.0, 10.5, 380), (7, -8.0, 10.5, 380), (0, -8.0, 10.2, 420), (-14.5, -4.8, 9, 60), (14.5, -4.8, 9, 60), (0, -11, 15, 420),
                           (-11, -10.5, 6, 90), (11, -10.5, 6, 90)):
            light("POINT", (x * -s, y * -s, z), e, warm)
    gm = bpy.data.materials.get("LbGlass").node_tree.nodes["Principled BSDF"]
    gm.inputs["Alpha"].default_value = 0.22
    gm.inputs["Transmission Weight"].default_value = 0
    for n, e in (("LbGlow", 3.0), ("LbGlowStar", 1.6), ("LbGlowGold", 1.8)):
        bpy.data.materials[n].node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = e
    st = bpy.data.materials["LbStar"].node_tree.nodes["Principled BSDF"]
    st.inputs["Emission Color"].default_value = (1, 0.65, 0.15, 1)
    st.inputs["Emission Strength"].default_value = 0.5
    scene.view_settings.view_transform = "Standard"
    scene.render.engine = "CYCLES"
    scene.cycles.samples = int(os.environ.get("BOOTH_SAMPLES", "24"))
    scene.cycles.use_denoising = True
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    views = {"front": ((0, -54, 10.5), (0, 0, 7.9), 46), "side": ((-36, -42, 18), (0, 0, 6.5), 42), "back": ((0, 54, 10.5), (0, 0, 7.9), 46),
             "top": ((0, -30, 40), (0, 0, 5), 35),
             "close": ((0, -27, 6.0), (0, 0, 6.2), 45), "left": ((-11, -28, 6.5), (-11, 0, 5.0), 50), "right": ((11, -28, 6.5), (11, 0, 5.0), 50),
             "sign": ((0, -30, 13), (0, 0, 14), 55)}
    k = float(os.environ.get("BOOTH_RES", "1"))
    for v in os.environ.get("BOOTH_VIEWS", "front,side,back").split(","):
        loc, look, lens = views[v]
        cam.data.lens = lens
        cam.location = loc
        cam.rotation_euler = (Vector(look) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        scene.render.resolution_x, scene.render.resolution_y = int(1672 * k), int(941 * k)
        scene.render.filepath = os.path.join(OUT_DIR, f"LeaderboardBooth_{v}.png")
        bpy.ops.render.render(write_still=True)


os.makedirs(OUT_DIR, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
B = Builder(NAME)
structure(B)
for back in (False, True):
    h_ = Builder("half")
    half(h_)
    for color_, bm_ in h_.bms.items():
        B.merge(color_, bm_, rot_z(math.pi) if back else None)
        bm_.free()
objects = finish(B)
info = export(objects)
info["bars"] = [{"rank": i + 1, "x0": BAR[0], "x1": BAR[1], "y": BAR_Y, "z": z, "h": BAR[2]} for i, z in enumerate(ROW_Z)]
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_DIR, "LeaderboardBooth.blend"))
with open(os.path.join(OUT_DIR, "LeaderboardBooth_colors.json"), "w") as f:
    json.dump({"colors": {k: list(v[0]) for k, v in OWN.items()}, "materials": {k: v[1] for k, v in OWN.items() if v[1]},
               "transparency": {"LbGlass": TRANSPARENCY["LbGlass"]}, "booths": {NAME: info}}, f, indent=1, ensure_ascii=False)
if RENDER:
    render()
