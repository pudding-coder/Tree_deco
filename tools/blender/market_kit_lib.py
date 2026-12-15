"""크리스마스 마켓 키트 공용 도구: 팔레트, 도형 만들기, FBX 내보내기.

make_christmas_market.py 와 render_market_preview.py 가 같이 쓴다.
단위: 1 = 1스터드. 바닥 z = 0. 정면은 -Y (기존 맵 에셋과 같은 방향. Blender 앞 화면에서 보이는 쪽).
"""
import math
import os

import bpy
import bmesh  # bpy 다음에 불러와야 한다
from mathutils import Euler, Matrix, Vector

# ---------------------------------------------------------------- 팔레트
# 아트 디렉션 9색 + 음영·소재용 보조색. 이름은 Studio 스크립트에서도 쓰지 않으니 바꿔도 된다(칸 순서만 유지)
PALETTE = {
    "Red": "B94B49", "Green": "315D48", "Cream": "F5E6CE", "Gold": "EEC477", "Wood": "80543D",
    "Snow": "E9EFF7", "Purple": "77739D", "Pink": "E5B0AC", "Navy": "343D59",
    "RedDark": "8E3A3A", "GreenLight": "4E7F5F", "WoodDark": "553627", "WoodLight": "A97856",
    "SnowShade": "C9D3E6", "PurpleDark": "5A5680", "Brick": "A9584A", "BrickDark": "86453C",
    "Stone": "9C9196", "Iron": "2E3142", "GlowWarm": "FFD58A", "PotionGreen": "7FC79A",
    "PotionPurple": "9A86C9", "Ginger": "B5733F", "Coal": "26262C", "Carrot": "E08A3C",
    "CreamDark": "E2CFAF", "PinkDark": "C98E8A", "NavyLight": "4A5579", "GreenPine": "2A4F3C",
}
NAMES = list(PALETTE)
CELLS = 8  # 8×8칸
CELL_PX = 32  # 칸 하나 32px (멀리서 밉맵이 섞여도 색이 번지지 않게 넉넉히)
TEX = CELLS * CELL_PX


def rgb(name):
    h = PALETTE[name]
    return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))


def cell_uv(name):
    i = NAMES.index(name)
    return ((i % CELLS + 0.5) / CELLS, 1 - (i // CELLS + 0.5) / CELLS)


def make_palette_material(out_dir, stem):
    image = bpy.data.images.new(stem + "_palette", TEX, TEX)
    px = [0.0] * (TEX * TEX * 4)
    for i, name in enumerate(NAMES):
        r, g, b = rgb(name)
        cx, cy = i % CELLS, i // CELLS
        row0 = TEX - (cy + 1) * CELL_PX  # 그림 y는 아래에서 위로
        for y in range(row0, row0 + CELL_PX):
            for x in range(cx * CELL_PX, (cx + 1) * CELL_PX):
                j = (y * TEX + x) * 4
                px[j:j + 4] = [r, g, b, 1.0]
    image.pixels = px
    image.filepath_raw = os.path.join(out_dir, stem + "_palette.png")
    image.file_format = "PNG"
    image.save()
    mat = bpy.data.materials.new(stem + "_Palette")
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = image
    tex.interpolation = "Closest"
    bsdf = nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.85
    mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


def make_glow_material(stem):
    mat = bpy.data.materials.new(stem + "_Glow")
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*rgb("GlowWarm"), 1)
    bsdf.inputs["Emission Color"].default_value = (*rgb("GlowWarm"), 1)
    bsdf.inputs["Emission Strength"].default_value = 3.0
    return mat


# ---------------------------------------------------------------- 도형 모음
def M(pos=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1)):
    s = Matrix.Diagonal((*scale, 1))
    return Matrix.Translation(Vector(pos)) @ Euler(rot).to_matrix().to_4x4() @ s


class Piece:
    """색 칸 정보를 가진 bmesh. frame 행렬을 바꿔 가며 부분을 옮겨 붙인다."""

    def __init__(self):
        self.bm = bmesh.new()
        self.col = self.bm.faces.layers.int.new("col")
        self.frame = Matrix.Identity(4)

    def _tag(self, verts, color):
        idx = NAMES.index(color)
        for f in {f for v in verts for f in v.link_faces}:
            f[self.col] = idx
            f.smooth = False

    def box(self, pos, size, color, rot=(0, 0, 0)):
        r = bmesh.ops.create_cube(self.bm, size=1, matrix=self.frame @ M(pos, rot, size))
        self._tag(r["verts"], color)

    def cyl(self, pos, r1, r2, h, color, segs=8, rot=(0, 0, 0), scale=(1, 1, 1)):
        """pos = 원기둥 가운데. 기본은 z축으로 선다"""
        r = bmesh.ops.create_cone(self.bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r1,
                                  radius2=r2, depth=h, matrix=self.frame @ M(pos, rot, scale))
        self._tag(r["verts"], color)

    def ball(self, pos, radius, color, scale=(1, 1, 1), segs=6, rings=4, rot=(0, 0, 0)):
        r = bmesh.ops.create_uvsphere(self.bm, u_segments=segs, v_segments=rings, radius=radius,
                                      matrix=self.frame @ M(pos, rot, scale))
        self._tag(r["verts"], color)

    def prism(self, pts, offset, color):
        """pts: 한쪽 면 꼭짓점(볼록 다각형), offset 방향으로 밀어 기둥을 만든다"""
        off = Vector(offset)
        a = [self.bm.verts.new(self.frame @ Vector(p)) for p in pts]
        b = [self.bm.verts.new(self.frame @ (Vector(p) + off)) for p in pts]
        n = len(pts)
        self.bm.faces.new(a)
        self.bm.faces.new(list(reversed(b)))
        for i in range(n):
            j = (i + 1) % n
            self.bm.faces.new((a[i], a[j], b[j], b[i]))
        self._tag(a + b, color)

    def torus(self, pos, R, r, color, major=12, minor=5, arc=2 * math.pi, rot=(0, 0, 0), start=0.0):
        """xz 평면(정면 -Y를 보는 고리). arc < 2π 이면 반원 아치처럼 일부만"""
        frame = self.frame @ M(pos, rot)
        closed = arc >= 2 * math.pi - 1e-6
        steps = major if closed else major + 1
        rings = []
        for i in range(steps):
            t = start + arc * i / major
            c = Vector((math.cos(t) * R, 0, math.sin(t) * R))
            outward = Vector((math.cos(t), 0, math.sin(t)))
            ring = []
            for k in range(minor):
                u = 2 * math.pi * k / minor
                p = c + outward * (math.cos(u) * r) + Vector((0, math.sin(u) * r, 0))
                ring.append(self.bm.verts.new(frame @ p))
            rings.append(ring)
        allv = [v for ring in rings for v in ring]
        n = len(rings) if closed else len(rings) - 1
        for i in range(n):
            a, b = rings[i], rings[(i + 1) % len(rings)]
            for k in range(minor):
                kk = (k + 1) % minor
                self.bm.faces.new((a[k], b[k], b[kk], a[kk]))
        if not closed:
            self.bm.faces.new(list(reversed(rings[0])))
            self.bm.faces.new(rings[-1])
        self._tag(allv, color)

    def star(self, pos, R, r, depth, color, rot=(0, 0, 0)):
        """앞뒤가 볼록한 다섯 뿔 별 (xz 평면, 정면 -Y)"""
        frame = self.frame @ M(pos, rot)
        rim = []
        for k in range(10):
            a = math.pi / 2 + k * math.pi / 5
            rad = R if k % 2 == 0 else r
            rim.append(self.bm.verts.new(frame @ Vector((math.cos(a) * rad, 0, math.sin(a) * rad))))
        front = self.bm.verts.new(frame @ Vector((0, -depth, 0)))
        back = self.bm.verts.new(frame @ Vector((0, depth, 0)))
        for k in range(10):
            n = (k + 1) % 10
            self.bm.faces.new((front, rim[k], rim[n]))
            self.bm.faces.new((back, rim[n], rim[k]))
        self._tag(rim + [front, back], color)

    def to_object(self, name, material, collection, location=(0, 0, 0)):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        mesh = bpy.data.meshes.new(name)
        uv = self.bm.loops.layers.uv.new("UVMap")
        for f in self.bm.faces:
            u, v = cell_uv(NAMES[f[self.col]])
            for loop in f.loops:
                loop[uv].uv = (u, v)
        self.bm.to_mesh(mesh)
        self.bm.free()
        mesh.materials.append(material)
        obj = bpy.data.objects.new(name, mesh)
        obj.location = location
        collection.objects.link(obj)
        return obj

    def tri_count(self):
        return sum(len(f.verts) - 2 for f in self.bm.faces)


# ---------------------------------------------------------------- 자주 쓰는 조합
def gable_roof(p, W, D, H, rise, over, roof, snow="Snow", ridge_axis="x", thick=0.9, snow_thick=0.8,
               gable_col=None):
    """박공지붕. ridge_axis='x'면 용마루가 좌우(정면에서 경사면이 보임), 'y'면 앞뒤(정면에 삼각형 박공).
    W·D: 벽 폭·깊이, H: 처마 높이, rise: 벽 위로 용마루까지 높이, over: 처마 내밈"""
    if ridge_axis == "y":
        old = p.frame
        p.frame = old @ M(rot=(0, 0, math.pi / 2))
        gable_roof(p, D, W, H, rise, over, roof, snow, "x", thick, snow_thick, gable_col)
        p.frame = old
        return
    half = D / 2
    ang = math.atan2(rise, half)
    run = half + over
    L = run / math.cos(ang)
    for side in (-1, 1):
        # 경사면 가운데: 용마루(y=0, z=H+rise)에서 처마 방향으로 L/2
        cy = side * (L / 2) * math.cos(ang)
        cz = H + rise - (L / 2) * math.sin(ang)
        n = Vector((0, side * math.sin(ang), math.cos(ang)))
        rot = (-side * ang, 0, 0)  # +y 쪽 경사는 x축으로 -ang 돌려야 바깥 아래로 기운다
        c = Vector((0, cy, cz)) + n * (thick / 2)
        p.box(c, (W + 2 * over, L + 0.2, thick), roof, rot=rot)
        if snow:
            c2 = Vector((0, cy * 0.98, cz)) + n * (thick + snow_thick / 2 - 0.05)
            p.box(c2, (W + 2 * over + 0.3, L * 0.96, snow_thick), snow, rot=rot)
    # 박공 삼각 벽(지붕 밑 다락)
    gc = gable_col or "Cream"
    p.prism([(-W / 2, -half, H), (-W / 2, half, H), (-W / 2, 0, H + rise)], (W, 0, 0), gc)


def window(body, glow, x, z, w, h, face_y, frame="Cream", shutters=None, cross=True, side="front"):
    """face_y: 벽 앞면 y(정면이면 음수). 유리(불빛)는 glow 메시에"""
    s = -1 if side == "front" else 1
    body.box((x, face_y + s * 0.15, z), (w + 0.8, 0.3, h + 0.8), frame)
    glow.box((x, face_y + s * 0.32, z), (w, 0.2, h), "GlowWarm")
    if cross:
        body.box((x, face_y + s * 0.45, z), (0.25, 0.15, h), frame)
        body.box((x, face_y + s * 0.45, z), (w, 0.15, 0.25), frame)
    body.box((x, face_y + s * 0.5, z - h / 2 - 0.35), (w + 1.2, 0.8, 0.35), frame)  # 창턱
    if shutters:
        for sx in (-1, 1):
            body.box((x + sx * (w / 2 + 0.95), face_y + s * 0.25, z), (1.1, 0.25, h + 0.4), shutters)


def door(body, glow, x, face_y, w=3.4, h=6.0, col="WoodDark", frame="Cream", lamp=True):
    body.box((x, face_y - 0.15, h / 2 + 0.6), (w + 0.8, 0.3, h + 0.8), frame)
    body.box((x, face_y - 0.3, h / 2 + 0.2), (w, 0.3, h), col)
    body.box((x + w / 2 - 0.6, face_y - 0.5, h / 2), (0.3, 0.3, 0.3), "Gold")
    body.box((x, face_y - 0.9, 0.15), (w + 1.6, 1.8, 0.3), "Stone")  # 문 앞 계단
    if lamp:
        glow.box((x + w / 2 + 1.0, face_y - 0.45, h - 0.4), (0.6, 0.6, 0.9), "GlowWarm")
        body.box((x + w / 2 + 1.0, face_y - 0.45, h + 0.25), (0.9, 0.9, 0.3), "Iron")


def wreath(body, pos, R=1.3, rot=(0, 0, 0)):
    body.torus(pos, R, R * 0.35, "Green", major=10, minor=4, rot=rot)
    x, y, z = pos
    body.box((x, y - 0.25, z - R * 0.9), (R * 0.9, 0.3, R * 0.45), "Red", rot=rot)
    for k in range(4):
        a = k * math.pi / 2 + 0.6
        body.ball((x + math.cos(a) * R, y - 0.35, z + math.sin(a) * R), 0.22, "Red" if k % 2 else "Gold", segs=5, rings=3)


def bulb_line(glow, a, b, count, sag=0.6, size=0.32):
    a, b = Vector(a), Vector(b)
    for i in range(count):
        t = (i + 0.5) / count
        p = a.lerp(b, t) - Vector((0, 0, sag * 4 * t * (1 - t)))
        glow.ball(p, size, "GlowWarm", segs=6, rings=4)


def garland(body, glow, a, b, sag=0.8, thick=0.45, bulbs=8, segs=8):
    """솔잎 가랜드(초록 덩어리 이음) + 금색 전구"""
    a, b = Vector(a), Vector(b)
    for i in range(segs + 1):
        t = i / segs
        p = a.lerp(b, t) - Vector((0, 0, sag * 4 * t * (1 - t)))
        body.ball(p, thick, "Green" if i % 2 == 0 else "GreenPine", scale=(1.4, 1, 1), segs=6, rings=4)
    if bulbs:
        off = Vector((0, -thick * 0.9, -thick * 0.3))
        bulb_line(glow, a + off, b + off, bulbs, sag=sag, size=0.26)


def snow_lumps(body, pts, r=0.9):
    for p in pts:
        body.ball(p, r, "Snow", scale=(1.6, 1.2, 0.6), segs=6, rings=4)


def export_fbx(path, objects):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        o.select_set(True)
    bpy.ops.export_scene.fbx(
        filepath=path,
        use_selection=True,
        axis_forward="-Z",
        axis_up="Y",
        apply_unit_scale=True,
        apply_scale_options="FBX_SCALE_NONE",
        mesh_smooth_type="FACE",
        path_mode="COPY",
        embed_textures=True,
        object_types={"MESH"},
    )
