"""포장마차 빙어 요리 네 가지를 텍스처를 입힌 3D 모델로 만든다 (판매대 위에 나오는 음식).

  FriedSmelt        빙어튀김: 대나무 바구니에 체크무늬 종이를 깔고 튀김옷이 울퉁불퉁한 빙어튀김, 간장 종지·레몬
  SmeltSkewer       빙어꼬치: 하얀 긴 접시 위 꼬치에 꿴 빙어 세 마리, 데리야키 양념·석쇠 자국·깨, 쪽파
  SmeltStew         빙어탕: 나무 받침 위 뚝배기, 빨간 국물(기름 방울), 두부·대파·고추·쑥갓, 빙어 세 마리
  GoldenFriedSmelt  황금 빙어튀김: 검은 접시(금테) 위 반짝이는 황금 튀김옷 빙어 세 마리, 금박

모델 하나 = 물체 넷: <요리 id>_Base(그릇·곁들이), <요리 id>_Bite1~3(한 입마다 하나씩 없어지는 조각).
네 물체가 텍스처 한 장(<요리 id>.png, 1024)을 같이 쓴다: 절차적 재질(노이즈·보로노이·물결)로 색을 칠하고
UV를 한 장에 펼쳐 Cycles로 색(Diffuse color)과 그늘(AO)을 구워 곱한다.

단위는 스터드. 바닥 가운데가 원점(z = 0), 앞(손님 쪽)이 Blender -Y → Roblox -Z.
Roblox가 FBX를 들일 때 크기를 바꾸므로 FoodDishes_sizes.json에 Base의 원래 크기(Roblox 축)를 적어 두고
tools/deploy/insert_food_models.luau가 그 크기로 되돌린다.

실행:
  python tools/blender/make_smelt_dishes.py -- <저장할 폴더> [--render] [<요리 id> ...]
출력: <id>.fbx, <id>.png, <id>.blend, FoodDishes_sizes.json, (--render면) <id>_preview.png
"""
import json
import math
import os
import random
import sys

import bpy  # bpy를 먼저 불러야 bmesh가 있다
import bmesh
import numpy as np
from mathutils import Matrix, Vector

TEX = 1024
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
RENDER = "--render" in argv
argv = [a for a in argv if not a.startswith("--")]
OUT_DIR = os.path.abspath(argv[0]) if argv else os.path.join(os.path.dirname(__file__), "..", "..", "assets", "models", "food")
ONLY = argv[1:]
os.makedirs(OUT_DIR, exist_ok=True)
scene = bpy.context.scene


# ================================================================ 도구
def clear_scene():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for coll in (bpy.data.meshes, bpy.data.materials, bpy.data.images, bpy.data.textures, bpy.data.curves):
        for d in list(coll):
            coll.remove(d)


def active():
    return bpy.context.view_layer.objects.active


def lin(r, g, b):
    """0~255 sRGB 색을 Blender 선형 색으로"""
    def f(c):
        c = c / 255
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (f(r), f(g), f(b), 1.0)


def bake_obj(obj):
    """물체의 위치·회전·크기와 수정자를 메시에 굳힌다"""
    if obj.type != "MESH":
        dg = bpy.context.evaluated_depsgraph_get()
        mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(dg))
        new = bpy.data.objects.new(obj.name, mesh)
        new.matrix_world = obj.matrix_world
        scene.collection.objects.link(new)
        bpy.data.objects.remove(obj, do_unlink=True)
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


def from_bmesh(bm, name="part"):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    o = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(o)
    return o


def sphere(r, loc, scale=(1, 1, 1), seg=16, rings=8):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=rings, radius=r, location=(0, 0, 0))
    o = active()
    o.data.transform(Matrix.Diagonal(Vector(scale).to_4d()))
    o.data.transform(Matrix.Translation(loc))
    return o


def cylinder(r, depth, loc, rot=None, verts=24, r2=None):
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=(0, 0, 0))
    else:
        bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r, radius2=r2, depth=depth, location=(0, 0, 0))
    o = active()
    if rot is not None:
        o.data.transform(rot)
    o.data.transform(Matrix.Translation(loc))
    return o


def torus(R, r, loc, major=32, minor=8, rot=None):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, major_segments=major, minor_segments=minor, location=(0, 0, 0))
    o = active()
    if rot is not None:
        o.data.transform(rot)
    o.data.transform(Matrix.Translation(loc))
    return o


def box(size, loc, bevel=0.0, segs=2, rot=None):
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, 0))
    o = active()
    o.data.transform(Matrix.Diagonal(Vector(size).to_4d()))
    if bevel > 0:
        m = o.modifiers.new("bevel", "BEVEL")
        m.width = bevel
        m.segments = segs
        m.limit_method = "NONE"
        o = bake_obj(o)
    if rot is not None:
        o.data.transform(rot)
    o.data.transform(Matrix.Translation(loc))
    return o


def tube(points, r, res=2):
    curve = bpy.data.curves.new("tube", "CURVE")
    curve.dimensions = "3D"
    curve.bevel_depth = r
    curve.bevel_resolution = res
    curve.use_fill_caps = True
    sp = curve.splines.new("POLY")
    sp.points.add(len(points) - 1)
    for i, p in enumerate(points):
        sp.points[i].co = (p[0], p[1], p[2], 1.0)
    o = bpy.data.objects.new("tube", curve)
    scene.collection.objects.link(o)
    return bake_obj(o)


def lathe(profile, center=(0, 0, 0), segs=40, cap_bottom=True):
    """(r, z) 단면을 Z축으로 돌린 그릇"""
    bm = bmesh.new()
    rings = []
    for r, z in profile:
        rings.append([bm.verts.new((center[0] + r * math.cos(2 * math.pi * i / segs),
                                    center[1] + r * math.sin(2 * math.pi * i / segs), center[2] + z)) for i in range(segs)])
    for a, b in zip(rings, rings[1:]):
        for i in range(segs):
            bm.faces.new((a[i], a[(i + 1) % segs], b[(i + 1) % segs], b[i]))
    if cap_bottom:
        bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return from_bmesh(bm, "lathe")


def slab(outline, thick):
    """XY 평면 다각형을 Z로 thick 두께를 준 판 (가운데 z = 0)"""
    bm = bmesh.new()
    vs = [bm.verts.new((x, y, -thick / 2)) for x, y in outline]
    face = bm.faces.new(vs)
    ext = bmesh.ops.extrude_face_region(bm, geom=[face])
    moved = [e for e in ext["geom"] if isinstance(e, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, verts=moved, vec=(0, 0, thick))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    return from_bmesh(bm, "slab")


def displace(o, strength, size, subdiv=1, seed=0):
    """울퉁불퉁하게 (튀김옷·뚝배기 표면). 먼저 잘게 나눈 뒤 구름 무늬로 법선 방향으로 민다"""
    if subdiv:
        m = o.modifiers.new("sub", "SUBSURF")
        m.levels = subdiv
        m.render_levels = subdiv
    tex = bpy.data.textures.new(f"clouds{seed}", "CLOUDS")
    tex.noise_scale = size
    tex.noise_depth = 2
    d = o.modifiers.new("disp", "DISPLACE")
    d.texture = tex
    d.strength = strength
    d.mid_level = 0.5
    d.texture_coords = "GLOBAL"
    return bake_obj(o)


def place(o, m):
    o.data.transform(m)
    return o


def rot(axis, deg):
    return Matrix.Rotation(math.radians(deg), 4, axis)


# ================================================================ 재질 (절차적: 굽기 전 색)
class Mat:
    """노드 몇 개로 색을 만드는 재질. 모든 값은 Object 좌표(= 굳힌 뒤 세계 좌표, 스터드)를 쓴다"""

    def __init__(self, name):
        self.m = bpy.data.materials.new(name)
        self.m.use_nodes = True
        self.nt = self.m.node_tree
        self.bsdf = self.nt.nodes["Principled BSDF"]
        self.bsdf.inputs["Roughness"].default_value = 0.6
        tc = self.nt.nodes.new("ShaderNodeTexCoord")
        self.co = tc.outputs["Object"]

    def link(self, a, b):
        self.nt.links.new(a, b)

    def noise(self, scale, detail=6.0, rough=0.55, vec=None, distortion=0.0):
        n = self.nt.nodes.new("ShaderNodeTexNoise")
        n.inputs["Scale"].default_value = scale
        n.inputs["Detail"].default_value = detail
        n.inputs["Roughness"].default_value = rough
        n.inputs["Distortion"].default_value = distortion
        self.link(vec or self.co, n.inputs["Vector"])
        return n.outputs["Fac"]

    def voronoi(self, scale, vec=None, out="Distance"):
        v = self.nt.nodes.new("ShaderNodeTexVoronoi")
        v.inputs["Scale"].default_value = scale
        self.link(vec or self.co, v.inputs["Vector"])
        return v.outputs[out]

    def wave(self, scale, axis="X", distortion=2.0, detail=2.0, kind="BANDS", profile="SIN", vec=None):
        w = self.nt.nodes.new("ShaderNodeTexWave")
        w.wave_type = kind
        if kind == "BANDS":
            w.bands_direction = axis
        else:
            w.rings_direction = axis
        w.wave_profile = profile
        w.inputs["Scale"].default_value = scale
        w.inputs["Distortion"].default_value = distortion
        w.inputs["Detail"].default_value = detail
        self.link(vec or self.co, w.inputs["Vector"])
        return w.outputs["Fac"]

    def checker(self, scale, c1, c2, vec=None):
        c = self.nt.nodes.new("ShaderNodeTexChecker")
        c.inputs["Scale"].default_value = scale
        c.inputs["Color1"].default_value = c1
        c.inputs["Color2"].default_value = c2
        self.link(vec or self.co, c.inputs["Vector"])
        return c.outputs["Color"]

    def ramp(self, fac, stops):
        """stops: [(위치, 색)] (색은 lin()으로)"""
        r = self.nt.nodes.new("ShaderNodeValToRGB")
        els = r.color_ramp.elements
        els[0].position, els[0].color = stops[0][0], stops[0][1]
        els[1].position, els[1].color = stops[-1][0], stops[-1][1]
        for p, c in stops[1:-1]:
            e = els.new(p)
            e.color = c
        self.link(fac, r.inputs["Fac"])
        return r.outputs["Color"]

    def mix(self, fac, a, b, blend="MIX"):
        """색 a와 b를 fac로 섞는다 (a·b는 소켓이거나 색 튜플)"""
        m = self.nt.nodes.new("ShaderNodeMix")
        m.data_type = "RGBA"
        m.blend_type = blend
        for idx, v in ((6, a), (7, b)):
            if isinstance(v, tuple):
                m.inputs[idx].default_value = v
            else:
                self.link(v, m.inputs[idx])
        if isinstance(fac, (int, float)):
            m.inputs[0].default_value = fac
        else:
            self.link(fac, m.inputs[0])
        return m.outputs[2]

    def math(self, op, a, b=0.0):
        n = self.nt.nodes.new("ShaderNodeMath")
        n.operation = op
        for idx, v in ((0, a), (1, b)):
            if isinstance(v, (int, float)):
                n.inputs[idx].default_value = v
            else:
                self.link(v, n.inputs[idx])
        return n.outputs[0]

    def color(self, sock):
        if isinstance(sock, tuple):
            self.bsdf.inputs["Base Color"].default_value = sock
        else:
            self.link(sock, self.bsdf.inputs["Base Color"])
        return self.m


def spots(M, scale, size, col, base):
    """base 색 위에 작은 점(보로노이 가까운 곳)을 col로 찍는다"""
    d = M.voronoi(scale)
    fac = M.math("LESS_THAN", d, size)
    return M.mix(fac, base, col)


def mat_batter(name, light, mid, dark, speck):
    """튀김옷: 큰 얼룩(노이즈) + 잔 결 + 짙게 탄 점"""
    M = Mat(name)
    big = M.noise(9, 4)
    fine = M.noise(70, 8, 0.7)
    fac = M.math("ADD", M.math("MULTIPLY", big, 0.6), M.math("MULTIPLY", fine, 0.5))
    base = M.ramp(fac, [(0.35, dark), (0.55, mid), (0.75, light)])
    return M.color(spots(M, 55, 0.08, speck, base))


def mat_gold_batter(name):
    M = Mat(name)
    big = M.noise(8, 4)
    fine = M.noise(80, 8, 0.7)
    fac = M.math("ADD", M.math("MULTIPLY", big, 0.6), M.math("MULTIPLY", fine, 0.5))
    base = M.ramp(fac, [(0.35, lin(190, 120, 20)), (0.55, lin(240, 180, 40)), (0.78, lin(255, 226, 110))])
    sparkle = M.math("LESS_THAN", M.voronoi(90), 0.06)
    return M.color(M.mix(sparkle, base, lin(255, 250, 220)))


def mat_simple(name, c1, c2, scale=20, detail=4):
    M = Mat(name)
    return M.color(M.ramp(M.noise(scale, detail), [(0.35, c1), (0.65, c2)]))


def mat_glaze(name):
    """구운 빙어: 짙은 데리야키 양념 + 길이에 가로지르는 석쇠 자국 (빙어 몸이 Y로 놓인다)"""
    M = Mat(name)
    base = M.ramp(M.noise(25, 6), [(0.3, lin(110, 44, 14)), (0.55, lin(168, 82, 26)), (0.8, lin(205, 120, 45))])
    stripes = M.wave(4.5, axis="DIAGONAL", distortion=1.2, detail=1.0)
    char = M.math("GREATER_THAN", stripes, 0.9)
    edge = M.math("GREATER_THAN", M.noise(18, 4), 0.62)   # 군데군데 그을린 얼룩
    base = M.mix(M.math("MULTIPLY", edge, 0.5), base, lin(70, 26, 10))
    return M.color(M.mix(M.math("MULTIPLY", char, 0.8), base, lin(36, 16, 8)))


def mat_cooked_smelt(name):
    """탕에 익은 빙어: 은회색 몸에 국물이 밴 붉은 기"""
    M = Mat(name)
    base = M.ramp(M.noise(30, 5), [(0.3, lin(150, 150, 146)), (0.6, lin(198, 198, 192)), (0.85, lin(224, 222, 214))])
    red = M.math("GREATER_THAN", M.noise(7, 3), 0.55)
    return M.color(M.mix(M.math("MULTIPLY", red, 0.35), base, lin(214, 96, 50)))


def mat_basket(name):
    """대나무 바구니: 가로·세로 물결 띠가 엇갈리는 엮음"""
    M = Mat(name)
    a = M.wave(28, axis="X", distortion=0.3, detail=0)
    b = M.wave(28, axis="Y", distortion=0.3, detail=0)
    weave = M.math("MULTIPLY", a, b)
    base = M.ramp(M.noise(40, 5), [(0.3, lin(176, 128, 70)), (0.7, lin(214, 172, 108))])
    return M.color(M.mix(M.math("LESS_THAN", weave, 0.15), base, lin(110, 72, 36)))


def mat_paper(name):
    """체크무늬 기름종이: 빨강·흰 체크 + 기름이 밴 노란 얼룩"""
    M = Mat(name)
    chk = M.checker(9, lin(214, 46, 46), lin(250, 246, 236))
    oil = M.noise(5, 3)
    return M.color(M.mix(M.math("MULTIPLY", M.math("GREATER_THAN", oil, 0.58), 0.35), chk, lin(230, 190, 120)))


def mat_wood(name, light=(196, 150, 96), dark=(150, 104, 60), scale=6, kind="RINGS"):
    M = Mat(name)
    rings = M.wave(scale, axis="Z" if kind == "RINGS" else "X", distortion=4, detail=3, kind=kind)
    return M.color(M.ramp(rings, [(0.2, lin(*dark)), (0.8, lin(*light))]))


def mat_broth(name):
    """빨간 국물: 진한 빨강 바탕 + 동그란 고추기름 방울"""
    M = Mat(name)
    base = M.ramp(M.noise(10, 5), [(0.3, lin(196, 44, 14)), (0.6, lin(232, 74, 24)), (0.85, lin(246, 112, 34))])
    d = M.voronoi(22)
    oil = M.math("LESS_THAN", d, 0.18)
    return M.color(M.mix(M.math("MULTIPLY", oil, 0.8), base, lin(244, 140, 40)))


def mat_pot(name):
    """뚝배기: 짙은 밤색 유약 + 거친 점"""
    M = Mat(name)
    base = M.ramp(M.noise(14, 6), [(0.3, lin(46, 26, 16)), (0.6, lin(74, 42, 24)), (0.8, lin(96, 58, 34))])
    return M.color(spots(M, 60, 0.07, lin(30, 18, 12), base))


def mat_onion(name):
    M = Mat(name)
    return M.color(M.ramp(M.noise(18, 3), [(0.3, lin(70, 140, 40)), (0.7, lin(170, 214, 110))]))


# ================================================================ 빙어 몸
# 단면 (x, 옆 반지름, 위아래 반지름, 가운데 높이). 왼쪽(-X)이 머리, 길이 약 0.95
BODY = [
    (-0.50, 0.010, 0.012, -0.005), (-0.47, 0.030, 0.038, -0.004), (-0.40, 0.052, 0.068, 0.0), (-0.28, 0.068, 0.094, 0.004),
    (-0.10, 0.074, 0.104, 0.006), (0.08, 0.068, 0.094, 0.005), (0.24, 0.050, 0.068, 0.002), (0.36, 0.030, 0.042, 0.0),
    (0.43, 0.018, 0.030, 0.0),
]


def smooth_sections(prof, steps=3):
    secs = []
    for a, b in zip(prof, prof[1:]):
        for k in range(steps):
            t = k / steps
            t = t * t * (3 - 2 * t)
            secs.append(tuple(p + (q - p) * t for p, q in zip(a, b)))
    secs.append(prof[-1])
    return secs


def loft(sections, segs=18):
    """X축을 따라 타원 단면을 이은 닫힌 몸통"""
    bm = bmesh.new()
    rings = []
    for x, ry, rz, zc in sections:
        rings.append([bm.verts.new((x, ry * math.cos(2 * math.pi * i / segs), zc + rz * math.sin(2 * math.pi * i / segs)))
                      for i in range(segs)])
    for a, b in zip(rings, rings[1:]):
        for i in range(segs):
            bm.faces.new((a[i], a[(i + 1) % segs], b[(i + 1) % segs], b[i]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return from_bmesh(bm, "body")


def tail_fin(thick=0.014):
    """갈라진 꼬리 (XZ 평면, 몸 뒤 x 0.40~0.58)"""
    o = slab([(0.40, 0.0), (0.52, 0.10), (0.585, 0.105), (0.50, 0.0), (0.585, -0.105), (0.52, -0.10)], thick)
    return place(o, rot("X", 90))


def smelt_body(fat=1.0, bend=0.0):
    """빙어 몸 하나 (몸통 + 꼬리). fat: 튀김옷만큼 굵게. bend: 옆으로 휜 정도"""
    secs = [(x, ry * fat, rz * fat, zc) for x, ry, rz, zc in smooth_sections(BODY)]
    body = loft(secs)
    for v in body.data.vertices:
        v.co.y += bend * (1 - (v.co.x / 0.5) ** 2)
    return body


def lying(o, yaw, loc, roll=90):
    """옆으로 누운 빙어 (roll 90 = 옆구리가 위), yaw만큼 돌려 loc에 놓는다"""
    o.data.transform(rot("X", roll))
    o.data.transform(rot("Z", yaw))
    o.data.transform(Matrix.Translation(loc))
    return o


def fried_smelt(mats, yaw, loc, tilt=0.0, scale=1.0, seed=0, batter="Batter", tail="FriedTail"):
    """튀김옷 입은 빙어 한 마리: 울퉁불퉁 굵은 몸 + 바삭하게 탄 꼬리"""
    r = random.Random(seed)
    body = smelt_body(fat=1.45, bend=r.uniform(-0.05, 0.05))
    body = displace(body, 0.035, 0.025, subdiv=1, seed=seed)
    fin = tail_fin(0.02)
    out = []
    for o, m in ((body, batter), (fin, tail)):
        o.data.transform(Matrix.Diagonal((scale, scale, scale, 1)))
        o.data.transform(rot("X", 90 + tilt))
        o.data.transform(rot("Z", yaw))
        o.data.transform(Matrix.Translation(loc))
        set_mat(o, mats[m])
        out.append(o)
    return out


def grilled_smelt(mats, yaw, loc, body_mat, eye=True, roll=90, scale=1.0):
    """구운·익힌 빙어 한 마리: 몸 + 꼬리 + 눈"""
    body = smelt_body(fat=1.0)
    body = displace(body, 0.006, 0.02, subdiv=1)
    fin = tail_fin()
    parts = [(body, body_mat), (fin, body_mat)]
    if eye:
        for side in (-1, 1):
            parts.append((sphere(0.018, (-0.40, side * 0.048, 0.02), seg=10, rings=6), "Eye"))
    out = []
    for o, m in parts:
        o.data.transform(Matrix.Diagonal((scale, scale, scale, 1)))
        lying(o, yaw, loc, roll)
        set_mat(o, mats[m])
        out.append(o)
    return out


def set_mat(o, m):
    o.data.materials.clear()
    o.data.materials.append(m)
    for p in o.data.polygons:
        p.use_smooth = True
    return o


def join(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    o = active()
    o.name = name
    o.data.name = name
    return o


# ================================================================ 요리
def dish_fried(gold=False):
    name = "GoldenFriedSmelt" if gold else "FriedSmelt"
    mats = {
        "Batter": mat_batter("Batter", lin(236, 178, 84), lin(208, 136, 50), lin(150, 84, 26), lin(110, 58, 18)),
        "GoldBatter": mat_gold_batter("GoldBatter"),
        "FriedTail": mat_simple("FriedTail", lin(120, 66, 22), lin(170, 100, 40), 40),
        "Basket": mat_basket("Basket"),
        "Paper": mat_paper("Paper"),
        "Ceramic": mat_simple("Ceramic", lin(236, 236, 230), lin(252, 252, 248), 12),
        "Soy": mat_simple("Soy", lin(40, 18, 8), lin(66, 32, 14), 10),
        "Lemon": mat_simple("Lemon", lin(240, 206, 40), lin(255, 236, 110), 30),
        "LemonPulp": mat_simple("LemonPulp", lin(250, 232, 150), lin(255, 246, 190), 60),
        "Slate": mat_simple("Slate", lin(16, 16, 18), lin(40, 40, 44), 30, 8),
        "GoldRim": mat_simple("GoldRim", lin(200, 150, 40), lin(250, 210, 90), 30),
        "Leaf": mat_simple("Leaf", lin(40, 110, 30), lin(90, 160, 50), 20),
    }
    base = []
    if not gold:
        # 대나무 바구니 (바깥·안·테) + 체크무늬 종이
        prof = [(0.42, 0.0), (0.55, 0.04), (0.70, 0.18), (0.78, 0.30)]
        base.append(set_mat(lathe(prof + [(0.74, 0.31), (0.66, 0.2), (0.48, 0.06), (0.0, 0.05)][:-1], cap_bottom=True), mats["Basket"]))
        base.append(set_mat(torus(0.77, 0.03, (0, 0, 0.305), major=48, minor=6), mats["Basket"]))
        # 종이: 정사각 판을 45도 돌려 바구니 안쪽 면을 따라 휘게 하고 구김을 준다
        bm = bmesh.new()
        bmesh.ops.create_grid(bm, x_segments=28, y_segments=28, size=0.62)
        paper = from_bmesh(bm, "paper")
        rr = random.Random(5)
        for v in paper.data.vertices:
            x, y = v.co.x, v.co.y
            c, s = math.cos(math.pi / 4), math.sin(math.pi / 4)
            x, y = x * c - y * s, x * s + y * c
            r = math.hypot(x, y)
            if r < 0.46:
                z = 0.07
            elif r < 0.74:
                z = 0.07 + (r - 0.46) / 0.28 * 0.24
            else:
                z = 0.31 + (r - 0.74) * 0.3   # 테 위로 살짝 넘어 나온다
                k = 0.74 / r + (r - 0.74) / r * 1.05
                x, y = x * k, y * k
            z += 0.012 * math.sin(x * 37 + rr.random()) * math.sin(y * 29)
            v.co = (x, y, z)
        m = paper.modifiers.new("thick", "SOLIDIFY")
        m.thickness = 0.008
        base.append(set_mat(bake_obj(paper), mats["Paper"]))
        # 간장 종지와 레몬 조각 (바구니 오른쪽 앞)
        sx, sy = 0.98, -0.30
        base.append(set_mat(lathe([(0.12, 0.0), (0.16, 0.02), (0.2, 0.1), (0.21, 0.12), (0.19, 0.12), (0.17, 0.05), (0.0, 0.04)][:-1], (sx, sy, 0)), mats["Ceramic"]))
        base.append(set_mat(cylinder(0.175, 0.02, (sx, sy, 0.085), verts=24), mats["Soy"]))
        lem = sphere(0.16, (0, 0, 0), scale=(1, 0.55, 0.55), seg=16, rings=8)
        bm = bmesh.new()
        bm.from_mesh(lem.data)
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, 0), plane_no=(0, 0, 1), clear_inner=True)
        edges = [e for e in bm.edges if e.is_boundary]
        bmesh.ops.holes_fill(bm, edges=edges)
        bm.to_mesh(lem.data)
        bm.free()
        # 자른 면(위)은 과육 색, 껍질은 노랑: 면 따로 칠하려고 과육 면만 떼어 다른 재질로
        lem.data.materials.append(mats["Lemon"])
        lem.data.materials.append(mats["LemonPulp"])
        for p in lem.data.polygons:
            p.material_index = 1 if p.normal.z > 0.95 else 0
            p.use_smooth = p.material_index == 0
        place(lem, rot("Y", 180))
        place(lem, rot("X", -70))
        place(lem, Matrix.Translation((0.9, 0.12, 0.07)))
        base.append(lem)
        spots_at = [(0.0, -0.08, 0.13), (0.03, 0.15, 0.2), (-0.05, 0.0, 0.27)]
        yaws = [(18, -12), (160, 200), (75, 95)]
        batter, scale = "Batter", 1.0
    else:
        # 검은 접시 + 금테, 장식 잎
        base.append(set_mat(lathe([(0.55, 0.0), (0.6, 0.02), (0.7, 0.05), (0.82, 0.1), (0.8, 0.11), (0.66, 0.07), (0.0, 0.06)][:-1]), mats["Slate"]))
        base.append(set_mat(torus(0.815, 0.016, (0, 0, 0.105), major=64, minor=6), mats["GoldRim"]))
        base.append(set_mat(torus(0.6, 0.008, (0, 0, 0.072), major=64, minor=4), mats["GoldRim"]))
        for k, (x, y, a) in enumerate(((0.52, 0.32, 30), (0.6, 0.18, -20))):
            leaf = slab([(0, 0), (0.08, 0.04), (0.18, 0.0), (0.08, -0.04)], 0.008)
            place(leaf, rot("Z", a))
            place(leaf, Matrix.Translation((x, y, 0.085)))
            base.append(set_mat(leaf, mats["Leaf"]))
        spots_at = [(-0.05, -0.22, 0.16), (0.0, 0.02, 0.19), (0.05, 0.26, 0.16)]
        yaws = [(8,), (-6,), (12,)]
        batter, scale = "GoldBatter", 1.12
    bites = []
    for i, (loc, ys) in enumerate(zip(spots_at, yaws)):
        objs = []
        for j, y in enumerate(ys):
            off = Vector((0.0, (j - (len(ys) - 1) / 2) * 0.17, j * 0.03))
            off.rotate(rot("Z", y).to_3x3())
            objs += fried_smelt(mats, y, Vector(loc) + off, tilt=random.Random(i * 7 + j).uniform(-12, 12),
                                scale=scale, seed=i * 10 + j, batter=batter)
        if gold:
            # 금박 몇 조각
            rr = random.Random(i)
            for _ in range(4):
                flake = slab([(0, 0), (0.03, 0.01), (0.025, 0.035), (-0.005, 0.03)], 0.004)
                place(flake, rot("Z", rr.uniform(0, 360)))
                place(flake, Matrix.Translation(Vector(loc) + Vector((rr.uniform(-0.3, 0.3), rr.uniform(-0.06, 0.06), 0.11))))
                objs.append(set_mat(flake, mats["GoldRim"]))
        bites.append(objs)
    return name, base, bites


def dish_skewer():
    name = "SmeltSkewer"
    mats = {
        "Glaze": mat_glaze("Glaze"),
        "Eye": mat_simple("Eye", lin(14, 12, 12), lin(40, 34, 30), 20),
        "Ceramic": mat_simple("Ceramic", lin(236, 236, 230), lin(252, 252, 248), 12),
        "Blue": mat_simple("Blue", lin(40, 80, 150), lin(60, 110, 180), 20),
        "Wood": mat_wood("Wood", (220, 186, 130), (184, 146, 92), 30),
        "Sauce": mat_simple("Sauce", lin(90, 28, 8), lin(130, 48, 14), 20),
        "Sesame": mat_simple("Sesame", lin(236, 224, 190), lin(250, 244, 220), 40),
        "Onion": mat_onion("Onion"),
    }
    base = []
    # 하얀 긴 접시 (가장자리가 살짝 들린 사각 접시) + 파란 줄
    plate = box((2.0, 1.05, 0.06), (0, 0, 0.03), bevel=0.025, segs=3)
    base.append(set_mat(plate, mats["Ceramic"]))
    for s in (-1, 1):
        base.append(set_mat(box((2.0, 0.07, 0.05), (0, s * 0.5, 0.075), bevel=0.02), mats["Ceramic"]))
        base.append(set_mat(box((1.9, 0.012, 0.004), (0, s * 0.43, 0.062)), mats["Blue"]))
    for s in (-1, 1):
        base.append(set_mat(box((0.07, 1.05, 0.05), (s * 0.97, 0, 0.075), bevel=0.02), mats["Ceramic"]))
    # 꼬치 막대 (오른쪽이 손잡이)
    base.append(set_mat(cylinder(0.022, 2.05, (0.08, -0.02, 0.2), rot=rot("Y", 90), verts=10, r2=0.012), mats["Wood"]))
    # 접시 위 양념 자국(납작한 웅덩이)과 쪽파
    rr = random.Random(2)
    for k in range(5):
        o = sphere(1.0, (-0.7 + 0.35 * k, -0.3 + rr.uniform(-0.03, 0.03), 0.06), scale=(rr.uniform(0.08, 0.14), rr.uniform(0.05, 0.08), 0.008), seg=14, rings=6)
        base.append(set_mat(o, mats["Sauce"]))
    for _ in range(10):
        a = rr.uniform(0, 180)
        o = cylinder(0.018, 0.05, (0, 0, 0), rot=rot("Y", 90), verts=8)
        place(o, rot("Z", a))
        place(o, Matrix.Translation((rr.uniform(-0.8, 0.8), rr.uniform(-0.4, -0.25), 0.07)))
        base.append(set_mat(o, mats["Onion"]))
    bites = []
    for i, x in enumerate((-0.48, -0.02, 0.44)):
        objs = grilled_smelt(mats, 90 + (i - 1) * 4, (x, 0.04, 0.2), "Glaze")
        # 깨와 쪽파
        for k in range(10):
            s = sphere(0.012, (x + rr.uniform(-0.05, 0.05), rr.uniform(-0.32, 0.36), 0.28), scale=(1.6, 1, 0.6), seg=8, rings=4)
            objs.append(set_mat(s, mats["Sesame"]))
        for k in range(3):
            o = cylinder(0.016, 0.03, (x + rr.uniform(-0.04, 0.04), rr.uniform(-0.25, 0.3), 0.285), verts=8)
            objs.append(set_mat(o, mats["Onion"]))
        bites.append(objs)
    return name, base, bites


def dish_stew():
    name = "SmeltStew"
    mats = {
        "Pot": mat_pot("Pot"),
        "Broth": mat_broth("Broth"),
        "Wood": mat_wood("Wood", (190, 140, 84), (140, 94, 52), 14, kind="BANDS"),
        "Tofu": mat_simple("Tofu", lin(238, 226, 196), lin(252, 244, 222), 30),
        "Onion": mat_onion("Onion"),
        "OnionWhite": mat_simple("OnionWhite", lin(230, 236, 200), lin(246, 250, 230), 30),
        "Chili": mat_simple("Chili", lin(190, 20, 14), lin(230, 50, 30), 30),
        "ChiliGreen": mat_simple("ChiliGreen", lin(40, 120, 30), lin(80, 160, 50), 30),
        "Leaf": mat_simple("Leaf", lin(34, 100, 30), lin(70, 150, 50), 20),
        "Cooked": mat_cooked_smelt("Cooked"),
        "Eye": mat_simple("Eye", lin(14, 12, 12), lin(40, 34, 30), 20),
    }
    base = []
    # 나무 받침
    base.append(set_mat(box((1.35, 1.35, 0.08), (0, 0, 0.04), bevel=0.03), mats["Wood"]))
    # 뚝배기 (울퉁불퉁한 질그릇)
    pot = lathe([(0.40, 0.08), (0.50, 0.12), (0.58, 0.28), (0.62, 0.46), (0.63, 0.58), (0.60, 0.62), (0.56, 0.60), (0.55, 0.50)], segs=48)
    base.append(set_mat(displace(pot, 0.008, 0.05, subdiv=1, seed=3), mats["Pot"]))
    for zz in (0.3, 0.38):
        base.append(set_mat(torus(0.58 + (zz - 0.3) * 0.3, 0.008, (0, 0, zz), major=48, minor=4), mats["Pot"]))
    # 국물 (가운데가 살짝 볼록)
    broth = cylinder(0.548, 0.06, (0, 0, 0.51), verts=48)
    base.append(set_mat(broth, mats["Broth"]))
    BZ = 0.54
    rr = random.Random(4)
    # 두부 네 조각
    for k, (x, y) in enumerate(((0.28, 0.2), (-0.3, 0.22), (0.05, -0.33), (-0.26, -0.18))):
        o = box((0.17, 0.17, 0.12), (0, 0, 0), bevel=0.015)
        place(o, rot("Z", rr.uniform(0, 90)))
        place(o, Matrix.Translation((x, y, BZ + 0.01)))
        base.append(set_mat(o, mats["Tofu"]))
    # 대파 어슷썰기(초록·흰 고리), 고추 고리
    for k in range(9):
        o = torus(0.045, 0.012, (0, 0, 0), major=12, minor=4)
        place(o, rot("X", rr.uniform(50, 80)))
        place(o, rot("Z", rr.uniform(0, 360)))
        a, d = rr.uniform(0, 2 * math.pi), rr.uniform(0.1, 0.45)
        place(o, Matrix.Translation((d * math.cos(a), d * math.sin(a), BZ + 0.02)))
        base.append(set_mat(o, mats["Onion" if k % 3 else "OnionWhite"]))
    for k in range(6):
        o = torus(0.035, 0.012, (0, 0, 0), major=12, minor=4)
        place(o, rot("X", rr.uniform(0, 25)))
        a, d = rr.uniform(0, 2 * math.pi), rr.uniform(0.1, 0.45)
        place(o, Matrix.Translation((d * math.cos(a), d * math.sin(a), BZ + 0.015)))
        base.append(set_mat(o, mats["Chili" if k % 2 else "ChiliGreen"]))
    # 쑥갓 한 줌 (가운데 위)
    for k in range(7):
        a = k * 2 * math.pi / 7
        leaf = slab([(0, 0), (0.06, 0.03), (0.1, 0.012), (0.14, 0.04), (0.2, 0.0), (0.14, -0.035), (0.1, -0.012), (0.06, -0.03)], 0.006)
        place(leaf, rot("Y", -20))
        place(leaf, rot("Z", math.degrees(a)))
        place(leaf, Matrix.Translation((0.02, 0.02, BZ + 0.05)))
        base.append(set_mat(leaf, mats["Leaf"]))
    bites = []
    for i, (yaw, x, y) in enumerate(((-25, -0.08, 0.05), (32, 0.12, -0.1), (100, 0.2, 0.15))):
        bites.append(grilled_smelt(mats, yaw, (x, y, BZ), "Cooked", roll=90, scale=0.85))
    return name, base, bites


DISHES = {
    "FriedSmelt": lambda: dish_fried(False),
    "SmeltSkewer": dish_skewer,
    "SmeltStew": dish_stew,
    "GoldenFriedSmelt": lambda: dish_fried(True),
}


# ================================================================ UV·굽기·저장
def unwrap(objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004, scale_to_bounds=False)
    bpy.ops.uv.pack_islands(margin=0.004)
    bpy.ops.object.mode_set(mode="OBJECT")


def bake_texture(name, objs):
    """색(Diffuse color)과 그늘(AO)을 구워 곱한 텍스처 한 장"""
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.render.bake.margin = 6
    color_img = bpy.data.images.new(name + "_color", TEX, TEX)
    ao_img = bpy.data.images.new(name + "_ao", TEX, TEX)

    def target(img):
        for o in objs:
            for m in o.data.materials:
                nt = m.node_tree
                node = nt.nodes.get("BakeTarget") or nt.nodes.new("ShaderNodeTexImage")
                node.name = "BakeTarget"
                node.image = img
                nt.nodes.active = node
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    target(color_img)
    scene.cycles.samples = 4
    bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, use_clear=True, margin=6)
    target(ao_img)
    scene.cycles.samples = 48
    bpy.ops.object.bake(type="AO", use_clear=True, margin=6)
    c = np.empty(TEX * TEX * 4, dtype=np.float32)
    a = np.empty(TEX * TEX * 4, dtype=np.float32)
    color_img.pixels.foreach_get(c)
    ao_img.pixels.foreach_get(a)
    c = c.reshape(-1, 4)
    a = a.reshape(-1, 4)
    shade = 0.62 + 0.38 * a[:, :1]
    c[:, :3] *= shade
    c[:, 3] = 1.0
    out = bpy.data.images.new(name, TEX, TEX)
    out.pixels.foreach_set(c.ravel())
    out.filepath_raw = os.path.join(OUT_DIR, name + ".png")
    out.file_format = "PNG"
    out.save()
    return out


def preview_material(img):
    m = bpy.data.materials.new("Baked")
    m.use_nodes = True
    nt = m.node_tree
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = img
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.55
    nt.links.new(t.outputs["Color"], bsdf.inputs["Base Color"])
    return m


def export(name, objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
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


def bounds(objs):
    lo = Vector((1e9,) * 3)
    hi = Vector((-1e9,) * 3)
    for o in objs:
        for v in o.data.vertices:
            for i in range(3):
                lo[i] = min(lo[i], v.co[i])
                hi[i] = max(hi[i], v.co[i])
    return lo, hi


def render(name, objs):
    world = bpy.data.worlds.new("w")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.5, 0.52, 0.56, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.6
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 3.5
    so = bpy.data.objects.new("sun", sun)
    so.rotation_euler = (math.radians(40), math.radians(15), math.radians(-30))
    scene.collection.objects.link(so)
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=6)
    g = from_bmesh(bm, "ground")
    gm = bpy.data.materials.new("counter")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = lin(150, 104, 60)
    g.data.materials.append(gm)
    scene.view_settings.view_transform = "Standard"
    scene.cycles.samples = 24
    scene.render.resolution_x = 640
    scene.render.resolution_y = 480
    cam_data = bpy.data.cameras.new("cam")
    cam_data.lens = 50
    cam = bpy.data.objects.new("cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    lo, hi = bounds(objs)
    c = (lo + hi) / 2
    size = max(hi.x - lo.x, hi.y - lo.y)
    cam.location = c + Vector((0.0, -1.55 * size, 1.05 * size))   # 앉은 손님 눈높이에서 내려다본 모습
    cam.rotation_euler = (c - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = os.path.join(OUT_DIR, f"{name}_preview.png")
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(g, do_unlink=True)
    bpy.data.objects.remove(so, do_unlink=True)
    bpy.data.objects.remove(cam, do_unlink=True)


def build(name):
    clear_scene()
    _, base, bites = DISHES[name]()
    objs = [join(base, f"{name}_Base")]
    for i, parts in enumerate(bites):
        objs.append(join(parts, f"{name}_Bite{i + 1}"))
    unwrap(objs)
    img = bake_texture(name, objs)
    baked = preview_material(img)
    for o in objs:
        o.data.materials.clear()
        o.data.materials.append(baked)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_DIR, name + ".blend"))
    export(name, objs)
    tris = {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs}
    print(f"[{name}] 삼각형 {tris}")
    lo, hi = bounds(objs[:1])
    if RENDER:
        render(name, objs)
    # Roblox 축 크기 (x = Blender x, y = Blender z, z = Blender y)
    return [round(hi.x - lo.x, 4), round(hi.z - lo.z, 4), round(hi.y - lo.y, 4)]


sizes_path = os.path.join(OUT_DIR, "FoodDishes_sizes.json")
sizes = json.load(open(sizes_path)) if os.path.exists(sizes_path) else {}
for dish in (ONLY or list(DISHES)):
    sizes[dish] = {"Base": build(dish)}
    with open(sizes_path, "w") as f:
        json.dump(sizes, f, indent=1)
print("완료:", OUT_DIR)
