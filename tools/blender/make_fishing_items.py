"""빙어 낚시 아이템 5개를 만들어 .blend / .fbx / 미리보기 그림으로 저장한다. (트랄랄레로는 TralaleroKeyring 모델을 쓴다)

  FishSmelt        일반 빙어      실제 빙어처럼 가늘고 긴 몸. 등은 올리브색, 옆은 은색에 푸른 옆줄, 배는 흰색
  FishOldBoot      썩은 장화      낡은 갈색 장화. 구멍·끈·이끼, 밑창에서 물방울이 떨어진다
  FishSantaSmelt   산타 빙어      빙어가 산타 모자를 썼다
  FishGoldenSmelt  황금 빙어      금속 금색 빙어 (반짝이 파티클은 게임 안에서 붙인다)
  FishGalaxySmelt  은하수 빙어    보라·파랑 은하수 몸에 노란 별이 박혀 있다 (별 파티클은 게임 안에서 붙인다)

모양 기준: 빙어 네 가지는 실제 빙어 그림처럼 가늘고 긴 몸(길이 : 높이 = 약 7 : 1)이다. 장화는 귀엽게 과장한 모양.
색은 색마다 물체를 따로 나눠 둔다(물체 이름 = <id>_<색 이름>). Roblox에 올린 뒤 tools/deploy/insert_models.luau가
이름 끝의 색 이름으로 색을 칠한다. 색 이름이 Metal로 끝나면 금속 재질, Neon으로 끝나면 네온 재질이 된다.
색 표는 <폴더>/fishing_items_colors.json 으로 저장한다.

방향: 물고기 옆면(눈)이 Blender의 -Y(Front 보기)를 본다. 머리는 -X, 위는 +Z.
FBX로 내보내면 Roblox의 Front(-Z)가 옆면이 되어, 트리에 걸면 옆모습이 보인다.

실행:
  blender -b -P tools/blender/make_fishing_items.py -- <저장할 폴더> [--render]
  (PyPI의 bpy 모듈로도 된다: python tools/blender/make_fishing_items.py -- <폴더> --render)
출력: <폴더>/<id>.fbx, <id>.blend, (--render면) <id>_preview.png, 그리고 fishing_items_preview.png(다섯 개를 한 장에)
"""
import json
import math
import os
import sys

import bpy  # bpy를 먼저 불러야 bmesh가 있다 (PyPI bpy 모듈)
import bmesh
from mathutils import Matrix, Vector

# ---------------------------------------------------------------- 색 (R, G, B) 0~255
COLORS = {
    # 빙어 (실제 빙어 색)
    "Silver": (196, 204, 210),       # 몸 옆 (은색)
    "Back": (104, 108, 62),          # 등 (올리브)
    "Belly": (244, 245, 238),        # 배
    "Stripe": (150, 172, 214),       # 옆줄 (푸른 은빛 띠)
    "Gill": (160, 176, 194),         # 머리·아가미 덮개 (푸른 회색)
    "Fin": (206, 210, 196),          # 지느러미 (옅은 회백색)
    "FinRay": (150, 156, 140),       # 지느러미 결
    "EyeWhite": (236, 234, 214),
    "EyeBlack": (22, 24, 30),
    "Mouth": (98, 108, 116),         # 입선·아가미 선
    # 산타 모자
    "HatRed": (214, 36, 44),
    "HatWhite": (250, 250, 248),
    # 황금 빙어
    "GoldMetal": (242, 188, 52),
    "GoldDarkMetal": (204, 140, 30),
    "GoldLight": (255, 228, 128),
    # 은하수 빙어
    "GalaxyDeep": (58, 28, 120),
    "GalaxyBlue": (60, 96, 210),
    "GalaxyPink": (206, 112, 236),
    "StarNeon": (255, 244, 170),
    # 장화
    "Boot": (124, 82, 46),
    "BootDark": (86, 54, 30),
    "Sole": (58, 44, 36),
    "Lace": (226, 214, 184),
    "Algae": (94, 152, 72),
    "Drip": (150, 212, 255),
}

ROUGH = {"GoldMetal": 0.25, "GoldDarkMetal": 0.3, "Drip": 0.1, "EyeBlack": 0.2}
METAL = {"GoldMetal": 0.8, "GoldDarkMetal": 0.8}
EMIT = {"StarNeon": 3.0}

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
RENDER = "--render" in argv
argv = [a for a in argv if not a.startswith("--")]
OUT_DIR = os.path.abspath(argv[0]) if argv else os.path.join(
    os.path.expanduser("~"), "Tree_deco", "assets", "models", "decorations")
os.makedirs(OUT_DIR, exist_ok=True)

scene = bpy.context.scene


# ================================================================ 공통 도구 (make_keyring_set.py와 같은 방식)
def clear_scene():
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for coll in (bpy.data.meshes, bpy.data.curves, bpy.data.materials, bpy.data.cameras, bpy.data.lights):
        for item in list(coll):
            if item.users == 0:
                coll.remove(item)


def material(color):
    m = bpy.data.materials.get(color)
    if m:
        return m
    m = bpy.data.materials.new(color)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    rgba = [c / 255 for c in COLORS[color]] + [1.0]
    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Roughness"].default_value = ROUGH.get(color, 0.5)
    bsdf.inputs["Metallic"].default_value = METAL.get(color, 0.0)
    if color in EMIT:
        bsdf.inputs["Emission Color"].default_value = rgba
        bsdf.inputs["Emission Strength"].default_value = EMIT[color]
    return m


def bake(obj):
    """물체의 위치·회전·크기를 메시에 굳히고 수정자도 적용한다"""
    if obj.type != "MESH":
        dg = bpy.context.evaluated_depsgraph_get()
        mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(dg))
        new = bpy.data.objects.new(obj.name, mesh)
        new.matrix_world = obj.matrix_world
        scene.collection.objects.link(new)
        data = obj.data
        bpy.data.objects.remove(obj, do_unlink=True)
        if isinstance(data, bpy.types.Curve):
            bpy.data.curves.remove(data)
        obj = new
    if obj.modifiers:
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        for mod in list(obj.modifiers):
            bpy.ops.object.modifier_apply(modifier=mod.name)
    obj.data.transform(obj.matrix_world)
    obj.matrix_world = Matrix.Identity(4)
    return obj


class Model:
    """한 장식: 색 이름 -> 물체 목록. 끝나면 색마다 하나로 합친다"""

    def __init__(self, name):
        self.name = name
        self.parts = {}

    def add(self, obj, color, smooth=True):
        bake(obj)
        if smooth:
            for p in obj.data.polygons:
                p.use_smooth = True
        obj.data.materials.clear()
        obj.data.materials.append(material(color))
        self.parts.setdefault(color, []).append(obj)
        return obj

    def objects(self):
        return [o for objs in self.parts.values() for o in objs]

    def finish(self):
        out = []
        for color, objs in self.parts.items():
            bpy.ops.object.select_all(action="DESELECT")
            for o in objs:
                o.select_set(True)
            bpy.context.view_layer.objects.active = objs[0]
            if len(objs) > 1:
                bpy.ops.object.join()
            o = bpy.context.view_layer.objects.active
            o.name = f"{self.name}_{color}"
            o.data.name = o.name
            out.append(o)
        return out


def active():
    return bpy.context.view_layer.objects.active


def rad(x, y, z):
    return (math.radians(x), math.radians(y), math.radians(z))


def sphere(r, loc, scale=(1, 1, 1), rot=(0, 0, 0), seg=24, rings=12):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=rings, radius=r, location=loc, rotation=rad(*rot), scale=scale)
    return active()


def ico(r, loc, sub=1, scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=sub, radius=r, location=loc, scale=scale)
    return active()


def cylinder(r, depth, loc, rot=(0, 0, 0), verts=24, scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc, rotation=rad(*rot), scale=scale)
    return active()


def cone(r1, r2, depth, loc, rot=(0, 0, 0), verts=24):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2, depth=depth, location=loc, rotation=rad(*rot))
    return active()


def torus(R, r, loc, rot=(0, 0, 0), major=32, minor=10):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, major_segments=major, minor_segments=minor,
                                     location=loc, rotation=rad(*rot))
    return active()


def box(size, loc, rot=(0, 0, 0), bevel=0.0):
    # 크기는 메시에 직접 곱한다 (Blender 버전에 따라 scale 인자가 메시에 들어가기도 하고 물체에 들어가기도 한다)
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rad(*rot))
    o = active()
    o.data.transform(Matrix.Diagonal(Vector(size).to_4d()))
    if bevel > 0:
        m = o.modifiers.new("bevel", "BEVEL")
        m.width = bevel
        m.segments = 3
        m.limit_method = "NONE"
    return o


def from_bmesh(bm, name="part"):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    o = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(o)
    return o


def tube(points, r, closed=False, res=3):
    curve = bpy.data.curves.new("tube", "CURVE")
    curve.dimensions = "3D"
    curve.bevel_depth = r
    curve.bevel_resolution = res
    curve.use_fill_caps = True
    sp = curve.splines.new("POLY")
    sp.points.add(len(points) - 1)
    for i, p in enumerate(points):
        sp.points[i].co = (p[0], p[1], p[2], 1.0)
    sp.use_cyclic_u = closed
    o = bpy.data.objects.new("tube", curve)
    scene.collection.objects.link(o)
    return bake(o)


def slab(outline, thick, y=0.0, bevel=0.0):
    """XZ 평면의 다각형(outline: [(x, z), ...])을 Y로 thick만큼 두께를 준 판. 가운데가 y"""
    bm = bmesh.new()
    vs = [bm.verts.new((x, y - thick / 2, z)) for x, z in outline]
    face = bm.faces.new(vs)
    ext = bmesh.ops.extrude_face_region(bm, geom=[face])
    moved = [e for e in ext["geom"] if isinstance(e, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, verts=moved, vec=(0, thick, 0))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    o = from_bmesh(bm, "slab")
    if bevel > 0:
        m = o.modifiers.new("bevel", "BEVEL")
        m.width = bevel
        m.segments = 2
        m.limit_method = "ANGLE"
    return o


def loft(sections, color_of, segs=32):
    """X축을 따라 타원 단면을 이은 몸통. sections: [(x, ry, rz, zc), ...]
    color_of(x, theta) -> 색 이름. theta 0 = 앞(-Y), 90도 = 위. 돌아온 값: {색: 물체}"""
    secs = []
    for x, ry, rz, zc in sections:
        secs.append([Vector((x, -ry * math.cos(2 * math.pi * i / segs), zc + rz * math.sin(2 * math.pi * i / segs)))
                     for i in range(segs)])
    faces = {}
    for j in range(len(secs) - 1):
        for i in range(segs):
            q = (secs[j][i], secs[j][(i + 1) % segs], secs[j + 1][(i + 1) % segs], secs[j + 1][i])
            xm = (sections[j][0] + sections[j + 1][0]) / 2
            th = 2 * math.pi * (i + 0.5) / segs
            faces.setdefault(color_of(xm, th), []).append(q)
    for j in (0, len(secs) - 1):
        c = sum(secs[j], Vector()) / segs
        for i in range(segs):
            faces.setdefault(color_of(sections[j][0], 2 * math.pi * (i + 0.5) / segs), []).append(
                (secs[j][i], secs[j][(i + 1) % segs], c))
    result = {}
    for color, quads in faces.items():
        bm = bmesh.new()
        cache = {}

        def v(p):
            key = (round(p.x, 6), round(p.y, 6), round(p.z, 6))
            if key not in cache:
                cache[key] = bm.verts.new(p)
            return cache[key]

        for q in quads:
            try:
                bm.faces.new([v(p) for p in q])
            except ValueError:
                pass
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        result[color] = from_bmesh(bm, "loft")
    return result


def smooth_sections(prof, steps=4):
    secs = []
    for a, b in zip(prof, prof[1:]):
        for k in range(steps):
            t = k / steps
            t = t * t * (3 - 2 * t)
            secs.append(tuple(p + (q - p) * t for p, q in zip(a, b)))
    secs.append(prof[-1])
    return secs


# ================================================================ 빙어 몸 (네 가지 빙어가 같이 쓴다)
# 실제 빙어처럼 가늘고 긴 몸 (길이 : 높이 = 약 7 : 1). 뾰족한 주둥이, 아래턱이 조금 나오고,
# 등은 올리브색, 옆은 은색에 푸른 옆줄, 배는 흰색. 등지느러미는 몸 가운데, 꼬리 앞에 작은 기름지느러미.
# 몸 단면: (x, 옆 반지름, 위아래 반지름, 가운데 높이). 왼쪽(-X)이 머리
SMELT_PROFILE = [
    (-1.52, 0.015, 0.02, -0.03), (-1.44, 0.05, 0.065, -0.02), (-1.28, 0.09, 0.12, -0.005), (-1.05, 0.12, 0.170, 0.005),
    (-0.70, 0.14, 0.210, 0.015), (-0.25, 0.145, 0.225, 0.02), (0.20, 0.13, 0.200, 0.015), (0.60, 0.10, 0.150, 0.005),
    (0.95, 0.06, 0.090, 0.0), (1.15, 0.04, 0.060, 0.0), (1.22, 0.035, 0.070, 0.0),
]
HEAD_END = -1.0   # 이 앞이 머리(아가미 덮개까지)


def smelt_ry(x):
    """x 자리의 몸 옆 반지름(몸 표면 Y)"""
    for (x0, ry0, _, _), (x1, ry1, _, _) in zip(SMELT_PROFILE, SMELT_PROFILE[1:]):
        if x0 <= x <= x1:
            return ry0 + (ry1 - ry0) * (x - x0) / (x1 - x0)
    return None


def smelt(m, body, back, belly, fin, stripe=None, head=None, eye=True):
    """빙어 한 마리. 색 이름을 바꿔 산타·황금·은하수 빙어도 만든다. 돌아온 값: 머리 꼭대기 점"""
    head = head or body

    def color_of(x, th):
        s = math.sin(th)
        if s > 0.5:
            return back
        if x < HEAD_END:
            return head
        if s < -0.45:
            return belly
        if stripe and -0.05 < s < 0.22 and x < 1.0:
            return stripe
        return body
    for color, o in loft(smooth_sections(SMELT_PROFILE, steps=4), color_of, segs=28).items():
        m.add(o, color)
    t = 0.022   # 지느러미 두께 (얇은 판)

    def fin_part(outline, base, edge, n, place=None):
        """지느러미 판 + 결(가는 줄). base: 몸에 붙는 두 점, edge: 바깥 가장자리 두 점. 결은 base에서 edge로 n개"""
        objs = [slab(outline, t, bevel=0.006)]
        for k in range(n):
            u = (k + 0.5) / n
            a = Vector(base[0]).lerp(Vector(base[1]), u)
            b = Vector(edge[0]).lerp(Vector(edge[1]), u)
            b = a.lerp(b, 0.94)
            for side in (-1, 1):
                objs.append(tube([(a.x, side * (t / 2 + 0.002), a.y), (b.x, side * (t / 2 + 0.002), b.y)], 0.0045, res=1))
        if place:
            for o in objs:
                o.data.transform(place)
        m.add(objs[0], fin)
        for o in objs[1:]:
            m.add(o, ray)
    ray = "FinRay" if fin == "Fin" else fin
    # 갈라진 꼬리: 위아래 갈래를 따로 (결이 갈래 끝으로 퍼진다)
    fin_part([(1.17, 0.0), (1.27, 0.07), (1.56, 0.34), (1.63, 0.31), (1.47, 0.02), (1.17, 0.0)][:-1],
             ((1.19, 0.01), (1.20, 0.07)), ((1.47, 0.03), (1.60, 0.32)), 7)
    fin_part([(1.17, 0.0), (1.47, -0.02), (1.63, -0.31), (1.56, -0.34), (1.27, -0.07)],
             ((1.20, -0.07), (1.19, -0.01)), ((1.60, -0.32), (1.47, -0.03)), 7)
    # 등지느러미(몸 가운데, 뒤로 누운 부채꼴)
    fin_part([(-0.18, 0.21), (0.03, 0.46), (0.12, 0.49), (0.19, 0.44), (0.27, 0.20)],
             ((-0.16, 0.21), (0.25, 0.20)), ((0.04, 0.46), (0.21, 0.43)), 9)
    # 기름지느러미 (결 없음)
    m.add(slab([(0.74, 0.12), (0.84, 0.19), (0.92, 0.10)], t, bevel=0.006), fin)
    # 배지느러미·뒷지느러미
    fin_part([(-0.02, -0.19), (0.10, -0.40), (0.20, -0.38), (0.24, -0.17)],
             ((0.0, -0.19), (0.22, -0.17)), ((0.10, -0.39), (0.20, -0.37)), 6)
    fin_part([(0.52, -0.13), (0.60, -0.29), (0.95, -0.21), (0.93, -0.08)],
             ((0.55, -0.13), (0.92, -0.09)), ((0.61, -0.28), (0.94, -0.20)), 9)
    # 가슴지느러미 (아가미 뒤, 옆으로 살짝 벌어짐)
    for side in (-1, 1):
        place = Matrix.Translation((0, side * 0.125, 0)) @ Matrix.Rotation(math.radians(side * 14), 4, "X")
        fin_part([(-0.96, -0.07), (-0.60, -0.15), (-0.58, -0.21), (-0.93, -0.14)],
                 ((-0.955, -0.075), (-0.935, -0.135)), ((-0.61, -0.155), (-0.59, -0.205)), 4, place)
    # 아래턱 (주둥이 아래로 조금 나온다)과 입선
    m.add(sphere(1.0, (-1.40, 0, -0.065), scale=(0.15, 0.045, 0.026), seg=16, rings=8), head)
    for side in (-1, 1):
        pts = [(-1.53 + 0.035 * k, side * (0.022 + 0.0125 * k), -0.04 - 0.004 * k) for k in range(7)]
        m.add(tube(pts, 0.007, res=2), "Mouth")
        # 아가미 덮개 선
        pts = [(HEAD_END - 0.02 - 0.035 * math.sin(a), side * (smelt_ry(HEAD_END) + 0.004), 0.11 * math.cos(a) - 0.01)
               for a in [math.pi * (k / 8 - 0.5) for k in range(9)]]
        m.add(tube(pts, 0.006, res=2), "Mouth")
    if eye:
        for side in (-1, 1):
            y = side * 0.085
            m.add(sphere(0.050, (-1.27, y, 0.03), scale=(1, 0.45, 1), seg=16, rings=8), "EyeWhite")
            m.add(sphere(0.030, (-1.27, y + side * 0.012, 0.03), scale=(1, 0.45, 1), seg=16, rings=8), "EyeBlack")
            m.add(sphere(0.009, (-1.285, y + side * 0.022, 0.042), seg=8, rings=4), "EyeWhite")
    return Vector((-1.12, 0, 0.15))


# ================================================================ 1. 일반 빙어
def make_smelt():
    m = Model("FishSmelt")
    smelt(m, "Silver", "Back", "Belly", "Fin", stripe="Stripe", head="Gill")
    return m


# ================================================================ 2. 산타 빙어
def make_santa_smelt():
    m = Model("FishSantaSmelt")
    top = smelt(m, "Silver", "Back", "Belly", "Fin", stripe="Stripe", head="Gill")
    # 산타 모자: 머리에 작게 얹고 끝이 뒤로 처진다. 원점에서 만든 뒤 머리로 옮긴다
    S = 0.42
    tilt = Matrix.Rotation(math.radians(-18), 4, "Y")
    move = Matrix.Translation(top + Vector((0, 0, -0.035)))
    brim = torus(0.34 * S, 0.11 * S, (0, 0, 0), major=32, minor=12)
    brim.data.transform(move @ tilt)
    m.add(brim, "HatWhite")
    pts = [(S * (0.55 * (k / 8) ** 2 + 0.05 * k / 8), 0, S * (0.75 * k / 8 - 0.35 * (k / 8) ** 3)) for k in range(9)]
    bm = bmesh.new()
    rings = []
    for k, (x, y, z) in enumerate(pts):
        r = S * (0.33 * (1 - k / 8) + 0.03)
        rings.append([bm.verts.new((x + r * math.cos(2 * math.pi * i / 20) * 0.9, r * math.sin(2 * math.pi * i / 20), z))
                      for i in range(20)])
    for a, b in zip(rings, rings[1:]):
        for i in range(20):
            bm.faces.new((a[i], a[(i + 1) % 20], b[(i + 1) % 20], b[i]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    hat = from_bmesh(bm, "hat")
    hat.data.transform(move @ tilt)
    m.add(hat, "HatRed")
    tip = move @ tilt @ Vector((pts[-1][0] + 0.04 * S, 0, pts[-1][2] - 0.02 * S))
    m.add(sphere(0.13 * S, tuple(tip)), "HatWhite")
    return m


# ================================================================ 3. 황금 빙어
def make_golden_smelt():
    m = Model("FishGoldenSmelt")
    smelt(m, "GoldMetal", "GoldDarkMetal", "GoldLight", "GoldDarkMetal", stripe="GoldLight")
    # 비늘 반짝임: 몸 옆에 작은 마름모 점
    for side in (-1, 1):
        for x, z in ((-0.70, 0.08), (-0.40, -0.06), (-0.15, 0.10), (0.15, -0.05), (0.45, 0.06), (0.75, -0.02)):
            o = sphere(0.022, (x, side * smelt_ry(x) * 0.97, z), scale=(1.4, 0.3, 1.4), rot=(0, 45, 0), seg=8, rings=4)
            m.add(o, "GoldLight", smooth=False)
    return m


# ================================================================ 4. 은하수 빙어
def make_galaxy_smelt():
    m = Model("FishGalaxySmelt")
    smelt(m, "GalaxyBlue", "GalaxyDeep", "GalaxyPink", "GalaxyPink", stripe="GalaxyPink", head="GalaxyDeep")

    # 몸에 박힌 별 (작은 4꼭짓점 별 판)
    def star(cx, cz, s, y):
        pts = []
        for k in range(8):
            r = s if k % 2 == 0 else s * 0.38
            a = math.pi / 2 + k * math.pi / 4
            pts.append((cx + r * math.cos(a), cz + r * math.sin(a)))
        return slab(pts, 0.012, y=y)
    import random
    rnd = random.Random(5)
    for side in (-1, 1):
        for _ in range(10):
            x = rnd.uniform(-0.9, 0.9)
            z = rnd.uniform(-0.12, 0.13) * (1 - max(0, x) * 0.6)
            m.add(star(x, z, rnd.uniform(0.025, 0.04), side * smelt_ry(x) * 0.95), "StarNeon", smooth=False)
    # 꼬리에 별
    for side in (-1, 1):
        m.add(star(1.52, 0.18, 0.045, side * 0.014), "StarNeon", smooth=False)
        m.add(star(1.52, -0.18, 0.045, side * 0.014), "StarNeon", smooth=False)
    return m


# ================================================================ 5. 썩은 장화
def make_old_boot():
    m = Model("FishOldBoot")
    # 발목 통 (위가 살짝 벌어진 원기둥) + 발등·앞코. 앞코는 -X, 옆면이 -Y를 본다
    shaft = []
    for k in range(7):
        t = k / 6
        shaft.append((0.35, 0.36 + 0.06 * t, 0.36 + 0.06 * t, 0.15 + 1.05 * t))  # x, ry, rx(앞뒤), z
    bm = bmesh.new()
    rings = []
    for x, ry, rx, z in shaft:
        rings.append([bm.verts.new((x + rx * math.cos(2 * math.pi * i / 28), ry * math.sin(2 * math.pi * i / 28), z))
                      for i in range(28)])
    for a, b in zip(rings, rings[1:]):
        for i in range(28):
            bm.faces.new((a[i], a[(i + 1) % 28], b[(i + 1) % 28], b[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    m.add(from_bmesh(bm, "shaft"), "Boot")
    # 통 안쪽(어두운 입구)과 접힌 윗단
    m.add(cylinder(0.38, 0.04, (0.35, 0, 1.18), verts=28), "BootDark")
    m.add(torus(0.42, 0.07, (0.35, 0, 1.2), major=28, minor=8), "BootDark")
    # 발 부분: 앞으로 뻗은 둥근 덩어리 (앞코 -X)
    FOOT_C, FOOT_R = (-0.25, 0.40), (0.74, 0.39, 0.36)  # 가운데 (x, z), 반지름 (x, y, z)
    m.add(sphere(1.0, (FOOT_C[0], 0, FOOT_C[1]), scale=FOOT_R, seg=32, rings=16), "Boot")
    m.add(sphere(0.42, (0.35, 0, 0.42), scale=(1.0, 0.93, 0.85)), "Boot")
    # 밑창(발 모양을 따라 둥근 판)과 굽
    m.add(sphere(1.0, (-0.08, 0, 0.06), scale=(0.92, 0.42, 0.08), seg=32, rings=8), "Sole")
    m.add(box((0.4, 0.66, 0.16), (0.45, 0, -0.02), bevel=0.05), "Sole")
    # 끈: 발등을 가로지르는 세 줄 + 리본
    def foot_top(x):
        u = (x - FOOT_C[0]) / FOOT_R[0]
        return FOOT_C[1] + FOOT_R[2] * math.sqrt(max(0.0, 1 - u * u))
    for x in (0.02, -0.18, -0.38):
        z = foot_top(x)
        pts = [(x, -0.3 + 0.6 * k / 6, z - 0.10 * (abs(k - 3) / 3) ** 2 + 0.015) for k in range(7)]
        m.add(tube(pts, 0.03), "Lace")
    z = foot_top(0.06) + 0.03
    for s_ in (-1, 1):
        m.add(torus(0.08, 0.025, (0.08, s_ * 0.1, z + 0.04), rot=(90, 0, s_ * 25), major=16, minor=6), "Lace")
    # 앞코의 구멍(어두운 점)과 꿰맨 자국, 이끼
    m.add(sphere(0.09, (-0.66, -0.30, 0.42), scale=(1.3, 0.4, 1.0)), "BootDark")
    m.add(sphere(0.06, (0.42, -0.39, 0.75), scale=(1.0, 0.4, 1.4)), "BootDark")
    for x, y, z, s in ((-0.82, -0.2, 0.16, 0.1), (-0.45, -0.34, 0.14, 0.08), (0.55, -0.32, 0.14, 0.09), (0.15, -0.4, 1.0, 0.07),
                       (0.6, -0.3, 0.92, 0.06)):
        m.add(ico(s, (x, y, z), sub=1, scale=(1.3, 0.6, 0.8)), "Algae", smooth=False)
    # 물방울: 밑창 아래로 떨어지는 방울 (물방울 모양 = 구 + 원뿔)
    for x, z in ((-0.6, -0.22), (-0.05, -0.32), (0.45, -0.3)):
        m.add(sphere(0.08, (x, -0.05, z)), "Drip")
        m.add(cone(0.075, 0.0, 0.14, (x, -0.05, z + 0.09), verts=12), "Drip")
    # 통 위로 튀는 물
    for x, y, z in ((0.2, 0.15, 1.38), (0.5, -0.1, 1.42), (0.35, 0.25, 1.5)):
        m.add(sphere(0.06, (x, y, z)), "Drip")
    return m


# ================================================================ 저장·미리보기
def export(name, objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_DIR, name + ".blend"))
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
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs)
    print(f"[{name}] 물체 {len(objs)}개, 삼각형 {tris}개")


def setup_render(path, res=480):
    world = bpy.data.worlds.new("w") if not scene.world else scene.world
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.32, 0.36, 0.5, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.7
    scene.view_settings.view_transform = "Standard"
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 24
    scene.cycles.device = "CPU"
    scene.render.resolution_x = res
    scene.render.resolution_y = res
    scene.render.filepath = path
    for loc, energy in (((-3, -4, 5), 4.0), ((4, -2, 2), 1.5), ((0, 5, 3), 2.0)):
        ld = bpy.data.lights.new("sun", "SUN")
        ld.energy = energy
        lo_ = bpy.data.objects.new("sun", ld)
        lo_.rotation_euler = (Vector((0, 0, 0)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        scene.collection.objects.link(lo_)


def bounds(objs):
    lo = Vector((1e9,) * 3)
    hi = Vector((-1e9,) * 3)
    for o in objs:
        for v in o.data.vertices:
            w = o.matrix_world @ v.co
            for i in range(3):
                lo[i] = min(lo[i], w[i])
                hi[i] = max(hi[i], w[i])
    return lo, hi


def camera_for(objs, scale=1.25, side=0.5):
    lo, hi = bounds(objs)
    c = (lo + hi) / 2
    size = max(hi - lo)
    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = size * scale
    cam = bpy.data.objects.new("cam", cam_data)
    cam.location = c + Vector((size * side, -size * 3, size * 0.7))
    cam.rotation_euler = (c - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(cam)
    scene.camera = cam


def render_preview(name, objs):
    setup_render(os.path.join(OUT_DIR, name + "_preview.png"))
    camera_for(objs)
    bpy.ops.render.render(write_still=True)


MAKERS = {
    "FishSmelt": make_smelt,
    "FishOldBoot": make_old_boot,
    "FishSantaSmelt": make_santa_smelt,
    "FishGoldenSmelt": make_golden_smelt,
    "FishGalaxySmelt": make_galaxy_smelt,
}

only = os.environ.get("ONLY")
for name, maker in MAKERS.items():
    if only and name not in only.split(","):
        continue
    clear_scene()
    objs = maker().finish()
    export(name, objs)
    if RENDER:
        render_preview(name, objs)

# 다섯 개를 한 줄로 늘어놓은 미리보기 (확인용)
if RENDER and not only:
    clear_scene()
    allobjs = []
    for k, (name, maker) in enumerate(MAKERS.items()):
        objs = maker().finish()
        lo, hi = bounds(objs)
        size = max(hi - lo)
        for o in objs:
            o.data.transform(Matrix.Translation(-(lo + hi) / 2))
            o.data.transform(Matrix.Scale(2.4 / size, 4))
            o.data.transform(Matrix.Translation((k * 3.0, 0, 0)))
        allobjs += objs
    setup_render(os.path.join(OUT_DIR, "fishing_items_preview.png"), res=480)
    scene.render.resolution_x = 1400
    camera_for(allobjs, scale=1.05, side=0.0)
    bpy.ops.render.render(write_still=True)

with open(os.path.join(OUT_DIR, "fishing_items_colors.json"), "w", encoding="utf-8") as f:
    json.dump(COLORS, f, ensure_ascii=False, indent=1)
print("완료:", OUT_DIR)
