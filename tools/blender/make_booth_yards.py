"""광장 마켓 부스 다섯 개의 둘레 눈밭을 꽉 채우는 장식을 만든다 (룰렛: 사탕, 트리효과: 오너먼트, 업그레이드: 장난감+기차, 물약: 마법, 리더보드: 시상식).

실행 (PyPI의 bpy 모듈. 부스마다 따로 돌리면 빠르다):
  python tools/blender/make_booth_yards.py -- <저장할 폴더> [--only Roulette,Potion] [--render <미리보기 폴더>]
출력: <폴더>/Yard2<종류>.fbx, Yard2<종류>.blend, Yard2<종류>.json (색·재질·메시 치수·충돌 상자·불빛·기차 길)

- 시안: "사탕 부스" · "네 부스" 컨셉 그림 (2026-12-22).
- 좌표는 부스와 같다: 부스 바닥 가운데가 원점, 광장 쪽이 -Y, 위가 +Z, 단위 스터드. 메시 이름 Yard2<종류>[_P번호]_<색>.
- 기차 칸은 Yard2Upgrade_T<번호>_<색>: 칸마다 자기 바닥 가운데가 원점(앞 -Y)이고, 게임에서 src/client/BoothTrain.luau가 선로를 따라 움직인다.
- 비워 두는 곳: 부스 앞뒤 가운데 길(폭 LANE)과 부스 바로 앞뒤 통로. 겹치면 [겹침]으로 알려 준다.
"""
import json
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import booth_kit as K  # noqa: E402
import yard_kit as Y  # noqa: E402
from yard_kit import YB, PI, T, rot_z, S  # noqa: E402
import bpy  # noqa: E402
import bmesh  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.abspath(argv[0] if argv and not argv[0].startswith("--") else "assets/models/map")
ONLY = argv[argv.index("--only") + 1].split(",") if "--only" in argv else ["Roulette", "TreeFx", "Upgrade", "Potion", "Leaderboard"]
RENDER = os.path.abspath(argv[argv.index("--render") + 1]) if "--render" in argv else None
LANE = 4.6  # 가운데 길 반쪽 폭
MAX_H = 12.8  # 별 기둥 전구 줄(가장 낮은 곳 12.9) 아래

# 부품: 함수, 차지하는 반지름, 충돌 상자 (폭, 깊이, 높이) 또는 None(지나갈 수 있음)
ITEMS = {
    "cane": (lambda b, **k: Y.cane(b, **k), 1.5, (1.6, 1.6, 9)),
    "lollipops": (Y.lollipops, 1.9, (2.6, 1.8, 6)),
    "lollipop": (Y.lollipop, 1.2, (0.6, 0.6, 6)),
    "ginger_man": (Y.ginger_man, 1.9, (3.2, 1.0, 5)),
    "ginger_house": (Y.ginger_house, 3.0, (4.6, 4.2, 5)),
    "gumdrops": (Y.gumdrops, 1.4, (2.0, 1.8, 1)),
    "wrapped": (Y.wrapped, 1.2, None),
    "candy_jar": (Y.candy_jar, 1.0, (1.6, 1.6, 2.2)),
    "gifts": (Y.gifts, 2.2, (3.6, 2.8, 2)),
    "gift": (Y.gift, 1.2, (1.7, 1.7, 1.5)),
    "pine": (Y.pine, 2.3, (1.6, 1.6, 9)),
    "deco_tree": (Y.deco_tree, 2.2, (2.2, 2.2, 7)),
    "lamp": (Y.lamp, 0.9, (1.0, 1.0, 4.4)),
    "pole": (Y.pole, 0.8, (0.7, 0.7, 10)),
    "striped_post": (Y.striped_post, 0.7, (0.7, 0.7, 4)),
    "barrel": (Y.barrel, 1.2, (2.0, 2.0, 2.4)),
    "crate": (Y.crate, 1.4, (2.0, 2.0, 1.9)),
    "stack": (Y.stack, 2.4, (4.2, 2.6, 3.4)),
    "ornament": (Y.ornament, 2.6, (4.2, 4.2, 5)),
    "ornament_pile": (Y.ornament_pile, 2.2, (3.8, 2.6, 2)),
    "reindeer": (Y.light_reindeer, 2.2, (1.6, 4.0, 5)),
    "poinsettia": (Y.poinsettia, 1.2, (1.3, 1.3, 1.4)),
    "snowman": (Y.snowman, 1.9, (2.6, 2.6, 5.5)),
    "sled": (Y.sled, 2.2, (1.7, 4.2, 1.8)),
    "nutcracker": (Y.nutcracker, 1.8, (3.0, 2.8, 8)),
    "rocking_horse": (Y.rocking_horse, 2.4, (1.7, 4.8, 4.5)),
    "blocks": (Y.blocks, 1.9, (3.4, 1.8, 3)),
    "drum": (Y.drum, 1.3, (2.2, 2.2, 1.8)),
    "bear": (Y.bear, 1.5, (2.0, 2.4, 3.2)),
    "gears": (Y.gears, 2.3, (4.2, 1.6, 3)),
    "workbench": (Y.workbench, 2.4, (4.2, 1.8, 2.5)),
    "sack": (Y.sack, 1.8, (2.8, 2.8, 3)),
    "ball": (Y.soldier_ball, 1.0, (1.5, 1.5, 1.6)),
    "globe": (Y.globe, 2.5, (4.0, 4.0, 5.5)),
    "crystals": (Y.crystals, 2.8, (4.0, 3.4, 4.5)),
    "mushrooms": (Y.mushrooms, 1.9, None),
    "cauldron": (Y.cauldron, 1.8, (3.0, 3.0, 2.9)),
    "potions": (Y.potions, 2.0, (3.6, 2.4, 2.5)),
    "big_potion": (Y.big_potion, 1.2, (2.0, 2.0, 3)),
    "moon_post": (Y.moon_post, 1.2, (0.9, 0.9, 8)),
    "books": (Y.books, 1.3, (2.1, 1.7, 1.9)),
    "clump": (Y.clump, 0.9, None),
    "peppermint": (Y.peppermint, 0.0, None),
    "stone_star": (Y.stone_star, 0.0, None),
    "wood_disc": (Y.wood_disc, 0.0, None),
    "flake_disc": (Y.flake_disc, 0.0, None),
    "trophy": (Y.trophy, 2.2, (3.6, 3.6, 8)),
    "medal": (Y.medal, 1.7, (3.2, 1.2, 6)),
    "crown_stand": (Y.crown_stand, 1.6, (2.5, 2.5, 4)),
    "banner_pole": (Y.banner_pole, 1.0, (1.1, 1.1, 9)),
    "spotlight": (Y.spotlight, 0.95, (1.4, 1.4, 3.5)),
    "popper": (Y.popper, 1.2, (1.5, 1.6, 3)),
    "balloons": (Y.balloons, 1.3, (1.7, 1.7, 1.6)),
    "bleachers": (Y.bleachers, 2.4, (4.7, 2.8, 2.6)),
    "trumpeter": (Y.trumpeter, 1.6, (2.6, 2.4, 7)),
    "fan": (Y.fan, 0.85, (1.0, 1.0, 1.9)),
    "rosette": (Y.rosette, 0.8, (0.5, 0.5, 3)),
    "star_post": (Y.star_post, 0.75, (0.7, 0.7, 4)),
    "medal_disc": (Y.medal_disc, 0.0, None),
}


class Yard:
    def __init__(self, kind, left, right, front, back, booth, seed):
        """left·right·front·back: 눈밭 끝까지 거리. booth: (반쪽 폭, 앞, 뒤) 부스와 통로가 쓰는 자리."""
        self.kind, self.ext, self.booth = kind, (left, right, front, back), booth
        self.b = YB("Yard2" + kind)
        self.rnd = random.Random(seed)
        self.spots = []  # (x, y, r, 이름)
        self.solids, self.lights = [], []
        self.path = None

    def edge(self, a, k=1.0):
        """눈밭 가장자리 점 (a: 각도, 네모에 가까운 타원)."""
        l, r, f, bk = self.ext
        c, s = math.cos(a), math.sin(a)
        n = 2 / 2.7
        x = math.copysign(abs(c) ** n, c) * (r if c > 0 else l) * k
        y = math.copysign(abs(s) ** n, s) * (bk if s > 0 else f) * k
        return x, y

    def inside(self, x, y, k):
        l, r, f, bk = self.ext
        return (abs(x) / ((r if x > 0 else l) * k)) ** 2.7 + (abs(y) / ((bk if y > 0 else f) * k)) ** 2.7 <= 1

    def blocked(self, x, y, r):
        w, f, bk = self.booth
        if abs(x) < w + r and -f - r < y < bk + r:
            return "부스"
        if abs(x) < LANE + r and r > 0:
            return "길"
        if self.path and r > 0:
            d = min(math.hypot(x - px, y - py) for px, py in self.pathpts)
            if d < r + 1.6:
                return "선로"
        for sx, sy, sr, name in self.spots:
            if math.hypot(x - sx, y - sy) < (r + sr) * 0.93:
                return name
        return None

    def put(self, name, x, y, rot=0.0, s=1.0, solid=True, tol=False, **kw):
        fn, r, box = ITEMS[name]
        r *= s
        hit = self.blocked(x, y, r * 0.9) if r else None
        if hit and not tol:
            print(f"[겹침] {self.kind} {name} ({x}, {y}) <-> {hit}")
        self.b.m = T(x, y, 0) @ rot_z(math.radians(rot)) @ S(s)
        fn(self.b, **kw)
        self.b.m = Matrix.Identity(4)
        if r:
            self.spots.append((x, y, r, name))
        if box and solid:
            h = kw.get("h", box[2])
            self.solids.append([round(v, 3) for v in (x, y, rot, box[0] * s, box[1] * s, h * s)])

    def light(self, x, y, z, rng=12, power=0.9, color=(255, 204, 128)):
        self.lights.append([x, y, z, rng, power, list(color)])

    def lamp(self, x, y, h=4.4):
        self.put("lamp", x, y, h=h)
        self.light(x, y, h - 0.9, 14, 1.0)

    def fence(self, a0, a1, k=0.985, colors=Y.WARM, gap=3.3):
        pts = [self.edge(math.radians(a0 + (a1 - a0) * i / 60), k) for i in range(61)]
        L = [0]
        for p, q in zip(pts, pts[1:]):
            L.append(L[-1] + math.dist(p, q))
        n = max(1, round(L[-1] / gap))
        out = []
        for i in range(n + 1):
            d = L[-1] * i / n
            j = min(range(len(L)), key=lambda q: abs(L[q] - d))
            out.append(pts[j])
        Y.fence(self.b, out, colors, seed=int(a0) % 97)
        for i, (x, y) in enumerate(out):
            self.spots.append((x, y, 0.75, "울타리"))
            if i:
                px, py = out[i - 1]
                self.spots.append(((x + px) / 2, (y + py) / 2, 0.8, "울타리"))
                self.solids.append([round(v, 3) for v in ((x + px) / 2, (y + py) / 2, math.degrees(math.atan2(y - py, x - px)), math.dist((x, y), (px, py)), 0.6, 2.3)])

    def rim(self, open_=5.2):
        """가장자리를 두르는 둥근 눈 덩이. 앞뒤 가운데 길은 비운다."""
        a = 0.0
        i = 0
        while a < 2 * PI:
            k = self.rnd.uniform(0.99, 1.03)
            x, y = self.edge(a, k)
            r = self.rnd.uniform(1.25, 2.1)
            if abs(x) > open_ + r * 0.8:
                self.b.dome("Snow" if i % 4 else "Snow2", (x, y, -0.04), r * 1.15, r * 0.95, r * self.rnd.uniform(0.42, 0.62), seed=i + 500, seg=12, rings=4)
                x2, y2 = self.edge(a + 0.03, k * 0.955)
                if i % 2:
                    r2 = r * 0.6
                    self.b.dome("Snow", (x2, y2, -0.04), r2 * 1.2, r2, r2 * 0.55, seed=i + 900)
            x1, y1 = self.edge(a + 0.01)
            sp = math.dist(self.edge(a), (x1, y1)) / 0.01
            a += r * 1.25 / max(sp, 6)
            i += 1

    def corners(self, eaves, pines=(), colors=Y.WARM, h=10.3):
        """네 모서리: 부스 처마로 전구 줄을 거는 기둥 + 바깥쪽 눈 덮인 나무.
        eaves: 전구 줄을 묶는 처마 자리 (x, y, z) 목록 (오른쪽 뒤 기준. 다른 모서리는 뒤집어 쓴다)."""
        for a in (52, 128, 232, 308):
            x, y = self.edge(math.radians(a), 0.955)
            self.put("pole", x, y, h=h, tol=True)
            sx, sy = math.copysign(1, x), math.copysign(1, y)
            for i, (ex, ey, ez) in enumerate(eaves):
                Y.wire(self.b, (x, y, h - 0.2), (ex * sx, ey * sy, ez), 0.8, 1.1, colors, 0.22, a + i)
        for a, h_ in pines:
            x, y = self.edge(math.radians(a), 1.08)
            self.put("pine", x, y, h=h_, seed=a, tol=True)
            self.b.m = T(x, y, 0)
            for i in range(3):  # 나무 밑 눈
                t = 2.1 * i + a
                self.b.dome("Snow", (math.cos(t) * 1.9, math.sin(t) * 1.9, -0.04), 1.7, 1.4, 0.7, seed=a + i)
            self.b.m = Matrix.Identity(4)

    def fill(self, pool, n, k=0.88, smin=0.8, smax=1.1):
        """남은 빈자리에 작은 장식을 뿌린다."""
        done = tries = 0
        l, r, f, bk = self.ext
        while done < n and tries < n * 260:
            tries += 1
            name, kw = pool[(done + tries // 90) % len(pool)]
            s = self.rnd.uniform(smin, smax)
            x, y = self.rnd.uniform(-l, r), self.rnd.uniform(-f, bk)
            rad = ITEMS[name][1] * s
            if not self.inside(x, y, k) or self.blocked(x, y, rad):
                continue
            kw = {q: (v(self.rnd) if callable(v) else v) for q, v in kw.items()}
            self.put(name, x, y, rot=(0 if y < 0 else 180) + self.rnd.uniform(-35, 35), s=s, **kw)
            done += 1
        print(f"[채움] {self.kind}: 작은 장식 {done}개")


SEED = lambda r: r.randrange(1000)
STYLE = lambda r: r.randrange(8)


# ================================================================ 룰렛: 사탕 나라
def yard_roulette():
    y = Yard("Roulette", 25, 25, 21, 20, (19.2, 10.6, 10.6), 11)
    for px, py, r in ((0.2, -13.0, 1.9), (-0.7, -16.8, 1.75), (0.6, -20.3, 1.6), (0, 12.9, 1.9), (0.8, 16.5, 1.75), (-0.5, 19.8, 1.6)):
        y.put("peppermint", px, py, r=r)
    for a0, a1 in ((285, 327), (213, 255), (33, 73), (107, 147)):
        y.fence(a0, a1)
    y.corners([(15.8, 8.2, 12.5), (16.0, 1.5, 12.5)], [(36, 11.0), (144, 10.4), (216, 10.2), (324, 11.4)])
    # 큰 지팡이 사탕 (리본), 작은 것
    y.put("cane", -21.6, -10.2, 0, h=11.2, r=0.88, bow_z=5.6, bow_s=1.9)
    y.put("cane", 21.6, -10.2, 180, h=11.2, r=0.88, bow_z=5.6, bow_s=1.9)
    y.put("cane", -21.4, 10.4, 0, h=10.6, r=0.85, bow_z=5.3, bow_s=1.8)
    y.put("cane", 21.4, 10.4, 180, h=10.6, r=0.85, bow_z=5.3, bow_s=1.8)
    y.put("cane", -18.4, -13.0, 20, h=6.8, r=0.55)
    y.put("cane", 18.2, -13.0, 160, h=7.4, r=0.55, c0="CandyPink")
    y.put("cane", 18.0, 12.8, 200, h=6.8, r=0.55)
    y.put("cane", -18.2, 12.8, -20, h=7.4, r=0.55, c0="Green")
    # 앞
    y.put("ginger_house", -9.6, -14.6, 12, s=1.02)
    y.put("ginger_man", 7.2, -13.4, 0, h=5.4)
    y.put("deco_tree", 14.4, -13.4, h=8.0, seed=2)
    y.put("lollipops", -14.6, -14.4, 10, s=1.05)
    y.put("gifts", 10.7, -12.7, -8, seed=1, big=0.85, tol=True)
    y.lamp(-5.9, -18.4)
    y.lamp(5.9, -18.4)
    # 뒤
    y.put("ginger_house", 9.8, 14.2, 192, s=0.98)
    y.put("ginger_man", -7.3, 13.2, 180, h=5.2)
    y.put("deco_tree", -14.2, 13.4, h=7.6, seed=5, baubles=("CandyPink", "CandyMint", "CandyWhite", "CandyYellow"))
    y.put("lollipops", 14.7, 14.0, 170, s=1.05)
    y.put("gifts", -10.7, 12.8, 172, seed=4, big=0.85, tol=True)
    y.lamp(-5.9, 17.4)
    y.lamp(5.9, 17.4)
    # 양옆
    for sx in (-1, 1):
        y.put("striped_post", sx * 22.6, -4.6)
        y.put("striped_post", sx * 22.6, 4.6)
        y.light(sx * 22.6, 0, 4, 12, 0.8)
        y.put("lollipop", sx * 21.6, -7.2, sx * 25, h=5.6, r=1.2, colors=("CandyMint", "CandyWhite"), tol=True)
        y.put("lollipop", sx * 21.6, 7.2, 180, h=6.0, r=1.3, colors=("CandyPurple", "CandyWhite"), tol=True)
        y.put("candy_jar", sx * 21.2, 2.2, s=1.0)
        y.put("wrapped", sx * 21.4, -2.2, 60, s=0.95)
    cs = ("CandyRed", "CandyMint", "CandyPink", "CandyYellow", "CandyPurple", "CandyBlue")
    y.fill([("gumdrops", {"seed": SEED}), ("wrapped", {"c0": lambda r: r.choice(cs), "tilt": lambda r: r.uniform(-0.25, 0.25)}),
            ("gift", {"style": STYLE}), ("striped_post", {"c0": lambda r: r.choice(("CandyRed", "CandyMint", "CandyPink"))}),
            ("lollipop", {"h": lambda r: r.uniform(3.4, 4.8), "r": 0.95, "colors": lambda r: (r.choice(cs), "CandyWhite")}),
            ("candy_jar", {"fill": lambda r: tuple(r.sample(cs, 3))}), ("poinsettia", {"seed": SEED})], 34)
    y.fill([("clump", {"seed": SEED, "r": 0.9}), ("gumdrops", {"seed": SEED})], 22, k=0.9, smin=0.55, smax=0.9)
    y.rim()
    return y


# ================================================================ 트리효과: 오너먼트 정원
def yard_treefx():
    y = Yard("TreeFx", 24, 25, 19.5, 19.5, (16.2, 9.4, 9.4), 22)
    for px, py in ((0.2, -14.8), (-0.6, -18.6), (0, 14.8), (0.6, 18.6)):
        y.put("flake_disc", px, py, r=1.75)
    C = Y.MULTI
    for a0, a1 in ((287, 327), (213, 253), (33, 73), (112, 134)):
        y.fence(a0, a1, colors=C)
    y.corners([(11.0, 6.0, 12.2), (15.0, 3.0, 12.2)], [(36, 11.2), (324, 10.6)], C)
    # 큰 눈꽃 오너먼트
    y.put("ornament", -9.6, -13.2, 0, r=2.5, tilt=-0.08)
    y.put("ornament", 10.0, 13.2, 180, r=2.5, color="Teal", tilt=0.08)
    y.put("ornament", 21.2, -4.6, 40, r=1.9, color="Green", deco="band")
    y.put("ornament", -20.4, 4.8, -140, r=2.1, color="CandyRed", deco="band")
    y.put("ornament", 14.4, -13.9, 20, r=1.5, color="RibbonGold", deco="band")
    y.put("ornament", -14.6, 13.4, 160, r=1.7, color="Plum", deco="flake")
    # 사슴·트리·눈사람
    y.put("reindeer", 10.4, -13.6, -20, s=1.0)
    y.put("reindeer", -9.6, 13.4, 200, s=1.0)
    y.put("deco_tree", 19.6, -9.4, h=9.0, seed=3)
    y.put("deco_tree", 19.4, 9.6, h=9.6, seed=6, baubles=("CandyBlue", "CandyWhite", "RibbonGold", "Teal"))
    y.put("deco_tree", -19.4, -7.6, h=8.4, seed=9, baubles=("RibbonGold", "CandyWhite", "CandyRed"))
    y.put("snowman", 14.6, 13.8, 165, s=0.95)
    y.put("snowman", -15.0, -11.6, 15, s=0.95, scarf="Green")
    y.put("ornament_pile", 14.8, -10.6, 0, seed=1, s=0.8, tol=True)
    y.put("gifts", 6.9, -12.4, 0, seed=7, big=0.8, tol=True)
    y.put("gifts", -6.6, -15.6, 0, seed=2, big=0.75, tol=True)
    y.put("gifts", 6.8, 12.4, 180, seed=3, big=0.8, tol=True)
    y.put("gifts", -6.6, 15.2, 180, seed=8, big=0.75, tol=True)
    y.lamp(6.0, -17.8)
    y.lamp(-6.1, -18.2)
    y.lamp(6.0, 17.4)
    y.lamp(-6.1, 18.2)
    for sx in (-1, 1):
        y.put("striped_post", sx * 19.0, 0.6, c0="Green")
        y.light(sx * 19.5, 0, 4, 12, 0.8)
    y.put("ornament_pile", 20.6, 2.6, 90, seed=4, s=0.95)
    y.put("ornament_pile", -20.4, -2.2, -90, seed=6, s=0.95)
    cs = ("CandyRed", "RibbonGold", "Teal", "Green", "CandyPink", "Plum", "CandyBlue")
    ITEMS["bauble"] = (lambda b, r=0.8, color="CandyRed", stripe=False: Y.ornament_lite(b, r, color, stripe), 0.9, None)
    y.fill([("bauble", {"r": lambda r: r.uniform(0.55, 0.95), "color": lambda r: r.choice(cs), "stripe": lambda r: r.random() < 0.5}),
            ("poinsettia", {"seed": SEED}), ("gift", {"style": STYLE}), ("striped_post", {"c0": lambda r: r.choice(("Green", "CandyRed"))}),
            ("ornament_pile", {"seed": SEED})], 32)
    y.fill([("clump", {"seed": SEED, "r": 0.9}), ("bauble", {"r": 0.6, "color": lambda r: r.choice(cs)})], 24, k=0.9, smin=0.55, smax=0.9)
    y.rim()
    return y


# ================================================================ 업그레이드: 장난감 공방 + 기차
def yard_upgrade():
    y = Yard("Upgrade", 23, 25, 20.5, 20, (17.6, 8.0, 8.0), 33)
    y.path = Y.RoundRect(20.0, 11.2, 5.5, 0.3, 0.0)
    y.pathpts = [y.path.at(i * y.path.length / 160) for i in range(160)]
    Y.track(y.b, y.path)
    for px, py in ((0.2, -15.3), (-0.6, -19.2), (0, 15.0), (0.6, 18.8)):
        y.put("wood_disc", px, py, r=1.75)
    for a0, a1 in ((285, 334), (206, 255), (26, 73), (107, 154)):
        y.fence(a0, a1)
    y.corners([(14.8, 5.6, 12.5), (15.0, 1.0, 12.5)], [(36, 11.0), (144, 10.6), (330, 10.4)])
    # 선로 바깥 앞
    y.put("nutcracker", -6.9, -15.3, 0, h=8.4)
    y.put("nutcracker", 6.9, -15.3, 0, h=8.4, coat="Navy")
    y.put("rocking_horse", -11.6, -15.6, -55, s=0.95)
    y.put("blocks", 11.3, -15.4, 5, seed=1)
    y.put("bear", 14.7, -15.6, -10, s=1.05)
    y.put("sack", -15.6, -14.9, 10, s=0.9, tol=True)
    # 뒤
    y.put("nutcracker", -6.9, 15.1, 180, h=8.0, coat="Green")
    y.put("nutcracker", 6.9, 15.1, 180, h=8.0)
    y.put("workbench", 11.4, 15.6, 180, s=0.95)
    y.put("rocking_horse", -11.5, 15.4, 125, s=0.95)
    y.put("gears", 16.0, 14.6, 200, s=0.85, tol=True)
    y.put("deco_tree", -16.0, 14.6, h=6.6, seed=4, tol=True)
    # 양옆 (부스와 선로 사이는 좁아 비우고 바깥에 둔다)
    for x, yy, st in ((22.9, -6.0, 0), (22.9, 5.6, 1), (-21.9, -5.6, 2), (-21.9, 5.4, 3)):
        y.put("striped_post", x, yy, s=0.85, c0="CandyRed" if st % 2 else "Green", tol=True)
    y.light(21.5, -8.5, 4, 14, 0.9)
    y.light(-20.5, -8.5, 4, 14, 0.9)
    y.light(21.5, 8.5, 4, 14, 0.9)
    y.light(-20.5, 8.5, 4, 14, 0.9)
    y.light(0, -15, 5, 14, 0.7)
    y.light(0, 15, 5, 14, 0.7)
    # 선로 안쪽: 부스 앞 통로 옆 모서리
    for x, yy, st in ((-15.4, -8.4, 1), (15.4, -8.4, 0), (-15.2, 8.6, 4), (15.2, 8.6, 5)):
        y.put("gift", x, yy, 12 * st, s=0.8, style=st, tol=True)
    y.put("drum", 13.2, -8.7, s=0.72, tol=True)
    y.put("ball", -13.2, -8.7, s=0.9, tol=True)
    y.put("drum", -13.0, 8.9, s=0.72, tol=True)
    y.put("ball", 13.0, 8.9, s=0.9, tol=True)
    y.fill([("gift", {"style": STYLE}), ("ball", {}), ("drum", {}), ("poinsettia", {"seed": SEED}), ("striped_post", {"c0": lambda r: r.choice(("CandyRed", "Green"))}),
            ("bear", {"scarf": lambda r: r.choice(("CandyRed", "Green", "Navy"))}), ("barrel", {})], 26, k=0.93, smin=0.6, smax=0.85)
    y.fill([("clump", {"seed": SEED, "r": 0.8})], 18, k=0.93, smin=0.5, smax=0.85)
    y.rim()
    return y


# ================================================================ 물약: 마법 정원
def yard_potion():
    y = Yard("Potion", 24, 23, 19.5, 19.5, (17.6, 8.6, 8.6), 44)
    for px, py in ((0.2, -11.6), (-0.7, -15.2), (0.5, -18.8), (0, 11.6), (0.7, 15.2), (-0.5, 18.8)):
        y.put("stone_star", px, py, r=1.75)
    C = ("GlowWarm", "PotionPurple", "PotionPink", "PotionBlue")
    for a0, a1 in ((286, 330), (210, 254), (30, 73), (107, 150)):
        y.fence(a0, a1, colors=C)
    y.corners([(14.8, 5.6, 12.5), (15.0, 1.0, 12.5)], [(36, 10.6), (144, 11.2)], C)
    y.put("globe", -9.0, -13.0, 0, r=2.4)
    y.put("globe", -13.8, -13.6, 0, r=1.7, base="crate", inner="tree")
    y.put("crystals", 14.0, -13.0, 0, s=1.1, seed=1)
    y.put("cauldron", 8.0, -12.4, 0, s=1.05)
    y.put("moon_post", -17.6, -12.0, 0, h=9.6)
    y.put("moon_post", 18.8, -9.4, 180, h=9.0, kind="star")
    # 뒤
    y.put("globe", 9.0, 13.0, 180, r=2.4, inner="tree")
    y.put("globe", 13.8, 13.4, 180, r=1.7, base="crate")
    y.put("crystals", -14.0, 12.9, 180, s=1.1, seed=5, main="CrystalPurple", accent="Crystal")
    y.put("cauldron", -8.0, 12.4, 180, s=1.05, liquid="PotionGreen")
    y.put("moon_post", 17.6, 11.4, 180, h=9.6)
    y.put("moon_post", -18.8, 9.4, 0, h=9.0, kind="star")
    # 양옆
    y.put("crystals", -20.8, -5.6, -90, s=0.85, seed=8, main="CrystalPurple", accent="Crystal")
    y.put("crystals", 20.2, 5.4, 90, s=0.8, seed=9)
    y.put("mushrooms", 20.2, -5.4, 90, s=1.15, seed=1)
    y.put("mushrooms", -20.6, 5.4, -90, s=1.15, seed=2)
    y.put("books", -19.6, -1.6, -80, seed=1)
    y.put("books", 19.4, 1.4, 80, seed=3)
    y.put("potions", 20.0, -1.8, 80, seed=2, s=0.85, tol=True)
    y.put("potions", -20.2, 1.6, -80, seed=4, s=0.85, tol=True)
    y.lamp(-5.8, -17.2)
    y.lamp(5.8, -17.2)
    y.lamp(-5.8, 17.2)
    y.lamp(5.8, 17.2)
    y.light(14, -13, 4, 16, 1.2, (140, 150, 255))
    y.light(-14, 13, 4, 16, 1.2, (190, 130, 255))
    y.light(-9, -13, 6, 12, 0.9)
    y.light(9, 13, 6, 12, 0.9)
    cs = ("PotionPurple", "PotionPink", "PotionBlue", "PotionGreen", "PotionYellow")
    y.fill([("mushrooms", {"seed": SEED}), ("big_potion", {"liquid": lambda r: r.choice(cs), "shape": lambda r: r.randrange(2)}), ("gift", {"style": lambda r: r.choice((0, 7, 5, 2))}),
            ("books", {"seed": SEED}), ("striped_post", {"c0": "PurpleCloth"}), ("potions", {"seed": SEED})], 30, smin=0.6, smax=0.95)
    ITEMS["mini_crystal"] = (lambda b, seed=0: Y.crystals(b, 0.32, seed), 0.9, None)
    y.fill([("clump", {"seed": SEED, "r": 0.9}), ("mini_crystal", {"seed": SEED}), ("mushrooms", {"seed": SEED})], 26, k=0.9, smin=0.45, smax=0.85)
    y.rim()
    return y


# ================================================================ 리더보드: 시상식 축제
def yard_leaderboard():
    # 왼쪽 앞에 길, 오른쪽에 트리효과 부스 눈밭이 있어 다른 부스보다 좁다. 부스 모델 자리는 눈 더미까지 ±19.4 x ±13.3
    y = Yard("Leaderboard", 21.5, 21.5, 19.5, 20, (19.0, 12.6, 12.6), 55)
    for px, py in ((0.1, -14.6), (-0.5, -18.4), (0, 14.6), (0.5, 18.6)):
        y.put("medal_disc", px, py, r=1.8)
    for a0, a1 in ((286, 327), (213, 254), (33, 74), (106, 147)):
        y.fence(a0, a1)
    y.corners([(15.6, 5.0, 12.2), (15.8, 1.2, 12.2)], [(36, 10.8), (144, 10.4)])
    for f in (1, -1):  # 앞(1)과 뒤(-1)는 180도 돌린 같은 배치, 색과 순서만 다르다
        t = 0 if f > 0 else 180
        P = lambda name, x, yy, rot=0, **kw: y.put(name, f * x, f * yy, rot + t, **kw)
        P("trumpeter", -7.3, -14.4, 14, h=7.0, coat="CandyRed" if f > 0 else "Navy", flag="Green" if f > 0 else "CandyRed")
        P("trumpeter", 7.3, -14.4, -14, h=7.0, coat="Green" if f > 0 else "CandyRed", flag="CandyRed" if f > 0 else "Navy")
        P("medal", -10.9, -15.6, 10, tol=True)
        P("crown_stand", 10.8, -15.6, 0, s=1.05, tol=True)
        P("bleachers", -14.6, -13.4, 48, s=0.86, seed=0 if f > 0 else 2, tol=True)
        P("bleachers", 14.6, -13.4, -48, s=0.86, seed=1 if f > 0 else 3, tol=True)
        P("banner_pole", -11.3, -12.4, 0, h=9.6, color="CandyRed", tol=True)
        P("banner_pole", 11.3, -12.4, 0, h=9.6, color="Green", mark="tree", tol=True)
        P("spotlight", -6.6, -17.5, 196, s=0.95, tol=True)
        P("spotlight", 6.6, -17.5, 164, s=0.95, tol=True)
        P("balloons", -18.3, -8.6, 0, seed=1 + f, tol=True)
        P("balloons", 18.3, -8.6, 0, seed=4 + f, tol=True)
        y.light(f * -11, f * -14.5, 6.5, 14, 1.0)
        y.light(f * 11, f * -14.5, 6.5, 14, 1.0)
        for sx in (-1, 1):  # 기둥에서 깃대로 세모 깃발 줄
            x, yy = y.edge(math.radians(308 if sx * f > 0 else 232) if f > 0 else math.radians(52 if sx * f > 0 else 128), 0.955)
            Y.bunting(y.b, (x, yy, 8.4), (f * sx * 11.3, f * -12.4, 8.0), 0.8)
    for sx in (-1, 1):  # 옆: 큰 우승컵
        y.put("trophy", sx * 18.5, 0, sx * 90, h=8.2, tol=True)
        y.put("star_post", sx * 20.2, -3.5, tol=True)
        y.put("star_post", sx * 20.2, 3.5, tol=True, c0="Green")
        y.put("popper", sx * 19.6, -5.9, sx * 80, seed=1 + sx, s=0.85, tol=True)
        y.put("popper", sx * 19.6, 5.9, sx * 100, seed=5 + sx, s=0.85, color="Green", tol=True)
        y.light(sx * 20.6, 0, 5, 13, 1.0)
    y.fill([("rosette", {"n": SEED}), ("gift", {"style": STYLE}), ("fan", {"kind": lambda r: r.choice(Y.FANS), "scarf": lambda r: r.choice(Y.PARTY[:3]), "flag": lambda r: r.choice(Y.PARTY)}),
            ("star_post", {"h": 3.0, "c0": lambda r: r.choice(("CandyRed", "Green"))}), ("drum", {}), ("poinsettia", {"seed": SEED})], 26, k=0.9, smin=0.7, smax=0.95)
    y.fill([("clump", {"seed": SEED, "r": 0.8})], 16, k=0.92, smin=0.5, smax=0.85)
    for px, py in ((0, -16.5), (0, 16.5)):  # 길 위에 떨어진 색종이
        y.b.m = T(px, py, 0) @ S(1.5, 0.9, 1)
        Y.confetti(y.b, 60, 3.6, 0.03, 0.06, seed=int(py))
        y.b.m = Matrix.Identity(4)
    y.rim()
    return y


YARDS = {"Leaderboard": yard_leaderboard, "Roulette": yard_roulette, "TreeFx": yard_treefx, "Upgrade": yard_upgrade, "Potion": yard_potion}


# ================================================================ 저장
def bounds(objs):
    lo, hi = Vector((1e9,) * 3), Vector((-1e9,) * 3)
    for o in objs:
        for v in o.data.vertices:
            for i in range(3):
                lo[i], hi[i] = min(lo[i], v.co[i]), max(hi[i], v.co[i])
    return lo, hi


def export(name, objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, name + ".fbx"), use_selection=True, axis_forward="-Z", axis_up="Y", apply_unit_scale=True,
                             apply_scale_options="FBX_SCALE_NONE", mesh_smooth_type="FACE", object_types={"MESH"})
    sizes, total = {}, 0
    for o in objs:
        lo, hi = bounds([o])
        sizes[o.name] = round(max(hi - lo), 4)  # Roblox가 FBX를 키운 배율을 되찾을 때 쓴다
        tris = len(o.data.polygons)
        total += tris
        assert tris < 20000, (o.name, tris)
    lo, hi = bounds(objs)
    print(f"[{name}] 물체 {len(objs)}개, 삼각형 {total}, x {lo.x:.1f}~{hi.x:.1f} y {lo.y:.1f}~{hi.y:.1f} 높이 {hi.z:.1f}")
    assert hi.z < MAX_H, "전구 줄에 닿는다"
    return sizes, total


def build(kind):
    y = YARDS[kind]()
    objs = y.b.finish()
    name = "Yard2" + kind
    train, trains = None, []
    if y.path:
        gap = 4.35
        cars = []
        for i, (label, fn) in enumerate(Y.TRAIN):
            b = YB(f"{name}_T{i + 1}")
            fn(b)
            os_ = b.finish()
            trains.append(os_)
            cars.append({"name": f"T{i + 1}", "label": label, "offset": round(-gap * i, 3)})
        p = y.path
        train = {"hx": p.hx, "hy": p.hy, "r": p.r, "cx": p.cx, "cy": p.cy, "railTop": Y.RAIL_TOP, "cars": cars}
    sizes, total = export(name, objs + [o for t in trains for o in t])
    used = {o.name.split("_")[-1] for o in bpy.data.objects if o.type == "MESH"}
    with open(os.path.join(OUT, name + ".json"), "w") as f:
        json.dump({"colors": {c: list(K.COLORS[c]) for c in sorted(used)}, "materials": {c: K.MATERIAL[c] for c in sorted(used) if c in K.MATERIAL},
                   "transparency": {c: K.TRANSPARENCY[c] for c in sorted(used) if c in K.TRANSPARENCY},
                   "meshes": sizes, "tris": total, "solids": y.solids, "lights": y.lights, "train": train}, f, ensure_ascii=False, indent=1)
    def run_train(s0):  # 미리보기: 칸을 선로 위에 놓는다
        for t, c in zip(trains, train["cars"]):
            s = s0 + c["offset"]
            (x0, y0), (x1, y1) = y.path.at(s + 1.1), y.path.at(s - 1.1)
            m = T((x0 + x1) / 2, (y0 + y1) / 2, Y.RAIL_TOP) @ rot_z(math.atan2(y0 - y1, x0 - x1) + PI / 2)
            for o in t:
                o.matrix_world = m
    if train:
        run_train(25.0)
        y.run_train = run_train
    return y, objs


# ================================================================ 미리보기
def preview(kind, yard):
    scene = bpy.context.scene
    src_file = "LeaderboardBooth.blend" if kind == "Leaderboard" else "MarketBooths2.blend"  # 리더보드 부스는 make_leaderboard_booth.py가 만든다
    with bpy.data.libraries.load(os.path.join(K.ROOT, "assets/models/map", src_file)) as (src, dst):
        dst.objects = [n for n in src.objects if n.startswith("Booth2" + kind)]
    for o in dst.objects:
        scene.collection.objects.link(o)
    w = bpy.data.worlds.new("w")
    scene.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.13, 0.17, 0.36, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.9
    me = bpy.data.meshes.new("ground")
    bm = bmesh.new()
    bmesh.ops.create_circle(bm, cap_ends=True, segments=64, radius=70)
    bm.to_mesh(me)
    g = bpy.data.objects.new("ground", me)
    gm = bpy.data.materials.new("groundsnow")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.72, 0.78, 0.92, 1)
    g.data.materials.append(gm)
    scene.collection.objects.link(g)
    for rot, e, c in (((50, 0, -30), 1.6, (0.85, 0.88, 1)), ((55, 0, 150), 0.9, (1, 0.85, 0.75))):
        l = bpy.data.lights.new("sun", "SUN")
        l.energy, l.color, l.angle = e, c, 0.3
        o = bpy.data.objects.new("sun", l)
        o.rotation_euler = [math.radians(v) for v in rot]
        scene.collection.objects.link(o)
    info = json.load(open(os.path.join(OUT, f"Yard2{kind}.json")))
    lamps = [(x, y, z, 130 * p, [v / 255 for v in c]) for x, y, z, _, p, c in info["lights"]]
    lamps += [(x, yy, 9.5, 320, (1, 0.78, 0.5)) for x in (-7, 7) for yy in (-6, 6)]
    for x, yy, z, e, c in lamps:
        l = bpy.data.lights.new("p", "POINT")
        l.energy, l.color, l.shadow_soft_size = e, c, 0.8
        o = bpy.data.objects.new("p", l)
        o.location = (x, yy, z + 0.6)
        scene.collection.objects.link(o)
    for m in bpy.data.materials:
        n = m.node_tree and m.node_tree.nodes.get("Principled BSDF")
        if n and m.name.split(".")[0] in ("GlobeGlass", "Crystal", "CrystalPurple", "Glass", "GlassWarm"):
            glass = m.name.startswith(("Globe", "Glass"))
            n.inputs["Transmission Weight"].default_value = 0.0
            n.inputs["Alpha"].default_value = 0.22 if glass else 0.88
            n.inputs["Roughness"].default_value = 0.08
            if not glass:
                n.inputs["Emission Color"].default_value = n.inputs["Base Color"].default_value
                n.inputs["Emission Strength"].default_value = 0.6
    scene.view_settings.view_transform = "Standard"
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = int(os.environ.get("YARD_SAMPLES", "24"))
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 4
    cd = bpy.data.cameras.new("cam")
    cam = bpy.data.objects.new("cam", cd)
    scene.collection.objects.link(cam)
    scene.camera = cam
    views = {"front": ((0, -56, 19), (0, 0, 5), 36), "corner": ((-36, -40, 20), (-2, -2, 4), 32), "back": ((24, 50, 20), (0, 1, 4.5), 34),
             "close": ((11, -31, 6.5), (8, -10, 3.6), 30), "top": ((0, -1, 78), (0, 0, 0), 48)}
    want = os.environ.get("YARD_VIEWS", "front,corner").split(",")
    scale = float(os.environ.get("YARD_SCALE", "1"))
    os.makedirs(RENDER, exist_ok=True)
    for v in want:
        loc, look, lens = views[v]
        cd.lens = lens
        cam.location = loc
        cam.rotation_euler = (Vector(look) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        scene.render.resolution_x, scene.render.resolution_y = int(1280 * scale), int(760 * scale)
        scene.render.filepath = os.path.join(RENDER, f"Yard2{kind}_{v}.png")
        bpy.ops.render.render(write_still=True)
    n = int(os.environ.get("YARD_TRAIN_FRAMES", "0"))  # 기차가 한 바퀴 도는 그림들
    if n and yard.path:
        a, b = (int(v) for v in os.environ.get("YARD_TRAIN_RANGE", f"0,{n}").split(","))
        cd.lens = 34
        cam.location = loc = (-26, -45, 27)
        cam.rotation_euler = (Vector((0, 0, 3)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        scene.render.resolution_x, scene.render.resolution_y = 640, 400
        for i in range(a, b):
            yard.run_train(25.0 + yard.path.length * i / n)
            scene.render.filepath = os.path.join(RENDER, f"train_{i:03d}.png")
            bpy.ops.render.render(write_still=True)


for kind in ONLY:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    K._mats.clear()
    K._font = None
    y, _ = build(kind)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, f"Yard2{kind}.blend"), compress=True)
    if RENDER:
        preview(kind, y)
