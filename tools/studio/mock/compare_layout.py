"""layout_test.luau가 찍은 배치(RUN1 줄)를 tools/blender/market_layout.py 계산과 비교한다."""
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, os.path.join(REPO, "tools", "blender"))
import market_layout as L  # noqa: E402

kit = json.load(open(os.path.join(REPO, "assets", "models", "map", "ChristmasMarketKit.json")))
KIT = {n: {"width": e["footprint"][1] - e["footprint"][0], "front": -e["footprint"][2]} for g in kit.values() for n, e in g.items()}
# layout_test.luau의 가짜 벽: 트리 자리 반지름 + 45 안쪽 면, 두께 4, 64조각 → 바깥 모서리
radius = (11 * 54 + 100) / (2 * math.pi)
r = radius + 45 + 2
wall = math.hypot(r + 2, (2 * r * math.tan(math.pi / 64) + 0.5) / 2)
out, _ = L.layout(KIT, wall, 0.0)
py = sorted((row, n, a % (2 * math.pi), rr, s) for n, a, rr, s, row in out)
rows = {"Row0_SnowBanks": 0, "Row1_Buildings": 1, "Row2_Silhouette": 2, "Row3_Forest": 3}
lu, facing = [], 0
for line in open(sys.argv[1]):
    if not line.startswith("RUN1"):
        continue
    _, f, n, a, rr, s, y, fx, fz = line.split()
    if f not in rows:
        continue
    a = float(a)
    lu.append((rows[f], n, a % (2 * math.pi), float(rr), float(s)))
    facing += (float(fx) * math.sin(a) - float(fz) * math.cos(a)) < -0.999  # 앞이 가운데를 본다
lu.sort()
bad = [(p, q) for p, q in zip(py, lu) if p[1] != q[1] or abs(p[3] - q[3]) > 0.05 or abs(p[4] - q[4]) > 0.002
       or min(abs(p[2] - q[2]), 2 * math.pi - abs(p[2] - q[2])) > 0.002]
print(f"python {len(py)} / lua {len(lu)} 배치, 다른 것 {len(bad)}, 광장을 보는 것 {facing}/{len(lu)}")
sys.exit(1 if bad or len(py) != len(lu) or facing != len(lu) else 0)
