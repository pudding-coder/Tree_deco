"""빙어 체험 존 입구 문(IceGate)을 만들어 .blend / .fbx 로 저장한다.

실행 (Blender 또는 PyPI의 bpy 모듈):
  blender -b -P tools/blender/make_ice_gate.py -- <저장할 폴더> [--render]
출력: <폴더>/IceGate.fbx, IceGate.blend, IceGate_colors.json, (--render면) IceGate_*.png

- 시안: 눈 쌓인 두 단 지붕, 나무 판자 간판에 입체 글자 "빙어 체험존"과 파란 빙어, 꼭대기 리본 화환,
  등불 넷, 매단 말린 빙어 넷, 왼쪽 빨간 장식판, 오른쪽 뜰채와 나무통. 시안의 생선 상자들은 넣지 않는다.
- 사람이 지나가는 문이라 앞뒤가 뚫려 있다. 가운데 약 10스터드가 비어 있고(길 폭 8), 매단 것은 모두 높이 7.4 위에 둔다.
- 단위는 스터드. 바닥 가운데가 원점, 정면(들어오는 사람 쪽)이 -Y, 위가 +Z. 뒷면에도 같은 간판이 있다.
- 색마다 물체 하나: IceGate_<색 이름>. 텍스처 없이 색·Roblox 재질만 쓴다(IceGate_colors.json).
- 메시 도우미(Builder·글자·화환 등)는 make_market_booths.py의 앞부분을 그대로 읽어 쓴다.
"""
import os

HERE = os.path.dirname(os.path.abspath(__file__))
_src = open(os.path.join(HERE, "make_market_booths.py"), encoding="utf-8").read()
_marker = "# ---------------------------------------------------------------- 부스 공통 뼈대"
assert _marker in _src, "make_market_booths.py의 도우미 구분 줄이 바뀌었습니다"
exec(compile(_src.split(_marker)[0], "make_market_booths.py", "exec"))

COLORS.update({
    "Wood": (142, 86, 50), "WoodMid": (124, 73, 42), "WoodLight": (172, 112, 66),
    "WoodDark": (92, 54, 31), "WoodDeep": (58, 35, 22),
    "FishBlue": (72, 132, 196), "FishDeep": (42, 86, 148), "FishBelly": (206, 228, 242),
    "DryFish": (214, 128, 62), "DryFishDark": (166, 88, 40),
    "GlowWarm": (255, 200, 104), "Black": (24, 24, 30), "Net": (176, 138, 88), "Steel": (92, 122, 132),
})
MATERIAL.update({"WoodMid": "Wood", "Net": "Fabric", "Steel": "Metal"})

PX = 8.3  # 기둥 가운데 x
PY = 2.6  # 기둥 가운데 y (앞 -, 뒤 +)
BEAM = 10.4  # 간판 아래 끝 = 지나가는 높이
EAVE = [(0.0, 16.5), (7.1, 14.9)]  # 윗지붕 (x, 윗면 z)
SIDE = [(6.1, 14.6), (11.0, 11.6)]  # 옆지붕
ROOF_HY = 4.1  # 지붕 반쪽 깊이
rnd = random.Random(7)


def prism(self, color, outline, y0, y1, matrix=None):
    """도우미의 prism과 같지만 오목한 모양(별·리본 꼬리)도 바르게 나눈다: 삼각형으로 나누기 전에 면 방향을 계산한다."""
    n = len(outline)
    bm = bmesh.new()
    front = [bm.verts.new((x, y0, z)) for x, z in outline]
    back = [bm.verts.new((x, y1, z)) for x, z in outline]
    caps = [bm.faces.new(front), bm.faces.new(list(reversed(back)))]
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((front[i], front[j], back[j], back[i]))
    bm.normal_update()
    bmesh.ops.triangulate(bm, faces=caps, ngon_method="EAR_CLIP")
    self.merge(color, bm, matrix)
    bm.free()


Builder.prism = prism


def bbox(b, color, lo, hi, m=None, bev=0.07):
    """모서리를 깎은 상자."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    size = [hi[i] - lo[i] for i in range(3)]
    for v in bm.verts:
        v.co = Vector([lo[i] + (v.co[i] + 0.5) * size[i] for i in range(3)])
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=min(bev, min(size) * 0.3), segments=1, affect="EDGES")
    b.merge(color, bm, m)
    bm.free()


def puffs(b, balls, target, voxel=0.2, color="Snow", floor=None):
    """공(가운데, 반지름 xyz)을 하나로 녹여 붙인 매끈한 눈 덩어리."""
    bm = bmesh.new()
    for c, r in balls:
        t = bmesh.new()
        bmesh.ops.create_icosphere(t, subdivisions=2, radius=1)
        t.transform(T(*c) @ S(*r))
        me = bpy.data.meshes.new("t")
        t.to_mesh(me)
        t.free()
        bm.from_mesh(me)
        bpy.data.meshes.remove(me)
    me = bpy.data.meshes.new("snow")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("snow", me)
    bpy.context.scene.collection.objects.link(ob)
    md = ob.modifiers.new("r", "REMESH")
    md.mode, md.voxel_size = "VOXEL", voxel
    md = ob.modifiers.new("s", "SMOOTH")
    md.factor, md.iterations = 0.5, 6
    def evaluated():
        out = bmesh.new()
        ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get())
        out.from_mesh(ev.to_mesh())
        ev.to_mesh_clear()
        return out
    n = evaluated()
    tris = sum(len(f.verts) - 2 for f in n.faces)
    n.free()
    md = ob.modifiers.new("d", "DECIMATE")
    md.ratio = min(1.0, target / tris)
    out = evaluated()
    if floor is not None:
        for v in out.verts:
            v.co.z = max(v.co.z, floor)
    for f in out.faces:
        f.smooth = True
    b.merge(color, out)
    out.free()
    bpy.data.objects.remove(ob)


def loft_fish(b, m, length, back, belly, fin, eye=True, fat=1.0):
    """물고기. 머리 -x, 꼬리 +x, 옆면이 ±y를 본다."""
    prof = [(-0.5, .012), (-0.47, .055), (-0.40, .100), (-0.30, .135), (-0.16, .155), (0.0, .150),
            (0.14, .118), (0.26, .078), (0.34, .046), (0.38, .036)]
    seg = 14
    for color, a0, a1 in ((back, -0.10 * math.pi, 1.10 * math.pi), (belly, 1.10 * math.pi, 1.90 * math.pi)):
        bm = bmesh.new()
        rows = []
        for x, h in prof:
            rows.append([bm.verts.new((x * length, math.cos(a0 + (a1 - a0) * i / seg) * h * length * 0.62 * fat,
                                       math.sin(a0 + (a1 - a0) * i / seg) * h * length * fat)) for i in range(seg + 1)])
        for r0, r1 in zip(rows, rows[1:]):
            for i in range(seg):
                bm.faces.new((r0[i], r0[i + 1], r1[i + 1], r1[i])).smooth = True
        for r, flip in ((rows[0], True), (rows[-1], False)):
            bm.faces.new(list(reversed(r)) if flip else r)
        # 색이 갈리는 면을 막아 닫힌 덩어리로 만든다
        for r0, r1 in zip(rows, rows[1:]):
            bm.faces.new((r0[0], r1[0], r1[-1], r0[-1]))
        b.merge(color, bm, m)
        bm.free()
    L, t = length, 0.018 * length
    b.prism(fin, [(.35 * L, .035 * L), (.52 * L, .17 * L), (.47 * L, 0), (.52 * L, -.17 * L), (.35 * L, -.035 * L)], -t, t, m)
    b.prism(fin, [(-.17 * L, .13 * L), (-.08 * L, .235 * L), (.03 * L, .215 * L), (.10 * L, .11 * L)], -t, t, m)
    b.prism(fin, [(-.05 * L, -.12 * L), (.02 * L, -.20 * L), (.10 * L, -.18 * L), (.13 * L, -.09 * L)], -t, t, m)
    for sy in (-1, 1):
        b.prism(fin, [(-.22 * L, -.02 * L), (-.06 * L, -.07 * L), (-.10 * L, -.12 * L), (-.21 * L, -.07 * L)],
                sy * .098 * L * fat - t * .8, sy * .098 * L * fat + t * .8, m)
        if eye:
            b.sphere("White", tuple(m @ Vector((-.385 * L, sy * .056 * L * fat, .028 * L))), .030 * L, seg=12, rings=8)
            b.sphere("Black", tuple(m @ Vector((-.390 * L, sy * .072 * L * fat, .028 * L))), .019 * L, seg=10, rings=6)


def half_w(z):
    """간판 벽의 높이별 반쪽 폭 (지붕 밑면을 따라간다)."""
    if z <= 12.4:
        return 9.0
    if z <= 14.3:
        return 9.0 + (6.4 - 9.0) * (z - 12.4) / 1.9
    return max(0.05, 6.4 * (16.0 - z) / 1.7)


def gable(b, back):
    """앞(뒤) 간판 벽: 가로 판자 + 테두리 + 글자."""
    m = rot_z(math.pi) if back else Matrix.Identity(4)
    y0, y1 = -PY - 0.75, -PY - 0.35
    rows = [BEAM + 0.95 * i for i in range(6)] + [16.0]
    tones = ["Wood", "WoodMid", "Wood", "WoodMid", "Wood", "WoodMid"]
    for i, (a, c) in enumerate(zip(rows, rows[1:])):
        a2, c2 = a + 0.035, c - 0.035
        zs = [a2] + [z for z in (12.4, 14.3) if a2 < z < c2] + [c2]
        cuts = [-20, rnd.uniform(-4, -1), 20] if i % 2 else [-20, rnd.uniform(1, 4), 20]
        # 판자 한 줄을 이음매에서 둘로 나눈다 (이음매가 지붕선보다 안쪽일 때만)
        seam = cuts[1] if half_w(c2) > abs(cuts[1]) + 1 else None
        right = [(half_w(z), z) for z in zs]
        left = [(-half_w(z), z) for z in reversed(zs)]
        if seam is None:
            b.prism(tones[i], right + left, y0, y1, m)
        else:
            b.prism(tones[i], [(seam + .03, a2)] + right + [(seam + .03, c2)], y0, y1, m)
            b.prism(tones[(i + 1) % 6], [(seam - .03, c2)] + left + [(seam - .03, a2)], y0 + 0.04, y1, m)
    b.prism("WoodDeep", [(9, BEAM), (9, 12.4), (6.4, 14.3), (0, 16), (-6.4, 14.3), (-9, 12.4), (-9, BEAM)], y1 - .04, y1 + .12, m)
    bbox(b, "WoodDark", (-9.4, y0 - .22, BEAM - .35), (9.4, y1 + .15, BEAM + .2), m, .1)  # 아래 들보
    for sx in (-1, 1):  # 간판 양끝 세로 기둥과 못
        bbox(b, "WoodDark", (sx * 6.25 - .28, y0 - .16, BEAM + .2), (sx * 6.25 + .28, y0 + .1, 14.35), m)
        for z in (11.0, 13.6):
            b.sphere("Iron", tuple(m @ Vector((sx * 6.25, y0 - .18, z))), .09, seg=8, rings=5)
    # 입체 글자: 도우미는 -y를 보게 만든다. 뒤는 따로 모아 돌려 붙인다
    tmp = Builder("tmp")
    lettering(tmp, "빙어 체험존", 0, 13.6, y0, 10.4, 1.85, "Cream", "WoodDeep")
    loft_fish(tmp, T(0.1, y0 - .3, 11.42) @ rot_y(math.radians(3)), 5.6, "FishBlue", "FishBelly", "FishDeep")
    for color, bm in tmp.bms.items():
        b.merge(color, bm, m)
        bm.free()


def slab(b, p0, p1, sx, thick, color, y0, y1, bev=.08):
    """(x,z) p0 -> p1을 잇는 비스듬한 판. 윗면이 두 점을 지난다."""
    a, c = Vector((sx * p0[0], 0, p0[1])), Vector((sx * p1[0], 0, p1[1]))
    d = c - a
    m = T(*a) @ rot_y(-math.atan2(d.z, d.x))
    # x축이 p0->p1. 오른쪽/왼쪽 모두 윗면이 위를 보게 두께 방향을 고른다
    up = (m.to_3x3() @ Vector((0, 0, 1))).z > 0
    z0, z1 = (-thick, 0) if up else (0, thick)
    bbox(b, color, (0, y0, z0), (d.length, y1, z1), m, bev)


def roof(b):
    balls = []
    for sx in (-1, 1):
        for p0, p1 in (SIDE, EAVE):
            n = 6
            for i in range(n):  # 지붕 널
                a = -ROOF_HY + 2 * ROOF_HY * i / n
                slab(b, p0, p1, sx, .32, ("WoodMid", "Wood")[i % 2], a + .02, a + 2 * ROOF_HY / n - .02)
            for s in (-1, 1):  # 앞뒤 박공널 (지붕 끝을 두르는 밝은 나무)
                y = s * (ROOF_HY + .08)
                slab(b, (p0[0], p0[1] + .1), (p1[0] + .1, p1[1] + .05), sx, .75, "WoodLight", y - .16, y + .16)
            L = math.hypot(p1[0] - p0[0], p1[1] - p0[1])
            nx = int(L / .75)
            for i in range(nx + 1):
                t = i / nx
                x, z = p0[0] + (p1[0] - p0[0]) * t, p0[1] + (p1[1] - p0[1]) * t
                for j in range(9):
                    y = -ROOF_HY - .1 + (2 * ROOF_HY + .2) * j / 8
                    edge = j in (0, 8)
                    h = .55 + .1 * math.sin(i * 1.3 + j * .7 + sx) + (.12 if t > .8 else 0)
                    balls.append(((sx * x, y, z + .12), (.85, 1.05, h)))
                    if edge and rnd.random() < .55:  # 앞으로 흘러내린 눈
                        balls.append(((sx * x, y * 1.05, z - rnd.uniform(.05, .32)), (.55, .32, .5)))
            for j in range(9):  # 처마 끝에 뭉친 눈
                y = -ROOF_HY + 2 * ROOF_HY * j / 8
                balls.append(((sx * (p1[0] + .12), y, p1[1] - rnd.uniform(0, .25)), (.62, .95, .6)))
    for j in range(7):
        balls.append(((0, -ROOF_HY + 2 * ROOF_HY * j / 6, 16.75), (1.3, .9, .62)))
    puffs(b, balls, 11000, .19)


def lantern(b, x, y, z_top, z_hook, s=1.0):
    """매단 등불. z_top: 지붕 꼭지, z_hook: 매단 곳."""
    b.cylinder("Iron", (x, y, z_top), (x, y, z_hook), .045, seg=6)
    b.cylinder("Iron", (x, y, z_top - .5 * s), (x, y, z_top), .62 * s, seg=6, r2=.1 * s)
    b.cylinder("Iron", (x, y, z_top - .62 * s), (x, y, z_top - .5 * s), .66 * s, seg=6)
    b.cylinder("GlowWarm", (x, y, z_top - 1.9 * s), (x, y, z_top - .62 * s), .34 * s, seg=6, r2=.44 * s)
    for i in range(6):
        a = math.pi / 3 * i
        ca, sa = math.cos(a), math.sin(a)
        b.cylinder("Iron", (x + ca * .4 * s, y + sa * .4 * s, z_top - 1.95 * s), (x + ca * .54 * s, y + sa * .54 * s, z_top - .6 * s), .05 * s, seg=5)
    b.cylinder("Iron", (x, y, z_top - 2.1 * s), (x, y, z_top - 1.9 * s), .5 * s, seg=6)
    b.sphere("Iron", (x, y, z_top - 2.15 * s), .13 * s, seg=8, rings=5)
    b.sphere("Snow", (x, y, z_top - .12 * s), .36 * s, seg=10, rings=6, scale=(1, 1, .55))


def posts(b):
    for sx in (-1, 1):
        for sy in (-1, 1):
            x, y = sx * PX, sy * PY
            bbox(b, "Wood", (x - .6, y - .6, 0), (x + .6, y + .6, BEAM + 1), None, .12)
            bbox(b, "WoodDark", (x - .78, y - .78, 0), (x + .78, y + .78, .9), None, .12)
            bbox(b, "WoodDark", (x - .76, y - .76, BEAM - 1.0), (x + .76, y + .76, BEAM - .4), None, .1)
            # 안쪽 버팀목
            a, c = Vector((sx * (PX - .5), y, 8.0)), Vector((sx * (PX - 2.3), y, BEAM - .25))
            d = c - a
            bbox(b, "WoodDark", (0, -.24, -.24), (d.length, .24, .24), T(*a) @ rot_y(-math.atan2(d.z, d.x)))
        bbox(b, "WoodDeep", (sx * PX - .1, -PY + .5, 0), (sx * PX + .1, PY - .5, BEAM + .4))
        n = 12  # 옆벽 가로 판자
        for i in range(n):
            z = .15 + i * .9
            bbox(b, ("WoodMid", "Wood")[i % 2], (sx * PX - .2, -PY + .5, z), (sx * PX + .2, PY - .5, z + .86))
    for y in (-1.2, 1.2):  # 천장 들보
        bbox(b, "WoodDark", (-PX, y - .25, BEAM - .1), (PX, y + .25, BEAM + .45))
    bbox(b, "WoodDeep", (-9, -PY - .3, BEAM + .45), (9, PY + .3, BEAM + .6))  # 천장


def red_panel(b):
    """왼쪽 빨간 장식판: 불 켜진 창 넷에 별·트리·방울·하트."""
    x0, x1, y = -7.7, -4.9, -PY - .1
    bbox(b, "WoodDark", (x0, y - .2, 0), (x0 + .32, y + .2, 8.6))
    bbox(b, "WoodDark", (x1 - .32, y - .2, 0), (x1, y + .2, 8.6))
    bbox(b, "WoodLight", (x0 - .15, y - .3, 8.5), (x1 + .15, y + .3, 8.85))
    for i in range(4):
        z = .1 + i * .95
        bbox(b, ("Wood", "WoodMid")[i % 2], (x0 + .3, y - .1, z), (x1 - .3, y + .1, z + .9))
    b.box("WoodDeep", (x0 + .3, y - .05, 0), (x1 - .3, y + .05, 4))
    bbox(b, "WoodLight", (x0 - .05, y - .28, 3.9), (x1 + .05, y + .28, 4.2))
    b.box("Red", (x0 + .3, y - .12, 4.2), (x1 - .3, y + .12, 8.5))
    tree = [(-.36, -.3), (.36, -.3), (.14, 0), (.26, 0), (0, .46), (-.26, 0), (-.14, 0)]
    shapes = [star_outline(.42), tree, circle_outline(.34), heart_outline(.38)]
    k = 0
    for cz in (7.4, 5.3):
        for cx in (-6.83, -5.77):
            for s in (-1, 1):
                a, c = sorted((y + s * .1, y + s * .17))
                b.box("GlowWarm", (cx - .45, a, cz - .82), (cx + .45, c, cz + .82))
                a, c = sorted((y + s * .15, y + s * .25))
                b.prism(("Red", "Green", "Red", "Red")[k], [(cx + px, cz + pz) for px, pz in shapes[k]], a, c)
            k += 1
    balls = [((x0 + .1 + i * .52, y, 8.9), (.45, .42, .26 + .08 * (i % 2))) for i in range(6)]
    puffs(b, balls, 500, .12)


def hanging(b):
    y = -PY - .15
    # 말린 빙어 넷 (머리가 위)
    pts = sag(.1, 6.1, y, 10.0, .12)
    for p, q in zip(pts, pts[1:]):
        b.cylinder("Net", p, q, .05, seg=5)
    for i in range(4):
        x = .75 + i * 1.32
        m = T(x, y, 8.62) @ rot_z(math.radians((-14, 10, -8, 13)[i])) @ rot_y(math.radians(90))
        b.cylinder("Net", (x, y, 9.7), (x, y, 9.95), .05, seg=5)
        loft_fish(b, m, 2.4, "DryFish", "DryFishDark", "DryFishDark", fat=1.12)
    # 전구 줄 (안쪽과 왼쪽)
    for yy, x0, x1 in ((y, -5.6, -.4), (0, -7.6, 7.6), (PY + .15, -7.6, 7.6)):
        n = max(4, int((x1 - x0) / 1.25))
        line = sag(x0, x1, yy, 9.95, .7, n)
        for p, q in zip(line, line[1:]):
            b.cylinder("WoodDeep", p, q, .04, seg=4)
        for p in line[1:-1]:
            b.cylinder("Iron", (p[0], p[1], p[2] - .16), p, .08, seg=6)
            b.sphere("GlowWarm", (p[0], p[1], p[2] - .3), .18, seg=8, rings=6, scale=(1, 1, 1.25))
    for sx in (-1, 1):
        lantern(b, sx * 9.95, -PY - .5, 10.4, 12.0, 1.15)  # 처마 밑 큰 등불
        lantern(b, sx * 9.95, PY + .5, 10.4, 12.0, 1.15)
    lantern(b, -6.3 + 2.1, -PY + .9, 9.7, 10.4, .8)
    lantern(b, 6.6, -PY - .2, 9.7, 10.4, .8)


def bow_wreath(b):
    """꼭대기 화환과 큰 빨간 리본."""
    y, z = -ROOF_HY - 1.15, 16.3
    for i in range(20):
        a = 2 * math.pi * i / 20
        b.blob("Garland" if i % 3 else "GarlandLight", (math.cos(a) * 1.0, y, z + math.sin(a) * 1.0), .36, seed=60 + i)
    for i in range(7):
        a = 2 * math.pi * i / 7 + .5
        b.sphere(("Gold", "Red")[i % 2], (math.cos(a) * 1.02, y - .32, z + math.sin(a) * 1.02), .15, seg=8, rings=6)
    zz = z + .55
    for sx in (-1, 1):  # 고리 둘: 가운데가 뚫린 납작한 고리
        k = 16
        rows = []
        for i in range(k):
            t = 2 * math.pi * i / k
            px = sx * (.66 - .62 * math.cos(t))
            pz = .46 * math.sin(t) * (1 - .45 * math.cos(t)) + .12 * (1 - math.cos(t))
            mid = (sx * .72, .15)
            hw = .15 + .13 * (1 - math.cos(t)) / 2
            row = []
            for f, dy in ((1, -hw), (1, hw), (.78, hw), (.78, -hw)):  # 바깥 앞·뒤, 안쪽 뒤·앞
                row.append((mid[0] + (px - mid[0]) * f, y - .5 + dy, zz + mid[1] + (pz - mid[1]) * f))
            rows.append(row)
        b.add("Red", [v for row in rows for v in row],
              [(4 * i + q, 4 * i + (q + 1) % 4, 4 * ((i + 1) % k) + (q + 1) % 4, 4 * ((i + 1) % k) + q) for i in range(k) for q in range(4)])
        b.prism("Red", [(sx * .05, zz), (sx * .38, zz - .05), (sx * 1.05, zz - 1.75), (sx * .68, zz - 1.6), (sx * .5, zz - 1.95)], y - .56, y - .42)
    b.sphere("RedDark", (0, y - .58, zz), .27, seg=12, rings=8, scale=(1, .9, 1))
    for r0, r1, z0, z1 in ((.42, .3, -1.35, -1.05), (.3, .16, -1.05, -.6)):  # 금종
        b.cylinder("Gold", (0, y - .45, zz + z0), (0, y - .45, zz + z1), r0, seg=12, r2=r1)
    b.sphere("Gold", (0, y - .45, zz - 1.4), .13, seg=8, rings=6)


def net(b):
    """오른쪽 기둥에 기대 둔 뜰채."""
    top, bot = Vector((7.75, -PY - .75, 7.4)), Vector((6.7, -PY - 1.75, 2.5))
    b.cylinder("WoodLight", tuple(bot), tuple(top), .13, seg=8)
    b.cylinder("WoodDark", tuple(top.lerp(bot, .14)), tuple(top), .17, seg=8)
    d = (bot - top).normalized()
    r = .95
    c = bot + d * r
    u = d
    v = d.cross(Vector((0, 1, 0))).normalized()
    w = u.cross(v)
    if w.y > 0:
        w = -w
    ring = lambda k, rr, off: [c + (u * math.cos(2 * math.pi * i / k) + v * math.sin(2 * math.pi * i / k)) * rr + off for i in range(k)]
    k = 16
    hoop = ring(k, r, Vector((0, 0, 0)))
    levels = [hoop]
    for t, rr in ((.3, .93), (.6, .75), (.85, .48), (1.0, .15)):
        levels.append(ring(k, r * rr, w * (.75 * t) + Vector((0, 0, -.45 * t))))
    for i in range(k):
        b.cylinder("Iron", tuple(hoop[i]), tuple(hoop[(i + 1) % k]), .075, seg=6)
    for li in range(4):
        for i in range(k):
            for q in (levels[li + 1][(i + 1) % k], levels[li + 1][i - 1]):
                if i % 2 == li % 2:
                    b.cylinder("Net", tuple(levels[li][i]), tuple(q), .035, seg=4)
    # 바닥에 닿는 높이 확인
    assert min(p.z for l in levels for p in l) > -.1


def barrel(b):
    """오른쪽 바깥 나무통: 눈이 소복하고 빙어 꼬리와 국자가 나와 있다."""
    cx, cy, h = 11.6, -PY - .9, 2.9
    n = 14
    for i in range(n):
        a0, a1 = 2 * math.pi * (i + .03) / n, 2 * math.pi * (i + .97) / n
        verts = []
        for z, r in ((0, 1.18), (h, 1.5)):
            for rr in (r, r - .2):
                for a in (a0, a1):
                    verts.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr, z))
        b.add(("Wood", "WoodMid", "WoodLight")[i % 3], verts,
              [(0, 1, 5, 4), (2, 6, 7, 3), (0, 4, 6, 2), (1, 3, 7, 5), (4, 5, 7, 6), (0, 2, 3, 1)])
    b.cylinder("WoodDeep", (cx, cy, .1), (cx, cy, h - .5), 1.08, seg=14, r2=1.3)
    for z in (.55, 2.1):
        r = 1.18 + .32 * z / h
        b.cylinder("Steel", (cx, cy, z), (cx, cy, z + .28), r + .05, seg=20, r2=r + .08)
    puffs(b, [((cx, cy, h - .1), (1.3, 1.3, .55)), ((cx - .45, cy + .3, h + .3), (.8, .75, .5)), ((cx + .55, cy - .2, h + .15), (.7, .7, .45)),
              ((cx - .9, cy - .85, h - .05), (.55, .5, .4))], 700, .14)
    for dx, dy, tilt, rz in ((.35, -.45, 62, .4), (.85, .25, 48, 2.2)):
        loft_fish(b, T(cx + dx, cy + dy, h + .55) @ rot_z(rz) @ rot_y(math.radians(-tilt)), 1.9, "FishBlue", "FishBelly", "FishDeep")
    b.cylinder("WoodLight", (cx - .3, cy + .2, h + .2), (cx - 1.15, cy + .5, h + 1.75), .1, seg=8)


def drifts(b):
    """기둥 발치의 눈 둔덕 (가운데 길은 비운다)."""
    groups = [
        [((-9.3, -3.7, 0), (1.7, 1.2, .95)), ((-7.4, -4.0, 0), (1.5, .9, .6)), ((-10.7, -3.0, 0), (1.3, 1.2, .55)), ((-9.6, -1.4, 0), (1.0, 1.6, .7))],
        [((9.2, -3.8, 0), (1.3, 1.0, .85)), ((10.4, -5.0, 0), (1.5, .9, .55)), ((12.6, -4.6, 0), (1.5, 1.1, .7)), ((9.9, -1.5, 0), (1.2, 1.7, .75)), ((13.0, -2.9, 0), (.9, 1.2, .5))],
        [((-9.2, 3.6, 0), (1.6, 1.2, .9)), ((-7.5, 3.9, 0), (1.3, .8, .5)), ((-9.7, 1.6, 0), (1.0, 1.4, .6))],
        [((9.2, 3.6, 0), (1.6, 1.2, .9)), ((7.5, 3.9, 0), (1.3, .8, .5)), ((9.7, 1.6, 0), (1.0, 1.4, .6))],
    ]
    for g in groups:
        puffs(b, g, 900, .2, floor=-.1)


def make_gate():
    b = Builder("IceGate")
    posts(b)
    gable(b, False)
    gable(b, True)
    roof(b)
    red_panel(b)
    hanging(b)
    bow_wreath(b)
    net(b)
    barrel(b)
    drifts(b)
    return b.finish()


def bounds(objs):
    vs = [v.co for o in objs for v in o.data.vertices]
    return Vector([min(v[i] for v in vs) for i in range(3)]), Vector([max(v[i] for v in vs) for i in range(3)])


def export(objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.fbx(filepath=os.path.join(OUT_DIR, "IceGate.fbx"), use_selection=True, axis_forward="-Z", axis_up="Y",
                             apply_unit_scale=True, apply_scale_options="FBX_SCALE_NONE", mesh_smooth_type="FACE", object_types={"MESH"})
    sizes, total = {}, 0
    for o in objs:
        tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
        total += tris
        print(f"  {o.name}: {tris}")
        assert tris < 20000, f"{o.name}: 삼각형 {tris} (Roblox 메시 한 개 한도 20,000)"
        lo, hi = bounds([o])
        sizes[o.name] = round(max(hi - lo), 4)
    lo, hi = bounds(objs)
    print(f"[IceGate] 물체 {len(objs)}개, 삼각형 {total}, 크기 {tuple(round(v, 2) for v in hi - lo)}")
    used = {o.name.split("_")[1] for o in objs}
    with open(os.path.join(OUT_DIR, "IceGate_colors.json"), "w") as f:
        json.dump({"colors": {k: list(v) for k, v in COLORS.items() if k in used},
                   "materials": {k: v for k, v in MATERIAL.items() if k in used}, "transparency": {},
                   "meshes": sizes, "lo": [round(v, 4) for v in lo], "hi": [round(v, 4) for v in hi]}, f, indent=1)


def render():
    material("GlowWarm").node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = 1.1
    sc = bpy.context.scene
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (.24, .29, .48, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = .6

    def flat(name, color, build):
        b2 = bmesh.new()
        build(b2)
        me = bpy.data.meshes.new(name)
        b2.to_mesh(me)
        mt = bpy.data.materials.new(name)
        mt.use_nodes = True
        mt.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*color, 1)
        me.materials.append(mt)
        ob = bpy.data.objects.new(name, me)
        sc.collection.objects.link(ob)
        return ob
    flat("ground", (.75, .8, .92), lambda m: bmesh.ops.create_grid(m, x_segments=1, y_segments=1, size=150))
    flat("path", (.36, .33, .36), lambda m: (bmesh.ops.create_cube(m, size=1), m.transform(T(0, 0, 0) @ S(8, 80, .16))))

    def person(m):  # 크기 비교용 (키 5.2)
        for c, s in (((0, 0, 1), (1.9, .9, 2)), ((0, 0, 3), (3.6, .9, 2)), ((0, 0, 4.6), (1.2, 1.2, 1.2))):
            t = bmesh.ops.create_cube(m, size=1)["verts"]
            for v in t:
                v.co = Vector((v.co.x * s[0] + c[0], v.co.y * s[1] + c[1], v.co.z * s[2] + c[2]))
    guy = flat("person", (.5, .55, .62), person)
    guy.location = (-1.8, -1, 0)

    def lamp(kind, loc, e, col, size=.4):
        l = bpy.data.lights.new("l", kind)
        l.energy, l.color = e, col
        if kind == "POINT":
            l.shadow_soft_size = size
        o = bpy.data.objects.new("l", l)
        o.location = loc
        sc.collection.objects.link(o)
        return o
    lamp("SUN", (0, 0, 0), 2.3, (1, .9, .82)).rotation_euler = (math.radians(50), math.radians(6), math.radians(-32))
    for sx in (-1, 1):
        for sy in (-1, 1):
            lamp("POINT", (sx * 9.95, sy * 4.3, 9.0), 160, (1, .7, .36))
    lamp("POINT", (0, 0, 8.6), 350, (1, .74, .42), 1)
    sc.view_settings.view_transform = "Standard"
    sc.render.engine = "CYCLES"
    sc.cycles.samples = int(os.environ.get("BOOTH_SAMPLES", "64"))
    sc.cycles.use_denoising = True
    cd = bpy.data.cameras.new("c")
    cam = bpy.data.objects.new("c", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam
    shots = {"preview": ((0, -40, 9), (0.8, 0, 8.4), 45, False), "angle": ((-21, -30, 8), (0, 0, 8), 40, True),
             "back": ((14, 34, 8), (0, 0, 8), 40, True), "close": ((6, -17, 9.5), (2.2, -3, 9), 30, False)}
    only = os.environ.get("GATE_SHOTS")  # 예: preview,angle (없으면 모두)
    for name, (loc, look, lens, show) in shots.items():
        if only and name not in only.split(","):
            continue
        cd.lens = lens
        guy.hide_render = not show
        cam.location = loc
        cam.rotation_euler = (Vector(look) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        sc.render.resolution_x, sc.render.resolution_y = 1280, 914
        sc.render.filepath = os.path.join(OUT_DIR, f"IceGate_{name}.png")
        bpy.ops.render.render(write_still=True)


bpy.ops.wm.read_factory_settings(use_empty=True)
gate = make_gate()
export(gate)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_DIR, "IceGate.blend"))
if RENDER:
    render()
