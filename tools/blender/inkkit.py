"""Tiny mesh kit for INK PUNK models (used by make_pens.py and make_props.py).

Everything is authored in GODOT axes (X right, Y up, -Z forward) and converted on
export, so numbers here match what you see in the engine.

Colours are masks, not final colours. The shader swaps them for the skin's colours:
    R primary, G secondary, B accent, K ink trim, W paper trim, INK_FLAT ink without outline
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

R = (1.0, 0.0, 0.0, 1.0)
G = (0.0, 1.0, 0.0, 1.0)
B = (0.0, 0.0, 1.0, 1.0)
K = (0.0, 0.0, 0.0, 1.0)
W = (1.0, 1.0, 1.0, 1.0)
# Ink drawn ON something (ticks, text, screw slots): alpha 0 tells the outline shader to skip it.
INK_FLAT = (0.0, 0.0, 0.0, 0.0)

SHARP_CORNER_DEG = 25.0
POLE_RADIUS = 1e-5
# Per-vertex nudge (in segments) that makes ribs wide and grooves narrow.
FLUTE_SKEW = (-0.55, 0.55, 0.15, -0.15)

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def move(x=0.0, y=0.0, z=0.0):
    return Matrix.Translation((x, y, z))


def turn(axis, degrees):
    return Matrix.Rotation(math.radians(degrees), 4, axis)


# Lathe axis helper: parts are spun around Z; UP stands them on the Y axis instead
# (profile "z" becomes height).
UP = turn("X", -90.0)


def _chamfer(profile, bevel):
    """Cut every hard corner of a lathe profile so smooth normals stay clean."""
    out = [profile[0]]
    for i in range(1, len(profile) - 1):
        prev, here, nxt = (Vector(profile[j][:2]) for j in (i - 1, i, i + 1))
        a, b = prev - here, nxt - here
        if a.length < 1e-6 or b.length < 1e-6:
            out.append(profile[i])
            continue
        if 180.0 - math.degrees(a.angle(b)) < SHARP_CORNER_DEG:
            out.append(profile[i])
            continue
        p = here + a.normalized() * min(bevel, a.length * 0.35)
        q = here + b.normalized() * min(bevel, b.length * 0.35)
        out.append((p.x, p.y, profile[i - 1][2]))
        out.append((q.x, q.y, profile[i][2]))
    out.append(profile[-1])
    return out


class Model:
    """Collects painted parts, then exports them as one glb."""

    def __init__(self):
        self.verts, self.faces, self.colors = [], [], []

    def _add(self, verts, faces, colors, xf):
        base = len(self.verts)
        self.verts += [xf @ Vector(v) for v in verts]
        self.faces += [[base + i for i in f] for f in faces]
        self.colors += colors

    def lathe(self, profile, segs=16, bevel=0.012, xf=Matrix(), flutes=0, flute_depth=0.0, flute_color=K, closed=False):
        """Spin a profile around Z. profile = [(z, radius, colour)]; a colour paints the
        band from its point to the next one. flutes cuts that many grooves painted flute_color
        (flute_depth = fraction of the radius). closed makes a ring."""
        if flutes:
            segs = flutes * 4
        if closed:
            points = list(profile) + [profile[0]]
        else:
            points = [(profile[0][0], 0.0, profile[0][2])] + list(profile) + [(profile[-1][0], 0.0, profile[-1][2])]
            if profile[0][1] <= POLE_RADIUS:
                points = points[1:]
            if profile[-1][1] <= POLE_RADIUS:
                points = points[:-1]
        points = _chamfer(points, bevel)
        if closed:
            points = points[:-1]
        verts, rings = [], []
        for z, r, _ in points:
            if r <= POLE_RADIUS:
                rings.append([len(verts)] * segs)
                verts.append((0.0, 0.0, z))
                continue
            rings.append([len(verts) + s for s in range(segs)])
            for s in range(segs):
                a = math.tau * (s + 0.5 + (FLUTE_SKEW[s % 4] if flutes else 0.0)) / segs
                rr = r * (1.0 - flute_depth) if flutes and s % 4 >= 2 else r
                verts.append((math.cos(a) * rr, math.sin(a) * rr, z))
        faces, colors = [], []
        for i in range(len(points) if closed else len(points) - 1):
            lo, hi = rings[i], rings[(i + 1) % len(points)]
            for s in range(segs):
                t = (s + 1) % segs
                face = list(dict.fromkeys((lo[s], lo[t], hi[t], hi[s])))
                if len(face) >= 3:
                    faces.append(face)
                    colors.append(flute_color if flutes and s % 4 == 2 else points[i][2])
        self._add(verts, faces, colors, xf)

    def hull(self, points, color, xf=Matrix()):
        """Convex solid wrapped around a set of points."""
        bm = bmesh.new()
        for p in points:
            bm.verts.new(p)
        out = bmesh.ops.convex_hull(bm, input=bm.verts)
        unused = [v for v in out["geom_interior"] if isinstance(v, bmesh.types.BMVert)]
        bmesh.ops.delete(bm, geom=unused, context="VERTS")
        bm.verts.index_update()
        verts = [tuple(v.co) for v in bm.verts]
        faces = [[v.index for v in f.verts] for f in bm.faces]
        bm.free()
        self._add(verts, faces, [color] * len(faces), xf)

    def box(self, center, size, color, bevel=0.02, xf=Matrix()):
        """Chamfered box."""
        h = [s * 0.5 for s in size]
        b = min(bevel, min(h) * 0.6)
        pts = []
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    for inset in range(3):
                        p = [h[k] - (0.0 if k == inset else b) for k in range(3)]
                        pts.append((sx * p[0], sy * p[1], sz * p[2]))
        self.hull(pts, color, xf @ move(*center))

    def plate(self, outline, thickness, color, bevel=0.02, xf=Matrix()):
        """Extrude a 2D outline [(x, y)] along Z, any shape (stars, bolts, nibs)."""
        n = len(outline)
        cx = sum(p[0] for p in outline) / n
        cy = sum(p[1] for p in outline) / n
        reach = max(math.hypot(p[0] - cx, p[1] - cy) for p in outline)
        k = 1.0 - bevel / reach
        h = thickness * 0.5
        b = min(bevel, h * 0.6)
        verts = []
        for z, s in ((-h, k), (-h + b, 1.0), (h - b, 1.0), (h, k)):
            verts += [(cx + (x - cx) * s, cy + (y - cy) * s, z) for x, y in outline]
        faces = [list(range(n))[::-1], list(range(3 * n, 4 * n))]
        for ring in range(3):
            for i in range(n):
                j = (i + 1) % n
                faces.append([ring * n + i, ring * n + j, (ring + 1) * n + j, (ring + 1) * n + i])
        self._add(verts, faces, [color] * len(faces), xf)

    def tube(self, path, radius, color, segs=8, xf=Matrix()):
        """Round tube along a list of points."""
        pts = [Vector(p) for p in path]
        verts, faces = [], []
        side = None
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            if side is None:
                side = d.orthogonal().normalized()
            side = (side - d * side.dot(d)).normalized()
            up = d.cross(side)
            for s in range(segs):
                a = math.tau * s / segs
                verts.append(tuple(p + (side * math.cos(a) + up * math.sin(a)) * radius))
        for i in range(len(pts) - 1):
            for s in range(segs):
                t = (s + 1) % segs
                faces.append([i * segs + s, i * segs + t, (i + 1) * segs + t, (i + 1) * segs + s])
        faces.append(list(range(segs))[::-1])
        faces.append([(len(pts) - 1) * segs + s for s in range(segs)])
        self._add(verts, faces, [color] * len(faces), xf)

    def export(self, folder, name):
        """Write assets/models/<folder>/<name>.glb."""
        bpy.ops.wm.read_factory_settings(use_empty=True)
        mesh = bpy.data.meshes.new(name)
        # Godot (x, y, z) -> Blender (x, -z, y); the glTF exporter undoes this.
        mesh.from_pydata([(v.x, -v.z, v.y) for v in self.verts], [], self.faces)
        layer = mesh.color_attributes.new("Mask", "BYTE_COLOR", "CORNER")
        for poly in mesh.polygons:
            for loop in poly.loop_indices:
                layer.data[loop].color = self.colors[poly.index]
        mesh.color_attributes.active_color = layer
        mesh.color_attributes.render_color_index = 0
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
        bm.to_mesh(mesh)
        bm.free()
        mesh.shade_smooth()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        # Big flat faces own the normals; chamfers blend. One normal per vertex = no torn outlines.
        weighted = obj.modifiers.new("Weighted", "WEIGHTED_NORMAL")
        weighted.weight = 100
        weighted.keep_sharp = False
        path = os.path.join(ROOT, "assets", "models", folder, name + ".glb")
        os.makedirs(os.path.dirname(path), exist_ok=True)
        bpy.ops.export_scene.gltf(
            filepath=path, export_format="GLB", export_apply=True, export_yup=True,
            export_normals=True, export_materials="NONE", export_animations=False,
            export_vertex_color="ACTIVE",
        )
        tris = sum(len(p.vertices) - 2 for p in mesh.polygons)
        print("INKKIT %s/%s tris=%d" % (folder, name, tris))


def build(folder, makers):
    """Run every maker, or only the ids given after `--` on the command line."""
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for name, maker in makers.items():
        if not wanted or name in wanted:
            maker().export(folder, name)
