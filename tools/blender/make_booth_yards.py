"""광장 마켓 부스 다섯 개의 둘레 눈밭을 꽉 채우는 장식을 만든다 (룰렛: 사탕, 트리효과: 오너먼트, 업그레이드: 장난감+기차, 물약: 마법, 리더보드: 시상식).

실행 (PyPI의 bpy 모듈. 부스마다 따로 돌리면 빠르다):
  python tools/blender/make_booth_yards.py -- <저장할 폴더> [--only Roulette,Potion] [--render <미리보기 폴더>]
출력: <폴더>/Yard2<종류>.fbx, Yard2<종류>.blend, Yard2<종류>.json (색·재질·메시 치수·충돌 상자·불빛·기차 길)

- 시안: "사탕 부스" · "네 부스" 컨셉 그림 (2026-12-22).
- 좌표는 부스와 같다: 부스 바닥 가운데가 원점, 광장 쪽이 -Y, 위가 +Z, 단위 스터드. 메시 이름 Yard2<종류>[_P번호]_<색>.
- 기차 칸은 Yard2Upgrade_T<번호>_<색>: 칸마다 자기 바닥 가운데가 원점(앞 -Y)이고, 게임에서 src/client/BoothTrain.luau가 선로를 따라 움직인다.
- 눈밭 모양(Zone): 별 기둥을 둘러싼 원 보도와 바깥 원 보도 사이에서 길 세 개를 뺀 부채꼴. 옆 부스와는 두 부스 가운데 각도에서 나눈다.
  부스 자리(각도·거리)는 tools/deploy/place_market_booths2.luau의 BOOTHS, 길은 실제 맵에서 잰 값이다. 바꾸면 같이 고친다.
- 배치 코드의 좌표는 "부스 둘레 가까이 모은" 옛 좌표이고, Yard.spread가 눈밭 크기에 맞춰 바깥으로 벌린다 (raw=True면 그대로).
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


# 눈밭: 별 기둥 기준 (도, 거리). 옆 경계는 길("road")이거나 옆 부스와 나누는 선("booth")
R_IN, R_OUT = 33.4, 82.8  # 안쪽 원 보도(31)·바깥 원 보도(86)에서 조금 띄운 반지름
ROADS = (2.7, 122.6, 243.8)
BOOTHS = {"Roulette": (62, 58, "road", 2.7, "road", 122.6), "Leaderboard": (153, 60, "road", 122.6, "booth", 176.5), "TreeFx": (200, 59, "booth", 176.5, "road", 243.8),
          "Potion": (-80, 60, "road", -116.2, "booth", -58), "Upgrade": (-36, 60, "booth", -58, "road", 2.7)}
SIDE = {"road": 9.3, "booth": 1.9}  # 옆 경계선에서 띄우는 거리 (길 반쪽 폭 7 + 여유, 부스 사이는 좁은 샛길)


class Zone:
    """부스 하나가 쓰는 눈밭. 좌표는 부스 기준(광장 쪽 -y, 각도가 커지는 쪽 +x)."""

    def __init__(self, kind):
        a, self.dist, k0, a0, k1, a1 = BOOTHS[kind]
        self.sides = ((math.radians(a0 - a), SIDE[k0], 1), (math.radians(a1 - a), SIDE[k1], -1))
        self.kinds = (k0, k1)

    def sd(self, x, y):
        """경계까지 거리 (안이 +)."""
        px, py = self.dist + y, x  # 별 기둥 기준: 부스 쪽이 px
        r = math.hypot(px, py)
        d = min(r - R_IN, R_OUT - r)
        for a, off, sgn in self.sides:
            d = min(d, sgn * (py * math.cos(a) - px * math.sin(a)) - off)
        return d

    def outline(self, inset=0.0, step=0.5):
        """경계 점: (앞 호, 옆1(각도 큰 쪽), 뒤 호, 옆0) 을 차례로 잇는다. 앞 호는 각도가 커지는 쪽으로."""
        r0, r1 = R_IN + inset, R_OUT - inset
        (a0, o0, _), (a1, o1, _) = self.sides
        o0, o1 = o0 + inset, o1 + inset
        lo, hi = lambda r: a0 + math.asin(o0 / r), lambda r: a1 - math.asin(o1 / r)
        def arc(r, p, q):
            n = max(2, int(abs(q - p) * r / step))
            return [(r, p + (q - p) * i / n) for i in range(n + 1)]
        def side(f, p, q):
            n = max(2, int(abs(q - p) / step))
            return [(p + (q - p) * i / n, f(p + (q - p) * i / n)) for i in range(n + 1)]
        parts = [arc(r0, lo(r0), hi(r0)), side(hi, r0, r1), arc(r1, hi(r1), lo(r1)), side(lo, r1, r0)]
        return [[(r * math.sin(t), r * math.cos(t) - self.dist) for r, t in part] for part in parts]

    def reach(self, x, y, dx, dy, pad=1.2, far=60):
        """(x, y)에서 (dx, dy) 쪽으로 경계까지 거리."""
        t = 0.0
        while t < far and self.sd(x + dx * t, y + dy * t) > pad:
            t += 0.25
        return t


class Yard:
    def __init__(self, kind, left, right, front, back, booth, seed):
        """left·right·front·back: 배치 좌표를 적을 때 쓴 눈밭 크기. booth: (반쪽 폭, 앞, 뒤) 부스와 통로가 쓰는 자리."""
        self.kind, self.ext, self.booth = kind, (left, right, front, back), booth
        self.zone = Zone(kind)
        self.b = YB("Yard2" + kind)
        self.rnd = random.Random(seed)
        self.spots = []  # (x, y, r, 이름)
        self.solids, self.lights = [], []
        self.path = None
        self.poles = {}

    def edge(self, a, k=1.0):
        """배치 좌표의 눈밭 가장자리 점 (a: 각도, 네모에 가까운 타원)."""
        l, r, f, bk = self.ext
        c, s = math.cos(a), math.sin(a)
        n = 2 / 2.7
        x = math.copysign(abs(c) ** n, c) * (r if c > 0 else l) * k
        y = math.copysign(abs(s) ** n, s) * (bk if s > 0 else f) * k
        return x, y

    def spread(self, x, y, r=1.0):
        """배치 좌표를 진짜 눈밭 크기로 벌린다. 부스에서 1.4 떼고, 남는 만큼 늘린다."""
        w, f, bk = self.booth
        l, rt, fr, ba = self.ext
        sx, sy = math.copysign(1, x), math.copysign(1, y)
        b, e = (f, fr) if y < 0 else (bk, ba)
        ax, ay = abs(x), abs(y)
        nx, ny = ax, ay
        if ay > b:
            lim = b + self.zone.reach(min(ax, w) * sx, b * sy, 0, sy)
            ny = b + 1.4 + (ay - b) * min(1.5, max(0.8, (lim - 1.4 - b) / (e - b)))
        x0 = LANE if ay > b else w
        if ax > x0:
            out = l if x < 0 else rt
            lim = x0 + self.zone.reach(x0 * sx, ny * sy, sx, 0)
            nx = x0 + (0.0 if ay > b else 1.2) + (ax - x0) * min(1.75, max(0.85, (lim - x0 - 1.2) / (out - x0)))
        nx, ny = nx * sx, ny * sy
        for _ in range(60):  # 경계 밖이면 부스 쪽으로 당긴다
            if ax < LANE or self.zone.sd(nx, ny) > r + 0.4:
                break
            nx -= 0.2 * sx * (abs(nx) > LANE + r)
            ny -= 0.1 * sy * (abs(ny) > b + r)
        return nx, ny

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

    def free_near(self, x, y, r, far=9.0):
        """겹치지 않는 가장 가까운 자리."""
        d = 0.4
        while d < far:
            for i in range(20):
                a = 2 * PI * i / 20
                px, py = x + math.cos(a) * d, y + math.sin(a) * d
                if self.zone.sd(px, py) > r + 0.4 and not self.blocked(px, py, r):
                    return px, py
            d += 0.4
        return None

    def put(self, name, x, y, rot=0.0, s=1.0, solid=True, tol=False, raw=False, **kw):
        fn, r, box = ITEMS[name]
        r *= s
        if not raw:
            x, y = self.spread(x, y, r)
        hit = self.blocked(x, y, r * 0.9) if r else None
        if hit and not raw:
            at = self.free_near(x, y, r)
            if not at:
                print(f"[뺌] {self.kind} {name} ({x:.1f}, {y:.1f}) <-> {hit}: 가까이에 빈자리가 없다")
                return x, y
            x, y = at
        elif hit and not tol:
            print(f"[겹침] {self.kind} {name} ({x:.1f}, {y:.1f}) <-> {hit}")
        self.b.m = T(x, y, 0) @ rot_z(math.radians(rot)) @ S(s)
        fn(self.b, **kw)
        self.b.m = Matrix.Identity(4)
        if r:
            self.spots.append((x, y, r, name))
        if box and solid:
            h = kw.get("h", box[2])
            self.solids.append([round(v, 3) for v in (x, y, rot, box[0] * s, box[1] * s, h * s)])
        return x, y

    def light(self, x, y, z, rng=12, power=0.9, color=(255, 204, 128), raw=False):
        if not raw:
            x, y = self.spread(x, y)
        self.lights.append([round(x, 3), round(y, 3), z, rng, power, list(color)])

    def lamp(self, x, y, h=4.4):
        x, y = self.put("lamp", x, y, h=h)
        self.light(x, y, h - 0.9, 14, 1.0, raw=True)

    def fence(self, pts, colors=Y.WARM, gap=3.3):
        L = [0]
        for p, q in zip(pts, pts[1:]):
            L.append(L[-1] + math.dist(p, q))
        n = max(1, round(L[-1] / gap))
        out = [pts[min(range(len(L)), key=lambda q: abs(L[q] - L[-1] * i / n))] for i in range(n + 1)]
        Y.fence(self.b, out, colors, seed=int(abs(pts[0][0]) * 7) % 97)
        for i, (x, y) in enumerate(out):
            self.spots.append((x, y, 0.75, "울타리"))
            if i:
                px, py = out[i - 1]
                self.spots.append(((x + px) / 2, (y + py) / 2, 0.8, "울타리"))
                self.solids.append([round(v, 3) for v in ((x + px) / 2, (y + py) / 2, math.degrees(math.atan2(y - py, x - px)), math.dist((x, y), (px, py)), 0.6, 2.3)])

    def fences(self, colors=Y.WARM, gate=6.6, front=15, back=14, side=14):
        """보도를 따라 두르는 울타리: 앞뒤 가운데 문 양쪽, 길 쪽 옆 가운데. 나머지는 비워서 드나들 수 있다."""
        fr, s1, bk, s0 = self.zone.outline(0.9)
        for arc, ln in ((fr, front), (bk, back)):
            for sg in (-1, 1):
                self.fence([p for p in arc if gate < sg * p[0] < gate + ln], colors)
        for part, kind in ((s0, self.zone.kinds[0]), (s1, self.zone.kinds[1])):
            if kind == "road":
                c, h = int(len(part) * (0.76 if self.path else 0.5)), int(side / 2 / 0.5)  # 선로가 가까운 가운데는 피한다
                self.fence(part[c - h:c + h + 1], colors)

    def rim(self, gate=5.4):
        """경계를 두르는 둥근 눈 덩이. 앞뒤 가운데 문은 비운다."""
        parts = self.zone.outline(0.2)
        i = 0
        for k, part in enumerate(parts):
            d = 0.0
            nxt = 0.0
            for p, q in zip(part, part[1:]):
                d += math.dist(p, q)
                if d < nxt:
                    continue
                r = self.rnd.uniform(1.4, 2.5) * (0.75 if self.zone.kinds[(None, 1, None, 0)[k] or 0] == "booth" and k in (1, 3) else 1)
                nxt = d + r * 1.5
                if k in (0, 2) and abs(p[0]) < gate + r * 0.8:
                    continue
                if self.path and min(math.dist(p, c) for c in self.pathpts) < r * 0.9 + 1.5:
                    continue  # 선로를 덮지 않는다
                a = math.atan2(q[1] - p[1], q[0] - p[0])
                self.b.m = T(p[0], p[1], 0) @ rot_z(a)
                self.b.dome("Snow" if i % 4 else "Snow2", (0, 0, -0.04), r * 1.2, r * 0.85, r * self.rnd.uniform(0.36, 0.52), seed=i + 500, seg=10, rings=3)
                self.b.m = Matrix.Identity(4)
                i += 1

    def corners(self, eaves, colors=Y.WARM, h=10.3):
        """네 모서리 기둥에서 부스 처마로 전구 줄을 건다.
        eaves: 전구 줄을 묶는 처마 자리 (x, y, z) 목록 (오른쪽 뒤 기준. 다른 모서리는 뒤집어 쓴다)."""
        for a in (52, 128, 232, 308):
            x, y = self.spread(*self.edge(math.radians(a), 0.955), 0.8)
            sx, sy = math.copysign(1, x), math.copysign(1, y)
            ex, ey = eaves[0][0] * sx, eaves[0][1] * sy
            d = math.dist((x, y), (ex, ey))
            if d > 15:  # 줄이 너무 길면 처지므로 당긴다
                x, y = ex + (x - ex) * 15 / d, ey + (y - ey) * 15 / d
            self.poles[a] = (x, y)
            self.put("pole", x, y, h=h, tol=True, raw=True)
            for i, (ex, ey, ez) in enumerate(eaves):
                Y.wire(self.b, (x, y, h - 0.2), (ex * sx, ey * sy, ez), 0.9, 1.2, colors, 0.22, a + i)

    def fill(self, pool, n, gap=0.7, smin=0.8, smax=1.1, aisle=0.8, face=False):
        """남은 빈자리를 고르게 채운다: 후보 자리들 가운데 이미 놓은 것에서 가장 먼 곳부터 놓는다."""
        done = 0
        w, f, bk = self.booth
        xs = [p[0] for part in self.zone.outline() for p in part]
        ys = [p[1] for part in self.zone.outline() for p in part]
        near = lambda x, y: min((math.hypot(x - a, y - b) - r for a, b, r, _ in self.spots), default=99)
        for i in range(n):
            name, kw = pool[i % len(pool)]
            kw = {q: (v(self.rnd) if callable(v) else v) for q, v in kw.items()}
            s = self.rnd.uniform(smin, smax) * kw.pop("s", 1.0)
            rad = ITEMS[name][1] * s
            best = None
            for _ in range(240):
                x, y = self.rnd.uniform(min(xs), max(xs)), self.rnd.uniform(min(ys), max(ys))
                sd = self.zone.sd(x, y)
                if sd < rad + 1.3 or (abs(x) < w + rad + aisle and -f - rad - aisle < y < bk + rad + aisle) or self.blocked(x, y, rad + gap):
                    continue
                score = min(near(x, y) - rad, sd - rad + 1.5, 9) + self.rnd.uniform(0, 0.8)
                if not best or score > best[0]:
                    best = (score, x, y)
            if not best:
                continue
            _, x, y = best
            # face: 큰 것은 부스에서 바깥(보도)을 보고, 작은 것은 앞이나 뒤를 본다
            rot = math.degrees(math.atan2(y, x)) + 90 if face else (0 if y < 0 else 180)
            self.put(name, x, y, rot=rot + self.rnd.uniform(-20, 20) * (1 if face else 1.7), s=s, raw=True, **kw)
            done += 1
        print(f"[채움] {self.kind}: {'큰' if face else '작은'} 장식 {done}/{n}개")


SEED = lambda r: r.randrange(1000)
STYLE = lambda r: r.randrange(8)


# ================================================================ 룰렛: 사탕 나라
def yard_roulette():
    y = Yard("Roulette", 25, 25, 21, 20, (19.2, 10.6, 10.6), 11)
    for px, py, r in ((0.2, -13.0, 1.9), (-0.7, -16.8, 1.75), (0.6, -20.3, 1.6), (0, 12.9, 1.9), (0.8, 16.5, 1.75), (-0.5, 19.8, 1.6)):
        y.put("peppermint", px, py, r=r)
    y.fences()
    y.corners([(15.8, 8.2, 12.5), (16.0, 1.5, 12.5)])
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
    y.put("lollipops", -14.6, -14.4, 10, s=1.05)
    y.put("gifts", 10.7, -12.7, -8, seed=1, big=0.85, tol=True)
    y.lamp(-5.9, -18.4)
    y.lamp(5.9, -18.4)
    # 뒤
    y.put("ginger_house", 9.8, 14.2, 192, s=0.98)
    y.put("ginger_man", -7.3, 13.2, 180, h=5.2)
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
    PAIR = lambda r: (r.choice(("CandyRed", "CandyPink", "CandyMint", "CandyPurple", "CandyBlue")), "CandyWhite")
    y.fill([("cane", {"h": 9.0, "r": 0.72, "bow_z": 4.6, "bow_s": 1.5}), ("lollipops", {}), ("ginger_man", {"h": 5.2}), ("gumdrops", {"seed": SEED}), ("candy_jar", {"s": 1.7}),
            ("lollipop", {"h": 7.4, "r": 1.7, "colors": PAIR}), ("gifts", {"seed": SEED}), ("cane", {"h": 7.4, "r": 0.58, "c0": "CandyPink"}), ("wrapped", {"s": 1.6}),
            ("lamp", {}), ("snowman", {"scarf": "CandyPink"}), ("lollipops", {}), ("sled", {}), ("cane", {"h": 8.0, "r": 0.62, "c0": "Green"})], 30, gap=1.6, smin=0.95, smax=1.1, aisle=2.6, face=True)
    cs = ("CandyRed", "CandyMint", "CandyPink", "CandyYellow", "CandyPurple", "CandyBlue")
    y.fill([("gumdrops", {"seed": SEED}), ("wrapped", {"c0": lambda r: r.choice(cs), "tilt": lambda r: r.uniform(-0.25, 0.25)}),
            ("gift", {"style": STYLE}), ("striped_post", {"c0": lambda r: r.choice(("CandyRed", "CandyMint", "CandyPink"))}),
            ("lollipop", {"h": lambda r: r.uniform(3.4, 4.8), "r": 0.95, "colors": lambda r: (r.choice(cs), "CandyWhite")}),
            ("candy_jar", {"fill": lambda r: tuple(r.sample(cs, 3))}), ("poinsettia", {"seed": SEED})], 62)
    y.fill([("clump", {"seed": SEED, "r": 0.9}), ("gumdrops", {"seed": SEED})], 26, gap=0.3, smin=0.55, smax=0.9)
    y.rim()
    return y


# ================================================================ 트리효과: 오너먼트 정원
def yard_treefx():
    y = Yard("TreeFx", 24, 25, 19.5, 19.5, (16.2, 9.4, 9.4), 22)
    y.spots += [(-23.5, 15.0, 3.6, "큰 트리(Decor)")] + [(sx * 5.4, sy * 11.8, 1.3, "오너먼트 아치(Decor)") for sx in (-1, 1) for sy in (-1, 1)]  # booth_decor.luau가 놓은 것
    for px, py in ((0.2, -14.8), (-0.6, -18.6), (0, 14.8), (0.6, 18.6)):
        y.put("flake_disc", px, py, r=1.75)
    C = Y.MULTI
    y.fences(C)
    y.corners([(11.0, 6.0, 12.2), (15.0, 3.0, 12.2)], C)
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
    BIG = ("CandyRed", "Teal", "RibbonGold", "Plum", "Green", "CandyBlue")
    y.fill([("ornament", {"r": 2.2, "color": lambda r: r.choice(BIG)}), ("snowman", {"scarf": lambda r: r.choice(("CandyRed", "Green", "Teal"))}), ("reindeer", {}), ("gifts", {"seed": SEED}),
            ("ornament", {"r": 1.6, "color": lambda r: r.choice(BIG), "deco": "band"}), ("lamp", {}), ("ornament_pile", {"seed": SEED}), ("sled", {})], 20, gap=1.5, smin=0.9, smax=1.05, aisle=2.6, face=True)
    cs = ("CandyRed", "RibbonGold", "Teal", "Green", "CandyPink", "Plum", "CandyBlue")
    ITEMS["bauble"] = (lambda b, r=0.8, color="CandyRed", stripe=False: Y.ornament_lite(b, r, color, stripe), 0.9, None)
    y.fill([("bauble", {"r": lambda r: r.uniform(0.55, 0.95), "color": lambda r: r.choice(cs), "stripe": lambda r: r.random() < 0.5}),
            ("poinsettia", {"seed": SEED}), ("gift", {"style": STYLE}), ("striped_post", {"c0": lambda r: r.choice(("Green", "CandyRed"))}),
            ("ornament_pile", {"seed": SEED})], 44)
    y.fill([("clump", {"seed": SEED, "r": 0.9}), ("bauble", {"r": 0.6, "color": lambda r: r.choice(cs)})], 26, gap=0.3, smin=0.55, smax=0.9)
    y.rim()
    return y


# ================================================================ 업그레이드: 장난감 공방 + 기차
def yard_upgrade():
    y = Yard("Upgrade", 23, 25, 20.5, 20, (17.6, 8.0, 8.0), 33)
    y.path = Y.RoundRect(22.2, 12.0, 6.0, 3.1, 0.7)  # 옆 부스(-x) 쪽이 좁아 오른쪽으로 치우친다
    y.pathpts = [y.path.at(i * y.path.length / 160) for i in range(160)]
    Y.track(y.b, y.path)
    for px, py in ((0.2, -15.3), (-0.6, -19.2), (0, 15.0), (0.6, 18.8)):
        y.put("wood_disc", px, py, r=1.75)
    y.fences()
    y.corners([(14.8, 5.6, 12.5), (15.0, 1.0, 12.5)])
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
        y.put("gift", x, yy, 12 * st, s=0.8, style=st, tol=True, raw=True)
    y.put("drum", 13.2, -8.7, s=0.72, tol=True, raw=True)
    y.put("ball", -13.2, -8.7, s=0.9, tol=True, raw=True)
    y.put("drum", -13.0, 8.9, s=0.72, tol=True, raw=True)
    y.put("ball", 13.0, 8.9, s=0.9, tol=True, raw=True)
    y.fill([("nutcracker", {"h": 6.6, "coat": lambda r: r.choice(("CandyRed", "Navy", "Green"))}), ("rocking_horse", {}), ("blocks", {"seed": SEED}), ("bear", {"s": 1.25}), ("sack", {}),
            ("stack", {"seed": SEED}), ("gears", {"seed": SEED}), ("drum", {"s": 1.3}), ("lamp", {}), ("gifts", {"seed": SEED}), ("sled", {})], 16, gap=1.5, smin=0.9, smax=1.0, aisle=2.0, face=True)
    y.fill([("gift", {"style": STYLE}), ("ball", {}), ("drum", {}), ("poinsettia", {"seed": SEED}), ("striped_post", {"c0": lambda r: r.choice(("CandyRed", "Green"))}),
            ("bear", {"scarf": lambda r: r.choice(("CandyRed", "Green", "Navy"))}), ("barrel", {})], 40, smin=0.65, smax=0.95)
    y.fill([("clump", {"seed": SEED, "r": 0.8})], 20, gap=0.3, smin=0.5, smax=0.85)
    y.rim()
    return y


# ================================================================ 물약: 마법 정원
def yard_potion():
    y = Yard("Potion", 24, 23, 19.5, 19.5, (17.6, 8.6, 8.6), 44)
    for px, py in ((0.2, -11.6), (-0.7, -15.2), (0.5, -18.8), (0, 11.6), (0.7, 15.2), (-0.5, 18.8)):
        y.put("stone_star", px, py, r=1.75)
    C = ("GlowWarm", "PotionPurple", "PotionPink", "PotionBlue")
    y.fences(C)
    y.corners([(14.8, 5.6, 12.5), (15.0, 1.0, 12.5)], C)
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
    y.fill([("crystals", {"seed": SEED}), ("globe", {"r": 2.0}), ("mushrooms", {"seed": SEED, "s": 1.3}), ("cauldron", {"liquid": lambda r: r.choice(("PotionPink", "PotionBlue", "PotionGreen"))}),
            ("potions", {"seed": SEED}), ("moon_post", {"h": 8.6}), ("crystals", {"seed": SEED, "main": "CrystalPurple", "accent": "Crystal"}), ("barrel", {}), ("books", {"seed": SEED})], 14, gap=1.5, smin=0.9, smax=1.05, aisle=2.6, face=True)
    cs = ("PotionPurple", "PotionPink", "PotionBlue", "PotionGreen", "PotionYellow")
    y.fill([("mushrooms", {"seed": SEED}), ("big_potion", {"liquid": lambda r: r.choice(cs), "shape": lambda r: r.randrange(2)}), ("gift", {"style": lambda r: r.choice((0, 7, 5, 2))}),
            ("books", {"seed": SEED}), ("striped_post", {"c0": "PurpleCloth"}), ("potions", {"seed": SEED})], 30, smin=0.6, smax=0.95)
    ITEMS["mini_crystal"] = (lambda b, seed=0: Y.crystals(b, 0.32, seed), 0.9, None)
    y.fill([("clump", {"seed": SEED, "r": 0.9}), ("mini_crystal", {"seed": SEED}), ("mushrooms", {"seed": SEED})], 26, gap=0.3, smin=0.45, smax=0.85)
    y.rim()
    return y


# ================================================================ 리더보드: 시상식 축제
def yard_leaderboard():
    # 왼쪽 앞에 길, 오른쪽에 트리효과 부스 눈밭이 있어 다른 부스보다 좁다. 부스 모델 자리는 눈 더미까지 ±19.4 x ±13.3
    y = Yard("Leaderboard", 21.5, 21.5, 19.5, 20, (19.0, 12.6, 12.6), 55)
    for px, py in ((0.1, -14.6), (-0.5, -18.4), (0, 14.6), (0.5, 18.6)):
        y.put("medal_disc", px, py, r=1.8)
    y.fences()
    y.corners([(15.6, 5.0, 12.2), (15.8, 1.2, 12.2)])
    for f in (1, -1):  # 앞(1)과 뒤(-1)는 180도 돌린 같은 배치, 색과 순서만 다르다
        t = 0 if f > 0 else 180
        P = lambda name, x, yy, rot=0, **kw: y.put(name, f * x, f * yy, rot + t, **kw)
        P("medal", -10.9, -15.6, 10, tol=True)
        P("crown_stand", 10.8, -15.6, 0, s=1.05, tol=True)
        P("bleachers", -14.6, -13.4, 48, s=0.86, seed=0 if f > 0 else 2, tol=True)
        P("bleachers", 14.6, -13.4, -48, s=0.86, seed=1 if f > 0 else 3, tol=True)
        P("banner_pole", -11.3, -12.4, 0, h=9.6, color="CandyRed", tol=True)
        P("banner_pole", 11.3, -12.4, 0, h=9.6, color="Green", mark="tree", tol=True)
        P("balloons", -18.3, -8.6, 0, seed=1 + f, tol=True)
        P("balloons", 18.3, -8.6, 0, seed=4 + f, tol=True)
        y.light(f * -11, f * -14.5, 6.5, 14, 1.0)
        y.light(f * 11, f * -14.5, 6.5, 14, 1.0)
        for sx in (-1, 1):  # 기둥에서 깃대로 세모 깃발 줄
            x, yy = y.poles[(308 if sx * f > 0 else 232) if f > 0 else (52 if sx * f > 0 else 128)]
            Y.bunting(y.b, (x, yy, 8.4), (*y.spread(f * sx * 11.3, f * -12.4), 8.0), 0.8)
    for sx in (-1, 1):  # 옆: 큰 우승컵
        y.put("trophy", sx * 18.5, 0, sx * 90, h=8.2, tol=True)
        y.put("star_post", sx * 20.2, -3.5, tol=True)
        y.put("star_post", sx * 20.2, 3.5, tol=True, c0="Green")
        y.light(sx * 20.6, 0, 5, 13, 1.0)
    y.fill([("medal", {"n": "2", "color": "TrSilver", "dark": "FanGrey"}), ("balloons", {"seed": SEED}), ("crown_stand", {}), ("medal", {"n": "3", "color": "TrBronze", "dark": "GingerDark"}),
            ("gifts", {"seed": SEED}), ("bleachers", {"seed": SEED})], 9, gap=1.3, smin=0.85, smax=1.0, aisle=1.5, face=True)
    y.fill([("rosette", {"n": SEED}), ("gift", {"style": STYLE}), ("fan", {"kind": lambda r: r.choice(Y.FANS), "scarf": lambda r: r.choice(Y.PARTY[:3]), "flag": lambda r: r.choice(Y.PARTY)}),
            ("star_post", {"h": 3.0, "c0": lambda r: r.choice(("CandyRed", "Green"))}), ("drum", {}), ("poinsettia", {"seed": SEED})], 26, smin=0.75, smax=1.0)
    y.fill([("clump", {"seed": SEED, "r": 0.8})], 16, gap=0.3, smin=0.5, smax=0.85)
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
        json.dump({"zone": [[round(v, 2) for v in p] for part in y.zone.outline(0, 3) for p in part], "colors": {c: list(K.COLORS[c]) for c in sorted(used)}, "materials": {c: K.MATERIAL[c] for c in sorted(used) if c in K.MATERIAL},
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
             "side": ((58, -30, 24), (14, -2, 2), 32), "wide": ((-58, -34, 26), (-12, 0, 2), 32),
             "close": ((11, -31, 6.5), (8, -10, 3.6), 30), "top": ((0, -5, 128), (0, -4, 0), 32)}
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
