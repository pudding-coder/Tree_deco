"""외곽 마을 배치 계산 (tools/studio/christmas_market_layout.lua 와 같은 계산).

Blender 미리보기(render_market_preview.py)가 Studio 결과를 흉내 내려고 쓴다.
좌표는 Roblox 기준 (x, z 평면). 각도 a의 방향 = (sin a, -cos a) (Studio 스크립트들과 같다: 0 = 가운데에서 -Z 쪽)
난수는 두 언어에서 같은 수열이 나오도록 Park-Miller(16807)를 쓴다.
"""
import math

# Studio 스크립트와 같은 기본값 (바꾸면 둘 다 바꾼다)
SEED = 2025
ROW1_GAP = 12  # 투명벽 안쪽 면에서 1열 건물 앞면까지
ROW2_GAP = 40  # 1열 앞면에서 2열 앞면까지
ROW3_GAP = 40  # 2열 앞면에서 소나무 숲까지
WINDMILL_ANGLES = (150, 235)  # 포토존 방향에서 시계방향 각도(도)
ROW1_SCALE = (1.3, 1.5)  # 1열 건물 크기 배율
ROW2_SCALE = (1.6, 2.0)  # 2열
ROW3_SCALE = (1.8, 2.8)  # 소나무 숲
ROW1_POOL = ["House_TimberA", "House_TimberB", "House_TimberC", "House_BrickA", "House_BrickB", "Shop_A", "Shop_B",
             "Townhouse_A", "Townhouse_B", "Townhouse_C", "Townhouse_D"]
ROW2_POOL = ["House_TimberA", "House_TimberB", "House_TimberC", "House_BrickA", "House_BrickB", "Townhouse_A",
             "Townhouse_B", "Townhouse_C", "Townhouse_D"]


class Rng:
    def __init__(self, seed):
        self.s = seed % 2147483647 or 1

    def next(self):
        self.s = (self.s * 16807) % 2147483647
        return self.s / 2147483647

    def range(self, a, b):
        return a + (b - a) * self.next()

    def pick(self, lst):
        return lst[min(len(lst) - 1, int(self.next() * len(lst)))]


def layout(kit, wall_r, photo, seed=SEED):
    """kit: {이름: {"width", "front", ...}}. 돌려줌: [(이름, 각도, 원점까지 반지름, 크기 배율, 줄)]"""
    rng = Rng(seed)
    out = []
    R1 = wall_r + ROW1_GAP

    # ---- 1열: 건물 + 사이 소나무·눈 언덕·연결 오두막
    a0 = photo + math.pi
    total = 2 * math.pi * R1
    mills = sorted(((math.radians(d) + photo - a0) % (2 * math.pi)) * R1 for d in WINDMILL_ANGLES)
    s, prev = 0.0, None
    while True:
        name = None
        if mills and mills[0] <= s + 30:
            name = "Windmill_A"
            mills.pop(0)
        else:
            for _ in range(6):
                name = rng.pick(ROW1_POOL)
                if name.split("_")[0] != (prev or "").split("_")[0]:
                    break
        scale = rng.range(ROW1_SCALE[0], ROW1_SCALE[1])
        w = kit[name]["width"] * scale
        if s + w > total - 3:
            # 닫는 자리: 작은 것으로 채운다
            for filler, sc in (("Cottage_A", 1.3), ("Pine_A", 1.2), ("Pine_B", 1.0)):
                fw = kit[filler]["width"] * sc
                if s + fw <= total - 1:
                    out.append((filler, a0 + (s + fw / 2) / R1, R1 + kit[filler]["front"] * sc + (4 if "Pine" in filler else 0), sc, 1))
                    s += fw + 1
            break
        out.append((name, a0 + (s + w / 2) / R1, R1 + kit[name]["front"] * scale, scale, 1))
        prev = name
        s += w + rng.range(1.0, 4.0)
        r = rng.next()
        if r < 0.22:
            sc = rng.range(1.1, 1.5)
            fw = kit["Pine_A"]["width"] * sc * 0.75
            out.append(("Pine_A", a0 + (s + fw / 2) / R1, R1 + 5 + kit["Pine_A"]["front"] * sc, sc, 1))
            s += fw + 1
        elif r < 0.36:
            sc = rng.range(1.2, 1.35)
            fw = kit["Cottage_B"]["width"] * sc
            nm = "Cottage_A" if rng.next() < 0.5 else "Cottage_B"
            out.append((nm, a0 + (s + fw / 2) / R1, R1 + 2 + kit[nm]["front"] * sc, sc, 1))
            s += fw + 1.5
        elif r < 0.5:
            sc = rng.range(0.8, 1.2)
            fw = kit["SnowBank_A"]["width"] * sc * 0.6
            out.append(("SnowBank_A", a0 + (s + fw / 2) / R1, R1 + 3, sc, 1))
            s += fw

    # ---- 벽과 1열 사이 눈 언덕
    for k in range(18):
        a = photo + (k + rng.range(0.2, 0.8)) * 2 * math.pi / 18
        out.append(("SnowBank_A", a, wall_r + rng.range(5, ROW1_GAP - 4), rng.range(0.6, 0.9), 0))

    # ---- 2열: 더 크고 높은 건물(뒤쪽 실루엣)
    R2 = R1 + ROW2_GAP
    total = 2 * math.pi * R2
    s, prev = rng.range(0, 10), None
    start = s
    while True:
        for _ in range(6):
            name = rng.pick(ROW2_POOL)
            if name.split("_")[0] != (prev or "").split("_")[0]:
                break
        scale = rng.range(ROW2_SCALE[0], ROW2_SCALE[1])
        w = kit[name]["width"] * scale
        if s + w > total + start - 2:
            break
        out.append((name, a0 + (s + w / 2) / R2, R2 + kit[name]["front"] * scale, scale, 2))
        prev = name
        s += w + rng.range(-1.0, 3.0)
        if rng.next() < 0.3:
            sc = rng.range(1.5, 2.0)
            fw = kit["Pine_A"]["width"] * sc * 0.6
            out.append(("Pine_B", a0 + (s + fw / 2) / R2, R2 + 6 + kit["Pine_B"]["front"] * sc, sc, 2))
            s += fw

    # ---- 3열: 소나무 숲 + 큰 눈 언덕
    R3 = R2 + ROW3_GAP
    total = 2 * math.pi * R3
    s = 0.0
    while s < total - 6:
        sc = rng.range(ROW3_SCALE[0], ROW3_SCALE[1])
        nm = "Pine_A" if rng.next() < 0.6 else "Pine_B"
        out.append((nm, a0 + s / R3, R3 + rng.range(-4, 8), sc, 3))
        s += kit[nm]["width"] * sc * rng.range(0.5, 0.75)
        if rng.next() < 0.18:
            out.append(("SnowBank_A", a0 + s / R3, R3 + 22 + rng.range(0, 10), rng.range(2.0, 3.0), 3))
    return out, {"R1": R1, "R2": R2, "R3": R3, "ground": R3 + 120}
