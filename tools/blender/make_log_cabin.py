"""빙어 체험 존 통나무 산장(LogCabin)을 만들어 .blend / .fbx 로 저장한다.

실행 (Blender 또는 PyPI의 bpy 모듈):
  blender -b -P tools/blender/make_log_cabin.py -- <저장할 폴더> [--render]
  python tools/blender/make_log_cabin.py -- <저장할 폴더> [--render]
출력: <폴더>/LogCabin.fbx, LogCabin.blend, (--render면) LogCabin_preview.png, LogCabin_inside.png

- 단위는 스터드 그대로다 (1 Blender 단위 = 1 스터드). 바닥 가운데가 원점, 정면(문)이 -Y, 위가 +Z.
- 색마다 물체 하나: LogCabin_<색 이름>. 색은 같은 폴더의 LogCabin_colors.json (tools/deploy/place_log_cabin.luau가 칠한다).
- 안에 들어갈 수 있다: 문은 안쪽으로 열려 있고, 안에 마루·벽난로·탁자·의자·깔개가 있다.
  충돌은 메시가 아니라 place_log_cabin.luau가 세우는 투명 파트로 한다.
"""
import json
import math
import os
import sys

import bpy  # noqa: E402  (PyPI bpy는 bmesh보다 먼저 불러야 한다)
import bmesh
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT_DIR = os.path.abspath(argv[0] if argv else "assets/models/map")
RENDER = "--render" in argv
os.makedirs(OUT_DIR, exist_ok=True)
NAME = "LogCabin"

# ---------------------------------------------------------------- 크기 (스터드)
W = 16.0  # 정면 폭 (x: -8 ~ 8, 통나무 중심선)
D = 18.0  # 깊이 (y: -9 ~ 9)
LOG_R = 0.62  # 벽 통나무 반지름
LOG_STEP = 1.2  # 통나무 한 줄 높이
ROWS = 8  # 벽 통나무 줄 수 -> 처마 높이 9.6
WALL_H = ROWS * LOG_STEP
END_OUT = 1.0  # 모서리에서 통나무 끝이 튀어나온 길이
RIDGE_H = 7.6  # 처마에서 용마루까지
ROOF_OVER = 1.6  # 지붕 앞뒤로 나온 길이
ROOF_SIDE = 1.6  # 지붕 옆으로 나온 길이
ROOF_R = 0.72
DOOR_HALF = 2.4  # 문 구멍 반쪽 폭
DOOR_H = 7.2  # 문 구멍 높이 (통나무 6줄)
SEG = 12  # 통나무 둘레 분할

COLORS = {
    "Log": (142, 90, 56),
    "LogEnd": (186, 128, 84),
    "Roof": (128, 80, 50),
    "DarkWood": (84, 54, 36),
    "Glow": (255, 222, 150),
    "Brick": (112, 64, 50),
    "MatRed": (168, 38, 44),
    "MatWhite": (236, 226, 220),
    "Floor": (124, 86, 58),
    "Stone": (118, 114, 118),
    "Fire": (255, 140, 50),
    "Rug": (40, 92, 70),
    "Metal": (50, 48, 52),
}

MATERIAL = {  # Roblox 재질 (place_log_cabin.luau가 쓴다)
    "Glow": "Neon",
    "Fire": "Neon",
    "Brick": "Brick",
    "Stone": "Slate",
    "MatRed": "Fabric",
    "MatWhite": "Fabric",
    "Rug": "Fabric",
    "Metal": "Metal",
}


# ---------------------------------------------------------------- 메시 도우미
class Builder:
    """색 이름마다 bmesh 하나에 모양을 모은다."""

    def __init__(self):
        self.bms = {}

    def bm(self, color):
        if color not in self.bms:
            self.bms[color] = bmesh.new()
        return self.bms[color]

    def add(self, color, verts, faces):
        bm = self.bm(color)
        vs = [bm.verts.new(v) for v in verts]
        for f in faces:
            bm.faces.new([vs[i] for i in f])

    def box(self, color, lo, hi, matrix=None):
        x0, y0, z0 = lo
        x1, y1, z1 = hi
        verts = [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
                 (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)]
        if matrix is not None:
            verts = [tuple(matrix @ Vector(v)) for v in verts]
        faces = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
        self.add(color, verts, faces)

    def prism(self, color, outline, y0, y1, matrix=None):
        """xz 평면의 다각형(반시계)을 y0~y1로 밀어낸 기둥."""
        n = len(outline)
        verts = [(x, y0, z) for x, z in outline] + [(x, y1, z) for x, z in outline]
        if matrix is not None:
            verts = [tuple(matrix @ Vector(v)) for v in verts]
        faces = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))]
        for i in range(n):
            j = (i + 1) % n
            faces.append((i, j, n + j, n + i))
        self.add(color, verts, faces)

    def cylinder(self, color, a, b, r, seg=SEG, cap=None, cap_r=None, rot=0.0):
        """a에서 b까지 원기둥. cap 색이 있으면 양쪽 끝에 그 색 원판(나이테 면)을 붙인다."""
        a, b = Vector(a), Vector(b)
        axis = (b - a).normalized()
        q = axis.to_track_quat("Z", "Y")
        m = Matrix.Translation(a) @ q.to_matrix().to_4x4()
        length = (b - a).length
        ring0, ring1 = [], []
        for i in range(seg):
            t = rot + 2 * math.pi * i / seg
            ring0.append(m @ Vector((math.cos(t) * r, math.sin(t) * r, 0)))
            ring1.append(m @ Vector((math.cos(t) * r, math.sin(t) * r, length)))
        verts = [tuple(v) for v in ring0 + ring1]
        faces = [tuple(range(seg - 1, -1, -1)), tuple(range(seg, 2 * seg))]
        for i in range(seg):
            j = (i + 1) % seg
            faces.append((i, j, seg + j, seg + i))
        self.add(color, verts, faces)
        if cap:
            cr = cap_r if cap_r else r * 0.86
            for end, sign in ((a, -1), (b, 1)):
                c0 = end + axis * sign * 0.02
                c1 = end - axis * sign * 0.0
                ringa, ringb = [], []
                for i in range(seg):
                    t = rot + 2 * math.pi * i / seg
                    off = q @ Vector((math.cos(t) * cr, math.sin(t) * cr, 0))
                    ringa.append(c1 + off)
                    ringb.append(c0 + off)
                vs = [tuple(v) for v in ringa + ringb]
                fs = [tuple(range(seg - 1, -1, -1)), tuple(range(seg, 2 * seg))]
                for i in range(seg):
                    j = (i + 1) % seg
                    fs.append((i, j, seg + j, seg + i))
                self.add(cap, vs, fs)

    def finish(self):
        objs = []
        for color, bm in sorted(self.bms.items()):
            bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            me = bpy.data.meshes.new(f"{NAME}_{color}")
            bm.to_mesh(me)
            bm.free()
            obj = bpy.data.objects.new(f"{NAME}_{color}", me)
            obj.data.materials.append(material(color))
            bpy.context.scene.collection.objects.link(obj)
            objs.append(obj)
        return objs


_mats = {}


def material(color):
    if color not in _mats:
        r, g, b = (c / 255 for c in COLORS[color])
        m = bpy.data.materials.new(color)
        m.use_nodes = True
        bsdf = m.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Base Color"].default_value = (r, g, b, 1)
        bsdf.inputs["Roughness"].default_value = 0.8
        if MATERIAL.get(color) == "Neon":
            bsdf.inputs["Emission Color"].default_value = (r, g, b, 1)
            bsdf.inputs["Emission Strength"].default_value = 3.0
        _mats[color] = m
    return _mats[color]


def octagon(cx, cz, r, rot=math.pi / 8):
    return [(cx + math.cos(rot + i * math.pi / 4) * r, cz + math.sin(rot + i * math.pi / 4) * r) for i in range(8)]


# ---------------------------------------------------------------- 산장
def make_cabin():
    b = Builder()
    hx, hy = W / 2, D / 2
    gable_w = lambda z: hx * max(0.0, 1 - (z - WALL_H) / RIDGE_H)  # 박공 높이 z에서 반쪽 폭

    # 1. 벽: 옆벽(y 방향 통나무)과 앞뒤 벽(x 방향 통나무)을 반 줄씩 엇갈려 쌓는다
    for k in range(ROWS):
        z_side = LOG_R + k * LOG_STEP
        z_front = z_side + LOG_STEP / 2
        for sx in (-1, 1):
            b.cylinder("Log", (sx * hx, -hy - END_OUT, z_side), (sx * hx, hy + END_OUT, z_side), LOG_R, cap="LogEnd")
        if z_front > WALL_H + 0.1:  # 소수점 오차로 맨 윗줄(9.62)이 빠지지 않게
            continue
        out = END_OUT if k < ROWS - 1 else 0.3  # 맨 윗줄은 끝이 지붕을 뚫고 나오지 않게 짧게
        # 뒷벽
        b.cylinder("Log", (-hx - out, hy, z_front), (hx + out, hy, z_front), LOG_R, cap="LogEnd")
        # 앞벽: 문 구멍 높이까지는 양쪽으로 나눈다
        if z_front < DOOR_H:
            for sx in (-1, 1):
                b.cylinder("Log", (sx * (hx + END_OUT), -hy, z_front), (sx * DOOR_HALF, -hy, z_front), LOG_R, cap="LogEnd")
        else:
            b.cylinder("Log", (-hx - out, -hy, z_front), (hx + out, -hy, z_front), LOG_R, cap="LogEnd")
    # 맨 아래 앞뒤 벽 틈을 막는 반쪽 통나무(땅에 묻힌 것처럼)
    for y in (-hy, hy):
        for sx in (-1, 1):
            x0, x1 = (sx * (hx + END_OUT), sx * DOOR_HALF) if y < 0 else (sx * (hx + END_OUT), 0)
            b.box("Log", (min(x0, x1), y - LOG_R * 0.8, 0), (max(x0, x1), y + LOG_R * 0.8, LOG_STEP * 0.5))

    # 2. 박공(앞뒤 세모 벽): 통나무를 위로 갈수록 짧게
    z = WALL_H + LOG_STEP / 2
    while z < WALL_H + RIDGE_H - 0.5:
        half = gable_w(z) + 0.5
        for y in (-hy, hy):
            b.cylinder("Log", (-half, y, z), (half, y, z), LOG_R, cap="LogEnd")
        z += LOG_STEP
    # 박공 안쪽 판 (통나무 틈으로 하늘이 보이지 않게)
    tri = [(-hx, WALL_H), (hx, WALL_H), (0, WALL_H + RIDGE_H)]
    for y in (-hy, hy):
        b.prism("DarkWood", tri, y - 0.2, y + 0.2)

    # 3. 박공 동그란 창 (앞): 팔각형 빛 + 테두리. 앞뒤로 뚫려 보이게 두껍게
    win_z = WALL_H + RIDGE_H * 0.4
    b.prism("DarkWood", octagon(0, win_z, 1.95), -hy - 0.75, -hy + 0.75)
    b.prism("Glow", octagon(0, win_z, 1.65), -hy - 0.85, -hy + 0.85)
    b.prism("DarkWood", octagon(0, win_z, 1.4), hy - 0.75, hy + 0.75)
    b.prism("Glow", octagon(0, win_z, 1.15), hy - 0.85, hy + 0.85)

    # 4. 지붕: 앞뒤로 긴 통나무를 경사면에 나란히 (끝이 둥글게 보이는 레퍼런스 모양)
    run = hx + ROOF_SIDE
    drop = RIDGE_H * ROOF_SIDE / hx
    eave = (run, WALL_H - drop + 0.5)
    ridge = (0.0, WALL_H + RIDGE_H + 0.5)
    slope_len = math.hypot(eave[0] - ridge[0], eave[1] - ridge[1])
    n = int(slope_len / (ROOF_R * 1.85))
    nx, nz = (eave[0] - ridge[0]) / slope_len, (eave[1] - ridge[1]) / slope_len
    for sx in (-1, 1):
        for i in range(n + 1):
            t = slope_len * i / n
            x = sx * (ridge[0] + nx * t)
            zz = ridge[1] + nz * t
            b.cylinder("Roof", (x, -hy - ROOF_OVER, zz), (x, hy + ROOF_OVER, zz), ROOF_R, cap="LogEnd", rot=0.3 * i)
        # 지붕 밑판 (안에서 보이는 천장)
        p0 = Vector((sx * ridge[0], ridge[1] - ROOF_R * 0.9))
        p1 = Vector((sx * eave[0], eave[1] - ROOF_R * 0.9))
        normal = Vector((-(p1.y - p0.y), p1.x - p0.x)).normalized() * 0.25 * sx
        quad = [tuple(p0), tuple(p1), tuple(p1 - normal), tuple(p0 - normal)]
        if sx < 0:
            quad.reverse()
        b.prism("DarkWood", quad, -hy - ROOF_OVER + 0.2, hy + ROOF_OVER - 0.2)
    b.cylinder("Roof", (0, -hy - ROOF_OVER - 0.2, ridge[1] + 0.35), (0, hy + ROOF_OVER + 0.2, ridge[1] + 0.35), ROOF_R * 1.1, cap="LogEnd")

    # 5. 굴뚝 (뒤쪽 왼편, 지붕을 뚫고 나온다)
    cxm, cym = -hx * 0.45, hy * 0.55
    b.box("Brick", (cxm - 1.2, cym - 1.2, WALL_H - 1.0), (cxm + 1.2, cym + 1.2, WALL_H + RIDGE_H + 2.6))
    b.box("Brick", (cxm - 1.45, cym - 1.45, WALL_H + RIDGE_H + 2.2), (cxm + 1.45, cym + 1.45, WALL_H + RIDGE_H + 2.9))
    b.box("Metal", (cxm - 0.8, cym - 0.8, WALL_H + RIDGE_H + 2.85), (cxm + 0.8, cym + 0.8, WALL_H + RIDGE_H + 2.95))

    # 6. 문틀: 팔각 아치 모양. 위 모서리를 막아 문 구멍이 팔각형 윗부분이 되게
    fy0, fy1 = -hy - LOG_R - 0.05, -hy + LOG_R + 0.05
    for sx in (-1, 1):
        corner = [(sx * DOOR_HALF, DOOR_H - 1.6), (sx * DOOR_HALF, DOOR_H + 0.05), (sx * (DOOR_HALF - 1.4), DOOR_H + 0.05)]
        if sx < 0:
            corner.reverse()
        b.prism("DarkWood", corner, fy0, fy1)
    b.box("DarkWood", (-DOOR_HALF - 0.1, fy0, DOOR_H - 0.15), (DOOR_HALF + 0.1, fy1, DOOR_H + 0.15))
    # 문지방
    b.box("DarkWood", (-DOOR_HALF, fy0 - 0.2, 0), (DOOR_HALF, fy1, 0.55))

    # 7. 문: 팔각 윗부분 문짝 + 십자 창. 왼쪽 경첩으로 안쪽(+Y)으로 활짝 열려 있다
    dw = DOOR_HALF - 0.1
    door_outline = [(-dw, 0.55), (dw, 0.55), (dw, DOOR_H - 1.6), (dw - 1.35, DOOR_H - 0.1),
                    (-dw + 1.35, DOOR_H - 0.1), (-dw, DOOR_H - 1.6)]
    hinge = Vector((-DOOR_HALF + 0.15, -hy + LOG_R + 0.25, 0))
    door_m = Matrix.Translation(hinge) @ Matrix.Rotation(math.radians(100), 4, "Z") @ Matrix.Translation((dw, 0, 0))
    b.prism("DarkWood", door_outline, -0.2, 0.2, door_m)
    wz = DOOR_H - 2.6
    b.prism("Glow", octagon(0, wz, 1.25), -0.26, 0.26, door_m)
    b.box("DarkWood", (-0.12, -0.32, wz - 1.25), (0.12, 0.32, wz + 1.25), door_m)
    b.box("DarkWood", (-1.25, -0.32, wz - 0.12), (1.25, 0.32, wz + 0.12), door_m)
    b.cylinder("Metal", door_m @ Vector((dw - 0.5, -0.25, 3.0)), door_m @ Vector((dw - 0.5, -0.45, 3.0)), 0.18, seg=8)

    # 8. 옆 창문 (양쪽 벽 하나씩, 십자 창). 벽 밖과 안 모두 보이게 두껍게
    for sx in (-1, 1):
        x0, x1 = sx * hx - 0.85, sx * hx + 0.85
        b.box("DarkWood", (x0, -1.7, 3.6), (x1, 1.7, 6.6))
        b.box("Glow", (x0 - 0.08, -1.4, 3.9), (x1 + 0.08, 1.4, 6.3))
        b.box("DarkWood", (x0 - 0.16, -0.12, 3.9), (x1 + 0.16, 0.12, 6.3))
        b.box("DarkWood", (x0 - 0.16, -1.4, 5.0), (x1 + 0.16, 1.4, 5.2))

    # 9. 문 앞 빨간 줄무늬 매트
    my0, my1 = -hy - 3.4, -hy - 1.0
    b.box("MatRed", (-2.6, my0, 0), (2.6, my1, 0.12))
    for i in range(4):
        yy = my0 + 0.35 + i * 0.6
        b.box("MatWhite", (-2.4, yy, 0.12), (2.4, yy + 0.18, 0.16))

    # 10. 안: 마루, 벽난로, 탁자, 의자, 깔개, 등
    in_x, in_y = hx - LOG_R, hy - LOG_R
    b.box("Floor", (-in_x, -in_y, -1.0), (in_x, in_y, 0.5))
    for i in range(1, 8):  # 마루 판 줄눈
        xx = -in_x + i * (2 * in_x / 8)
        b.box("DarkWood", (xx - 0.05, -in_y, 0.5), (xx + 0.05, in_y, 0.53))
    # 벽난로 (굴뚝 밑, 뒷벽)
    fx = cxm
    b.box("Stone", (fx - 2.4, in_y - 2.0, 0.5), (fx + 2.4, in_y, 4.6))
    b.box("Stone", (fx - 2.7, in_y - 2.3, 4.6), (fx + 2.7, in_y, 5.1))
    b.box("Brick", (fx - 1.2, in_y - 1.0, 5.1), (fx + 1.2, in_y, WALL_H - 0.8))
    b.box("DarkWood", (fx - 1.5, in_y - 2.05, 0.55), (fx + 1.5, in_y - 0.6, 3.2))  # 아궁이 안(어두운 구멍)
    for i, (dx, h) in enumerate(((-0.55, 1.3), (0.5, 1.1), (0.0, 1.7))):  # 불꽃: 아궁이 앞으로 살짝 나온다
        y0 = in_y - 2.2 - 0.12 * i
        b.prism("Fire", [(fx + dx - 0.4, 0.75), (fx + dx + 0.4, 0.75), (fx + dx, 0.75 + h)], y0, y0 + 0.3)
    b.box("Stone", (fx - 1.8, in_y - 2.9, 0.5), (fx + 1.8, in_y - 2.0, 0.75))  # 아궁이 앞 돌판
    for xx in (-0.6, 0.6):
        b.cylinder("Log", (fx + xx - 0.4, in_y - 2.6, 0.95), (fx + xx + 0.4, in_y - 2.3, 0.95), 0.22, seg=8, cap="LogEnd")
    # 깔개
    b.box("Rug", (-3.5, -3.0, 0.5), (3.5, 3.0, 0.56))
    b.box("MatRed", (-3.1, -2.6, 0.56), (3.1, 2.6, 0.58))
    b.box("Rug", (-2.7, -2.2, 0.58), (2.7, 2.2, 0.6))
    # 탁자
    tx, ty = 2.6, 1.0
    b.box("Log", (tx - 2.2, ty - 1.4, 3.0), (tx + 2.2, ty + 1.4, 3.35))
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.box("DarkWood", (tx + sx * 1.8 - 0.2, ty + sy * 1.0 - 0.2, 0.5), (tx + sx * 1.8 + 0.2, ty + sy * 1.0 + 0.2, 3.0))
    # 탁자 위 등잔
    b.cylinder("Metal", (tx, ty, 3.35), (tx, ty, 3.55), 0.45, seg=8)
    b.box("Glow", (tx - 0.3, ty - 0.3, 3.55), (tx + 0.3, ty + 0.3, 4.35))
    b.box("Metal", (tx - 0.4, ty - 0.4, 4.35), (tx + 0.4, ty + 0.4, 4.5))
    # 긴 의자 둘
    for sy in (-1, 1):
        by = ty + sy * 2.5
        b.box("Log", (tx - 2.0, by - 0.5, 1.8), (tx + 2.0, by + 0.5, 2.1))
        for sx in (-1, 1):
            b.box("DarkWood", (tx + sx * 1.6 - 0.18, by - 0.35, 0.5), (tx + sx * 1.6 + 0.18, by + 0.35, 1.8))
    # 장작 더미 (오른쪽 뒤 구석)
    for i in range(3):
        for j in range(3 - i):
            zz = 0.5 + 0.38 + i * 0.66
            xx = in_x - 1.2 - j * 0.72 - i * 0.36
            b.cylinder("Log", (xx, in_y - 3.0, zz), (xx, in_y - 0.3, zz), 0.36, seg=8, cap="LogEnd")
    # 천장에 매단 등 (가운데)
    b.cylinder("Metal", (0, 0, WALL_H + RIDGE_H - 0.6), (0, 0, WALL_H + 1.2), 0.06, seg=6)
    b.box("Metal", (-0.5, -0.5, WALL_H + 1.1), (0.5, 0.5, WALL_H + 1.3))
    b.box("Glow", (-0.35, -0.35, WALL_H + 0.1), (0.35, 0.35, WALL_H + 1.1))
    b.box("Metal", (-0.45, -0.45, WALL_H - 0.05), (0.45, 0.45, WALL_H + 0.1))

    return b.finish()


# ---------------------------------------------------------------- 저장·미리보기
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
    for o in objs:
        tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
        print(f"  {o.name}: 삼각형 {tris}")
    print(f"[{NAME}] 물체 {len(objs)}개")


def render(objs):
    scene = bpy.context.scene
    world = bpy.data.worlds.new("w")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.9, 0.55, 0.4, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.7
    ground = bpy.data.meshes.new("ground")
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=60)
    bm.to_mesh(ground)
    g = bpy.data.objects.new("ground", ground)
    gm = bpy.data.materials.new("snow")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.85, 0.88, 0.95, 1)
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
    scene.render.resolution_x = 720
    scene.render.resolution_y = 640
    cam_data = bpy.data.cameras.new("cam")
    cam_data.lens = 35
    cam = bpy.data.objects.new("cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    shots = {
        "preview": ((-26, -30, 12), (0, 0, 7)),
        "inside": ((5.5, -6.5, 5.5), (-3.5, 7, 3)),
        "back": ((22, 28, 14), (0, 0, 7)),
    }
    for shot, (loc, look) in shots.items():
        cam.location = loc
        cam.rotation_euler = (Vector(look) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        if shot == "inside":
            pl = bpy.data.lights.new("lamp", "POINT")
            pl.energy = 400
            pl.color = (1, 0.8, 0.5)
            plo = bpy.data.objects.new("lamp", pl)
            plo.location = (0, 0, 8)
            scene.collection.objects.link(plo)
        scene.render.filepath = os.path.join(OUT_DIR, f"{NAME}_{shot}.png")
        bpy.ops.render.render(write_still=True)


bpy.ops.wm.read_factory_settings(use_empty=True)
objs = make_cabin()
export(objs)
if RENDER:
    render(objs)
