"""광장 크리스마스 마켓 부스 네 개(룰렛·물약·업그레이드·트리효과)를 앞뒤 어디서나 보이게 다시 만든다.

실행 (Blender 또는 PyPI의 bpy 모듈, Python 3.11):
  blender -b -P tools/blender/make_market_booths2.py -- <저장할 폴더> [--render]
  python tools/blender/make_market_booths2.py -- <저장할 폴더> [--render]
출력: <폴더>/Booth2Roulette.fbx, Booth2Potion.fbx, Booth2Upgrade.fbx, Booth2TreeFx.fbx, MarketBooths2.blend,
      MarketBooths2_colors.json, (--render면) MarketBooths2_sheet.png (정면·비스듬히·후면 한 장)

- 시안: "크리스마스 마켓 부스 정면·측면·후면" 컨셉 사진 (2026-12-22). 박공지붕(가운데가 솟은 지붕)에 눈, 집 모양 간판 +
  꼭대기 둥근 메달, 줄무늬 차양, 처마 전구, 기둥 등불. 트리효과 부스는 초록 철골 유리 온실 안에 큰 트리.
- **앞뒤가 모두 정면이다**: 광장 쪽과 트리 구역 쪽 어디서 봐도 간판 글자·메달이 보이고, 뒤가 열려 있어 안이 들여다보인다.
  가운데 진열대는 양면이라 뒤에서도 물건이 보인다. 뒤에는 차양 대신 가랜드를 단다(시안 후면).
- 룰렛 부스 안 슬롯머신은 원래 쓰던 모델(assets/models/map/SlotMachine.blend, make_slot_machine.py)을 그대로 가져온다.
  뒤에서 보이는 슬롯머신 등에는 빨간 판 + 금 별을 붙인다.
- 높이: 꼭대기 장식까지 18 아래 (별 기둥 전구 줄이 부스 자리에서 높이 18쯤으로 지나간다. docs/MAP.md 2-6).
- 단위는 스터드. 바닥 가운데가 원점, 정면(광장 쪽)이 -Y, 위가 +Z. 색마다 물체 하나: Booth2<종류>_<색>.
"""
import json
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import booth_kit as K  # noqa: E402
from booth_kit import (COLORS, MATERIAL, TRANSPARENCY, Builder, T, S, rot_x, rot_y, rot_z,  # noqa: E402
                       circle_outline, star_outline, banner_outline, gear_outline, flask_outline)
import bpy  # noqa: E402
import bmesh  # noqa: E402
from mathutils import Vector  # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT_DIR = os.path.abspath(argv[0] if argv else "assets/models/map")
RENDER = "--render" in argv
os.makedirs(OUT_DIR, exist_ok=True)

COLORS.update({
    "Purple": (118, 58, 168),
    "PurpleDark": (78, 34, 118),
    "PurplePlank": (104, 52, 150),
    "FrameGreen": (34, 78, 52),
    "FrameGreenDark": (22, 54, 36),
    "GlassWarm": (255, 222, 160),
    "TreeGreen": (36, 112, 62),
    "TreeGreenLight": (58, 140, 74),
    "Leaf1": (214, 112, 36),
    "Leaf2": (186, 70, 34),
    "Leaf3": (230, 168, 52),
    "Strawberry": (226, 52, 70),
    "Seed": (255, 226, 120),
    "Flame": (255, 140, 40),
    "Bolt": (255, 236, 90),
    "Magic": (176, 110, 255),
    "Letter": (255, 248, 226),
    "Wicker": (196, 146, 78),
    "WickerDark": (150, 104, 52),
    "Black": (34, 32, 36),
    "Skin": (244, 204, 176),
    "Terracotta": (186, 92, 58),
    "Velvet": (150, 22, 34),
    "Candle": (250, 242, 222),
    "Apple": (200, 30, 40),
    "Herb": (110, 140, 70),
    "Frame": (120, 76, 40),
})
MATERIAL.update({
    "Purple": "Fabric", "PurpleDark": "Fabric", "PurplePlank": "Wood",
    "FrameGreen": "Metal", "FrameGreenDark": "Metal", "GlassWarm": "Glass",
    "TreeGreen": "Grass", "TreeGreenLight": "Grass", "Leaf1": "Fabric", "Leaf2": "Fabric", "Leaf3": "Fabric",
    "Flame": "Neon", "Bolt": "Neon", "Magic": "Neon",
    "Wicker": "Fabric", "WickerDark": "Fabric", "Velvet": "Fabric", "Terracotta": "Slate", "Herb": "Grass",
})
TRANSPARENCY.update({"GlassWarm": 0.55})

MAX_TOP = 18.0  # 전구 줄 밑

# ---------------------------------------------------------------- 가판대 부스 (룰렛·물약·업그레이드) 크기
HW = 7.0  # 기둥 가운데 반쪽 폭
D = 3.8  # 기둥 가운데 앞뒤 반쪽 (앞 -D, 뒤 +D)
POST = 0.8
FLOOR = 0.5  # 마루 높이
EZ, RZ = 10.0, 12.6  # 처마, 용마루 높이 (지붕 밑면)
RX, RY = 8.5, 4.9  # 지붕 반쪽 폭, 앞뒤 반쪽
ROOF_T = 0.45
SIGN_Y = -5.7  # 간판 판 앞면 (지붕 끝 눈·전구보다 앞)
SIGN_W = 12.6
SIGN_Z0, SIGN_Z1, SIGN_Z2 = 9.5, 12.5, 13.9  # 간판 아래·어깨·꼭짓점
MED_Z, MED_R = 14.65, 1.15  # 꼭대기 메달
AWN_BACK = (-5.4, 9.45)  # 차양 뒤 끝 (y, z)
AWN_FRONT = (-7.3, 8.1)
AWN_X = 7.9
STRIPES = 8
COUNTER_Y = -3.3  # 계산대 앞판
COUNTER_TOP = 3.6



def configure(hw, d, sign_w):
    """부스 크기를 정한다 (가판대 부스마다 다르다: 룰렛은 슬롯머신을 앞뒤로 놓아 더 깊다). 여러 함수가 이 값을 읽는다."""
    global HW, D, RX, RY, SIGN_Y, SIGN_W, AWN_BACK, AWN_FRONT, AWN_X, STRIPES, COUNTER_Y, F
    HW, D = hw, d
    RX, RY = hw + 1.5, d + 1.1
    SIGN_Y = -RY - 0.8
    SIGN_W = sign_w
    AWN_BACK = (SIGN_Y + 0.3, 9.45)
    AWN_FRONT = (SIGN_Y - 1.6, 8.1)
    AWN_X = hw + 0.9
    STRIPES = 2 * round(AWN_X / 2.0)
    COUNTER_Y = -d + 0.5
    F = hw / 7.0  # 예전 폭(7) 대비 배율: 소품 x 자리에 곱한다


F = 1.0
KINDS = {
    "Roulette": {"text": "룰렛 부스", "main": "Red", "dark": "RedDark", "plank": "RedPlank",
                 "awning": ("Red", "White"), "icon": "star", "counter": False,
                 "size": (11.5, 5.6, 17.0)},
    "Potion": {"text": "물약 부스", "main": "Purple", "dark": "PurpleDark", "plank": "PurplePlank",
               "awning": ("Purple", "White"), "icon": "wands", "counter": True,
               "size": (11.0, 3.8, 16.4)},
    "Upgrade": {"text": "업그레이드 부스", "main": "GreenDark", "dark": "Garland", "plank": "Wood",
                "awning": ("Red", "White", "Green", "White"), "icon": "hammers", "counter": True,
                "size": (11.0, 3.8, 17.6)},
}


# ---------------------------------------------------------------- 공통 조각
def roof_z(x):
    """지붕 밑면 높이 (x 위치)."""
    return EZ + (RZ - EZ) * max(0.0, 1 - abs(x) / RX)


def gable_roof(b, color, trim, rx=RX, ry=RY, ez=EZ, rz=RZ, t=ROOF_T, seed=1):
    """앞뒤로 긴 박공지붕: 가운데(x=0)가 용마루. 색 판 + 진한 테두리 + 눈 덮개 + 처마 고드름 눈."""
    for sx in (-1, 1):
        slab = [(sx * rx, ez), (0, rz), (0, rz + t), (sx * rx, ez + t)]
        b.prism(color, slab, -ry, ry)
        # 앞뒤 끝 테두리 (지붕 판보다 살짝 크게)
        edge = [(sx * (rx + 0.15), ez - 0.12), (0, rz - 0.12), (0, rz + t + 0.05), (sx * (rx + 0.15), ez + t + 0.05)]
        for y0, y1 in ((-ry - 0.12, -ry + 0.18), (ry - 0.18, ry + 0.12)):
            b.prism(trim, edge, y0, y1)
        # 눈: 지붕 위 두꺼운 층
        snow = [(sx * (rx + 0.25), ez + t), (0, rz + t), (0, rz + t + 0.75), (sx * (rx + 0.2), ez + t + 0.45)]
        b.prism("Snow", snow, -ry - 0.3, ry + 0.3)
    rnd = random.Random(seed)
    # 용마루 눈 덩이 + 처마 끝 흘러내린 눈
    n = int(2 * ry / 1.1)
    for i in range(n + 1):
        y = -ry + 2 * ry * i / n
        b.sphere("Snow", (0, y, rz + t + 0.6), rnd.uniform(0.55, 0.75), seg=8, rings=5, scale=(1.4, 1.2, 0.7))
        for sx in (-1, 1):
            b.sphere("Snow", (sx * (rx + 0.15), y, ez + t + 0.15), rnd.uniform(0.38, 0.5), seg=8, rings=5,
                     scale=(0.9, 1.4, 1.2 + rnd.uniform(0, 0.5)))
    # 앞뒤 끝 눈 (지붕선 따라)
    ne = int(2 * rx / 1.1)
    for yy in (-ry - 0.25, ry + 0.25):
        for i in range(ne + 1):
            t_ = i / ne
            x = -rx + 2 * rx * t_
            z = ez + (rz - ez) * (1 - abs(x) / rx) + t + 0.35
            b.sphere("Snow", (x, yy, z), rnd.uniform(0.38, 0.52), seg=8, rings=5, scale=(1.3, 0.9, 0.85))


def eave_lights(b, rx=RX, ry=RY, ez=EZ, rz=RZ, ends=True, sides=True):
    """처마 전구: 지붕 앞뒤 끝(박공선)과 옆 처마를 따라 늘어진 전구."""
    if ends:
        nb = int(2 * rx / 1.0)
        for yy in (-ry - 0.35, ry + 0.35):
            for i in range(nb + 1):
                x = -rx + 2 * rx * i / nb
                z = ez + (rz - ez) * (1 - abs(x) / rx) - 0.25
                b.sphere("GlowWarm", (x, yy, z), 0.16, seg=6, rings=4, scale=(1, 1, 1.25))
    if sides:
        for sx in (-1, 1):
            n = 10
            for i in range(n + 1):
                y = -ry + 2 * ry * i / n
                sagz = 0.35 * math.sin(math.pi * ((i % 5) / 5))
                b.sphere("GlowWarm", (sx * (rx + 0.1), y, ez - 0.25 - sagz), 0.15, seg=6, rings=4)
            b.cylinder("Iron", (sx * (rx + 0.1), -ry, ez - 0.1), (sx * (rx + 0.1), ry, ez - 0.1), 0.03, seg=4)


def house_outline(w, z0, z1, z2):
    return [(-w / 2, z0), (w / 2, z0), (w / 2, z1), (0, z2), (-w / 2, z1)]


def medallion(b, k, y, cz, r):
    """꼭대기 둥근 메달: 나무 테 → 금테 → 색 판 → 금 아이콘 + 위 눈."""
    b.prism("WoodDeep", circle_outline(r + 0.2, 0, cz, 22), y - 0.05, y + 0.45)
    b.prism("Gold", circle_outline(r, 0, cz, 22), y - 0.13, y)
    b.prism(k["main"], circle_outline(r - 0.16, 0, cz, 22), y - 0.18, y - 0.1)
    icon(b, k["icon"], 0.0, cz, y - 0.18, r * 0.95)
    b.sphere("Snow", (0, y + 0.15, cz + r + 0.12), 0.45, seg=8, rings=5, scale=(1.7, 1.2, 0.6))
    if k["icon"] == "star":  # 룰렛: 메달 위 금 별
        K.star3d(b, (0, y - 0.1, cz + r + 0.9), 0.6, 0.22, "Gold")


def icon(b, kind, cx, cz, front_y, s):
    if kind == "star":
        K.star3d(b, (cx, front_y - 0.02, cz), s * 0.72, 0.22 * s, "Gold")
    elif kind == "wands":  # 물약: 엇갈린 두 지팡이 + 가운데 작은 별
        for a in (math.radians(40), math.radians(-40)):
            m = T(cx, front_y - 0.1, cz) @ rot_y(a)
            b.box("Gold", (-0.09 * s, -0.08, -0.7 * s), (0.09 * s, 0.08, 0.7 * s), m)
            b.sphere("Gold", (0, 0, 0), 0.2 * s, seg=8, rings=5, matrix=m @ T(0, 0, 0.75 * s))
        K.star3d(b, (cx, front_y - 0.2, cz), 0.32 * s, 0.1, "Cream")
    elif kind == "hammers":
        for a in (math.radians(40), math.radians(-40)):
            K.hammer(b, (cx, 0, cz), 1.25 * s, a, color_head="Gold", color_handle="Gold", facing_y=front_y - 0.12)
    elif kind == "bow":
        bow(b, (cx, front_y - 0.2, cz), s)


def bow(b, c, s):
    """빨간 리본."""
    x, y, z = c
    for sx in (-1, 1):
        b.sphere("Red", (x + sx * 0.6 * s, y, z + 0.1 * s), 0.55 * s, seg=10, rings=6, scale=(1.25, 0.5, 0.8),
                 matrix=rot_y(sx * 0.35))
        tail = [(0, 0), (sx * 0.3, -0.05), (sx * 0.7, -1.1), (sx * 0.45, -0.95), (sx * 0.22, -1.1)]
        b.prism("RedDark", [(x + px * s + sx * 0.05, z + pz * s) for px, pz in tail], y - 0.05, y + 0.1)
    b.sphere("RedDark", (x, y - 0.05, z), 0.28 * s, seg=8, rings=5, scale=(1, 0.8, 1))


def house_sign(b, k, w=SIGN_W, z0=SIGN_Z0, z1=SIGN_Z1, z2=SIGN_Z2, y=SIGN_Y, med_z=MED_Z, med_r=MED_R, text_color="Letter"):
    """집 모양 간판 (정면 기준, 앞면이 y). 뒤 간판은 통째로 180도 돌려 붙인다."""
    outer = house_outline(w, z0, z1, z2)
    b.prism("WoodDeep", outer, y, y + 0.5)
    b.prism("Wood", K.shrink(outer, 0.14), y - 0.06, y + 0.05)
    b.prism("Gold", K.shrink(outer, 0.34), y - 0.1, y - 0.04)
    b.prism(k["main"], K.shrink(outer, 0.48), y - 0.15, y - 0.08)
    face_y = y - 0.15
    # 글자: 네모 부분 안
    K.lettering(b, k["text"], 0.0, (z0 + z1) / 2 + 0.05, face_y, w - 1.6, (z1 - z0) * 0.62, text_color, k["dark"])
    # 간판 윗선 따라 가랜드 + 전구 + 눈
    rnd = random.Random(hash(k["text"]) % 1000)
    pts = [(-w / 2 + 0.1, y - 0.25, z1 + 0.05), (0, y - 0.25, z2 + 0.05), (w / 2 - 0.1, y - 0.25, z1 + 0.05)]
    K.garland_run(b, pts, seed=61, blob_r=0.25, step=0.4, baubles=("Red", "Gold"))
    ns = int(w / 1.0)
    for i in range(ns + 1):
        t = i / ns
        x = -w / 2 + w * t
        z = z1 + (z2 - z1) * (1 - abs(x) / (w / 2)) + 0.25
        b.sphere("Snow", (x, y + 0.2, z), rnd.uniform(0.32, 0.45), seg=8, rings=5, scale=(1.4, 1.3, 0.75))
    # 아래 양 끝 짧은 가랜드
    for sx in (-1, 1):
        K.garland_run(b, K.sag(sx * w / 2, sx * (w / 2 - 2.0), y - 0.25, z0 + 0.15, 0.25, 5), seed=71 + sx,
                      bulbs=False, baubles=("Red",), blob_r=0.22)
    medallion(b, k, y, med_z, med_r)


def awning(b, k):
    """앞 차양: 줄무늬마다 볼록한 띠 + 물결 자락 + 자락 끝 전구 (기존 부스와 같은 모양)."""
    colors = k["awning"]
    def az(y):
        t = (y - AWN_BACK[0]) / (AWN_FRONT[0] - AWN_BACK[0])
        return AWN_BACK[1] + (AWN_FRONT[1] - AWN_BACK[1]) * t + 0.45 * math.sin(math.pi * t)
    thick, steps_y, nu = 0.2, 8, 4
    for i in range(STRIPES):
        x0 = -AWN_X + 2 * AWN_X * i / STRIPES
        x1 = x0 + 2 * AWN_X / STRIPES
        color = colors[i % len(colors)]
        verts, faces = [], []
        for j in range(steps_y + 1):
            t = j / steps_y
            y = AWN_BACK[0] + (AWN_FRONT[0] - AWN_BACK[0]) * t
            z = az(y)
            for u in range(nu + 1):
                x = x0 + (x1 - x0) * u / nu
                puff = 0.12 * math.sin(math.pi * u / nu) * math.sin(math.pi * min(1.0, t * 1.3))
                verts.append((x, y, z + puff))
                verts.append((x, y, z + puff - thick))
        row = 2 * (nu + 1)
        for j in range(steps_y):
            for u in range(nu):
                a = j * row + 2 * u
                faces.append((a, a + row, a + row + 2, a + 2))
                faces.append((a + 1, a + 3, a + row + 3, a + row + 1))
            for u in (0, nu):
                a = j * row + 2 * u
                faces.append((a, a + 1, a + row + 1, a + row))
        b.add(color, verts, faces)
        zf = az(AWN_FRONT[0]) - thick + 0.05
        w = x1 - x0
        flap = [(x0, zf), (x0, zf - 0.2)]
        for s in range(1, 10):
            a = math.pi + math.pi * s / 10
            flap.append(((x0 + x1) / 2 + math.cos(a) * w / 2, zf - 0.2 + math.sin(a) * w * 0.34))
        flap += [(x1, zf - 0.2), (x1, zf)]
        b.prism(color, flap, AWN_FRONT[0] - 0.08, AWN_FRONT[0] + 0.08)
        b.sphere("GlowWarm", ((x0 + x1) / 2, AWN_FRONT[0] - 0.1, zf - 0.2 - w * 0.34 - 0.3), 0.16, seg=8, rings=5,
                 scale=(1, 1, 1.3))
    zf = az(AWN_FRONT[0]) - thick + 0.05
    b.cylinder("Gold", (-AWN_X, AWN_FRONT[0] - 0.12, zf), (AWN_X, AWN_FRONT[0] - 0.12, zf), 0.07, seg=6)
    # 차양을 받치는 쇠 막대 (기둥에서)
    for sx in (-1, 1):
        b.cylinder("Iron", (sx * (AWN_X - 0.2), -D, 7.4), (sx * (AWN_X - 0.2), AWN_FRONT[0] + 0.2, az(AWN_FRONT[0]) - 0.25), 0.06, seg=5)


def back_valance(b):
    """뒤: 차양 대신 간판 밑 가랜드 + 전구 (시안 후면)."""
    K.garland_run(b, K.sag(-HW - 0.2, HW + 0.2, SIGN_Y - 0.3, SIGN_Z0 - 0.15, 0.55, 16), seed=13, blob_r=0.3)


def mirror_into(dst, src, back=True):
    """src Builder의 모양을 (뒤쪽이면 z축 180도 돌려) dst에 붙인다."""
    m = rot_z(math.pi) if back else T(0, 0, 0)
    for color, bm in src.bms.items():
        dst.merge(color, bm, m)
        bm.free()
    src.bms.clear()


def stall_frame(b, k):
    # 마루 (판자 + 앞뒤 디딤 끝 + 눈)
    b.box("WoodDark", (-HW - 0.6, -D - 0.7, 0), (HW + 0.6, D + 0.7, FLOOR - 0.12))
    n = int((2 * HW + 1.2) / 0.85)
    for i in range(n):
        x0 = -HW - 0.6 + (2 * HW + 1.2) * i / n
        b.box("Wood" if i % 2 else "WoodLight", (x0 + 0.03, -D - 0.6, FLOOR - 0.12), (x0 + (2 * HW + 1.2) / n - 0.03, D + 0.6, FLOOR))
    rnd = random.Random(7)
    for i in range(int(4 * D)):
        sx = -1 if i % 2 else 1
        y = -D - 0.7 + (2 * D + 1.4) * rnd.random()
        K.snow_pile(b, (sx * (HW + 0.9), y, 0.05), 0.8, seed=200 + i)
    for i, (x, y) in enumerate(((-HW - 1.0, -D - 1.0), (HW + 1.0, -D - 1.0), (-HW - 1.0, D + 1.0), (HW + 1.0, D + 1.0))):
        K.snow_pile(b, (x, y, 0.05), 1.0, seed=230 + i)
    # 기둥 4개 (기둥 머리 + 아래 받침)
    for sx in (-1, 1):
        for sy in (-1, 1):
            x, y = sx * HW, sy * D
            b.box("WoodDark", (x - POST / 2, y - POST / 2, FLOOR), (x + POST / 2, y + POST / 2, roof_z(x)))
            b.box("WoodDeep", (x - 0.55, y - 0.55, FLOOR), (x + 0.55, y + 0.55, FLOOR + 0.5))
            b.box("WoodDeep", (x - 0.55, y - 0.55, EZ - 1.0), (x + 0.55, y + 0.55, EZ - 0.6))
            K.lantern(b, x + sx * POST / 2, y, 7.0, sx)
        # 옆 가로 보 (처마) + 옆 아래 판자 벽 (허리 높이까지: 앞뒤로 들여다보이게 옆만 낮게 막는다)
        b.box("WoodDark", (sx * HW - 0.3, -D, EZ - 0.75), (sx * HW + 0.3, D, EZ - 0.2))
        z = FLOOR
        row = 0
        while z < 3.0:
            z1 = min(z + 0.8, 3.0)
            b.box("Wood" if row % 2 == 0 else "WoodLight", (sx * HW - 0.15, -D, z), (sx * HW + 0.15, D, z1 - 0.05))
            z, row = z1, row + 1
        b.box("WoodDeep", (sx * HW - 0.25, -D, 3.0), (sx * HW + 0.25, D, 3.25))
    # 앞뒤 가로 보 (간판 밑)
    for sy in (-1, 1):
        b.box("WoodDark", (-HW, sy * D - 0.3, EZ - 0.75), (HW, sy * D + 0.3, EZ - 0.2))
    # 박공 안쪽 판 (지붕 밑 삼각형, 앞뒤)
    for sy in (-1, 1):
        tri = [(-HW, EZ - 0.2), (HW, EZ - 0.2), (HW, roof_z(HW)), (0, RZ - 0.05), (-HW, roof_z(-HW))]
        b.prism(k["dark"] if k["main"] != "GreenDark" else "WoodDark", tri, sy * D - 0.15, sy * D + 0.15)
    gable_roof(b, k["main"], "WoodDeep")
    eave_lights(b)
    # 앞뒤 간판 (같은 모양을 뒤로 돌려 하나 더) + 앞 차양 / 뒤 가랜드
    for back in (False, True):
        s = Builder("tmp")
        house_sign(s, k)
        if back:
            back_valance(s)
        else:
            awning(s, k)
        mirror_into(b, s, back)


def side_cabinet(b, sx, items):
    """옆 벽 안쪽 낮은 장 (뒤쪽 절반). 뒤에서 들여다보면 보인다."""
    x0, x1 = sorted((sx * (HW - 0.25), sx * (HW - 1.65)))
    y0, y1 = 0.3, D - 0.4
    b.box("WoodDark", (x0, y0, FLOOR), (x1, y1, 3.0))
    b.box("WoodLight", (x0 - 0.08, y0 - 0.08, 3.0), (x1 + 0.08, y1 + 0.08, 3.18))
    xm = (x0 + x1) / 2
    face = x0 - 0.02 if sx > 0 else x1 + 0.02  # 안쪽 면
    for z in (1.1, 2.0):
        b.box("WoodDeep", (min(face, xm), y0 + 0.15, z), (max(face, xm), y1 - 0.15, z + 0.12))
    items(b, xm, (y0 + y1) / 2, 3.18)


def gifts_on(b, x, y, z, seed=0):
    rnd = random.Random(seed)
    K.gift(b, (x, y - 0.9, z), (1.1, 1.0, 0.9), "Red", "Gold", rnd.uniform(-0.3, 0.3))
    K.gift(b, (x, y + 0.6, z), (1.0, 1.0, 1.2), "GreenDark", "Red", rnd.uniform(-0.3, 0.3))
    K.gift(b, (x, y + 0.6, z + 1.2), (0.7, 0.7, 0.6), "Gold", "Red", rnd.uniform(-0.3, 0.3))


def counter(b, k):
    """앞 계산대: 몸통 + 색 판자 앞판 + 윗판 + 가운데 방패 걸개."""
    b.box("WoodDark", (-HW + 0.4, COUNTER_Y + 0.15, FLOOR), (HW - 0.4, COUNTER_Y + 1.5, COUNTER_TOP - 0.3))
    n = int((2 * HW - 1.0) / 0.95)
    for i in range(n):
        x0 = -HW + 0.5 + (2 * HW - 1.0) * i / n
        x1 = x0 + (2 * HW - 1.0) / n - 0.07
        b.box(k["plank"] if i % 3 else "WoodLight", (x0, COUNTER_Y, FLOOR + 0.4), (x1, COUNTER_Y + 0.2, COUNTER_TOP - 0.3))
    b.box("WoodDeep", (-HW + 0.4, COUNTER_Y - 0.05, FLOOR), (HW - 0.4, COUNTER_Y + 0.25, FLOOR + 0.4))
    b.box("WoodLight", (-HW + 0.1, COUNTER_Y - 0.4, COUNTER_TOP - 0.3), (HW - 0.1, COUNTER_Y + 1.6, COUNTER_TOP))
    shield(b, k, COUNTER_Y - 0.04, COUNTER_TOP - 0.45)
    K.garland_run(b, K.sag(-HW + 0.2, HW - 0.2, COUNTER_Y - 0.5, COUNTER_TOP - 0.2, 0.3, 14), seed=11, baubles=("Red", "Gold"))


def shield(b, k, y, top, w=1.9, h=1.2, point=0.55):
    b.prism("Gold", banner_outline(w + 0.2, top + 0.05, h + 0.05, point + 0.1), y - 0.08, y)
    b.prism(k["main"], banner_outline(w, top, h, point), y - 0.15, y - 0.07)
    K.star3d(b, (0, y - 0.2, top - h * 0.55), 0.42, 0.12, "Gold")


def center_rack(b, levels, items_front, items_back, z_top=8.0, y=1.4, depth=1.6):
    """가운데 양면 진열대: 앞(광장)과 뒤(트리 구역) 양쪽에 물건을 놓는다."""
    x0, x1 = -HW + 1.9, HW - 1.9
    for sx in (x0, x1):
        b.box("WoodDark", (sx - 0.2, y - depth / 2, FLOOR), (sx + 0.2, y + depth / 2, z_top))
    b.box("WoodDeep", (x0, y - 0.08, FLOOR + 1.0), (x1, y + 0.08, z_top - 0.2))  # 가운데 칸막이
    for z in levels:
        b.box("WoodLight", (x0, y - depth / 2, z - 0.15), (x1, y + depth / 2, z))
        b.box("WoodDark", (x0, y - depth / 2 - 0.04, z - 0.32), (x1, y - depth / 2 + 0.08, z - 0.15))
        b.box("WoodDark", (x0, y + depth / 2 - 0.08, z - 0.32), (x1, y + depth / 2 + 0.04, z - 0.15))
    b.box("WoodDark", (x0 - 0.2, y - depth / 2, z_top), (x1 + 0.2, y + depth / 2, z_top + 0.25))
    # 위 장식: 화환 (양면)
    for sy in (-1, 1):
        K.wreath(b, (0, y + sy * (depth / 2 + 0.25), z_top + 1.0), 0.6, seed=90 + sy, facing=0 if sy < 0 else math.pi)
    for z in levels:
        items_front(b, x0 + 0.6, x1 - 0.6, y - depth / 4, z)
        items_back(b, x0 + 0.6, x1 - 0.6, y + depth / 4, z)


# ---------------------------------------------------------------- 부스별 소품
POTIONS = ["PotionPink", "PotionPurple", "PotionGreen", "PotionBlue", "PotionYellow", "PotionRed"]


def potion_row(seed):
    def f(b, x0, x1, y, z):
        rnd = random.Random(seed + int(z * 10) + int(y * 7))
        x, i = x0, rnd.randint(0, 5)
        while x < x1:
            r = rnd.uniform(0.28, 0.38)
            K.flask(b, (x + r, y, z), r, POTIONS[i % 6], round_body=rnd.random() < 0.6, h=rnd.uniform(0.75, 1.0))
            x += 2 * r + rnd.uniform(0.2, 0.35)
            i += 1
    return f


def props_potion(b, k):
    counter(b, k)
    center_rack(b, (4.6, 6.6), potion_row(1), potion_row(5))
    # 계산대 위: 가운데 큰 병, 병 상자 둘, 작은 병
    b.cylinder("WoodDark", (0, -2.6, COUNTER_TOP), (0, -2.6, COUNTER_TOP + 0.2), 0.85, seg=14)
    K.flask(b, (0, -2.6, COUNTER_TOP + 0.2), 0.8, "PotionPink")
    for cx, seed in ((-4.4 * F, 0), (4.0 * F, 3)):
        K.crate(b, (cx, -2.4, COUNTER_TOP), (2.2, 1.3, 0.8))
        for i in range(3):
            K.flask(b, (cx - 0.7 + i * 0.7, -2.4, COUNTER_TOP + 0.12), 0.26, POTIONS[(i + seed) % 6], round_body=i % 2 == 0, h=0.8)
    for x, c in ((-1.8, "PotionGreen"), (1.7, "PotionBlue"), (6.0 * F, "PotionYellow"), (-6.1 * F, "PotionRed"), (-2.6 * F, "PotionPurple"), (2.6 * F, "PotionPink")):
        K.flask(b, (x, -2.6, COUNTER_TOP), 0.26, c, round_body=False, h=0.7)
    def cab_left(b_, x, y, z):
        for j, yy in enumerate((y - 1.1, y - 0.3, y + 0.5, y + 1.3)):
            K.flask(b_, (x, yy, z), 0.3, POTIONS[j], round_body=j % 2 == 0, h=0.85)

    def cab_right(b_, x, y, z):
        K.crate(b_, (x, y, z), (1.2, 2.2, 0.8))
        for j, yy in enumerate((y - 0.6, y + 0.1, y + 0.8)):
            K.flask(b_, (x, yy, z + 0.12), 0.26, POTIONS[j + 2], round_body=False, h=0.8)

    side_cabinet(b, -1, cab_left)
    side_cabinet(b, 1, cab_right)
    # 매단 별·눈송이 (앞)
    for x, y, kind in ((-4.6 * F, -1.0, "star"), (4.6 * F, -1.0, "flake"), (-1.6 * F, -1.0, "flake"), (1.6 * F, -1.0, "star")):
        K.hang(b, x, y, EZ - 0.2, 8.9)
        if kind == "star":
            K.star3d(b, (x, y, 8.3), 0.55, 0.2, "Gold")
        else:
            K.snowflake(b, (x, y, 8.4), 0.5)
    for sx in (-1, 1):
        K.wreath(b, (sx * HW, -D - 0.5, 5.2), 0.55, seed=420 + sx)


BOOK_COLORS = ["BookRed", "BookBlue", "BookGreen", "Wood", "BookRed", "BookBlue"]


def upgrade_row(seed):
    def f(b, x0, x1, y, z):
        rnd = random.Random(seed + int(z * 10) + int(y * 7))
        x, i = x0, 0
        while x < x1 - 0.8:
            kind = rnd.choice(("books", "box", "scroll", "gear"))
            if kind == "books":
                zz = z
                for j in range(rnd.randint(2, 3)):
                    h = rnd.uniform(0.2, 0.3)
                    K.book(b, (x + 0.6, y, zz), (1.1, 0.75, h), BOOK_COLORS[(i + j) % 6], rot=rnd.uniform(-0.2, 0.2))
                    zz += h
                x += 1.4
            elif kind == "box":
                b.box("RedPlank", (x, y - 0.4, z), (x + 0.9, y + 0.4, z + 0.7))
                K.star3d(b, (x + 0.45, y - 0.42, z + 0.35), 0.25, 0.06, "Gold")
                x += 1.2
            elif kind == "scroll":
                K.scroll(b, (x + 0.6, y, z + 0.2), 1.1, 0.18, rot=rnd.uniform(-0.2, 0.2))
                x += 1.4
            else:
                b.prism("Gold", gear_outline(0.42), y - 0.1, y + 0.1, T(x + 0.45, 0, z + 0.45))
                x += 1.0
            i += 1
    return f


def props_upgrade(b, k):
    counter(b, k)
    center_rack(b, (4.6, 6.6), upgrade_row(1), upgrade_row(7))
    # 계산대 위: 두루마리 더미 / 금 별 상자 / 책 더미 + 망치
    for j, (dx, dz, rot) in enumerate(((0, 0, 0.3), (0.2, 0.34, 0.1), (-0.15, 0.34, 0.55))):
        K.scroll(b, (-4.6 * F + dx, -2.5, COUNTER_TOP + 0.24 + dz), 1.9, 0.24, rot=rot)
    b.box("RedPlank", (-0.8, -2.9, COUNTER_TOP), (0.8, -1.9, COUNTER_TOP + 1.2))
    b.box("Gold", (-0.85, -2.95, COUNTER_TOP + 1.0), (0.85, -1.85, COUNTER_TOP + 1.15))
    K.star3d(b, (0, -2.96, COUNTER_TOP + 0.55), 0.42, 0.1, "Gold")
    z = COUNTER_TOP
    for j in range(3):
        K.book(b, (4.3 * F, -2.4, z), (1.6 - j * 0.1, 1.0, 0.3), BOOK_COLORS[j + 1], rot=0.1 * j)
        z += 0.3
    K.hammer(b, (2.3 * F, -2.7, COUNTER_TOP + 0.6), 1.1, math.radians(70))
    for x in (-2.6 * F, 6.6 * F):  # 양 끝 보물상자·톱니바퀴
        K.crate(b, (x, -2.4, COUNTER_TOP), (1.6, 1.2, 0.8))
        b.prism("Gold", gear_outline(0.45), -2.45, -2.3, T(x, 0, COUNTER_TOP + 1.3))
    def cab_left(b_, x, y, z):
        K.crate(b_, (x, y - 0.6, z), (1.2, 1.4, 0.8))
        K.scroll(b_, (x, y + 1.0, z + 0.2), 1.0, 0.2, rot=1.4)

    def cab_right(b_, x, y, z):
        for j in range(3):
            K.book(b_, (x, y, z + 0.28 * j), (1.0, 1.4, 0.28), BOOK_COLORS[j], rot=0.15 * j)

    side_cabinet(b, -1, cab_left)
    side_cabinet(b, 1, cab_right)
    for x, y, c in ((-4.6 * F, -1.0, "Gold"), (4.6 * F, -1.0, "Red"), (-1.6 * F, -1.0, "Red"), (1.6 * F, -1.0, "Gold")):
        K.hang(b, x, y, EZ - 0.2, 8.9)
        K.star3d(b, (x, y, 8.3), 0.55, 0.2, c)
    for sx in (-1, 1):
        K.wreath(b, (sx * HW, -D - 0.5, 5.2), 0.6, seed=520 + sx)


SLOT_SCALE = 0.7  # 원래 높이 11.4 -> 8.0, 폭 7.1 -> 5.0, 깊이 4.25 -> 3.0
SLOT_XS = (-7.0, 0.0, 7.0)  # 한 줄 세 대
SLOT_DECIMATE = 0.4  # 여섯 대라 면 수를 줄인다 (한 대 약 3.3만 -> 1.3만 삼각형)
SLOT_BACK_GAP = 0.15  # 앞줄과 뒷줄 등 사이 반쪽
SEAT_TOP = 2.3  # 의자 방석 윗면 높이 (마루 위)


def chair(b, c, facing):
    """슬롯머신 앞 의자: 나무 다리 넷 + 빨간 둥근 방석 + 금테 + 등받이 (등받이는 슬롯머신 반대쪽).
    facing: 앉은 사람이 보는 쪽 z축 회전 (0이면 -Y를 본다)."""
    x, y, z = c
    m = T(x, y, z) @ rot_z(facing)
    def P(px, py, pz):
        return tuple(m @ Vector((px, py, pz)))
    seat = SEAT_TOP - 0.35
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.cylinder("WoodDark", P(sx * 0.55, sy * 0.55, 0), P(sx * 0.5, sy * 0.5, seat), 0.12, seg=6)
    for sy in (-1, 1):  # 다리 사이 가로대
        b.cylinder("WoodDeep", P(-0.52, sy * 0.52, 0.7), P(0.52, sy * 0.52, 0.7), 0.06, seg=4)
    b.cylinder("WoodLight", P(0, 0, seat), P(0, 0, seat + 0.15), 0.85, seg=16)
    b.cylinder("Gold", P(0, 0, seat + 0.13), P(0, 0, seat + 0.2), 0.9, seg=16)
    b.cylinder("Red", P(0, 0, seat + 0.18), P(0, 0, SEAT_TOP), 0.8, seg=16, r2=0.7)
    # 등받이: 뒤쪽(+Y, 보는 쪽 반대) 두 기둥 + 둥근 판
    for sx in (-1, 1):
        b.cylinder("WoodDark", P(sx * 0.5, 0.62, seat), P(sx * 0.55, 0.78, seat + 1.9), 0.1, seg=6)
    back = [(math.cos(t) * 0.75, seat + 1.4 + math.sin(t) * 0.55) for t in [math.pi * i / 12 for i in range(13)]]
    b.add("WoodDark", [P(px, 0.74, pz) for px, pz in back] + [P(px, 0.86, pz) for px, pz in back],
          [tuple(range(12, -1, -1)), tuple(range(13, 26))] + [(i, i + 1, 14 + i, 13 + i) for i in range(12)] + [(12, 0, 13, 25)])
    b.box("Red", (-0.62, 0.66, seat + 0.75), (0.62, 0.74, seat + 1.55), m)
    K.star3d(b, P(0, 0.62, seat + 1.15), 0.28, 0.06, "Gold")


def props_roulette(b, k):
    """슬롯머신 여섯 대: 앞(광장)을 보는 세 대와 뒤(트리 구역)를 보는 세 대가 등을 맞대고, 앞마다 의자가 있다.
    슬롯머신은 원래 모델(SlotMachine.blend)이다. 메시 한 개 삼각형 한도 때문에 대마다 따로 모은다 (Booth2Roulette_M<번호>_<색>)."""
    extra = []
    back_off = 1.85 * SLOT_SCALE
    y0 = back_off + SLOT_BACK_GAP  # 원점이 등에서 이만큼 앞
    i = 0
    for side in (-1, 1):  # -1: 앞줄(광장), 1: 뒷줄(트리 구역)
        for x in SLOT_XS:
            i += 1
            mb = Builder(f"Booth2Roulette_M{i}")
            K.slot_machine(mb, (x if side < 0 else -x, side * y0, FLOOR), SLOT_SCALE, max_top=EZ - 0.8,
                           turn=0.0 if side < 0 else math.pi, decimate=SLOT_DECIMATE)
            extra.append(mb)
            # 의자: 슬롯머신 앞 (앞줄은 -Y쪽에서 -Y의 반대, 즉 슬롯머신을 본다)
            front = side * (y0 + 2.4 * SLOT_SCALE + 1.35)  # 슬롯머신 앞면(원래 -2.4) 앞 1.35
            chair(b, (x, front, FLOOR), 0.0 if side > 0 else math.pi)
    # 등 사이 칸막이 (얇은 빨간 판 + 금 별, 위로 살짝)
    top = FLOOR + 11.41 * SLOT_SCALE
    b.box("RedDark", (-HW + 1.2, -0.12, FLOOR), (HW - 1.2, 0.12, top - 0.6))
    for x in (-10.0, 10.0):
        K.gift(b, (x * HW / 11.5, -1.2, FLOOR), (1.4, 1.3, 1.1), "Red", "Gold", 0.2)
        K.gift(b, (x * HW / 11.5, 1.2, FLOOR), (1.3, 1.2, 1.0), "GreenDark", "Gold", -0.2)
        K.gift(b, (x * HW / 11.5, 1.2, FLOOR + 1.0), (0.8, 0.8, 0.7), "Gold", "Red", 0.3)
    # 매단 진저브레드·하트 쿠키 (앞뒤 모두) + 기둥 화환
    for sy in (-1, 1):
        for x, kind in ((-3.5, "ginger"), (3.5, "heart")):
            y = sy * (D - 0.6)
            K.hang(b, x, y, EZ - 0.2, 9.2)
            if kind == "ginger":
                K.gingerbread(b, (x, y, 8.5), 1.1, facing=0 if sy < 0 else math.pi)
            else:
                K.heart_cookie(b, (x, y, 8.8), 0.9, facing=0 if sy < 0 else math.pi)
        for sx in (-1, 1):
            K.wreath(b, (sx * HW, sy * (D + 0.5), 5.2), 0.55, seed=320 + sx + sy * 3, facing=0 if sy < 0 else math.pi)
    return extra


# ---------------------------------------------------------------- 트리효과 부스 (유리 온실)
GH_HW, GH_D = 12.0, 4.9  # 옆벽 x, 앞뒤 y
GH_CH, GH_CX = 2.4, 8.6  # 모서리 깎은 곳: 옆벽은 y ±GH_CH까지, 앞뒤 벽은 x ±GH_CX까지
GH_EZ, GH_RZ = 9.2, 13.0  # 처마, 용마루
GH_RIDGE_X = 6.8
DOOR_X = 4.2  # 가운데 입구 반쪽 폭 (앞뒤 모두 열림)
DOOR_Z = 8.2
KICK = 1.4  # 아래 철판 높이

PLAN = [(-GH_CX, -GH_D), (GH_CX, -GH_D), (GH_HW, -GH_CH), (GH_HW, GH_CH), (GH_CX, GH_D), (-GH_CX, GH_D),
        (-GH_HW, GH_CH), (-GH_HW, -GH_CH)]


def bar(b, a, c, r=0.13, color="FrameGreen"):
    b.cylinder(color, a, c, r, seg=6)


def glass_panel(b, pts, t=0.06, color="GlassWarm"):
    """얇은 유리판 (양면). pts: 같은 평면의 꼭짓점들 (볼록)."""
    vs = [Vector(p) for p in pts]
    n = (vs[1] - vs[0]).cross(vs[2] - vs[0]).normalized() * (t / 2)
    front = [tuple(v + n) for v in vs]
    back = [tuple(v - n) for v in vs]
    m = len(vs)
    faces = [tuple(range(m)), tuple(range(2 * m - 1, m - 1, -1))]
    for i in range(m):
        j = (i + 1) % m
        faces.append((i, m + i, m + j, j))
    b.add(color, front + back, faces)


def wall_segment(b, p0, p1, door=False, mull=3):
    """평면도의 한 변 p0→p1 벽: 아래 철판 + 유리 칸 + 세로살. door면 가운데를 비운다."""
    (x0, y0), (x1, y1) = p0, p1
    L = math.hypot(x1 - x0, y1 - y0)
    def at(t, z):
        return (x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, z)
    spans = [(0.0, 1.0)]
    if door:
        a = (L / 2 - DOOR_X) / L
        spans = [(0.0, a), (1 - a, 1.0)]
    for t0, t1 in spans:
        nseg = max(1, round((t1 - t0) * L / 2.2))
        for i in range(nseg):
            s0 = t0 + (t1 - t0) * i / nseg
            s1 = t0 + (t1 - t0) * (i + 1) / nseg
            glass_panel(b, [at(s0, KICK), at(s1, KICK), at(s1, GH_EZ), at(s0, GH_EZ)])
        for i in range(nseg + 1):
            s = t0 + (t1 - t0) * i / nseg
            bar(b, at(s, FLOOR), at(s, GH_EZ), 0.12 if 0 < i < nseg else 0.22)
        # 아래 철판 (두께)
        a0, a1 = at(t0, FLOOR), at(t1, KICK)
        nx, ny = -(y1 - y0) / L * 0.12, (x1 - x0) / L * 0.12
        quad = [(a0[0] - nx, a0[1] - ny), (a1[0] - nx, a1[1] - ny), (a1[0] + nx, a1[1] + ny), (a0[0] + nx, a0[1] + ny)]
        verts = [(x, y, FLOOR) for x, y in quad] + [(x, y, KICK) for x, y in quad]
        b.add("FrameGreenDark", verts, [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)])
        # 가로살 (허리·위)
        for z in (KICK, 5.2):
            bar(b, at(t0, z), at(t1, z), 0.1)
    bar(b, at(0, GH_EZ), at(1, GH_EZ), 0.2)  # 처마 보
    if door:  # 입구 위 가로 보 + 아치
        a = (L / 2 - DOOR_X) / L
        bar(b, at(a, DOOR_Z), at(1 - a, DOOR_Z), 0.2)
        glass_panel(b, [at(a, DOOR_Z), at(1 - a, DOOR_Z), at(1 - a, GH_EZ), at(a, GH_EZ)])


def greenhouse_roof(b):
    r1, r2 = (-GH_RIDGE_X, 0, GH_RZ), (GH_RIDGE_X, 0, GH_RZ)
    eave = [(x, y, GH_EZ) for x, y in PLAN]
    faces = []
    for i in range(len(eave)):
        a, c = eave[i], eave[(i + 1) % len(eave)]
        mx = (a[0] + c[0]) / 2
        if abs(a[1] - c[1]) < 1e-6 and abs(a[0]) == abs(c[0]) == GH_CX:  # 앞·뒤 변: 사다리꼴
            faces.append([a, c, r2, r1] if a[0] < c[0] else [a, c, r1, r2])
        else:
            faces.append([a, c, r1 if mx < 0 else r2])
    for f in faces:
        glass_panel(b, f, t=0.05)
        for i in range(len(f)):
            bar(b, f[i], f[(i + 1) % len(f)], 0.14)
        # 가운데 살 (처마에서 용마루로)
        a, c = Vector(f[0]), Vector(f[1])
        for t in (0.33, 0.66):
            p = a.lerp(c, t)
            top = Vector(f[2]) if len(f) == 3 else Vector(f[3]).lerp(Vector(f[2]), t)
            bar(b, tuple(p), tuple(top), 0.08)
    bar(b, r1, r2, 0.2)
    # 눈: 용마루와 처마 따라
    rnd = random.Random(5)
    for i in range(9):
        x = -GH_RIDGE_X + 2 * GH_RIDGE_X * i / 8
        b.sphere("Snow", (x, 0, GH_RZ + 0.35), rnd.uniform(0.5, 0.7), seg=8, rings=5, scale=(1.3, 1.5, 0.6))
    for i in range(len(PLAN)):
        (x0, y0), (x1, y1) = PLAN[i], PLAN[(i + 1) % len(PLAN)]
        L = math.hypot(x1 - x0, y1 - y0)
        for j in range(int(L / 1.1) + 1):
            t = (j + 0.5) / (int(L / 1.1) + 1)
            x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
            k = 0.92
            b.sphere("Snow", (x * k, y * k, GH_EZ + 0.4), rnd.uniform(0.38, 0.5), seg=8, rings=5, scale=(1.3, 1.3, 0.6))
    # 처마 전구
    for i in range(len(PLAN)):
        (x0, y0), (x1, y1) = PLAN[i], PLAN[(i + 1) % len(PLAN)]
        L = math.hypot(x1 - x0, y1 - y0)
        n = max(2, int(L / 1.0))
        for j in range(n):
            t = (j + 0.5) / n
            x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
            b.sphere("GlowWarm", (x * 1.02, y * 1.02, GH_EZ - 0.35 - 0.2 * math.sin(math.pi * t)), 0.15, seg=6, rings=4)


def tree_sign(b):
    """입구 위 간판 (정면 기준): 초록 판 + 금 글자 + 위 리본. 뒤는 돌려 붙인다."""
    k = {"text": "트리효과 부스", "main": "GreenDark", "dark": "FrameGreenDark", "icon": "bow"}
    y = -GH_D - 0.35
    w, z0, z1, z2 = 15.0, 9.5, 12.2, 13.4
    outer = house_outline(w, z0, z1, z2)
    b.prism("FrameGreenDark", outer, y, y + 0.5)
    b.prism("Gold", K.shrink(outer, 0.2), y - 0.08, y)
    b.prism("GreenDark", K.shrink(outer, 0.36), y - 0.13, y - 0.06)
    K.lettering(b, k["text"], 0.0, (z0 + z1) / 2 + 0.05, y - 0.13, w - 1.4, (z1 - z0) * 0.62, "Letter", "FrameGreenDark")
    rnd = random.Random(77)
    for i in range(16):
        t = i / 15
        x = -w / 2 + w * t
        z = z1 + (z2 - z1) * (1 - abs(x) / (w / 2)) + 0.22
        b.sphere("Snow", (x, y + 0.2, z), rnd.uniform(0.32, 0.45), seg=8, rings=5, scale=(1.4, 1.3, 0.75))
    K.garland_run(b, [(-w / 2 + 0.1, y - 0.25, z1), (0, y - 0.25, z2), (w / 2 - 0.1, y - 0.25, z1)], seed=81, blob_r=0.24,
                  step=0.4, baubles=("Red", "Gold"))
    bow(b, (0, y - 0.3, z2 + 0.9), 1.2)
    # 입구 양옆 가랜드 (문틀 따라)
    for sx in (-1, 1):
        K.garland_run(b, [(sx * DOOR_X, -GH_D - 0.3, FLOOR + 0.3), (sx * DOOR_X, -GH_D - 0.3, DOOR_Z)], seed=90 + sx, blob_r=0.24,
                      bulbs=True, baubles=("Red",))
    K.garland_run(b, K.sag(-DOOR_X, DOOR_X, -GH_D - 0.3, DOOR_Z, 0.5, 10), seed=95, blob_r=0.24)
    K.lantern(b, -DOOR_X - 0.3, -GH_D - 0.2, 6.6, -1)
    K.lantern(b, DOOR_X + 0.3, -GH_D - 0.2, 6.6, 1)


def xmas_tree(b, c, h, seed=1, lights=True):
    """층층이 원뿔 트리 + 방울 + 전구 + 금 별."""
    x, y, z = c
    rnd = random.Random(seed)
    b.cylinder("WoodDeep", (x, y, z), (x, y, z + h * 0.12), h * 0.05, seg=8)
    tiers = 4
    for i in range(tiers):
        z0 = z + h * (0.1 + 0.2 * i)
        r = h * (0.36 - 0.07 * i)
        b.cylinder("TreeGreen" if i % 2 == 0 else "TreeGreenLight", (x, y, z0), (x, y, z0 + h * 0.32), r, seg=14, r2=r * 0.25)
        n = 7 - i
        for j in range(n):
            a = 2 * math.pi * j / n + rnd.uniform(0, 0.4) + i
            rr = r * 0.82
            p = (x + math.cos(a) * rr, y + math.sin(a) * rr, z0 + h * 0.04)
            b.sphere(("Red", "Gold", "BookBlue")[(i + j) % 3], p, h * 0.03, seg=6, rings=4)
            if lights:
                a2 = a + 0.45
                b.sphere("GlowWarm", (x + math.cos(a2) * r * 0.6, y + math.sin(a2) * r * 0.6, z0 + h * 0.13), h * 0.018, seg=5, rings=3)
    K.star3d(b, (x, y, z + h * 1.0), h * 0.08, h * 0.03, "Gold")
    K.star3d(b, (x, y, z + h * 1.0), h * 0.08, h * 0.03, "Gold", facing=math.pi / 2)


def pedestal(b, c, r=1.0, h=1.2):
    x, y, z = c
    b.cylinder("WoodDark", (x, y, z), (x, y, z + h), r, seg=14)
    b.cylinder("Gold", (x, y, z + h - 0.1), (x, y, z + h + 0.02), r + 0.06, seg=14)
    return z + h + 0.02


def strawberry_rug(b, c, r, tilt=0.0):
    x, y, z = c
    m = T(x, y, z) @ rot_x(tilt)
    b.cylinder("Strawberry", tuple(m @ Vector((0, 0, 0))), tuple(m @ Vector((0, 0, 0.08))), r, seg=20)
    rnd = random.Random(3)
    for i in range(14):
        a, rr = rnd.uniform(0, 2 * math.pi), r * math.sqrt(rnd.random()) * 0.85
        b.sphere("Seed", tuple(m @ Vector((math.cos(a) * rr, math.sin(a) * rr, 0.1))), 0.07, seg=5, rings=3, scale=(1, 1.4, 0.5))
    for i in range(5):
        a = 2 * math.pi * i / 5
        b.sphere("Garland", tuple(m @ Vector((math.cos(a) * r * 0.25, r * 0.8 + math.sin(a) * r * 0.2, 0.12))), r * 0.16, seg=6, rings=4,
                 scale=(1.6, 0.8, 0.4))


def leaf_pile(b, c, r, seed=1):
    x, y, z = c
    rnd = random.Random(seed)
    for i in range(26):
        a, rr = rnd.uniform(0, 2 * math.pi), r * math.sqrt(rnd.random())
        hz = (1 - rr / r) * r * 0.45
        b.sphere(("Leaf1", "Leaf2", "Leaf3")[i % 3], (x + math.cos(a) * rr, y + math.sin(a) * rr, z + hz), 0.28, seg=6, rings=3,
                 scale=(1.4, 0.8, 0.3), matrix=rot_z(rnd.uniform(0, 3)))


def bolt(b, c, h):
    x, y, z = c
    pts = [(0.0, 0.0), (0.35, -0.38), (0.1, -0.42), (0.45, -1.0), (-0.15, -0.35), (0.1, -0.31), (-0.2, 0.0)]
    b.prism("Bolt", [(x + px * h, z + pz * h) for px, pz in pts], y - 0.08, y + 0.08)


def flame(b, c, s, seed=1):
    x, y, z = c
    rnd = random.Random(seed)
    for i in range(7):
        a = 2 * math.pi * i / 7
        b.sphere("Flame", (x + math.cos(a) * 0.35 * s, y + math.sin(a) * 0.35 * s, z + rnd.uniform(0.2, 0.5) * s), 0.32 * s,
                 seg=6, rings=4, scale=(0.8, 0.8, 1.9))
    b.sphere("Bolt", (x, y, z + 0.4 * s), 0.3 * s, seg=6, rings=4, scale=(0.9, 0.9, 1.6))


def grass_patch(b, c, r, seed=1):
    x, y, z = c
    b.cylinder("Garland", (x, y, z), (x, y, z + 0.12), r, seg=16)
    rnd = random.Random(seed)
    for i in range(30):
        a, rr = rnd.uniform(0, 2 * math.pi), r * 0.9 * math.sqrt(rnd.random())
        p = (x + math.cos(a) * rr, y + math.sin(a) * rr, z + 0.1)
        b.cylinder("GarlandLight" if i % 2 else "Garland", p, (p[0] + rnd.uniform(-0.05, 0.05), p[1], p[2] + rnd.uniform(0.25, 0.45)), 0.05,
                   seg=3, r2=0.01)


def confetti(b, c, r, seed=1):
    x, y, z = c
    rnd = random.Random(seed)
    cols = ("PotionPink", "PotionYellow", "PotionBlue", "PotionGreen", "Red", "Gold")
    for i in range(40):
        a, rr, h = rnd.uniform(0, 2 * math.pi), r * math.sqrt(rnd.random()), rnd.uniform(0, 2.6)
        m = T(x + math.cos(a) * rr, y + math.sin(a) * rr, z + h) @ rot_x(rnd.uniform(0, 3)) @ rot_z(rnd.uniform(0, 3))
        b.box(cols[i % 6], (-0.1, -0.02, -0.06), (0.1, 0.02, 0.06), m)


def make_treefx():
    b = Builder("Booth2TreeFx")
    # 바닥: 나무 마루 (팔각) + 눈
    verts = [(x * 1.06, y * 1.06, 0) for x, y in PLAN] + [(x * 1.06, y * 1.06, FLOOR) for x, y in PLAN]
    n = len(PLAN)
    faces = [tuple(range(n - 1, -1, -1)), tuple(range(n, 2 * n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    b.add("WoodDark", verts, faces)
    for i in range(14):  # 마루 판자 줄
        x = -GH_HW + 0.8 + i * (2 * GH_HW - 1.6) / 13
        span = GH_D if abs(x) <= GH_CX else GH_CH + (GH_D - GH_CH) * (GH_HW - abs(x)) / (GH_HW - GH_CX)
        b.box("WoodLight", (x - 0.04, -span * 0.98, FLOOR), (x + 0.04, span * 0.98, FLOOR + 0.02))
    rnd = random.Random(9)
    for i, (x, y) in enumerate(PLAN):
        K.snow_pile(b, (x * 1.12, y * 1.12, 0.05), 1.0, seed=300 + i)
    # 벽 8면 (앞·뒤는 가운데 입구)
    for i in range(n):
        p0, p1 = PLAN[i], PLAN[(i + 1) % n]
        door = abs(p0[1] - p1[1]) < 1e-6 and abs(p0[1]) == GH_D
        wall_segment(b, p0, p1, door=door)
    greenhouse_roof(b)
    for back in (False, True):
        s = Builder("tmp")
        tree_sign(s)
        mirror_into(b, s, back)
    # 안: 가운데 둥근 단 + 큰 트리 + 마법진 + 선물
    b.cylinder("WoodLight", (0, 0, FLOOR), (0, 0, FLOOR + 0.5), 2.6, seg=24)
    b.cylinder("Gold", (0, 0, FLOOR + 0.42), (0, 0, FLOOR + 0.55), 2.68, seg=24)
    ring_r = 3.3
    for i in range(36):  # 마법진: 바닥 빛 고리
        a0, a1 = 2 * math.pi * i / 36, 2 * math.pi * (i + 1) / 36
        b.cylinder("Magic", (math.cos(a0) * ring_r, math.sin(a0) * ring_r, FLOOR + 0.03), (math.cos(a1) * ring_r, math.sin(a1) * ring_r, FLOOR + 0.03), 0.07, seg=4)
    for i in range(5):
        a = math.pi / 2 + 2 * math.pi * i / 5
        b.cylinder("Magic", (math.cos(a) * ring_r, math.sin(a) * ring_r, FLOOR + 0.03),
                   (math.cos(a + 4 * math.pi / 5) * ring_r, math.sin(a + 4 * math.pi / 5) * ring_r, FLOOR + 0.03), 0.05, seg=4)
    xmas_tree(b, (0, 0, FLOOR + 0.55), 8.6, seed=4)
    for i, (x, y, c1, c2) in enumerate(((-1.6, -1.6, "Red", "Gold"), (1.7, -1.4, "GreenDark", "Red"), (1.6, 1.6, "Gold", "Red"),
                                         (-1.7, 1.5, "Red", "Gold"))):
        K.gift(b, (x, y, FLOOR + 0.55), (1.0, 1.0, 0.85), c1, c2, 0.3 * i)
    # 왼쪽 날개: 딸기 러그 (비스듬히 세운 받침대) + 낙엽 더미 + 잔디밭 조각
    z = pedestal(b, (-9.4, -1.6, FLOOR), 1.0, 1.4)
    strawberry_rug(b, (-9.4, -1.6, z + 0.35), 0.9, tilt=-0.6)
    leaf_pile(b, (-9.6, 1.4, FLOOR), 1.3, seed=2)
    z = pedestal(b, (-6.0, 2.6, FLOOR), 0.9, 0.9)
    grass_patch(b, (-6.0, 2.6, z), 0.85)
    # 오른쪽 날개: 벼락 맞는 작은 트리 + 불타는 작은 트리 + 컨페티 트리
    z = pedestal(b, (9.4, -1.6, FLOOR), 0.95, 1.2)
    xmas_tree(b, (9.4, -1.6, z), 2.6, seed=7, lights=False)
    bolt(b, (8.9, -1.6, z + 4.6), 1.8)
    z = pedestal(b, (9.4, 1.6, FLOOR), 0.95, 1.2)
    xmas_tree(b, (9.4, 1.6, z), 2.4, seed=9, lights=False)
    flame(b, (9.4, 1.6, z + 0.4), 1.3, seed=3)
    z = pedestal(b, (6.0, 2.6, FLOOR), 0.9, 0.9)
    xmas_tree(b, (6.0, 2.6, z), 2.2, seed=11, lights=False)
    confetti(b, (6.0, 2.6, z + 1.2), 1.5, seed=5)
    decorate_tree(b)
    return b.finish()



# ---------------------------------------------------------------- 장식 더 넣기 (시안: 미니어처 마켓 부스 사진 두 장)
# 진저브레드·하트 쿠키·사탕지팡이가 줄줄이 매달린 보, 빨간 열매·나무 별 가랜드, 호두까기 인형, 산타 인형, 포인세티아 화분,
# 바구니, 화분 트리, 양말, 액자. 앞(광장)에 만든 장식을 뒤(트리 구역)에도 돌려 붙여 양쪽 모두 꽉 차 보이게 한다.
def candy_cane(b, c, s, facing=0.0):
    m = T(*c) @ rot_z(facing)
    pts = [(0, -1.0)] + [(0.0, -1.0 + 1.6 * i / 6) for i in range(1, 7)]
    for i in range(7):
        a = math.pi * i / 6
        pts.append((0.28 - 0.28 * math.cos(a), 0.6 + 0.28 * math.sin(a)))
    pts = [(px * s, pz * s) for px, pz in pts]
    for i in range(len(pts) - 1):
        (x0, z0), (x1, z1) = pts[i], pts[i + 1]
        b.cylinder("Red" if i % 2 else "White", tuple(m @ Vector((x0, 0, z0))), tuple(m @ Vector((x1, 0, z1))), 0.07 * s * 1.6, seg=6)


def wood_star(b, c, r, facing=0.0):
    K.star3d(b, c, r, r * 0.25, "Cookie", facing=facing)
    K.star3d(b, (c[0], c[1] - 0.02, c[2]), r * 0.55, r * 0.2, "Cream", facing=facing)


def berry_garland(b, pts, seed):
    """초록 가랜드 + 빨간 열매 + 나무 별 (시안 2)."""
    K.garland_run(b, pts, seed=seed, bulbs=False, baubles=("Apple", "Apple", "Red"), blob_r=0.3, step=0.4)
    path = [Vector(p) for p in pts]
    total = sum((path[i + 1] - path[i]).length for i in range(len(path) - 1))
    n = max(1, int(total / 2.6))
    for i in range(n):
        d = (i + 0.5) / n * total
        for j in range(len(path) - 1):
            seg = (path[j + 1] - path[j]).length
            if d <= seg:
                p = path[j].lerp(path[j + 1], d / seg)
                break
            d -= seg
        wood_star(b, (p.x, p.y - 0.35, p.z - 0.45), 0.32)


def nutcracker(b, c, s=1.0, facing=0.0):
    """호두까기 인형 병정: 검은 장화·파란 바지·빨간 웃옷·금 단추·얼굴·검은 털모자."""
    m = T(*c) @ rot_z(facing) @ S(s)
    def cyl(col, z0, z1, r, r2=None, x=0.0, seg=10):
        b.cylinder(col, tuple(m @ Vector((x, 0, z0))), tuple(m @ Vector((x, 0, z1))), r * s, seg=seg, r2=None if r2 is None else r2 * s)
    b.cylinder("Gold", tuple(m @ Vector((0, 0, 0))), tuple(m @ Vector((0, 0, 0.15))), 0.55 * s, seg=12)
    for x in (-0.17, 0.17):
        cyl("Black", 0.15, 0.6, 0.15, x=x)
        cyl("BookBlue", 0.6, 1.45, 0.14, x=x)
    cyl("Red", 1.4, 2.4, 0.36, 0.32)
    cyl("Gold", 1.55, 1.65, 0.37)
    for z in (1.85, 2.05, 2.25):
        b.sphere("Gold", tuple(m @ Vector((0, -0.33, z))), 0.05 * s, seg=5, rings=3)
    for sx in (-1, 1):
        b.cylinder("Red", tuple(m @ Vector((sx * 0.42, 0, 2.3))), tuple(m @ Vector((sx * 0.48, -0.05, 1.6))), 0.1 * s, seg=6)
        b.sphere("Gold", tuple(m @ Vector((sx * 0.42, 0, 2.32))), 0.12 * s, seg=6, rings=4, scale=(1.2, 1, 0.6))
    cyl("Skin", 2.4, 2.95, 0.27)
    for x in (-0.09, 0.09):
        b.sphere("Black", tuple(m @ Vector((x, -0.26, 2.78))), 0.04 * s, seg=5, rings=3)
    b.box("White", (-0.16, -0.3, 2.45), (0.16, -0.2, 2.6), m)  # 수염
    b.sphere("Red", tuple(m @ Vector((0, -0.27, 2.68))), 0.05 * s, seg=5, rings=3)
    cyl("Black", 2.95, 3.75, 0.3, 0.28)
    cyl("Gold", 2.95, 3.05, 0.31)
    b.sphere("Red", tuple(m @ Vector((0, 0, 3.8))), 0.1 * s, seg=6, rings=4)
    b.cylinder("Gold", tuple(m @ Vector((0.5, 0, 1.6))), tuple(m @ Vector((0.5, 0, 3.0))), 0.04 * s, seg=4)  # 창


def santa_figure(b, c, s=1.0, facing=0.0):
    """원뿔 몸 산타 인형 (시안 2 오른쪽 아래)."""
    m = T(*c) @ rot_z(facing) @ S(s)
    def P(x, y, z):
        return tuple(m @ Vector((x, y, z)))
    b.cylinder("Red", P(0, 0, 0), P(0, 0, 2.2), 0.6 * s, seg=12, r2=0.3 * s)
    b.cylinder("White", P(0, 0, 0), P(0, 0, 0.2), 0.62 * s, seg=12)
    b.box("White", (-0.06, -0.6, 0.2), (0.06, -0.45, 2.1), m)
    b.box("Black", (-0.45, -0.58, 1.05), (0.45, -0.3, 1.2), m)
    b.sphere("Skin", P(0, 0, 2.45), 0.32 * s, seg=10, rings=6)
    b.sphere("White", P(0, -0.12, 2.25), 0.3 * s, seg=8, rings=5, scale=(1, 0.8, 1.1))
    b.cylinder("Red", P(0, 0, 2.6), P(0.1, 0, 3.6), 0.33 * s, seg=10, r2=0.03 * s)
    b.cylinder("White", P(0, 0, 2.58), P(0, 0, 2.72), 0.35 * s, seg=10)
    b.sphere("White", P(0.1, 0, 3.62), 0.1 * s, seg=6, rings=4)
    b.cylinder("Black", P(0, 0, 0), P(0, 0, 0.02), 0.01, seg=3)
    xmas_tree(b, P(0.45, -0.35, 1.2), 1.0, seed=3, lights=False)


def poinsettia(b, c, s=1.0, seed=1):
    x, y, z = c
    b.cylinder("Terracotta", (x, y, z), (x, y, z + 0.7 * s), 0.35 * s, seg=10, r2=0.45 * s)
    rnd = random.Random(seed)
    for i in range(9):
        a = 2 * math.pi * i / 9 + rnd.uniform(-0.2, 0.2)
        b.sphere("Red" if i % 3 else "Garland", (x + math.cos(a) * 0.38 * s, y + math.sin(a) * 0.38 * s, z + 0.85 * s), 0.3 * s, seg=6,
                 rings=3, scale=(1.4, 0.6, 0.35), matrix=rot_z(a))
    b.sphere("Gold", (x, y, z + 0.9 * s), 0.1 * s, seg=5, rings=3)


def basket(b, c, r=0.6, fill="Apple", seed=1):
    x, y, z = c
    b.cylinder("Wicker", (x, y, z), (x, y, z + 0.55), r * 0.8, seg=12, r2=r)
    b.cylinder("WickerDark", (x, y, z + 0.5), (x, y, z + 0.6), r * 1.02, seg=12)
    rnd = random.Random(seed)
    for i in range(6):
        a = 2 * math.pi * i / 6
        b.sphere(fill, (x + math.cos(a) * r * 0.5, y + math.sin(a) * r * 0.5, z + 0.6), 0.22, seg=6, rings=4)
    b.sphere(fill, (x, y, z + 0.75), 0.24, seg=6, rings=4)


def potted_tree(b, c, h=3.2, seed=1):
    """바구니 화분에 꽂은 작은 트리 + 전구 (시안 1 왼쪽)."""
    x, y, z = c
    b.cylinder("Wicker", (x, y, z), (x, y, z + 0.9), 0.55, seg=12, r2=0.7)
    b.cylinder("WickerDark", (x, y, z + 0.85), (x, y, z + 0.95), 0.72, seg=12)
    xmas_tree(b, (x, y, z + 0.9), h, seed=seed, lights=True)
    b.sphere("Snow", (x, y, z + 0.9 + h * 0.75), h * 0.12, seg=6, rings=4, scale=(1.3, 1.3, 0.4))


def stocking(b, c, s=1.0, facing=0.0, color="Red"):
    m = T(*c) @ rot_z(facing)
    leg = [(-0.2, 0), (0.2, 0), (0.2, -0.9), (0.05, -1.15), (-0.45, -1.15), (-0.5, -0.95), (-0.2, -0.85)]
    b.prism(color, [(px * s, pz * s) for px, pz in leg], -0.12, 0.12, m)
    b.box("White", (-0.25 * s, -0.14, -0.05 * s), (0.25 * s, 0.14, 0.25 * s), m)


def frame_picture(b, c, w, h, facing=0.0, art="Red", seed=1):
    m = T(*c) @ rot_z(facing)
    b.box("Frame", (-w / 2, -0.05, -h / 2), (w / 2, 0.05, h / 2), m)
    b.box("Paper", (-w / 2 + 0.1, -0.08, -h / 2 + 0.1), (w / 2 - 0.1, -0.04, h / 2 - 0.1), m)
    rnd = random.Random(seed)
    if rnd.random() < 0.5:
        K.star3d(b, tuple(m @ Vector((0, -0.1, 0))), min(w, h) * 0.28, 0.03, art, facing=facing)
    else:
        b.box(art, (-w * 0.2, -0.1, -h * 0.3), (w * 0.2, -0.07, h * 0.15), m)
        b.box("Garland", (-w * 0.3, -0.1, h * 0.05), (w * 0.3, -0.07, h * 0.3), m)


def hanging_row(b, x0, x1, y, z_top, seed, facing=0.0):
    """보 밑에 줄줄이 매단 쿠키·사탕지팡이·방울·나무 별 (시안 1)."""
    rnd = random.Random(seed)
    n = max(2, int((x1 - x0) / 1.25))
    for i in range(n + 1):
        x = x0 + (x1 - x0) * i / n
        drop = rnd.uniform(0.35, 0.9)
        kind = i % 5
        z = z_top - drop
        K.hang(b, x, y, z_top, z + 0.35)
        if kind == 0:
            K.gingerbread(b, (x, y, z - 0.1), 0.62, facing=facing)
        elif kind == 1:
            candy_cane(b, (x, y, z - 0.2), 0.55, facing=facing)
        elif kind == 2:
            K.heart_cookie(b, (x, y, z), 0.6, facing=facing)
        elif kind == 3:
            K.bauble(b, (x, y, z + 0.05), 0.22, ("Red", "Gold", "BookBlue")[rnd.randint(0, 2)])
        else:
            wood_star(b, (x, y, z + 0.05), 0.3, facing=facing)


def cauldron(b, c):
    x, y, z = c
    for a in (0, 2.1, 4.2):
        b.cylinder("Iron", (x + math.cos(a) * 0.8, y + math.sin(a) * 0.8, z), (x + math.cos(a) * 0.55, y + math.sin(a) * 0.55, z + 0.6), 0.08, seg=5)
    for i in range(5):  # 장작 + 불
        a = 2 * math.pi * i / 5
        b.cylinder("WoodDark", (x, y, z + 0.1), (x + math.cos(a) * 0.6, y + math.sin(a) * 0.6, z + 0.1), 0.1, seg=5)
    flame(b, (x, y, z + 0.05), 0.6, seed=8)
    b.sphere("Iron", (x, y, z + 1.15), 0.85, seg=14, rings=8, scale=(1, 1, 0.8))
    b.cylinder("Iron", (x, y, z + 1.6), (x, y, z + 1.78), 0.75, seg=14)
    b.cylinder("PotionGreen", (x, y, z + 1.66), (x, y, z + 1.74), 0.66, seg=14)
    for i in range(5):
        a = 2 * math.pi * i / 5
        b.sphere("PotionGreen", (x + math.cos(a) * 0.35, y + math.sin(a) * 0.35, z + 1.8 + 0.1 * i), 0.12 + 0.03 * i, seg=6, rings=4)


def crystal_ball(b, c):
    x, y, z = c
    b.cylinder("Gold", (x, y, z), (x, y, z + 0.3), 0.35, seg=10, r2=0.22)
    b.sphere("GlowBlue", (x, y, z + 0.65), 0.42, seg=12, rings=8)


def candle(b, c, h=0.6):
    x, y, z = c
    b.cylinder("Gold", (x, y, z), (x, y, z + 0.06), 0.2, seg=8)
    b.cylinder("Candle", (x, y, z + 0.06), (x, y, z + h), 0.1, seg=8)
    b.sphere("Flame", (x, y, z + h + 0.12), 0.07, seg=5, rings=3, scale=(1, 1, 1.8))


def herb_bundle(b, c):
    x, y, z = c
    for i in range(5):
        a = i * 0.25 - 0.5
        b.cylinder("Herb", (x, y, z), (x + math.sin(a) * 0.3, y, z - 0.9), 0.06, seg=4, r2=0.12)
    b.cylinder("Burlap", (x, y, z + 0.05), (x, y, z - 0.08), 0.12, seg=6)


def trophy(b, c, s=1.0):
    x, y, z = c
    b.box("WoodDeep", (x - 0.3 * s, y - 0.3 * s, z), (x + 0.3 * s, y + 0.3 * s, z + 0.3 * s))
    b.cylinder("Gold", (x, y, z + 0.3 * s), (x, y, z + 0.7 * s), 0.06 * s, seg=6)
    b.cylinder("Gold", (x, y, z + 0.7 * s), (x, y, z + 1.3 * s), 0.18 * s, seg=10, r2=0.42 * s)
    for sx in (-1, 1):
        b.cylinder("Gold", (x + sx * 0.35 * s, y, z + 1.2 * s), (x + sx * 0.55 * s, y, z + 0.9 * s), 0.05 * s, seg=5)


def anvil(b, c):
    x, y, z = c
    b.box("WoodDark", (x - 0.55, y - 0.55, z), (x + 0.55, y + 0.55, z + 1.0))
    b.box("Iron", (x - 0.35, y - 0.3, z + 1.0), (x + 0.35, y + 0.3, z + 1.35))
    b.box("Iron", (x - 0.8, y - 0.38, z + 1.35), (x + 0.65, y + 0.38, z + 1.75))
    b.cylinder("Iron", (x + 0.65, y, z + 1.6), (x + 1.25, y, z + 1.62), 0.17, seg=8, r2=0.03)
    K.hammer(b, (x - 0.2, 0, z + 2.1), 1.0, math.radians(80), facing_y=y)


def coin_stack(b, c, n=5):
    x, y, z = c
    for i in range(n):
        b.cylinder("Gold", (x + (i % 2) * 0.03, y, z + i * 0.12), (x + (i % 2) * 0.03, y, z + i * 0.12 + 0.11), 0.28, seg=10)


def balloons(b, anchor, seed=1):
    x, y, z = anchor
    rnd = random.Random(seed)
    for i, col in enumerate(("Red", "Gold", "Red", "White")):
        bx, by, bz = x + rnd.uniform(-0.8, 0.8), y + rnd.uniform(-0.5, 0.5), z + 2.2 + rnd.uniform(0, 1.0)
        b.cylinder("WoodDeep", (x, y, z), (bx, by, bz - 0.6), 0.02, seg=3)
        b.sphere(col, (bx, by, bz), 0.55, seg=10, rings=7, scale=(1, 1, 1.2))


def face_decor(b, k, kind, back):
    """한쪽 면(앞 기준 좌표) 장식. 뒤는 같은 것을 돌려 붙인다."""
    sd = 100 if back else 0
    # 보 밑 매단 줄 (앞 보 바로 안쪽)
    hanging_row(b, -HW + 1.0, HW - 1.0, -D + 0.15, EZ - 0.8, seed=31 + sd)
    # 지붕 끝 가랜드 (빨간 열매 + 나무 별), 박공선 따라
    for sx in (-1, 1):
        berry_garland(b, [(sx * (RX - 0.2), -RY - 0.5, EZ - 0.1), (sx * (SIGN_W / 2 + 0.3), -RY - 0.5, roof_z(SIGN_W / 2) - 0.1)], seed=41 + sx + sd)
    # 간판 양옆 진저브레드 (시안 1)
    for sx in (-1, 1):
        x = sx * (SIGN_W / 2 + 1.0)
        K.gingerbread(b, (x, SIGN_Y - 0.1, roof_z(x) + 1.0), 1.5)
    # 앞 기둥 양말 (화환 밑)
    for sx, col in ((-1, "Red"), (1, "GreenDark")):
        stocking(b, (sx * HW, -D - 0.5, 4.2), 1.0, color=col)
    # 바깥 모서리: 왼쪽 호두까기 인형 + 바구니, 오른쪽 산타 인형 + 포인세티아, 화분 트리
    nutcracker(b, (-HW - 1.7, -D - 1.6, 0), 1.0)
    basket(b, (-HW - 2.9, -D + 0.4, 0), 0.65, seed=3 + sd)
    santa_figure(b, (HW + 1.7, -D - 1.6, 0), 1.0)
    poinsettia(b, (HW + 2.9, -D + 0.4, 0), 1.2, seed=5 + sd)
    potted_tree(b, (-HW - 2.6, -D - 2.9, 0), 3.4, seed=7 + sd) if kind != "Roulette" else balloons(b, (-HW - 2.4, -D - 2.6, 0.2), seed=7 + sd)
    if kind == "Roulette":
        balloons(b, (HW + 2.6, -D - 2.6, 0.2), seed=9 + sd)
        K.gift(b, (HW + 3.0, -D - 1.0, 0), (1.3, 1.2, 1.1), "Red", "Gold", 0.3)
        K.gift(b, (-HW - 3.3, -D - 1.4, 0), (1.2, 1.2, 1.0), "Gold", "Red", -0.2)
    else:
        K.gift(b, (HW + 2.8, -D - 2.8, 0), (1.3, 1.2, 1.1), "Red", "Gold", 0.3)
        K.gift(b, (HW + 2.8, -D - 2.8, 1.1), (0.8, 0.8, 0.7), "GreenDark", "Red", -0.2)


def decorate_stall(b, k, kind):
    for back in (False, True):
        s = Builder("tmp")
        face_decor(s, k, kind, back)
        mirror_into(b, s, back)
    if kind == "Potion":
        cauldron(b, (-HW - 2.4, 0.0, 0))
        crystal_ball(b, (-1.0 * F, -2.6, COUNTER_TOP))
        for x in (1.0 * F, 1.3 * F, 5.2 * F):
            candle(b, (x, -2.2, COUNTER_TOP), 0.5 + (x % 0.3))
        for x in (-4.0, -1.5, 1.5, 4.0):  # 진열대 위 말린 약초 (양면)
            for sy in (-1, 1):
                herb_bundle(b, (x * F, 1.4 + sy * 0.9, 8.2))
        for sy in (-1, 1):  # 진열대 칸막이 위 액자 (물약 그림)
            for j, x in enumerate((-4.5, 4.5)):
                frame_picture(b, (x * F, 1.4 + sy * 0.12, 7.55), 1.1, 0.8, facing=0 if sy < 0 else math.pi, art="PotionPurple", seed=j)
        K.wreath(b, (HW + 0.25, 0.0, 6.5), 0.7, seed=444, facing=math.pi / 2)
    elif kind == "Upgrade":
        anvil(b, (HW + 2.4, 0.0, 0))
        for x in (-4.5 * F, 4.5 * F):
            trophy(b, (x, 1.4, 8.25), 1.0)
        for sy in (-1, 1):
            for j, x in enumerate((-2.6, 2.6)):
                frame_picture(b, (x * F, 1.4 + sy * 0.12, 7.55), 1.2, 0.8, facing=0 if sy < 0 else math.pi, art="BookBlue", seed=j + 2)
        for x in (-2.0 * F, 2.0 * F):  # 진열대 옆 매단 톱니바퀴
            b.prism("Gold", gear_outline(0.5), -0.06 + 1.4, 0.06 + 1.4, T(x, 0, 8.9))
        K.wreath(b, (-HW - 0.25, 0.0, 6.5), 0.7, seed=555, facing=-math.pi / 2)
    else:  # 룰렛: 슬롯머신 위 금화 더미, 옆벽 화환, 칸막이 위 별
        for side in (-1, 1):
            for x in SLOT_XS:
                coin_stack(b, (x - 1.2, side * 2.0, FLOOR + 11.41 * SLOT_SCALE - 0.05), 4)
        for sx in (-1, 1):
            K.wreath(b, (sx * (HW + 0.25), 0.0, 6.5), 0.7, seed=600 + sx, facing=sx * math.pi / 2)
        for x in (-3.5, 3.5):
            K.star3d(b, (x, 0, FLOOR + 11.41 * SLOT_SCALE - 0.1), 0.6, 0.2, "Gold")


def decorate_tree(b):
    rnd = random.Random(21)
    # 지붕 밑 매단 방울 (안)
    for i in range(22):
        x, y = rnd.uniform(-GH_HW + 2.5, GH_HW - 2.5), rnd.uniform(-GH_D + 1.0, GH_D - 1.0)
        if abs(x) < 3.2 and abs(y) < 3.2:
            continue
        z = rnd.uniform(7.4, 8.6)
        K.hang(b, x, y, GH_EZ + 0.6, z + 0.25)
        K.bauble(b, (x, y, z), rnd.uniform(0.18, 0.3), ("Red", "Gold", "BookBlue", "White")[i % 4])
    for back in (False, True):
        s = Builder("tmp")
        # 입구 양옆 호두까기 인형, 그 바깥 화분 트리·포인세티아·선물
        nutcracker(s, (-DOOR_X - 1.0, -GH_D - 1.1, 0), 1.1)
        nutcracker(s, (DOOR_X + 1.0, -GH_D - 1.1, 0), 1.1)
        potted_tree(s, (-GH_CX - 0.6, -GH_D - 1.6, 0), 3.6, seed=31 + back)
        potted_tree(s, (GH_CX + 0.6, -GH_D - 1.6, 0), 3.6, seed=33 + back)
        poinsettia(s, (-DOOR_X - 2.6, -GH_D - 0.9, 0), 1.2, seed=35 + back)
        poinsettia(s, (DOOR_X + 2.6, -GH_D - 0.9, 0), 1.2, seed=37 + back)
        K.gift(s, (-GH_CX + 1.4, -GH_D - 2.2, 0), (1.3, 1.2, 1.1), "Red", "Gold", 0.2)
        K.gift(s, (GH_CX - 1.4, -GH_D - 2.2, 0), (1.2, 1.2, 1.0), "GreenDark", "Red", -0.3)
        basket(s, (GH_CX - 2.8, -GH_D - 1.9, 0), 0.6, fill="Red", seed=39 + back)
        # 앞 벽 처마 가랜드 (빨간 열매 + 나무 별)
        for sx in (-1, 1):
            berry_garland(s, [(sx * DOOR_X, -GH_D - 0.35, GH_EZ - 0.1), (sx * GH_CX, -GH_D - 0.35, GH_EZ - 0.1)], seed=41 + sx + back)
        mirror_into(b, s, back)
    # 옆 유리벽 바깥 화환
    for sx in (-1, 1):
        K.wreath(b, (sx * (GH_HW + 0.3), 0.0, 6.0), 0.8, seed=700 + sx, facing=-sx * math.pi / 2)


def make_stall(kind):
    k = KINDS[kind]
    configure(*k["size"])
    b = Builder("Booth2" + kind)
    stall_frame(b, k)
    extra = {"Roulette": props_roulette, "Potion": props_potion, "Upgrade": props_upgrade}[kind](b, k) or []
    decorate_stall(b, k, kind)
    objs = b.finish()
    for e in extra:
        objs += e.finish()
    return objs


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
    bpy.ops.export_scene.fbx(filepath=os.path.join(OUT_DIR, name + ".fbx"), use_selection=True, axis_forward="-Z", axis_up="Y",
                             apply_unit_scale=True, apply_scale_options="FBX_SCALE_NONE", mesh_smooth_type="FACE",
                             object_types={"MESH"})
    total = 0
    sizes = {}
    for o in objs:
        l, h = bounds([o])
        sizes[o.name] = round(max(h - l), 4)  # Roblox가 FBX를 키운 배율을 되찾을 때 쓴다 (place_market_booths2.luau)
        tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
        total += tris
        assert tris < 20000, f"{o.name}: 삼각형 {tris} (Roblox 메시 한 개 한도 20,000)"
    lo, hi = bounds(objs)
    print(f"[{name}] 물체 {len(objs)}개, 삼각형 {total}, 크기 x {hi.x - lo.x:.2f} y {hi.y - lo.y:.2f} z {hi.z - lo.z:.2f} (꼭대기 {hi.z:.2f})")
    assert hi.z < MAX_TOP, f"{name} 꼭대기 {hi.z:.2f}가 {MAX_TOP}를 넘는다"
    return {"lo": [round(v, 3) for v in lo], "hi": [round(v, 3) for v in hi], "tris": total, "meshes": sizes}


LABELS = {"Booth2Roulette": "룰렛 부스", "Booth2Potion": "물약 부스", "Booth2Upgrade": "업그레이드 부스", "Booth2TreeFx": "트리효과 부스"}


def render(groups):
    scene = bpy.context.scene
    world = bpy.data.worlds.new("w")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.05, 0.055, 0.09, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 1.0
    me = bpy.data.meshes.new("ground")
    bm = bmesh.new()
    bmesh.ops.create_circle(bm, cap_ends=True, segments=48, radius=20)
    bm.to_mesh(me)
    g = bpy.data.objects.new("ground", me)
    gm = bpy.data.materials.new("snowground")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.75, 0.8, 0.9, 1)
    g.data.materials.append(gm)
    scene.collection.objects.link(g)
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 1.4
    sun.color = (0.85, 0.9, 1.0)
    so = bpy.data.objects.new("sun", sun)
    so.rotation_euler = (math.radians(50), 0, math.radians(-25))
    scene.collection.objects.link(so)
    fill = bpy.data.lights.new("fill", "SUN")
    fill.energy = 0.7
    fo = bpy.data.objects.new("fill", fill)
    fo.rotation_euler = (math.radians(55), 0, math.radians(160))
    scene.collection.objects.link(fo)
    scene.view_settings.view_transform = "Standard"
    gw = bpy.data.materials.get("GlassWarm")  # 미리보기: 안이 불 켜진 유리처럼 (Roblox에서는 Glass 재질 + 투명도)
    if gw:
        n = gw.node_tree.nodes["Principled BSDF"]
        n.inputs["Transmission Weight"].default_value = 0.6
        n.inputs["Alpha"].default_value = 0.55
        n.inputs["Emission Color"].default_value = (1.0, 0.72, 0.38, 1)
        n.inputs["Emission Strength"].default_value = 0.35
    scene.render.engine = "CYCLES"
    scene.cycles.samples = int(os.environ.get("BOOTH_SAMPLES", "40"))
    scene.cycles.use_denoising = True
    scene.cycles.device = "CPU"
    scene.render.film_transparent = False
    cam_data = bpy.data.cameras.new("cam")
    cam_data.lens = 40
    cam = bpy.data.objects.new("cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    lights = []
    for (x, y, z, e) in ((-12, -4.5, 7.0, 50), (12, -4.5, 7.0, 50), (-12, 4.5, 7.0, 50), (12, 4.5, 7.0, 50), (0, 0, 8.5, 420), (-8.0, 0, 6.0, 140), (8.0, 0, 6.0, 140),
                         (0, -6.5, 9.0, 80), (0, 6.5, 9.0, 80), (-6, -4, 7.5, 60), (6, -4, 7.5, 60), (-6, 4, 7.5, 60), (6, 4, 7.5, 60)):
        pl = bpy.data.lights.new("lamp", "POINT")
        pl.energy = e
        pl.color = (1, 0.78, 0.5)
        pl.shadow_soft_size = 0.6
        o = bpy.data.objects.new("lamp", pl)
        o.location = (x, y, z)
        scene.collection.objects.link(o)
        lights.append(o)
    paths = {}
    views = (("front", (0, -45, 10.0), (0, 0, 8.4)), ("side", (-31, -33, 19.0), (0, 0, 6.8)), ("back", (0, 45, 10.0), (0, 0, 8.4)))
    for name, objs in groups.items():
        for o in scene.objects:
            if o.type == "MESH" and o.name != "ground":
                o.hide_render = o not in objs
        for vname, loc, look in views:
            scene.render.resolution_x, scene.render.resolution_y = 720, 640
            cam.location = loc
            cam.rotation_euler = (Vector(look) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
            p = os.path.join(OUT_DIR, f"{name}_{vname}.png")
            scene.render.filepath = p
            bpy.ops.render.render(write_still=True)
            paths[(name, vname)] = p
            print("render", p, flush=True)
    return paths


def sheet(paths, order):
    from PIL import Image, ImageDraw, ImageFont
    cw, ch = 720, 640
    pad, cap = 24, 56
    W = pad + len(order) * (cw + pad)
    rows = (("front", ""), ("side", " (비스듬히)"), ("back", " (후면)"))
    H = 110 + len(rows) * (ch + cap + pad)
    im = Image.new("RGB", (W, H), (30, 31, 42))
    d = ImageDraw.Draw(im)
    f_title = ImageFont.truetype(K.FONT_PATH, 46)
    f_cap = ImageFont.truetype(K.FONT_PATH, 30)
    d.text((pad, 30), "광장 마켓 부스 리디자인: 정면은 광장, 후면은 트리 구역에서 보입니다", font=f_title, fill=(250, 240, 220))
    for r, (vname, suffix) in enumerate(rows):
        y = 110 + r * (ch + cap + pad)
        for c, name in enumerate(order):
            x = pad + c * (cw + pad)
            im.paste(Image.open(paths[(name, vname)]).convert("RGB"), (x, y))
            t = LABELS[name] + suffix
            tw = d.textlength(t, font=f_cap)
            d.text((x + (cw - tw) / 2, y + ch + 10), t, font=f_cap, fill=(235, 235, 240))
    out = os.path.join(OUT_DIR, "MarketBooths2_sheet.png")
    im.save(out)
    print("sheet", out)


bpy.ops.wm.read_factory_settings(use_empty=True)
info, groups = {}, {}
for kind in ("Roulette", "Potion", "Upgrade"):
    objs = make_stall(kind)
    info["Booth2" + kind] = export("Booth2" + kind, objs)
    groups["Booth2" + kind] = objs
objs = make_treefx()
info["Booth2TreeFx"] = export("Booth2TreeFx", objs)
groups["Booth2TreeFx"] = objs
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_DIR, "MarketBooths2.blend"))
with open(os.path.join(OUT_DIR, "MarketBooths2_colors.json"), "w") as f:
    json.dump({"colors": {k: list(v) for k, v in COLORS.items()}, "materials": MATERIAL, "transparency": TRANSPARENCY,
               "booths": info}, f, indent=1, ensure_ascii=False)
if RENDER:
    only = os.environ.get("BOOTH_ONLY")
    if only:
        groups = {k: v for k, v in groups.items() if k in only.split(",")}
    paths = render(groups)
    if len(groups) == 4:
        sheet(paths, ["Booth2Roulette", "Booth2Potion", "Booth2Upgrade", "Booth2TreeFx"])
