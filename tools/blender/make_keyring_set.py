"""Creator Store에 없던 장식 8개를 만들어 .blend / .fbx / 미리보기 그림으로 저장한다.

  LuckyFish           액막이 명태           실로 감은 마른 명태 + 빨간 술
  TakeLKeycap         L을 가져가 키캡        흰 키캡에 검은 L
  BreadSeullangi      빵 슬랑이             윤기 나는 둥근 빵 (위는 진한 갈색, 아래는 밝은 색)
  DubaiCookieKeyring  두바이 쫀득쿠키 키링    초콜릿 겉면 + 한 입 베어 문 자리의 피스타치오 속
  HanMochi            한정선 찹쌀떡          보라 보자기 + 끈 + "한정선" 꼬리표와 블루베리
  BukangiKeyring      부캉이 키링            세일러 모자를 쓴 파란 상어
  EnterKey            Enter키               넓은 흰 키캡에 "Enter ↵"
  GoldenKeyboard      황금 키보드 줄(띠)      금색 키캡 Q W E R T Y와 금별. 띠에 차례대로 매달린다

모양 기준은 사용자가 준 그림(장식 8개 시안)이다.
색은 색마다 물체를 따로 나눠 둔다(물체 이름 = <id>_<색 이름>, GoldenKeyboard는 <id>_<순번_글자>_<색 이름>).
Roblox에 올린 뒤 tools/deploy/insert_keyring_set.luau가 이름의 색 이름을 보고 MeshPart 색을 칠한다.
색 표는 실행할 때 <폴더>/keyring_set_colors.json 으로도 저장한다.

방향: 앞(글자·얼굴)은 Blender의 -Y(Front 보기)이고 위는 +Z. FBX로 내보내면 Roblox의 Front(-Z), 위(+Y)가 된다.
키링 고리(빨간 끈 + 금색 고리)는 모두 위쪽에 있다.

실행:
  blender -b -P tools/blender/make_keyring_set.py -- <저장할 폴더> [--render]
  (Blender 대신 PyPI의 bpy 모듈로도 된다: python tools/blender/make_keyring_set.py -- <폴더> --render)
출력: <폴더>/<id>.fbx, <id>.blend, (--render면) <id>_preview.png
한글 글꼴: 꼬리표 글자는 나눔고딕 굵게(NanumGothicBold.ttf)를 쓴다. 없으면 HANGUL_FONT를 내 컴퓨터 글꼴 경로로 바꾼다.
"""
import json
import math
import os
import random
import sys

import bpy  # bpy를 먼저 불러야 bmesh가 있다 (PyPI bpy 모듈)
import bmesh
from mathutils import Euler, Matrix, Vector

# ---------------------------------------------------------------- 색 (R, G, B) 0~255
COLORS = {
    "CordRed": (206, 40, 44),       # 키링 빨간 끈
    "RingGold": (226, 178, 70),     # 키링 금색 고리
    "Fish": (206, 160, 86),         # 마른 명태 몸
    "FishDark": (168, 116, 52),     # 명태 지느러미
    "FishEye": (70, 44, 30),        # 명태 X 눈
    "String": (246, 240, 226),      # 명태를 감은 흰 실
    "Tassel": (214, 52, 40),        # 명태 아래 빨간 술
    "KeyWhite": (238, 236, 230),    # 흰 키캡
    "KeyInk": (28, 28, 30),         # 키캡 글자
    "BreadGrad": (255, 255, 255),   # 빵 몸통: 색은 그라데이션 그림(BREAD_GRADIENT)으로. 흰색이라야 그림 색이 그대로 보인다
    "BreadCrust": (176, 88, 30),    # 빵 윗면
    "BreadMid": (212, 128, 52),     # 빵 윗면 가장자리
    "BreadLight": (234, 172, 96),   # 빵 옆 가운데 띠
    "BreadPale": (244, 214, 160),   # 빵 아랫면
    "Choco": (88, 50, 32),          # 쿠키 초콜릿 겉면
    "Pistachio": (150, 176, 68),    # 쿠키 속
    "Kataifi": (222, 184, 92),      # 쿠키 속 바삭한 면
    "Crumb": (176, 196, 80),        # 쿠키 위 피스타치오 조각
    "Cloth": (166, 136, 216),       # 찹쌀떡 보자기
    "ClothLight": (192, 168, 234),  # 보자기 위 주름
    "Rope": (208, 178, 120),        # 보자기 끈
    "Tag": (250, 247, 238),         # 꼬리표 종이
    "TagInk": (52, 40, 64),         # 꼬리표 글자
    "Berry": (58, 70, 150),         # 블루베리
    "SharkBlue": (72, 108, 214),    # 상어 몸
    "SharkBelly": (246, 242, 236),  # 상어 배
    "SharkDark": (40, 60, 140),     # 상어 아가미 선
    "MouthRed": (232, 112, 92),     # 상어 입 안
    "Teeth": (255, 255, 255),       # 상어 이빨·모자
    "EyeBlack": (20, 20, 28),       # 상어 눈
    "Blush": (246, 150, 170),       # 상어 볼
    "HatBlue": (40, 72, 170),       # 모자 띠·닻
    "Gold": (232, 182, 58),         # 황금 키캡·별
    "GoldInk": (110, 70, 18),       # 황금 키캡 글자
}

ROUGH = {"BreadGrad": 0.3, "BreadCrust": 0.25, "BreadMid": 0.25, "BreadLight": 0.3, "Choco": 0.35, "Gold": 0.2, "RingGold": 0.2}
METAL = {"Gold": 0.6, "RingGold": 0.6}

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
RENDER = "--render" in argv
argv = [a for a in argv if not a.startswith("--")]
OUT_DIR = os.path.abspath(argv[0]) if argv else os.path.join(
    os.path.expanduser("~"), "Tree_deco", "assets", "models", "decorations")
os.makedirs(OUT_DIR, exist_ok=True)

LATIN_FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
HANGUL_FONT = "/usr/share/fonts/truetype/nanum/NanumGothicBold.ttf"

rng = random.Random(11)
scene = bpy.context.scene


# ================================================================ 공통 도구
def clear_scene():
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for coll in (bpy.data.meshes, bpy.data.curves, bpy.data.materials, bpy.data.cameras, bpy.data.lights):
        for item in list(coll):
            if item.users == 0:
                coll.remove(item)


# 그라데이션 그림: 색 이름 -> [(위치 0~1, (R, G, B)), ...]. 0이 그림 아래(UV v=0), 1이 위.
# 이 색 이름을 쓰는 물체는 그림을 붙여 FBX에 함께 넣고, 물체마다 UV를 직접 정한다
BREAD_GRADIENT = [  # 빵: v=1 꼭대기(진한 갈색) -> v=0 바닥(밝은 크림색)
    (0.0, (248, 234, 198)), (0.4, (247, 230, 188)), (0.55, (244, 214, 156)), (0.66, (236, 182, 108)),
    (0.78, (218, 142, 64)), (0.9, (194, 110, 40)), (1.0, (176, 90, 30)),
]
GRADIENTS = {"BreadGrad": BREAD_GRADIENT}


def gradient_image(name, stops, h=256):
    img = bpy.data.images.get(name)
    if img:
        return img
    img = bpy.data.images.new(name, 4, h)
    px = []
    for y in range(h):
        t = y / (h - 1)
        for (t0, c0), (t1, c1) in zip(stops, stops[1:]):
            if t0 <= t <= t1:
                k = (t - t0) / (t1 - t0)
                k = k * k * (3 - 2 * k)
                c = [(a + (b - a) * k) / 255 for a, b in zip(c0, c1)]
                break
        px += (c + [1.0]) * 4
    img.pixels = px
    img.filepath_raw = os.path.join(OUT_DIR, name + ".png")
    img.file_format = "PNG"
    img.save()
    return img


def material(color):
    m = bpy.data.materials.get(color)
    if m:
        return m
    m = bpy.data.materials.new(color)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = [c / 255 for c in COLORS[color]] + [1.0]
    if color in GRADIENTS:
        tex = m.node_tree.nodes.new("ShaderNodeTexImage")
        tex.image = gradient_image(color, GRADIENTS[color])
        m.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = ROUGH.get(color, 0.55)
    bsdf.inputs["Metallic"].default_value = METAL.get(color, 0.0)
    return m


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

    def transform(self, matrix):
        for o in self.objects():
            o.data.transform(matrix)

    def bounds(self):
        lo = Vector((1e9, 1e9, 1e9))
        hi = Vector((-1e9, -1e9, -1e9))
        for o in self.objects():
            for v in o.data.vertices:
                for i in range(3):
                    lo[i] = min(lo[i], v.co[i])
                    hi[i] = max(hi[i], v.co[i])
        return lo, hi

    def finish(self, prefix=None):
        """색마다 합쳐 <prefix>_<색> 이름의 물체로 만든다"""
        prefix = prefix or self.name
        out = []
        for color, objs in self.parts.items():
            bpy.ops.object.select_all(action="DESELECT")
            for o in objs:
                o.select_set(True)
            bpy.context.view_layer.objects.active = objs[0]
            if len(objs) > 1:
                bpy.ops.object.join()
            o = bpy.context.view_layer.objects.active
            o.name = f"{prefix}_{color}"
            o.data.name = o.name
            out.append(o)
        return out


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


def active():
    return bpy.context.view_layer.objects.active


def rad(x, y, z):
    return (math.radians(x), math.radians(y), math.radians(z))


def sphere(r, loc, scale=(1, 1, 1), rot=(0, 0, 0), seg=32, rings=16):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=rings, radius=r, location=loc, rotation=rad(*rot), scale=scale)
    return active()


def ico(r, loc, scale=(1, 1, 1), rot=(0, 0, 0), sub=1):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=sub, radius=r, location=loc, rotation=rad(*rot), scale=scale)
    return active()


def cylinder(r, depth, loc, rot=(0, 0, 0), verts=32, scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc, rotation=rad(*rot), scale=scale)
    return active()


def cone(r1, r2, depth, loc, rot=(0, 0, 0), verts=24):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2, depth=depth, location=loc, rotation=rad(*rot))
    return active()


def torus(R, r, loc, rot=(0, 0, 0), major=48, minor=12):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, major_segments=major, minor_segments=minor,
                                     location=loc, rotation=rad(*rot))
    return active()


def box(size, loc, rot=(0, 0, 0), bevel=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rad(*rot), scale=size)
    o = active()
    if bevel > 0:
        o.data.transform(Matrix.Diagonal(Vector(size).to_4d()))
        o.scale = (1, 1, 1)
        m = o.modifiers.new("bevel", "BEVEL")
        m.width = bevel
        m.segments = 4
        m.limit_method = "NONE"
    return o


def from_bmesh(bm, name="part"):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    o = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(o)
    return o


def tube(points, r, closed=False, res=4):
    """점들을 잇는 굵기 r의 관"""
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


def text(s, font, size, depth, loc=(0, 0, 0), rot=(0, 0, 0), align="CENTER", bevel=0.0):
    curve = bpy.data.curves.new("text", "FONT")
    curve.body = s
    curve.font = bpy.data.fonts.load(font, check_existing=True)
    curve.size = size
    curve.extrude = depth / 2
    curve.bevel_depth = bevel
    curve.align_x = align
    curve.align_y = "CENTER"
    o = bpy.data.objects.new("text", curve)
    o.location = loc
    o.rotation_euler = rad(*rot)
    scene.collection.objects.link(o)
    return bake(o)


def smooth_curve(pts, n=8):
    """(r, z) 점들을 Catmull-Rom으로 부드럽게 촘촘히"""
    out = []
    P = [pts[0]] + list(pts) + [pts[-1]]
    for i in range(1, len(P) - 2):
        p0, p1, p2, p3 = (Vector(P[i - 1]), Vector(P[i]), Vector(P[i + 1]), Vector(P[i + 2]))
        for k in range(n):
            t = k / n
            out.append(tuple(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                                    + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3)))
    out.append(tuple(pts[-1]))
    return out


def lathe(profile, color_of=None, segs=64, wobble=None, center=(0, 0, 0)):
    """(r, z) 단면을 Z축으로 돌린 몸통. color_of(z) -> 색 이름(띠 나누기), wobble(theta, z) -> 반지름 배수.
    돌아온 값: {색: 물체}"""
    pts = smooth_curve(profile)
    groups = {}
    for j in range(len(pts) - 1):
        zc = (pts[j][1] + pts[j + 1][1]) / 2
        groups.setdefault(color_of(zc) if color_of else "_", []).append(j)
    result = {}
    cx, cy, cz = center
    for color, rows in groups.items():
        bm = bmesh.new()
        ring = {}

        def v(j, i):
            if (j, i) not in ring:
                th = 2 * math.pi * i / segs
                r, z = pts[j]
                if wobble:
                    r *= wobble(th, z)
                ring[j, i] = bm.verts.new((cx + r * math.sin(th), cy - r * math.cos(th), cz + z))
            return ring[j, i]

        for j in rows:
            for i in range(segs):
                a, b = v(j, i), v(j, (i + 1) % segs)
                c, d = v(j + 1, (i + 1) % segs), v(j + 1, i)
                if pts[j][0] < 1e-6:
                    if a is not d and b is not c:
                        bm.faces.new((a, c, d)) if len({a, c, d}) == 3 else None
                    continue
                try:
                    if pts[j + 1][0] < 1e-6:
                        bm.faces.new((a, b, d))
                    else:
                        bm.faces.new((a, b, c, d))
                except ValueError:
                    pass
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        result[color] = from_bmesh(bm, "lathe")
    return result


def loft(sections, color_of, segs=40, cap=True):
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
    if cap:
        for j, sign in ((0, -1), (len(secs) - 1, 1)):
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


def keycap(W, D, H, top_w, top_d, dish=0.06, skew=0.0, round_r=0.08):
    """키캡: 바닥 W×D, 높이 H, 윗면 top_w×top_d. 윗면이 +Z. skew는 윗면을 뒤(+Y)로 미는 정도.
    윗면 가운데가 dish만큼 오목하다. 돌아온 값: (물체, 윗면 높이)"""
    bm = bmesh.new()
    n = 10
    rows = []
    for k in range(n + 1):
        t = k / n
        e = math.sin(t * math.pi / 2)  # 위로 갈수록 빨리 좁아지게 (옆면이 살짝 둥글다)
        w = W + (top_w - W) * e
        d = D + (top_d - D) * e
        rows.append((w, d, H * t, skew * t))
    # 각 높이의 둥근 모서리 사각형
    def rect(w, d, z, yoff, r):
        pts = []
        for cx, cy, a0 in ((w / 2 - r, d / 2 - r, 0), (-w / 2 + r, d / 2 - r, 90), (-w / 2 + r, -d / 2 + r, 180), (w / 2 - r, -d / 2 + r, 270)):
            for s in range(5):
                a = math.radians(a0 + s * 22.5)
                pts.append((cx + r * math.cos(a), cy + r * math.sin(a) + yoff, z))
        return pts
    layers = [[bm.verts.new(p) for p in rect(w, d, z, y, round_r)] for w, d, z, y in rows]
    m = len(layers[0])
    for j in range(len(layers) - 1):
        for i in range(m):
            bm.faces.new((layers[j][i], layers[j][(i + 1) % m], layers[j + 1][(i + 1) % m], layers[j + 1][i]))
    bm.faces.new(list(reversed(layers[0])))
    # 윗면: 가운데가 오목한 그물
    top = layers[-1]
    c = bm.verts.new((0, skew, H - dish))
    ring2 = []
    for p in top:
        q = p.co.lerp(Vector((0, skew, H)), 0.5)
        q.z = H - dish * 0.75
        ring2.append(bm.verts.new(q))
    for i in range(m):
        bm.faces.new((top[i], top[(i + 1) % m], ring2[(i + 1) % m], ring2[i]))
        bm.faces.new((ring2[i], ring2[(i + 1) % m], c))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = from_bmesh(bm, "keycap")
    return o, H - dish * 0.5


KEYRING_RING = False  # True면 모든 장식 위에 키링 고리(빨간 끈 + 금색 고리)를 단다. 지금은 빼 둔다


def hanger(m, top, ring_r=0.16, gold="RingGold", cord="CordRed", cord_len=0.28):
    """키링 고리: 물체 꼭대기(top)에서 빨간 끈이 올라가 금색 고리에 걸리고, 고리 위로 빨간 끈 고리가 있다"""
    if not KEYRING_RING:
        return
    x, y, z = top
    m.add(cylinder(0.035, cord_len, (x, y, z + cord_len / 2 - 0.02), verts=12), cord)
    m.add(sphere(0.07, (x, y, z + cord_len - 0.02), seg=16, rings=8), cord)
    rz = z + cord_len + ring_r - 0.02
    m.add(torus(ring_r, 0.04, (x, y, rz), rot=(90, 0, 0), major=40, minor=10), gold)
    m.add(torus(0.13, 0.03, (x, y, rz + ring_r + 0.1), rot=(0, 90, 0), major=32, minor=8), cord)


def surface_point(objs, origin, direction):
    """물체들 겉면에서 origin + t*direction 이 처음 닿는 점 (없으면 None)"""
    best = None
    dg = bpy.context.evaluated_depsgraph_get()
    for o in objs:
        ok, loc, normal, _ = o.ray_cast(origin, direction)
        if ok and (best is None or (loc - origin).length < (best[0] - origin).length):
            best = (loc, normal)
    return best


# ================================================================ 1. 액막이 명태
def make_lucky_fish():
    m = Model("LuckyFish")
    # 몸: 왼쪽(-X)이 머리
    prof = [(-1.45, 0.04, 0.06, 0.0), (-1.38, 0.13, 0.17, 0.0), (-1.2, 0.22, 0.29, 0.02), (-0.9, 0.29, 0.37, 0.03),
            (-0.5, 0.32, 0.4, 0.03), (0.0, 0.3, 0.37, 0.02), (0.5, 0.23, 0.28, 0.0), (0.95, 0.13, 0.15, 0.0),
            (1.2, 0.07, 0.08, 0.0)]
    secs = []
    for i in range(len(prof) - 1):
        for k in range(4):
            t = k / 4
            secs.append(tuple(a + (b - a) * t for a, b in zip(prof[i], prof[i + 1])))
    secs.append(prof[-1])
    for color, o in loft(secs, lambda x, th: "Fish").items():
        m.add(o, color)
    # 꼬리 (갈라진 지느러미)
    m.add(slab([(1.12, 0.0), (1.5, 0.42), (1.62, 0.36), (1.45, 0.02), (1.62, -0.33), (1.5, -0.38)], 0.05, bevel=0.015), "FishDark")
    # 등·배 지느러미
    m.add(slab([(-0.3, 0.36), (0.05, 0.52), (0.35, 0.3), (0.1, 0.3)], 0.04, bevel=0.01), "FishDark")
    m.add(slab([(0.45, 0.25), (0.7, 0.36), (0.85, 0.16)], 0.035), "FishDark")
    m.add(slab([(0.1, -0.33), (0.4, -0.45), (0.55, -0.24)], 0.035), "FishDark")
    m.add(slab([(0.6, -0.2), (0.85, -0.3), (0.92, -0.12)], 0.03), "FishDark")
    # 아가미 선
    for side in (-1, 1):
        pts = [(-0.95 + 0.06 * math.sin(t / 8 * math.pi), side * (0.3 - 0.05 * abs(t - 4) / 4), 0.28 - t * 0.075) for t in range(9)]
        m.add(tube(pts, 0.018), "FishDark")
    # X 눈 (앞뒤 양쪽)
    for side in (-1, 1):
        for ang in (45, -45):
            m.add(box((0.17, 0.03, 0.035), (-1.12, side * 0.215, 0.08), rot=(0, ang, side * 22), bevel=0.01), "FishEye")
    # 흰 실: 몸을 비스듬히 감는다 (X 무늬가 되게 번갈아 기울임)
    def body_r(x):
        for (x0, ry0, rz0, z0), (x1, ry1, rz1, z1) in zip(prof, prof[1:]):
            if x0 <= x <= x1:
                t = (x - x0) / (x1 - x0)
                return ry0 + (ry1 - ry0) * t, rz0 + (rz1 - rz0) * t, z0 + (z1 - z0) * t
        return 0.1, 0.1, 0
    for i, x in enumerate([-0.72, -0.42, -0.12, 0.18, 0.46, 0.72]):
        tilt = 0.32 if i % 2 == 0 else -0.32
        pts = []
        for k in range(48):
            th = 2 * math.pi * k / 48
            xx = x + tilt * math.sin(th)
            ry, rz, zc = body_r(xx)
            pts.append((xx, -(ry + 0.025) * math.cos(th), zc + (rz + 0.025) * math.sin(th)))
        m.add(tube(pts, 0.028, closed=True, res=3), "String")
    # 빨간 술 (배 아래)
    m.add(cylinder(0.03, 0.22, (-0.2, 0, -0.5), verts=10), "Tassel")
    m.add(sphere(0.07, (-0.2, 0, -0.63), seg=16, rings=8), "Tassel")
    m.add(cylinder(0.075, 0.07, (-0.2, 0, -0.71), verts=20), "RingGold")
    for k in range(14):
        a = 2 * math.pi * k / 14
        m.add(cylinder(0.022, 0.34, (-0.2 + 0.055 * math.cos(a), 0.055 * math.sin(a), -0.9),
                       rot=(math.degrees(0.12 * math.sin(a)), math.degrees(-0.12 * math.cos(a)), 0), verts=6), "Tassel")
    hanger(m, (-0.2, 0, 0.42))
    return m


# ================================================================ 2·7·8. 키캡
def keycap_model(name, W, D, H, label, font, size, cap_color, ink_color, label_offset=(0, 0), tilt=12, ring=True,
                 ink_depth=0.04, prefix=None):
    m = Model(name)
    cap, top_z = keycap(W, D, H, W - 0.32, D - 0.38, skew=0.06)
    m.add(cap, cap_color, smooth=False)
    t = text(label, font, size, ink_depth, loc=(label_offset[0], 0.06 + label_offset[1], top_z + 0.005))
    m.add(t, ink_color, smooth=False)
    # 윗면이 앞(-Y)을 보게 세우고 살짝 뒤로 젖힌다
    m.transform(Matrix.Rotation(math.radians(90 - tilt), 4, "X"))
    lo, hi = m.bounds()
    m.transform(Matrix.Translation((-(lo.x + hi.x) / 2, 0, -(lo.z + hi.z) / 2)))
    lo, hi = m.bounds()
    if ring:
        hanger(m, (0, (lo.y + hi.y) / 2 + 0.1, hi.z - 0.04))
    return m


def make_take_l():
    return keycap_model("TakeLKeycap", 1.7, 1.7, 0.95, "L", LATIN_FONT, 1.0, "KeyWhite", "KeyInk")


def make_enter():
    return keycap_model("EnterKey", 2.9, 1.5, 0.95, "Enter \u21b5", LATIN_FONT, 0.5, "KeyWhite", "KeyInk")


def make_golden_keyboard():
    """띠에 차례대로 매달 모델 7개: 금색 키캡 Q W E R T Y와 금별"""
    models = []
    for i, ch in enumerate("QWERTY"):
        mm = keycap_model("GoldenKeyboard", 1.3, 1.3, 0.8, ch, LATIN_FONT, 0.72, "Gold", "GoldInk", tilt=8, ring=False,
                          ink_depth=0.05)
        lo, hi = mm.bounds()
        if KEYRING_RING:
            mm.add(torus(0.13, 0.035, (0, (lo.y + hi.y) / 2 + 0.1, hi.z + 0.1), rot=(90, 0, 0), major=32, minor=8), "Gold")
        mm.transform(Matrix.Translation((i * 1.8, 0, 0)))
        models.append((f"{i + 1}{ch}", mm))
    # 별
    star = Model("GoldenKeyboard")
    pts = []
    for k in range(10):
        a = math.pi / 2 + k * math.pi / 5
        r = 0.7 if k % 2 == 0 else 0.3
        pts.append((r * math.cos(a), r * math.sin(a)))
    star.add(slab(pts, 0.22, bevel=0.06), "Gold")
    if KEYRING_RING:
        star.add(torus(0.12, 0.035, (0, 0, 0.82), rot=(90, 0, 0), major=32, minor=8), "Gold")
    star.transform(Matrix.Translation((6 * 1.8, 0, 0)))
    models.append(("7Star", star))
    return models


# ================================================================ 3. 빵 슬랑이
def make_bread():
    """둥근 빵: 꼭대기는 진한 갈색, 아래로 갈수록 크림색으로 부드럽게 바뀐다(그라데이션 그림)"""
    m = Model("BreadSeullangi")
    prof = [(0, 0), (0.7, 0.01), (0.97, 0.12), (1.12, 0.36), (1.15, 0.6), (1.09, 0.92), (0.93, 1.24), (0.66, 1.49),
            (0.33, 1.62), (0.0, 1.66)]
    body = lathe(prof, segs=72, wobble=lambda th, z: 1 + 0.012 * math.sin(th * 3 + 0.5))["_"]
    # UV: 꼭대기에서 잰 각도로 v를 정한다 (꼭대기 1 -> 바닥 0). 꼭대기 가운데가 가장 진하고 둥글게 퍼진다
    me = body.data
    uv = me.uv_layers.new(name="UVMap")
    mid = Vector((0, 0, 0.72))
    for loop in me.loops:
        co = me.vertices[loop.vertex_index].co
        d = co - mid
        ang = math.acos(max(-1, min(1, d.normalized().z))) if d.length > 1e-6 else 0
        uv.data[loop.index].uv = (0.5, max(0.0, min(1.0, 1 - ang / math.pi)))
    m.add(body, "BreadGrad")
    m.transform(Matrix.Translation((0, 0, -1.03)))
    if not KEYRING_RING:
        return m
    # 꼭대기 금색 고리 받침 + 고리 + 빨간 끈
    m.add(cylinder(0.1, 0.12, (0, 0, 0.66), verts=24), "RingGold")
    m.add(box((0.12, 0.12, 0.1), (0, 0, 0.75), bevel=0.02), "RingGold")
    m.add(torus(0.17, 0.045, (0, 0, 0.98), rot=(90, 0, 0), major=40, minor=10), "RingGold")
    m.add(sphere(0.08, (0, 0, 1.2), seg=16, rings=8), "CordRed")
    m.add(torus(0.13, 0.032, (0, 0, 1.37), rot=(0, 90, 0), major=32, minor=8), "CordRed")
    m.add(cylinder(0.035, 0.2, (0, 0, 1.12), verts=12), "CordRed")
    return m


# ================================================================ 4. 두바이 쫀득쿠키
def make_dubai_cookie():
    m = Model("DubaiCookieKeyring")
    prof = [(0, 0), (0.95, 0), (1.12, 0.12), (1.16, 0.42), (1.02, 0.78), (0.72, 1.02), (0.36, 1.12), (0, 1.14)]
    coat = lathe(prof, wobble=lambda th, z: 1 + 0.03 * math.sin(th * 5 + z * 3) + 0.02 * math.sin(th * 9))["_"]
    # 한 입 베어 문 자리 (앞 오른쪽)
    bite_c = Vector((0.78, -0.72, 0.62))
    bite_r = 0.62
    cutter = sphere(bite_r, bite_c, seg=48, rings=24)
    mod = coat.modifiers.new("bite", "BOOLEAN")
    mod.operation = "DIFFERENCE"
    mod.object = cutter
    mod.solver = "EXACT"
    coat = bake(coat)
    bpy.data.objects.remove(cutter, do_unlink=True)
    # 잘린 면(베어 문 자리)만 떼어 피스타치오 속으로
    bm = bmesh.new()
    bm.from_mesh(coat.data)
    inner = [f for f in bm.faces if abs((f.calc_center_median() - bite_c).length - bite_r) < 0.02]
    bm_in = bmesh.new()
    vmap = {}
    for f in inner:
        vs = []
        for v in f.verts:
            if v.index not in vmap:
                vmap[v.index] = bm_in.verts.new(v.co)
            vs.append(vmap[v.index])
        try:
            bm_in.faces.new(vs)
        except ValueError:
            pass
    bmesh.ops.delete(bm, geom=inner, context="FACES")
    bm.to_mesh(coat.data)
    bm.free()
    m.add(coat, "Choco")
    filling = from_bmesh(bm_in, "filling")
    m.add(filling, "Pistachio")
    # 속의 바삭한 면 가닥: 베어 문 자리 안쪽에 짧은 금색 가닥
    count = 0
    tries = 0
    while count < 60 and tries < 2000:
        tries += 1
        d = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)))
        if d.length < 0.1:
            continue
        d.normalize()
        p = bite_c + d * bite_r
        # 원래 쿠키 안쪽이고 겉면에서 조금 들어간 곳만
        r_xy = math.hypot(p.x, p.y)
        if not (0.05 < p.z < 1.05) or r_xy > 1.0 or (bite_c - Vector((0, 0, 0.55))).dot(d) > 0:
            continue
        L = rng.uniform(0.1, 0.22)
        a = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))).normalized()
        a = (a - d * a.dot(d)).normalized()
        m.add(tube([p - a * L / 2 + d * 0.005, p + a * L / 2 + d * 0.005], 0.018, res=1), "Kataifi")
        count += 1
    # 위의 피스타치오 조각
    count = 0
    tries = 0
    while count < 26 and tries < 1000:
        tries += 1
        a = rng.uniform(0, 2 * math.pi)
        r = rng.uniform(0, 0.95) ** 0.6
        x, y = r * math.cos(a), r * math.sin(a)
        hit = surface_point([coat], Vector((x, y, 3)), Vector((0, 0, -1)))
        if not hit or hit[0].z < 0.45 or (hit[0] - bite_c).length < bite_r + 0.1:
            continue
        s = rng.uniform(0.06, 0.11)
        m.add(ico(s, hit[0] + hit[1] * s * 0.3, scale=(rng.uniform(1, 1.6), rng.uniform(0.8, 1.3), rng.uniform(0.6, 0.9)),
                  rot=(rng.uniform(0, 90), rng.uniform(0, 90), rng.uniform(0, 180))), "Crumb", smooth=False)
        count += 1
    m.transform(Matrix.Translation((0, 0, -0.57)))
    hanger(m, (0, 0, 0.53))
    return m


# ================================================================ 5. 한정선 찹쌀떡
def make_han_mochi():
    m = Model("HanMochi")
    # 보자기 아래 (떡이 든 둥근 부분), 천 주름이 살짝 있다
    sack = [(0, 0), (0.62, 0.02), (0.98, 0.22), (1.08, 0.52), (0.94, 0.86), (0.55, 1.12), (0.26, 1.24)]
    for color, o in lathe(sack, wobble=lambda th, z: 1 + 0.035 * math.sin(th * 7) * min(1, z)).items():
        m.add(o, "Cloth")
    # 묶은 위쪽 주름 (위로 갈수록 펼쳐지고 끝이 물결친다)
    top = [(0.2, 1.22), (0.24, 1.38), (0.42, 1.6), (0.6, 1.76), (0.66, 1.8)]
    o = lathe(top, wobble=lambda th, z: 1 + 0.22 * max(0, z - 1.35) * math.sin(th * 6))["_"]
    sol = o.modifiers.new("thick", "SOLIDIFY")
    sol.thickness = 0.04
    m.add(o, "ClothLight")
    m.add(sphere(0.3, (0, 0, 1.45), scale=(1, 1, 0.9)), "ClothLight")
    # 끈 두 바퀴 + 매듭
    m.add(torus(0.25, 0.055, (0, 0, 1.26), major=40, minor=10), "Rope")
    m.add(torus(0.24, 0.05, (0, 0, 1.36), major=40, minor=10), "Rope")
    m.add(sphere(0.09, (0.06, -0.24, 1.3), scale=(1.2, 0.8, 1)), "Rope")
    # 꼬리표: 끈에서 늘어진 종이, 앞(-Y)에 비스듬히
    tag_c = Vector((0.32, -1.14, 0.5))
    tag = box((0.66, 0.04, 1.0), (0, 0, 0), bevel=0.07)
    tag = bake(tag)
    rot = Matrix.Rotation(math.radians(-12), 4, "Y") @ Matrix.Rotation(math.radians(-8), 4, "X")
    tag.data.transform(Matrix.Translation(tag_c) @ rot)
    m.add(tag, "Tag", smooth=False)
    front = -0.03
    for k, ch in enumerate("한정선"):
        t = text(ch, HANGUL_FONT, 0.25, 0.02, loc=(0.1, front, 0.3 - k * 0.25), rot=(90, 0, 0))
        t.data.transform(Matrix.Translation(tag_c) @ rot)
        m.add(t, "TagInk", smooth=False)
    for dx, dz in ((-0.17, -0.22), (-0.07, -0.3), (-0.19, -0.35)):
        b = sphere(0.065, (dx, front - 0.02, dz), seg=16, rings=8)
        b = bake(b)
        b.data.transform(Matrix.Translation(tag_c) @ rot)
        m.add(b, "Berry")
    hole = (rot @ Vector((0, 0, 0.43))) + tag_c
    m.add(tube([(0.06, -0.27, 1.28), (0.25, -0.62, 1.1), (hole.x, hole.y, hole.z)], 0.018), "Rope")
    m.transform(Matrix.Translation((0, 0, -0.9)))
    hanger(m, (0, 0, 0.88))
    return m


# ================================================================ 6. 부캉이 (세일러 모자 상어)
def make_bukangi():
    """통통한 파란 상어: 크게 웃으며 벌린 입, 작은 까만 눈, 분홍 볼, 남색 아가미 선 3개, 세일러 모자.
    머리는 왼쪽(-X), 옆면이 앞(-Y)을 본다"""
    m = Model("BukangiKeyring")
    prof = [(-1.1, 0.1, 0.12, -0.04), (-1.02, 0.45, 0.5, 0.0), (-0.86, 0.66, 0.72, 0.02), (-0.6, 0.78, 0.84, 0.03),
            (-0.3, 0.8, 0.86, 0.03), (0.0, 0.72, 0.76, 0.04), (0.25, 0.55, 0.56, 0.06), (0.45, 0.36, 0.36, 0.08),
            (0.62, 0.2, 0.2, 0.1), (0.72, 0.12, 0.12, 0.12)]
    secs = []
    for i in range(len(prof) - 1):
        for k in range(6):
            t = k / 6
            secs.append(tuple(a + (b - a) * t for a, b in zip(prof[i], prof[i + 1])))
    secs.append(prof[-1])

    def at(x):
        for p0, p1 in zip(prof, prof[1:]):
            if p0[0] <= x <= p1[0]:
                t = (x - p0[0]) / (p1[0] - p0[0])
                return tuple(a + (b - a) * t for a, b in zip(p0, p1))
        return prof[0] if x < prof[0][0] else prof[-1]

    def surf_y(x, z, side=-1, lift=0.0):
        _, ry, rz, zc = at(x)
        s_ = max(-0.99, min(0.99, (z - zc) / rz))
        return side * (ry * math.sqrt(1 - s_ * s_) + lift)

    def col(x, th):
        s_ = math.sin(th)
        edge = -0.12 - 0.35 * max(0.0, x)  # 배 경계: 꼬리 쪽으로 갈수록 아래로
        if x < -0.55:
            edge = 0.02
        return "SharkBelly" if s_ < edge else "SharkBlue"

    body = loft(secs, lambda x, th: "_", segs=56)["_"]
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(body.data)
    bm.free()
    # 입: 머리 앞쪽 아래를 크게 파낸다. 파낸 면은 입 안 색
    mouth_c = Vector((-0.98, -0.5, -0.13))
    mouth_r = (0.66, 0.42, 0.25)
    rot_z = Matrix.Rotation(math.radians(-14), 4, "Z")
    mouth_m = Matrix.Translation(mouth_c) @ rot_z @ Matrix.Diagonal((*mouth_r, 1))
    cutter = sphere(1.0, (0, 0, 0), seg=48, rings=24)
    cutter = bake(cutter)
    cutter.data.transform(mouth_m)
    mod = body.modifiers.new("mouth", "BOOLEAN")
    mod.operation = "DIFFERENCE"
    mod.object = cutter
    mod.solver = "EXACT"
    body = bake(body)
    bpy.data.objects.remove(cutter, do_unlink=True)
    inv = mouth_m.inverted()
    # 면마다 색을 정해 색별 물체로 나눈다
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bm.verts.ensure_lookup_table()
    groups = {}
    for f in bm.faces:
        c = f.calc_center_median()
        if abs((inv @ c).length - 1) < 0.03:
            name = "MouthRed"
        else:
            _, ry, rz, zc = at(c.x)
            name = col(c.x, math.atan2((c.z - zc) / rz, -c.y / ry))
        groups.setdefault(name, []).append(f)
    mouth_v = {v.index for f in groups.get("MouthRed", []) for v in f.verts}
    skin_v = {v.index for n, fs in groups.items() if n != "MouthRed" for f in fs for v in f.verts}
    rim = [bm.verts[i].co.copy() for i in (mouth_v & skin_v)] if hasattr(bm.verts, "__getitem__") else []
    for name, faces in groups.items():
        out = bmesh.new()
        vmap = {}
        for f in faces:
            vs = []
            for v in f.verts:
                if v.index not in vmap:
                    vmap[v.index] = out.verts.new(v.co)
                vs.append(vmap[v.index])
            try:
                out.faces.new(vs)
            except ValueError:
                pass
        m.add(from_bmesh(out, name), name)
    bm.free()
    bpy.data.objects.remove(body, do_unlink=True)

    # 이빨: 입술(입 안과 겉면이 만나는 선)을 따라 흰 세모를 일정 간격으로. 위는 아래로, 아래는 위로 향한다
    placed = []
    for p in sorted(rim, key=lambda v: (v.x, v.y)):
        local = inv @ p
        if p.x > -0.42 or abs(local.z) < 0.25:
            continue  # 입꼬리 끝과 입 양 옆 모서리는 빼고
        if placed and min((p - q).length for q in placed) < 0.17:
            continue
        placed.append(p)
        upper = local.z > 0
        toward = (mouth_c - p)
        toward.z = 0
        base = p + toward.normalized() * 0.03
        c = cone(0.07, 0.0, 0.15, (base.x, base.y, base.z + (-0.06 if upper else 0.06)), rot=(180 if upper else 0, 0, 0), verts=8)
        m.add(c, "Teeth", smooth=False)

    # 눈(까맣고 반짝), 볼, 아가미 선
    for side in (-1, 1):
        ex, ez = -0.6, 0.24
        m.add(sphere(0.1, (ex, surf_y(ex, ez, side, -0.02), ez), scale=(0.95, 0.55, 1.15)), "EyeBlack")
        m.add(sphere(0.032, (ex - 0.03, surf_y(ex, ez, side, 0.03), ez + 0.05), seg=12, rings=6), "Teeth")
        bx, bz = -0.36, 0.0
        m.add(sphere(0.11, (bx, surf_y(bx, bz, side, -0.025), bz), scale=(1.35, 0.3, 0.75)), "Blush")
        for k in range(3):
            gx = 0.02 + k * 0.11
            pts = []
            for t in range(7):
                z = 0.12 - t * 0.06
                x = gx + 0.03 * math.sin(t / 6 * math.pi)
                pts.append((x, surf_y(x, z, side, 0.012), z))
            m.add(tube(pts, 0.022), "SharkDark")
    # 등지느러미, 꼬리, 가슴지느러미(아래 작은 발)
    m.add(slab([(-0.18, 0.72), (0.06, 1.06), (0.17, 1.06), (0.26, 0.98), (0.3, 0.6)], 0.12, bevel=0.05), "SharkBlue")
    m.add(slab([(0.62, 0.12), (0.88, 0.56), (1.12, 0.8), (1.2, 0.72), (1.1, 0.36), (1.0, 0.12), (1.12, -0.18),
                (1.04, -0.28), (0.72, -0.02)], 0.16, bevel=0.06), "SharkBlue")
    for side in (-1, 1):
        fin = sphere(0.2, (0, 0, 0), scale=(1.2, 0.5, 0.55))
        fin = bake(fin)
        fin.data.transform(Matrix.Translation((-0.38, side * 0.34, -0.74)) @ Matrix.Rotation(math.radians(side * 20), 4, "X"))
        m.add(fin, "SharkBelly")
    m.add(sphere(0.16, (0.12, -0.52, -0.42), scale=(1.4, 0.45, 0.6), rot=(20, -25, 0)), "SharkBlue")
    # 세일러 모자 (흰 모자, 남색 띠, 앞에 남색 닻)
    hat = Model("hat")
    hp = [(0.0, 0.0), (0.46, 0.0), (0.5, 0.14), (0.5, 0.36), (0.44, 0.44), (0.0, 0.46)]
    for color, o in lathe(hp).items():
        hat.add(o, "Teeth")
    hat.add(torus(0.5, 0.075, (0, 0, 0.02), major=56, minor=12), "Teeth")
    hat.add(cylinder(0.505, 0.1, (0, 0, 0.12), verts=56), "HatBlue")
    s_ = 0.92
    ay = -0.505
    hat.add(tube([(0, ay, 0.4), (0, ay - 0.01, 0.2)], 0.024), "HatBlue")
    hat.add(tube([(-0.08, ay, 0.34), (0.08, ay, 0.34)], 0.022), "HatBlue")
    hat.add(tube([(-0.12, ay + 0.01, 0.27), (-0.06, ay - 0.005, 0.21), (0.0, ay - 0.01, 0.2), (0.06, ay - 0.005, 0.21),
                  (0.12, ay + 0.01, 0.27)], 0.022), "HatBlue")
    hat.add(torus(0.04, 0.014, (0, ay, 0.43), rot=(90, 0, 0), major=16, minor=6), "HatBlue")
    hat_c = Vector((-0.42, 0.0, 0.62))
    hat.transform(Matrix.Translation(hat_c) @ Matrix.Rotation(math.radians(-12), 4, "Y") @ Matrix.Diagonal((s_, s_, s_, 1)))
    for color, objs in hat.parts.items():
        m.parts.setdefault(color, []).extend(objs)
    lo, hi = m.bounds()
    m.transform(Matrix.Translation((0, 0, -(lo.z + hi.z) / 2)))
    lo, hi = m.bounds()
    hanger(m, (-0.36, 0, hi.z - 0.03))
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
        path_mode="COPY",
        embed_textures=True,  # 그라데이션 그림을 FBX 안에 넣는다 (Roblox가 MeshPart 텍스처로 쓴다)
        object_types={"MESH"},
    )
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs)
    print(f"[{name}] 물체 {len(objs)}개, 삼각형 {tris}개")


def render_preview(name, objs):
    lo = Vector((1e9,) * 3)
    hi = Vector((-1e9,) * 3)
    for o in objs:
        for v in o.data.vertices:
            for i in range(3):
                lo[i] = min(lo[i], v.co[i])
                hi[i] = max(hi[i], v.co[i])
    c = (lo + hi) / 2
    size = max(hi - lo)
    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = size * 1.25
    cam = bpy.data.objects.new("cam", cam_data)
    # 정면에서 살짝 오른쪽 위
    cam.location = c + Vector((size * 0.9, -size * 3, size * 0.8))
    cam.rotation_euler = (c - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(cam)
    scene.camera = cam
    for loc, energy in (((-3, -4, 5), 4.0), ((4, -2, 2), 1.5), ((0, 5, 3), 2.0)):
        ld = bpy.data.lights.new("sun", "SUN")
        ld.energy = energy
        lo_ = bpy.data.objects.new("sun", ld)
        lo_.rotation_euler = (Vector((0, 0, 0)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        scene.collection.objects.link(lo_)
    world = bpy.data.worlds.new("w") if not scene.world else scene.world
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.35, 0.3, 0.42, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.6
    scene.view_settings.view_transform = "Standard"  # Roblox처럼 색을 그대로 보이게
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 24
    scene.cycles.device = "CPU"
    scene.render.resolution_x = 480
    scene.render.resolution_y = 480
    scene.render.filepath = os.path.join(OUT_DIR, name + "_preview.png")
    bpy.ops.render.render(write_still=True)


def build(name, maker):
    clear_scene()
    result = maker()
    if isinstance(result, list):  # 띠: 모델 여러 개를 한 파일로
        objs = []
        for sub, mm in result:
            objs += mm.finish(f"{name}_{sub}")
    else:
        objs = result.finish()
    export(name, objs)
    if RENDER:
        render_preview(name, objs)


MAKERS = {
    "LuckyFish": make_lucky_fish,
    "TakeLKeycap": make_take_l,
    "BreadSeullangi": make_bread,
    "DubaiCookieKeyring": make_dubai_cookie,
    "HanMochi": make_han_mochi,
    "BukangiKeyring": make_bukangi,
    "EnterKey": make_enter,
    "GoldenKeyboard": make_golden_keyboard,
}

only = os.environ.get("ONLY")
for name, maker in MAKERS.items():
    if only and name not in only.split(","):
        continue
    build(name, maker)

with open(os.path.join(OUT_DIR, "keyring_set_colors.json"), "w", encoding="utf-8") as f:
    json.dump(COLORS, f, ensure_ascii=False, indent=1)
print("완료:", OUT_DIR)
