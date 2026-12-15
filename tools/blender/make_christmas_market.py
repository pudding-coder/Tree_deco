"""크리스마스 마켓 리뉴얼 키트를 만들어 .blend / .fbx 로 저장한다.

만드는 것 (모듈마다 <이름>__Body(팔레트 색 그림) + <이름>__Glow(창문·전구 불빛) 두 메시):
  MarketBuildings.fbx  외곽 마을: 목조 주택 3종, 벽돌 주택 2종, 크리스마스 상점 2종, 타운하우스 4종,
                       풍차 1종, 연결 오두막 2종, 소나무 2종, 눈 언덕 1종
  MarketStalls.fbx     광장 부스: 룰렛·물약·업그레이드 가판대, 룰렛 기계(교체 가능), 리스 아치(포토존),
                       선물 상자 더미, 눈사람
정면은 -Y (기존 맵 에셋과 같다). 바닥 z = 0, 모듈 원점 = 바닥 가운데.

실행 (Blender 4.2 이상, 또는 pip install bpy):
  /Applications/Blender.app/Contents/MacOS/Blender -b -P tools/blender/make_christmas_market.py -- assets/models/map
  python3 tools/blender/make_christmas_market.py -- assets/models/map      (pip bpy)
출력: MarketBuildings.fbx/.blend, MarketStalls.fbx/.blend, ChristmasMarket_palette.png, ChristmasMarketKit.json
그리고 tools/studio/christmas_market_layout.lua 안 KIT 표(-- KIT_INFO_BEGIN ~ END)를 새 치수로 바꿔 쓴다.
"""
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402

import market_kit_lib as K  # noqa: E402
from market_kit_lib import M, Piece, door, gable_roof, garland, bulb_line, snow_lumps, window, wreath  # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT_DIR = os.path.abspath(argv[0] if argv else "assets/models/map")
REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
LAYOUT_LUA = os.path.join(REPO, "tools", "studio", "christmas_market_layout.lua")
os.makedirs(OUT_DIR, exist_ok=True)

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)
scene = bpy.context.scene
PAL = K.make_palette_material(OUT_DIR, "ChristmasMarket")
GLOW = K.make_glow_material("ChristmasMarket")

MODULES = {}  # 이름: {"kind", "anchors"}


def new():
    return Piece(), Piece()


# ================================================================ 외곽 건물
def house_timber(name, wall, roof, beam, ridge="x", shutter="Green"):
    b, g = new()
    W, D, H = 20, 16, 16
    b.box((0, 0, 0.6), (W + 0.8, D + 0.8, 1.2), "Stone")
    b.box((0, 0, 1.2 + (H - 1.2) / 2), (W, D, H - 1.2), wall)
    fy = -D / 2 - 0.12
    for z in (1.5, H / 2 + 0.4, H - 0.3):  # 가로 들보
        b.box((0, fy, z), (W + 0.1, 0.3, 0.6), beam)
    for x in (-W / 2 + 0.3, -3.2, 3.2, W / 2 - 0.3):  # 세로 기둥
        b.box((x, fy, H / 2 + 0.6), (0.6, 0.3, H - 1.2), beam)
    for x0, x1 in ((-W / 2 + 0.3, -3.2), (3.2, W / 2 - 0.3)):  # 2층 X자 버팀
        cx, w, h = (x0 + x1) / 2, x1 - x0, H / 2 - 1
        ang = math.atan2(h, w)
        L = math.hypot(w, h)
        for s in (-1, 1):
            b.box((cx, fy - 0.02, H * 0.75 + 0.2), (L, 0.28, 0.45), beam, rot=(0, s * ang, 0))
    for x in (-W / 2 + 0.3, W / 2 - 0.3):  # 옆면 기둥
        for y in (-D / 4, D / 4):
            b.box((x + (0.15 if x > 0 else -0.15), y, H / 2 + 0.6), (0.3, 0.6, H - 1.2), beam)
    rise = 10 if ridge == "x" else 9
    gable_roof(b, W, D, H, rise, 1.6, roof, ridge_axis=ridge, gable_col=wall)
    if ridge == "y":  # 정면 박공에 들보와 둥근 창
        b.box((0, fy - 0.05, H + rise * 0.45), (0.5, 0.3, rise * 0.9), beam)
        b.box((0, fy - 0.08, H + 2.2), (W * 0.62, 0.3, 0.5), beam)
        g.cyl((0, fy - 0.3, H + 4.6), 1.3, 1.3, 0.3, "GlowWarm", segs=8, rot=(math.pi / 2, 0, 0))
        b.torus((0, fy - 0.35, H + 4.6), 1.45, 0.25, "Cream", major=10, minor=4)
    else:  # 지붕 창(굴뚝 반대편)
        bulb_line(g, (-W / 2 - 1.4, -D / 2 - 1.5, H - 0.7), (W / 2 + 1.4, -D / 2 - 1.5, H - 0.7), 12, sag=0.5)
    b.box((W / 4, D / 6, H + rise - 1.5), (2.2, 2.2, 6), "Brick")
    b.box((W / 4, D / 6, H + rise + 1.6), (2.8, 2.8, 0.5), "Snow")
    door(b, g, -5.5, -D / 2)
    wreath(b, (-5.5, -D / 2 - 0.55, 7.8), 1.0)
    for x in (1.6, 6.6):
        window(b, g, x, 5.0, 2.6, 3.2, -D / 2 - 0.15, frame="Cream", shutters=shutter)
    for x in (-6.6, 0, 6.6):
        window(b, g, x, 11.8, 2.4, 3.0, -D / 2 - 0.15, frame="Cream")
    window(b, g, 0, 6.5, 2.4, 3.0, D / 2 + 0.15, side="back")  # 뒤에서 봐도 불빛
    snow_lumps(b, [(-W / 2 - 0.6, -D / 2 - 0.6, 0.3), (W / 2 + 0.6, -D / 2 - 0.2, 0.3), (W / 2 - 2, D / 2 + 0.6, 0.3)])
    return b, g


def house_brick(name, roof, shutter, trim="Cream", brick="Brick"):
    b, g = new()
    W, D, H = 22, 16, 17
    b.box((0, 0, 0.6), (W + 0.8, D + 0.8, 1.2), "Stone")
    b.box((0, 0, 1.2 + (H - 1.2) / 2), (W, D, H - 1.2), brick)
    for x in (-W / 2, W / 2):  # 모서리 돌
        for y in (-D / 2, D / 2):
            for k in range(6):
                z = 2 + k * 2.5
                w = 1.6 if k % 2 == 0 else 1.1
                b.box((x, y, z), (w, w, 1.1), "Stone")
    b.box((0, 0, H - 0.4), (W + 0.6, D + 0.6, 0.8), trim)  # 처마 띠
    b.box((0, -D / 2 - 0.1, H / 2 + 0.4), (W + 0.3, 0.4, 0.5), trim)  # 층 띠
    gable_roof(b, W, D, H, 9, 1.4, roof, ridge_axis="x", gable_col=brick)
    # 지붕창
    old = b.frame
    b.frame = old @ M((0, -D / 2 + 3.4, 0))
    gO = g.frame
    g.frame = b.frame
    b.box((0, 0, H + 2.6), (5, 4.4, 5.2), brick)
    gable_roof(b, 5, 4.4, H + 5.2, 2.6, 0.6, roof, ridge_axis="y", gable_col=trim)
    window(b, g, 0, H + 2.8, 2.2, 2.6, -2.2 - 0.12, frame=trim)
    b.frame, g.frame = old, gO
    b.box((-W / 3, D / 5, H + 7), (2.4, 2.4, 6), "BrickDark")
    b.box((-W / 3, D / 5, H + 10.2), (3, 3, 0.5), "Snow")
    door(b, g, 0, -D / 2, w=3.6, col="Green" if shutter != "Green" else "RedDark", frame=trim)
    wreath(b, (0, -D / 2 - 0.55, 8.0), 1.05)
    for x in (-7, -3.6, 3.6, 7):
        if abs(x) > 4:
            window(b, g, x, 5.2, 2.4, 3.4, -D / 2 - 0.15, frame=trim, shutters=shutter)
    for x in (-7, 0, 7):
        window(b, g, x, 12.4, 2.4, 3.2, -D / 2 - 0.15, frame=trim, shutters=shutter)
    window(b, g, -5, 9, 2.4, 3.0, D / 2 + 0.15, side="back")
    garland(b, g, (-W / 2 - 0.4, -D / 2 - 0.9, H - 0.9), (W / 2 + 0.4, -D / 2 - 0.9, H - 0.9), sag=1.2, bulbs=12, segs=12)
    return b, g


def shop(name, wall, awning, roof):
    b, g = new()
    W, D, H = 18, 14, 15
    b.box((0, 0, 0.5), (W + 0.6, D + 0.6, 1.0), "Stone")
    b.box((0, 0, 1 + (H - 1) / 2), (W, D, H - 1), wall)
    # 1층 가게 정면 (나무 판)
    b.box((0, -D / 2 - 0.2, 4.4), (W + 0.2, 0.4, 7.2), "Wood")
    g.box((2, -D / 2 - 0.45, 4.0), (10, 0.2, 4.6), "GlowWarm")  # 진열창
    for x in (-2.6, 2, 6.6):
        b.box((x, -D / 2 - 0.6, 4.0), (0.35, 0.2, 4.6), "WoodDark")
    b.box((2, -D / 2 - 0.9, 1.5), (10.6, 1.2, 0.5), "WoodDark")  # 진열대 턱
    for i, c in enumerate(("Red", "Gold", "Green", "Purple")):  # 진열창 안 선물 상자 실루엣
        b.box((-1.5 + i * 2.4, -D / 2 - 0.7, 2.2), (1.4, 0.6, 1.2 + (i % 2) * 0.6), c)
    door(b, g, -6.2, -D / 2 - 0.4, w=3.0, h=5.6, col="RedDark" if awning != "Red" else "Green", lamp=False)
    # 줄무늬 차양
    stripes = 8
    sw = (W + 1) / stripes
    ang = math.atan2(1.6, 3.2)
    for i in range(stripes):
        x = -W / 2 - 0.5 + sw * (i + 0.5)
        col = awning if i % 2 == 0 else "Cream"
        b.box((x, -D / 2 - 1.8, 7.55), (sw + 0.02, 3.6, 0.3), col, rot=(-ang, 0, 0))
        b.ball((x, -D / 2 - 3.45, 6.6), sw * 0.5, col, scale=(1, 0.3, 0.55), segs=6, rings=4)
    # 간판
    b.box((0, -D / 2 - 0.35, 9.3), (12.6, 0.5, 2.4), "WoodDark")
    b.box((0, -D / 2 - 0.55, 9.3), (11.8, 0.4, 1.7), "Gold")
    garland(b, g, (-W / 2, -D / 2 - 0.8, 10.9), (W / 2, -D / 2 - 0.8, 10.9), sag=0.6, bulbs=10, segs=10)
    for x in (-5.5, 0, 5.5):
        window(b, g, x, 12.6, 2.2, 2.6, -D / 2 - 0.15, frame="Cream", shutters=awning)
    gable_roof(b, W, D, H, 8, 1.4, roof, ridge_axis="x", gable_col=wall)
    b.box((W / 3, D / 5, H + 6.4), (2, 2, 5), "Brick")
    b.box((W / 3, D / 5, H + 9.1), (2.6, 2.6, 0.5), "Snow")
    window(b, g, 3, 7, 2.4, 3, D / 2 + 0.15, side="back")
    return b, g


def townhouse(name, wall, roof, stepped):
    b, g = new()
    W, D, H = 12, 13, 24
    b.box((0, 0, 0.5), (W + 0.6, D + 0.6, 1.0), "Stone")
    b.box((0, 0, 1 + (H - 1) / 2), (W, D, H - 1), wall)
    for z in (8.2, 14.8):
        b.box((0, -D / 2 - 0.12, z), (W + 0.3, 0.35, 0.45), "Cream")
    door(b, g, -2.6, -D / 2, w=2.8, h=5.6, col="WoodDark")
    window(b, g, 2.6, 4.4, 2.2, 3.0, -D / 2 - 0.15, frame="Cream")
    for z in (11.4, 18.2):
        for x in (-2.6, 2.6):
            window(b, g, x, z, 2.2, 3.2, -D / 2 - 0.15, frame="Cream")
    if stepped:
        widths = [W, W - 3, W - 6, W - 9]
        z = H
        for w in widths:
            b.box((0, 0, z + 1.3), (w, D, 2.6), wall)
            b.box((0, 0, z + 2.85), (w + 0.4, D + 0.4, 0.5), "Snow")
            b.box((0, -D / 2 - 0.12, z + 2.45), (w + 0.4, 0.35, 0.35), "Cream")
            z += 2.6
        g.cyl((0, -D / 2 - 0.2, H + 4.2), 1.0, 1.0, 0.3, "GlowWarm", segs=8, rot=(math.pi / 2, 0, 0))
        b.torus((0, -D / 2 - 0.3, H + 4.2), 1.15, 0.22, "Cream", major=10, minor=4)
    else:
        gable_roof(b, W, D, H, 8, 1.2, roof, ridge_axis="y", gable_col=wall)
        window(b, g, 0, H + 2.6, 1.8, 2.4, -D / 2 - 0.15, frame="Cream")
    b.box((W / 4, D / 4, H + (10 if stepped else 7)), (1.8, 1.8, 4), "Brick")
    bulb_line(g, (-W / 2 - 0.2, -D / 2 - 0.5, 7.6), (W / 2 + 0.2, -D / 2 - 0.5, 7.6), 7, sag=0.45)
    window(b, g, 0, 12, 2.2, 3, D / 2 + 0.15, side="back")
    return b, g


def windmill(name):
    b, g = new()
    h, r1, r2 = 24, 7.6, 5.4
    tw = math.radians(22.5)  # 팔각형 한 면이 정면(-Y)을 보게
    b.cyl((0, 0, 1.0), 8.6, 8.6, 2.0, "Stone", segs=8, rot=(0, 0, tw))
    b.cyl((0, 0, 2 + h / 2), r1, r2, h, "Cream", segs=8, rot=(0, 0, tw))

    def apo(z):  # 높이 z에서 정면 벽까지 거리
        return (r1 + (r2 - r1) * (z - 2) / h) * math.cos(math.radians(22.5))

    for z in (9.5, 17.5):
        rr = r1 + (r2 - r1) * (z - 2) / h
        b.cyl((0, 0, z), rr + 0.3, rr + 0.3 - 0.06, 0.6, "Wood", segs=8, rot=(0, 0, tw))
    b.cyl((0, 0, 9.0), 9.4, 9.4, 0.5, "WoodDark", segs=8, rot=(0, 0, tw))  # 발코니
    for k in range(8):
        a = tw + k * math.pi / 4
        b.box((math.cos(a) * 9.1, math.sin(a) * 9.1, 10.0), (0.3, 0.3, 1.6), "WoodDark")
    bulb_line(g, (-7, -apo(9) - 2.6, 10.6), (7, -apo(9) - 2.6, 10.6), 9, sag=0.5)
    door(b, g, 0, -apo(2) + 0.2, w=3.2, h=5.4, col="RedDark")
    for z in (13.2, 20.6):
        window(b, g, 0, z, 1.8, 2.6, -apo(z) - 0.1, frame="Wood")
    # 지붕 모자
    top = 2 + h
    b.cyl((0, 0, top + 0.4), r2 + 1.2, r2 + 1.2, 0.8, "WoodDark", segs=8, rot=(0, 0, tw))
    b.cyl((0, 0, top + 0.8 + 4.5), r2 + 1.3, 0.4, 9, "RedDark", segs=8, rot=(0, 0, tw))
    b.cyl((0, 0, top + 0.8 + 4.5 + 2.2), (r2 + 1.3) * 0.55 + 0.25, 0.5, 4.7, "Snow", segs=8, rot=(0, 0, tw))
    # 날개
    hub = Vector((0, -apo(top - 2) - 2.2, top - 1.5))
    b.cyl(hub + Vector((0, 1.1, 0)), 0.8, 0.8, 2.6, "WoodDark", segs=8, rot=(math.pi / 2, 0, 0))
    b.ball(hub, 1.2, "Red", segs=8, rings=5)
    for k in range(4):
        ang = math.pi / 4 + k * math.pi / 2
        old = b.frame
        b.frame = old @ M(hub, (0, ang, 0))  # 이 안에서 +z가 날개 방향
        b.box((0, -0.3, 9), (0.7, 0.5, 18), "WoodDark")
        b.box((1.9, -0.25, 10.5), (3.6, 0.25, 12), "Cream")
        for zz in (5, 8, 11, 14, 16.4):
            b.box((1.9, -0.45, zz), (3.8, 0.2, 0.3), "Wood")
        b.box((3.7, -0.45, 10.5), (0.3, 0.2, 12), "Wood")
        b.frame = old
    snow_lumps(b, [(-8, -6, 0.3), (7, -6.5, 0.3), (9, 3, 0.3)], r=1.2)
    return b, g


def cottage(name, wall, roof):
    b, g = new()
    W, D, H = 12, 10, 8
    b.box((0, 0, 0.4), (W + 0.4, D + 0.4, 0.8), "Stone")
    b.box((0, 0, 0.8 + (H - 0.8) / 2), (W, D, H - 0.8), wall)
    gable_roof(b, W, D, H, 6, 1.3, roof, ridge_axis="x", snow_thick=1.4, gable_col=wall)
    door(b, g, -2.6, -D / 2, w=2.6, h=5.0, col="WoodDark", lamp=False)
    window(b, g, 2.8, 4.4, 2.2, 2.4, -D / 2 - 0.15, frame="Cream", shutters="Red" if roof != "Red" else "Green")
    bulb_line(g, (-W / 2 - 1, -D / 2 - 1.6, H - 0.9), (W / 2 + 1, -D / 2 - 1.6, H - 0.9), 8, sag=0.4)
    snow_lumps(b, [(-W / 2 - 0.4, -D / 2 - 0.4, 0.3), (W / 2 + 0.3, 0, 0.3), (0, D / 2 + 0.5, 0.3)], r=1.1)
    return b, g


def pine(name, slim=False):
    b, g = new()
    k = 0.8 if slim else 1.0
    b.cyl((0, 0, 1.5), 0.9, 0.8, 3, "WoodDark", segs=6)
    tiers = [(7.2, 8, 2.5), (5.6, 7, 7.4), (4.0, 6, 11.8), (2.4, 4.6, 15.8)]
    for i, (r, h, z) in enumerate(tiers):
        r *= k
        b.cyl((0, 0, z + h / 2), r, 0.2, h, "Green" if i % 2 == 0 else "GreenPine", segs=8, rot=(0, 0, i * 0.4))
        # 눈: 층 윗부분을 하얗게 덮는다
        sh = h * 0.42
        b.cyl((0, 0, z + h - sh / 2 + 0.12), r * (sh / h) * 1.08 + 0.15, 0.15, sh, "Snow", segs=8, rot=(0, 0, i * 0.4))
    return b, g


def snowbank(name):
    b, g = new()
    b.ball((0, 0, 0), 1, "Snow", scale=(8, 5.5, 2.6), segs=10, rings=6)
    b.ball((5, 2, 0), 1, "Snow", scale=(4.5, 3.6, 2.0), segs=8, rings=5)
    b.ball((-5.5, -1.5, 0), 1, "SnowShade", scale=(3.6, 3, 1.5), segs=8, rings=5)
    return b, g


# ================================================================ 광장 부스
SW, SD, SH = 16, 10, 9  # 가판대 폭·깊이·처마 높이 (룰렛 가판대는 기계가 보이게 처마가 더 높다)
SIGN_Y = -SD / 2 - 0.95
STALL_H = {}  # 이름: 처마 높이 (간판 자리 기록용)


def stall(name, main, roof, accent="Cream", split_counter=False, H=SH, awning_gap=0.0):
    b, g = new()
    W, D = SW, SD
    STALL_H[name] = H
    SIGN_Z = H + 2.0
    b.box((0, 0, 0.3), (W + 1.2, D + 1.2, 0.6), "WoodDark")
    b.box((0, D / 2 - 0.3, 0.6 + (H - 0.6) / 2), (W, 0.6, H - 0.6), main)  # 뒷벽
    for x in range(-7, 8, 2):
        b.box((x, D / 2 - 0.65, 0.6 + (H - 0.6) / 2), (0.25, 0.1, H - 0.6), accent)
    for s in (-1, 1):  # 옆벽(아래 반)
        b.box((s * W / 2, 0.6, 2.6), (0.6, D - 1.2, 4), main)
        b.box((s * W / 2, 0.6, 4.75), (0.9, D - 1.0, 0.3), "WoodLight")
    # 기둥: 앞 두 개는 줄무늬(사탕), 뒤는 나무
    for s in (-1, 1):
        for i in range(8):
            b.cyl((s * (W / 2), -D / 2 + 0.4, 0.6 + (i + 0.5) * (H - 0.6) / 8), 0.5, 0.5, (H - 0.6) / 8 + 0.01,
                  main if i % 2 == 0 else accent, segs=8)
        b.box((s * (W / 2), D / 2 - 0.4, H / 2 + 0.3), (0.8, 0.8, H - 0.6), "Wood")
    # 카운터
    cy = -D / 2 + 1.6
    if split_counter:
        parts = [(-5.4, 5.2), (5.4, 5.2)]
    else:
        parts = [(0, W - 1.4)]
    for x, w in parts:
        b.box((x, cy, 2.5), (w, 1.6, 3.8), accent)
        n = max(2, int(w // 1.6))
        for i in range(n):
            bx = x - w / 2 + (i + 0.5) * w / n
            if i % 2 == 0:
                b.box((bx, cy - 0.85, 2.5), (w / n * 0.8, 0.12, 3.3), main)
        b.box((x, cy - 0.15, 4.55), (w + 0.6, 2.2, 0.3), "WoodLight")
        b.ball((x - w / 2 + 0.8, cy - 0.9, 3.6), 0.35, "Gold", segs=6, rings=4)
        b.ball((x + w / 2 - 0.8, cy - 0.9, 3.6), 0.35, "Gold", segs=6, rings=4)
    # 차양 (지붕 아래 앞으로 내민 줄무늬)
    stripes = 8
    sw = (W + 0.4) / stripes
    ang = math.atan2(1.2, 2.4)
    for i in range(stripes):
        x = -W / 2 - 0.2 + sw * (i + 0.5)
        if abs(x) < awning_gap / 2:
            continue  # 룰렛 기계 위는 비워 둔다
        col = main if i % 2 == 0 else accent
        b.box((x, -D / 2 - 1.1, H - 0.55), (sw + 0.02, 2.6, 0.25), col, rot=(-ang, 0, 0))
        b.ball((x, -D / 2 - 2.35, H - 1.25), sw * 0.5, col, scale=(1, 0.3, 0.6), segs=6, rings=4)
    # 지붕: 정면에 박공 삼각형, 눈
    gable_roof(b, W + 0.4, D + 0.4, H, 5.2, 1.4, roof, ridge_axis="y", gable_col=accent)
    # 박공 앞 간판 (글자는 Studio 스크립트가 SurfaceGui로 쓴다)
    b.box((0, SIGN_Y + 0.35, SIGN_Z), (8.6, 0.4, 2.6), "WoodDark")
    b.box((0, SIGN_Y + 0.15, SIGN_Z), (8.0, 0.2, 2.0), "Gold")
    # 처마 가랜드 + 금색 전구 (정면 박공 양쪽 경사를 따라)
    apex = Vector((0, -D / 2 - 1.8, H + 5.2 + 0.3))
    left = Vector((-W / 2 - 1.6, -D / 2 - 1.8, H - 0.4))
    right = Vector((W / 2 + 1.6, -D / 2 - 1.8, H - 0.4))
    garland(b, g, left, apex, sag=0.35, bulbs=7, segs=8)
    garland(b, g, apex, right, sag=0.35, bulbs=7, segs=8)
    b.star(apex + Vector((0, 0, 1.6)), 1.6, 0.7, 0.45, "Gold")
    for s in (-1, 1):  # 기둥 위 리스
        wreath(b, (s * (W / 2), -D / 2 - 0.3, H - 1.6), 0.9)
    return b, g


def stall_roulette(name):
    b, g = stall(name, "Red", "RedDark", split_counter=True, H=11, awning_gap=6.5)
    # 기계 받침(가운데)
    b.box((0, -SD / 2 + 2.4, 0.9), (6.6, 4.0, 0.6), "WoodLight")
    # 선물 상자
    for x, y, s, c in ((-9.4, -6.6, 1.6, "Red"), (-8.0, -7.4, 1.1, "Green"), (9.2, -6.8, 1.4, "Green"), (8.3, -7.8, 1.0, "Gold")):
        b.box((x, y, s / 2), (s, s, s), c)
        b.box((x, y, s / 2), (s * 0.25, s + 0.05, s + 0.05), "Gold" if c != "Gold" else "Red")
        b.box((x, y, s / 2), (s + 0.05, s * 0.25, s + 0.05), "Gold" if c != "Gold" else "Red")
    return b, g


def roulette_machine(name):
    """붉은 아치형 3릴 기계 + 오른쪽 레버. 원점 = 받침 아래 가운데, 정면 -Y (팀원 모델로 바꿀 수 있다)"""
    b, g = new()
    W, D = 6.0, 3.4
    b.box((0, 0, 0.5), (W + 0.4, D + 0.4, 1.0), "RedDark")
    # 몸통: 아래는 네모, 위는 반원(아치)인 단면을 뒤로 밀어 만든다
    prof = [(-W / 2, -D / 2, 1.0), (W / 2, -D / 2, 1.0)]
    for k in range(13):
        a = math.pi * k / 12
        prof.append((math.cos(a) * W / 2, -D / 2, 6.2 + math.sin(a) * W / 2))
    b.prism(prof, (0, D, 0), "Red")
    b.torus((0, -D / 2, 6.2), W / 2 - 0.2, 0.25, "Gold", major=14, minor=4, arc=math.pi)  # 앞 테두리
    b.box((0, -D / 2 - 0.15, 4.0), (W - 0.6, 0.3, 2.6), "Gold")
    for i, x in enumerate((-1.75, 0, 1.75)):
        b.box((x, -D / 2 - 0.35, 4.0), (1.45, 0.2, 2.1), "Cream")
        sym = ("Red", "Gold", "Green")[i]
        b.ball((x, -D / 2 - 0.5, 4.0), 0.45, sym, segs=6, rings=4)
    g.box((0, -D / 2 - 0.12, 7.0), (3.6, 0.2, 1.0), "GlowWarm")  # 위 간판 불빛 (JACKPOT 자리)
    for k in range(9):  # 아치 둘레 전구
        a = math.pi * (k + 0.5) / 9
        g.ball(((W / 2 - 0.15) * math.cos(a), -D / 2 - 0.25, 6.2 + (W / 2 - 0.15) * math.sin(a)), 0.25, "GlowWarm", segs=5, rings=3)
    b.box((0, -D / 2 - 0.6, 2.2), (W - 0.4, 1.2, 0.4), "Gold")  # 받침 선반
    b.box((0, -D / 2 - 0.05, 1.6), (2.0, 0.2, 0.8), "Coal")  # 동전 나오는 곳
    # 레버
    b.box((W / 2 + 0.3, 0, 3.6), (0.6, 1.2, 1.2), "Gold")
    b.cyl((W / 2 + 0.6, 0, 5.3), 0.18, 0.18, 3.4, "Iron", segs=6, rot=(0, 0.25, 0))
    b.ball((W / 2 + 1.05, 0, 7.0), 0.6, "Red", segs=8, rings=5)
    return b, g


def stall_potion(name):
    b, g = stall(name, "Green", "Green", accent="Cream")
    cols = ("Red", "PotionGreen", "PotionPurple", "Pink", "Gold", "Navy")
    k = 0
    for shelf_z in (5.4, 7.2):  # 뒷벽 선반 두 줄
        b.box((0, SD / 2 - 1.3, shelf_z), (SW - 1.6, 1.4, 0.25), "WoodLight")
        for i in range(9):
            x = -6.4 + i * 1.6
            c = cols[k % len(cols)]
            k += 1
            tall = 0.9 + (i % 3) * 0.25
            if i % 2 == 0:
                b.ball((x, SD / 2 - 1.3, shelf_z + 0.55), 0.55, c, segs=7, rings=5)
                b.cyl((x, SD / 2 - 1.3, shelf_z + 1.25), 0.18, 0.18, 0.5, "Cream", segs=6)
            else:
                b.cyl((x, SD / 2 - 1.3, shelf_z + 0.12 + tall / 2), 0.45, 0.45, tall, c, segs=7)
                b.cyl((x, SD / 2 - 1.3, shelf_z + 0.12 + tall + 0.25), 0.2, 0.2, 0.5, "Cream", segs=6)
            b.cyl((x, SD / 2 - 1.3, shelf_z + (1.6 if i % 2 == 0 else 0.4 + tall + 0.25)), 0.22, 0.2, 0.3, "WoodLight", segs=6)  # 코르크
    # 카운터 위 큰 병
    for x, c in ((-5, "Pink"), (-1.5, "PotionPurple"), (2, "PotionGreen"), (5.2, "Red")):
        b.ball((x, -SD / 2 + 1.5, 5.4), 0.8, c, segs=8, rings=5)
        b.cyl((x, -SD / 2 + 1.5, 6.5), 0.28, 0.28, 0.8, "Cream", segs=6)
        b.cyl((x, -SD / 2 + 1.5, 7.0), 0.33, 0.3, 0.35, "WoodLight", segs=6)
        g.ball((x, -SD / 2 + 1.5, 5.4), 0.35, "GlowWarm", segs=5, rings=3)  # 병 속 불빛
    # 진저브레드 (카운터 오른쪽 끝)
    gx, gy, gz = 6.6, -SD / 2 + 1.4, 4.7
    b.ball((gx, gy, gz + 2.6), 0.75, "Ginger", scale=(1, 0.5, 1), segs=8, rings=5)
    b.box((gx, gy, gz + 1.25), (1.3, 0.55, 1.8), "Ginger")
    for s in (-1, 1):
        b.box((gx + s * 0.95, gy, gz + 1.7), (0.9, 0.5, 0.45), "Ginger", rot=(0, s * 0.5, 0))
        b.box((gx + s * 0.35, gy, gz + 0.2), (0.5, 0.5, 1.0), "Ginger")
    for z in (gz + 1.0, gz + 1.5):
        b.ball((gx, gy - 0.3, z), 0.13, "Red", segs=5, rings=3)
    b.box((gx, gy - 0.3, gz + 2.35), (0.6, 0.1, 0.12), "Cream")
    return b, g


def stall_upgrade(name):
    b, g = stall(name, "Purple", "PurpleDark", accent="Cream")
    for x in (-5.5, -2, 2, 5.5):  # 뒷벽 별 진열
        b.star((x, SD / 2 - 0.9, 6.6), 1.1, 0.45, 0.3, "Gold")
    b.box((0, SD / 2 - 1.2, 5.0), (SW - 1.6, 1.2, 0.25), "WoodLight")
    for i, x in enumerate((-6, -3.6, -1.2, 1.2, 3.6, 6)):  # 선반 위 작은 상자·병
        c = ("Gold", "Pink", "PotionPurple", "Cream", "Red", "PotionGreen")[i]
        b.box((x, SD / 2 - 1.2, 5.6), (1.0, 0.9, 1.0), c)
    # 위 화살표 판 (카운터 위)
    for x in (-4.8, 0, 4.8):
        b.box((x, -SD / 2 + 1.5, 5.4), (2.6, 0.3, 1.6), "Cream")
        b.prism([(x - 0.9, -SD / 2 + 1.25, 5.25), (x + 0.9, -SD / 2 + 1.25, 5.25), (x, -SD / 2 + 1.25, 6.15)], (0, -0.12, 0), "Gold")
        b.box((x, -SD / 2 + 1.25 - 0.06, 4.85), (0.6, 0.12, 0.8), "Gold")
    g.box((0, SD / 2 - 0.75, 8.2), (SW - 3, 0.15, 0.35), "GlowWarm")  # 뒷벽 위 불빛 띠
    return b, g


def wreath_arch(name):
    """포토존 리스 아치: 폭 약 24, 높이 약 19. 정면 -Y"""
    b, g = new()
    R = 10.0
    for s in (-1, 1):
        b.box((s * R, 0, 1.0), (3.4, 3.4, 2.0), "Stone")
        b.cyl((s * R, 0, 4.5), 1.25, 1.25, 5.0, "Green", segs=8)
        b.ball((s * R, 0, 1.6), 1, "Snow", scale=(2.4, 2.4, 0.9), segs=8, rings=4)
    b.torus((0, 0, 7.0), R, 1.6, "Green", major=18, minor=6, arc=math.pi)
    b.torus((0, 0, 7.0), R, 1.25, "GreenPine", major=18, minor=5, arc=math.pi, rot=(0, 0.09, 0), start=0)
    for k in range(13):  # 장식 공
        a = math.pi * (k + 0.5) / 13
        p = Vector((math.cos(a) * (R + 0.2), -1.55, 7 + math.sin(a) * (R + 0.2)))
        b.ball(p, 0.55, ("Red", "Gold", "Cream")[k % 3], segs=6, rings=4)
    for k in range(17):  # 금색 전구
        a = math.pi * (k + 0.5) / 17
        p = Vector((math.cos(a) * (R - 1.4), -1.3, 7 + math.sin(a) * (R - 1.4)))
        g.ball(p, 0.32, "GlowWarm", segs=6, rings=4)
    for k in range(7):  # 눈 덮인 윗부분
        a = math.pi * (0.25 + 0.5 * k / 6)
        b.ball((math.cos(a) * R, 0, 7 + math.sin(a) * R + 1.3), 1, "Snow", scale=(1.8, 1.4, 0.6), segs=6, rings=4)
    # 리본(꼭대기)
    top = Vector((0, -1.6, 7 + R + 0.4))
    for s in (-1, 1):
        b.ball(top + Vector((s * 1.3, 0, 0.2)), 1, "Red", scale=(1.3, 0.5, 0.9), segs=8, rings=5, rot=(0, s * 0.4, 0))
        b.box(top + Vector((s * 0.8, -0.1, -1.5)), (0.7, 0.3, 2.6), "Red", rot=(0, s * 0.35, 0))
    b.ball(top, 0.6, "RedDark", segs=6, rings=4)
    b.star(top + Vector((0, 0.1, 2.6)), 1.4, 0.6, 0.4, "Gold")
    return b, g


def gift_stack(name):
    b, g = new()
    for x, y, z, s, c, rib in ((0, 0, 0, 3.0, "Red", "Gold"), (2.6, -0.6, 0, 2.2, "Green", "Cream"),
                               (-2.4, -0.4, 0, 2.0, "Cream", "Red"), (0.4, 0.1, 3.0, 1.8, "Gold", "Red"),
                               (1.2, -2.6, 0, 1.4, "Purple", "Gold")):
        b.box((x, y, z + s / 2), (s, s, s), c)
        b.box((x, y, z + s / 2), (s * 0.22, s + 0.06, s + 0.06), rib)
        b.box((x, y, z + s / 2), (s + 0.06, s * 0.22, s + 0.06), rib)
        for k in (-1, 1):
            b.ball((x + k * s * 0.18, y, z + s + 0.2), s * 0.16, rib, scale=(1.3, 0.6, 0.9), segs=6, rings=4)
    return b, g


def snowman(name):
    b, g = new()
    b.ball((0, 0, 2.2), 2.4, "Snow", segs=10, rings=7)
    b.ball((0, 0, 5.4), 1.8, "Snow", segs=10, rings=7)
    b.ball((0, 0, 8.0), 1.3, "Snow", segs=10, rings=7)
    b.cyl((0, 0, 9.3), 1.4, 1.4, 0.25, "Navy", segs=10)
    b.cyl((0, 0, 10.3), 0.95, 0.95, 1.8, "Navy", segs=10)
    b.cyl((0, 0, 9.6), 0.98, 0.98, 0.35, "Red", segs=10)
    b.cyl((0, -1.5, 8.0), 0.22, 0.02, 1.2, "Carrot", segs=6, rot=(math.pi / 2, 0, 0))
    for s in (-1, 1):
        b.ball((s * 0.45, -1.15, 8.35), 0.14, "Coal", segs=5, rings=3)
    for z in (4.6, 5.4, 6.2):
        b.ball((0, -1.75, z - 0.2), 0.17, "Coal", segs=5, rings=3)
    b.torus((0, 0, 6.9), 1.25, 0.35, "Red", major=12, minor=4, rot=(math.pi / 2, 0, 0))
    b.box((0.7, -1.3, 6.0), (0.6, 0.3, 1.8), "Red", rot=(0, 0.2, 0))
    for s in (-1, 1):
        b.cyl((s * 2.6, 0, 6.2), 0.12, 0.1, 3, "WoodDark", segs=5, rot=(0, s * 1.0, 0))
    return b, g


# ================================================================ 만들기
BUILDINGS = [
    ("House_TimberA", lambda n: house_timber(n, "Cream", "Red", "Wood")),
    ("House_TimberB", lambda n: house_timber(n, "Pink", "Navy", "WoodDark", shutter="Navy")),
    ("House_TimberC", lambda n: house_timber(n, "Cream", "Green", "Wood", ridge="y", shutter="Red")),
    ("House_BrickA", lambda n: house_brick(n, "Purple", "Green")),
    ("House_BrickB", lambda n: house_brick(n, "Navy", "Red", brick="BrickDark")),
    ("Shop_A", lambda n: shop(n, "Cream", "Red", "RedDark")),
    ("Shop_B", lambda n: shop(n, "Pink", "Green", "Navy")),
    ("Townhouse_A", lambda n: townhouse(n, "Pink", "RedDark", True)),
    ("Townhouse_B", lambda n: townhouse(n, "Purple", "Navy", False)),
    ("Townhouse_C", lambda n: townhouse(n, "GreenLight", "RedDark", True)),
    ("Townhouse_D", lambda n: townhouse(n, "CreamDark", "Red", False)),
    ("Windmill_A", windmill),
    ("Cottage_A", lambda n: cottage(n, "Wood", "Red")),
    ("Cottage_B", lambda n: cottage(n, "Cream", "Navy")),
    ("Pine_A", lambda n: pine(n)),
    ("Pine_B", lambda n: pine(n, slim=True)),
    ("SnowBank_A", snowbank),
]
STALLS = [
    ("Stall_Roulette", stall_roulette),
    ("RouletteMachine", roulette_machine),
    ("Stall_Potion", stall_potion),
    ("Stall_Upgrade", stall_upgrade),
    ("WreathArch", wreath_arch),
    ("GiftStack", gift_stack),
    ("Snowman_A", snowman),
]
KIND = {"House": "house", "Shop": "shop", "Townhouse": "townhouse", "Windmill": "windmill", "Cottage": "cottage",
        "Pine": "pine", "SnowBank": "snowbank"}


def build_set(stem, entries, spacing=40):
    col = bpy.data.collections.new(stem)
    scene.collection.children.link(col)
    objs, info = [], {}
    for i, (name, fn) in enumerate(entries):
        body, glow = fn(name)
        loc = (i * spacing, 0, 0)
        tris = body.tri_count() + glow.tri_count()
        has_glow = len(glow.bm.faces) > 0
        ob = body.to_object(name + "__Body", PAL, col, loc)
        objs.append(ob)
        entry = {"tris": tris, "parts": {}}
        og = None
        if has_glow:
            og = glow.to_object(name + "__Glow", GLOW, col, loc)
            objs.append(og)
        else:
            glow.bm.free()
        for o in (ob, og):
            if not o:
                continue
            vs = [v.co for v in o.data.vertices]
            lo = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
            hi = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
            c, s = (lo + hi) / 2, hi - lo
            entry["parts"][o.name.split("__")[1]] = {"center": [round(x, 3) for x in c], "size": [round(x, 3) for x in s]}
            if o is ob:
                entry["footprint"] = [round(lo.x, 2), round(hi.x, 2), round(lo.y, 2), round(hi.y, 2), round(hi.z, 2)]
        info[name] = entry
        print(f"[market] {name}: tris {tris}")
    return col, objs, info


b_col, b_objs, b_info = build_set("MarketBuildings", BUILDINGS)
s_col, s_objs, s_info = build_set("MarketStalls", STALLS)
s_info["Stall_Roulette"]["anchors"] = {"Machine": [0, -SD / 2 + 2.4, 1.2]}
for n in ("Stall_Roulette", "Stall_Potion", "Stall_Upgrade"):
    s_info[n].setdefault("anchors", {})["Sign"] = [0, SIGN_Y - 0.12, STALL_H[n] + 2.0, 7.6, 1.8]

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_DIR, "ChristmasMarketKit.blend"))
K.export_fbx(os.path.join(OUT_DIR, "MarketBuildings.fbx"), b_objs)
K.export_fbx(os.path.join(OUT_DIR, "MarketStalls.fbx"), s_objs)

kit = {"buildings": b_info, "stalls": s_info}
with open(os.path.join(OUT_DIR, "ChristmasMarketKit.json"), "w") as f:
    json.dump(kit, f, indent=1, ensure_ascii=False)


# ---------------------------------------------------------------- Studio 스크립트의 KIT 표 바꿔 쓰기
def to_roblox(c):  # Blender (x, y, z) -> Roblox (x, z, -y)
    return (c[0], c[2], -c[1])


def lua_vec(v):
    return "Vector3.new(%s)" % ", ".join("%.3f" % x for x in v)


lines = ["local KIT = { -- make_christmas_market.py가 만든 치수 (손으로 고치지 않는다)"]
for group in (b_info, s_info):
    for name, e in group.items():
        fp = e["footprint"]
        kind = KIND.get(name.split("_")[0], "prop")
        # Roblox 기준: 폭(x), 정면에서 뒤까지 깊이, 높이, 원점에서 앞면까지 거리
        lines.append(f'\t{name} = {{ kind = "{kind}", width = {fp[1] - fp[0]:.2f}, depth = {fp[3] - fp[2]:.2f}, '
                     f'height = {fp[4]:.2f}, front = {-fp[2]:.2f}, back = {fp[3]:.2f}, xmin = {fp[0]:.2f}, xmax = {fp[1]:.2f},')
        for pname, p in e["parts"].items():
            lines.append(f"\t\t{pname} = {{ center = {lua_vec(to_roblox(p['center']))}, size = {lua_vec((p['size'][0], p['size'][2], p['size'][1]))} }},")
        for aname, a in e.get("anchors", {}).items():
            extra = f", w = {a[3]}, h = {a[4]}" if len(a) > 3 else ""
            lines.append(f"\t\t{aname}Anchor = {{ pos = {lua_vec(to_roblox(a[:3]))}{extra} }},")
        lines.append("\t},")
lines.append("}")
block = "\n".join(lines)
if os.path.exists(LAYOUT_LUA):
    src = open(LAYOUT_LUA, encoding="utf-8").read()
    a, b = src.find("-- KIT_INFO_BEGIN"), src.find("-- KIT_INFO_END")
    if a >= 0 and b > a:
        a = src.index("\n", a) + 1
        src = src[:a] + block + "\n" + src[b:]
        open(LAYOUT_LUA, "w", encoding="utf-8").write(src)
        print("[market] KIT 표를 바꿔 썼습니다:", LAYOUT_LUA)
with open(os.path.join(OUT_DIR, "ChristmasMarketKit_lua.txt"), "w", encoding="utf-8") as f:
    f.write(block + "\n")
total = sum(e["tris"] for g_ in (b_info, s_info) for e in g_.values())
print(f"[market] saved {OUT_DIR}  (모듈 {len(b_info) + len(s_info)}개, 삼각형 {total})")
