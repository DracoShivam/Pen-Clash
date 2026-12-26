"""Builds table props (assets/models/props/) and backdrop giants (assets/models/scenery/).

Run: /Applications/Blender.app/Contents/MacOS/Blender --background --python tools/blender/make_props.py [-- id ...]
Props stand on y = 0, centred on X/Z. See README.md in this folder.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from inkkit import INK_FLAT, UP, B, G, K, Model, R, W, build, move, turn

# Lays an (x, y) drawing flat on a table: drawn +y becomes forward (-Z).
FLAT = turn("X", -90.0)
BOLT = [(0.05, 0.5), (0.36, 0.5), (0.16, 0.12), (0.4, 0.12), (-0.2, -0.56), (-0.02, -0.08), (-0.3, -0.08)]


def star(radius, inner=0.48, points=5):
    out = []
    for i in range(points * 2):
        a = math.pi * i / points
        r = radius * (inner if i % 2 else 1.0)
        out.append((math.sin(a) * r, math.cos(a) * r))
    return out


def scaled(outline, k):
    return [(x * k, y * k) for x, y in outline]


# --- Props ---------------------------------------------------------------------


def book():
    m = Model()
    m.box((0.03, 0.25, 0), (2.02, 0.34, 2.82), W, 0.02)
    for y in (0.19, 0.31):
        m.box((0.06, y, 0), (2.0, 0.04, 2.83), INK_FLAT, 0.005)
    m.box((0, 0.05, 0), (2.2, 0.1, 3.0), R, 0.03)
    m.box((0, 0.45, 0), (2.2, 0.1, 3.0), R, 0.03)
    m.box((-1.04, 0.25, 0), (0.12, 0.48, 3.0), R, 0.04)
    m.box((-0.72, 0.5, 0), (0.2, 0.03, 2.98), G, 0.01)
    # Elastic strap, name label, sticker, ribbon.
    m.box((0.82, 0.265, 0), (0.13, 0.53, 3.05), B, 0.02)
    m.box((0.05, 0.505, -0.75), (1.0, 0.03, 0.62), W, 0.01)
    m.box((0.05, 0.522, -0.85), (0.72, 0.014, 0.06), INK_FLAT, 0.004)
    m.box((-0.05, 0.522, -0.66), (0.5, 0.014, 0.06), INK_FLAT, 0.004)
    m.plate(star(0.5), 0.05, INK_FLAT, 0.01, move(0.05, 0.5, 0.55) @ turn("Y", 14) @ FLAT)
    m.plate(star(0.4), 0.05, B, 0.01, move(0.05, 0.515, 0.55) @ turn("Y", 14) @ FLAT)
    m.box((-0.3, 0.2, 1.52), (0.12, 0.02, 0.3), G, 0.005)
    return m


def eraser():
    m = Model()
    m.box((0, 0.2, 0), (0.9, 0.36, 0.46), R, 0.07)
    m.box((0.12, 0.2, 0), (0.56, 0.4, 0.5), G, 0.02)
    m.box((0.12, 0.2, 0), (0.24, 0.412, 0.512), W, 0.015)
    m.plate(scaled(BOLT, 0.3), 0.03, INK_FLAT, 0.006, move(0.1, 0.405, 0) @ turn("Y", 20) @ FLAT)
    return m


def mug():
    m = Model()
    m.lathe([(0.0, 0.42, K), (0.05, 0.47, R), (0.34, 0.53, K), (0.38, 0.535, W), (0.8, 0.545, K), (0.84, 0.545, R),
             (1.12, 0.55, G), (1.2, 0.55, G), (1.2, 0.46, G), (1.12, 0.45, W), (0.98, 0.44, K), (0.975, 0.42, B)], 22, 0.018, UP)
    m.tube([(0.5 + math.sin(a) * 0.34, 0.6 - math.cos(a) * 0.33, 0) for a in [math.pi * i / 9 for i in range(10)]], 0.085, G, 9)
    for side in (90, 270):
        m.plate(scaled(BOLT, 0.46), 0.07, B, 0.01, turn("Y", side) @ move(0, 0.6, 0.535))
    return m


def sharpener():
    m = Model()
    base = [(-0.3, 0.0), (0.3, 0.0), (0.3, 0.34), (-0.3, 0.42)]
    pts = []
    for x, y in base:
        for z in (-0.24, 0.24):
            pts += [(x * 0.93, y * 0.98 + 0.004, z), (x, 0.02 + y * 0.9, z * 0.9)]
    m.hull(pts, R)
    # Grip dents, blade, screw, pencil hole with shavings collar.
    for z in (-0.235, 0.235):
        for x in (-0.12, 0.0, 0.12):
            m.box((x, 0.16, z), (0.05, 0.2, 0.04), G, 0.012)
    m.box((0.02, 0.395, 0.0), (0.46, 0.035, 0.24), W, 0.01, turn("Z", -7.0) @ move(0, 0.0, 0))
    m.lathe([(0.0, 0.07, B), (0.06, 0.065, B)], 12, 0.012, move(0.0, 0.4, 0.0) @ UP)
    m.box((0.0, 0.463, 0.0), (0.1, 0.012, 0.022), INK_FLAT, 0.003)
    m.lathe([(0.0, 0.14, G), (0.05, 0.13, K), (0.052, 0.1, K)], 14, 0.012, move(-0.29, 0.2, 0) @ turn("Y", -90))
    return m


def ruler():
    m = Model()
    m.box((0, 0.05, 0), (0.5, 0.1, 4.0), R, 0.02)
    m.box((-0.19, 0.055, 0), (0.1, 0.104, 3.98), W, 0.01)
    for i in range(19):
        width = 0.24 if i % 3 == 0 else 0.13
        m.box((0.23 - width * 0.5, 0.1, -1.8 + i * 0.2), (width, 0.022, 0.04), INK_FLAT, 0.004)
    for z in (-1.9, 1.9):
        m.box((0, 0.05, z), (0.52, 0.115, 0.16), G, 0.015)
    return m


def sticky_notes():
    m = Model()
    for i, color in enumerate((G, R, B)):
        m.box((0.012 * (i - 1), 0.05 + i * 0.075, 0), (0.86, 0.07, 0.86), color, 0.014, turn("Y", (i - 1) * 3.0))
    # Loose top sheet with a curled corner.
    m.hull([(-0.42, 0.232, -0.42), (0.42, 0.232, -0.42), (-0.42, 0.232, 0.42), (0.2, 0.232, 0.42), (0.42, 0.232, 0.2),
            (-0.42, 0.25, -0.42), (0.42, 0.25, -0.42), (-0.42, 0.25, 0.42), (0.2, 0.25, 0.42), (0.42, 0.25, 0.2)], W)
    m.hull([(0.2, 0.25, 0.42), (0.42, 0.25, 0.2), (0.24, 0.34, 0.24), (0.18, 0.25, 0.4), (0.4, 0.25, 0.18)], R)
    m.plate(star(0.25, 0.4, 5), 0.03, INK_FLAT, 0.005, move(-0.08, 0.255, -0.06) @ turn("Y", -12) @ FLAT)
    return m


def tape_roll():
    m = Model()
    m.lathe([(0.0, 0.53, R), (0.02, 0.55, R), (0.38, 0.55, R), (0.4, 0.53, R), (0.4, 0.4, K), (0.4, 0.375, W), (0.4, 0.3, W), (0.0, 0.3, W),
             (0.0, 0.375, K), (0.0, 0.4, R)], 26, 0.012, UP, closed=True)
    # Zig-zag label on top and the loose end.
    for i in range(8):
        m.box((0.465, 0.4, 0), (0.07, 0.02, 0.17), B, 0.005, turn("Y", i * 45.0))
    m.box((0.12, 0.2, -0.56), (0.34, 0.36, 0.035), G, 0.01, turn("Y", 6))
    return m


def pencil(m, xf, length, radius, body, tail):
    m.lathe([(0.0, 0.0, tail), (0.0, radius * 0.95, tail), (radius * 1.4, radius * 0.95, K), (radius * 1.5, radius * 1.04, W),
             (radius * 2.6, radius * 1.04, K), (radius * 2.7, radius, body), (length - radius * 3.2, radius, W),
             (length - radius * 1.1, radius * 0.36, K), (length, radius * 0.05, K)], 6, radius * 0.08, xf)


def pencil_cup():
    m = Model()
    m.lathe([(0.0, 0.42, G), (0.08, 0.45, G), (0.2, 0.46, K), (0.23, 0.455, R), (0.72, 0.475, K), (0.75, 0.48, G),
             (0.94, 0.5, G), (0.94, 0.42, G), (0.86, 0.41, K), (0.8, 0.38, K)], 20, 0.015, UP)
    for i in range(6):
        m.plate(star(0.12), 0.04, B, 0.006, turn("Y", i * 60.0) @ move(0, 0.47, 0.462))
    for x, z, lean, spin, height, body in ((-0.16, 0.05, 10, 20, 1.42, B), (0.14, 0.14, -9, 80, 1.3, W), (0.08, -0.17, -7, 200, 1.38, R)):
        pencil(m, move(x, 0.1, z) @ turn("Z", lean) @ turn("Y", spin) @ UP, height, 0.1, body, G)
    return m


# --- Backdrop giants -------------------------------------------------------------


def giant_pencil():
    """12 long, stands on its eraser."""
    m = Model()
    pencil(m, UP, 12.0, 0.9, R, B)
    m.lathe([(5.0, 0.93, G), (5.9, 0.93, G)], 6, 0.03, UP)
    return m


def spray_can():
    """The bookshelf's resident graffiti artist. 5 tall."""
    m = Model()
    m.lathe([(0.0, 0.95, W), (0.12, 1.02, W), (0.25, 1.02, K), (0.32, 1.0, R), (1.2, 1.0, K), (1.28, 1.0, G), (2.6, 1.0, K), (2.68, 1.0, R),
             (3.5, 1.0, K), (3.55, 1.03, W), (3.72, 1.03, W), (4.05, 0.62, K), (4.12, 0.5, B), (4.6, 0.46, B), (4.7, 0.36, B)], 20, 0.04, UP)
    m.box((0, 4.42, 0.45), (0.2, 0.2, 0.14), INK_FLAT, 0.03)
    for side in (0, 120, 240):
        m.plate(scaled(BOLT, 1.35), 0.2, B, 0.04, turn("Y", side) @ move(0, 1.95, 0.97))
    return m


def sticker_star():
    m = Model()
    m.plate(star(1.25, 0.52), 0.22, W, 0.05)
    m.plate(star(0.98, 0.5), 0.34, R, 0.05)
    return m


def sticker_bolt():
    m = Model()
    m.plate(scaled([(0.0, 0.62), (0.5, 0.62), (0.3, 0.22), (0.58, 0.22), (-0.34, -0.8), (-0.12, -0.18), (-0.46, -0.18)], 2.0), 0.22, W, 0.05)
    m.plate(scaled(BOLT, 2.0), 0.34, R, 0.05)
    return m


def sticker_burst():
    """Comic impact burst with a blunt exclamation mark."""
    m = Model()
    m.plate(star(1.9, 0.68, 11), 0.2, W, 0.05)
    m.plate(star(1.55, 0.68, 11), 0.32, R, 0.05)
    m.plate([(-0.24, 0.8), (0.24, 0.8), (0.13, -0.18), (-0.13, -0.18)], 0.44, B, 0.04)
    m.box((0, -0.52, 0), (0.3, 0.3, 0.44), B, 0.04)
    return m


build("props", {"book": book, "eraser": eraser, "mug": mug, "sharpener": sharpener, "ruler": ruler,
                "sticky_notes": sticky_notes, "tape_roll": tape_roll, "pencil_cup": pencil_cup})
build("scenery", {"giant_pencil": giant_pencil, "spray_can": spray_can, "sticker_star": sticker_star,
                  "sticker_bolt": sticker_bolt, "sticker_burst": sticker_burst})
