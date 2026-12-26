"""Builds the six pens into assets/models/pens/. See README.md in this folder.

Run: /Applications/Blender.app/Contents/MacOS/Blender --background --python tools/blender/make_pens.py [-- id ...]
Pens lie along Z, tip towards -Z, centred on the origin. Sizes match the roster in docs/DESIGN.md.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from inkkit import INK_FLAT, B, G, K, Model, R, W, build, move, turn


# Turns a plate drawn in (x, y) into one lying flat: drawn +y becomes forward (-Z).
FLAT = turn("X", -90.0)


def clip(m, radius, z_root, length, color, width=0.07, ball=None):
    """Pocket clip on top of the barrel, attached at z_root, reaching towards the tip."""
    top = radius + 0.045
    m.box((0, radius, z_root), (width, 0.12, 0.07), color, 0.015)
    m.box((0, top, z_root - length * 0.5), (width, 0.035, length), color, 0.012)
    m.lathe([(-0.045, 0.0, ball or color), (-0.03, 0.035, ball or color), (0.03, 0.035, ball or color), (0.045, 0.0, ball or color)],
            10, 0.01, move(0, top - 0.012, z_root - length + 0.02))


def classic():
    m = Model()
    m.lathe([(-0.75, 0.014, K), (-0.71, 0.024, W), (-0.66, 0.036, W), (-0.52, 0.088, K), (-0.5, 0.1, G),
             (-0.44, 0.106, K), (-0.425, 0.096, K), (-0.41, 0.106, G),
             (-0.35, 0.106, K), (-0.335, 0.096, K), (-0.32, 0.106, G),
             (-0.26, 0.106, K), (-0.235, 0.1, R), (0.16, 0.1, K), (0.18, 0.112, W), (0.25, 0.112, K),
             (0.27, 0.1, R), (0.56, 0.1, W), (0.6, 0.08, K), (0.62, 0.052, B), (0.73, 0.052, B), (0.75, 0.036, B)], 18)
    clip(m, 0.1, 0.52, 0.4, W, 0.065, B)
    return m


def tank():
    m = Model()
    nib = [(sx * 0.085, sy * 0.07, -0.5) for sx in (-1, 1) for sy in (-1, 1)]
    nib += [(sx * 0.08, sy * 0.065, -0.58) for sx in (-1, 1) for sy in (-1, 1)]
    nib += [(-0.076, 0.03, -0.7), (0.076, 0.03, -0.61), (-0.076, -0.055, -0.7), (0.076, -0.055, -0.61)]
    m.hull(nib, B)
    m.lathe([(-0.54, 0.105, K), (-0.47, 0.11, K), (-0.45, 0.14, W), (-0.36, 0.155, W), (-0.34, 0.2, R), (0.08, 0.2, K), (0.14, 0.2, K)], 18, 0.02)
    # Big ribbed cap jammed on the back.
    m.lathe([(0.1, 0.236, G), (0.18, 0.236, G)], 18, 0.014)
    m.lathe([(0.17, 0.24, G), (0.6, 0.24, G)], 18, 0.02, flutes=8, flute_depth=0.1, flute_color=B)
    m.lathe([(0.56, 0.23, B), (0.64, 0.225, B), (0.685, 0.19, B), (0.7, 0.13, B)], 18, 0.02)
    return m


def needle():
    m = Model()
    m.lathe([(-0.6, 0.012, W), (-0.56, 0.016, W), (-0.3, 0.02, W), (-0.29, 0.034, K), (-0.25, 0.038, B), (-0.2, 0.046, B),
             (-0.19, 0.056, K), (-0.17, 0.058, G), (-0.08, 0.07, K), (-0.06, 0.07, R), (0.2, 0.07, K), (0.215, 0.07, W),
             (0.255, 0.07, K), (0.27, 0.07, R), (0.36, 0.07, R)], 14, 0.007)
    m.lathe([(0.33, 0.08, K), (0.35, 0.085, G), (0.5, 0.082, G), (0.53, 0.05, K), (0.55, 0.03, B), (0.57, 0.045, B), (0.6, 0.02, B)], 14, 0.009)
    # Speed fins: a dart that happens to write.
    for side in (0, 120, 240):
        m.plate([(0.0, 0.16), (0.075, 0.02), (0.075, -0.06), (0.0, -0.03)], 0.022, B, 0.006,
                turn("Z", side + 90) @ move(0.07, 0, 0.42) @ FLAT)
    return m


def lancer():
    m = Model()
    # Spear nib: wide shoulders, long point, two tines with an ink slit.
    spear = [(0.0, 0.31), (0.055, 0.15), (0.135, -0.03), (0.1, -0.09), (0.06, -0.12), (0.055, -0.2),
             (-0.055, -0.2), (-0.06, -0.12), (-0.1, -0.09), (-0.135, -0.03), (-0.055, 0.15)]
    m.plate(spear, 0.055, B, 0.014, move(0, 0, -0.49) @ FLAT)
    m.box((0, 0, -0.62), (0.014, 0.064, 0.26), INK_FLAT, 0.003)
    m.lathe([(-0.033, 0.03, INK_FLAT), (0.033, 0.03, INK_FLAT)], 10, 0.004, move(0, 0, -0.47) @ turn("X", 90))
    m.lathe([(-0.36, 0.05, K), (-0.33, 0.066, G), (-0.16, 0.084, G), (-0.14, 0.1, K), (-0.12, 0.104, B), (-0.07, 0.104, K),
             (-0.05, 0.096, R), (0.14, 0.1, R), (0.2, 0.1, K), (0.215, 0.118, B), (0.3, 0.118, K), (0.315, 0.108, R),
             (0.5, 0.102, R), (0.62, 0.086, K), (0.64, 0.094, B), (0.68, 0.094, K), (0.69, 0.06, G), (0.8, 0.012, G)], 18, 0.01)
    # Spear-shaped clip echoing the nib.
    m.box((0, 0.1, 0.56), (0.06, 0.1, 0.06), B, 0.012)
    m.plate([(0.0, 0.25), (0.05, 0.12), (0.024, 0.06), (0.028, -0.14), (-0.028, -0.14), (-0.024, 0.06), (-0.05, 0.12)],
            0.034, B, 0.01, move(0, 0.142, 0.45) @ FLAT)
    return m


def ball(z, radius, color, squash=1.0, steps=5):
    return [(z - math.cos(math.pi * i / steps) * radius * squash, math.sin(math.pi * i / steps) * radius, color) for i in range(steps + 1)]


def bouncer():
    m = Model()
    m.lathe([(-0.55, 0.0, B), (-0.545, 0.03, B), (-0.52, 0.055, B), (-0.46, 0.065, B), (-0.4, 0.065, B)], 12, 0.008)
    m.lathe(ball(-0.31, 0.17, G, 0.85), 16, 0.01)
    # Two fat bellows: squash-and-stretch frozen in plastic.
    m.lathe([(-0.2, 0.11, K), (-0.16, 0.12, R), (-0.12, 0.155, R), (-0.05, 0.155, R), (-0.01, 0.12, K), (0.02, 0.12, R), (0.05, 0.166, R),
             (0.24, 0.168, R), (0.29, 0.14, K), (0.33, 0.13, K)], 16, 0.014)
    m.lathe(ball(0.4, 0.17, B, 0.88, 6), 16, 0.01)
    return m


def spinner():
    m = Model()
    m.lathe([(-0.85, 0.014, W), (-0.77, 0.018, W), (-0.76, 0.034, W), (-0.7, 0.04, W), (-0.58, 0.074, K), (-0.55, 0.074, K)], 12, 0.007)
    # Knurled grip.
    m.lathe([(-0.56, 0.086, G), (-0.3, 0.086, G)], 12, 0.008, flutes=6, flute_depth=0.13, flute_color=B)
    m.lathe([(-0.3, 0.076, K), (-0.27, 0.08, R), (0.56, 0.08, K), (0.59, 0.08, K)], 14, 0.007)
    # Spin weights: fat rings that make it read as a baton.
    for z in (-0.19, 0.4):
        m.lathe([(z - 0.055, 0.108, B), (z - 0.022, 0.124, B), (z + 0.022, 0.124, B), (z + 0.055, 0.108, B)], 16, 0.012)
    m.lathe([(0.57, 0.09, W), (0.67, 0.09, W)], 14, 0.012)
    m.lathe([(0.65, 0.076, B), (0.78, 0.08, B), (0.83, 0.06, B), (0.85, 0.0, B)], 14, 0.01)
    side = turn("Z", -60)
    m.box((0, 0.122, 0.25), (0.055, 0.034, 0.34), W, 0.01, side)
    return m


build("pens", {"classic": classic, "tank": tank, "needle": needle, "lancer": lancer, "bouncer": bouncer, "spinner": spinner})
