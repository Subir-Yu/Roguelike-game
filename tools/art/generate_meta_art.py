#!/usr/bin/env python3
"""Procedural pixel-art generator for the 绯月剑姬 / 磁吸符 / 腥红与聚宝 series.

Pure Python + Pillow, no external image service and no source photographs.
The drawings reuse the shared toolkit of ``tools/art/generate_expansion_art.py``
(crisp non-antialiased primitives, 1px ink outline, same wuxia palette) so the
new pieces sit next to the existing expansion art without a style jump.

Outputs (all RGBA PNG, transparent background where applicable)
---------------------------------------------------------------
  assets/art/ui/weapon_icons/blood_blade.png     64x64   (base plate)
  assets/art/ui/weapon_icons/coin_darts.png      64x64   (base plate)
  assets/art/ui/weapon_icons/blood_river.png     64x64   (gold octagon plate, evolved)
  assets/art/ui/weapon_icons/money_storm.png     64x64   (gold octagon plate, evolved)
  assets/art/ui/card_art/blood_blade.png        256x128
  assets/art/ui/card_art/blood_river.png        256x128
  assets/art/ui/card_art/coin_darts.png         256x128
  assets/art/ui/card_art/money_storm.png        256x128
  assets/art/ui/card_art/gilded_luck.png        256x128
  assets/art/ui/card_art/soul_siphon.png        256x128
  assets/art/characters/blade_dancer/frames/{idle_0,idle_1,walk_0..walk_3}.png 32x32
  assets/art/pickups/magnet/frames/{magnet_0,magnet_1}.png 16x20

Usage
-----
  python tools/art/generate_meta_art.py                # everything
  python tools/art/generate_meta_art.py --only icons
  python tools/art/generate_meta_art.py --only cards
  python tools/art/generate_meta_art.py --only character
  python tools/art/generate_meta_art.py --only pickups
"""
from __future__ import annotations

import argparse
import math
import random
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

_HERE = Path(__file__).resolve().parent
if str(_HERE) not in sys.path:
    sys.path.insert(0, str(_HERE))

import generate_expansion_art as base  # noqa: E402  (existing shared toolkit)
from generate_expansion_art import (  # noqa: E402
    CY,
    CY_D,
    CY_H,
    CY_L,
    CY_M,
    GD,
    GM,
    GOLD,
    GOLD_H,
    GOLD_L,
    INK,
    PLATE_INK,
    RH,
    RL,
    R,
    RM,
    RD,
    WHITE,
    Layer,
    _seed,
    _star4,
    add_layer,
    alpha,
    arcs_crescent,
    bezier,
    capsule,
    clamp,
    dither_gradient,
    mix,
    outlined,
    petal,
    rgb,
    sh,
    soft_glow,
    stamp,
)

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "assets" / "art"
UI = ART / "ui"

# ===========================================================================
# Palette extensions — same saturation / value ranges as the expansion art.
# ===========================================================================
# blood / crimson steel
BLOOD_D = rgb("#4a1022")
BLOOD_M = rgb("#8a1c34")
BLOOD = rgb("#c6263e")
BLOOD_L = rgb("#f24a5a")
BLOOD_H = rgb("#ff9ea4")
BLOOD_C = rgb("#ffe6dc")
BLADE_LIGHT = rgb("#ffece8")
BLADE_BODY = rgb("#ffd5d1")
BLADE_SHADE = rgb("#f08a96")
BLADE_FULL = rgb("#c23a54")
BLADE_SPINE = rgb("#9c1e3a")
BLADE_EDGE = rgb("#fffaf4")
STEEL_DIM = rgb("#ffc9cc")
STEEL_DIM_SH = rgb("#d9788a")
STEEL_DIM_FULL = rgb("#a82c48")

# coin / treasure gold
COIN_D = rgb("#5c3a17")
COIN_M = rgb("#8f5e24")
COIN = rgb("#d7a14f")
COIN_L = rgb("#f6c35a")
COIN_H = rgb("#ffe89a")
COIN_C = rgb("#fffbe2")
COIN_SH = rgb("#e08f2c")
COIN_RED = rgb("#c8402a")

# soul violet
SOUL_V = rgb("#b58cff")
SOUL_VL = rgb("#e8d6ff")
SOUL_P = rgb("#ffb4c4")

# ===========================================================================
# Small drawing helpers
# ===========================================================================
def _droplet(layer, x, y, ang_deg, ln, c, hi=None):
    """Teardrop: round head at (x, y), tail towards ang_deg, length ln."""
    a = math.radians(ang_deg)
    ca, sa = math.cos(a), math.sin(a)
    w = max(0.8, ln * 0.36)
    tx, ty = x + ca * ln, y + sa * ln
    nx, ny = -sa, ca
    bx, by = x + ca * w * 0.55, y + sa * w * 0.55
    layer.poly([(bx + nx * w, by + ny * w), (tx, ty), (bx - nx * w, by - ny * w)], c)
    layer.circle(x, y, w, c)
    if hi is not None:
        layer.px(x - w * 0.35, y - w * 0.35, hi)
    return layer


def _ribbon_band(layer, pts, w0, w1, c, taper_start=0.0, taper_end=0.12, hi=None, hi_shift=-0.35):
    """Tapered ribbon following a polyline (widths in pixels, w0 at start, w1 at end)."""
    n = len(pts) - 1
    if n < 2:
        return layer
    left, right, hi_pts = [], [], []
    for i, (x, y) in enumerate(pts):
        t = i / n
        x2, y2 = pts[min(n, i + 1)]
        x1, y1 = pts[max(0, i - 1)]
        dx, dy = x2 - x1, y2 - y1
        dist = math.hypot(dx, dy) or 1.0
        nx, ny = -dy / dist, dx / dist
        w = (w0 + (w1 - w0) * t) * 0.5
        if taper_start > 0:
            w *= min(1.0, (0.12 + t) / taper_start) ** 0.75
        if taper_end > 0:
            w *= min(1.0, (0.12 + (1.0 - t)) / taper_end) ** 0.75
        left.append((x + nx * w, y + ny * w))
        right.append((x - nx * w, y - ny * w))
        hi_pts.append((x + nx * w * hi_shift, y + ny * w * hi_shift))
    layer.poly(left + right[::-1], c)
    if hi is not None:
        layer.line(hi_pts, hi, 1)
    return layer


def _stamped(dst, draw_fn, ink=PLATE_INK):
    """Draw a sub-part on its own layer, ink-outline it, composite onto dst."""
    part = Layer(dst.w, dst.h)
    draw_fn(part)
    stamp(dst, part, ink)
    return dst


# ===========================================================================
# Shared motifs — sabers, cash coins, sycee ingots
# ===========================================================================
def _saber(part, gx, gy, ang_deg, ln, w, cols, curve=-0.11, guard=True, grip=0.0, guard_w=None, gem=None):
    """Curved saber whose guard sits at (gx, gy) pointing along ang_deg (y-down, degrees).

    ln / w / guard_w / grip are in pixels (already scaled). ``cols`` keys:
    light, body, shade, ridge, fuller, spine, edge (+ optional guard/grip overrides).
    """
    a = math.radians(ang_deg)
    ca, sa = math.cos(a), math.sin(a)
    nx, ny = -sa, ca
    gw = guard_w if guard_w is not None else max(2.2, w * 1.75)
    n = 40
    P, M, C = [], [], []
    for i in range(n + 1):
        t = i / n
        u = t * ln
        v = curve * ln * t * t
        if t < 0.70:
            hw = w * (0.84 + 0.16 * math.sin(math.pi * min(1.0, t / 0.70)))
        else:
            hw = w * (1.0 - ((t - 0.70) / 0.30) ** 1.45) * 0.99
        hw = max(0.0, hw)
        cx_ = gx + u * ca + v * nx
        cy_ = gy + u * sa + v * ny
        C.append((cx_, cy_))
        P.append((cx_ + nx * hw, cy_ + ny * hw))
        M.append((cx_ - nx * hw, cy_ - ny * hw))

    # grip (behind the guard)
    if grip > 0:
        g0 = (gx - grip * ca, gy - grip * sa)
        capsule(part, g0, (gx + 0.04 * ln * ca, gy + 0.04 * ln * sa), max(1.0, w * 0.5), max(1.0, w * 0.52), cols.get("grip", BLOOD_M))
        wraps = 3
        for k in range(wraps):
            tt = (k + 0.8) / (wraps + 0.6)
            wx_, wy_ = gx - grip * ca * (1 - tt), gy - grip * sa * (1 - tt)
            part.line([(wx_ + nx * w * 0.6, wy_ + ny * w * 0.6), (wx_ - nx * w * 0.6, wy_ - ny * w * 0.6)], cols.get("wrap", BLOOD_D), 1)
        px_, py_ = gx - grip * ca - 0.25 * ca, gy - grip * sa - 0.25 * sa
        pr = max(1.3, w * 0.66)
        part.circle(px_, py_, pr, GOLD)
        part.circle(px_ - 0.3, py_ - 0.3, pr * 0.55, GOLD_L)
        part.px(px_ - 0.4, py_ - 0.4, GOLD_H)

    # blade: spine half in shade, cutting half in body tone
    part.poly(P + M[::-1], cols["shade"])
    C2 = [(C[i][0] + (0.0) * nx, C[i][1]) for i in range(n + 1)]
    body = []
    for i in range(n + 1):
        t = i / n
        u = t * ln
        v = curve * ln * t * t
        bx, by = gx + u * ca + v * nx, gy + u * sa + v * ny
        hw = (P[i][0] - C[i][0]) * nx + (P[i][1] - C[i][1]) * ny
        body.append((bx - nx * hw * 0.10, by - ny * hw * 0.10))
    part.poly(body + M[::-1], cols["body"])
    # darker spine crest
    spine = [(P[i][0] - nx * 0.55, P[i][1] - ny * 0.55) for i in range(n + 1)]
    part.line(spine[1:-1], cols["spine"], 1)
    # bright cutting edge + ridge highlight
    ridge = [(M[i][0] + nx * 0.75, M[i][1] + ny * 0.75) for i in range(4, n + 1)]
    part.line(ridge, cols["ridge"], 1)
    if cols.get("fuller") is not None:
        k = max(3, int(n * 0.56))
        fuller = []
        for i in range(2, k + 1):
            t = i / n
            u = t * ln
            v = curve * ln * t * t
            hw = (P[i][0] - C[i][0]) * nx + (P[i][1] - C[i][1]) * ny
            fuller.append((gx + u * ca + (v + hw * 0.22) * nx, gy + u * sa + (v + hw * 0.22) * ny))
        part.line(fuller, cols["fuller"], 1)
    # tip glint
    tipx, tipy = C[-1]
    part.px(tipx, tipy, cols["edge"])
    if w >= 2.4:
        part.px(tipx - ca * 2.0, tipy - sa * 2.0, cols["edge"])

    # guard (across the blade at the base)
    if guard:
        gcx, gcy = gx + 0.055 * ln * ca, gy + 0.055 * ln * sa
        capsule(part, (gcx + nx * gw * 0.5, gcy + ny * gw * 0.5), (gcx - nx * gw * 0.5, gcy - ny * gw * 0.5), max(1.1, gw * 0.17), max(1.1, gw * 0.17), GOLD)
        capsule(part, (gcx + nx * gw * 0.36 - 0.3, gcy + ny * gw * 0.36 - 0.3), (gcx - nx * gw * 0.36 - 0.3, gcy - ny * gw * 0.36 - 0.3), max(0.55, gw * 0.075), max(0.55, gw * 0.075), GOLD_H)
        part.circle(gcx, gcy, max(1.0, gw * 0.2), gem or BLOOD_L)
        part.px(gcx - 0.5, gcy - 0.5, WHITE)
    return C[-1]


SABER_BLOOD = dict(light=BLADE_LIGHT, body=BLADE_BODY, shade=BLADE_SHADE, ridge=BLADE_EDGE, fuller=BLADE_FULL, spine=BLADE_SPINE, edge=WHITE, grip=BLOOD_M, wrap=BLOOD_D)
SABER_RIVER = dict(light=BLADE_LIGHT, body=BLADE_LIGHT, shade=BLADE_SHADE, ridge=WHITE, fuller=BLADE_FULL, spine=BLADE_SPINE, edge=WHITE, grip=BLOOD_M, wrap=BLOOD_D)
SABER_PALE = dict(light=BLADE_LIGHT, body=STEEL_DIM, shade=STEEL_DIM_SH, ridge=WHITE, fuller=STEEL_DIM_FULL, spine=BLOOD_M, edge=WHITE, grip=BLOOD_M, wrap=BLOOD_D)

COIN_COLS = dict(d=COIN_D, m=COIN_M, r=COIN, l=COIN_L, h=COIN_H, c=COIN_C)


def _coin_shape(layer, x, y, r, cols, fins=False, plain=False):
    """Square-holed cash coin, optional four dart fins; drawn opaque with a transparent hole."""
    d, m, rr, l, h, c = cols["d"], cols["m"], cols["r"], cols["l"], cols["h"], cols["c"]
    if fins:
        for ang in (45, 135, 225, 315):
            a = math.radians(ang)
            tip = (x + math.cos(a) * r * 1.40, y + math.sin(a) * r * 1.40)
            b0 = (x + math.cos(a) * r * 0.86 - math.sin(a) * r * 0.24, y + math.sin(a) * r * 0.86 + math.cos(a) * r * 0.24)
            b1 = (x + math.cos(a) * r * 0.86 + math.sin(a) * r * 0.24, y + math.sin(a) * r * 0.86 - math.cos(a) * r * 0.24)
            layer.poly([b0, tip, b1], l)
            # lit face of the fin
            mid = (x + math.cos(a) * r * 1.0, y + math.sin(a) * r * 1.0)
            layer.line([mid, tip], h, 1)
            layer.px(b0[0] * 0.45 + b1[0] * 0.15 + tip[0] * 0.4, b0[1] * 0.45 + b1[1] * 0.15 + tip[1] * 0.4, c)
    layer.circle(x, y, r, d)
    layer.circle(x, y, r - max(0.6, r * 0.10), m)
    layer.circle(x, y, r - max(1.1, r * 0.19), rr)
    layer.circle(x, y, r - max(1.6, r * 0.29), l)
    if not plain:
        # lit crescent (upper-left) then restore the face to leave a gold rim highlight
        layer.circle(x - r * 0.20, y - r * 0.20, r * 0.60, h)
        layer.circle(x - r * 0.02, y - r * 0.02, r * 0.56, l)
        # warm shade on the lower-right
        layer.ell(x + r * 0.36, y + r * 0.42, r * 0.46, r * 0.30, rr)
        layer.circle(x - r * 0.10, y - r * 0.10, r * 0.52, l)
    # square hole
    side = r * 0.46
    layer.cut_rect(x - side, y - side, x + side, y + side)
    layer.circle(x - r * 0.46, y - r * 0.44, max(0.55, r * 0.14), c)
    layer.px(x - r * 0.30, y - r * 0.62, c)
    return layer


def _stamped_coin(dst, x, y, r, fins=False, cols=None, plain=False):
    _stamped(dst, lambda p: _coin_shape(p, x, y, r, cols or COIN_COLS, fins, plain))
    return dst


INGOT_COLS = dict(shape=COIN, body=COIN, lit=COIN_L, hi=COIN_H, spec=COIN_C, shade=COIN_SH, dark=COIN_M, crease=COIN_M)


def _ingot_shape(layer, x, y, k, cols=None):
    """Gold sycee (元宝) — boat-shaped body with a plump central bump. k = pixels per local unit."""
    cols = cols or INGOT_COLS
    body = [(-12.2, -5.0), (-10.8, -1.8), (-8.2, 2.2), (-4.6, 4.8), (-0.2, 5.9), (4.4, 5.6), (8.2, 3.6), (10.8, 0.4), (12.4, -3.4), (12.6, -5.4), (10.0, -4.4), (7.0, -3.2), (3.6, -2.4), (0.0, -2.1), (-3.6, -2.4), (-7.0, -3.4), (-10.0, -4.4)]
    lit = [(-11.3, -4.6), (-10.0, -1.5), (-7.6, 2.0), (-4.2, 4.2), (-0.2, 5.05), (3.9, 4.8), (7.5, 2.95), (9.9, 0.15), (11.3, -2.9), (-2.0, -1.6), (-7.0, -2.6)]
    T = lambda pts: [(x + u * k, y + v * k) for u, v in pts]
    layer.poly(T(body), cols["body"])
    layer.poly(T(lit), cols["lit"])
    # bump
    layer.ell(x, y - 3.0 * k, 5.6 * k, 2.8 * k, cols["lit"])
    layer.ell(x - 0.7 * k, y - 3.6 * k, 4.3 * k, 2.0 * k, cols["hi"])
    layer.ell(x - 1.8 * k, y - 4.2 * k, 2.0 * k, 0.85 * k, cols["spec"])
    # darkened underside / right flank
    layer.poly(T([(8.2, 3.6), (10.8, 0.4), (12.4, -3.4), (12.6, -5.4), (10.4, -4.4), (9.6, -1.6), (7.6, 1.3), (4.6, 3.1), (0.4, 3.8), (-3.6, 3.4), (-7.0, 1.6), (-5.8, 3.4), (-2.6, 4.9), (1.6, 5.2)]), cols["shade"])
    layer.poly(T([(4.4, 5.6), (8.2, 3.6), (7.0, 3.0), (3.2, 4.3), (-0.2, 4.5), (-4.0, 3.8), (-4.6, 4.8), (-0.2, 5.9)]), cols["dark"])
    # rim highlight along the smiling top edge
    rim = [(-11.6, -4.6), (-9.8, -3.5), (-6.8, -2.5), (-3.4, -1.8), (0.0, -1.5), (3.6, -1.7), (7.0, -2.4), (10.0, -3.5), (11.8, -4.6)]
    layer.line(T(rim), cols["hi"], max(1, int(round(k * 1.05))))
    layer.line(T([(-10.6, -4.0), (-8.2, -2.8), (-5.2, -1.9)]), cols["spec"], 1)
    # crease under the bump
    layer.line(T([(-4.4, -1.0), (-2.0, -0.55), (0.6, -0.45), (3.2, -0.7), (5.0, -1.2)]), cols["crease"], 1)
    # stamped coin medallion on the bump
    mx, my = x - 0.2 * k, y - 3.3 * k
    layer.circle(mx, my, 1.45 * k, cols["dark"])
    layer.circle(mx, my, 1.05 * k, cols["spec"])
    layer.rect(mx - 0.45 * k, my - 0.45 * k, mx + 0.45 * k, my + 0.45 * k, cols["dark"])
    return layer


# ===========================================================================
# Emblems — 32x32 logical face for icons, 128x64 logical scene for cards
# ===========================================================================
def em_blood_blade(em, fx, cx, cy, s, rich=False):
    """血饮刀 — a blood-red saber cleaving through a crimson crescent slash."""
    col = BLOOD_L
    # sweeping blood crescent (the slash trail behind the blade)
    arcs_crescent(em, cx - 1.2 * s, cy + 0.9 * s, 9.4 * s, 60, 296, 7.0 * s, BLOOD_M, BLOOD, BLOOD_L, n=44, power=0.52)
    arcs_crescent(em, cx - 1.2 * s, cy + 0.9 * s, 9.4 * s, 104, 268, 1.5 * s, BLOOD_H, BLOOD_H, BLOOD_C, n=30, power=0.5)
    # hero saber
    gx, gy = cx - 3.3 * s, cy + 7.9 * s
    tip = _saber(em, gx, gy, -58.0, 19.6 * s, 2.25 * s, SABER_BLOOD, curve=-0.12, guard_w=4.4 * s, grip=5.4 * s, gem=BLOOD_L)
    # secondary short blade notch marks near the forte
    for k in range(2):
        px_, py_ = gx + (2.6 + k * 2.5) * s * 0.53, gy - (2.6 + k * 2.5) * s * 0.85
        em.px(px_ - 1.3 * s, py_ - 1.0 * s, BLADE_FULL)
        em.px(px_ - 0.2 * s, py_ - 1.9 * s, BLADE_FULL)
    tx, ty = tip
    # fx: droplets flung off the slash + glints
    drops = ((-10.8, -6.0, 142, 3.4, BLOOD_L, BLOOD_H), (-11.6, 0.2, 168, 2.8, BLOOD, BLOOD_H), (-7.4, 9.8, 212, 2.8, BLOOD_L, BLOOD_C), (9.0, 5.6, 38, 2.6, BLOOD_H, None), (-3.4, -11.4, 96, 2.4, BLOOD_H, None))
    for dx_, dy_, ang, ln, cc, hi_ in drops:
        _droplet(fx, cx + dx_ * s, cy + dy_ * s, ang, ln * s, cc, hi_)
    _star4(fx, tx, ty - 0.2 * s, 2.0 * s, BLOOD_C, WHITE)
    _star4(fx, cx - 8.8 * s, cy - 8.2 * s, 1.8 * s, BLOOD_H, WHITE)
    if rich:
        for dx_, dy_, ang, ln, cc in ((11.4, 7.6, 30, 2.6, BLOOD_L), (7.8, 10.6, 60, 2.2, BLOOD), (-9.6, -9.8, 118, 2.2, BLOOD_C), (-11.8, 5.4, 190, 2.4, BLOOD_L)):
            _droplet(fx, cx + dx_ * s, cy + dy_ * s, ang, ln * s, cc, None)
        _star4(fx, cx + 10.4 * s, cy + 2.0 * s, 1.5 * s, BLOOD_H, WHITE)
        _star4(fx, cx - 11.0 * s, cy + 6.8 * s, 1.4 * s, BLOOD_L, WHITE)


def _river_top(t, x_half, y_base, amp, freq, phase, h_max, h_min=0.55, power=0.55):
    ph = 2.0 * math.pi * freq * t + phase
    yc = y_base + amp * math.sin(ph)
    h = h_min + h_max * (math.sin(math.pi * clamp(t, 0.0, 1.0)) ** power)
    return yc, h


def _ember_river(layer, cx, cy, s, outer_c, mid_c, core_c, y_base=7.9, amp=1.15, freq=1.1, phase=0.9, x_half=12.6, h_max=3.05, shift=0.0):
    n = 56
    for frac, c, shf in ((1.0, outer_c, 0.0), (0.70, mid_c, -0.12), (0.36, core_c, -0.26)):
        top, bot = [], []
        for i in range(n + 1):
            t = i / n
            x = cx + (-x_half + 2.0 * x_half * t) * s
            yc, h = _river_top(t, x_half, y_base, amp, freq, phase, h_max)
            hh = h * frac * (1.0 if frac < 1.0 else 1.0)
            top.append((x, cy + (yc + shf - hh) * s))
            bot.append((x, cy + (yc + shf + hh * 0.86) * s))
        layer.poly(top + bot[::-1], c)
    # crest highlights riding the upper edge
    for a, b in ((0.10, 0.27), (0.47, 0.66), (0.84, 0.97)):
        pts = []
        for i in range(9):
            t = a + (b - a) * i / 8.0
            x = cx + (-x_half + 2.0 * x_half * t) * s
            yc, h = _river_top(t, x_half, y_base, amp, freq, phase, h_max)
            pts.append((x, cy + (yc - h * 0.84) * s))
        layer.line(pts, BLOOD_H, 1)
    return layer


def em_blood_river(em, fx, cx, cy, s, rich=False):
    """血河饮夜 — a crimson river rolling under a fan of pale swords."""
    # far, smaller blades first so the hero blade overlaps them cleanly
    blades = (
        (cx + 10.2 * s, cy + 5.7 * s, -48.0, 7.4 * s, 1.42 * s),
        (cx - 10.2 * s, cy + 5.7 * s, -132.0, 7.4 * s, 1.42 * s),
        (cx + 6.3 * s, cy + 4.9 * s, -68.0, 11.4 * s, 1.78 * s),
        (cx - 6.3 * s, cy + 4.9 * s, -112.0, 11.4 * s, 1.78 * s),
        (cx - 0.4 * s, cy + 4.1 * s, -85.0, 15.0 * s, 2.08 * s),
    )
    tips = []
    for bx, by, ang, ln, w in blades:
        curve = -0.13 if ang > -90.0 else 0.13
        gp = 1.6 * s
        a = math.radians(ang)
        cols = SABER_RIVER if w >= 1.6 * s else SABER_PALE
        tips.append(_saber(em, bx + math.cos(a) * gp, by + math.sin(a) * gp, ang, ln, w, cols, curve=curve, guard_w=3.1 * s if w >= 1.6 * s else 2.4 * s, grip=3.6 * s, gem=BLOOD_L))
    # the river itself, poured over the blade roots
    _ember_river(em, cx, cy, s, BLOOD_M, BLOOD, BLOOD_L)
    # bright foam flecks along the front
    for t, yy, rr in ((0.20, 8.9, 1.3), (0.36, 8.0, 1.6), (0.52, 6.4, 1.5), (0.66, 7.4, 1.7), (0.80, 9.6, 1.3)):
        x = cx + (-12.6 + 25.2 * t) * s
        em.ell(x, cy + yy * s, rr * s, rr * 0.42 * s, BLOOD_H)
        em.ell(x + 1.4 * s, cy + (yy + 0.7) * s, rr * 0.62 * s, rr * 0.3 * s, BLOOD_C)
    # fx — tip glints and droplets
    hx, hy = tips[-1]
    _star4(fx, hx, hy - 0.3 * s, 2.1 * s, WHITE, WHITE)
    _star4(fx, tips[2][0], tips[2][1], 1.6 * s, BLOOD_C, WHITE)
    _star4(fx, tips[3][0], tips[3][1], 1.6 * s, BLOOD_C, WHITE)
    for dx_, dy_, ang, ln, cc, hi_ in (
        (-14.4, 2.6, 80, 3.0, BLOOD_L, BLOOD_H), (14.6, 3.2, 100, 2.8, BLOOD_L, BLOOD_H),
        (-8.6, 11.0, 70, 2.4, BLOOD, BLOOD_H), (8.2, 11.6, 110, 2.4, BLOOD, BLOOD_H),
        (4.4, 9.4, 60, 2.2, BLOOD_H, None), (-3.8, 10.4, 120, 2.2, BLOOD_H, None),
    ):
        _droplet(fx, cx + dx_ * s, cy + dy_ * s, ang, ln * s, cc, hi_)
    if rich:
        _star4(fx, cx - 11.0 * s, cy - 3.6 * s, 1.5 * s, BLOOD_H, WHITE)
        _star4(fx, cx + 11.6 * s, cy - 2.8 * s, 1.5 * s, BLOOD_H, WHITE)
        _star4(fx, cx - 4.6 * s, cy - 11.2 * s, 1.4 * s, BLOOD_H, WHITE)
        for dx_, dy_, ang, ln, cc in ((11.2, -9.2, 110, 2.2, BLOOD_H), (-12.2, -7.8, 70, 2.2, BLOOD_L), (0.6, -13.0, 95, 2.0, BLOOD_C), (-5.6, 12.4, 80, 2.0, BLOOD_L)):
            _droplet(fx, cx + dx_ * s, cy + dy_ * s, ang, ln * s, cc, None)


def em_coin_darts(em, fx, cx, cy, s, rich=False):
    """金钱镖 — three square-holed coin darts in flight with golden trails."""
    # speed streaks curving behind the coins (lower-left -> upper-right)
    arcs_crescent(em, cx + 3.2 * s, cy - 1.2 * s, 11.6 * s, 118, 176, 1.7 * s, COIN, COIN_L, COIN_H, n=18, power=0.5)
    arcs_crescent(em, cx + 3.2 * s, cy - 1.2 * s, 14.0 * s, 128, 166, 1.3 * s, COIN_SH, COIN, COIN_L, n=14, power=0.55)
    arcs_crescent(em, cx + 4.4 * s, cy + 0.2 * s, 9.2 * s, 126, 172, 1.3 * s, COIN, COIN_H, None, n=12, power=0.5)
    # coins, back to front
    _stamped_coin(em, cx - 10.4 * s, cy + 8.8 * s, 3.1 * s, fins=False)
    _stamped_coin(em, cx - 5.8 * s, cy + 5.2 * s, 4.7 * s, fins=True)
    _stamped_coin(em, cx + 2.6 * s, cy - 1.0 * s, 7.6 * s, fins=True)
    # fx: glints + dust
    _star4(fx, cx + 9.0 * s, cy - 8.4 * s, 2.0 * s, COIN_H, WHITE)
    _star4(fx, cx - 9.6 * s, cy - 2.4 * s, 1.6 * s, COIN_L, WHITE)
    _star4(fx, cx + 0.6 * s, cy + 8.9 * s, 1.4 * s, COIN_H, WHITE)
    for dx_, dy_, cc in ((-12.2, 4.2, COIN_H), (-8.6, 10.4, COIN_L), (-2.4, 11.2, COIN_H), (6.4, 9.8, COIN_L), (10.4, 4.6, COIN_H), (-11.6, -0.4, COIN_L)):
        fx.px(cx + dx_ * s, cy + dy_ * s, cc)
    if rich:
        _star4(fx, cx - 11.2 * s, cy + 6.4 * s, 1.4 * s, COIN_H, WHITE)
        _star4(fx, cx + 11.4 * s, cy + 5.6 * s, 1.5 * s, COIN_L, WHITE)
        _star4(fx, cx - 1.6 * s, cy - 11.4 * s, 1.4 * s, COIN_H, WHITE)
        for dx_, dy_, cc in ((-13.2, 8.2, COIN_H), (12.2, -3.2, COIN_H), (9.0, 8.6, COIN_C), (-5.2, -10.6, COIN_L), (4.6, -11.8, COIN_H)):
            fx.px(cx + dx_ * s, cy + dy_ * s, cc)


def em_money_storm(em, fx, cx, cy, s, rich=False):
    """金玉满堂 — a radiant gold burst showering coins around a treasure ingot."""
    # ingot at the base, coins raining around it
    _stamped(em, lambda p: _ingot_shape(p, cx - 0.2 * s, cy + 7.2 * s, 0.46 * s))
    coins = (
        (cx + 0.4 * s, cy - 10.0 * s, 2.15 * s, False),
        (cx - 8.6 * s, cy - 5.6 * s, 2.9 * s, True),
        (cx + 8.8 * s, cy - 6.0 * s, 3.0 * s, True),
        (cx - 11.2 * s, cy + 1.8 * s, 2.25 * s, False),
        (cx + 11.2 * s, cy + 2.2 * s, 2.3 * s, False),
        (cx - 7.8 * s, cy + 6.8 * s, 2.05 * s, False),
        (cx + 8.0 * s, cy + 7.0 * s, 2.05 * s, False),
    )
    for x, y, r, fins in coins:
        _stamped_coin(em, x, y, r, fins=fins)
    # radiant burst (light beams over the treasure — no ink outline so the rays stay crisp)
    ox, oy = cx, cy + 0.2 * s
    for i in range(16):
        ang = math.radians(i * 22.5 + 11.25)
        r0 = 2.0 * s
        r1 = (12.9 if i % 2 == 0 else 10.2) * s
        wdt = 0.105 if i % 2 == 0 else 0.075
        p0 = (ox + math.cos(ang - wdt) * r0, oy + math.sin(ang - wdt) * r0)
        p1 = (ox + math.cos(ang) * r1, oy + math.sin(ang) * r1)
        p2 = (ox + math.cos(ang + wdt) * r0, oy + math.sin(ang + wdt) * r0)
        fx.poly([p0, p1, p2], alpha(COIN_H if i % 2 == 0 else COIN_L, 150 if i % 2 else 190))
    fx.circle(ox, oy, 2.5 * s, alpha(GOLD_H, 230))
    fx.circle(ox - 0.3 * s, oy - 0.3 * s, 1.4 * s, WHITE)
    _star4(fx, ox, oy, 2.6 * s, WHITE, WHITE)
    _star4(fx, cx + 12.2 * s, cy - 1.6 * s, 1.7 * s, COIN_H, WHITE)
    _star4(fx, cx - 12.4 * s, cy - 1.2 * s, 1.6 * s, COIN_H, WHITE)
    _star4(fx, cx + 4.4 * s, cy - 11.2 * s, 1.5 * s, COIN_L, WHITE)
    _star4(fx, cx - 5.0 * s, cy + 11.6 * s, 1.4 * s, COIN_H, WHITE)
    for dx_, dy_, cc in ((3.6, 4.2, WHITE), (-4.2, -4.4, GOLD_H), (5.6, -3.2, COIN_C), (-5.4, 4.0, COIN_H), (1.6, 11.2, COIN_H), (-11.8, 6.8, COIN_L), (11.6, 7.4, COIN_L)):
        fx.px(cx + dx_ * s, cy + dy_ * s, cc)
    if rich:
        _star4(fx, cx - 11.4 * s, cy - 8.6 * s, 1.5 * s, COIN_H, WHITE)
        _star4(fx, cx + 11.6 * s, cy + 9.4 * s, 1.4 * s, COIN_L, WHITE)
        for dx_, dy_, cc in ((-1.4, -12.8, COIN_H), (12.8, 3.4, COIN_C), (-12.6, 4.4, COIN_H), (6.8, 11.8, COIN_L), (-7.4, -11.6, COIN_L)):
            fx.px(cx + dx_ * s, cy + dy_ * s, cc)


def em_gilded_luck(em, fx, cx, cy, s, rich=False):
    """聚宝诀 — a gleaming sycee ingot on a pile of coins with luck ribbons."""
    # aura strokes (behind everything else, drawn on fx near the rim)
    for i in range(16):
        a = math.radians(i * 22.5 + 11.25)
        r0, r1 = 11.4 * s, (14.2 if i % 2 == 0 else 12.8) * s
        fx.line([(cx + math.cos(a) * r0, cy + math.sin(a) * r0), (cx + math.cos(a) * r1, cy + math.sin(a) * r1)], GOLD_H if i % 2 == 0 else GOLD, 1)
    # luck ribbons fluttering out from behind the ingot
    for sgn in (-1, 1):
        pts = []
        for i in range(13):
            t = i / 12.0
            x = cx + sgn * (7.4 + 6.2 * t) * s
            y = cy + (2.8 + 4.6 * t + 1.5 * math.sin(t * 5.0 + (0.4 if sgn > 0 else 1.2))) * s
            pts.append((x, y))
        _stamped(em, lambda p: _ribbon_band(p, pts, 2.8 * s, 1.6 * s, RL, taper_end=0.1, hi=RH, hi_shift=0.3))
        # forked tail
        tail = [(pts[-1][0] + sgn * 0.3 * s, pts[-1][1] - 0.2 * s), (pts[-1][0] + sgn * 1.8 * s, pts[-1][1] + 1.6 * s), (pts[-1][0] - sgn * 0.2 * s, pts[-1][1] + 2.6 * s), (pts[-1][0] - sgn * 0.6 * s, pts[-1][1] + 0.6 * s)]
        _stamped(em, lambda p: p.poly(tail, RM))
    # pile of coins peeking out behind the ingot
    for x, y, r in ((cx - 9.2 * s, cy + 4.4 * s, 4.3 * s), (cx + 9.0 * s, cy + 4.5 * s, 4.1 * s), (cx - 3.8 * s, cy + 6.2 * s, 3.9 * s), (cx + 3.6 * s, cy + 6.3 * s, 3.7 * s)):
        _stamped_coin(em, x, y, r, fins=False)
    # hero ingot
    _stamped(em, lambda p: _ingot_shape(p, cx - 0.3 * s, cy - 1.5 * s, 0.96 * s))
    # coins leaning at the front
    for x, y, r in ((cx - 7.4 * s, cy + 8.0 * s, 3.2 * s), (cx + 7.0 * s, cy + 8.3 * s, 3.0 * s), (cx - 0.2 * s, cy + 9.1 * s, 2.6 * s)):
        _stamped_coin(em, x, y, r, fins=False)
    # fx — glints
    _star4(fx, cx + 9.8 * s, cy - 9.4 * s, 2.2 * s, GOLD_H, WHITE)
    _star4(fx, cx - 10.2 * s, cy - 8.0 * s, 1.7 * s, GOLD_H, WHITE)
    _star4(fx, cx + 11.8 * s, cy + 1.6 * s, 1.5 * s, GOLD_L, WHITE)
    _star4(fx, cx - 11.8 * s, cy + 0.6 * s, 1.4 * s, GOLD_L, WHITE)
    for dx_, dy_, cc in ((3.2, -7.2, WHITE), (-4.6, -6.4, COIN_C), (6.2, -5.6, COIN_H), (-8.8, 10.8, COIN_H), (9.4, 11.0, COIN_L), (0.4, 12.2, COIN_H), (-12.6, 4.6, COIN_L), (12.8, 5.2, COIN_H)):
        fx.px(cx + dx_ * s, cy + dy_ * s, cc)
    if rich:
        _star4(fx, cx + 3.8 * s, cy - 12.2 * s, 1.5 * s, GOLD_H, WHITE)
        _star4(fx, cx - 5.4 * s, cy + 12.2 * s, 1.4 * s, GOLD_L, WHITE)


def _spiral_arm(layer, cx, cy, r0, r1, a0_deg, sweep_deg, w0, w1, c_out, c_mid, c_core, n=34):
    """Spiral band winding inward from radius r0 (angle a0) to r1 (angle a0 + sweep)."""
    def band(frac, col, rshift=0.0):
        outer, inner = [], []
        for i in range(n + 1):
            t = i / n
            ang = math.radians(a0_deg + sweep_deg * t)
            rr = r0 + (r1 - r0) * (t ** 1.08) + rshift
            taper = min(1.0, 0.25 + t / 0.16) * min(1.0, 0.25 + (1.0 - t) / 0.14)
            w = (w0 + (w1 - w0) * t) * frac * taper
            outer.append((cx + math.cos(ang) * (rr + w * 0.5), cy + math.sin(ang) * (rr + w * 0.5)))
            inner.append((cx + math.cos(ang) * (rr - w * 0.5), cy + math.sin(ang) * (rr - w * 0.5)))
        layer.poly(outer + inner[::-1], col)
    band(1.0, c_out)
    band(0.64, c_mid)
    band(0.32, c_core, rshift=0.2)


def em_soul_siphon(em, fx, cx, cy, s, rich=False):
    """饮血诀 — a crimson vortex drinking in drifting soul wisps."""
    Cx, Cy = cx, cy + 0.4 * s
    arms = []
    for k in range(3):
        a0 = k * 120.0 + 34.0
        _spiral_arm(em, Cx, Cy, 12.1 * s, 3.6 * s, a0, 228.0, 3.5 * s, 1.0 * s, BLOOD_M, BLOOD, BLOOD_L)
        arms.append(a0)
    # inner echo spiral for depth
    for k in range(3):
        a0 = k * 120.0 + 88.0
        _spiral_arm(em, Cx, Cy, 8.2 * s, 3.4 * s, a0, 120.0, 1.5 * s, 0.6 * s, BLOOD_M, BLOOD_L, BLOOD_H, n=18)
    # central blood-drop core
    em.circle(Cx, Cy, 4.9 * s, BLOOD_D)
    em.circle(Cx, Cy, 4.3 * s, BLOOD)
    em.circle(Cx - 0.25 * s, Cy - 0.25 * s, 3.4 * s, BLOOD_L)
    _droplet(em, Cx, Cy + 0.9 * s, -90.0, 6.0 * s, BLOOD_C, WHITE)
    em.ell(Cx - 0.9 * s, Cy + 1.2 * s, 1.5 * s, 1.9 * s, BLOOD_H)
    em.ell(Cx - 1.3 * s, Cy + 0.8 * s, 0.8 * s, 1.0 * s, BLOOD_C)
    # fx — soul wisps with comet tails at the arm mouths, plus inner motes
    for k, a0 in enumerate(arms):
        ah = math.radians(a0 + 9.0)
        at = math.radians(a0 - 16.0)
        at2 = math.radians(a0 - 34.0)
        hx, hy = Cx + math.cos(ah) * 12.2 * s, Cy + math.sin(ah) * 12.2 * s
        tx, ty = Cx + math.cos(at) * 13.7 * s, Cy + math.sin(at) * 13.7 * s
        t2x, t2y = Cx + math.cos(at2) * 14.3 * s, Cy + math.sin(at2) * 14.3 * s
        wc = SOUL_VL if k != 1 else rgb("#ffd6e0")
        wt = SOUL_V if k != 1 else PK_L
        _ribbon_band(fx, [(hx, hy), (tx, ty), (t2x, t2y)], 2.8 * s, 1.0 * s, wt, taper_end=0.25)
        fx.circle(hx, hy, 1.85 * s, wc)
        fx.circle(hx - 0.35 * s, hy - 0.35 * s, 1.05 * s, WHITE)
        fx.px(hx + 0.9 * s, hy + 0.6 * s, SOUL_P)
        # inner mote partway in
        am = math.radians(a0 + 118.0)
        fx.circle(Cx + math.cos(am) * 7.6 * s, Cy + math.sin(am) * 7.6 * s, 1.05 * s, SOUL_P if k % 2 else SOUL_VL)
    # suction ripples
    fx.arc(Cx, Cy, 10.0 * s, 10.0 * s, 20, 84, alpha(BLOOD_H, 150), 1)
    fx.arc(Cx, Cy, 10.0 * s, 10.0 * s, 200, 262, alpha(BLOOD_H, 120), 1)
    _star4(fx, Cx + 9.6 * s, Cy - 10.2 * s, 1.8 * s, SOUL_VL, WHITE)
    _star4(fx, Cx - 11.4 * s, Cy - 6.8 * s, 1.5 * s, BLOOD_H, WHITE)
    _star4(fx, Cx + 2.4 * s, Cy + 10.8 * s, 1.5 * s, BLOOD_C, WHITE)
    for dx_, dy_, cc in ((6.4, 6.8, BLOOD_H), (-7.2, 5.2, SOUL_P), (8.6, 2.2, BLOOD_C), (-4.6, -9.6, SOUL_VL), (10.2, -4.4, BLOOD_H), (-10.4, 1.2, BLOOD_L)):
        fx.px(Cx + dx_ * s, Cy + dy_ * s, cc)
    if rich:
        _star4(fx, Cx - 4.0 * s, Cy - 11.6 * s, 1.4 * s, SOUL_VL, WHITE)
        _star4(fx, Cx + 11.2 * s, Cy + 5.6 * s, 1.4 * s, BLOOD_H, WHITE)
        for am, rr in ((52, 12.8), (172, 12.4), (292, 12.8)):
            a = math.radians(am)
            _droplet(fx, Cx + math.cos(a) * rr * s, Cy + math.sin(a) * rr * s, am + 90, 2.3 * s, SOUL_P, WHITE)


# ===========================================================================
# Metadata, icon & card builders
# ===========================================================================
META_ICONS = ("blood_blade", "blood_river", "coin_darts", "money_storm")
META_CARDS = ("blood_blade", "blood_river", "coin_darts", "money_storm", "gilded_luck", "soul_siphon")
META_EVOLVED = {"blood_river", "money_storm"}

# accent colours follow game_data.gd (blood_blade #e56f6f, coin_darts #ffd36b, ...)
META_C_W = {
    "blood_blade": rgb("#e56f6f"),
    "blood_river": rgb("#ff8f86"),
    "coin_darts": rgb("#ffd36b"),
    "money_storm": rgb("#ffe7a0"),
    "gilded_luck": rgb("#ffd66b"),
    "soul_siphon": rgb("#e37777"),
}
META_THEME = {
    "blood_blade": "crimson",
    "blood_river": "crimson",
    "coin_darts": "gilded",
    "money_storm": "gilded",
    "gilded_luck": "gilded",
    "soul_siphon": "soul",
}
META_EMBLEMS = {
    "blood_blade": em_blood_blade,
    "blood_river": em_blood_river,
    "coin_darts": em_coin_darts,
    "money_storm": em_money_storm,
    "gilded_luck": em_gilded_luck,
    "soul_siphon": em_soul_siphon,
}

_PK_H = rgb("#ffd0d6")
_PK_L = rgb("#e88fa2")


def _meta_backdrop(L, key, col, evolved, theme, rng):
    """Card backdrop for the crimson / gilded / soul themes (same recipe as the expansion cards)."""
    c_dark = sh(col, -0.78)
    base0 = mix(rgb("#06050d"), c_dark, 0.10)
    base1 = mix(rgb("#120e1e"), c_dark, 0.20)
    dither_gradient(L, (0, 0, 127, 63), [(0.0, base0), (0.42, mix(base0, base1, 0.55)), (1.0, base1)], direction="v")
    D = Layer(128, 64)
    if theme == "crimson":
        for (ax, ay, rr, a0, a1) in ((10, 30, 42, 290, 356), (118, 30, 42, 184, 250), (64, 68, 52, 208, 332)):
            D.arc(ax, ay, rr, rr * 0.82, a0, a1, alpha(col, 30), 1)
        for i in range(4):
            D.ell(rng.uniform(22, 106), 50.5 + i * 3.0 + rng.uniform(-0.9, 0.9), rng.uniform(20, 38), rng.uniform(1.8, 3.6), alpha(col, 16 + i * 5))
    elif theme == "gilded":
        for i in range(14):
            a = math.radians(i * (360 / 14) + 6)
            r0, r1 = 26, (58 if i % 2 == 0 else 48)
            D.line([(64 + math.cos(a) * r0, 31 + math.sin(a) * r0), (64 + math.cos(a) * r1, 31 + math.sin(a) * r1)], alpha(col, 24), 1)
        for (bx_, by_, br) in ((10, 50, 5), (20, 57, 3), (117, 46, 6), (106, 55, 3), (8, 21, 3), (120, 24, 4)):
            D.ring(bx_, by_, br, br, 1, alpha(sh(col, -0.2), 60))
        for i in range(3):
            D.ell(rng.uniform(22, 106), 52 + i * 3.4 + rng.uniform(-1.0, 1.0), rng.uniform(20, 36), rng.uniform(1.6, 3.0), alpha(col, 14 + i * 4))
    elif theme == "soul":
        for k in range(3):
            a0 = k * 120 + 20
            for da in (0, 22, 44):
                D.arc(64, 32, 21 + da * 0.5, 21 + da * 0.5, a0 + da, a0 + da + 62, alpha(col, 26 + (44 - da) // 3), 1)
        for i in range(4):
            D.ell(rng.uniform(22, 106), 51 + i * 3.0 + rng.uniform(-1.0, 1.0), rng.uniform(20, 36), rng.uniform(1.8, 3.4), alpha(mix(col, SOUL_V, 0.45), 16 + i * 5))
    add_layer(L, D)
    S = Layer(128, 64)
    n = 26 + rng.randint(0, 8) + (6 if evolved else 0)
    for _ in range(n):
        x = rng.uniform(4, 123)
        y = rng.uniform(3, 60)
        if abs(y - 31) < 17 and abs(x - 64) < 30:
            continue
        if rng.random() < 0.28:
            _star4(S, x, y, rng.choice((1.5, 2.0, 2.4)), alpha(sh(col, 0.35), 190), alpha(WHITE, 235))
        else:
            S.px(x, y, alpha(sh(col, rng.uniform(0.1, 0.7)), rng.choice((90, 130, 170, 210, 240))))
    add_layer(L, S)


def _mini_coin(layer, x, y, r, c_rim, c_face, c_hole):
    layer.circle(x, y, r, c_rim)
    layer.circle(x, y, max(0.6, r - 0.8), c_face)
    s_ = max(0.8, r * 0.42)
    layer.rect(x - s_, y - s_, x + s_, y + s_, c_hole)
    return layer


def _wisp(layer, x, y, ang_deg, ln, c, core=None):
    """Small comet head with a curved fading tail (card fx, no outline)."""
    a = math.radians(ang_deg)
    ca, sa = math.cos(a), math.sin(a)
    pts = []
    for i in range(9):
        t = i / 8.0
        bend = math.sin(t * math.pi) * ln * 0.28
        pts.append((x + ca * ln * t - sa * bend, y + sa * ln * t + ca * bend))
    _ribbon_band(layer, pts, 0.6, 3.6, c, taper_start=0.2, taper_end=0.3)
    layer.circle(pts[-1][0], pts[-1][1], 1.7, c)
    if core is not None:
        layer.px(pts[-1][0] - 0.4, pts[-1][1] - 0.4, core)
    return layer


def _meta_card_fx(L, col, evolved, theme, rng):
    F = Layer(128, 64)
    if theme == "crimson":
        for (px_, py_, ang_, ln) in ((13, 15, 42, 6.0), (19, 49, -30, 5.2), (113, 16, -42, 5.6), (110, 50, 28, 6.0), (8, 33, 14, 4.2), (120, 33, -16, 4.4)):
            _droplet(F, px_, py_, ang_, ln, alpha(BLOOD_L, 240), alpha(BLOOD_C, 240))
        for (sx, sy, r_) in ((27, 25, 1.8), (102, 22, 1.8), (31, 46, 1.3), (98, 44, 1.3)):
            _star4(F, sx, sy, r_, alpha(sh(col, 0.45), 235), alpha(WHITE, 255))
        for _ in range(9):
            side = rng.random() < 0.5
            F.px(rng.uniform(5, 28) if side else rng.uniform(100, 122), rng.uniform(6, 58), alpha(rng.choice((BLOOD_L, BLOOD_H, RH)), 200))
    elif theme == "gilded":
        for (sx, sy, r_) in ((13, 14, 2.0), (115, 13, 1.8), (18, 50, 1.5), (110, 49, 1.8), (8, 34, 1.2), (120, 32, 1.2)):
            _star4(F, sx, sy, r_, alpha(GOLD_H, 240), alpha(WHITE, 255))
        for (cx_, cy_, rr) in ((21, 28, 2.8), (107, 38, 2.6), (30, 53, 2.0), (98, 14, 2.0), (16, 42, 1.6)):
            _mini_coin(F, cx_, cy_, rr, alpha(GOLD_L, 238), alpha(GOLD, 238), alpha(GD, 238))
        for _ in range(10):
            side = rng.random() < 0.5
            F.px(rng.uniform(4, 26) if side else rng.uniform(102, 124), rng.uniform(5, 58), alpha(rng.choice((GOLD_H, GOLD_L, GOLD)), 210))
    elif theme == "soul":
        for (wx, wy, ang_, ln, cc) in ((16, 18, 128, 8.0, rgb("#dcc4ff")), (112, 22, 52, 8.0, rgb("#f0a0b8")), (20, 46, -28, 7.0, rgb("#e88fa2")), (108, 48, 208, 7.4, rgb("#dcc4ff"))):
            _wisp(F, wx, wy, ang_, ln, alpha(cc, 238), alpha(WHITE, 240))
        for (sx, sy, r_) in ((27, 14, 1.7), (102, 52, 1.7), (30, 34, 1.2), (98, 34, 1.2)):
            _star4(F, sx, sy, r_, alpha(sh(col, 0.5), 235), alpha(WHITE, 255))
        for _ in range(10):
            side = rng.random() < 0.5
            F.px(rng.uniform(5, 28) if side else rng.uniform(100, 122), rng.uniform(6, 58), alpha(rng.choice((col, rgb("#e88fa2"), rgb("#dcc4ff"))), 205))
    add_layer(L, F)


def build_meta_icon(key):
    """32x32 logical icon face, exported at 2x = 64x64 RGBA (mirrors the expansion icons)."""
    col = META_C_W[key]
    evolved = key in META_EVOLVED
    L = Layer(32, 32)
    base._icon_plate(L, key, col, evolved)
    soft_glow(L, 16.0, 16.4, 12.5, col, 0.34, 5, ry=11.5, power=1.8)
    em = Layer(32, 32)
    fx = Layer(32, 32)
    META_EMBLEMS[key](em, fx, 16.0, 16.0, 0.86, False)
    stamp(L, em, PLATE_INK)
    add_layer(L, fx)
    sheen = Layer(32, 32)
    sheen.arc(15.5, 15.5, 13.2, 13.2, 200, 252, alpha(WHITE, 110), 1)
    sheen.arc(15.5, 15.5, 13.2, 13.2, 262, 276, alpha(WHITE, 70), 1)
    add_layer(L, sheen)
    return L.im.resize((64, 64), Image.NEAREST)


def build_meta_card(key):
    """128x64 logical card scene, exported at 2x = 256x128 RGBA (mirrors the expansion cards)."""
    col = META_C_W[key]
    evolved = key in META_EVOLVED
    theme = META_THEME[key]
    rng = random.Random(_seed(key))
    L = Layer(128, 64)
    _meta_backdrop(L, key, col, evolved, theme, rng)
    soft_glow(L, 64, 32, 46, col, 0.30 if evolved else 0.24, 6, ry=34, power=1.7)
    soft_glow(L, 64, 34, 27, sh(col, 0.25), 0.26, 5, ry=21, power=1.9)
    em = Layer(128, 64)
    fx = Layer(128, 64)
    META_EMBLEMS[key](em, fx, 64.0, 31.0, 1.95, evolved)
    stamp(L, em, PLATE_INK)
    add_layer(L, fx)
    _meta_card_fx(L, col, evolved, theme, rng)
    base._finish_plate(L, col)
    return L.im.resize((256, 128), Image.NEAREST)


def write_icons():
    outdir = UI / "weapon_icons"
    outdir.mkdir(parents=True, exist_ok=True)
    outs = []
    for key in META_ICONS:
        im = build_meta_icon(key)
        assert im.size == (64, 64) and im.mode == "RGBA", (key, im.size, im.mode)
        p = outdir / f"{key}.png"
        im.save(p, optimize=True)
        outs.append(p)
    return outs


def write_cards():
    outdir = UI / "card_art"
    outdir.mkdir(parents=True, exist_ok=True)
    outs = []
    for key in META_CARDS:
        im = build_meta_card(key)
        assert im.size == (256, 128) and im.mode == "RGBA", (key, im.size, im.mode)
        p = outdir / f"{key}.png"
        im.save(p, optimize=True)
        outs.append(p)
    return outs


# ===========================================================================
# 绯月剑姬 (blade_dancer) — 32x32 native, 2 idle + 4 walk frames
# ===========================================================================
# Palette for the dancer (crimson / pink / ink-black hair + pale rose steel)
DK = rgb("#1d1329")       # ink-plum hair deep
DH = rgb("#3a2246")       # hair mid
DHL = rgb("#6a3f74")      # hair highlight
DHR = rgb("#c48bb4")      # mauve sheen
CR_V = rgb("#4a1022")     # wine (skirt folds)
CR_D = rgb("#7c1b30")     # dark crimson
CR_M = rgb("#b01e3a")
CR = rgb("#d92e44")
CR_L = rgb("#ff4d5f")
CR_H = rgb("#ff8a96")
PK_D = rgb("#b84466")
PK = rgb("#f06a8c")
PK_L = rgb("#ff9ab4")
PK_H = rgb("#ffd0dc")
PALE = rgb("#fff0f2")
SK = rgb("#f6c8a8")
SK_L = rgb("#ffe2c8")
SK_D = rgb("#d69c84")
GOL = rgb("#f6d68a")
GOL_M = rgb("#d7a14f")
GOL_D = rgb("#8f5e24")
BT_D = rgb("#3a1024")
BT_M = rgb("#7a1e3c")
BT_H = rgb("#c23a56")
BL_L = rgb("#fff0ee")
BL_S = rgb("#f29aa6")
BL_D = rgb("#c23a54")
BL_W = rgb("#ffffff")
SABER_ROSE = dict(light=CR_L, body=CR_L, shade=CR_M, ridge=PK_H, fuller=PK, spine=CR_V, edge=PALE, grip=BT_D, wrap=GOL_M)


def _piece(dst, fn, ink=INK):
    """Draw one body part on its own layer, ink-outline it, composite onto dst."""
    tmp = Layer(dst.w, dst.h)
    fn(tmp)
    stamp(dst, tmp, ink)
    return dst


def _dancer_frame_layers(p):
    """Assemble the 32x32 RGBA frame for pose dict p, piece by piece (crisp ink between parts)."""
    F = Layer(32, 32)
    bob = p.get("bob", 0)
    hsw = p.get("hair", 0.0)       # hair flick / ribbon sway
    ssw = p.get("sleeve", 0.0)     # water-sleeve sway
    hb = p.get("hem", 0.0)         # skirt hem tilt
    wave = p.get("wave", 0.0)
    al = p.get("arm_l", (0.0, 0.0))
    ar = p.get("arm_r", (0.0, 0.0))
    ll = p.get("leg_l", (0.0, 0.0))
    lr = p.get("leg_r", (0.0, 0.0))
    ang_l = p.get("blade_l", -124.0)
    ang_r = p.get("blade_r", -56.0)

    hand_l = (7.0 + al[0], 10.9 + al[1] + bob)
    hand_r = (24.0 + ar[0], 10.9 + ar[1] + bob)
    fy = 9.25 + bob                 # face centre y

    # ------------------------------------------------------------------ 1. back hair
    def back_hair(t):
        t.ell(15.5, 9.0 + bob, 6.2, 5.25, DK)
        t.ell(15.1, 8.5 + bob, 5.3, 4.3, DH)
        for sgn, sway in ((-1, hsw), (1, -hsw)):
            pts = []
            for i in range(9):
                u = i / 8.0
                pts.append((15.5 + sgn * (4.2 + 2.2 * u + 0.9 * u * u) + sgn * sway * u, 9.0 + bob + 2.4 + 4.9 * u + 0.6 * u * u))
            _ribbon_band(t, pts, 3.0, 0.8, DK, taper_end=0.2)
            _ribbon_band(t, [(x - sgn * 0.35, y - 0.2) for x, y in pts[:8]], 1.6, 0.5, DH, taper_end=0.24)
    _piece(F, back_hair)

    # ------------------------------------------------------------------ 2. water sleeves
    def sleeves(t):
        for sgn, hpt in ((-1, hand_l), (1, hand_r)):
            x0, y0 = hpt[0] - sgn * 0.15, hpt[1] + 1.15
            pts = []
            inner = []
            for i in range(15):
                u = i / 14.0
                x = x0 + sgn * (0.35 + 0.9 * u + 1.5 * u ** 2.1) + ssw * 0.55 * (u ** 1.3) * math.sin(u * 4.6 + (0.0 if sgn < 0 else 0.6))
                y = y0 + 8.9 * u - 2.0 * u * u
                pts.append((x, y))
                inner.append((x - sgn * 0.45, y + 0.25))
            _ribbon_band(t, pts, 2.9, 1.1, PK, taper_end=0.12, hi=PK_H, hi_shift=-0.34)
            _ribbon_band(t, inner[2:], 1.3, 0.5, CR_L, taper_end=0.2)
            _ribbon_band(t, [(x + sgn * 0.55, y) for x, y in pts[1:]], 0.9, 0.5, CR_M, taper_end=0.18)
    _piece(F, sleeves)

    # ------------------------------------------------------------------ 3. twin rose sabers
    def blades(t):
        for sgn, hpt, ang in ((-1, hand_l, ang_l), (1, hand_r, ang_r)):
            a = math.radians(ang)
            gx, gy = hpt[0] + math.cos(a) * 1.35, hpt[1] + math.sin(a) * 1.35
            _saber(t, gx, gy, ang, 8.2, 1.25, SABER_ROSE, curve=0.11 if sgn < 0 else -0.11, guard_w=3.0, grip=2.4, gem=CR_L)
    _piece(F, blades)

    # ------------------------------------------------------------------ 4. legs & ankle boots
    def legs(t):
        for (dx, dy), sgn in ((ll, -1), (lr, 1)):
            lx = 15.5 + sgn * 2.8 + dx
            top = 22.2 + bob * 0.4
            ankle = 26.3 + dy
            # pale stocking / bare leg
            t.rect(lx - 1.25, top, lx + 1.25, ankle + 0.3, SK)
            t.rect(lx - 1.25, top, lx - 0.45, ankle + 0.3, SK_L)
            t.rect(lx + 0.45, top, lx + 1.25, ankle + 0.3, SK_D)
            # crimson boot shaft with gold cuff
            t.rect(lx - 1.55, ankle - 0.15, lx + 1.55, ankle + 1.9, BT_M)
            t.rect(lx - 1.55, ankle - 0.15, lx + 1.55, ankle + 0.35, GOL_M)
            t.rect(lx - 1.55, ankle - 0.15, lx + 0.4, ankle + 0.35, GOL)
            t.px(lx - 0.9, ankle - 0.1, GOLD_H)
            t.rect(lx - 0.9, ankle + 0.55, lx - 0.2, ankle + 1.75, BT_H)
            t.rect(lx + 0.75, ankle + 0.55, lx + 1.55, ankle + 1.7, BT_D)
            # pointed toe flicking outward, dark sole
            toe = [(lx - sgn * 1.5, ankle + 1.25), (lx + sgn * 1.55, ankle + 1.2), (lx + sgn * 3.25, ankle + 2.35), (lx + sgn * 2.95, ankle + 2.8), (lx - sgn * 1.5, ankle + 2.8)]
            t.poly(toe, BT_M)
            t.line([(lx + sgn * 0.9, ankle + 1.45), (lx + sgn * 2.9, ankle + 2.4)], BT_H, 1)
            t.line([(lx - sgn * 1.5, ankle + 2.72), (lx + sgn * 2.95, ankle + 2.72)], BT_D, 1)
            t.px(lx + sgn * 2.0, ankle + 1.9, GOL_M)
    _piece(F, legs)

    # ------------------------------------------------------------------ 5. dancer skirt
    def skirt(t):
        sy = 17.1 + bob
        wl_, wr_ = 12.55, 18.45

        def hem_pt(u):
            return (6.7 + 17.6 * u, 24.15 - 1.55 * u + hb * (0.55 - u) + 0.5 * math.sin(u * math.pi * 4.0 + wave))

        hem = [hem_pt(i / 16.0) for i in range(17)]
        poly = [(wl_, sy), (10.5, 19.9 + bob * 0.45), (7.5, hem[0][1] - 0.95)] + hem + [(23.9, hem[-1][1] - 0.95), (20.5, 19.6 + bob * 0.45), (wr_, sy)]
        t.poly(poly, CR)
        # pale frill peeking under the hem (drawn first so the crimson skirt overlaps its top)
        frill = []
        for i in range(2, 13):
            u = i / 16.0
            x, y = hem_pt(u)
            frill.append((x, y + 0.95 + 0.32 * math.sin(i * 2.2)))
        if len(frill) >= 3:
            t.poly([(x, y - 1.4) for x, y in frill] + frill[::-1], PK_H)
            t.line([(x, y + 0.1) for x, y in frill[1:-1:2]], PK_L, 1)
        # crimson skirt body redrawn over the frill top
        t.poly(poly, CR)
        # shadowed folds fanning from the waist
        t.poly([(13.6, sy + 0.5), (11.2, 20.3), (9.1, hem_pt(0.13)[1] - 0.2), (10.3, hem_pt(0.19)[1] - 0.2), (12.6, 20.6), (14.4, sy + 0.5)], CR_V)
        t.poly([(16.5, sy + 0.5), (17.2, 20.4), (17.9, hem_pt(0.63)[1] - 0.1), (19.2, hem_pt(0.68)[1] - 0.1), (18.4, 20.4), (17.5, sy + 0.5)], CR_D)
        t.poly([(18.3, sy + 0.5), (20.6, 20.2), (22.7, hem_pt(0.9)[1] - 0.2), (23.6, hem_pt(0.93)[1] - 0.2), (21.3, 20.0), (19.0, sy + 0.5)], CR_V)
        # lit silk panels
        t.poly([(12.6, sy + 0.5), (10.8, 20.1), (8.5, hem_pt(0.1)[1] - 1.25), (9.5, hem_pt(0.12)[1] - 1.1), (11.9, 20.6), (13.5, sy + 0.6)], CR_L)
        t.poly([(14.7, sy + 0.5), (13.5, 20.6), (12.7, hem_pt(0.3)[1] - 1.35), (13.7, hem_pt(0.35)[1] - 1.3), (14.6, 20.6), (15.6, sy + 0.5)], CR_L)
        t.poly([(17.8, sy + 0.5), (19.3, 20.6), (20.5, hem_pt(0.8)[1] - 1.2), (21.3, hem_pt(0.84)[1] - 1.2), (20.1, 20.4), (18.5, sy + 0.5)], CR)
        # pink hem band + highlight, gold trim above it
        lo = [(x, y + 0.15) for x, y in hem]
        hi = [(x, y - 1.45) for x, y in hem]
        t.poly(hi + lo[::-1], PK)
        t.line([(x, y - 0.85) for x, y in hem[1:-1:2]], PK_L, 1)
        t.line([(x, y - 0.2) for x, y in hem[2:-2]], PK_H, 1)
        t.line([(x, y - 2.0) for x, y in hem[1:-1]], GOL_M, 1)
        t.line([(x, y - 2.0) for x, y in hem[2:-2:2]], GOL, 1)
        # tiny pleat notches poking out of the frill
        for i in (3, 6, 9, 12):
            x, y = hem[i]
            t.poly([(x - 0.8, y - 0.1), (x + 0.8, y - 0.1), (x + 0.1, y + 1.5)], CR_M)
    _piece(F, skirt)

    # ------------------------------------------------------------------ 6. torso, collar, obi sash
    def torso(t):
        # shoulders / upper chest skin
        t.poly([(11.5, 12.85 + bob), (19.5, 12.85 + bob), (19.2, 15.2 + bob), (11.8, 15.2 + bob)], SK)
        t.rect(11.9, 13.0 + bob, 13.2, 14.3 + bob, SK_L)
        t.rect(18.1, 13.0 + bob, 19.2, 14.3 + bob, SK_D)
        # straps + bodice
        t.poly([(12.1, 13.2 + bob), (13.6, 13.2 + bob), (13.3, 14.8 + bob), (11.9, 14.8 + bob)], CR)
        t.poly([(17.4, 13.2 + bob), (18.9, 13.2 + bob), (19.1, 14.8 + bob), (17.7, 14.8 + bob)], CR_D)
        bod = [(11.4, 14.5 + bob), (19.6, 14.5 + bob), (18.9, 16.7 + bob), (18.6, 17.3 + bob), (12.4, 17.3 + bob), (12.1, 16.7 + bob)]
        t.poly(bod, CR)
        t.poly([(11.4, 14.5 + bob), (14.0, 14.5 + bob), (13.6, 16.9 + bob), (12.4, 17.3 + bob), (12.1, 16.7 + bob)], CR_L)
        t.poly([(17.8, 14.5 + bob), (19.6, 14.5 + bob), (18.9, 16.7 + bob), (18.6, 17.3 + bob), (17.4, 17.3 + bob)], CR_D)
        # pink collar piping in a V + gold pendant
        t.line([(12.4, 12.95 + bob), (15.5, 15.25 + bob)], PK_H, 1)
        t.line([(18.6, 12.95 + bob), (15.5, 15.25 + bob)], PK_H, 1)
        t.px(15.5, 15.1 + bob, GOL)
        t.px(15.5, 15.6 + bob, CR_L)
        # pink obi sash with gold cord + knot
        oy = 16.55 + bob
        t.rect(12.35, oy, 18.65, oy + 2.15, PK)
        t.rect(12.35, oy, 15.0, oy + 1.1, PK_L)
        t.rect(12.35, oy, 18.65, oy + 0.35, PK_H)
        t.rect(12.35, oy + 1.75, 18.65, oy + 2.15, PK_D)
        t.line([(12.6, oy + 1.1), (18.4, oy + 1.1)], GOL_M, 1)
        t.line([(13.0, oy + 1.1), (15.0, oy + 1.1)], GOL, 1)
        t.rect(15.0, oy + 0.1, 16.0, oy + 1.75, GOL_M)
        t.rect(15.05, oy + 0.15, 15.7, oy + 1.1, GOL)
        t.px(15.2, oy + 0.3, COIN_C)
        # sash tails draped over the skirt
        t.poly([(14.75, oy + 1.8), (13.5, oy + 4.9), (14.5, oy + 4.5), (15.35, oy + 2.0)], PK_L)
        t.poly([(15.7, oy + 1.8), (16.6, oy + 5.1), (17.5, oy + 4.6), (16.3, oy + 1.9)], PK)
        t.line([(14.9, oy + 2.2), (14.0, oy + 4.2)], PK_H, 1)
        t.line([(16.0, oy + 2.2), (16.8, oy + 4.4)], PK_H, 1)
        # shadow under the sash
        t.rect(12.7, oy + 2.3, 18.3, oy + 2.75, CR_V)
    _piece(F, torso)

    # ------------------------------------------------------------------ 7. arms & hands
    def arms(t):
        for sgn, hpt in ((-1, hand_l), (1, hand_r)):
            sx, sy = 15.5 + sgn * 4.35, 15.65 + bob
            hx, hy = hpt
            # slim bare forearm
            capsule(t, (sx + sgn * 0.55, sy - 0.35), (hx, hy + 0.35), 1.38, 1.0, SK)
            t.line([(sx + sgn * 1.2, sy - 1.55), (hx - 0.5, hy - 0.15)], SK_L, 1)
            t.line([(sx + sgn * 0.55 + 1.15, sy - 0.55), (hx + 0.8, hy + 0.85)], SK_D, 1)
            # puffed crimson sleeve cap with pink trim
            t.ell(sx + sgn * 0.5, sy - 0.1, 2.35, 2.15, CR_M)
            t.ell(sx + sgn * 0.4 - 0.35, sy - 0.45, 1.7, 1.5, CR)
            t.ell(sx + sgn * 0.2 - 0.55, sy - 0.75, 0.95, 0.8, CR_L)
            t.line([(sx + sgn * 2.3, sy - 1.5), (sx + sgn * 2.65, sy + 0.2), (sx + sgn * 1.7, sy + 1.7)], PK, 1)
            # gold bangle at the wrist
            t.circle(hx + sgn * 0.55, hy + 1.3, 1.05, GOL_M)
            t.px(hx + sgn * 0.55 - 0.4, hy + 0.95, GOLD_H)
            # hand wrapping the hilt
            t.circle(hx, hy, 1.55, SK)
            t.circle(hx - 0.35, hy - 0.35, 1.0, SK_L)
            t.px(hx + sgn * 0.55, hy + 0.55, SK_D)
    _piece(F, arms)

    # ------------------------------------------------------------------ 8. twin buns (behind crown)
    def buns(t):
        for sgn in (-1, 1):
            bx, by = 15.5 + sgn * 5.0, fy - 4.75
            t.circle(bx, by, 2.3, DK)
            t.circle(bx - 0.25, by - 0.2, 1.82, DH)
            t.arc(bx, by, 1.25, 1.25, 188, 300, DHL, 1)
            t.px(bx - 0.75, by - 0.9, DHR)
            # gold ring tie at the bun base
            t.px(bx - sgn * 1.35, by + 1.45, GOL_M)
            t.px(bx - sgn * 0.85, by + 1.9, GOL)
            # rose ribbon tails hanging beside the head
            rpts = [(bx + sgn * 0.55, by + 1.9), (bx + sgn * 1.0 + 0.25 * hsw, by + 3.0), (bx + sgn * 0.8 + 0.6 * hsw, by + 4.25)]
            _ribbon_band(t, rpts, 1.9, 0.8, PK, taper_end=0.25)
            t.px(rpts[1][0], rpts[1][1] - 0.3, PK_H)
            # gold hairpin with a vermilion bead, angled outward
            t.line([(bx + sgn * 1.5, by - 0.75), (bx + sgn * 3.0, by - 1.35)], GOL_M, 1)
            t.px(bx + sgn * 3.15, by - 1.42, CR_L)
            t.px(bx + sgn * 3.42, by - 1.5, GOL)
    _piece(F, buns)

    # ------------------------------------------------------------------ 9. head, hair, face
    def head(t):
        # neck
        t.rect(14.45, fy + 2.85, 16.45, fy + 4.4, SK)
        t.rect(15.35, fy + 2.9, 16.45, fy + 4.4, SK_D)
        # face oval
        t.ell(15.5, fy + 0.1, 3.9, 3.8, SK)
        t.ell(15.1, fy + 0.0, 3.25, 3.4, SK_L)
        t.ell(17.7, fy + 0.7, 1.9, 3.0, SK)
        t.ell(18.25, fy + 0.4, 1.05, 2.75, SK_D)
        t.ell(14.3, fy - 0.1, 2.2, 2.9, SK_L)
        # hair crown
        t.ell(15.5, fy - 2.1, 4.55, 3.05, DK)
        t.ell(15.0, fy - 2.45, 3.6, 2.2, DH)
        # parted fringe swoops
        t.poly([(11.0, fy - 2.4), (15.2, fy - 3.15), (14.7, fy - 0.9), (13.6, fy - 1.35), (12.6, fy - 0.65), (11.7, fy - 1.0), (11.15, fy - 0.55)], DK)
        t.poly([(20.0, fy - 2.4), (15.8, fy - 3.15), (16.3, fy - 0.9), (17.4, fy - 1.35), (18.4, fy - 0.65), (19.3, fy - 1.0), (19.85, fy - 0.55)], DK)
        t.line([(12.1, fy - 2.05), (13.7, fy - 2.5)], DHL, 1)
        t.line([(17.3, fy - 2.5), (18.9, fy - 2.05)], DHL, 1)
        # side locks hugging the cheeks
        t.poly([(10.35, fy - 2.3), (11.75, fy - 2.55), (11.65, fy + 1.6), (11.1, fy + 3.45 + 0.4 * hsw), (10.5, fy + 2.2), (10.15, fy + 0.3)], DK)
        t.line([(10.75, fy - 1.2), (10.7, fy + 1.5)], DHL, 1)
        t.poly([(20.65, fy - 2.3), (19.25, fy - 2.55), (19.35, fy + 1.6), (19.9, fy + 3.45 - 0.4 * hsw), (20.5, fy + 2.2), (20.85, fy + 0.3)], DK)
        t.line([(20.25, fy - 1.2), (20.3, fy + 1.5)], DHL, 1)
        # crown sheen
        t.line([(12.4, fy - 3.55), (14.1, fy - 4.2), (16.8, fy - 4.2), (18.5, fy - 3.65)], DHR, 1)
        t.px(13.3, fy - 4.0, DHL)
        # eyes: 2x2 ink blocks with rose sparkle
        t.rect(13.15, fy + 0.25, 14.0, fy + 1.1, DK)
        t.rect(17.0, fy + 0.25, 17.85, fy + 1.1, DK)
        t.rect(13.15, fy + 0.25, 13.55, fy + 0.6, PK_H)
        t.rect(17.0, fy + 0.25, 17.4, fy + 0.6, PK_H)
        t.px(14.1, fy + 1.0, DH)
        t.px(18.0, fy + 1.0, DH)
        # blush
        t.rect(12.2, fy + 1.95, 13.1, fy + 1.95, PK)
        t.rect(17.9, fy + 1.95, 18.8, fy + 1.95, PK)
        # lips
        t.rect(15.2, fy + 2.65, 15.9, fy + 2.65, CR_M)
        # forehead ornament on the centre parting
        t.rect(15.2, fy - 2.15, 15.9, fy - 2.15, GOL)
        t.rect(15.2, fy - 1.25, 15.9, fy - 1.25, CR_L)
    _piece(F, head)
    return F.im


DANCER_FRAMES = {
    "idle_0": dict(bob=0, hair=0.0, sleeve=0.0, hem=0.0, wave=0.0, arm_l=(0.0, 0.0), arm_r=(0.0, 0.0), blade_l=-124.0, blade_r=-56.0, leg_l=(0.0, 0.0), leg_r=(0.0, 0.0)),
    "idle_1": dict(bob=1, hair=0.8, sleeve=0.8, hem=0.6, wave=0.5, arm_l=(0.15, -0.15), arm_r=(-0.15, -0.15), blade_l=-127.0, blade_r=-53.0, leg_l=(0.0, 0.0), leg_r=(0.0, 0.0)),
    "walk_0": dict(bob=0, hair=-0.9, sleeve=-0.9, hem=-0.7, wave=-0.6, arm_l=(-0.55, 0.55), arm_r=(0.55, -0.6), blade_l=-116.0, blade_r=-62.0, leg_l=(-0.45, 0.45), leg_r=(0.55, -0.95)),
    "walk_1": dict(bob=-1, hair=0.2, sleeve=0.2, hem=0.2, wave=0.2, arm_l=(0.1, 0.55), arm_r=(-0.1, 0.55), blade_l=-127.0, blade_r=-53.0, leg_l=(-0.2, 0.2), leg_r=(0.25, -0.6)),
    "walk_2": dict(bob=0, hair=0.9, sleeve=0.9, hem=0.7, wave=0.6, arm_l=(0.55, -0.6), arm_r=(-0.55, 0.55), blade_l=-130.0, blade_r=-50.0, leg_l=(0.55, -0.95), leg_r=(-0.45, 0.45)),
    "walk_3": dict(bob=-1, hair=-0.2, sleeve=-0.2, hem=-0.2, wave=-0.2, arm_l=(-0.1, 0.55), arm_r=(0.1, 0.55), blade_l=-120.0, blade_r=-60.0, leg_l=(0.25, -0.6), leg_r=(-0.2, 0.2)),
}
DANCER_ORDER = ("idle_0", "idle_1", "walk_0", "walk_1", "walk_2", "walk_3")


def write_character():
    outdir = ART / "characters" / "blade_dancer" / "frames"
    outdir.mkdir(parents=True, exist_ok=True)
    outs = []
    for name in DANCER_ORDER:
        im = _dancer_frame_layers(DANCER_FRAMES[name])
        assert im.size == (32, 32) and im.mode == "RGBA", (name, im.size, im.mode)
        p = outdir / f"{name}.png"
        im.save(p, optimize=True)
        outs.append(p)
    return outs


# ===========================================================================
# 磁吸符 (magnet pickup) — 16x20 native, 2 bob frames
# ===========================================================================
MAG_W, MAG_H = 16, 20
MG_D = rgb("#1c5a80")     # cyan shade deep
MG_M = rgb("#2a86a8")     # cyan shade
MG_B = rgb("#4fc4e8")     # cyan body
MG_L = rgb("#8fe6fb")     # cyan lit
MG_HL = rgb("#e2fbff")    # cyan glint
MG_RD = rgb("#8a1c28")    # vermilion deep
MG_RM = rgb("#d23a34")    # vermilion shade
MG_RR = rgb("#f25a44")    # vermilion body
MG_RL = rgb("#ff8e64")    # vermilion lit
MG_RH = rgb("#ffd6a8")    # vermilion glint


def _draw_magnet(bob=0):
    """16x20 U-shaped magnet: cyan poles, gold bands, vermilion yoke, ink outline."""
    F = Layer(MAG_W, MAG_H)
    o = -bob  # body is lifted by `bob` px on the second frame
    # U-shaped body: two upright bars + bottom arc, cut open in the middle
    F.rect(2, 2 + o, 5, 10 + o, MG_RR)
    F.rect(10, 2 + o, 13, 10 + o, MG_RR)
    F.circle(7.5, 11.6 + o, 5.4, MG_RR)
    F.cut_ell(7.5, 10.9 + o, 2.95, 2.95)
    # left bar shading (bright outer edge, deep inner edge)
    F.rect(2, 6 + o, 2, 11 + o, MG_RL)
    F.rect(5, 6 + o, 5, 11 + o, MG_RD)
    F.rect(3, 6 + o, 3, 12 + o, MG_RR)
    F.rect(4, 6 + o, 4, 9 + o, MG_RM)
    # right bar shading
    F.rect(10, 6 + o, 10, 11 + o, MG_RL)
    F.rect(13, 6 + o, 13, 10 + o, MG_RD)
    F.rect(11, 7 + o, 11, 12 + o, MG_RR)
    F.rect(12, 6 + o, 12, 11 + o, MG_RM)
    # bottom arc shading: lit lower-left rim, deep lower-right
    F.arc(7.5, 11.6 + o, 4.6, 4.6, 30, 130, MG_RD, 1)
    F.arc(7.5, 11.6 + o, 3.9, 3.9, 60, 150, MG_RL, 1)
    F.rect(3, 13 + o, 4, 14 + o, MG_RL)
    F.px(4, 15 + o, MG_RL)
    F.rect(11, 14 + o, 12, 15 + o, MG_RD)
    F.px(10, 15 + o, MG_RD)
    F.px(5, 16 + o, MG_RH)
    F.px(7, 16 + o, MG_RL)
    F.px(6, 14 + o, MG_RL)
    F.px(8, 15 + o, MG_RR)
    # gold bands between poles and yoke
    for x0 in (2, 10):
        F.rect(x0, 6 + o, x0 + 3, 6 + o, GOLD)
        F.px(x0, 6 + o, GOLD_L)
        F.px(x0 + 1, 6 + o, GOLD_H)
        F.px(x0 + 3, 6 + o, GD)
        F.rect(x0, 7 + o, x0 + 3, 7 + o, GD if x0 == 10 else GOLD_L)
    # cyan pole tips (3 rows) with a gold collar underneath
    for x0, mirror in ((2, False), (10, True)):
        F.rect(x0, 2 + o, x0 + 3, 4 + o, MG_B)
        F.rect(x0, 2 + o, x0 + 3, 2 + o, MG_L)
        F.px(x0, 2 + o, MG_HL)
        F.px(x0 + 1, 2 + o, MG_HL)
        F.px(x0, 3 + o, MG_L)
        F.px(x0 + 3, 3 + o, MG_D)
        F.px(x0 + 3, 4 + o, MG_M)
        F.px(x0 + 2, 4 + o, MG_M)
        F.px(x0 + 1, 2 + o, MG_HL)
        # collar line between cyan and gold
        F.px(x0, 5 + o, MG_D)
        F.px(x0 + 1, 5 + o, MG_M)
        F.px(x0 + 2, 5 + o, MG_B)
        F.px(x0 + 3, 5 + o, MG_D)
    out = outlined(F.im, INK, diag=False)
    # sparkles / attraction ticks drawn on top (outside the ink silhouette)
    if bob == 0:
        out.putpixel((7, 0), CY_H)
        out.putpixel((8, 0), CY_L)
        out.putpixel((15, 7), GOLD_L)
        out.putpixel((15, 8), GOLD)
        out.putpixel((0, 10), GOLD_L)
        out.putpixel((0, 11), GOLD)
        out.putpixel((6, 19), CY_L)
        out.putpixel((9, 19), CY_L)
    else:
        out.putpixel((7, 1), GOLD_H)
        out.putpixel((8, 0), GOLD_L)
        out.putpixel((6, 0), GOLD_L)
        out.putpixel((15, 6), CY_L)
        out.putpixel((14, 7), CY_L)
        out.putpixel((0, 8), CY_L)
        out.putpixel((1, 9), CY_L)
        out.putpixel((7, 19), GOLD_H)
        out.putpixel((8, 19), GOLD_L)
        out.putpixel((6, 19), GOLD_L)
    return out


def write_pickups():
    outdir = ART / "pickups" / "magnet" / "frames"
    outdir.mkdir(parents=True, exist_ok=True)
    outs = []
    for i, name in enumerate(("magnet_0", "magnet_1")):
        im = _draw_magnet(i)
        assert im.size == (MAG_W, MAG_H) and im.mode == "RGBA", (name, im.size, im.mode)
        p = outdir / f"{name}.png"
        im.save(p, optimize=True)
        outs.append(p)
    return outs


# ===========================================================================
# CLI
# ===========================================================================
def main() -> None:
    ap = argparse.ArgumentParser(description="Generate 绯月剑姬 / 磁吸符 / 腥红 & 聚宝 pixel art")
    ap.add_argument("--only", choices=("all", "icons", "cards", "character", "pickups"), default="all")
    args = ap.parse_args()
    if args.only in ("all", "icons"):
        outs = write_icons()
        print("wrote", len(outs), "weapon icons ->", outs[0].parent)
    if args.only in ("all", "cards"):
        outs = write_cards()
        print("wrote", len(outs), "card arts ->", outs[0].parent)
    if args.only in ("all", "character"):
        outs = write_character()
        print("wrote", len(outs), "blade_dancer frames ->", outs[0].parent)
    if args.only in ("all", "pickups"):
        outs = write_pickups()
        print("wrote", len(outs), "magnet frames ->", outs[0].parent)


if __name__ == "__main__":
    main()
