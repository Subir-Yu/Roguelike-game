#!/usr/bin/env python3
"""Procedural pixel-art generator for the 《孤刃长夜》 expansion pack.

Everything here is drawn in pure Python + Pillow: no external image service,
no source photographs. The shared palette (cold moon blue, ink navy, jade,
vermilion, old gold) and the 1px ink outline keep the new pieces consistent
with the existing code-art (tools/art/generate_specs.py).

Outputs
-------
  assets/art/characters/boss_guardian/frames/{idle_0,idle_1,cast_windup,cast_strike}.png
  assets/art/characters/boss_elder/frames/{...same four...}.png
  assets/art/characters/boss_lord/frames/{...same four...}.png
  assets/art/ui/weapon_icons/<id>.png   16 files, 64x64 RGBA
  assets/art/ui/card_art/<id>.png       25 files, 256x128 RGBA
  tests/shots/expansion_art/contact_*.png    review sheets

Usage
-----
  python tools/art/generate_expansion_art.py            # everything + review sheets
  python tools/art/generate_expansion_art.py --only bosses
  python tools/art/generate_expansion_art.py --only icons
  python tools/art/generate_expansion_art.py --only cards
  python tools/art/generate_expansion_art.py --only sheets
"""
from __future__ import annotations

import argparse
import math
import random
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "assets" / "art"
SHOT_DIR = ROOT / "tests" / "shots" / "expansion_art"


# ===========================================================================
# Palette — the shared wuxia palette from tools/art/generate_specs.py plus a
# few extensions that keep the same saturation / value ranges.
# ===========================================================================
def rgb(h: str, a: int = 255) -> tuple[int, int, int, int]:
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


# ink / neutrals
INK = rgb("#090d17")
NIGHT = rgb("#0b121e")
NAVY = rgb("#141f31")
SLATE = rgb("#263b55")
DENIM = rgb("#34506f")
STEEL_D = rgb("#48586b")
STEEL = rgb("#9eabb5")
MOON = rgb("#e9e3cf")
WHITE = rgb("#fff8e6")
PAPER = rgb("#f3ead2")
PAPER_D = rgb("#cdbf9e")
PAPER_DD = rgb("#96866c")

# moon / cyan
CY_D = rgb("#173049")
CY_M = rgb("#275c7c")
CY = rgb("#4b9bbf")
CY_L = rgb("#8fd6ec")
CY_H = rgb("#d5f3fb")

# jade
JD = rgb("#123b36")
JM = rgb("#1c514c")
J = rgb("#2f7d6c")
JL = rgb("#5cc29e")
JH = rgb("#a6f0cc")

# poison / lime
LD = rgb("#23320f")
LM = rgb("#445d1d")
L = rgb("#6e902e")
LL = rgb("#a5c94e")
LH = rgb("#d9ef8e")

# vermilion / fire
RD = rgb("#3d1220")
RM = rgb("#681d2d")
R = rgb("#a12836")
RL = rgb("#d9473a")
RH = rgb("#ff8a5c")
RHH = rgb("#ffd0a0")

# gold
GD = rgb("#5c3a17")
GM = rgb("#8f5e24")
GOLD = rgb("#d7a14f")
GOLD_L = rgb("#f6d68a")
GOLD_H = rgb("#fff3c4")

# violet / thunder
VD = rgb("#1e1533")
VM = rgb("#38275a")
V = rgb("#5e458f")
VL = rgb("#9a7bd0")
VH = rgb("#dcc4ff")

# peach / blossom
PK_D = rgb("#4a1c2d")
PK_M = rgb("#7d3045")
PK = rgb("#b8546b")
PK_L = rgb("#e88fa2")
PK_H = rgb("#ffd0d6")

# bamboo
BD = rgb("#1f3a2c")
BM = rgb("#2c5f48")
B = rgb("#4c8a58")
BL = rgb("#8bc36e")
BH = rgb("#cdeaa0")

# wood / leather
WD = rgb("#2a1913")
WM = rgb("#4b3028")
WL = rgb("#7d543b")
WH = rgb("#b07e52")
WX = rgb("#dcae7a")

# skin
SK_D = rgb("#b67a62")
SK = rgb("#e2af89")
SK_L = rgb("#f6d1b0")

# electric yellow
EY = rgb("#f4e36b")
EY_H = rgb("#fffbd6")

# A generic dark-to-light ramp helper: mix two colours.
def mix(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(4))


def alpha(c, a):
    return (c[0], c[1], c[2], int(a))


def clamp(v, lo, hi):
    return lo if v < lo else hi if v > hi else v


def lerp(a, b, t):
    return a + (b - a) * t


# ===========================================================================
# Drawing core
# ===========================================================================
class Layer:
    """RGBA canvas with crisp, non-antialiased pixel primitives."""

    def __init__(self, w: int, h: int):
        self.w, self.h = w, h
        self.im = Image.new("RGBA", (w, h), (0, 0, 0, 0))

    @property
    def d(self):
        return ImageDraw.Draw(self.im)

    # ---- opaque primitives (replace pixels, never blend) -------------------
    def poly(self, pts, c):
        if len(pts) >= 3:
            self.d.polygon([(int(round(x)), int(round(y))) for x, y in pts], fill=c)
        return self

    def cut_poly(self, pts):
        if len(pts) >= 3:
            self.d.polygon([(int(round(x)), int(round(y))) for x, y in pts], fill=(0, 0, 0, 0))
        return self

    def rect(self, x0, y0, x1, y1, c):
        self.d.rectangle(
            [int(round(min(x0, x1))), int(round(min(y0, y1))), int(round(max(x0, x1))), int(round(max(y0, y1)))],
            fill=c,
        )
        return self

    def cut_rect(self, x0, y0, x1, y1):
        self.d.rectangle(
            [int(round(min(x0, x1))), int(round(min(y0, y1))), int(round(max(x0, x1))), int(round(max(y0, y1)))],
            fill=(0, 0, 0, 0),
        )
        return self

    def rrect(self, x0, y0, x1, y1, r, c):
        self.d.rounded_rectangle(
            [int(round(min(x0, x1))), int(round(min(y0, y1))), int(round(max(x0, x1))), int(round(max(y0, y1)))],
            radius=int(r),
            fill=c,
        )
        return self

    def ell(self, cx, cy, rx, ry, c):
        self.d.ellipse(
            [int(round(cx - rx)), int(round(cy - ry)), int(round(cx + rx)), int(round(cy + ry))], fill=c
        )
        return self

    def circle(self, cx, cy, r, c):
        return self.ell(cx, cy, r, r, c)

    def cut_ell(self, cx, cy, rx, ry):
        self.d.ellipse(
            [int(round(cx - rx)), int(round(cy - ry)), int(round(cx + rx)), int(round(cy + ry))],
            fill=(0, 0, 0, 0),
        )
        return self

    def ring(self, cx, cy, rx, ry, width, c):
        self.d.ellipse(
            [int(round(cx - rx)), int(round(cy - ry)), int(round(cx + rx)), int(round(cy + ry))],
            outline=c,
            width=int(width),
        )
        return self

    def arc(self, cx, cy, rx, ry, start, end, c, width=1):
        self.d.arc(
            [int(round(cx - rx)), int(round(cy - ry)), int(round(cx + rx)), int(round(cy + ry))],
            start=start,
            end=end,
            fill=c,
            width=int(width),
        )
        return self

    def line(self, pts, c, width=1):
        pts2 = [(int(round(x)), int(round(y))) for x, y in pts]
        if width <= 1:
            self.d.line(pts2, fill=c, width=1)
        else:
            self.d.line(pts2, fill=c, width=int(width), joint="curve")
        return self

    def px(self, x, y, c):
        x, y = int(round(x)), int(round(y))
        if 0 <= x < self.w and 0 <= y < self.h:
            self.im.putpixel((x, y), c)
        return self

    def pts(self, pts, c):
        for x, y in pts:
            self.px(x, y, c)
        return self

    def get(self, x, y):
        if 0 <= x < self.w and 0 <= y < self.h:
            return self.im.getpixel((int(x), int(y)))
        return (0, 0, 0, 0)

    def add(self, other, x=0, y=0):
        paste(self.im, other.im if isinstance(other, Layer) else other, x, y)
        return self


def paste(dst: Image.Image, src: Image.Image, x=0, y=0):
    """Alpha-composite src onto dst at (x, y), clipping at the borders."""
    sx0, sy0 = max(0, -x), max(0, -y)
    dx0, dy0 = max(0, x), max(0, y)
    w = min(src.width - sx0, dst.width - dx0)
    h = min(src.height - sy0, dst.height - dy0)
    if w <= 0 or h <= 0:
        return
    crop = src.crop((sx0, sy0, sx0 + w, sy0 + h))
    region = dst.crop((dx0, dy0, dx0 + w, dy0 + h))
    dst.paste(Image.alpha_composite(region, crop), (dx0, dy0))


_NEI4 = ((1, 0), (-1, 0), (0, 1), (0, -1))
_NEI8 = _NEI4 + ((1, 1), (1, -1), (-1, 1), (-1, -1))


def outlined(img, color=INK, diag=False, thresh=80):
    """Return a copy of img with a 1px solid ink border added around its alpha."""
    if isinstance(img, Layer):
        img = img.im
    w, h = img.size
    a = img.getchannel("A").tobytes()
    mask_bytes = bytearray(w * h)
    nei = _NEI8 if diag else _NEI4
    for y in range(h):
        row = y * w
        for x in range(w):
            if a[row + x] >= thresh:
                for dx, dy in nei:
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < w and 0 <= ny < h:
                        mask_bytes[ny * w + nx] = 255
    mask = Image.frombytes("L", (w, h), bytes(mask_bytes))
    border = Image.new("RGBA", (w, h), color)
    border.putalpha(mask)
    return Image.alpha_composite(border, img)


def stamp(dst: Layer, src: Layer, ink=INK, diag=False):
    """Composite a part onto dst with its 1px ink outline underneath."""
    im = outlined(src, ink, diag) if ink else (src.im if isinstance(src, Layer) else src)
    paste(dst.im, im, 0, 0)
    return dst


def capsule(layer: Layer, p0, p1, r0, r1, c):
    x0, y0 = p0
    x1, y1 = p1
    dx, dy = x1 - x0, y1 - y0
    L = math.hypot(dx, dy) or 1.0
    nx, ny = -dy / L, dx / L
    layer.poly(
        [
            (x0 + nx * r0, y0 + ny * r0),
            (x1 + nx * r1, y1 + ny * r1),
            (x1 - nx * r1, y1 - ny * r1),
            (x0 - nx * r0, y0 - ny * r0),
        ],
        c,
    )
    layer.circle(x0, y0, r0, c)
    layer.circle(x1, y1, r1, c)
    return layer


def limb(layer: Layer, p0, p1, r0, r1, dark, mid, light, hi=None):
    """A shaded tapered limb: dark base, mid body shifted to the light, bright ridge."""
    capsule(layer, p0, p1, r0, r1, dark)
    capsule(layer, (p0[0] - 0.55, p0[1] - 0.55), (p1[0] - 0.55, p1[1] - 0.55), r0 * 0.66, r1 * 0.66, mid)
    layer.line([(p0[0] - 0.9, p0[1] - 0.9), (p1[0] - 0.9, p1[1] - 0.9)], light, 1)
    if hi is not None:
        layer.px(p0[0] - 1, p0[1] - 1, hi)
    return layer


def bezier(p0, p1, p2, n=16):
    out = []
    for i in range(n + 1):
        t = i / n
        x = (1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t * t * p2[0]
        y = (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t * t * p2[1]
        out.append((x, y))
    return out


def polyline(layer: Layer, pts, c, width=1):
    layer.line(pts, c, width)
    return layer


def soft_glow(cv, cx, cy, r, color, strength=0.8, steps=5, ry=None, power=1.7):
    """Banded, pixel-friendly radial glow (alpha blended)."""
    ry = r if ry is None else ry
    im = cv.im if isinstance(cv, Layer) else cv
    w, h = im.size
    alpha_img = Image.new("L", (w, h), 0)
    ap = alpha_img.load()
    x0, x1 = max(0, int(cx - r) - 1), min(w - 1, int(cx + r) + 1)
    y0, y1 = max(0, int(cy - ry) - 1), min(h - 1, int(cy + ry) + 1)
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            d = math.hypot((x - cx) / max(r, 0.01), (y - cy) / max(ry, 0.01))
            if d >= 1.0:
                continue
            a = (1.0 - d) ** power
            if steps:
                a = math.floor(a * steps + 0.5) / steps
            ap[x, y] = int(clamp(a * strength, 0, 1) * 255)
    gl = Image.new("RGBA", (w, h), (color[0], color[1], color[2], 0))
    gl.putalpha(alpha_img)
    res = Image.alpha_composite(im, gl)
    if isinstance(cv, Layer):
        cv.im = res
    else:
        im.paste(res, (0, 0))
    return cv


def add_layer(cv, layer, opacity=1.0):
    """Alpha-composite a Layer onto a Layer or Image."""
    im = cv.im if isinstance(cv, Layer) else cv
    src = layer.im if isinstance(layer, Layer) else layer
    if opacity < 1.0:
        src = src.copy()
        a = src.getchannel("A").point(lambda v: int(v * opacity))
        src.putalpha(a)
    res = Image.alpha_composite(im, src)
    if isinstance(cv, Layer):
        cv.im = res
    else:
        im.paste(res, (0, 0))
    return cv


BAYER4 = (
    (0, 8, 2, 10),
    (12, 4, 14, 6),
    (3, 11, 1, 9),
    (15, 7, 13, 5),
)


def bayer(x, y):
    return (BAYER4[y & 3][x & 3] + 0.5) / 16.0


def dither_gradient(cv, box, stops, direction="v", serpentine_phase=0):
    """Ordered-dither fill inside box=(x0,y0,x1,y1) (inclusive), opaque.

    stops: [(t, color), ...] with t ascending in 0..1.
    """
    layer = Layer(cv.w, cv.h)
    px = layer.im.load()
    x0, y0, x1, y1 = [int(round(v)) for v in box]
    x0, y0 = max(0, x0), max(0, y0)
    x1, y1 = min(layer.w - 1, x1), min(layer.h - 1, y1)
    length = max(1, (y1 - y0) if direction == "v" else (x1 - x0))
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            t = ((y - y0) if direction == "v" else (x - x0)) / length
            i = 0
            while i < len(stops) - 2 and t > stops[i + 1][0]:
                i += 1
            ta, ca = stops[i]
            tb, cb = stops[i + 1]
            u = clamp((t - ta) / max(tb - ta, 1e-6), 0.0, 1.0)
            px[x, y] = cb if u > bayer(x, y) else ca
    add_layer(cv, layer)
    return layer


def arcs_crescent(layer: Layer, cx, cy, R, a0, a1, thick, c_outer, c_mid=None, c_core=None, n=36, power=0.65, ry_ratio=1.0, start=0.0, end=1.0):
    """A tapered crescent slash arc drawn from angle a0 to a1 (degrees, y-down)."""
    def band(frac, color, radial_shift=0.0):
        outer, inner = [], []
        for i in range(n + 1):
            t = start + (end - start) * i / n
            a = math.radians(a0 + (a1 - a0) * t)
            edge = (math.sin(math.pi * clamp(t, 0, 1)) ** power) if end - start >= 0.999 else (math.sin(math.pi * clamp(t, 0, 1)) ** power)
            th = thick * edge * frac
            ro = R + radial_shift + th * 0.5
            ri = R + radial_shift - th * 0.5
            outer.append((cx + math.cos(a) * ro, cy + math.sin(a) * ro * ry_ratio))
            inner.append((cx + math.cos(a) * ri, cy + math.sin(a) * ri * ry_ratio))
        layer.poly(outer + inner[::-1], color)

    band(1.0, c_outer)
    if c_mid is not None:
        band(0.62, c_mid)
    if c_core is not None:
        band(0.28, c_core)
    return layer


def sparkle(layer: Layer, x, y, r, c, core=None, cross=True):
    x, y = int(round(x)), int(round(y))
    if cross:
        layer.line([(x - r, y), (x + r, y)], c)
        layer.line([(x, y - r), (x, y + r)], c)
    if r >= 2:
        layer.px(x - 1, y, c); layer.px(x + 1, y, c)
        layer.px(x, y - 1, c); layer.px(x, y + 1, c)
    if core is not None:
        layer.px(x, y, core)
        if r >= 3:
            layer.px(x - 1, y - 1, core) if False else None
    return layer


def star_pts(cx, cy, ro, ri, n=5, rot=-90.0):
    pts = []
    for i in range(n * 2):
        a = math.radians(rot + i * 180.0 / n)
        r = ro if i % 2 == 0 else ri
        pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    return pts


def petal(layer: Layer, cx, cy, length, width, angle, c, c_hi=None):
    """A teardrop petal rotated by angle (degrees)."""
    a = math.radians(angle)
    ca, sa = math.cos(a), math.sin(a)
    pts = []
    for i in range(9):
        t = i / 8
        u = (t - 0.5) * length
        hw = width * 0.5 * math.sin(math.pi * t) ** 0.8
        pts.append((u, hw))
    for i in range(8, -1, -1):
        t = i / 8
        u = (t - 0.5) * length
        hw = width * 0.5 * math.sin(math.pi * t) ** 0.8
        pts.append((u, -hw))
    layer.poly([(cx + u * ca - v * sa, cy + u * sa + v * ca) for u, v in pts], c)
    if c_hi is not None:
        layer.line(
            [(cx + (u) * ca - 0 * sa, cy + (u) * sa) for u in (-length * 0.25, 0, length * 0.25)],
            c_hi,
            1,
        )
    return layer


def draw_blade(
    dst: Layer,
    base,
    tip,
    curve=1.6,
    width=4.2,
    body=STEEL,
    hi=WHITE,
    dk=STEEL_D,
    fuller=None,
    t_full=0.42,
    guard_w=7.0,
    guard_col=GOLD,
    guard_hi=GOLD_H,
    grip=5.0,
    grip_col=WM,
    pommel=True,
    ink=INK,
    outline=True,
):
    """Curved saber blade (dao) from base to tip, with guard + wrapped grip."""
    layer = Layer(dst.w, dst.h)
    bx, by = base
    tx, ty = tip
    dx, dy = tx - bx, ty - by
    L = math.hypot(dx, dy) or 1.0
    ux, uy = dx / L, dy / L
    nx, ny = -uy, ux
    mx, my = (bx + tx) / 2, (by + ty) / 2
    cx, cy = mx + nx * curve, my + ny * curve
    n = max(10, int(L * 2.5))
    centers, normals, halfs = [], [], []
    for i in range(n + 1):
        t = i / n
        px = (1 - t) ** 2 * bx + 2 * (1 - t) * t * cx + t * t * tx
        py = (1 - t) ** 2 * by + 2 * (1 - t) * t * cy + t * t * ty
        tgx = 2 * (1 - t) * (cx - bx) + 2 * t * (tx - cx)
        tgy = 2 * (1 - t) * (cy - by) + 2 * t * (ty - cy)
        tl = math.hypot(tgx, tgy) or 1.0
        pnx, pny = -tgy / tl, tgx / tl
        profile = 0.74 + 0.26 * math.exp(-((t - 0.6) / 0.3) ** 2)
        hw = width * 0.5 * profile * (1 - t ** 4.0) if t > 0 else width * 0.42
        centers.append((px, py))
        normals.append((pnx, pny))
        halfs.append(max(0.0, hw))
    left = [(c[0] + nn[0] * hw, c[1] + nn[1] * hw) for c, nn, hw in zip(centers, normals, halfs)]
    right = [(c[0] - nn[0] * hw, c[1] - nn[1] * hw) for c, nn, hw in zip(centers, normals, halfs)]
    # body
    layer.poly(left + right[::-1], body)
    # spine (dark) on the +normal side
    layer.line([(p[0] - nn[0] * 0.55, p[1] - nn[1] * 0.55) for p, nn in zip(left, normals)][2:], dk, 1)
    # cutting edge highlight on the -normal side
    layer.line([(p[0] + nn[0] * 0.55, p[1] + nn[1] * 0.55) for p, nn in zip(right, normals)][4:], hi, 1)
    # fuller
    if fuller is not None:
        k = max(2, int(n * t_full))
        layer.line([(p[0] - nn[0] * 0.35, p[1] - nn[1] * 0.35) for p, nn in zip(centers, normals)][1:k], fuller, 1)
    # tip glint
    layer.px(tx, ty, hi)
    # guard
    if guard_w > 0:
        gx, gy = bx + ux * 1.0, by + uy * 1.0
        capsule(layer, (gx - nx * guard_w / 2, gy - ny * guard_w / 2), (gx + nx * guard_w / 2, gy + ny * guard_w / 2), 1.4, 1.4, guard_col)
        capsule(
            layer,
            (gx - nx * (guard_w / 2 - 1.5) - 0.4, gy - ny * (guard_w / 2 - 1.5) - 0.4),
            (gx + nx * (guard_w / 2 - 1.5) - 0.4, gy + ny * (guard_w / 2 - 1.5) - 0.4),
            0.8,
            0.8,
            guard_hi,
        )
    # grip + pommel behind the guard
    if grip > 0:
        g0 = (bx - ux * grip, by - uy * grip)
        capsule(layer, g0, (bx, by), 1.5, 1.4, grip_col)
        layer.line([(g0[0] + nx * 0.6, g0[1] + ny * 0.6), (bx + nx * 0.6, by + ny * 0.6)], WH, 1)
        # wrap bands
        for k in range(1, 4):
            tt = k / 4
            wx_, wy_ = lerp(g0[0], bx, tt), lerp(g0[1], by, tt)
            layer.line([(wx_ - nx * 1.2, wy_ - ny * 1.2), (wx_ + nx * 1.2, wy_ + ny * 1.2)], GOLD, 1)
        if pommel:
            layer.circle(g0[0] - ux * 1.0, g0[1] - uy * 1.0, 1.9, guard_col)
            layer.px(g0[0] - ux * 1.0 - 0.6, g0[1] - uy * 1.0 - 0.6, guard_hi)
    if outline:
        stamp(dst, layer, ink)
    else:
        add_layer(dst, layer)
    return layer


# ===========================================================================
# Boss 1 — 血衣护法 boss_guardian: heavy armour, twin sabers, charging stance
# ===========================================================================
def _guardian_body(f: Layer, bx: int, by: int, pose: str):
    """Draw body + helmet + pauldrons (no blades / hands handled by caller)."""
    ar_d, ar_m, ar_l, ar_hi, ar_s = rgb("#121c2e"), rgb("#243a57"), rgb("#41648a"), rgb("#7ea4c2"), rgb("#d6e8f2")
    red_d, red_m, red, red_hi, red_s = rgb("#3d1220"), rgb("#7a1f2b"), rgb("#b2303c"), rgb("#e15843"), rgb("#ff9a6e")
    gd, gold, gold_h = GD, GOLD, GOLD_L

    # ---------------- cape (behind everything) ----------------
    if pose in ("idle_0", "idle_1"):
        lift = 0 if pose == "idle_0" else 2
        cape = [(25, 23), (18, 26), (11, 33), (7, 43), (4, 54), (2, 63),
                (5, 60), (7, 66), (10, 59), (13, 65), (16, 57), (19, 63), (22, 54), (25, 46)]
        if lift:
            cape = [(x - (1 if y < 48 else 0), y - (lift if x < 12 else 0)) for x, y in cape]
    elif pose == "cast_windup":
        cape = [(25, 26), (17, 29), (10, 36), (6, 47), (3, 59), (1, 67),
                (5, 62), (6, 69), (10, 62), (12, 68), (16, 60), (19, 66), (22, 56), (25, 48)]
    else:  # cast_strike — cape streams behind a rightward lunge
        cape = [(24, 25), (16, 27), (8, 31), (3, 38), (0 + 2, 46), (0 + 1, 55),
                (4, 49), (4, 58), (8, 51), (10, 60), (14, 51), (17, 58), (21, 49), (24, 45)]
    cape = [(x + bx, y + by) for x, y in cape]
    cap = Layer(f.w, f.h)
    cap.poly(cape, red_m)
    # shadowed lower folds
    cap.poly([cape[0], cape[len(cape) // 2 + 1], cape[len(cape) // 2 + 2], cape[-2], cape[-1], cape[-3], (25 + bx, 40 + by)], red_d)
    # lit upper rim
    cap.line([cape[1], cape[2], cape[3]], red, 2)
    cap.line([cape[2], cape[3]], red_hi, 1)
    # fold lines
    for i in range(5, len(cape) - 1, 2):
        cap.line([cape[i], (cape[i][0] + 2 + bx * 0, cape[i][1] - 6)], red, 1)
    cap.line([cape[-1], cape[-3]], red, 1)
    stamp(f, cap)

    # ---------------- legs + boots ----------------
    legs = Layer(f.w, f.h)
    for s in (-1, 1):
        cx_leg = 28 + s * 10.5 + bx
        top = (cx_leg, 50 + by)
        bot = (cx_leg + s * 1.5, 63 + by)
        limb(legs, top, bot, 4.4, 3.7, ar_d, ar_m, ar_l, ar_hi)
        # knee plate
        kx, ky = cx_leg + s * 0.9, 53.5 + by
        legs.circle(kx, ky, 3.3, ar_l)
        legs.circle(kx - 0.7, ky - 0.7, 1.9, ar_hi)
        legs.px(kx - 1, ky - 1, ar_s)
        legs.px(kx, ky, gold)
        # ankle gold band
        legs.rect(cx_leg + s * 1.5 - 3.4, 61.5 + by, cx_leg + s * 1.5 + 3.4, 62.5 + by, gold)
        # boot: heel → toe pointing outwards
        heel = (cx_leg + s * 1.5, 65.5 + by)
        toe = (cx_leg + s * 5.2, 66.6 + by)
        capsule(legs, heel, toe, 3.2, 3.0, ar_d)
        capsule(legs, (heel[0] - 0.4, heel[1] - 0.7), (toe[0] - 0.4, toe[1] - 0.7), 2.0, 2.0, ar_m)
        legs.line([(heel[0] - 0.8, heel[1] - 2.0), (toe[0], toe[1] - 2.2)], ar_l, 1)
        # toe cap
        legs.circle(toe[0], toe[1], 2.3, ar_l)
        legs.px(toe[0] - 1, toe[1] - 1, gold_h)
        # sole ink
        legs.line([(heel[0] - 2.8, 68.4 + by), (toe[0] + 2.6, 69.4 + by)], INK, 1)
    stamp(f, legs)

    # ---------------- tassets / armoured skirt ----------------
    if pose == "cast_windup":
        dy_t = 3
    elif pose == "cast_strike":
        dy_t = 1
    else:
        dy_t = 0 if pose == "idle_0" else 1
    sk = Layer(f.w, f.h)
    skirt = [(16, 42), (40, 42), (46, 54), (42, 58), (37, 55), (31, 59), (24, 55), (18, 58), (10, 53)]
    skirt = [(x + bx, y + by + dy_t) for x, y in skirt]
    sk.poly(skirt, ar_m)
    # lit top plates
    sk.poly([(skirt[0][0] + 1, skirt[0][1]), (skirt[0][0] + 12, skirt[0][1]), (skirt[0][0] + 8, skirt[0][1] + 9), (skirt[0][0] - 3, skirt[0][1] + 3)], ar_l)
    sk.poly([(skirt[1][0] - 12, skirt[1][1]), (skirt[1][0] - 1, skirt[1][1]), (skirt[1][0] + 2, skirt[1][1] + 3), (skirt[1][0] - 6, skirt[1][1] + 9)], ar_l)
    # plate dividers
    for fx in (-12, -1, 11):
        sk.line([(28 + fx + bx, 43 + by + dy_t), (28 + fx + bx * 1.0 + fx * 0.18, 56 + by + dy_t)], ar_d, 1)
    sk.line([(28 - 15 + bx, 44 + by + dy_t), (28 - 15 + bx, 54 + by + dy_t)], ar_hi, 1)
    sk.line([(28 + 16 + bx, 44 + by + dy_t), (28 + 16 + bx, 53 + by + dy_t)], ar_hi, 1)
    # gold hem studs
    for px_, py_ in ((12, 53), (19, 56), (38, 55.4), (44, 53.4)):
        sk.px(px_ + bx + 1, py_ + by + dy_t, gold)
    # front crimson tabard
    tab = [(24, 42), (32, 42), (34, 57), (28, 62), (22, 57)]
    tab = [(x + bx, y + by + dy_t) for x, y in tab]
    sk.poly(tab, red)
    sk.poly([(26, 43), (28, 43), (28, 59), (25, 56)], red_hi)
    sk.line([tab[0], tab[4], tab[3], tab[2]], red_d, 1)
    sk.poly([(28, 48), (31, 52), (28, 56), (25, 52)], gold)
    sk.poly([(28, 50), (29.6, 52), (28, 54), (26.4, 52)], red_d)
    sk.px(28 + bx, 52 + by + dy_t, gold_h)
    stamp(f, sk)

    # ---------------- torso cuirass ----------------
    tor = Layer(f.w, f.h)
    torso = [(18, 26), (38, 26), (40, 33), (38, 43), (18, 43), (16, 33)]
    torso = [(x + bx, y + by) for x, y in torso]
    tor.poly(torso, ar_m)
    # left pec (lit) & right pec (slightly darker)
    tor.poly([(19, 27.5), (27.5, 27.5), (27, 36), (18, 35)], ar_l)
    tor.poly([(29, 27.5), (37.5, 27.5), (38, 35), (29.5, 36)], mix(ar_l, ar_m, 0.35))
    tor.line([(19.5, 28.5), (26.5, 28.5)], ar_hi, 1)
    tor.line([(30, 28.5), (37, 28.5)], ar_hi, 1)
    tor.line([(28.5, 28), (28.5, 41)], ar_d, 1)
    # ribs / abdomen plates
    tor.line([(19, 37.5), (37, 37.5)], ar_d, 1)
    tor.line([(19, 40), (37, 40)], ar_d, 1)
    tor.line([(20, 36.6), (36, 36.6)], ar_l, 1)
    tor.line([(20, 39.2), (36, 39.2)], ar_l, 1)
    # side shadows
    tor.line([(17.5, 31), (19, 42)], ar_d, 1)
    tor.line([(39, 31), (38, 42)], ar_d, 1)
    # gold collar
    tor.rect(21 + bx, 25 + by, 35 + bx, 26 + by, gd)
    tor.rect(22 + bx, 25 + by, 34 + bx, 25 + by, gold_h)
    # chest emblem: crimson diamond + gold core
    cx0, cy0 = 28 + bx, 32 + by
    tor.poly([(cx0, cy0 - 4), (cx0 + 4, cy0), (cx0, cy0 + 4), (cx0 - 4, cy0)], red)
    tor.poly([(cx0, cy0 - 2.5), (cx0 + 2.5, cy0), (cx0, cy0 + 2.5), (cx0 - 2.5, cy0)], red_hi)
    tor.px(cx0, cy0, gold_h); tor.px(cx0 - 1, cy0, GOLD_L); tor.px(cx0, cy0 - 1, GOLD_L)
    # belt
    tor.rect(17 + bx, 42 + by, 39 + bx, 45 + by, gd)
    tor.rect(18 + bx, 42 + by, 38 + bx, 43 + by, gold)
    tor.rect(19 + bx, 42 + by, 26 + bx, 42 + by, gold_h)
    tor.rect(25 + bx, 41 + by, 31 + bx, 46 + by, gd)
    tor.rect(26 + bx, 41 + by, 30 + bx, 45 + by, gold_h)
    tor.rect(27 + bx, 42 + by, 29 + bx, 44 + by, red)
    tor.px(28 + bx, 43 + by, gold_h)
    # crimson sash tail at the left hip
    tor.poly([(17 + bx, 44 + by), (21 + bx, 45 + by), (19 + bx, 53 + by), (15 + bx, 57 + by), (14 + bx, 52 + by)], red)
    tor.line([(19 + bx, 45 + by), (17 + bx, 54 + by)], red_hi, 1)
    stamp(f, tor)

    # ---------------- pauldrons (big, layered, spiked) ----------------
    for s in (-1, 1):
        p = Layer(f.w, f.h)
        cx0, cy0 = 28 + s * 16 + bx, 28 + by
        # under lobe
        p.ell(cx0, cy0 + 2.5, 8.2, 6.6, ar_d)
        p.ell(cx0 + s * 0.4, cy0 + 1.5, 7.6, 5.8, ar_m)
        # top plate
        p.ell(cx0 + s * 0.6, cy0 - 1.6, 7.4, 4.8, ar_l)
        p.ell(cx0 - 0.6, cy0 - 2.6, 4.8, 2.6, ar_hi)
        p.px(cx0 - 2 + s, cy0 - 3, ar_s); p.px(cx0 - 1 + s, cy0 - 3, ar_s); p.px(cx0 - 2 + s, cy0 - 4, ar_s)
        # plate separation
        p.line([(cx0 - s * 7, cy0 + 1), (cx0 + s * 7.4, cy0 + 1)], ar_d, 1)
        p.line([(cx0 - s * 6.4, cy0 + 4), (cx0 + s * 6.6, cy0 + 4)], gd, 1)
        # gold rim studs
        for k in (-4, 0, 4):
            p.px(cx0 + k, cy0 + 4, gold)
        # upswept spike
        sp0 = (cx0 + s * 4.5, cy0 - 4.5)
        sp1 = (cx0 + s * 9.0, cy0 - 12.5)
        capsule(p, sp0, sp1, 2.2, 0.5, ar_l)
        p.line([(sp0[0] - s * 0.8, sp0[1] + 0.3), (sp1[0] - s * 0.6, sp1[1] + 1.2)], ar_hi, 1)
        p.circle(sp1[0], sp1[1], 1.2, gold_h)
        p.line([(sp0[0] - s * 2.2, sp0[1] + 1.0), (sp0[0] + s * 2.0, sp0[1] + 1.6)], gold, 2)
        stamp(f, p)

    # ---------------- helmet ----------------
    hd = Layer(f.w, f.h)
    hx0, hy0 = 28 + bx, 15.5 + by
    # horns
    for s in (-1, 1):
        capsule(hd, (hx0 + s * 6.2, hy0 - 3.6), (hx0 + s * 10.6, hy0 - 9.8), 1.9, 0.6, ar_l)
        hd.line([(hx0 + s * 6.6, hy0 - 4.4), (hx0 + s * 10.2, hy0 - 9.0)], ar_hi, 1)
        hd.circle(hx0 + s * 10.6, hy0 - 9.8, 1.2, gold_h)
        hd.circle(hx0 + s * 6.4, hy0 - 3.8, 2.2, gold)
    # plume (behind dome, flowing left)
    pl = Layer(f.w, f.h)
    if pose in ("idle_0", "cast_windup"):
        plume_pts = [(hx0 - 1, hy0 - 8), (hx0 - 5, hy0 - 11), (hx0 - 9, hy0 - 11), (hx0 - 12, hy0 - 7.5)]
    elif pose == "idle_1":
        plume_pts = [(hx0 - 1, hy0 - 8), (hx0 - 5, hy0 - 12), (hx0 - 10, hy0 - 12.5), (hx0 - 13.5, hy0 - 9)]
    else:  # cast_strike — plume streams straight back horizontally
        plume_pts = [(hx0 - 1, hy0 - 8), (hx0 - 6, hy0 - 9.5), (hx0 - 11, hy0 - 9), (hx0 - 14, hy0 - 6)]
    for i in range(len(plume_pts) - 1):
        capsule(pl, plume_pts[i], plume_pts[i + 1], 2.7 - i * 0.55, 2.2 - i * 0.55, red)
    for i in range(len(plume_pts) - 1):
        capsule(pl, (plume_pts[i][0], plume_pts[i][1] - 0.9), (plume_pts[i + 1][0], plume_pts[i + 1][1] - 0.9), 1.3 - i * 0.3, 1.0 - i * 0.3, red_hi)
    stamp(hd, pl)
    # dome
    dome = Layer(f.w, f.h)
    dome.ell(hx0, hy0, 7.6, 7.0, ar_m)
    dome.ell(hx0 - 0.8, hy0 - 1.2, 5.8, 5.2, ar_l)
    dome.ell(hx0 - 2.2, hy0 - 2.8, 3.2, 2.6, ar_hi)
    dome.px(hx0 - 4, hy0 - 4, ar_s); dome.px(hx0 - 3, hy0 - 5, ar_s); dome.px(hx0 - 5, hy0 - 3, ar_s)
    # gold crest fin
    dome.poly([(hx0 - 1.4, hy0 - 6.5), (hx0 + 1.4, hy0 - 6.5), (hx0 + 2.0, hy0 - 9.5), (hx0, hy0 - 11.5), (hx0 - 2.0, hy0 - 9.5)], gold)
    dome.line([(hx0 - 1.2, hy0 - 7.5), (hx0, hy0 - 10.6)], gold_h, 1)
    dome.px(hx0 + 1, hy0 - 9, GOLD_L)
    # brow band
    dome.rect(hx0 - 7.2, hy0 + 0.5, hx0 + 7.2, hy0 + 2.2, gd)
    dome.rect(hx0 - 6.6, hy0 + 0.8, hx0 + 6.6, hy0 + 1.6, gold)
    dome.rect(hx0 - 5.2, hy0 + 0.8, hx0 - 1, hy0 + 1.2, gold_h)
    dome.px(hx0, hy0 + 2, red_hi); dome.px(hx0 - 1, hy0 + 2, red); dome.px(hx0 + 1, hy0 + 2, red)
    stamp(hd, dome)
    # faceplate
    fp = Layer(f.w, f.h)
    fp.poly([(hx0 - 5.8, hy0 + 2), (hx0 + 5.8, hy0 + 2), (hx0 + 5.6, hy0 + 6.2), (hx0 + 2.8, hy0 + 9.2), (hx0 - 2.8, hy0 + 9.2), (hx0 - 5.6, hy0 + 6.2)], rgb("#0c1420"))
    # cheek guards
    fp.poly([(hx0 - 7.4, hy0 + 2.5), (hx0 - 5.4, hy0 + 2.5), (hx0 - 5.2, hy0 + 8.6), (hx0 - 7.0, hy0 + 7.0)], ar_l)
    fp.poly([(hx0 + 7.4, hy0 + 2.5), (hx0 + 5.4, hy0 + 2.5), (hx0 + 5.2, hy0 + 8.6), (hx0 + 7.0, hy0 + 7.0)], ar_l)
    fp.line([(hx0 - 6.8, hy0 + 3.6), (hx0 - 6.2, hy0 + 6.6)], ar_hi, 1)
    fp.line([(hx0 + 6.8, hy0 + 3.6), (hx0 + 6.2, hy0 + 6.6)], ar_hi, 1)
    # mouth grill
    fp.line([(hx0 - 2.4, hy0 + 6.4), (hx0 + 2.4, hy0 + 6.4)], ar_l, 1)
    fp.line([(hx0 - 1.8, hy0 + 7.9), (hx0 + 1.8, hy0 + 7.9)], ar_m, 1)
    for kx in (-1, 1):
        fp.px(hx0 + kx * 2, hy0 + 6.0, gd); fp.px(hx0 + kx * 2, hy0 + 6.1, gd)
    stamp(hd, fp)
    # eyes (glow, no ink so they stay hot)
    ey = Layer(f.w, f.h)
    eye_c = RGB_EYE = rgb("#ffb347")
    hot = rgb("#fff1b8")
    ey.line([(hx0 - 4, hy0 + 4.2), (hx0 - 2, hy0 + 4.2)], eye_c, 1)
    ey.line([(hx0 + 2, hy0 + 4.2), (hx0 + 4, hy0 + 4.2)], eye_c, 1)
    ey.px(hx0 - 3, hy0 + 4, hot); ey.px(hx0 + 3, hy0 + 4, hot)
    if pose in ("cast_windup", "cast_strike"):
        ey.px(hx0 - 4, hy0 + 5, red_hi); ey.px(hx0 + 4, hy0 + 5, red_hi)
        ey.px(hx0 - 2, hy0 + 5, red_hi); ey.px(hx0 + 2, hy0 + 5, red_hi)
        soft_glow(ey, hx0, hy0 + 4.5, 7, red_hi, 0.5, 4)
    add_layer(f, ey)
    stamp(f, hd)


def _guardian_arms(f: Layer, bx: int, by: int, hl, hr, dy_t: int, pose: str):
    """Upper arms + gauntlets, drawn over blades' bases."""
    ar_d, ar_m, ar_l, ar_hi, ar_s = rgb("#121c2e"), rgb("#243a57"), rgb("#41648a"), rgb("#7ea4c2"), rgb("#d6e8f2")
    for s, hand in ((-1, hl), (1, hr)):
        a = Layer(f.w, f.h)
        # elbow position sits between shoulder and hand
        sh = (28 + s * 16.5 + bx, 32 + by)
        el = ((sh[0] + hand[0]) / 2 + s * 1.5, (sh[1] + hand[1]) / 2 + 2)
        limb(a, sh, el, 3.8, 3.2, ar_d, ar_m, ar_l, ar_hi)
        # elbow couter
        a.circle(el[0], el[1], 3.2, ar_l); a.circle(el[0] - 0.6, el[1] - 0.6, 1.8, ar_hi)
        a.px(el[0], el[1], GOLD)
        # gauntlet: elbow → fist
        limb(a, el, hand, 3.7, 4.3, ar_d, ar_l, ar_hi, ar_s)
        # gold cuff
        cxp, cyp = lerp(el[0], hand[0], 0.42), lerp(el[1], hand[1], 0.42)
        a.circle(cxp, cyp, 4.3, GD)
        a.circle(cxp - 0.4, cyp - 0.4, 3.3, GOLD)
        a.px(cxp - 1, cyp - 1, GOLD_H)
        # knuckle studs
        a.circle(hand[0], hand[1], 3.3, ar_l)
        a.circle(hand[0] - 0.5, hand[1] - 0.7, 1.8, ar_hi)
        a.px(hand[0] - 1, hand[1] - 1, ar_s); a.px(hand[0] + 1, hand[1], GOLD)
        stamp(f, a)


def draw_guardian(pose: str) -> Image.Image:
    f = Layer(56, 72)
    if pose in ("idle_0", "idle_1"):
        bx, by = 0, (0 if pose == "idle_0" else 1)
        dy_t = 0 if pose == "idle_0" else 1
        hl = (9.5 + bx, 45.5 + by)
        hr = (46.5 + bx, 44.5 + by)
    elif pose == "cast_windup":
        bx, by, dy_t = 0, 3, 3
        hl = (11.5 + bx, 45 + by)
        hr = (44.5 + bx, 45 + by)
    else:
        bx, by, dy_t = 2, 1, 1
        hl = (16.5 + bx, 44.5 + by)
        hr = (48.5 + bx, 41.5 + by)

    # --- charge / slash FX behind the figure -------------------------------
    fx = Layer(56, 72)
    if pose == "cast_windup":
        # crimson gathering aura + rising embers
        soft_glow(fx, 28, 40, 26, RL, 0.3, 4, ry=28)
        for ex, ey_, r in ((5, 60, 2), (50, 61, 2), (3, 42, 1), (52, 37, 1), (16, 9, 1), (40, 7, 1), (8, 24, 1), (49, 20, 1)):
            sparkle(fx, ex, ey_, r, RL, RHH)
        for ex, ey_ in ((10, 64), (46, 65), (24, 68), (33, 67), (48, 50), (7, 52)):
            fx.px(ex, ey_, RH)
        add_layer(f, fx)
    elif pose == "cast_strike":
        soft_glow(fx, 41, 40, 24, RL, 0.32, 4, ry=32)
        # speed lines behind
        for sx, sy, ln in ((2, 30, 7), (3, 37, 6), (3, 51, 6), (4, 57, 4), (5, 22, 5)):
            fx.line([(sx, sy), (sx + ln, sy - 1)], mix(CY_L, WHITE, 0.4), 1)
        for sx, sy, ln in ((6, 33, 5), (4, 47, 5)):
            fx.line([(sx, sy), (sx + ln, sy)], RH, 1)
        add_layer(f, fx)

    _guardian_body(f, bx, by, pose)

    # --- blades (drawn in front of the armour, gauntlets cover the grips) --
    if pose == "idle_0":
        draw_blade(f, hl, (1.5, 25.5), curve=2.2, width=4.6, fuller=R, guard_w=7.5)
        draw_blade(f, hr, (54.5, 23.5), curve=-2.4, width=4.8, fuller=R, guard_w=7.5)
    elif pose == "idle_1":
        draw_blade(f, hl, (1.0, 26.5), curve=2.4, width=4.6, fuller=R, guard_w=7.5)
        draw_blade(f, hr, (54.5, 25.0), curve=-2.5, width=4.8, fuller=R, guard_w=7.5)
    elif pose == "cast_windup":
        draw_blade(f, hl, (24.5, 10.5), curve=-2.8, width=5.0, fuller=RL, guard_w=8.0)
        draw_blade(f, hr, (31.5, 9.5), curve=3.0, width=5.2, fuller=RL, guard_w=8.0)
    else:  # cast_strike — both sabres thrust forward
        draw_blade(f, hl, (49.5, 51.0), curve=-2.4, width=5.0, fuller=RL, guard_w=8.0)
        draw_blade(f, hr, (55.0, 21.0), curve=2.8, width=5.2, fuller=RL, guard_w=8.0)

    _guardian_arms(f, bx, by, hl, hr, dy_t, pose)

    # --- foreground FX (slashes, charge ring, hot glints) ------------------
    top = Layer(56, 72)
    if pose == "cast_windup":
        # broken crimson charge ring + rising sparks
        arcs_crescent(top, 28, 46, 26.0, 162, 248, 3.0, R, RL, RHH, n=24, power=0.75)
        arcs_crescent(top, 28, 46, 26.0, 292, 378, 3.0, R, RL, RHH, n=24, power=0.75)
        arcs_crescent(top, 28, 46, 21.0, 185, 232, 1.6, RL, RHH, None, n=18, power=0.8)
        arcs_crescent(top, 28, 46, 21.0, 308, 355, 1.6, RL, RHH, None, n=18, power=0.8)
        for ex, ey_, r in ((23, 9, 2), (35, 7, 2), (27, 3, 1), (7, 34, 1), (49, 32, 1), (12, 52, 1), (44, 52, 1)):
            sparkle(top, ex, ey_, r, RHH, WHITE)
    elif pose == "cast_strike":
        # two blazing sabre crescents sweeping ahead of the boss
        arcs_crescent(top, 25, 39, 27, -76, 60, 9.0, R, RL, RHH, n=36, power=0.6)
        arcs_crescent(top, 25, 39, 26.2, -64, 48, 4.4, RL, RHH, WHITE, n=32, power=0.68)
        arcs_crescent(top, 26, 44, 23, 20, 98, 4.2, R, RL, RHH, n=24, power=0.72)
        for ex, ey_, r in ((52, 26, 2), (41, 4, 2), (51, 55, 2), (30, 66, 1), (16, 17, 1), (36, 50, 1)):
            sparkle(top, ex, ey_, r, RHH, WHITE)
    add_layer(f, top)
    return f.im


# ===========================================================================
# Boss 2 — 血衣长老 boss_elder: hooded, robed, gnarled staff, ghost-fire caster
# ===========================================================================
def soft_circle(cv, cx, cy, r, c_mid, c_light, c_hot, c_core, ink=None):
    """Layered glowing orb: stamp with dark ink rim."""
    layer = Layer(cv.w, cv.h)
    layer.circle(cx, cy, r, c_mid)
    layer.circle(cx - 0.3, cy - 0.4, r * 0.78, c_light)
    layer.circle(cx - 0.4, cy - 0.6, r * 0.5, c_hot)
    layer.circle(cx - 0.4, cy - 0.7, r * 0.24, c_core)
    if ink is not None:
        stamp(cv, layer, ink)
    else:
        add_layer(cv, layer)


def flame_orb(cv, cx, cy, r, flame_h=1.3, lean=0.0, rng=None, glow=0.55, glow_r=None, colors=None):
    """Ghost-fire orb with a flickering flame crown, used by the elder boss."""
    if colors is None:
        colors = (JD, JM, J, JL, JH, WHITE)
    c_ink, c_dark, c_mid, c_light, c_hot, c_core = colors
    rng = rng or random.Random(7)
    soft_glow(cv, cx, cy - r * 0.4, glow_r or r * 3.4, c_light, glow, 5, power=1.7)
    fl = Layer(cv.w, cv.h)
    # outer flame crown (three tongues) behind the orb
    h = r * 2.2 * flame_h
    pts = [
        (cx - r * 0.85, cy - r * 0.2),
        (cx - r * 0.95, cy - r * 0.9),
        (cx - r * 0.55 + lean * 4, cy - r * 0.6),
        (cx - r * 0.25 + lean * 5, cy - h * 0.5),
        (cx + r * 0.05 + lean * 7, cy - h),
        (cx + r * 0.35 + lean * 6, cy - h * 0.45),
        (cx + r * 0.6, cy - r * 1.05),
        (cx + r * 0.95, cy - r * 0.35),
    ]
    fl.poly(pts, c_light)
    inner = [
        (cx - r * 0.55, cy),
        (cx - r * 0.45 + lean * 4, cy - r * 0.85),
        (cx - r * 0.1 + lean * 6, cy - h * 0.55),
        (cx + r * 0.12 + lean * 5, cy - h * 0.74),
        (cx + r * 0.45, cy - r * 0.7),
        (cx + r * 0.55, cy),
    ]
    fl.poly(inner, c_hot)
    fl.poly(
        [(cx - r * 0.25, cy), (cx - r * 0.08 + lean * 4, cy - r * 0.8), (cx + r * 0.15 + lean * 3, cy - h * 0.4), (cx + r * 0.28, cy)],
        c_core,
    )
    # small side wisp
    fl.poly([(cx + r * 0.75, cy - r * 0.5), (cx + r * 1.25, cy - r * 0.95), (cx + r * 1.05, cy - r * 0.25)], c_hot)
    stamp(cv, fl, c_ink)
    soft_circle(cv, cx, cy, r, c_mid, c_light, c_hot, c_core, ink=c_ink)
    # hot glint
    gl = Layer(cv.w, cv.h)
    gl.px(cx - r * 0.45, cy - r * 0.5, c_core)
    add_layer(cv, gl)


def elder_staff(dst: Layer, base, top, orb_r=4.0, flame_h=1.0, lean=0.0, orb_colors=None, ink=INK, glow=0.55, prongs=True, tip_glow=True):
    """Gnarled wooden staff from base (butt on the ground) to top (orb centre)."""
    wood = Layer(dst.w, dst.h)
    bx, by = base
    tx, ty = top
    # curved shaft: quadratic bezier, belly to the left
    dx, dy = tx - bx, ty - by
    L = math.hypot(dx, dy) or 1.0
    nx, ny = -dy / L, dx / L  # perpendicular (points left when going up)
    ctrl = ((bx + tx) / 2 + nx * 4.5, (by + ty) / 2 + ny * 4.5)
    pts = bezier(base, ctrl, top, 20)
    for i in range(len(pts) - 1):
        t = i / (len(pts) - 1)
        r = 2.5 if t < 0.25 else (2.2 if t > 0.88 else 1.9)
        capsule(wood, pts[i], pts[i + 1], r, r, WM)
    # wood highlight + shadow
    wood.line([(p[0] - 0.8, p[1] - 0.5) for p in pts[2:-1]], WL, 1)
    wood.line([(p[0] + 1.0, p[1] + 0.5) for p in pts[2:-1]], WD, 1)
    wood.line([(p[0] - 0.9, p[1] - 0.6) for p in pts[3:12]], WH, 1)
    # knots
    for k in (5, 9, 13, 17):
        p = pts[k]
        wood.circle(p[0] + 1.8 * (1 if k % 2 else -1), p[1], 1.7, WM)
        wood.px(p[0] + 1.8 * (1 if k % 2 else -1) - 0.5, p[1] - 0.5, WL)
    # gold ferrule at the butt
    b = pts[0]
    capsule(wood, (b[0] - 0.6, b[1] - 0.4), (b[0] + 1.2, b[1] - 4.2), 2.4, 2.2, GD)
    wood.line([(b[0] - 2.0, b[1] - 2), (b[0] - 0.4, b[1] - 5.2)], GOLD, 1)
    # claw prongs hugging the orb
    if prongs:
        top_pt = pts[-1]
        for s in (-1, 1):
            p0 = (top_pt[0] + s * 1.6, top_pt[1] + 5.0)
            p1 = (top_pt[0] + s * (orb_r + 2.6), top_pt[1] + 1.5)
            p2 = (top_pt[0] + s * (orb_r * 0.7 + 1.0), top_pt[1] - orb_r * 0.9)
            pr = bezier(p0, p1, p2, 8)
            for i in range(len(pr) - 1):
                capsule(wood, pr[i], pr[i + 1], 1.9 - i * 0.12, 1.8 - i * 0.12, WM)
            wood.line([(p[0] - 0.6, p[1] - 0.3) for p in pr[1:]], WL, 1)
            wood.px(pr[-1][0], pr[-1][1], GOLD)
        # gold collar where the prongs split
        collar = pts[-4]
        capsule(wood, (collar[0] - 2.8, collar[1]), (collar[0] + 2.8, collar[1]), 1.3, 1.3, GOLD)
        wood.px(collar[0] - 1, collar[1] - 1, GOLD_H)
    stamp(dst, wood, ink)
    # orb + flame crown
    oc = orb_colors or (JD, JM, J, JL, JH, WHITE)
    soft_glow(dst, tx, ty, orb_r * 3.6, oc[3], glow, 5, power=1.7)
    fl = Layer(dst.w, dst.h)
    r = orb_r
    h = r * 2.2 * flame_h
    ptsf = [
        (tx - r * 0.85, ty - r * 0.2), (tx - r * 0.95, ty - r * 0.9), (tx - r * 0.55 + lean * 4, ty - r * 0.6),
        (tx - r * 0.25 + lean * 5, ty - h * 0.5), (tx + r * 0.05 + lean * 7, ty - h),
        (tx + r * 0.35 + lean * 6, ty - h * 0.45), (tx + r * 0.6, ty - r * 1.05), (tx + r * 0.95, ty - r * 0.35),
    ]
    fl.poly(ptsf, oc[3])
    fl.poly([(tx - r * 0.55, ty), (tx - r * 0.45 + lean * 4, ty - r * 0.85), (tx - r * 0.1 + lean * 6, ty - h * 0.55),
             (tx + r * 0.12 + lean * 5, ty - h * 0.74), (tx + r * 0.45, ty - r * 0.7), (tx + r * 0.55, ty)], oc[4])
    fl.poly([(tx - r * 0.25, ty), (tx - r * 0.08 + lean * 4, ty - r * 0.8), (tx + r * 0.15 + lean * 3, ty - h * 0.4), (tx + r * 0.28, ty)], oc[5])
    stamp(dst, fl, oc[0])
    soft_circle(dst, tx, ty, r, oc[2], oc[3], oc[4], oc[5], ink=oc[0])
    if tip_glow:
        top = Layer(dst.w, dst.h)
        sparkle(top, tx + r * 1.9, ty - r * 1.6, 2, oc[4], oc[5])
        sparkle(top, tx - r * 1.8, ty - r * 1.9, 1, oc[4], oc[5])
        add_layer(dst, top)


def _elder_robe(f: Layer, bx: int, by: int, pose: str):
    """Bell-shaped layered robe, indigo mantle, stole, sleeves."""
    red_d, red_m, red, red_hi = rgb("#3d1220"), rgb("#681d2d"), rgb("#a12836"), rgb("#d9473a")
    hl, hh = rgb("#e86a52"), rgb("#ff9a6e")
    nd, nm, nl = rgb("#101a2e"), rgb("#1b2c47"), rgb("#2f4a6b")
    jd, jm, j, jl, jh = rgb("#123b36"), rgb("#1c514c"), rgb("#2f7d6c"), rgb("#5cc29e"), rgb("#a6f0cc")

    # ---------- trailing back-cloth (adds motion on windup / strike) -------
    if pose == "cast_strike":
        back = Layer(f.w, f.h)
        tail = [(18 + bx, 32 + by), (10 + bx, 36 + by), (3 + bx, 44 + by), (0 + bx, 54 + by), (0 + bx, 63 + by),
                (4 + bx, 59 + by), (5 + bx, 66 + by), (10 + bx, 60 + by), (13 + bx, 67 + by), (18 + bx, 58 + by), (22 + bx, 48 + by)]
        back.poly(tail, red_m)
        back.line([tail[1], tail[2], tail[3]], red, 2)
        back.line([tail[2], tail[3]], red_hi, 1)
        back.line([tail[4], tail[6], tail[8]], red_d, 1)
        back.line([(6 + bx, 50 + by), (12 + bx, 56 + by)], red_d, 1)
        stamp(f, back)
    elif pose == "cast_windup":
        back = Layer(f.w, f.h)
        tail = [(18 + bx, 32 + by), (11 + bx, 38 + by), (5 + bx, 48 + by), (2 + bx, 58 + by), (2 + bx, 66 + by),
                (6 + bx, 61 + by), (8 + bx, 67 + by), (12 + bx, 60 + by), (16 + bx, 64 + by), (20 + bx, 52 + by)]
        back.poly(tail, red_m)
        back.line([tail[1], tail[2], tail[3]], red, 2)
        back.line([tail[3], tail[5]], red_d, 1)
        stamp(f, back)

    # ---------- main robe silhouette -------------------------------------
    robe = Layer(f.w, f.h)
    if pose == "idle_0":
        outline_pts = [(21, 26), (14, 35), (9, 47), (5, 58), (3, 66), (7, 69), (12, 67), (18, 70), (23, 67), (28, 70), (33, 67), (38, 70), (43, 67), (48, 70), (52, 66), (51, 58), (48, 47), (44, 36), (37, 26)]
    elif pose == "idle_1":
        outline_pts = [(21, 26), (14, 35), (8, 47), (4, 58), (2, 66), (6, 69), (12, 68), (17, 70), (23, 68), (28, 70), (33, 68), (38, 70), (43, 68), (48, 69), (52, 66), (51, 58), (48, 47), (44, 36), (37, 26)]
    elif pose == "cast_windup":
        outline_pts = [(21, 26), (14, 35), (8, 46), (4, 57), (2, 66), (6, 69), (12, 67), (18, 70), (23, 67), (28, 70), (33, 67), (38, 70), (43, 67), (48, 70), (52, 66), (51, 57), (48, 46), (44, 35), (37, 26)]
    else:  # cast_strike — hem sweeps left
        outline_pts = [(21, 26), (14, 35), (8, 46), (4, 57), (1, 66), (5, 69), (11, 67), (17, 70), (23, 67), (28, 70), (33, 67), (38, 70), (43, 67), (48, 70), (52, 66), (51, 58), (48, 47), (44, 36), (37, 26)]
    outline_pts = [(x + bx, y + by) for x, y in outline_pts]
    robe.poly(outline_pts, red_m)
    # lit left flank
    robe.poly([(21 + bx, 28 + by), (15 + bx, 36 + by), (10 + bx, 47 + by), (6 + bx, 58 + by), (5 + bx, 66 + by),
               (10 + bx, 66 + by), (13 + bx, 54 + by), (17 + bx, 42 + by), (23 + bx, 32 + by)], red)
    robe.poly([(19 + bx, 33 + by), (13 + bx, 45 + by), (9 + bx, 57 + by), (8 + bx, 64 + by),
               (11 + bx, 58 + by), (14 + bx, 47 + by), (20 + bx, 36 + by)], red_hi)
    # shadowed right flank
    robe.poly([(37 + bx, 29 + by), (44 + bx, 37 + by), (48 + bx, 48 + by), (51 + bx, 60 + by), (52 + bx, 66 + by),
               (48 + bx, 66 + by), (44 + bx, 53 + by), (41 + bx, 42 + by), (35 + bx, 33 + by)], red_d)
    robe.poly([(42 + bx, 42 + by), (47 + bx, 55 + by), (49 + bx, 64 + by), (46 + bx, 64 + by), (43 + bx, 54 + by)], rgb("#2c0d19"))
    # fold lines
    for fx, c in ((13, red_d), (19, red_d), (37, red_m), (43, red_m)):
        robe.line([(28 + (fx - 28) * 0.55 + bx, 40 + by), (28 + (fx - 28) * 0.8 + bx, 52 + by), (fx + bx, 66 + by)], c, 1)
    robe.line([(15 + bx, 44 + by), (11 + bx, 56 + by), (10 + bx, 65 + by)], hl, 1)
    # gold hem trim (follows scalloped bottom)
    hem = outline_pts[4:-4]
    robe.line(hem, GD, 3)
    robe.line(hem, GOLD, 1)
    for hx_, hy_ in outline_pts[5:13:2]:
        robe.px(hx_, hy_ - 1, GOLD_H)
    # small hanging jade tassels on the hem
    for tx_, ty_ in ((11, 61), (27, 64), (44, 61)):
        robe.line([(tx_ + bx, ty_ + by), (tx_ + bx, ty_ + by + 3)], GD, 1)
        robe.rect(tx_ + bx - 1, ty_ + by + 3, tx_ + bx + 1, ty_ + by + 5, jm)
        robe.px(tx_ + bx, ty_ + by + 4, jl)

    # ---------- centre stole (indigo, gold edge, jade runes) ---------------
    stole = [(24, 30), (32, 30), (35, 48), (36, 67), (33, 69), (28, 67), (23, 69), (20, 67), (21, 48)]
    stole = [(x + bx, y + by) for x, y in stole]
    robe.poly(stole, nm)
    robe.line([stole[0], stole[8], stole[7]], nl, 1)
    robe.line([stole[1], stole[2], stole[3]], nd, 1)
    robe.line([(stole[0][0] + 1.6, stole[0][1] + 1), (stole[8][0] + 1.6, stole[8][1] - 1), (stole[7][0] + 1.6, stole[7][1] - 1)], GD, 2)
    robe.line([(stole[1][0] - 1.6, stole[1][1] + 1), (stole[2][0] - 1.6, stole[2][1] - 1), (stole[3][0] - 1.6, stole[3][1] - 1)], GD, 2)
    robe.line([(stole[0][0] + 2.6, stole[0][1] + 1), (stole[8][0] + 2.6, stole[8][1] - 1)], GOLD, 1)
    # rune glyphs down the stole
    cx0 = 28 + bx
    for ry_, kind in ((38, "diamond"), (45, "ring"), (52, "diamond"), (59, "ring")):
        cy_ = ry_ + by
        if kind == "diamond":
            robe.poly([(cx0, cy_ - 3), (cx0 + 2.6, cy_), (cx0, cy_ + 3), (cx0 - 2.6, cy_)], j)
            robe.px(cx0, cy_, jh); robe.px(cx0, cy_ - 1, jl)
        else:
            robe.ring(cx0, cy_, 2.6, 2.6, 1, jl)
            robe.px(cx0, cy_, jh)
    stamp(f, robe)

    # ---------- mantle / shoulder cape (dark indigo with gold rim) ---------
    mantle = Layer(f.w, f.h)
    m_pts = [(14, 30), (17, 25), (23, 24), (28, 27), (33, 24), (39, 25), (42, 30), (44, 35), (40, 33), (36, 35), (31, 32), (28, 33), (25, 32), (20, 35), (16, 33), (12, 35)]
    m_pts = [(x + bx, y + by) for x, y in m_pts]
    mantle.poly(m_pts, nl)
    mantle.poly([(15, 31), (18, 26), (23, 25), (27, 28), (25, 31), (20, 34), (17, 33)], nm)
    mantle.line([m_pts[-1], m_pts[0], m_pts[1]], nl, 1)
    mantle.line([m_pts[3], m_pts[4], m_pts[5]], nl, 1)
    mantle.line([m_pts[-2], m_pts[-1], m_pts[0]], GD, 2)
    mantle.line([(15 + bx, 29 + by), (18 + bx, 26 + by), (23 + bx, 25 + by)], rgb("#4a6a8c"), 1)
    # gold rim along lower edge
    low = [m_pts[7], m_pts[8], m_pts[9], m_pts[10], m_pts[11], m_pts[12], m_pts[13], m_pts[14]]
    mantle.line(low, GD, 2)
    mantle.line([(p[0], p[1] - 1) for p in low], GOLD, 1)
    # brooch at the collar: gold ring + jade gem
    bx0, by0 = 28 + bx, 33 + by
    mantle.circle(bx0, by0, 3.4, GD)
    mantle.circle(bx0, by0, 2.6, GOLD)
    mantle.circle(bx0, by0, 1.7, jm)
    mantle.px(bx0 - 0.6, by0 - 0.6, jh); mantle.px(bx0 + 0.6, by0 + 0.4, jl)
    stamp(f, mantle)


def _elder_head(f: Layer, bx: int, by: int, pose: str):
    """Pointed hood, shadowed face, glowing eyes, long white beard."""
    nd, nm, nl = rgb("#101a2e"), rgb("#1b2c47"), rgb("#2f4a6b")
    vd, vm, v, vl, vh = rgb("#1e1533"), rgb("#38275a"), rgb("#5e458f"), rgb("#9a7bd0"), rgb("#dcc4ff")
    red_d, red_m, red, red_hi = rgb("#3d1220"), rgb("#681d2d"), rgb("#a12836"), rgb("#d9473a")
    sk_d, sk, sk_l = rgb("#b67a62"), rgb("#e2af89"), rgb("#f6d1b0")
    br_d, br_m, br_l, br_h = rgb("#7289a0"), rgb("#a9bccb"), rgb("#dfe8ea"), rgb("#ffffff")
    jd, jm, j, jl, jh = rgb("#123b36"), rgb("#1c514c"), rgb("#2f7d6c"), rgb("#5cc29e"), rgb("#a6f0cc")

    # ---------- beard (behind hood but in front of robe) -------------------
    beard = Layer(f.w, f.h)
    sway = 0.0 if pose in ("idle_0", "cast_windup") else (1.6 if pose == "idle_1" else -3.0)
    cx0 = 27 + bx
    ty0 = 24 + by

    def bs(x, y):
        k = max(0.0, (y - 24.0) / 28.0)
        return (cx0 + x + sway * k * 1.5, ty0 + (y - 24.0))

    bpts = [bs(-6.5, 24), bs(-7.2, 29), bs(-6.2, 35), bs(-3.8, 41), bs(-2.0, 46.5), bs(0.2, 52.5),
            bs(1.8, 48), bs(3.6, 51.5), bs(4.8, 44), bs(6.2, 37), bs(7.0, 30), bs(6.2, 24)]
    beard.poly(bpts, br_m)
    # lit left locks
    beard.poly([bs(-5.6, 25), bs(-6.2, 30), bs(-4.8, 37), bs(-2.8, 43.5), bs(-0.8, 49.5), bs(-0.6, 43), bs(-2.4, 36), bs(-3.2, 29)], br_l)
    beard.poly([bs(-4.8, 26), bs(-5.0, 31), bs(-3.2, 37.5), bs(-1.4, 43.5), bs(-0.8, 46.5), bs(-1.4, 39), bs(-3.0, 32)], br_h)
    # shadowed right locks
    beard.poly([bs(4.6, 26), bs(6.0, 30), bs(5.2, 36), bs(3.6, 42), bs(3.0, 47.5), bs(3.8, 42.5), bs(5.6, 36), bs(5.4, 30)], br_d)
    beard.poly([bs(-0.4, 36), bs(0.4, 42), bs(1.2, 48), bs(1.6, 44), bs(0.8, 38)], rgb("#8ea3b6"))
    # wavy strand separations
    beard.line([bs(-2.8, 25), bs(-3.4, 31), bs(-2.6, 38), bs(-1.6, 44), bs(-1.4, 48)], br_d, 1)
    beard.line([bs(2.2, 25), bs(2.8, 31), bs(2.0, 38), bs(1.2, 44), bs(1.2, 48.5)], br_d, 1)
    beard.line([bs(0.0, 27), bs(0.4, 33), bs(0.8, 40), bs(1.0, 45.5)], br_h, 1)
    beard.line([bs(-5.0, 27), bs(-4.6, 33), bs(-3.2, 40), bs(-1.6, 46)], br_d, 1)
    beard.line([bs(5.2, 27), bs(4.6, 33), bs(3.6, 40), bs(2.4, 46)], br_d, 1)
    # feathery tips
    beard.poly([bs(-1.8, 45), bs(-0.4, 54.0), bs(-0.2, 47)], br_l)
    beard.poly([bs(2.6, 44), bs(3.8, 50.5), bs(3.2, 44)], br_m)
    beard.poly([bs(-4.8, 38), bs(-5.8, 45), bs(-4.0, 40)], br_m)
    stamp(f, beard)

    # ---------- hood ---------------------------------------------------------
    hood = Layer(f.w, f.h)
    tipx = 19 + bx + (0 if pose != "cast_strike" else 2)
    tipy = 3 + by
    # outer hood silhouette (tall crooked peak leaning left)
    outer = [(tipx, tipy), (24 + bx, 6 + by), (29 + bx, 8 + by), (34 + bx, 12 + by), (38 + bx, 18 + by), (39 + bx, 24 + by),
             (37 + bx, 30 + by), (32 + bx, 32 + by), (28 + bx, 30 + by), (22 + bx, 32 + by), (16 + bx, 29 + by),
             (15 + bx, 23 + by), (17 + bx, 16 + by), (19 + bx, 11 + by), (17 + bx + 1, 6 + by)]
    hood.poly(outer, vm)
    # lit left plane
    hood.poly([(tipx, tipy), (24 + bx, 6 + by), (28 + bx, 9 + by), (24 + bx, 13 + by), (21 + bx, 19 + by), (18 + bx, 25 + by),
               (16 + bx, 23 + by), (18 + bx, 16 + by), (20 + bx, 11 + by), (18 + bx + 1, 6 + by)], v)
    hood.poly([(tipx, tipy), (23 + bx, 7 + by), (20 + bx, 12 + by), (18 + bx + 1, 15 + by), (18 + bx, 13 + by), (19 + bx + 1, 8 + by)], vl)
    hood.line([(tipx, tipy), (18 + bx + 1, 6 + by)], vh, 1)
    # shadowed right plane
    hood.poly([(30 + bx, 9 + by), (35 + bx, 13 + by), (38 + bx, 18 + by), (39 + bx, 24 + by), (37 + bx, 29 + by), (32 + bx, 31 + by),
               (30 + bx, 25 + by), (31 + bx, 17 + by)], vd)
    # fold lines
    hood.line([(25 + bx, 7 + by), (22 + bx, 14 + by), (19 + bx, 22 + by)], vd, 1)
    hood.line([(28 + bx, 10 + by), (27 + bx, 16 + by)], vd, 1)
    hood.line([(33 + bx, 14 + by), (35 + bx, 21 + by), (34 + bx, 28 + by)], vd, 1)
    hood.line([(20 + bx, 12 + by), (18 + bx, 19 + by), (17 + bx, 25 + by)], vl, 1)
    # crimson lining + gold rim framing the face opening
    face_cx, face_cy = 27 + bx, 19.5 + by
    hood.ring(face_cx, face_cy + 0.2, 9.6, 8.4, 2, GD)
    hood.arc(face_cx, face_cy + 0.2, 9.6, 8.4, 185, 355, GOLD, 1)
    hood.ell(face_cx, face_cy, 8.4, 7.4, red_m)
    hood.ell(face_cx, face_cy, 7.8, 6.8, red)
    hood.ell(face_cx, face_cy, 6.0, 5.7, rgb("#0c1320"))
    stamp(f, hood)

    # ---------- face (inside the hood) --------------------------------------
    face = Layer(f.w, f.h)
    # gaunt cheekbones + nose bridge (mostly in shadow under the hood)
    face.poly([(face_cx - 5.4, face_cy + 0.2), (face_cx - 2.8, face_cy - 0.2), (face_cx - 1.4, face_cy + 2.2), (face_cx - 3.0, face_cy + 4.0),
               (face_cx - 5.0, face_cy + 3.2)], sk_d)
    face.poly([(face_cx + 5.4, face_cy + 0.2), (face_cx + 2.8, face_cy - 0.2), (face_cx + 1.4, face_cy + 2.2), (face_cx + 3.0, face_cy + 4.0),
               (face_cx + 5.0, face_cy + 3.2)], mix(sk_d, rgb("#0c1320"), 0.5))
    face.poly([(face_cx - 1.0, face_cy - 1.2), (face_cx + 1.8, face_cy - 1.2), (face_cx + 2.4, face_cy + 2.4), (face_cx + 0.6, face_cy + 3.0),
               (face_cx - 1.4, face_cy + 2.0)], sk_d)
    face.line([(face_cx + 1.2, face_cy - 0.8), (face_cx + 1.8, face_cy + 2.0)], sk, 1)
    face.px(face_cx, face_cy + 2.4, sk)
    face.px(face_cx - 1, face_cy + 3.0, rgb("#7d543b"))
    # sunken eye sockets
    ey = face_cy - 0.1
    face.ell(face_cx - 3.6, ey, 2.9, 2.5, rgb("#070b13"))
    face.ell(face_cx + 3.6, ey, 2.9, 2.5, rgb("#070b13"))
    # thin white eyebrows sweeping up and out
    for s in (-1, 1):
        capsule(face, (face_cx + s * 1.4, ey - 2.4), (face_cx + s * 6.8, ey - 4.2), 1.0, 0.45, br_l)
        face.line([(face_cx + s * 2.0, ey - 3.2), (face_cx + s * 6.2, ey - 4.5)], br_h, 1)
    # long drooping moustache (twirled tips escape the hood opening)
    for s in (-1, 1):
        ox, oy = face_cx + bx * 0 + s * 0.0, by
        for a, b, r0, r1 in (((face_cx + s * 0.6, 24.0 + by), (face_cx + s * 5.0, 26.4 + by), 1.35, 0.95),
                             ((face_cx + s * 5.0, 26.4 + by), (face_cx + s * 8.6, 25.8 + by), 0.95, 0.5)):
            capsule(face, a, b, r0, r1, br_m)
        for a, b, r0, r1 in (((face_cx + s * 2.2, 25.4 + by), (face_cx + s * 6.0, 28.8 + by), 1.25, 0.85),
                             ((face_cx + s * 6.0, 28.8 + by), (face_cx + s * 9.6, 28.6 + by), 0.85, 0.45)):
            capsule(face, a, b, r0, r1, br_l)
        face.line([(face_cx + s * 1.6, 23.6 + by), (face_cx + s * 5.0, 25.6 + by)], br_h, 1)
        face.line([(face_cx + s * 3.2, 26.0 + by), (face_cx + s * 6.2, 28.2 + by)], br_h, 1)
        face.px(face_cx + s * 8.8, 25.4 + by, br_h)
    stamp(f, face)

    # glowing jade eyes (no ink, so they read as light)
    eyes = Layer(f.w, f.h)
    soft_glow(eyes, face_cx, ey, 8.0, jl, 0.30, 4, power=1.8)
    for s in (-1, 1):
        ex0 = face_cx + s * 3.6
        eyes.rect(ex0 - 1.9, ey - 1.0, ex0 + 1.9, ey + 1.0, jd)
        eyes.rect(ex0 - 1.5, ey - 0.8, ex0 + 1.5, ey + 0.4, j)
        eyes.rect(ex0 - 1.1, ey - 0.6, ex0 + 1.1, ey, jl)
        eyes.rect(ex0 - 0.6, ey - 0.4, ex0 + 0.6, ey - 0.2, jh)
        eyes.px(ex0 - 0.4, ey - 0.8, WHITE)
        if pose == "cast_windup":
            eyes.line([(ex0 - 1.4, ey + 1.4), (ex0 + 1.4, ey + 1.4)], jl, 1)
            eyes.px(ex0, ey - 2, jl)
        if pose == "cast_strike":
            eyes.line([(ex0 - 2.4, ey - 2), (ex0 + 2.4, ey - 2)], jl, 1)
    add_layer(f, eyes)


def _elder_sleeve_l(f: Layer, bx: int, by: int, pose: str):
    """Left sleeve: hangs low in idle, palm raised in windup, thrust out in strike."""
    red_d, red_m, red, red_hi, red_hh = rgb("#3d1220"), rgb("#681d2d"), rgb("#a12836"), rgb("#d9473a"), rgb("#ff9a6e")
    jd, jm, j, jl, jh = rgb("#123b36"), rgb("#1c514c"), rgb("#2f7d6c"), rgb("#5cc29e"), rgb("#a6f0cc")
    sk_d, sk, sk_l = rgb("#b67a62"), rgb("#e2af89"), rgb("#f6d1b0")

    s = Layer(f.w, f.h)
    if pose in ("idle_0", "idle_1"):
        d = 0 if pose == "idle_0" else 1
        # drooping wide sleeve on the left flank
        sl = [(19, 31), (13, 34), (8, 42), (6, 51), (7, 57), (11, 58), (15, 54), (18, 46), (21, 39), (22, 34)]
        sl = [(x + bx, y + by + d) for x, y in sl]
        s.poly(sl, red_m)
        s.poly([(sl[1][0], sl[1][1]), (sl[2][0], sl[2][1]), (sl[3][0], sl[3][1]), (sl[5][0], sl[5][1]), (sl[6][0], sl[6][1]), (sl[7][0], sl[7][1])], red)
        s.line([sl[1], sl[2], sl[3]], red_hi, 1)
        s.line([(sl[0][0] + 1, sl[0][1] + 3), (sl[7][0] + 1, sl[7][1] - 3)], red_d, 1)
        s.line([(sl[3][0] + 1, sl[3][1] - 2), (sl[4][0] + 2, sl[4][1] - 1)], red_d, 1)
        # gold cuff rim + bony fingertips peeking out of the sleeve
        s.line([(sl[5][0] - 1, sl[5][1] - 1), (sl[4][0] - 1, sl[4][1] - 2)], GOLD, 1)
        s.line([(7 + bx, 58 + by + d), (9 + bx, 61 + by + d)], sk_d, 2)
        s.line([(10 + bx, 58 + by + d), (11 + bx, 61 + by + d)], sk_d, 2)
        s.px(8 + bx, 62 + by + d, sk); s.px(11 + bx, 62 + by + d, sk)
        stamp(f, s)
        return
    if pose == "cast_windup":
        # arm lifted, palm up, fingers spread, conjuring jade flame above the hand
        sl = [(19, 31), (13, 33), (9, 38), (8, 44), (12, 47), (17, 44), (20, 40), (22, 35)]
        sl = [(x + bx, y + by) for x, y in sl]
        s.poly(sl, red_m)
        s.poly([(sl[1][0], sl[1][1]), (sl[2][0], sl[2][1]), (sl[3][0], sl[3][1]), (sl[4][0], sl[4][1]), (sl[5][0], sl[5][1])], red)
        s.line([sl[1], sl[2], sl[3]], red_hi, 1)
        s.line([(sl[2][0] + 2, sl[2][1] + 2), (sl[3][0] + 2, sl[3][1])], red_d, 1)
        # forearm + raised hand (pale, clawed fingers)
        s.poly([(12, 44), (16, 42), (15, 34), (12, 31), (9, 34), (10, 39)], sk_d)
        s.poly([(12, 42), (14, 40), (13, 34), (11, 34)], sk)
        for i, (fx, fy) in enumerate(((8, 24), (10, 22), (12, 22), (14, 24))):
            capsule(s, (13, 30), (fx, fy), 1.5, 0.8, sk_d)
            s.line([(12.4, 29), (fx - 0.3, fy + 0.8)], sk, 1)
        s.poly([(13, 32), (15, 35), (17, 32), (15, 30)], sk)
        s.line([(13, 34), (12, 32)], sk_d, 1)
        s.line([(15, 34), (15, 31)], sk_d, 1)
        s.line([(16, 34), (18, 32)], sk_d, 1)
        s.px(10, 26, sk_l); s.px(12, 25, sk_l); s.px(14, 26, sk_l)
        sl2 = [(x + bx, y + by) for x, y in sl]
        # gold cuff trim
        s.line([(sl2[5][0], sl2[5][1]), (sl2[4][0] - 1, sl2[4][1] - 1)], GOLD, 1)
        stamp(f, s)
        return
    # cast_strike — left arm thrown forward, open palm blasting jade energy
    sl = [(19, 31), (14, 33), (13, 38), (17, 42), (24, 42), (30, 38), (33, 34), (26, 33)]
    sl = [(x + bx, y + by) for x, y in sl]
    s.poly(sl, red_m)
    s.poly([(sl[1][0], sl[1][1]), (sl[2][0], sl[2][1]), (sl[3][0], sl[3][1]), (sl[4][0], sl[4][1])], red)
    s.line([sl[1], sl[2]], red_hi, 1)
    s.line([(sl[0][0] + 2, sl[0][1] + 3), (sl[4][0] - 2, sl[4][1])], red_d, 1)
    # hand: palm facing right, fingers spread
    s.poly([(30, 33), (35, 32), (38, 34), (36, 38), (31, 38)], sk_d)
    s.poly([(31, 34), (34, 33), (36, 35), (34, 37)], sk)
    for (ex, ey_) in ((39, 29), (41, 31), (42, 34), (41, 37), (39, 39)):
        capsule(s, (36, 34), (ex, ey_), 1.4, 0.7, sk_d)
        s.px(ex - 0.5, ey_ - 0.4, sk_l)
    s.line([(34, 38), (35, 41)], sk_d, 2)
    s.line([(sl[4][0], sl[4][1] - 1), (sl[4][0], sl[4][1] + 1)], GOLD, 2)
    stamp(f, s)


def _elder_fx(f: Layer, pose: str):
    jd, jm, j, jl, jh = rgb("#123b36"), rgb("#1c514c"), rgb("#2f7d6c"), rgb("#5cc29e"), rgb("#a6f0cc")
    top = Layer(f.w, f.h)
    if pose == "cast_windup":
        soft_glow(top, 27, 12, 17, jl, 0.35, 5, power=1.6)
        # conjured ghost flame above the raised left palm
        flame_orb(top, 13, 21, 3.0, flame_h=1.35, lean=-0.5, glow=0.45, glow_r=12)
        # ground rune circle
        ell = Layer(f.w, f.h)
        ell.ring(28, 66, 25, 5, 1, j)
        ell.ring(28, 66, 20, 3.6, 1, jl)
        for ang in range(0, 360, 30):
            a = math.radians(ang)
            px_, py_ = 28 + math.cos(a) * 25, 66 + math.sin(a) * 5
            ell.px(px_, py_, jh)
        for ang in range(15, 360, 45):
            a = math.radians(15 + ang)
            px_, py_ = 28 + math.cos(a) * 20, 66 + math.sin(a) * 3.6
            ell.px(px_, py_, jh)
        add_layer(f, ell)
        # rising wisps
        for wx, wy, ln in ((8, 40, 8), (46, 36, 7), (20, 36, 6), (40, 22, 6)):
            pts = [(wx, wy), (wx - 1, wy - ln * 0.4), (wx + 1, wy - ln * 0.7), (wx, wy - ln)]
            top.line(pts, j, 1)
            top.px(wx, wy - ln, jh)
        for sx_, sy_, r in ((6, 20, 2), (20, 10, 1), (12, 8, 1), (50, 24, 1), (3, 44, 1), (51, 52, 2), (19, 64, 1)):
            sparkle(top, sx_, sy_, r, jl, jh)
        add_layer(f, top)
        return
    if pose == "cast_strike":
        soft_glow(top, 36, 38, 24, jl, 0.30, 5, power=1.6)
        # ghost-fire crescent wave blasting to the right (drawn behind the staff/arm)
        arcs_crescent(top, 10, 38, 35.0, -62, 62, 12.5, jm, None, None, n=44, power=0.58)
        arcs_crescent(top, 10, 38, 34.4, -58, 58, 10.0, j, None, None, n=44, power=0.62)
        arcs_crescent(top, 10, 38, 33.6, -54, 54, 6.4, jl, jh, WHITE, n=44, power=0.64)
        arcs_crescent(top, 10, 38, 31.6, -42, 42, 2.2, jh, WHITE, None, n=36, power=0.7)
        # flame tongues licking off the wave crest
        flame_orb(top, 36, 8, 2.8, flame_h=1.25, lean=0.9, glow=0.3, glow_r=12)
        flame_orb(top, 36, 66, 2.6, flame_h=1.1, lean=0.7, glow=0.25, glow_r=11)
        flame_orb(top, 53, 58, 2.2, flame_h=1.0, lean=0.3, glow=0.2, glow_r=9)
        # speed streaks behind the wave
        for sy_, ln in ((26, 7), (38, 9), (50, 7)):
            top.line([(4, sy_), (4 + ln, sy_)], jl, 1)
        # scattered ghost embers
        for sx_, sy_, r in ((30, 4, 1), (55, 8, 2), (54, 68, 1), (8, 14, 1), (50, 22, 1), (22, 6, 1)):
            sparkle(top, sx_, sy_, r, jh, WHITE)
        add_layer(f, top)
        return
    # idle: a few drifting embers above the staff orb
    soft_glow(top, 45, 9, 12, jl, 0.26, 4, power=1.8)
    for sx_, sy_, r in ((50, 5, 1), (39, 4, 1), (52, 14, 1)):
        sparkle(top, sx_, sy_, r, jh, jh)
    add_layer(f, top)


def _elder_fx_front(f: Layer, pose: str):
    """Highlights drawn over the staff/arm for the strike pose."""
    jd, jm, j, jl, jh = rgb("#123b36"), rgb("#1c514c"), rgb("#2f7d6c"), rgb("#5cc29e"), rgb("#a6f0cc")
    if pose != "cast_strike":
        return
    top = Layer(f.w, f.h)
    soft_glow(top, 40, 38, 16, jl, 0.2, 4, power=1.8)
    arcs_crescent(top, 10, 38, 34.6, -40, 40, 1.8, jh, WHITE, None, n=32, power=0.75)
    # curling flame wisps trailing off the top and bottom of the wave
    top.line([(41, 6), (45, 3), (49, 3), (51, 5)], jl, 1)
    top.px(51, 6, jh)
    top.line([(40, 69), (43, 70), (47, 68), (50, 66)], jl, 1)
    top.px(50, 65, jh)
    add_layer(f, top)


def draw_elder(pose: str) -> Image.Image:
    f = Layer(56, 72)
    red_d, red_m, red, red_hi = rgb("#3d1220"), rgb("#681d2d"), rgb("#a12836"), rgb("#d9473a")
    if pose in ("idle_0", "idle_1"):
        bx, by = 0, (0 if pose == "idle_0" else 1)
    elif pose == "cast_windup":
        bx, by = 0, 0
    else:
        bx, by = 2, 1

    _elder_robe(f, bx, by, pose)
    _elder_head(f, bx, by, pose)
    if pose == "cast_strike":
        _elder_fx(f, pose)  # wave sits behind the weapon and the casting arm

    # ---------- staff + right arm (right arm in front of robe) -------------
    if pose in ("idle_0", "idle_1"):
        d = 0 if pose == "idle_0" else 1
        # right sleeve reaching to the staff
        arm = Layer(f.w, f.h)
        sl = [(36, 30), (42, 32), (47, 36), (49, 41), (47, 46), (42, 46), (39, 41), (36, 36)]
        arm.poly(sl, red_m)
        arm.poly([(37, 31), (42, 33), (47, 37), (48, 41), (44, 38), (40, 35)], red)
        arm.line([(37, 31), (42, 33), (47, 37)], red_hi, 1)
        arm.line([(40, 40), (44, 45)], red_d, 1)
        arm.ring(45.5, 43, 3.4, 3.0, 1, GD)
        arm.line([(43, 39), (47, 38)], GOLD, 1)
        stamp(f, arm)
        elder_staff(f, (47 + bx, 68 + by + d), (44.5 + bx, 10.5 + by + d), orb_r=4.0, flame_h=1.0 + (0.12 if pose == "idle_1" else 0.0), lean=0.1 if pose == "idle_0" else -0.25)
        hand = Layer(f.w, f.h)
        hand.ell(46 + bx, 42.5 + by + d, 3.0, 2.7, rgb("#b67a62"))
        hand.ell(45.4 + bx, 42 + by + d, 1.8, 1.6, rgb("#e2af89"))
        hand.px(44 + bx, 41 + by + d, rgb("#f6d1b0"))
        hand.line([(44 + bx, 43 + by + d), (48 + bx, 43 + by + d)], rgb("#7d543b"), 1)
        stamp(f, hand)
    elif pose == "cast_windup":
        # staff raised upright in front, both hands feeding it
        elder_staff(f, (34 + bx, 66 + by), (29.5 + bx, 11.5 + by), orb_r=5.2, flame_h=1.45, lean=-0.15, glow=0.72)
        arm = Layer(f.w, f.h)
        sl = [(36, 30), (42, 31), (46, 34), (44, 38), (40, 39), (36, 36)]
        arm.poly(sl, red_m)
        arm.line([(36, 30), (42, 31), (46, 34)], red_hi, 1)
        arm.line([(38, 34), (42, 38)], red_d, 1)
        stamp(f, arm)
        for hx_, hy_ in ((32.5, 35.5), (33.5, 41.5)):
            hand = Layer(f.w, f.h)
            hand.ell(hx_ + bx, hy_ + by, 2.8, 2.6, rgb("#b67a62"))
            hand.ell(hx_ - 0.5 + bx, hy_ - 0.5 + by, 1.6, 1.5, rgb("#e2af89"))
            hand.line([(hx_ - 1.8 + bx, hy_ + 0.6 + by), (hx_ + 1.8 + bx, hy_ + 0.6 + by)], rgb("#7d543b"), 1)
            stamp(f, hand)
    else:  # cast_strike — staff swung forward-right
        arm = Layer(f.w, f.h)
        sl = [(36, 31), (42, 33), (47, 37), (49, 41), (47, 45), (43, 43), (39, 39), (36, 35)]
        arm.poly(sl, red_m)
        arm.line([(36, 31), (42, 33), (47, 37)], red_hi, 1)
        arm.line([(40, 36), (45, 42)], red_d, 1)
        stamp(f, arm)
        elder_staff(f, (32 + bx, 62 + by), (50.5 + bx, 25.5 + by), orb_r=4.8, flame_h=1.35, lean=0.75, glow=0.72)
        for hx_, hy_ in ((41.5, 42.5), (38.0, 46.5)):
            hand = Layer(f.w, f.h)
            hand.ell(hx_ + bx, hy_ + by, 2.8, 2.6, rgb("#b67a62"))
            hand.ell(hx_ - 0.5 + bx, hy_ - 0.5 + by, 1.6, 1.5, rgb("#e2af89"))
            hand.line([(hx_ - 1.8 + bx, hy_ + 0.6 + by), (hx_ + 1.8 + bx, hy_ + 0.6 + by)], rgb("#7d543b"), 1)
            stamp(f, hand)

    _elder_sleeve_l(f, bx, by, pose)
    if pose == "cast_windup":
        _elder_fx(f, pose)
    elif pose == "cast_strike":
        _elder_fx_front(f, pose)
    else:
        _elder_fx(f, pose)
    return f.im


# ===========================================================================
# Boss 3 — 血衣宗主 boss_lord: obsidian-armored sovereign, blood-red cloak,
#           jagged crown, burning crimson eyes, great glaive (guandao)
# ===========================================================================
LORD = dict(
    id_=rgb("#12141f"), im_=rgb("#1f2434"), i=rgb("#333b52"), il=rgb("#515e7e"), ih=rgb("#8595b8"), ihh=rgb("#c9d4ea"),
    cd=rgb("#2e0812"), cm=rgb("#561020"), c=rgb("#8e1a2a"), cl=rgb("#c82c38"), ch=rgb("#f25349"), chh=rgb("#ff8a66"),
    hair_d=rgb("#3f4760"), hair_m=rgb("#68738f"), hair_l=rgb("#9ba6c2"), hair_h=rgb("#d5dbec"),
    skin_d=rgb("#a3878a"), skin_m=rgb("#d3b9ae"), skin_l=rgb("#f0dccd"), skin_h=rgb("#fff4e8"),
)
LORD_LIMB = (LORD["im_"], LORD["i"], LORD["il"], LORD["ih"])
LORD_LIMB_DK = (rgb("#141826"), LORD["im_"], LORD["i"], LORD["il"])


def _plated(layer: Layer, p0, p1, r0, r1, pal, ink=INK, hi=True):
    """Segmented armor limb: capsule with top-left highlight and lower-right shadow, ink-outlined."""
    c_d, c_m, c_l, c_h = pal
    tmp = Layer(layer.w, layer.h)
    capsule(tmp, p0, p1, r0, r1, c_m)
    dx, dy = p1[0] - p0[0], p1[1] - p0[1]
    L = math.hypot(dx, dy) or 1.0
    ux, uy = dx / L, dy / L
    nx, ny = uy, -ux
    if nx * (-0.6) + ny * (-0.8) < 0:
        nx, ny = -nx, -ny
    # shadow edge (lower-right)
    capsule(tmp, (p0[0] - nx * (r0 - 0.8), p0[1] - ny * (r0 - 0.8)), (p1[0] - nx * (r1 - 0.8), p1[1] - ny * (r1 - 0.8)), 0.9, 0.9, c_d)
    if hi:
        capsule(tmp, (p0[0] + nx * (r0 - 0.9), p0[1] + ny * (r0 - 0.9)), (p1[0] + nx * (r1 - 0.9), p1[1] + ny * (r1 - 0.9)), 0.9, 0.9, c_l)
        capsule(tmp, (p0[0] + nx * (r0 - 1.3) + ux * 0.6, p0[1] + ny * (r0 - 1.3) + uy * 0.6), (p1[0] + nx * (r1 - 1.3) + ux * 0.6, p1[1] + ny * (r1 - 1.3) + uy * 0.6), 0.6, 0.6, c_h)
    stamp(layer, tmp, ink)


def _gauntlet(layer: Layer, cx, cy, r=4.5, pal=None, studs_dir=1, two_hand=False):
    C = LORD
    pal = pal or LORD_LIMB
    tmp = Layer(layer.w, layer.h)
    tmp.circle(cx, cy, r, pal[1])
    tmp.circle(cx - r * 0.22, cy - r * 0.26, r * 0.68, pal[2])
    tmp.ell(cx - r * 0.3, cy - r * 0.38, r * 0.36, r * 0.3, pal[3])
    tmp.line([(cx - r * 0.75, cy + r * 0.4), (cx + r * 0.75, cy + r * 0.4)], pal[0], 1)
    for a in (-0.5, 0.0, 0.5):
        tmp.px(cx + studs_dir * r * 0.85, cy + a * r, GOLD)
        tmp.px(cx + studs_dir * r * 0.25, cy + a * r - 0.3, GOLD_H)
    # crimson knuckle stripe
    tmp.line([(cx - r * 0.55, cy - r * 0.62), (cx + r * 0.55, cy - r * 0.62)], C["cl"], 1)
    stamp(layer, tmp)


def lord_glaive(dst: Layer, socket, up, shaft_len=40.0, scale=1.0, glow=0.0, glow_col=None, blade=True, phase=0.0):
    """Great glaive: broad dao blade rising along `up` from `socket`, shaft running back `shaft_len` px."""
    C = LORD
    sx, sy = socket
    ux, uy = up
    hl = math.hypot(ux, uy) or 1.0
    ux, uy = ux / hl, uy / hl
    rx, ry = -uy, ux

    def P(v, u):
        return (sx + (v * rx + u * ux) * scale, sy + (v * ry + u * uy) * scale)

    if glow > 0:
        soft_glow(dst, *P(2.0, 11.0), 11.0 * scale, (glow_col or C["cl"]), glow, 4, power=1.9)

    # ---------- shaft ----------
    S = Layer(dst.w, dst.h)
    butt = P(0.0, -shaft_len)
    capsule(S, butt, P(0.0, -2.6), 2.7 * scale, 2.5 * scale, C["im_"])
    capsule(S, butt, P(0.0, -2.8), 2.2 * scale, 2.2 * scale, C["i"])
    S.line([P(-0.85, -shaft_len + 4), P(-0.85, -5)], C["il"], 1)
    S.line([P(-0.7, -shaft_len + 9), P(-0.7, -15)], C["ih"], 1)
    S.line([P(1.15, -shaft_len + 4), P(1.15, -5)], C["im_"], 1)
    # crimson leather grip wraps
    for u in range(-15, -7, 2):
        S.line([P(-1.9, u), P(1.9, u + 0.7)], C["cd"], 1)
    # gold butt-cap + rings
    capsule(S, P(0, -shaft_len + 0.4), P(0, -shaft_len + 3.4), 2.9 * scale, 2.8 * scale, GD)
    S.line([P(-1.6, -shaft_len + 1.4), P(-1.2, -shaft_len + 3.0)], GOLD, 1)
    S.line([P(-2.5, -shaft_len + 3.9), P(2.5, -shaft_len + 3.9)], GOLD, 1)
    S.px(*P(-0.4, -shaft_len + 2.4), GOLD_H)
    for um in (-26.0, -20.5):
        S.line([P(-2.2, um), P(2.2, um)], GD, 1)
        S.px(*P(-0.8, um - 0.2), GOLD_H)
    # dragon-mouth mount under the blade (gold collar)
    capsule(S, P(0, -6.2), P(0, -1.6), 3.4 * scale, 3.8 * scale, GD)
    capsule(S, P(-0.4, -5.6), P(-0.4, -2.0), 2.7 * scale, 3.0 * scale, GOLD)
    S.line([P(-1.0, -5.2), P(-1.0, -2.4)], GOLD_H, 1)
    S.line([P(-2.4, -6.8), P(2.4, -6.8)], GOLD, 1)
    S.line([P(-2.8, -0.6), P(2.8, -0.6)], GOLD, 1)
    S.px(*P(-0.6, -4.0), GOLD_H)
    stamp(dst, S)
    if not blade:
        return
    # ---------- blade (slim guandao profile, 23px long, upswept hook tip) ----------
    B = Layer(dst.w, dst.h)
    edge = [(2.4, 1.0), (5.0, 3.6), (6.8, 7.4), (7.4, 11.4), (6.8, 15.6), (5.2, 18.8), (3.0, 21.4), (0.4, 23.2)]
    spine = [(-1.8, 21.4), (-3.2, 18.2), (-4.2, 14.0), (-4.4, 9.6), (-3.6, 4.6), (-2.4, 0.4)]
    body = edge + spine + [(2.4, 0.2)]
    B.poly([P(v, u) for v, u in body], C["il"])
    # shaded flat of the blade toward the spine
    B.poly([P(v, u) for v, u in ((-2.4, 0.6), (-3.4, 4.8), (-4.1, 9.6), (-3.9, 14.0), (-3.0, 18.0), (-1.7, 21.0), (0.3, 22.9),
                                 (0.9, 21.6), (-0.9, 19.2), (-1.8, 16.2), (-2.1, 12.4), (-1.8, 8.4), (-1.1, 4.4), (-0.4, 1.0))], C["i"])
    # bright bevel along the cutting edge
    B.poly([P(v, u) for v, u in ((2.4, 1.0), (5.0, 3.6), (6.8, 7.4), (7.4, 11.4), (6.8, 15.6), (5.2, 18.8), (3.0, 21.4), (0.4, 23.2), (0.0, 22.4),
                                 (2.2, 20.6), (4.2, 18.0), (5.6, 15.0), (6.1, 11.4), (5.6, 7.8), (4.0, 4.4), (1.6, 2.0))], C["ih"])
    # gleaming cutting edge + white glint
    for a, b in zip(edge[:-1], edge[1:]):
        B.line([P(*a), P(*b)], C["ihh"], 2)
    for a, b in zip(edge[1:-1], edge[2:]):
        B.line([P(a[0] - 1.6, a[1] + 0.2), P(b[0] - 1.6, b[1] - 0.2)], WHITE, 1)
    # spine highlight
    B.line([P(v, u) for v, u in ((-1.6, 2.0), (-2.7, 5.4), (-3.3, 9.8), (-3.2, 14.0), (-2.3, 17.8), (-1.0, 20.6), (0.4, 22.2))], C["ih"], 1)
    # glowing crimson blood groove (fuller)
    B.line([P(v, u) for v, u in ((0.4, 2.8), (0.6, 6.6), (0.8, 10.4), (0.9, 14.2), (0.8, 17.6), (0.5, 20.2))], C["cd"], 2.4)
    B.line([P(v, u) for v, u in ((0.4, 3.2), (0.6, 6.6), (0.8, 10.4), (0.9, 13.8), (0.8, 16.8))], C["c"], 1.2)
    if phase <= 0.99:
        B.line([P(v, u) for v, u in ((0.5, 5.0), (0.65, 8.0), (0.8, 11.0))], C["cl"], 1)
    else:
        B.line([P(v, u) for v, u in ((0.45, 4.4), (0.62, 8.0), (0.82, 11.6), (0.9, 15.0))], C["ch"], 1)
    # gold habaki (blade collar) + ruby
    B.poly([P(v, u) for v, u in ((-3.8, 2.9), (3.4, 2.9), (3.8, 0.0), (-4.2, 0.0))], GD)
    B.line([P(-3.2, 2.3), P(3.0, 2.3)], GOLD, 1)
    B.line([P(-3.4, 0.8), P(3.5, 0.8)], GOLD_H, 1)
    B.circle(*P(0.2, 1.5), 1.25, RD)
    B.px(*P(0.0, 1.3), RL)
    stamp(dst, B, INK, diag=False)


def _lord_halo(f: Layer, bx: int, by: int, pose: str):
    """Blood-eclipse halo behind the sovereign's head."""
    C = LORD
    top = Layer(f.w, f.h)
    cx, cy = 28 + bx, 15 + by
    soft_glow(top, cx, cy, 24, C["cl"], 0.30, 5, power=1.9)
    # thin torn ring: bright on the upper-left arc, dim below
    top.arc(cx, cy, 15.2, 15.2, 0, 360, C["c"], 1)
    top.arc(cx, cy, 15.6, 15.6, 186, 300, C["cl"], 1)
    top.arc(cx, cy, 16.0, 16.0, 196, 276, C["ch"], 1)
    top.arc(cx, cy, 15.2, 15.2, 10, 60, C["cm"], 1)
    top.arc(cx, cy, 15.6, 15.6, 300, 350, C["cm"], 1)
    # tiny eclipse beads riding the ring
    for ang in (205, 240, 318, 40):
        a = math.radians(ang)
        r = 15.4
        top.rect(cx + math.cos(a) * r - 0.8, cy + math.sin(a) * r - 0.8, cx + math.cos(a) * r + 0.8, cy + math.sin(a) * r + 0.8, C["ch"])
    add_layer(f, top)


def _lord_hair(f: Layer, bx: int, by: int, pose: str):
    """Long ash-silver hair spilling from under the crown (drawn behind body)."""
    C = LORD
    L = Layer(f.w, f.h)
    sway = {"idle_0": 0.0, "idle_1": 0.4, "cast_windup": -0.6, "cast_strike": -2.0}[pose]

    def q(x, y):
        return (x + bx + sway * max(0.0, (y - 20) / 16.0), y + by)

    # left mass: dark base, mid-tone lock, thin highlight strands only
    left = [(21, 15.5), (17, 16.4), (13, 20.5), (10, 26), (8.4, 32), (8.0, 38), (10.2, 34.6), (12.2, 39.5), (14.4, 33.6), (16.8, 37), (18.6, 29.4), (21, 22)]
    L.poly([q(*p) for p in left], C["hair_d"])
    L.poly([q(*p) for p in ((20.4, 16.2), (17.2, 17.0), (13.8, 20.8), (11.4, 25.6), (10.2, 30.4), (11.6, 28.6), (13.8, 23.6), (16.8, 19.8), (20.2, 18.2))], C["hair_m"])
    L.line([q(19.4, 17.4), q(15.4, 21.2), q(12.6, 26.6), q(11.2, 31.6)], C["hair_l"], 1)
    L.line([q(19.0, 19.0), q(15.6, 23.0), q(13.4, 28.6), q(12.6, 34.6)], C["hair_l"], 1)
    L.line([q(17.4, 21.6), q(14.6, 27.0), q(13.2, 33.4)], C["hair_d"], 1)
    L.line([q(16.4, 26.2), q(15.6, 32.4)], C["hair_d"], 1)
    L.line([q(19.6, 16.8), q(16.6, 19.6)], C["hair_h"], 1)
    L.line([q(14.4, 23.2), q(12.4, 27.6)], C["hair_h"], 1)
    # shadowed right mass
    right = [(35, 15.5), (39, 16.4), (43, 20.5), (46, 26), (47.6, 32), (48.0, 37.5), (45.8, 34.6), (43.8, 39), (41.6, 33.6), (39.2, 36.6), (37.6, 29.4), (35, 22)]
    L.poly([q(*p) for p in right], C["id_"])
    L.poly([q(*p) for p in ((35.6, 16.4), (38.8, 17.2), (42.2, 20.8), (44.4, 25.4), (45.4, 30.2), (44.0, 28.6), (41.8, 23.8), (38.8, 20.0), (36.0, 18.4))], C["hair_d"])
    L.line([q(36.4, 18.0), q(40.2, 22.2), q(43.2, 27.6), q(44.6, 32.4)], C["hair_m"], 1)
    L.line([q(39.4, 21.0), q(42.4, 26.0), q(44.0, 32.6)], C["hair_d"], 1)
    L.line([q(38.0, 23.0), q(40.8, 29.4), q(42.0, 34.6)], C["im_"], 1)
    L.line([q(45.6, 27.0), q(46.4, 30.4)], C["hair_d"], 1)
    stamp(f, L)


def _lord_cape(f: Layer, bx: int, by: int, pose: str):
    C = LORD
    L = Layer(f.w, f.h)
    fl = {"idle_0": 0.0, "idle_1": 1.0, "cast_windup": -1.0, "cast_strike": -3.0}[pose]

    def q(x, y, use_fl=True):
        sh = fl * ((y - 40) / 24.0) if (use_fl and y > 40) else 0.0
        return (min(54.2, max(1.4, x + sh)) + bx, y + by)

    outer = [(11, 25), (6, 31), (3, 40), (1.4, 51), (1.4, 60), (4, 64), (7, 60), (11, 65), (15, 60), (19, 65), (24, 62), (28, 65),
             (32, 62), (37, 65), (41, 60), (45, 65), (49, 60), (52, 64), (54.2, 60), (54.2, 51), (53, 40), (50, 31), (45, 25), (28, 22)]
    outer_p = [q(x, y) for x, y in outer]
    L.poly(outer_p, C["cm"])
    # shadowed inner drape
    L.poly([q(x, y, False) for x, y in ((14, 34), (9, 44), (8, 56), (12, 61), (20, 60), (28, 62), (36, 60), (44, 61), (48, 56), (47, 44), (42, 34), (28, 30))], C["cd"])
    # lit left wing
    L.poly([q(x, y, False) for x, y in ((11, 27), (7, 32), (4, 41), (2.6, 51), (2.6, 59), (4.6, 62), (5.4, 52), (8, 42), (11, 34), (14, 29))], C["c"])
    L.line([q(9, 31, False), q(5.6, 42), q(3.7, 53), q(4.0, 61)], C["cl"], 1)
    L.line([q(7.2, 36, False), q(4.7, 48, True)], C["cl"], 1)
    L.line([q(12.5, 34, False), q(10.4, 46, True), q(11.5, 58, True)], C["c"], 1)
    # right wing folds (in shadow)
    L.line([q(49, 31, False), q(52, 42), q(53, 53), q(52, 61)], C["c"], 1)
    L.line([q(46, 36, False), q(49.4, 48), q(49.4, 58)], C["cd"], 1)
    L.line([q(43.5, 36, False), q(45.4, 48), q(44.6, 58)], C["cm"], 1)
    L.line([q(16, 42, False), q(15, 52), q(17, 60)], C["cm"], 1)
    # gold hem trim along the zigzag
    hem = outer_p[4:19]
    L.line(hem, GD, 2)
    L.line([(p[0], p[1] - 1.2) for p in hem], GOLD, 1)
    for i in (5, 7, 9, 11, 13, 15, 17):
        L.px(outer_p[i][0], outer_p[i][1] - 1, GOLD_H)
    # high wing collar rising behind the head
    lc = [q(x, y, False) for x, y in ((10, 27), (12, 19), (16, 15), (19, 22), (20, 28))]
    L.poly(lc, C["cm"])
    L.line([lc[0], lc[1], lc[2]], GD, 2)
    L.line([q(12.4, 24, False), q(14.4, 18.5, False), q(16.6, 16.6, False)], C["cl"], 1)
    L.line([q(14, 25, False), q(16.4, 20, False)], C["c"], 1)
    stamp(f, L)
    # collar right side in its own layer is fine — already drawn above
    L2 = Layer(f.w, f.h)
    rc = [q(x, y, False) for x, y in ((46, 27), (44, 19), (40, 15), (37, 22), (36, 28))]
    L2.poly(rc, C["cm"])
    L2.line([rc[0], rc[1], rc[2]], GD, 2)
    L2.line([q(45.4, 23, False), q(42, 18, False)], C["c"], 1)
    stamp(f, L2)


def _lord_body(f: Layer, bx: int, by: int, pose: str):
    C = LORD

    def q(x, y):
        return (x + bx, y + by)

    # ---------- legs: greaves, knee cops with side spikes, sabatons ----------
    legs = Layer(f.w, f.h)
    # greaves
    for s in (-1, 1):
        lx = 28 + s * 6.3
        pal = LORD_LIMB if s < 0 else LORD_LIMB_DK
        _plated(legs, q(lx, 56.5), q(lx - s * 0.4, 65.5), 3.9, 3.3, pal)
    # knee cops with outward spikes
    for s in (-1, 1):
        kx, ky = 28 + s * 6.4, 57.6
        kn = Layer(f.w, f.h)
        # spike
        sp = [q(kx, ky - 2.4), q(kx + s * 5.2, ky - 3.6), q(kx + s * 1.2, ky + 0.6)]
        kn.poly(sp, C["il"] if s < 0 else C["i"])
        kn.line([q(kx + s * 0.4, ky - 2.2), q(kx + s * 4.6, ky - 3.3)], C["ih"] if s < 0 else C["il"], 1)
        kn.circle(*q(kx, ky), 3.7, C["i"] if s > 0 else C["il"])
        kn.circle(*q(kx - 0.8, ky - 0.9), 2.2, C["il"] if s > 0 else C["ih"])
        kn.px(*q(kx - s * 0.2, ky), GOLD)
        kn.px(*q(kx - 1.6, ky - 1.6), GOLD_H)
        stamp(legs, kn)
    # sabatons
    lf = [q(x, y) for x, y in ((16.4, 63.5), (25.2, 63.5), (26.2, 66.2), (25.2, 69.2), (15.6, 69.2), (14.2, 66.6))]
    legs.poly(lf, C["i"])
    legs.poly([q(x, y) for x, y in ((17.4, 64.6), (22.2, 64.6), (21.6, 66.6), (16.4, 66.4))], C["il"])
    legs.line([q(16.6, 64.8), q(21.0, 64.8)], C["ih"], 1)
    legs.line([q(15.2, 68.0), q(25.4, 68.0)], GD, 1)
    legs.px(*q(17.2, 67.4), GOLD_H)
    # plated toe
    legs.line([q(20.2, 64.8), q(20.6, 67.6)], C["im_"], 1)
    legs.line([q(23.0, 64.8), q(23.2, 67.6)], C["im_"], 1)
    rf = [q(x, y) for x, y in ((30.8, 63.5), (39.6, 63.5), (41.8, 66.6), (40.4, 69.2), (30.8, 69.2), (29.8, 66.2))]
    legs.poly(rf, C["im_"])
    legs.poly([q(x, y) for x, y in ((31.6, 64.8), (35.4, 64.8), (35.0, 67.0), (31.2, 67.0))], C["i"])
    legs.line([q(32.2, 65.4), q(34.6, 65.4)], C["il"], 1)
    legs.line([q(30.6, 68.0), q(40.8, 68.0)], GD, 1)
    legs.px(*q(35.4, 67.4), GOLD_H)
    stamp(f, legs)

    # ---------- torso cuirass ----------
    T = Layer(f.w, f.h)
    chest = [(16, 33), (40, 33), (42, 38), (40, 44), (36, 48.5), (20, 48.5), (16, 44), (14, 38)]
    T.poly([q(x, y) for x, y in chest], C["i"])
    # lit left pectoral
    T.poly([q(x, y) for x, y in ((17, 34), (27.6, 34), (27.2, 41), (21, 43.4), (16.8, 39))], C["il"])
    T.poly([q(x, y) for x, y in ((18.6, 35), (25.4, 35), (24.6, 38.6), (20.2, 40.2))], C["ih"])
    T.line([q(19.4, 35.6), q(23.6, 35.6)], C["ihh"], 1)
    # right pectoral (shadow)
    T.poly([q(x, y) for x, y in ((39, 34), (29, 34), (29.4, 41), (35, 43.2), (39.4, 39))], mix(C["i"], C["im_"], 0.4))
    T.line([q(33.4, 35.4), q(37.4, 35.8)], C["il"], 1)
    # abdominal plates
    T.line([q(21.4, 43.6), q(28, 45.2), q(34.6, 43.4)], C["im_"], 1)
    T.line([q(22.6, 44.6), q(28, 46.0), q(33.4, 44.4)], C["il"], 1)
    T.line([q(22.4, 46.4), q(28, 47.4), q(33.6, 46.2)], C["im_"], 1)
    # centre keel
    T.line([q(28, 33.6), q(28, 48)], C["ih"], 1)
    T.line([q(29.0, 34.0), q(29.0, 48)], C["im_"], 1)
    # gold trim: collar rim & lower edge
    T.line([q(17.4, 33.4), q(28, 35.0), q(38.6, 33.4)], GD, 2)
    T.line([q(18, 32.8), q(28, 34.2), q(38, 32.8)], GOLD, 1)
    T.line([q(16.8, 46.4), q(20.4, 47.6), q(28, 48.0), q(35.6, 47.6), q(39.4, 46.2)], GD, 1)
    # blood-jewel emblem with gold wings
    for s in (-1, 1):
        wing = [(28 + s * 2.4, 41.2), (28 + s * 6.4, 39.4), (28 + s * 9.6, 39.8), (28 + s * 6.6, 41.4), (28 + s * 3.2, 42.8)]
        T.poly([q(x, y) for x, y in wing], GD)
        T.line([q(28 + s * 3.2, 40.9), q(28 + s * 6.4, 39.9), q(28 + s * 8.6, 40.1)], GOLD, 1)
    T.circle(*q(28, 42.4), 3.9, GD)
    T.circle(*q(28, 42.4), 3.2, GOLD)
    T.circle(*q(28, 42.4), 2.5, RD)
    T.circle(*q(28, 42.4), 1.9, R)
    T.circle(*q(27.6, 42.0), 1.1, RL)
    T.px(*q(27.3, 41.6), WHITE)
    # gorget under the head
    T.poly([q(x, y) for x, y in ((20.6, 30.4), (35.4, 30.4), (36.4, 34.6), (28, 36.8), (19.6, 34.6))], C["im_"])
    T.line([q(21.6, 31.4), q(27.4, 32.4), q(34.4, 31.4)], C["i"], 1)
    T.line([q(21.2, 33.4), q(28, 35.2), q(34.8, 33.4)], C["il"], 1)
    T.line([q(22.0, 30.9), q(28, 31.8), q(34.0, 30.9)], GD, 1)
    stamp(f, T)

    # ---------- belt / waist ----------
    W = Layer(f.w, f.h)
    W.poly([q(x, y) for x, y in ((14.6, 47.4), (41.4, 47.4), (42.2, 51.2), (13.8, 51.2))], C["cd"])
    W.line([q(15.4, 48.2), q(40.6, 48.2)], C["cm"], 1)
    W.line([q(14.4, 51.2), q(41.6, 51.2)], GD, 1)
    W.line([q(15.0, 47.4), q(41.0, 47.4)], C["c"], 1)
    # belt studs
    for sx_ in (18.2, 22.4, 33.6, 37.8):
        W.circle(*q(sx_, 49.3), 1.4, GD)
        W.px(*q(sx_ - 0.4, 49.0), GOLD)
        W.px(*q(sx_ + 0.4, 49.6), C["cd"])
    # big gold buckle with ruby
    W.rrect if False else None
    W.poly([q(x, y) for x, y in ((24.6, 46.8), (31.4, 46.8), (32.4, 51.8), (23.6, 51.8))], GD)
    W.poly([q(x, y) for x, y in ((25.4, 47.6), (30.6, 47.6), (31.4, 51.0), (24.6, 51.0))], GOLD)
    W.line([q(25.8, 48.0), q(30.2, 48.0)], GOLD_H, 1)
    W.circle(*q(28, 49.4), 2.4, RD)
    W.circle(*q(28, 49.4), 1.8, R)
    W.circle(*q(27.6, 49.0), 1.0, RL)
    W.px(*q(27.3, 48.6), WHITE)
    stamp(f, W)

    # ---------- tassets + centre tabard ----------
    A = Layer(f.w, f.h)
    # centre crimson tabard (hangs to a point)
    tab = [(23.6, 51), (32.4, 51), (33.4, 58.6), (31.4, 61.4), (28, 65.4), (24.6, 61.4), (22.6, 58.6)]
    A.poly([q(x, y) for x, y in tab], C["c"])
    A.poly([q(x, y) for x, y in ((24.2, 51.6), (27.4, 51.6), (27.6, 60.6), (28, 64.2), (25.0, 60.8), (23.4, 57.6))], C["cl"])
    A.poly([q(x, y) for x, y in ((29.2, 51.6), (32.0, 51.6), (32.8, 58.4), (31.0, 61.0), (28.4, 63.6))], C["cm"])
    A.line([q(28.6, 51.8), q(29.0, 56), q(28.2, 62)], C["cd"], 1)
    A.line([q(26.2, 52.4), q(25.4, 58.4), q(27.0, 62.4)], C["cm"], 1)
    # gold border + sigil (blood-drop diamond)
    for s in (-1, 1):
        A.line([q(28 + s * 4.6, 51.2), q(28 + s * 5.2, 58.4), q(28 + s * 2.6, 62.6), q(28, 65.2)], GD, 2)
        A.line([q(28 + s * 3.8, 52.0), q(28 + s * 4.3, 58.2), q(28 + s * 2.2, 61.6)], GOLD, 1)
    A.line([q(23.6, 51.4), q(32.4, 51.4)], GD, 1)
    A.poly([q(28, 54.4), q(30.4, 57.8), q(28, 61.4), q(25.6, 57.8)], GOLD)
    A.poly([q(28, 55.8), q(29.2, 57.8), q(28, 60.0), q(26.8, 57.8)], C["cd"])
    A.px(*q(28, 57.4), R); A.px(*q(27.6, 57.0), RH)
    # flanking tassets (dark plates with gold rims)
    lt = [(15.0, 51.2), (22.4, 51.2), (21.8, 57.6), (19.8, 62.4), (14.4, 60.2), (13.0, 55.0)]
    A.poly([q(x, y) for x, y in lt], C["i"])
    A.poly([q(x, y) for x, y in ((15.6, 52.2), (19.4, 52.2), (18.8, 57.4), (17.4, 60.6), (15.0, 59.2), (14.2, 55.4))], C["il"])
    A.line([q(15.6, 53.0), q(16.4, 58.4)], C["ih"], 1)
    A.line([q(20.6, 52.4), q(20.0, 58.4)], C["im_"], 1)
    A.line([q(14.2, 51.6), q(12.8, 55.0), q(14.4, 60.2), q(19.8, 62.4), q(21.8, 57.6)], GD, 1)
    A.px(*q(16.6, 55.4), GOLD); A.px(*q(17.6, 58.6), GOLD)
    rt = [(41.0, 51.2), (33.6, 51.2), (34.2, 57.6), (36.2, 62.4), (41.6, 60.2), (43.0, 55.0)]
    A.poly([q(x, y) for x, y in rt], C["im_"])
    A.poly([q(x, y) for x, y in ((37.2, 52.4), (40.4, 52.2), (41.6, 55.6), (40.8, 59.2), (38.4, 60.6), (37.0, 57.4))], C["i"])
    A.line([q(38.4, 53.0), q(38.2, 58.2)], C["il"], 1)
    A.line([q(34.8, 52.4), q(35.4, 58.4)], C["id_"], 1)
    A.line([q(41.8, 51.6), q(43.0, 55.0), q(41.6, 60.2), q(36.2, 62.4), q(34.2, 57.6)], GD, 1)
    A.px(*q(39.4, 55.4), GOLD); A.px(*q(38.4, 58.6), GOLD)
    stamp(f, A)

    # ---------- pauldrons (huge, layered, spiked) ----------
    P = Layer(f.w, f.h)
    # left (viewer's left) — lit
    for (a, b, c_, w_) in (((7.6, 29.2), (3.0, 25.6), (2.4, 20.8), 2.0), ((11.6, 28.4), (8.0, 25.0), (8.2, 21.4), 1.6)):
        pr = bezier(a, b, c_, 8)
        for i in range(len(pr) - 1):
            rr = w_ * (1 - i / 9.0)
            capsule(P, q(*pr[i]), q(*pr[i + 1]), rr, max(0.7, rr * 0.86), C["im_"] if i < 6 else C["il"])
        P.line([q(pr[i][0] - 0.6, pr[i][1] - 0.4) for i in range(1, len(pr) - 1)], C["il"], 1)
        P.px(*q(pr[-1][0], pr[-1][1]), C["ih"])
    # gold base rings on the spikes
    P.line([q(6.0, 28.6), q(9.4, 29.6)], GD, 2)
    P.line([q(10.4, 28.4), q(12.6, 28.8)], GD, 1)
    pl = [(16, 31), (11, 28), (6, 29), (2.6, 33), (2.6, 37), (5, 40), (8, 42.5), (12, 42), (14, 45), (15, 38), (17, 34)]
    P.poly([q(x, y) for x, y in pl], C["i"])
    P.poly([q(x, y) for x, y in ((16, 31), (11, 28.6), (6.4, 29.6), (3.6, 33), (6.6, 34.4), (10.6, 32.6), (15, 34.4))], C["il"])
    P.poly([q(x, y) for x, y in ((11.6, 29.4), (7.4, 30.2), (5.0, 32.2), (7.6, 32.4), (10.8, 31.4))], C["ih"])
    P.line([q(7.6, 30.2), q(5.4, 32.0)], C["ihh"], 1)
    # second plate
    P.line([q(4.4, 36.2), q(8.6, 35.4), q(12.6, 36.6), q(15.2, 38.6)], C["im_"], 1)
    P.line([q(5.6, 36.4), q(9.0, 35.8), q(12.2, 36.8)], C["ih"], 1)
    P.poly([q(x, y) for x, y in ((5.2, 37.8), (9.6, 36.8), (13.6, 38.2), (13.2, 40.6), (9.2, 39.4), (5.8, 40.2))], C["c"])
    P.line([q(6.2, 38.6), q(9.6, 37.8), q(13.0, 39.0)], C["cl"], 1)
    P.line([q(9.2, 39.4), q(5.0, 40.4)], C["im_"], 1)
    P.line([q(5.2, 40.2), q(8.0, 42.4), q(11.6, 42.0), q(13.6, 44.4)], GD, 2)
    P.line([q(6.0, 41.6), q(8.4, 42.8)], GOLD, 1)
    P.px(*q(8.6, 41.2), GOLD_H); P.px(*q(11.0, 40.8), GOLD_H)
    P.line([q(14.6, 38.2), q(13.2, 42.6), q(11.8, 43.2)], C["im_"], 1)
    # right (viewer's right) — shadowed, mirrored around x=28 (x' = 56 - x)
    for (a, b, c_, w_) in (((48.4, 29.2), (53.0, 25.6), (53.6, 20.8), 2.0), ((44.4, 28.4), (48.0, 25.0), (47.8, 21.4), 1.6)):
        pr = bezier(a, b, c_, 8)
        for i in range(len(pr) - 1):
            rr = w_ * (1 - i / 9.0)
            capsule(P, q(*pr[i]), q(*pr[i + 1]), rr, max(0.7, rr * 0.86), C["im_"] if i < 5 else C["i"])
        P.line([q(pr[i][0] - 0.6, pr[i][1] - 0.4) for i in range(1, len(pr) - 1)], C["i"], 1)
        P.px(*q(pr[-1][0] + 0.4, pr[-1][1]), C["il"])
    P.line([q(50.0, 28.6), q(46.6, 29.6)], GD, 2)
    P.line([q(45.6, 28.4), q(43.4, 28.8)], GD, 1)
    pr_ = [(40, 31), (45, 28), (50, 29), (53.4, 33), (53.4, 37), (51, 40), (48, 42.5), (44, 42), (42, 45), (41, 38), (39, 34)]
    P.poly([q(x, y) for x, y in pr_], C["im_"])
    P.poly([q(x, y) for x, y in ((39.6, 33), (41.6, 31.2), (45, 29.6), (46.6, 31.2), (43.6, 34), (40.6, 36.4))], C["i"])
    P.poly([q(x, y) for x, y in ((41.6, 31.4), (44.6, 30.0), (45.8, 31.0), (43.2, 32.8))], C["il"])
    P.line([q(43.0, 30.4), q(45.0, 30.4)], C["ih"], 1)
    P.line([q(51.6, 36.2), q(47.4, 35.4), q(43.4, 36.6), q(41.0, 38.6)], C["id_"], 1)
    P.line([q(50.8, 35.8), q(47.2, 35.0), q(43.8, 36.2)], C["il"], 1)
    P.poly([q(x, y) for x, y in ((50.8, 37.8), (46.4, 36.8), (42.6, 38.2), (43.0, 40.6), (47.0, 39.4), (50.4, 40.2))], C["cm"])
    P.line([q(50.0, 38.6), q(46.4, 37.8), q(43.2, 39.0)], C["c"], 1)
    P.line([q(50.8, 40.2), q(48.0, 42.4), q(44.4, 42.0), q(42.4, 44.4)], GD, 2)
    P.line([q(50.0, 41.6), q(47.6, 42.8)], GOLD, 1)
    P.px(*q(47.4, 41.2), GOLD_H); P.px(*q(45.0, 40.8), GOLD_H)
    P.line([q(41.4, 38.2), q(42.8, 42.6), q(44.2, 43.2)], C["id_"], 1)
    stamp(f, P)


def _lord_head(f: Layer, bx: int, by: int, pose: str):
    C = LORD

    def q(x, y):
        return (x + bx, y + by)

    # ---------- crown prongs (behind the band) ----------
    H = Layer(f.w, f.h)
    prongs = [((20.6, 15.8), (23.4, 15.8), (17.2, 5.4)), ((35.4, 15.8), (32.6, 15.8), (38.8, 5.4)), ((26.4, 15.8), (29.6, 15.8), (28.0, 3.4))]
    for a, b, tip in prongs:
        H.poly([q(*a), q(*b), q(*tip)], GD)
    # left prong (lit)
    H.poly([q(20.9, 15.6), q(22.3, 15.6), q(17.4, 5.9)], GOLD)
    H.line([q(21.4, 14.6), q(18.4, 8.4)], GOLD_L, 1)
    H.line([q(17.5, 6.2), q(17.8, 9.0)], GOLD_H, 1)
    H.line([q(23.0, 15.4), q(19.2, 9.6)], GD, 1)
    # right prong (shadowed)
    H.poly([q(35.1, 15.6), q(33.7, 15.6), q(38.6, 5.9)], GOLD)
    H.line([q(34.6, 14.6), q(37.6, 8.4)], GOLD_L, 1)
    H.line([q(38.5, 6.2), q(38.2, 9.0)], GOLD_H, 1)
    H.line([q(33.0, 15.4), q(36.8, 9.6)], GD, 1)
    # centre prong
    H.poly([q(26.6, 15.6), q(29.4, 15.6), q(28.0, 3.4)], GOLD)
    H.line([q(27.2, 14.6), q(27.7, 6.0)], GOLD_L, 1)
    H.line([q(28.0, 4.4), q(28.0, 8.0)], GOLD_H, 1)
    H.line([q(29.1, 15.0), q(28.3, 7.0)], GD, 1)
    # side barbs (small dark iron fleur points)
    for s in (-1, 1):
        H.poly([q(28 + s * 6.4, 15.2), q(28 + s * 11.0, 11.6), q(28 + s * 8.0, 16.4)], GD)
        H.line([q(28 + s * 7.2, 14.8), q(28 + s * 10.2, 12.6)], GOLD_L, 1)
        H.line([q(28 + s * 8.0, 16.2), q(28 + s * 10.6, 12.4)], GD, 1)
    # crown band
    band = [(19.6, 15.0), (36.4, 15.0), (35.6, 18.6), (28, 20.0), (20.4, 18.6)]
    H.poly([q(x, y) for x, y in band], GD)
    H.poly([q(x, y) for x, y in ((20.4, 15.8), (35.6, 15.8), (35.0, 17.4), (21.0, 17.4))], GOLD)
    H.line([q(21.4, 16.0), q(28, 16.2), q(34.6, 16.0)], GOLD_L, 1)
    H.line([q(22.0, 17.2), q(25.6, 17.2)], GOLD_H, 1)
    H.line([q(21.0, 18.2), q(28, 19.4), q(35.0, 18.2)], GD, 1)
    # centre ruby in gold bezel
    H.circle(*q(28, 17.4), 2.5, GOLD)
    H.circle(*q(28, 17.4), 2.0, RD)
    H.circle(*q(28, 17.4), 1.5, R)
    H.circle(*q(27.6, 17.0), 0.9, RL)
    H.px(*q(27.3, 16.7), WHITE)
    # side gems
    for s in (-1, 1):
        H.circle(*q(28 + s * 6.0, 17.4), 1.1, R)
        H.px(*q(28 + s * 6.0 - 0.3, 17.0), RH)
    stamp(f, H)

    # ---------- face ----------
    F = Layer(f.w, f.h)
    jaw = [(22.6, 19.4), (21.8, 22.4), (22.6, 25.2), (24.4, 27.6), (26.4, 29.4), (28.0, 30.2), (29.6, 29.4), (31.6, 27.6), (33.4, 25.2), (34.2, 22.4), (33.4, 19.4), (28.0, 17.8)]
    F.poly([q(x, y) for x, y in jaw], C["skin_m"])
    # right side in shadow
    F.poly([q(x, y) for x, y in ((28.4, 18.0), (33.0, 19.4), (33.8, 22.4), (33.0, 25.2), (31.2, 27.6), (29.4, 29.4), (28.2, 30.0), (29.2, 26.0), (28.8, 22.0))], C["skin_d"])
    # forehead / cheekbone light on the lit side
    F.poly([q(x, y) for x, y in ((23.4, 19.6), (26.6, 18.8), (28.0, 19.6), (27.6, 21.0), (24.2, 21.2))], C["skin_l"])
    F.line([q(24.0, 19.8), q(26.4, 19.3)], C["skin_h"], 1)
    F.poly([q(x, y) for x, y in ((23.4, 22.6), (25.8, 22.8), (25.4, 24.8), (24.0, 25.0))], C["skin_l"])
    F.px(*q(24.2, 23.2), C["skin_h"])
    # hollow of the cheek + jawline
    F.line([q(24.4, 25.8), q(26.0, 27.8), q(27.6, 29.0)], C["skin_d"], 1)
    # crimson war paint tears under the eyes
    F.line([q(23.8, 22.6), q(24.8, 25.0), q(25.8, 26.0)], R, 1)
    F.line([q(32.2, 22.6), q(31.2, 25.0), q(30.2, 26.0)], R, 1)
    # deep eye sockets
    for s in (-1, 1):
        F.ell(28 + s * 3.0, 20.9, 3.0, 1.9, rgb("#1c0810"))
    # slanted dark brows
    capsule(F, (21.8, 18.5), (26.0, 19.7), 1.0, 0.8, rgb("#1a1622"))
    capsule(F, (34.2, 18.5), (30.0, 19.7), 1.0, 0.8, rgb("#1a1622"))
    # nose
    F.line([q(28.4, 20.8), q(29.0, 24.2), q(28.2, 25.0)], rgb("#7d5a62"), 1)
    F.line([q(27.6, 21.2), q(27.5, 23.8)], C["skin_l"], 1)
    F.px(*q(28.0, 25.0), rgb("#5c2a33")); F.px(*q(29.0, 25.0), rgb("#5c2a33"))
    # mouth snarl
    F.line([q(25.4, 26.8), q(28.0, 26.2), q(30.4, 26.8)], rgb("#4a1c26"), 1)
    F.line([q(26.2, 27.5), q(28.0, 27.2), q(29.6, 27.5)], C["skin_d"], 1)
    F.line([q(30.6, 26.8), q(31.4, 25.9)], rgb("#4a1c26"), 1)
    F.px(*q(27.6, 28.4), C["skin_l"])
    stamp(f, F)

    # ---------- burning crimson eyes (emissive, stamped after ink) ----------
    E = Layer(f.w, f.h)
    soft_glow(E, 28 + bx, 20.9 + by, 10.0, RL, 0.44, 4, power=1.8)
    for s in (-1, 1):
        ex = 28 + s * 3.0 + bx
        ey = 20.9 + by
        E.rect(ex - 2.2, ey - 1.3, ex + 2.2, ey + 1.3, RD)
        E.rect(ex - 1.8, ey - 1.2, ex + 1.8, ey + 0.9, R)
        E.rect(ex - 1.4, ey - 1.0, ex + 1.4, ey + 0.2, RL)
        E.rect(ex - 1.0, ey - 0.8, ex + 1.0, ey - 0.2, RH)
        E.px(ex - 0.4, ey - 0.8, WHITE)
        E.px(ex + 0.4, ey - 0.8, WHITE)
        if pose in ("cast_windup", "cast_strike"):
            E.line([(ex - 1.6, ey + 1.4), (ex + 1.6, ey + 1.4)], RL, 1)
            E.px(ex, ey - 2.0, RL)
    add_layer(f, E)


def _lord_slash(f: Layer, pose: str, front: bool):
    """Crimson glaive crescent for the strike pose (back = body of the arc, front = white-hot core & droplets)."""
    C = LORD
    top = Layer(f.w, f.h)
    cx, cy, R = 21.0, 34.0, 31.0
    if not front:
        soft_glow(top, 34, 34, 26, C["cl"], 0.32, 5, power=1.7)
        arcs_crescent(top, cx, cy, R, -70, 56, 12.0, C["cm"], None, None, n=44, power=0.56)
        arcs_crescent(top, cx, cy, R - 0.6, -66, 52, 9.8, C["c"], None, None, n=44, power=0.6)
        arcs_crescent(top, cx, cy, R - 1.6, -62, 48, 6.6, C["cl"], C["ch"], C["chh"], n=44, power=0.62)
        arcs_crescent(top, cx + 2.0, cy, R - 5.0, -50, 38, 2.2, C["ch"], C["chh"], WHITE, n=36, power=0.68)
        # outer thin echo arc
        arcs_crescent(top, cx, cy, R + 3.2, -50, 34, 1.4, C["c"], None, None, n=32, power=0.7)
        # blood droplets flung off the trail
        for (dx_, dy_, rr) in ((50, 8, 1.6), (53.5, 45, 2.0), (47, 61, 1.5), (38, 68, 1.2), (54, 28, 1.2)):
            top.circle(dx_, dy_, rr, C["c"])
            top.px(dx_ - 0.5, dy_ - 0.5, C["ch"])
        add_layer(f, top)
        return
    # front: white-hot core glint, sparks, speed lines
    soft_glow(top, 44, 36, 13, C["ch"], 0.22, 4, power=1.9)
    arcs_crescent(top, cx, cy, R - 1.0, -40, 34, 1.8, C["chh"], WHITE, None, n=36, power=0.74)
    # speed streaks (left)
    for sy_, ln in ((22, 8), (34, 10), (46, 8), (57, 6)):
        top.line([(5, sy_), (5 + ln, sy_)], C["cl"], 1)
    # sparks
    for (sx_, sy_, r) in ((36, 4, 2), (55, 17, 2), (53, 62, 1), (28, 68, 1), (46, 30, 1), (14, 6, 1)):
        sparkle(top, sx_, sy_, r, C["chh"], WHITE)
    add_layer(f, top)


def _lord_fx_top(f: Layer, pose: str):
    C = LORD
    top = Layer(f.w, f.h)
    if pose in ("idle_0", "idle_1"):
        # drifting blood motes + blade glint
        for (sx_, sy_, r) in ((9, 46, 1), (49, 42, 1), (5, 31, 1), (52, 55, 1)):
            sparkle(top, sx_, sy_, r, C["cl"], C["ch"])
        sparkle(top, 30.6, 40.4, 1, C["ch"], WHITE)
        sparkle(top, 40.2, 6.6, 1, C["ihh"], WHITE)
        add_layer(f, top)
        return
    if pose == "cast_windup":
        d = 2
        sy = 27 + d  # socket y
        # crimson gathering glow around blade & heart
        soft_glow(top, 43, 14 + d, 17, C["cl"], 0.42, 5, power=1.7)
        soft_glow(top, 28, 42 + d, 14, C["cl"], 0.30, 4, power=1.9)
        # two rotating rune rings around the blade head
        ringl = Layer(f.w, f.h)
        ringl.arc(41.5, 16 + d, 11.5, 11.5, 205, 330, C["cl"], 2)
        ringl.arc(41.5, 16 + d, 11.5, 11.5, 25, 150, C["cl"], 2)
        ringl.arc(41.5, 16 + d, 11.5, 11.5, 210, 300, C["ch"], 1)
        ringl.arc(41.5, 16 + d, 15.5, 15.5, 130, 250, C["c"], 1)
        ringl.arc(41.5, 16 + d, 15.5, 15.5, 310, 60, C["c"], 1)
        ringl.arc(41.5, 16 + d, 15.5, 15.5, 150, 230, C["cl"], 1)
        for ang in (212, 248, 290, 330, 40, 96, 140, 168, 300, 22):
            a = math.radians(ang)
            px_, py_ = 41.5 + math.cos(a) * 15.5, 16 + d + math.sin(a) * 15.5
            ringl.px(px_, py_, C["chh"])
        add_layer(f, ringl)
        # blood droplets streaming inward (tail outward, drop inward)
        for (hx_, hy_, tx_, ty_) in ((9, 52, 15, 49), (6, 40, 12, 40), (15, 28, 20, 32), (52, 50, 47, 48), (50, 36, 46, 38), (43, 59, 43, 54),
                                     (24, 12, 28, 16), (54, 9, 48, 13), (20, 61, 24, 56), (8, 64, 14, 60)):
            top.line([(tx_, ty_), (hx_, hy_)], C["cm"], 1)
            top.circle(tx_, ty_, 1.6, C["c"])
            top.px(tx_ - 0.5, ty_ - 0.5, C["ch"])
        # ground embers
        ell = Layer(f.w, f.h)
        ell.arc(28, 69, 24, 4.2, 0, 360, C["cm"], 1)
        ell.arc(28, 69, 24, 4.2, 190, 280, C["cl"], 1)
        ell.arc(28, 69, 24, 4.2, 20, 80, C["cl"], 1)
        add_layer(f, ell)
        for (sx_, sy_, r) in ((12, 16, 1), (54, 22, 2), (36, 4, 2), (8, 34, 1), (50, 64, 1), (18, 6, 1), (31, 45, 1)):
            sparkle(top, sx_, sy_, r, C["chh"], WHITE)
        add_layer(f, top)
        return
    # cast_strike: gem flare + blade glint
    soft_glow(top, 28, 41.5, 9, C["cl"], 0.3, 4, power=1.8)
    sparkle(top, 28, 43, 2, C["chh"], WHITE)
    sparkle(top, 48, 66, 2, C["ihh"], WHITE)
    add_layer(f, top)


def draw_lord(pose: str) -> Image.Image:
    f = Layer(56, 72)
    bx, by = {"idle_0": (0, 0), "idle_1": (0, 1), "cast_windup": (0, 2), "cast_strike": (2, 1)}[pose]
    _lord_halo(f, bx, by, pose)
    _lord_cape(f, bx, by, pose)
    _lord_hair(f, bx, by, pose)
    _lord_body(f, bx, by, pose)
    _lord_head(f, bx, by, pose)

    if pose in ("idle_0", "idle_1"):
        # glaive planted upright at his right, held one-handed
        S = (43.0, 25.0 + by)
        U = (-0.075, -1.0)
        lord_glaive(f, S, U, shaft_len=40.0, glow=0.0)
        # right arm gripping the shaft
        a = Layer(f.w, f.h)
        _plated(a, (40.0, 36.0 + by), (48.6, 44.6 + by), 4.4, 3.9, LORD_LIMB)
        _plated(a, (48.6, 44.6 + by), (44.4, 43.2 + by), 3.9, 3.3, LORD_LIMB)
        # elbow cop with a small fin
        stamp(f, a)
        _gauntlet(f, 44.3, 43.2 + by, r=4.5, studs_dir=1)
        # elbow guard
        eg = Layer(f.w, f.h)
        eg.circle(48.8, 44.4 + by, 3.6, LORD["i"])
        eg.circle(48.2, 43.8 + by, 2.3, LORD["il"])
        eg.poly([(50.2, 43.4 + by), (53.4, 42.0 + by), (51.4, 45.8 + by)], LORD["i"])
        eg.line([(50.8, 43.4 + by), (52.8, 42.4 + by)], LORD["il"], 1)
        eg.px(47.6, 43.2 + by, GOLD)
        stamp(f, eg)
        # left arm: fist on hip
        la = Layer(f.w, f.h)
        _plated(la, (16.4, 36.4 + by), (11.4, 44.6 + by), 4.4, 3.8, LORD_LIMB)
        _plated(la, (11.4, 44.6 + by), (17.6, 47.6 + by), 3.8, 3.2, LORD_LIMB)
        stamp(f, la)
        eg2 = Layer(f.w, f.h)
        eg2.circle(11.4, 44.8 + by, 3.6, LORD["il"])
        eg2.circle(10.8, 44.2 + by, 2.3, LORD["ih"])
        eg2.poly([(9.6, 43.6 + by), (6.4, 42.2 + by), (8.4, 46.0 + by)], LORD["i"])
        eg2.line([(9.0, 43.4 + by), (7.2, 42.6 + by)], LORD["il"], 1)
        eg2.px(11.6, 44.2 + by, GOLD)
        stamp(f, eg2)
        _gauntlet(f, 17.6, 48.0 + by, r=4.3, pal=LORD_LIMB, studs_dir=-1)
    elif pose == "cast_windup":
        # two-handed raise: glaive lifted high in front of the body
        S = (41.0, 27.0)
        U = (0.03, -1.0)
        la = Layer(f.w, f.h)
        _plated(la, (16.4, 38.4), (23.6, 50.2), 4.5, 4.0, LORD_LIMB)
        _plated(la, (23.6, 50.2), (40.2, 50.6), 4.0, 3.3, LORD_LIMB)
        stamp(f, la)
        eg2 = Layer(f.w, f.h)
        eg2.circle(23.6, 50.4, 3.8, LORD["il"])
        eg2.circle(23.0, 49.8, 2.4, LORD["ih"])
        eg2.px(22.6, 49.4, GOLD)
        stamp(f, eg2)
        ra = Layer(f.w, f.h)
        _plated(ra, (40.0, 38.2), (48.8, 43.4), 4.5, 4.0, LORD_LIMB)
        _plated(ra, (48.8, 43.4), (40.6, 45.4), 4.0, 3.4, LORD_LIMB)
        stamp(f, ra)
        eg = Layer(f.w, f.h)
        eg.circle(49.0, 43.6, 3.8, LORD["i"])
        eg.circle(48.4, 43.0, 2.4, LORD["il"])
        eg.poly([(51.4, 42.6), (54.4, 41.2), (52.4, 45.2)], LORD["i"])
        eg.px(47.8, 42.4, GOLD)
        stamp(f, eg)
        # glaive + gripping gauntlets on top
        lord_glaive(f, S, U, shaft_len=32.0, glow=0.55, phase=1.0)
        _gauntlet(f, 40.4, 50.6, r=4.4, studs_dir=-1)
        _gauntlet(f, 40.8, 45.2, r=4.6, studs_dir=1)
    else:
        # cast_strike: diagonal downward rip with the great glaive
        S = (39.5, 49.0)
        U = (0.622, 0.783)
        # slash arcs behind the weapon
        _lord_slash(f, pose, front=False)
        la = Layer(f.w, f.h)
        _plated(la, (16.4, 39.0), (19.4, 48.6), 4.5, 4.0, LORD_LIMB)
        _plated(la, (19.4, 48.6), (29.5, 36.5), 4.0, 3.3, LORD_LIMB)
        stamp(f, la)
        eg2 = Layer(f.w, f.h)
        eg2.circle(19.4, 48.8, 3.8, LORD["il"])
        eg2.circle(18.8, 48.2, 2.4, LORD["ih"])
        eg2.poly([(17.6, 47.4), (14.4, 46.0), (16.4, 50.0)], LORD["i"])
        eg2.px(18.4, 47.6, GOLD)
        stamp(f, eg2)
        ra = Layer(f.w, f.h)
        _plated(ra, (40.0, 39.4), (47.4, 45.4), 4.5, 4.0, LORD_LIMB)
        _plated(ra, (47.4, 45.4), (33.3, 41.2), 4.0, 3.4, LORD_LIMB)
        stamp(f, ra)
        eg = Layer(f.w, f.h)
        eg.circle(47.6, 45.4, 3.8, LORD["i"])
        eg.circle(47.0, 44.8, 2.4, LORD["il"])
        eg.poly([(49.6, 44.4), (52.8, 43.0), (50.8, 47.0)], LORD["i"])
        eg.px(46.4, 44.2, GOLD)
        stamp(f, eg)
        lord_glaive(f, S, U, shaft_len=33.0, scale=1.0, glow=0.42, glow_col=LORD["ch"], phase=1.0)
        _gauntlet(f, 29.5, 36.5, r=4.4, studs_dir=1)
        _gauntlet(f, 33.3, 41.2, r=4.6, studs_dir=1)
        _lord_slash(f, pose, front=True)

    _lord_fx_top(f, pose)
    return f.im


# ===========================================================================
# Placeholder hooks (filled in below)
# ===========================================================================
BOSS_BUILDERS = {
    "boss_guardian": draw_guardian,
    "boss_elder": draw_elder,
    "boss_lord": draw_lord,
}

BOSS_FRAMES = ("idle_0", "idle_1", "cast_windup", "cast_strike")


# ===========================================================================
# Icons & card art — shared toolkit
# ===========================================================================
PLATE_INK = rgb("#0b0814")


def sh(c, f):
    """Tint helper: f>0 lightens toward white, f<0 deepens toward ink."""
    if f >= 0:
        return (
            int(round(c[0] + (255 - c[0]) * f)),
            int(round(c[1] + (255 - c[1]) * f)),
            int(round(c[2] + (255 - c[2]) * f)),
            255,
        )
    t = -f
    return (
        int(round(c[0] * (1 - t) + 9 * t)),
        int(round(c[1] * (1 - t) + 8 * t)),
        int(round(c[2] * (1 - t) + 16 * t)),
        255,
    )


def _w(s, k=0.78):
    return max(1, int(round(s * k)))


def _tp(cx, cy, s, pts):
    return [(cx + x * s, cy + y * s) for x, y in pts]


def _star4(layer, x, y, r, c, core=None):
    """Four-point pixel glint."""
    x, y = int(round(x)), int(round(y))
    r = max(1, int(round(r)))
    layer.line([(x - r, y), (x + r, y)], c)
    layer.line([(x, y - r), (x, y + r)], c)
    if r >= 3:
        for dx, dy in ((-1, -1), (1, -1), (-1, 1), (1, 1)):
            layer.px(x + dx, y + dy, c)
    if core is not None:
        for dx, dy in ((0, 0), (-1, 0), (1, 0), (0, -1), (0, 1)):
            layer.px(x + dx, y + dy, core)
    return layer


def _flame(em, x, y, w, h, lean, c_out, c_mid=None, c_core=None):
    """Teardrop flame: base centre (x, y), half-width w, height h, tip leaning by lean*w."""
    def body(frac_w, frac_h, c):
        R, Lp = [], []
        n = 12
        for i in range(n + 1):
            t = i / n
            hw = frac_w * w * math.sqrt(max(0.0, 1.0 - t * t)) * (1.0 - 0.32 * t)
            cxx = x + lean * w * t * t
            yy = y - frac_h * h * t
            R.append((cxx + hw, yy))
            Lp.append((cxx - hw * 0.92, yy))
        em.poly(R + Lp[::-1], c)

    body(1.0, 1.0, c_out)
    if c_mid is not None:
        body(0.60, 0.84, c_mid)
    if c_core is not None:
        body(0.30, 0.64, c_core)
    return em


def _needle(em, x, y, ang, ln, s, col_body, col_tip):
    """Pearl-headed needle pointing along ang (deg) from (x, y)."""
    a = math.radians(ang)
    ca, sa = math.cos(a), math.sin(a)

    def T(u, v):
        return (x + (u * ca - v * sa) * s, y + (u * sa + v * ca) * s)

    w0, w1 = 0.72, 1.55
    em.circle(x, y, 1.45 * s, col_body)
    pts = [
        T(0.0, w0 * 0.4), T(ln * 0.60, w0), T(ln * 0.72, w1), T(ln * 0.86, w0 * 1.1),
        T(ln, 0), T(ln * 0.86, -w0 * 1.1), T(ln * 0.72, -w1), T(ln * 0.60, -w0), T(0.0, -w0 * 0.4),
    ]
    em.poly(pts, col_body)
    em.poly([T(ln * 0.08, 0.0), T(ln * 0.62, 0.0), T(ln * 0.86, 0.0), T(ln * 0.985, 0.0), T(ln * 0.86, -w0 * 0.62), T(ln * 0.62, -w0 * 0.55), T(ln * 0.08, -w0 * 0.1)], col_tip)
    return em


C_W = {
    "moon_slash": rgb("#9fd9ec"), "moon_eclipse": rgb("#ffe1a0"),
    "pear_rain": rgb("#c9e6bd"), "pear_storm": rgb("#e9f7c4"),
    "moon_ring": rgb("#8fd6cd"), "moon_singularity": rgb("#a9f4ff"),
    "gourd_venom": rgb("#b6d56f"), "venom_abyss": rgb("#9be36d"),
    "thunder_seal": rgb("#b9a7ff"), "thunder_punish": rgb("#e0c6ff"),
    "flame_talisman": rgb("#ffb057"), "sun_blaze": rgb("#ffd36b"),
    "bamboo_swords": rgb("#7fd0a0"), "bamboo_domain": rgb("#b2f2c4"),
    "peach_boomerang": rgb("#ff9ec2"), "blossom_gale": rgb("#ffd0e0"),
    "qi_blood": rgb("#e2a26b"), "light_step": rgb("#a6d7de"), "iron_robe": rgb("#9fb0bb"),
    "keen_eye": rgb("#f0d58e"), "spirit_gather": rgb("#8fd6cd"), "breath": rgb("#9fd58d"),
    "swift_blade": rgb("#d8b4e8"), "lucky_star": rgb("#ffd77a"), "rest": rgb("#d8c79d"),
}

ICON_PAIRS = [
    ("moon_slash", "moon_eclipse"),
    ("pear_rain", "pear_storm"),
    ("moon_ring", "moon_singularity"),
    ("gourd_venom", "venom_abyss"),
    ("thunder_seal", "thunder_punish"),
    ("flame_talisman", "sun_blaze"),
    ("bamboo_swords", "bamboo_domain"),
    ("peach_boomerang", "blossom_gale"),
]
ICON_IDS = [pair[0] for pair in ICON_PAIRS] + [pair[1] for pair in ICON_PAIRS]
EVOLVED_IDS = {pair[1] for pair in ICON_PAIRS}
PASSIVE_IDS = ["qi_blood", "light_step", "iron_robe", "keen_eye", "spirit_gather", "breath", "swift_blade", "lucky_star"]
CARD_IDS = ICON_IDS + PASSIVE_IDS + ["rest"]


# ---------------------------------------------------------------------------
# Weapon emblems (base + evolved)
# ---------------------------------------------------------------------------
def em_moon_slash(em, fx, cx, cy, s, rich=False):
    col = C_W["moon_slash"]
    arcs_crescent(em, cx - 2.2 * s, cy + 0.6 * s, 9.0 * s, 50, 304, 7.4 * s, sh(col, -0.52), col, sh(col, 0.72), n=40, power=0.52)
    X = cx + 3.0 * s
    top = cy - 11.6 * s
    gy = cy + 2.6 * s
    em.poly([(X, top), (X + 1.8 * s, gy - 1.4 * s), (X + 1.5 * s, gy), (X - 1.5 * s, gy), (X - 1.8 * s, gy - 1.4 * s)], rgb("#e6f6fc"))
    em.poly([(X + 0.4 * s, top + 1.0 * s), (X + 1.7 * s, gy - 1.4 * s), (X + 1.4 * s, gy), (X + 0.4 * s, gy)], rgb("#9fd0e6"))
    em.rrect(X - 3.9 * s, gy, X + 3.9 * s, gy + 2.0 * s, _w(s, 0.8), GOLD)
    em.rect(X - 3.9 * s, gy + 1.4 * s, X + 3.9 * s, gy + 2.0 * s, GD)
    em.rect(X - 1.1 * s, gy + 2.0 * s, X + 1.1 * s, gy + 5.6 * s, CY_M)
    em.rect(X + 0.4 * s, gy + 2.0 * s, X + 1.1 * s, gy + 5.6 * s, CY_D)
    em.rect(X - 1.1 * s, gy + 3.0 * s, X + 1.1 * s, gy + 3.9 * s, GOLD)
    em.circle(X, gy + 6.4 * s, 1.8 * s, GOLD)
    fx.line([(X - 0.5 * s, top + 2.2 * s), (X - 0.45 * s, gy - 1.8 * s)], WHITE, 1)
    fx.px(X - 0.6 * s, gy + 5.8 * s, GOLD_H)
    _star4(fx, cx - 8.8 * s, cy - 8.4 * s, 2.0 * s, WHITE, WHITE)
    if rich:
        _star4(fx, cx + 10.6 * s, cy - 7.0 * s, 2.0 * s, sh(col, 0.5), WHITE)
        _star4(fx, cx - 11.0 * s, cy + 6.6 * s, 1.5 * s, sh(col, 0.4), WHITE)


def em_moon_eclipse(em, fx, cx, cy, s, rich=False):
    R = 8.4 * s
    em.circle(cx, cy, R + 2.3 * s, rgb("#ffb648"))
    em.circle(cx, cy, R + 1.5 * s, GOLD_L)
    em.circle(cx, cy, R + 0.7 * s, rgb("#c2321e"))
    em.circle(cx, cy, R, rgb("#171333"))
    em.circle(cx - 0.6 * s, cy - 0.5 * s, R * 0.72, rgb("#241a44"))
    for i in range(8):
        a = math.radians(i * 45 + 22.5)
        r0, r1 = R + 2.7 * s, R + (4.6 if i % 2 == 0 else 3.7) * s
        em.line([(cx + math.cos(a) * r0, cy + math.sin(a) * r0), (cx + math.cos(a) * r1, cy + math.sin(a) * r1)], GOLD_L if i % 2 == 0 else GOLD, 1)
    arcs_crescent(em, cx - 1.4 * s, cy + 0.4 * s, 3.6 * s, 45, 315, 3.2 * s * 2.0, sh(GOLD, -0.35), GOLD, GOLD_L, n=24, power=0.5)
    em.circle(cx - 5.2 * s, cy - 4.6 * s, 1.4 * s, rgb("#ffe9c0"))
    fx.px(cx - 5.8 * s, cy - 5.2 * s, WHITE)
    _star4(fx, cx - 10.0 * s, cy - 8.6 * s, 2.0 * s, WHITE, WHITE)
    if rich:
        _star4(fx, cx + 10.6 * s, cy - 7.4 * s, 1.8 * s, GOLD_H, WHITE)
        _star4(fx, cx + 9.6 * s, cy + 8.0 * s, 1.4 * s, GOLD_L, WHITE)
        _star4(fx, cx - 10.4 * s, cy + 7.6 * s, 1.4 * s, GOLD_L, WHITE)


def em_pear_rain(em, fx, cx, cy, s, rich=False):
    col = C_W["pear_rain"]
    body = rgb("#dff3e2")
    tip = rgb("#ffffff")
    bx, by = cx - 7.4 * s, cy + 3.4 * s
    for ang, ln in ((-34, 18.6), (2, 19.8), (36, 17.4)):
        _needle(em, bx, by, ang, ln, s, body, tip)
    for i in range(5):
        a = math.radians(i * 72 - 90)
        em.circle(bx + math.cos(a) * 2.7 * s, by + math.sin(a) * 2.7 * s, 2.3 * s, sh(col, 0.35))
    em.circle(bx, by, 2.0 * s, sh(col, -0.15))
    em.circle(bx, by, 1.25 * s, GOLD)
    fx.px(bx, by, GOLD_H)
    fx.px(bx - 1.4 * s, by - 1.6 * s, WHITE)
    if rich:
        for px_, py_, ang, ln in ((8.4, -8.4, 30, 4.0), (-2.4, -10.2, -20, 3.2), (10.6, 7.4, -35, 3.6), (-10.0, 8.8, 15, 3.4)):
            petal(fx, cx + px_ * s, cy + py_ * s, ln * s, 2.4 * s, ang, sh(col, 0.5))


def em_pear_storm(em, fx, cx, cy, s, rich=False):
    col = C_W["pear_storm"]
    body = rgb("#e4f6c8")
    tip = rgb("#ffffff")
    arcs_crescent(em, cx, cy, 8.4 * s, 200, 332, 2.0 * s, sh(col, -0.4), col, sh(col, 0.6), n=28, power=0.5)
    arcs_crescent(em, cx, cy, 8.4 * s, 20, 152, 2.0 * s, sh(col, -0.4), col, sh(col, 0.6), n=28, power=0.5)
    for i, (ang, ln) in enumerate(((0, 9.6), (40, 10.8), (80, 9.4), (120, 10.4), (160, 9.6), (200, 10.8), (240, 9.4), (280, 10.6), (320, 9.8))):
        a = math.radians(ang)
        _needle(em, cx + math.cos(a) * 3.0 * s, cy + math.sin(a) * 3.0 * s, ang, ln, s, body, tip)
    em.circle(cx, cy, 3.3 * s, sh(col, 0.4))
    em.circle(cx, cy, 2.1 * s, GOLD_L)
    fx.px(cx - 0.6 * s, cy - 0.6 * s, WHITE)
    if rich:
        for dx, dy in ((-15, -11), (15, 9), (-13, 11), (13, -12)):
            petal(fx, cx + dx * s, cy + dy * s, 3.8 * s, 2.2 * s, dx * 5, sh(col, 0.55))


def em_moon_ring(em, fx, cx, cy, s, rich=False):
    col = C_W["moon_ring"]
    arcs_crescent(em, cx, cy, 10.4 * s, 196, 348, 2.4 * s, sh(col, -0.45), sh(col, -0.15), sh(col, 0.25), n=30, power=0.45, ry_ratio=0.68)
    arcs_crescent(em, cx, cy, 10.4 * s, 16, 152, 2.4 * s, sh(col, -0.45), sh(col, -0.15), sh(col, 0.25), n=30, power=0.45, ry_ratio=0.68)
    arcs_crescent(em, cx, cy, 5.8 * s, 0, 360, 2.0 * s, sh(col, -0.45), col, sh(col, 0.62), n=40, power=0.3)
    for ang in (20, 110, 200, 290):
        a = math.radians(ang)
        px_, py_ = cx + math.cos(a) * 10.4 * s, cy + math.sin(a) * 7.07 * s
        em.circle(px_, py_, 2.2 * s, GOLD)
        em.circle(px_ - 0.3 * s, py_ - 0.3 * s, 1.4 * s, GOLD_L)
        fx.px(px_ - 0.7 * s, py_ - 0.7 * s, GOLD_H)
    arcs_crescent(em, cx, cy, 2.6 * s, -100, 150, 6.0 * s, sh(col, -0.3), sh(col, 0.45), rgb("#f4fffd"), n=24, power=0.5)
    _star4(fx, cx + 8.0 * s, cy - 5.4 * s, 1.8 * s, WHITE, WHITE)
    if rich:
        _star4(fx, cx - 9.6 * s, cy + 6.0 * s, 1.8 * s, sh(col, 0.5), WHITE)
        _star4(fx, cx + 3.4 * s, cy - 9.6 * s, 1.4 * s, sh(col, 0.5), WHITE)


def em_moon_singularity(em, fx, cx, cy, s, rich=False):
    col = C_W["moon_singularity"]

    def orbit(rx, ry, rot, c, width):
        a = math.radians(rot)
        ca, sa = math.cos(a), math.sin(a)
        pts = []
        for i in range(37):
            t = 2 * math.pi * i / 36
            ox, oy = math.cos(t) * rx * s, math.sin(t) * ry * s
            pts.append((cx + ox * ca - oy * sa, cy + ox * sa + oy * ca))
        em.line(pts, c, width)

    orbit(11.4, 4.4, -26, sh(col, -0.55), _w(s, 1.25))
    orbit(10.8, 3.8, 30, sh(col, -0.35), _w(s, 1.2))
    orbit(9.2, 3.4, 88, sh(col, -0.15), _w(s, 1.1))
    em.circle(cx, cy, 4.6 * s, sh(col, -0.4))
    em.circle(cx, cy, 3.9 * s, col)
    em.circle(cx, cy, 2.8 * s, rgb("#eaffff"))
    em.circle(cx - 0.4 * s, cy - 0.4 * s, 1.6 * s, WHITE)
    for ang, rx, ry, rot in ((28, 11.4, 4.4, -26), (150, 10.8, 3.8, 30), (255, 9.2, 3.4, 88)):
        a = math.radians(rot)
        t = math.radians(ang)
        ox, oy = math.cos(t) * rx * s, math.sin(t) * ry * s
        px_, py_ = cx + ox * math.cos(a) - oy * math.sin(a), cy + ox * math.sin(a) + oy * math.cos(a)
        em.circle(px_, py_, 1.6 * s, GOLD_L)
        fx.px(px_ - 0.4 * s, py_ - 0.4 * s, GOLD_H)
    _star4(fx, cx + 9.6 * s, cy - 9.4 * s, 2.0 * s, WHITE, WHITE)
    if rich:
        _star4(fx, cx - 10.6 * s, cy + 8.0 * s, 1.8 * s, sh(col, 0.5), WHITE)
        _star4(fx, cx - 11.0 * s, cy - 7.6 * s, 1.4 * s, sh(col, 0.5), WHITE)
        _star4(fx, cx + 10.0 * s, cy + 8.6 * s, 1.4 * s, sh(col, 0.5), WHITE)


def em_gourd_venom(em, fx, cx, cy, s, rich=False):
    col = C_W["gourd_venom"]
    bx, by = cx, cy + 2.2 * s
    em.circle(bx, by, 7.4 * s, sh(col, -0.34))
    em.circle(bx - 0.5 * s, by + 0.3 * s, 6.4 * s, col)
    em.circle(bx - 1.8 * s, by - 1.6 * s, 2.9 * s, sh(col, 0.28))
    em.circle(bx - 2.5 * s, by - 2.3 * s, 1.3 * s, sh(col, 0.62))
    em.circle(cx, cy - 4.8 * s, 4.6 * s, sh(col, -0.34))
    em.circle(cx - 0.4 * s, cy - 5.0 * s, 3.9 * s, col)
    em.circle(cx - 1.3 * s, cy - 6.1 * s, 1.7 * s, sh(col, 0.3))
    em.circle(cx - 1.7 * s, cy - 6.5 * s, 0.8 * s, sh(col, 0.65))
    em.circle(bx, by + 0.8 * s, 2.7 * s, sh(col, -0.5))
    em.circle(bx, by + 0.8 * s, 1.8 * s, sh(col, 0.38))
    em.rrect(cx - 1.9 * s, cy - 10.4 * s, cx + 1.9 * s, cy - 8.4 * s, _w(s, 0.5), WD)
    em.rrect(cx - 2.5 * s, cy - 11.6 * s, cx + 2.5 * s, cy - 10.0 * s, _w(s, 0.5), WH)
    em.rect(cx - 2.2 * s, cy - 11.6 * s, cx + 2.2 * s, cy - 11.0 * s, WX)
    em.rect(cx - 3.4 * s, cy - 1.5 * s, cx + 3.4 * s, cy - 0.3 * s, RL)
    em.rect(cx - 3.4 * s, cy - 1.5 * s, cx + 3.4 * s, cy - 1.0 * s, RH)
    em.circle(cx + 3.7 * s, cy - 0.9 * s, 1.3 * s, R)
    em.line([(cx + 4.0 * s, cy + 0.2 * s), (cx + 5.4 * s, cy + 3.2 * s), (cx + 4.6 * s, cy + 5.0 * s)], RL, _w(s, 0.85))
    petal(em, cx - 4.8 * s, cy - 9.2 * s, 7.4 * s, 3.4 * s, -152, rgb("#6fae4c"))
    petal(fx, cx - 4.6 * s, cy - 9.3 * s, 4.8 * s, 1.5 * s, -152, rgb("#a8d878"))
    _star4(fx, cx - 3.0 * s, cy - 8.2 * s, 1.4 * s, sh(col, 0.6), WHITE)
    if rich:
        for dx, dy, r in ((8.6, -6.0, 1.5), (10.2, -0.8, 1.1), (8.2, 4.6, 1.6), (10.4, 8.0, 1.0)):
            em.circle(cx + dx * s, cy + dy * s, r * s, sh(col, 0.4))
            fx.px(cx + (dx - 0.5) * s, cy + (dy - 0.5) * s, sh(col, 0.85))


def em_thunder_seal(em, fx, cx, cy, s, rich=False):
    col = C_W["thunder_seal"]
    em.rrect(cx - 5.8 * s, cy - 10.8 * s, cx + 5.8 * s, cy + 10.8 * s, _w(s, 1.6), GOLD)
    em.rrect(cx - 4.7 * s, cy - 9.7 * s, cx + 4.7 * s, cy + 9.7 * s, _w(s, 1.1), GD)
    em.rrect(cx - 4.1 * s, cy - 9.1 * s, cx + 4.1 * s, cy + 9.1 * s, _w(s, 0.8), rgb("#2a1f4a"))
    em.rrect(cx - 4.1 * s, cy - 9.1 * s, cx + 4.1 * s, cy - 5.0 * s, _w(s, 0.5), rgb("#3c2c68"))
    bolt = [(-0.8, -8.0), (3.4, -8.0), (0.6, -1.6), (3.6, -1.6), (-2.8, 8.6), (-0.2, 0.8), (-3.8, 0.8), (-1.2, -4.2)]
    em.poly(_tp(cx, cy, s, bolt), EY_H)
    em.poly(_tp(cx, cy, s, [(-0.2, -6.6), (1.6, -6.6), (0.2, -2.6), (1.6, -2.6), (-0.8, 4.4), (-0.2, -0.2), (-1.6, -0.2), (-0.8, -3.0)]), WHITE)
    for gx_, gy_ in ((-3.2, -8.2), (3.2, -8.2), (-3.2, 8.2), (3.2, 8.2)):
        fx.px(cx + gx_ * s, cy + gy_ * s, GOLD_H)
    _star4(fx, cx + 8.8 * s, cy - 8.6 * s, 2.0 * s, EY_H, WHITE)
    if rich:
        _star4(fx, cx - 9.0 * s, cy + 7.8 * s, 2.0 * s, EY_H, WHITE)
        _star4(fx, cx - 8.6 * s, cy - 8.4 * s, 1.4 * s, col, WHITE)
        _star4(fx, cx + 8.8 * s, cy + 8.2 * s, 1.4 * s, col, WHITE)
        for dx, dy in ((-9.6, 1.4), (9.4, -1.0), (0.0, -12.6)):
            fx.px(cx + dx * s, cy + dy * s, GOLD_H)


def em_thunder_punish(em, fx, cx, cy, s, rich=False):
    col = C_W["thunder_punish"]
    arcs_crescent(em, cx, cy - 1.0 * s, 11.0 * s, 190, 350, 2.2 * s, GD, GOLD, GOLD_L, n=30, power=0.5, ry_ratio=0.82)
    arcs_crescent(em, cx, cy - 1.0 * s, 11.0 * s, 10, 170, 2.2 * s, GD, GOLD, GOLD_L, n=30, power=0.5, ry_ratio=0.82)
    raw = [(-0.5, 0.0), (2.2, 0.0), (0.4, 4.0), (2.7, 4.0), (-1.9, 11.4), (-0.2, 5.6), (-2.8, 5.6), (-0.9, 1.8)]

    def bolt(ox_, oy_, fs, ang):
        a = math.radians(ang)
        ca, sa = math.cos(a), math.sin(a)
        pts = [(ox_ + (x * ca - y * sa) * fs * s, oy_ + (x * sa + y * ca) * fs * s) for x, y in raw]
        em.poly(pts, EY_H)
        return pts

    bolt(cx - 5.0 * s, cy - 1.4 * s, 0.92, -16)
    bolt(cx + 5.2 * s, cy - 1.4 * s, 0.92, 16)
    bolt(cx + 0.2 * s, cy - 0.8 * s, 1.22, 3)
    em.circle(cx, cy - 5.6 * s, 4.6 * s, rgb("#4a3a86"))
    em.circle(cx - 4.2 * s, cy - 4.4 * s, 3.3 * s, rgb("#5a48a0"))
    em.circle(cx + 4.2 * s, cy - 4.6 * s, 3.1 * s, rgb("#5a48a0"))
    em.circle(cx - 1.6 * s, cy - 7.0 * s, 2.3 * s, rgb("#8a76d6"))
    em.circle(cx - 2.2 * s, cy - 7.4 * s, 1.1 * s, VH)
    fx.line([(cx - 0.2 * s, cy - 1.8 * s), (cx + 0.4 * s, cy + 1.0 * s)], WHITE, 1)
    fx.line([(cx - 0.4 * s, cy + 3.8 * s), (cx - 1.6 * s, cy + 7.6 * s)], WHITE, 1)
    fx.line([(cx - 5.6 * s, cy + 0.6 * s), (cx - 6.2 * s, cy + 2.6 * s)], WHITE, 1)
    fx.line([(cx + 5.6 * s, cy + 0.8 * s), (cx + 6.2 * s, cy + 2.8 * s)], WHITE, 1)
    _star4(fx, cx - 9.6 * s, cy - 7.4 * s, 1.9 * s, EY_H, WHITE)
    if rich:
        _star4(fx, cx + 9.8 * s, cy - 7.0 * s, 1.9 * s, EY_H, WHITE)
        _star4(fx, cx - 8.0 * s, cy + 6.4 * s, 1.4 * s, col, WHITE)
        _star4(fx, cx + 8.4 * s, cy + 6.0 * s, 1.4 * s, col, WHITE)


def em_flame_talisman(em, fx, cx, cy, s, rich=False):
    fo, fm, fc = rgb("#d93a1e"), rgb("#ff8a2a"), rgb("#ffe27a")
    _flame(em, cx - 6.4 * s, cy + 8.4 * s, 4.2 * s, 12.6 * s, -0.55, fo, fm, fc)
    _flame(em, cx + 6.6 * s, cy + 8.6 * s, 4.4 * s, 13.4 * s, 0.55, fo, fm, fc)
    _flame(em, cx + 0.2 * s, cy - 8.6 * s, 3.2 * s, 5.2 * s, 0.2, fo, fm, fc)
    y0 = cy - 8.8 * s
    h = 17.8 * s
    em.rrect(cx - 5.6 * s, y0 - 1.4 * s, cx + 5.6 * s, y0 + h + 1.4 * s, _w(s, 0.9), rgb("#b8241e"))
    em.rrect(cx - 4.4 * s, y0, cx + 4.4 * s, y0 + h, _w(s, 0.5), rgb("#ffdf8a"))
    em.rect(cx - 4.0 * s, y0 + 0.8 * s, cx - 2.6 * s, y0 + h - 0.8 * s, rgb("#fff2c0"))
    em.rect(cx + 3.2 * s, y0 + 0.8 * s, cx + 4.0 * s, y0 + h - 0.8 * s, rgb("#e8b65c"))
    rk = R
    rw = _w(s, 0.95)
    em.line([(cx + 0.4 * s, y0 + 1.6 * s), (cx - 1.4 * s, y0 + 4.0 * s), (cx + 1.4 * s, y0 + 6.4 * s), (cx - 1.4 * s, y0 + 8.8 * s), (cx + 1.2 * s, y0 + 11.6 * s), (cx - 0.4 * s, y0 + 14.2 * s), (cx + 0.4 * s, y0 + 16.2 * s)], rk, rw)
    em.line([(cx - 1.8 * s, y0 + 2.6 * s), (cx + 2.4 * s, y0 + 2.6 * s)], rk, rw)
    em.line([(cx - 2.2 * s, y0 + 8.2 * s), (cx - 0.2 * s, y0 + 9.4 * s)], rk, rw)
    em.line([(cx + 2.2 * s, y0 + 11.0 * s), (cx + 0.2 * s, y0 + 12.4 * s)], rk, rw)
    em.line([(cx - 1.8 * s, y0 + 15.0 * s), (cx + 2.0 * s, y0 + 15.0 * s)], rk, rw)
    fx.px(cx - 2.0 * s, y0 + 1.2 * s, rgb("#fffbe6"))
    for dx, dy in ((-8.8, -7.4), (9.2, -5.6), (-9.6, 2.6), (9.6, 5.4), (-7.4, -1.8), (8.4, -9.4)):
        fx.px(cx + dx * s, cy + dy * s, GOLD_H if dx > 0 else fm)
    _star4(fx, cx + 8.6 * s, cy - 7.6 * s, 1.6 * s, GOLD_H, WHITE)
    if rich:
        _flame(em, cx - 8.8 * s, cy + 4.0 * s, 2.2 * s, 5.6 * s, -0.4, fo, fm, None)
        _flame(em, cx + 9.0 * s, cy + 5.0 * s, 2.2 * s, 5.0 * s, 0.4, fo, fm, None)
        _star4(fx, cx - 9.6 * s, cy - 8.8 * s, 1.6 * s, GOLD_H, WHITE)
        _star4(fx, cx + 10.0 * s, cy + 8.6 * s, 1.4 * s, fm, WHITE)


def em_sun_blaze(em, fx, cx, cy, s, rich=False):
    col = C_W["sun_blaze"]
    for i in range(12):
        a = math.radians(i * 30 + 15)
        r0, r1 = 7.6, (12.4 if i % 2 == 0 else 10.4)
        w = 0.15 if i % 2 == 0 else 0.18
        p0 = (cx + math.cos(a - w) * r0 * s, cy + math.sin(a - w) * r0 * s)
        p1 = (cx + math.cos(a) * r1 * s, cy + math.sin(a) * r1 * s)
        p2 = (cx + math.cos(a + w) * r0 * s, cy + math.sin(a + w) * r0 * s)
        em.poly([p0, p1, p2], rgb("#ff7a28") if i % 2 == 0 else rgb("#ffae3e"))
    em.circle(cx, cy, 8.0 * s, rgb("#e8561e"))
    em.circle(cx, cy, 7.2 * s, rgb("#ff8f2e"))
    em.circle(cx, cy, 6.2 * s, rgb("#ffbe4a"))
    em.circle(cx - 0.4 * s, cy - 0.4 * s, 4.6 * s, rgb("#ffe07a"))
    em.circle(cx - 0.8 * s, cy - 0.8 * s, 3.0 * s, rgb("#fff6c8"))
    em.rrect(cx - 4.6 * s, cy - 7.4 * s, cx + 4.6 * s, cy + 7.4 * s, _w(s, 0.8), rgb("#b8241e"))
    em.rrect(cx - 3.5 * s, cy - 6.2 * s, cx + 3.5 * s, cy + 6.2 * s, _w(s, 0.5), rgb("#ffe9a6"))
    em.rect(cx - 3.1 * s, cy - 5.6 * s, cx - 2.1 * s, cy + 5.6 * s, rgb("#fffbe6"))
    rk = rgb("#c22a1c")
    rw = _w(s, 0.95)
    em.line([(cx + 0.2 * s, cy - 4.8 * s), (cx - 1.2 * s, cy - 2.6 * s), (cx + 1.2 * s, cy - 0.4 * s), (cx - 1.2 * s, cy + 1.8 * s), (cx + 0.8 * s, cy + 4.6 * s)], rk, rw)
    em.line([(cx - 1.6 * s, cy - 4.4 * s), (cx + 1.8 * s, cy - 4.4 * s)], rk, rw)
    em.line([(cx - 1.8 * s, cy + 2.4 * s), (cx - 0.2 * s, cy + 3.4 * s)], rk, rw)
    em.line([(cx - 1.6 * s, cy + 5.2 * s), (cx + 1.8 * s, cy + 5.2 * s)], rk, rw)
    fx.px(cx - 1.8 * s, cy - 5.4 * s, WHITE)
    _star4(fx, cx - 8.8 * s, cy - 7.8 * s, 1.9 * s, WHITE, WHITE)
    if rich:
        _star4(fx, cx + 9.4 * s, cy + 6.8 * s, 2.0 * s, GOLD_H, WHITE)
        _star4(fx, cx + 7.8 * s, cy - 8.6 * s, 1.4 * s, GOLD_L, WHITE)
        _star4(fx, cx - 8.6 * s, cy + 8.2 * s, 1.4 * s, GOLD_L, WHITE)


def em_bamboo_swords(em, fx, cx, cy, s, rich=False):
    col = C_W["bamboo_swords"]
    ox, oy = cx - 9.2 * s, cy + 7.6 * s
    ang = math.radians(-38)
    ca, sa = math.cos(ang), math.sin(ang)

    def T(u, v):
        return (ox + (u * ca - v * sa) * s, oy + (u * sa + v * ca) * s)

    light = sh(col, 0.34)
    em.poly([T(5.2, -1.9), T(15.2, -1.75), T(19.4, -1.2), T(24.2, 0), T(19.4, 1.25), T(15.2, 1.85), T(5.2, 1.95)], light)
    em.poly([T(5.2, 0.25), T(15.2, 0.2), T(19.4, 0.2), T(24.2, 0), T(19.4, 1.25), T(15.2, 1.85), T(5.2, 1.95)], col)
    em.poly([T(6.0, -1.75), T(15.0, -1.6), T(19.0, -1.05), T(23.2, -0.1), T(18.8, -0.5), T(15.0, -0.8), T(6.0, -0.95)], sh(col, 0.68))
    em.line([T(10.8, -2.0), T(10.8, 2.05)], sh(col, -0.5), _w(s, 0.9))
    em.line([T(16.6, -1.95), T(16.6, 1.95)], sh(col, -0.5), _w(s, 0.9))
    em.line([T(10.8, -2.0), T(10.8, 0.0)], sh(col, 0.1), 1)
    g_lo = [(3.8, -3.7), (5.6, -3.7), (6.0, -3.0), (6.0, 3.0), (5.6, 3.7), (3.8, 3.7), (3.4, 3.0), (3.4, -3.0)]
    em.poly([T(*p) for p in g_lo], GOLD)
    em.poly([T(*p) for p in [(5.0, 1.0), (6.0, 1.4), (6.0, 3.0), (5.6, 3.7), (3.8, 3.7), (3.4, 3.0), (3.4, 1.4)]], GD)
    em.line([T(4.2, -2.8), T(5.2, -2.8)], GOLD_H, 1)
    em.poly([T(0.9, -1.25), T(3.5, -1.25), T(3.5, 1.25), T(0.9, 1.25)], rgb("#1c514c"))
    for uu in (1.5, 2.4, 3.2):
        em.line([T(uu, -1.3), T(uu, 1.3)], GOLD, _w(s, 0.8))
    em.circle(*T(0.1, 0.0), 1.8 * s, GOLD)
    em.circle(*T(-0.2, -0.3), 1.0 * s, GOLD_H)
    petal(em, *T(6.8, 3.8), 5.0 * s, 2.4 * s, 28, rgb("#6fae4c"), rgb("#a8d878"))
    petal(em, *T(7.6, -3.8), 4.4 * s, 2.2 * s, -52, rgb("#5c9a48"), rgb("#9fd074"))
    fx.line([T(7.0, -1.55), T(14.6, -1.42)], WHITE, 1)
    _star4(fx, *T(23.4, 0.0), 2.0 * s, WHITE, WHITE)
    if rich:
        for dx, dy, ang2, ln in ((9.4, -9.0, -30, 3.6), (-9.8, -6.8, 20, 3.2), (8.6, 9.4, 40, 3.2), (-10.0, 6.4, -40, 2.8)):
            petal(fx, cx + dx * s, cy + dy * s, ln * s, 2.0 * s, ang2, sh(col, 0.55))


def em_bamboo_domain(em, fx, cx, cy, s, rich=False):
    col = C_W["bamboo_domain"]
    arcs_crescent(em, cx, cy, 10.0 * s, 196, 346, 2.2 * s, sh(col, -0.42), sh(col, -0.05), sh(col, 0.42), n=30, power=0.42, ry_ratio=0.86)
    arcs_crescent(em, cx, cy, 10.0 * s, 16, 150, 2.2 * s, sh(col, -0.42), sh(col, -0.05), sh(col, 0.42), n=30, power=0.42, ry_ratio=0.86)
    for ang in (42, 132, 222, 312):
        a = math.radians(ang)
        _mini_sword(em, cx + math.cos(a) * 2.6 * s, cy + math.sin(a) * 2.6 * s, ang, 9.2, s, col)
    em.circle(cx, cy, 3.6 * s, sh(col, -0.35))
    em.circle(cx, cy, 2.8 * s, col)
    em.circle(cx, cy, 1.8 * s, rgb("#f2fff5"))
    fx.px(cx - 0.6 * s, cy - 0.6 * s, WHITE)
    for ang in (42, 132, 222, 312):
        a = math.radians(ang)
        _star4(fx, cx + math.cos(a) * 12.0 * s, cy + math.sin(a) * 12.0 * s, 1.5 * s, WHITE, WHITE)
    if rich:
        for dx, dy, ang2, ln in ((-11.6, -8.8, 15, 3.6), (11.8, 8.6, -25, 3.4), (11.4, -9.2, 60, 3.0), (-11.4, 9.0, -70, 3.0)):
            petal(fx, cx + dx * s, cy + dy * s, ln * s, 2.0 * s, ang2, sh(col, 0.55))


def _mini_sword(em, ox, oy, ang_deg, ln, s, col):
    a = math.radians(ang_deg)
    ca, sa = math.cos(a), math.sin(a)

    def T(u, v):
        return (ox + (u * ca - v * sa) * s, oy + (u * sa + v * ca) * s)

    wdt = ln * 0.085 + 0.55
    em.poly([T(ln * 0.24, -wdt), T(ln * 0.80, -wdt * 0.8), T(ln, 0), T(ln * 0.80, wdt), T(ln * 0.24, wdt)], sh(col, 0.32))
    em.poly([T(ln * 0.24, 0), T(ln * 0.84, 0), T(ln, 0), T(ln * 0.80, wdt), T(ln * 0.24, wdt)], col)
    em.line([T(ln * 0.50, -wdt * 1.0), T(ln * 0.50, wdt * 1.0)], sh(col, -0.45), 1)
    em.line([T(ln * 0.68, -wdt * 0.92), T(ln * 0.68, wdt * 0.92)], sh(col, -0.45), 1)
    em.poly([T(ln * 0.16, -wdt * 1.9), T(ln * 0.25, -wdt * 1.9), T(ln * 0.25, wdt * 1.9), T(ln * 0.16, wdt * 1.9)], GOLD)
    em.poly([T(0.0, -wdt * 0.62), T(ln * 0.16, -wdt * 0.62), T(ln * 0.16, wdt * 0.62), T(0.0, wdt * 0.62)], rgb("#2a5a48"))
    em.circle(*T(0.0, 0.0), wdt * 0.95, GOLD)
    em.line([T(ln * 0.30, -wdt * 0.45), T(ln * 0.74, -wdt * 0.32)], sh(col, 0.75), 1)


def em_peach_boomerang(em, fx, cx, cy, s, rich=False):
    col = C_W["peach_boomerang"]
    arcs_crescent(em, cx, cy, 10.0 * s, 196, 332, 2.2 * s, sh(col, -0.35), col, sh(col, 0.58), n=26, power=0.5)
    arcs_crescent(em, cx, cy, 10.0 * s, 16, 152, 2.2 * s, sh(col, -0.35), col, sh(col, 0.58), n=26, power=0.5)
    for i in range(6):
        ang = i * 60 + 18
        a = math.radians(ang)
        px_ = cx + math.cos(a) * 4.4 * s
        py_ = cy + math.sin(a) * 4.4 * s
        petal(em, px_, py_, 8.8 * s, 4.8 * s, ang + 62, sh(col, 0.3 if i % 2 == 0 else 0.02), sh(col, 0.72))
    em.circle(cx, cy, 3.8 * s, sh(col, -0.35))
    em.circle(cx, cy, 2.9 * s, PK_L)
    em.circle(cx, cy, 1.9 * s, rgb("#fff0f5"))
    em.circle(cx, cy, 1.0 * s, GOLD)
    fx.px(cx - 0.4 * s, cy - 0.4 * s, GOLD_H)
    _star4(fx, cx + 8.8 * s, cy - 7.8 * s, 1.9 * s, WHITE, WHITE)
    if rich:
        for dx, dy, rot in ((11.6, 7.6, 30), (-11.8, -7.0, -20), (-10.8, 8.2, 140), (10.8, -8.8, 200)):
            petal(fx, cx + dx * s, cy + dy * s, 3.8 * s, 2.2 * s, rot, PK_H, WHITE)


def em_blossom_gale(em, fx, cx, cy, s, rich=False):
    col = C_W["blossom_gale"]
    for k in range(3):
        rot = k * 120 + 8
        arcs_crescent(em, cx, cy, 8.8 * s, rot, rot + 108, 2.6 * s, PK_M, PK, PK_L, n=24, power=0.62)
    for i in range(10):
        ang = i * 36 + 15
        r = 3.0 + (i % 5) * 1.75
        a = math.radians(ang)
        px_ = cx + math.cos(a) * r * s
        py_ = cy + math.sin(a) * r * s
        c = PK_H if i % 2 == 0 else (sh(col, 0.12) if i % 3 else sh(col, -0.12))
        petal(em, px_, py_, (5.8 - (i % 3) * 0.7) * s, 2.9 * s, ang + 55, c, WHITE if i % 2 == 0 else None)
    em.circle(cx, cy, 3.0 * s, sh(col, -0.32))
    em.circle(cx, cy, 2.2 * s, col)
    em.circle(cx, cy, 1.3 * s, WHITE)
    fx.px(cx - 0.4 * s, cy - 0.4 * s, GOLD_H)
    _star4(fx, cx + 9.6 * s, cy - 8.8 * s, 1.8 * s, WHITE, WHITE)
    if rich:
        for dx, dy, rot in ((11.8, 8.4, 40), (-12.0, -8.4, 210), (-11.6, 7.6, 120), (11.0, -9.4, 300)):
            petal(fx, cx + dx * s, cy + dy * s, 3.8 * s, 2.2 * s, rot, PK_H, WHITE)


def em_venom_abyss(em, fx, cx, cy, s, rich=False):
    col = C_W["venom_abyss"]
    # miasma pool
    em.ell(cx + 2.6 * s, cy + 10.2 * s, 9.2 * s, 3.3 * s, sh(col, -0.52))
    em.ell(cx + 2.6 * s, cy + 9.9 * s, 8.2 * s, 2.5 * s, sh(col, -0.2))
    em.ell(cx + 2.0 * s, cy + 9.6 * s, 5.4 * s, 1.4 * s, sh(col, 0.28))
    # big tilted gourd on the left
    gx, gy = cx - 3.6 * s, cy + 0.6 * s
    em.circle(gx, gy + 0.4 * s, 7.4 * s, sh(col, -0.34))
    em.circle(gx - 0.5 * s, gy + 0.7 * s, 6.4 * s, col)
    em.circle(gx - 1.8 * s, gy - 1.2 * s, 2.9 * s, sh(col, 0.28))
    em.circle(gx - 2.5 * s, gy - 1.9 * s, 1.3 * s, sh(col, 0.62))
    em.circle(gx - 0.8 * s, gy - 5.6 * s, 4.7 * s, sh(col, -0.34))
    em.circle(gx - 1.2 * s, gy - 5.8 * s, 4.0 * s, col)
    em.circle(gx - 2.1 * s, gy - 6.9 * s, 1.7 * s, sh(col, 0.32))
    em.circle(gx - 2.5 * s, gy - 7.3 * s, 0.8 * s, sh(col, 0.65))
    em.circle(gx, gy + 1.2 * s, 2.7 * s, sh(col, -0.5))
    em.circle(gx, gy + 1.2 * s, 1.8 * s, sh(col, 0.4))
    em.rrect(gx - 2.0 * s, gy - 11.2 * s, gx + 2.0 * s, gy - 9.2 * s, _w(s, 0.5), WD)
    em.rrect(gx - 2.6 * s, gy - 12.4 * s, gx + 2.6 * s, gy - 10.8 * s, _w(s, 0.5), WH)
    em.rect(gx - 2.3 * s, gy - 12.4 * s, gx + 2.3 * s, gy - 11.8 * s, WX)
    em.rect(gx - 3.4 * s, gy - 2.4 * s, gx + 3.4 * s, gy - 1.2 * s, RL)
    em.rect(gx - 3.4 * s, gy - 2.4 * s, gx + 3.4 * s, gy - 1.9 * s, RH)
    em.circle(gx + 3.7 * s, gy - 1.8 * s, 1.3 * s, R)
    petal(em, gx - 4.8 * s, gy - 10.0 * s, 7.0 * s, 3.2 * s, -150, rgb("#5c9a48"), rgb("#9fd074"))
    # pouring stream from the flying cork / mouth to the pool
    pts = []
    for i in range(13):
        t = i / 12.0
        u = 1 - t
        px_ = u * u * (gx + 2.4 * s) + 2 * u * t * (cx + 7.4 * s) + t * t * (cx + 7.8 * s)
        py_ = u * u * (gy - 12.2 * s) + 2 * u * t * (cy - 9.8 * s) + t * t * (cy + 7.6 * s)
        pts.append((px_, py_))
    em.line(pts, sh(col, -0.42), _w(s, 2.5))
    em.line(pts, col, _w(s, 1.5))
    em.line([(p[0] - 0.5 * s, p[1]) for p in pts], sh(col, 0.55), 1)
    em.circle(gx + 3.4 * s, gy - 13.6 * s, 2.0 * s, sh(col, -0.3))
    em.circle(gx + 3.2 * s, gy - 13.8 * s, 1.3 * s, sh(col, 0.35))
    for dx, dy in ((8.8, 8.4), (1.2, 9.8), (-9.4, 9.0)):
        em.circle(cx + dx * s, cy + dy * s, 1.1 * s, sh(col, 0.45))
    fx.px(gx - 2.6 * s, gy - 7.4 * s, WHITE)
    fx.px(gx + 8.6 * s, cy - 2.6 * s + 0.0, sh(col, 0.8))
    _star4(fx, cx + 8.8 * s, cy - 7.6 * s, 1.8 * s, sh(col, 0.6), WHITE)
    if rich:
        for dx, dy, r in ((10.6, -1.4, 1.4), (11.4, 2.2, 0.9), (-10.6, 4.0, 1.3), (9.8, 6.2, 1.0)):
            em.circle(cx + dx * s, cy + dy * s, r * s, sh(col, 0.42))
            fx.px(cx + (dx - 0.5) * s, cy + (dy - 0.5) * s, sh(col, 0.88))


# ---------------------------------------------------------------------------
# Passive emblems + rest (cards only)
# ---------------------------------------------------------------------------
def em_qi_blood(em, fx, cx, cy, s, rich=False):
    arcs_crescent(em, cx, cy, 10.8 * s, 0, 360, 1.8 * s, GD, GOLD, GOLD_L, n=40, power=0.3)
    em.circle(cx, cy, 8.8 * s, rgb("#5c1618"))
    em.circle(cx - 0.5 * s, cy - 0.4 * s, 8.0 * s, rgb("#b8322a"))
    em.circle(cx - 1.3 * s, cy - 1.3 * s, 6.4 * s, rgb("#e0532f"))
    em.circle(cx - 1.9 * s, cy - 1.9 * s, 4.5 * s, rgb("#ff8a4a"))
    _flame(em, cx + 0.3 * s, cy + 5.4 * s, 3.6 * s, 10.6 * s, 0.16, rgb("#ffb04a"), rgb("#ffe07a"), rgb("#fffbe6"))
    em.circle(cx - 4.2 * s, cy - 4.8 * s, 1.8 * s, rgb("#ffe8c8"))
    fx.px(cx - 4.8 * s, cy - 5.4 * s, WHITE)
    for dx, dy in ((9.8, -8.0), (-10.4, -5.8), (8.6, 8.6), (-9.0, 8.8)):
        x, y = cx + dx * s, cy + dy * s
        r = _w(s, 1.0)
        fx.line([(x - r, y), (x + r, y)], GOLD_H, 1)
        fx.line([(x, y - r), (x, y + r)], GOLD_H, 1)
    if rich:
        _star4(fx, cx + 10.2 * s, cy - 6.6 * s, 1.6 * s, GOLD_H, WHITE)
        _star4(fx, cx - 10.4 * s, cy + 6.8 * s, 1.4 * s, GOLD_H, WHITE)
        _star4(fx, cx + 8.6 * s, cy - 9.6 * s, 1.3 * s, GOLD_L, WHITE)


def em_light_step(em, fx, cx, cy, s, rich=False):
    col = C_W["light_step"]
    arcs_crescent(em, cx - 3.2 * s, cy - 2.6 * s, 4.2 * s, 55, 300, 9.0 * s, sh(col, -0.5), col, rgb("#f4fdff"), n=32, power=0.5)
    em.ell(cx + 1.8 * s, cy + 7.6 * s, 9.0 * s, 3.2 * s, sh(col, -0.2))
    em.ell(cx + 1.8 * s, cy + 7.4 * s, 8.4 * s, 2.8 * s, sh(col, 0.14))
    em.circle(cx - 2.4 * s, cy + 6.4 * s, 3.3 * s, sh(col, 0.14))
    em.circle(cx + 4.6 * s, cy + 5.6 * s, 3.9 * s, sh(col, 0.22))
    em.circle(cx + 6.8 * s, cy + 7.2 * s, 2.6 * s, sh(col, 0.32))
    em.circle(cx - 1.4 * s, cy + 4.6 * s, 2.1 * s, sh(col, 0.5))
    em.circle(cx + 4.0 * s, cy + 4.2 * s, 2.3 * s, sh(col, 0.58))
    for yy, ln, x0 in ((-6.2, 7.6, 1.2), (-3.2, 5.2, 3.4), (1.4, 6.4, 2.0)):
        fx.line([(cx + x0 * s, cy + yy * s), (cx + (x0 + ln) * s, cy + yy * s)], rgb("#f0fcff"), 1)
        fx.line([(cx + (x0 + 0.8) * s, cy + (yy + 1.2) * s), (cx + (x0 + ln * 0.66) * s, cy + (yy + 1.2) * s)], sh(col, 0.35), 1)
    em.circle(cx - 0.8 * s, cy + 4.4 * s, 1.2 * s, GOLD_L)
    em.circle(cx + 2.4 * s, cy + 3.6 * s, 1.2 * s, GOLD_L)
    _star4(fx, cx + 8.6 * s, cy - 6.2 * s, 1.9 * s, rgb("#f0fcff"), WHITE)
    if rich:
        _star4(fx, cx - 9.4 * s, cy + 8.8 * s, 1.6 * s, sh(col, 0.5), WHITE)
        _star4(fx, cx + 9.8 * s, cy + 8.0 * s, 1.4 * s, sh(col, 0.4), WHITE)
        fx.px(cx + 9.6 * s, cy - 9.4 * s, WHITE)


def em_iron_robe(em, fx, cx, cy, s, rich=False):
    col = C_W["iron_robe"]
    outer = [(-8.6, -9.4), (8.6, -9.4), (9.8, -4.0), (8.6, 3.8), (4.8, 9.0), (0.0, 11.6), (-4.8, 9.0), (-8.6, 3.8), (-9.8, -4.0)]
    em.poly(_tp(cx, cy, s, outer), GOLD)
    inner = [(-7.2, -8.0), (7.2, -8.0), (8.2, -3.4), (7.2, 3.2), (3.8, 7.6), (0.0, 9.8), (-3.8, 7.6), (-7.2, 3.2), (-8.2, -3.4)]
    em.poly(_tp(cx, cy, s, inner), sh(col, -0.12))
    leftf = [(-7.2, -8.0), (-0.8, -8.0), (-0.8, 9.2), (-3.8, 7.6), (-7.2, 3.2), (-8.2, -3.4)]
    em.poly(_tp(cx, cy, s, leftf), col)
    hi = [(-7.2, -8.0), (-4.8, -8.0), (-4.8, 5.4), (-7.2, 3.2), (-8.2, -3.4)]
    em.poly(_tp(cx, cy, s, hi), sh(col, 0.38))
    em.line(_tp(cx, cy, s, [(-6.6, -4.4), (-3.2, -4.4), (0.0, -5.6), (3.2, -4.4), (6.6, -4.4)]), sh(col, -0.55), _w(s, 0.9))
    em.rect(cx - 7.4 * s, cy + 1.6 * s, cx + 7.4 * s, cy + 2.8 * s, sh(col, -0.5))
    em.rect(cx - 7.4 * s, cy + 1.6 * s, cx + 7.4 * s, cy + 2.0 * s, sh(col, 0.2))
    em.circle(cx, cy - 1.0 * s, 3.0 * s, GD)
    em.circle(cx - 0.2 * s, cy - 1.2 * s, 2.3 * s, GOLD)
    em.circle(cx - 0.7 * s, cy - 1.8 * s, 1.2 * s, GOLD_H)
    for dx_, dy_ in ((-6.0, -7.0), (6.0, -7.0), (-5.8, 4.6), (5.8, 4.6), (-2.6, 7.4), (2.6, 7.4)):
        em.circle(cx + dx_ * s, cy + dy_ * s, 0.95 * s, GOLD_L)
    fx.line([(cx - 6.2 * s, cy - 7.0 * s), (cx - 6.0 * s, cy + 3.0 * s)], WHITE, 1)
    _star4(fx, cx + 8.8 * s, cy - 8.2 * s, 1.8 * s, WHITE, WHITE)
    if rich:
        _star4(fx, cx - 9.6 * s, cy + 8.6 * s, 1.6 * s, sh(col, 0.6), WHITE)
        _star4(fx, cx + 9.4 * s, cy + 8.0 * s, 1.4 * s, sh(col, 0.4), WHITE)


def em_keen_eye(em, fx, cx, cy, s, rich=False):
    col = C_W["keen_eye"]
    for i in range(12):
        a = math.radians(i * 30 + 15)
        r0, r1 = 10.6, (13.4 if i % 2 == 0 else 11.9)
        fx.line([(cx + math.cos(a) * r0 * s, cy + math.sin(a) * r0 * s), (cx + math.cos(a) * r1 * s, cy + math.sin(a) * r1 * s)], GOLD_L if i % 2 == 0 else GOLD, 1)

    def eye_shape(rx, ry):
        pts = []
        for i in range(25):
            th = math.pi * i / 24
            pts.append((cx - math.cos(th) * rx * s, cy - math.sin(th) * ry * s))
        for i in range(24, -1, -1):
            th = math.pi * i / 24
            pts.append((cx - math.cos(th) * rx * s, cy + math.sin(th) * ry * s))
        return pts

    em.poly(eye_shape(11.6, 6.9), GOLD)
    em.poly(eye_shape(10.6, 5.9), rgb("#fff8e0"))
    em.poly(eye_shape(9.8, 5.2), sh(col, 0.22))
    em.circle(cx, cy, 5.0 * s, GD)
    em.circle(cx - 0.2 * s, cy - 0.2 * s, 4.3 * s, GOLD)
    em.circle(cx - 0.4 * s, cy - 0.4 * s, 3.3 * s, GOLD_L)
    em.circle(cx - 0.2 * s, cy - 0.2 * s, 2.1 * s, rgb("#f6d68a"))
    em.poly(_tp(cx, cy, s, [(0, -3.9), (1.5, 0), (0, 4.3), (-1.5, 0)]), rgb("#241812"))
    em.poly(_tp(cx - 0.4 * s, cy - 0.8 * s, s, [(0, -1.6), (0.6, -0.2), (0, 1.0), (-0.6, -0.2)]), rgb("#6b4a2a"))
    fm = _w(s, 0.9)
    em.line(_tp(cx, cy - 0.4 * s, s, [(-10.2, -2.6), (-7.2, -4.6), (-3.6, -5.8), (0, -6.2)]), rgb("#7a5a22"), fm)
    em.line(_tp(cx, cy - 0.4 * s, s, [(10.2, -2.6), (7.2, -4.6), (3.6, -5.8), (0, -6.2)]), rgb("#7a5a22"), fm)
    fx.circle(cx - 2.6 * s, cy - 1.8 * s, 1.2 * s, WHITE)
    fx.px(cx + 2.6 * s, cy + 2.0 * s, rgb("#fff3c4"))
    _star4(fx, cx + 9.2 * s, cy - 8.6 * s, 1.9 * s, GOLD_H, WHITE)
    if rich:
        _star4(fx, cx - 9.6 * s, cy + 8.4 * s, 1.8 * s, GOLD_H, WHITE)
        _star4(fx, cx + 9.8 * s, cy + 8.2 * s, 1.4 * s, GOLD_L, WHITE)


def em_spirit_gather(em, fx, cx, cy, s, rich=False):
    col = C_W["spirit_gather"]
    arcs_crescent(em, cx, cy, 9.4 * s, 196, 250, 1.9 * s, sh(col, -0.3), col, sh(col, 0.65), n=16, power=0.55)
    arcs_crescent(em, cx, cy, 9.4 * s, 16, 70, 1.9 * s, sh(col, -0.3), col, sh(col, 0.65), n=16, power=0.55)
    arcs_crescent(em, cx, cy, 10.6 * s, 250, 290, 1.7 * s, sh(col, -0.3), col, sh(col, 0.65), n=16, power=0.55)
    for ang, ln in ((-62, 8.6), (-34, 10.2), (0, 11.4), (34, 10.2), (62, 8.6)):
        d = math.radians(ang + 90)
        px_ = cx + math.cos(d) * ln * 0.48 * s
        py_ = cy + math.sin(d) * ln * 0.48 * s + 1.6 * s
        petal(em, px_, py_, ln * s, 4.8 * s, ang + 90, sh(col, -0.2), sh(col, 0.35))
    for ang, ln in ((-42, 7.2), (-16, 8.2), (16, 8.2), (42, 7.2)):
        d = math.radians(ang + 90)
        px_ = cx + math.cos(d) * ln * 0.42 * s
        py_ = cy + math.sin(d) * ln * 0.42 * s + 2.4 * s
        petal(em, px_, py_, ln * s, 3.9 * s, ang + 90, sh(col, 0.26), sh(col, 0.72))
    em.circle(cx, cy - 2.6 * s, 6.9 * s, sh(col, -0.46))
    em.circle(cx - 0.3 * s, cy - 2.9 * s, 6.2 * s, sh(col, -0.06))
    em.circle(cx - 0.9 * s, cy - 3.4 * s, 5.0 * s, sh(col, 0.3))
    em.circle(cx - 1.5 * s, cy - 4.0 * s, 3.2 * s, rgb("#e8fffb"))
    fx.circle(cx - 2.6 * s, cy - 5.2 * s, 1.1 * s, WHITE)
    _star4(fx, cx + 8.8 * s, cy - 8.6 * s, 1.9 * s, rgb("#e8fffb"), WHITE)
    if rich:
        _star4(fx, cx - 9.0 * s, cy - 9.0 * s, 1.6 * s, sh(col, 0.6), WHITE)
        _star4(fx, cx + 9.4 * s, cy + 2.4 * s, 1.5 * s, sh(col, 0.5), WHITE)


def em_breath(em, fx, cx, cy, s, rich=False):
    col = C_W["breath"]
    arcs_crescent(em, cx - 6.6 * s, cy - 3.2 * s, 4.6 * s, 200, 330, 2.0 * s, sh(col, -0.3), col, sh(col, 0.7), n=20, power=0.55)
    arcs_crescent(em, cx + 6.6 * s, cy - 3.2 * s, 4.6 * s, 210, 340, 2.0 * s, sh(col, -0.3), col, sh(col, 0.7), n=20, power=0.55)
    bx, by = cx, cy + 5.4 * s
    for ang, ln in ((-140, 9.2), (-115, 10.4), (-90, 11.0), (-65, 10.4), (-40, 9.2)):
        d = math.radians(ang)
        px_ = bx + math.cos(d) * ln * 0.5 * s
        py_ = by + math.sin(d) * ln * 0.5 * s
        petal(em, px_, py_, ln * s, 4.8 * s, ang, sh(col, -0.3), sh(col, 0.2))
    for ang, ln in ((-120, 6.6), (-90, 7.2), (-60, 6.6)):
        d = math.radians(ang)
        px_ = bx + math.cos(d) * ln * 0.46 * s
        py_ = by + math.sin(d) * ln * 0.46 * s - 0.4 * s
        petal(em, px_, py_, ln * s, 4.0 * s, ang, sh(col, 0.34), sh(col, 0.9))
    em.circle(cx, cy + 0.4 * s, 3.4 * s, sh(col, -0.35))
    em.circle(cx - 0.3 * s, cy + 0.1 * s, 2.7 * s, col)
    em.circle(cx - 0.8 * s, cy - 0.5 * s, 1.5 * s, rgb("#f4ffe6"))
    _star4(fx, cx - 9.4 * s, cy - 8.8 * s, 1.7 * s, rgb("#f4ffe6"), WHITE)
    _star4(fx, cx + 9.6 * s, cy - 8.4 * s, 1.7 * s, rgb("#f4ffe6"), WHITE)
    fx.px(cx + 8.0 * s, cy - 1.6 * s, rgb("#f4ffe6"))
    if rich:
        _star4(fx, cx + 10.4 * s, cy + 6.8 * s, 1.5 * s, sh(col, 0.55), WHITE)
        _star4(fx, cx - 10.2 * s, cy + 7.0 * s, 1.5 * s, sh(col, 0.55), WHITE)


def em_swift_blade(em, fx, cx, cy, s, rich=False):
    col = C_W["swift_blade"]
    arcs_crescent(em, cx, cy, 10.4 * s, 190, 300, 2.2 * s, sh(col, -0.3), col, sh(col, 0.62), n=24, power=0.52)
    arcs_crescent(em, cx, cy, 10.4 * s, 10, 120, 2.2 * s, sh(col, -0.3), col, sh(col, 0.62), n=24, power=0.52)
    Ln = 21.0
    for ang in (-52, -128):
        a = math.radians(ang)
        ca, sa = math.cos(a), math.sin(a)
        ox, oy = cx - math.cos(a) * 10.2 * s, cy - math.sin(a) * 10.2 * s

        def T(u, v):
            return (ox + (u * ca - v * sa) * s, oy + (u * sa + v * ca) * s)

        em.poly([T(Ln * 0.26, 0), T(Ln * 0.74, -1.65), T(Ln, 0), T(Ln * 0.74, 1.65)], rgb("#f4e9ff"))
        em.poly([T(Ln * 0.26, 0), T(Ln * 0.74, 0), T(Ln, 0), T(Ln * 0.74, 1.65)], sh(col, 0.02))
        em.line([T(Ln * 0.44, -0.9), T(Ln * 0.74, -1.25)], sh(col, -0.35), 1)
        em.line([T(Ln * 0.20, -3.4), T(Ln * 0.20, 3.4)], GOLD, _w(s, 1.5))
        em.line([T(Ln * 0.20, 1.0), T(Ln * 0.20, 3.4)], GD, _w(s, 1.2))
        em.poly([T(0, -1.2), T(Ln * 0.17, -1.2), T(Ln * 0.17, 1.2), T(0, 1.2)], rgb("#3a2a5a"))
        em.line([T(Ln * 0.06, -1.2), T(Ln * 0.06, 1.2)], VL, 1)
        em.line([T(Ln * 0.12, -1.2), T(Ln * 0.12, 1.2)], VL, 1)
        em.circle(*T(0, 0), 1.8 * s, GOLD)
        fx.line([T(Ln * 0.34, -0.7), T(Ln * 0.84, -0.9)], WHITE, 1)
    _star4(fx, cx, cy - 3.2 * s, 2.2 * s, WHITE, WHITE)
    _star4(fx, cx + 9.2 * s, cy + 7.6 * s, 1.5 * s, sh(col, 0.5), WHITE)
    if rich:
        _star4(fx, cx - 9.4 * s, cy + 7.4 * s, 1.6 * s, sh(col, 0.5), WHITE)
        _star4(fx, cx + 9.6 * s, cy - 8.0 * s, 1.4 * s, VL, WHITE)


def em_lucky_star(em, fx, cx, cy, s, rich=False):
    for i in range(12):
        a = math.radians(i * 30 + 15)
        r0, r1 = 9.4, (13.4 if i % 2 == 0 else 11.4)
        fx.line([(cx + math.cos(a) * r0 * s, cy + math.sin(a) * r0 * s), (cx + math.cos(a) * r1 * s, cy + math.sin(a) * r1 * s)], GOLD_H if i % 2 == 0 else GOLD, 1)
    em.poly(_tp(cx, cy, s, [(-1.2, 4.4), (-8.0, 11.6), (-4.6, 10.8), (-5.6, 13.4), (0.4, 6.6)]), rgb("#b8322a"))
    em.poly(_tp(cx, cy, s, [(1.2, 4.4), (8.0, 11.6), (4.6, 10.8), (5.6, 13.4), (-0.4, 6.6)]), rgb("#d94a3a"))
    em.poly(star_pts(cx, cy - 0.6 * s, 10.0 * s, 4.5 * s), GOLD)
    em.poly(star_pts(cx - 0.5 * s, cy - 1.2 * s, 6.6 * s, 3.0 * s), GOLD_L)
    em.poly(star_pts(cx - 0.8 * s, cy - 1.5 * s, 3.6 * s, 1.7 * s), GOLD_H)
    em.circle(cx - 0.6 * s, cy - 1.2 * s, 1.4 * s, R)
    fx.px(cx - 0.9 * s, cy - 1.6 * s, WHITE)
    _star4(fx, cx + 9.6 * s, cy - 8.8 * s, 2.0 * s, GOLD_H, WHITE)
    if rich:
        _star4(fx, cx - 10.2 * s, cy - 7.8 * s, 1.8 * s, GOLD_H, WHITE)
        _star4(fx, cx + 10.4 * s, cy + 7.4 * s, 1.4 * s, GOLD_L, WHITE)
        _star4(fx, cx - 10.0 * s, cy + 8.6 * s, 1.4 * s, GOLD_L, WHITE)


def em_rest(em, fx, cx, cy, s, rich=False):
    col = C_W["rest"]
    arcs_crescent(em, cx - 8.8 * s, cy - 7.4 * s, 2.8 * s, 50, 305, 5.6 * s, sh(col, -0.3), col, rgb("#fff6dc"), n=22, power=0.5)
    em.ell(cx, cy + 9.8 * s, 11.4 * s, 2.9 * s, sh(col, -0.42))
    em.ell(cx, cy + 9.3 * s, 10.6 * s, 2.3 * s, sh(col, -0.04))
    em.ell(cx, cy + 8.9 * s, 6.8 * s, 1.2 * s, sh(col, -0.3))
    em.poly(_tp(cx, cy, s, [(-8.2, 0.6), (8.2, 0.6), (6.8, 6.4), (4.6, 8.9), (0, 9.5), (-4.6, 8.9), (-6.8, 6.4)]), rgb("#3a3348"))
    em.poly(_tp(cx, cy, s, [(-7.4, 1.4), (7.4, 1.4), (6.2, 6.2), (4.2, 8.2), (0, 8.8), (-4.2, 8.2), (-6.2, 6.2)]), rgb("#f2e8cf"))
    em.poly(_tp(cx, cy, s, [(-7.4, 1.4), (-2.2, 1.4), (-2.0, 8.7), (-4.2, 8.2), (-6.2, 6.2)]), rgb("#fffaf0"))
    em.poly(_tp(cx, cy, s, [(3.4, 1.4), (7.4, 1.4), (6.2, 6.2), (4.2, 8.2), (2.8, 8.4)]), rgb("#cdbf9e"))
    em.line(_tp(cx, cy, s, [(-6.2, 4.4), (-3.0, 5.4), (0, 5.6), (3.0, 5.4), (6.2, 4.4)]), rgb("#4b6a8a"), _w(s, 0.9))
    for bx_ in (-3.2, 0.0, 3.2):
        em.px(cx + bx_ * s, cy + (5.6 if bx_ == 0 else 5.0) * s, rgb("#9fc4de"))
    em.ell(cx, cy + 0.6 * s, 8.0 * s, 2.4 * s, sh(col, -0.5))
    em.ell(cx, cy + 0.4 * s, 7.3 * s, 1.9 * s, rgb("#c9b48a"))
    em.ell(cx, cy + 0.6 * s, 6.2 * s, 1.5 * s, rgb("#e8a84a"))
    em.ell(cx - 1.2 * s, cy + 0.8 * s, 3.2 * s, 0.7 * s, rgb("#ffcf78"))
    em.ell(cx - 3.8 * s, cy + 0.2 * s, 1.3 * s, 0.45 * s, rgb("#b98a4e"))
    for dx_, top_, wig, ph in ((-3.2, -9.4, 1.5, 0.2), (0.0, -11.6, 1.4, 1.4), (3.2, -9.0, 1.5, 2.6)):
        pts_ = []
        for i in range(10):
            t = i / 9.0
            pts_.append((cx + (dx_ + math.sin(t * 5.2 + ph) * wig * (0.4 + 0.6 * t)) * s, cy + (0.2 + top_ * t) * s))
        fx.line(pts_, rgb("#fff6dc"), _w(s, 0.95))
        fx.line([(p[0] + max(1, round(0.9 * s)), p[1]) for p in pts_[2:]], sh(col, 0.35), 1)
    _star4(fx, cx + 8.8 * s, cy - 7.8 * s, 1.9 * s, GOLD_H, WHITE)
    _star4(fx, cx + 10.8 * s, cy - 2.2 * s, 1.3 * s, GOLD_L, WHITE)
    _star4(fx, cx - 10.8 * s, cy + 2.0 * s, 1.3 * s, GOLD_L, WHITE)
    if rich:
        _star4(fx, cx - 10.0 * s, cy + 8.6 * s, 1.4 * s, GOLD_H, WHITE)
        _star4(fx, cx + 10.2 * s, cy + 8.8 * s, 1.4 * s, GOLD_H, WHITE)


EMBLEMS = {
    "moon_slash": em_moon_slash, "moon_eclipse": em_moon_eclipse,
    "pear_rain": em_pear_rain, "pear_storm": em_pear_storm,
    "moon_ring": em_moon_ring, "moon_singularity": em_moon_singularity,
    "gourd_venom": em_gourd_venom, "venom_abyss": em_venom_abyss,
    "thunder_seal": em_thunder_seal, "thunder_punish": em_thunder_punish,
    "flame_talisman": em_flame_talisman, "sun_blaze": em_sun_blaze,
    "bamboo_swords": em_bamboo_swords, "bamboo_domain": em_bamboo_domain,
    "peach_boomerang": em_peach_boomerang, "blossom_gale": em_blossom_gale,
    "qi_blood": em_qi_blood, "light_step": em_light_step, "iron_robe": em_iron_robe,
    "keen_eye": em_keen_eye, "spirit_gather": em_spirit_gather, "breath": em_breath,
    "swift_blade": em_swift_blade, "lucky_star": em_lucky_star, "rest": em_rest,
}


# ---------------------------------------------------------------------------
# Weapon icons — 32x32 logical face, exported at 2x = 64x64 RGBA
# ---------------------------------------------------------------------------
_OCT = ((-10.4, -14.4), (10.4, -14.4), (14.4, -10.4), (14.4, 10.4), (10.4, 14.6), (-10.4, 14.6), (-14.4, 10.4), (-14.4, -10.4))


def _icon_plate(L, key, col, evolved):
    c = 15.5
    if evolved:
        L.poly(_tp(c, c, 1.0, _OCT), PLATE_INK)
        L.poly(_tp(c, c, 0.95, _OCT), GOLD)
        L.poly(_tp(c, c, 0.875, _OCT), GD)
        L.poly(_tp(c, c, 0.81, _OCT), sh(col, -0.82))
        for gx_, gy_ in ((0.0, -12.2), (0.0, 12.2), (-12.2, 0.0), (12.2, 0.0)):
            L.circle(c + gx_, c + gy_, 1.05, GOLD_H)
        for gx_, gy_ in ((-8.6, -8.6), (8.6, -8.6), (-8.6, 8.6), (8.6, 8.6)):
            L.px(c + gx_, c + gy_, GOLD_L)
    else:
        L.rrect(0, 0, 31, 31, 6, PLATE_INK)
        L.rrect(1, 1, 30, 30, 5, sh(col, -0.62))
        L.rrect(2, 2, 29, 29, 4, sh(col, -0.82))
        L.rrect(3, 3, 28, 28, 3, mix(sh(col, -0.9), rgb("#0a0814"), 0.5))
        for gx_, gy_ in ((3, 3), (28, 3), (3, 28), (28, 28)):
            L.px(gx_, gy_, GOLD_L if (gx_ + gy_) % 2 else GOLD)


def build_icon(key):
    col = C_W[key]
    evolved = key in EVOLVED_IDS
    L = Layer(32, 32)
    _icon_plate(L, key, col, evolved)
    soft_glow(L, 16.0, 16.4, 12.5, col, 0.34, 5, ry=11.5, power=1.8)
    em = Layer(32, 32)
    fx = Layer(32, 32)
    EMBLEMS[key](em, fx, 16.0, 16.0, 0.86, False)
    stamp(L, em, PLATE_INK)
    add_layer(L, fx)
    sheen = Layer(32, 32)
    sheen.arc(15.5, 15.5, 13.2, 13.2, 200, 252, alpha(WHITE, 110), 1)
    sheen.arc(15.5, 15.5, 13.2, 13.2, 262, 276, alpha(WHITE, 70), 1)
    add_layer(L, sheen)
    return L.im.resize((64, 64), Image.NEAREST)


def write_icons():
    outdir = ART / "ui" / "weapon_icons"
    outdir.mkdir(parents=True, exist_ok=True)
    outs = []
    for key in ICON_IDS:
        im = build_icon(key)
        assert im.size == (64, 64) and im.mode == "RGBA", (key, im.size, im.mode)
        p = outdir / f"{key}.png"
        im.save(p, optimize=True)
        outs.append(p)
    return outs


# ---------------------------------------------------------------------------
# Card art — 128x64 logical scene, exported at 2x = 256x128 RGBA
# ---------------------------------------------------------------------------
CARD_THEME = {
    "moon_slash": "moon", "moon_eclipse": "moon", "moon_ring": "moon", "moon_singularity": "moon",
    "pear_rain": "wind", "pear_storm": "wind",
    "gourd_venom": "miasma", "venom_abyss": "miasma",
    "thunder_seal": "storm", "thunder_punish": "storm",
    "flame_talisman": "ember", "sun_blaze": "ember",
    "bamboo_swords": "bamboo", "bamboo_domain": "bamboo",
    "peach_boomerang": "petal", "blossom_gale": "petal",
    "qi_blood": "ember", "light_step": "cloud", "iron_robe": "moon", "keen_eye": "halo",
    "spirit_gather": "moon", "breath": "wind", "swift_blade": "wind", "lucky_star": "halo", "rest": "cloud",
}


def _seed(key):
    return sum((i + 1) * ord(ch) for i, ch in enumerate(key)) % 9973


def _card_backdrop(L, key, col, evolved, theme, rng):
    c_dark = sh(col, -0.78)
    base0 = mix(rgb("#06050d"), c_dark, 0.10)
    base1 = mix(rgb("#120e1e"), c_dark, 0.20)
    dither_gradient(L, (0, 0, 127, 63), [(0.0, base0), (0.42, mix(base0, base1, 0.55)), (1.0, base1)], direction="v")
    D = Layer(128, 64)
    if theme == "moon":
        for r in (30, 39, 48):
            D.arc(64, 31, r, r * 0.72, 186, 354, alpha(col, 26 + (48 - r) // 2), 1)
        D.arc(64, 31, 41, 41 * 0.72, 20, 58, alpha(col, 34), 1)
    elif theme == "wind":
        for (x0, y0, x1, y1, bend) in ((2, 14, 30, 10, -4), (4, 21, 24, 18, -3), (100, 50, 126, 44, 4), (104, 56, 122, 53, 3), (14, 54, 40, 50, -3)):
            pts_ = []
            for i in range(9):
                t = i / 8
                pts_.append((x0 + (x1 - x0) * t, y0 + (y1 - y0) * t + math.sin(t * math.pi) * bend))
            D.line(pts_, alpha(col, 46), 1)
    elif theme == "miasma":
        for bx_, by_, br in ((10, 50, 6), (20, 57, 4), (114, 48, 7), (104, 56, 4), (120, 57, 3)):
            D.ring(bx_, by_, br, br, 1, alpha(sh(col, -0.25), 70))
        for i in range(4):
            D.ell(rng.uniform(20, 108), 46 + i * 5 + rng.uniform(-1.5, 1.5), rng.uniform(24, 40), rng.uniform(2.0, 3.8), alpha(col, 20 + i * 4))
    elif theme == "storm":
        for (x0, y0, sgn) in ((8, 8, 1), (120, 10, -1), (12, 48, 1), (116, 46, -1), (30, 6, -1), (98, 54, 1)):
            pts_ = [(x0, y0), (x0 + 4 * sgn, y0 + 6), (x0 + 1 * sgn, y0 + 6), (x0 + 5 * sgn, y0 + 14), (x0 + 2 * sgn, y0 + 14), (x0 + 6 * sgn, y0 + 22)]
            D.line(pts_, alpha(sh(col, 0.1), 64), 1)
    elif theme == "ember":
        for i in range(4):
            D.ell(rng.uniform(20, 108), 49 + i * 4.4 + rng.uniform(-1.2, 1.2), rng.uniform(22, 40), rng.uniform(2.2, 4.6), alpha(rgb("#ff7a2a"), 18 + i * 5))
    elif theme == "bamboo":
        for bx_, wd in ((9, 4.4), (21, 2.6), (107, 2.6), (119, 4.8)):
            D.rect(bx_ - wd / 2, 0, bx_ + wd / 2, 63, alpha(mix(c_dark, rgb("#0a0f14"), 0.35), 200))
            for yy in range(5, 64, 13):
                D.rect(bx_ - wd / 2 - 1.6, yy, bx_ + wd / 2 + 1.6, yy + 1.4, alpha(mix(c_dark, rgb("#05070a"), 0.5), 230))
        for lx, ly, ang2, ln in ((14, 11, 24, 9), (16, 19, 152, 8), (112, 15, 156, 10), (110, 38, 28, 8), (113, 52, 150, 7), (14, 44, 30, 8)):
            petal(D, lx, ly, ln, 3.0, ang2, alpha(mix(c_dark, rgb("#142a20"), 0.45), 210))
    elif theme == "petal":
        for i in range(5):
            D.ell(rng.uniform(18, 110), 45 + i * 4 + rng.uniform(-1.5, 1.5), rng.uniform(24, 40), rng.uniform(2.2, 4.0), alpha(col, 18 + i * 4))
    elif theme == "cloud":
        for (cx_, cy_, rx_, ry_) in ((18, 54, 20, 4.6), (106, 51, 24, 5.2), (70, 58, 30, 4.0), (40, 60, 16, 2.6)):
            D.ell(cx_, cy_, rx_, ry_, alpha(col, 24))
    elif theme == "halo":
        for i in range(14):
            a = math.radians(i * (360 / 14) + 6)
            r0, r1 = 24, (58 if i % 2 == 0 else 48)
            D.line([(64 + math.cos(a) * r0, 31 + math.sin(a) * r0), (64 + math.cos(a) * r1, 31 + math.sin(a) * r1)], alpha(col, 22), 1)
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


def _card_fx(L, col, evolved, theme, rng):
    F = Layer(128, 64)
    if theme == "petal":
        for (px_, py_, ang2, ln, c) in ((15, 12, 28, 5.6, PK_H), (113, 15, -32, 5.0, PK_L), (17, 50, 150, 5.2, PK_L), (111, 50, 200, 5.8, PK_H), (9, 33, 90, 4.4, PK_H), (119, 35, -80, 4.6, PK_L), (26, 8, 60, 3.8, PK_H), (103, 56, 140, 3.8, PK_H)):
            petal(F, px_, py_, ln, ln * 0.52, ang2, alpha(c, 240), alpha(WHITE, 240))
        for px_, py_ in ((24, 22), (104, 24), (30, 44), (98, 44)):
            F.px(px_, py_, alpha(WHITE, 220))
    elif theme == "ember":
        for _ in range(16):
            side = rng.random() < 0.5
            x = rng.uniform(6, 29) if side else rng.uniform(99, 122)
            y = rng.uniform(6, 58)
            c = rng.choice((GOLD_H, RH, RL, EY_H, GOLD_L))
            F.px(x, y, alpha(c, rng.choice((200, 235, 255))))
            if rng.random() < 0.3:
                F.px(x + 1, y, alpha(c, 150))
        for (x0, y0) in ((10, 34), (116, 22), (22, 46), (106, 42)):
            F.line([(x0, y0), (x0 + (3 if x0 < 64 else -3), y0 - 5)], alpha(GOLD_H, 170), 1)
    elif theme == "miasma":
        for (bx_, by_, br) in ((12, 44, 4), (22, 51, 2), (116, 40, 4), (104, 47, 3), (8, 55, 2), (120, 52, 2)):
            F.ring(bx_, by_, br, br, 1, alpha(sh(col, 0.25), 170))
        for _ in range(9):
            side = rng.random() < 0.5
            F.px(rng.uniform(6, 28) if side else rng.uniform(100, 122), rng.uniform(6, 56), alpha(sh(col, 0.55), rng.choice((160, 210, 240))))
    elif theme == "storm":
        for (sx, sy, r_) in ((14, 16, 2.0), (114, 14, 2.0), (20, 48, 1.4), (108, 48, 1.6)):
            _star4(F, sx, sy, r_, alpha(EY_H, 240), alpha(WHITE, 255))
        for _ in range(8):
            side = rng.random() < 0.5
            F.px(rng.uniform(6, 28) if side else rng.uniform(100, 122), rng.uniform(8, 56), alpha(rng.choice((EY_H, col)), 200))
    elif theme == "wind":
        for (x0, y0, x1, y1, bend) in ((6, 18, 26, 15, -2), (100, 46, 122, 42, 2), (8, 46, 26, 43, -2), (104, 18, 120, 15, 2)):
            pts_ = []
            for i in range(7):
                t = i / 6
                pts_.append((x0 + (x1 - x0) * t, y0 + (y1 - y0) * t + math.sin(t * math.pi) * bend))
            F.line(pts_, alpha(rgb("#f4fdff"), 190), 1)
            _star4(F, x1 + (2 if x1 > 64 else -2), y1 + bend * 0.5, 1.4, alpha(sh(col, 0.5), 220), alpha(WHITE, 240))
    elif theme == "bamboo":
        for (px_, py_, ang2, ln) in ((16, 30, 55, 5.2), (110, 28, 140, 5.4), (22, 42, 110, 4.0), (104, 44, 60, 4.2), (12, 14, 20, 4.0)):
            petal(F, px_, py_, ln, ln * 0.46, ang2, alpha(sh(col, 0.3), 240), alpha(sh(col, 0.75), 240))
        for _ in range(6):
            side = rng.random() < 0.5
            F.px(rng.uniform(6, 28) if side else rng.uniform(100, 122), rng.uniform(8, 56), alpha(sh(col, 0.5), 200))
    elif theme == "moon":
        for (sx, sy, r_) in ((13, 14, 2.0), (115, 13, 1.8), (18, 50, 1.5), (111, 49, 1.8), (8, 34, 1.2), (120, 32, 1.2)):
            _star4(F, sx, sy, r_, alpha(sh(col, 0.5), 235), alpha(WHITE, 255))
        for _ in range(8):
            side = rng.random() < 0.5
            F.px(rng.uniform(4, 26) if side else rng.uniform(102, 124), rng.uniform(5, 58), alpha(sh(col, 0.4), 200))
    elif theme == "cloud":
        for (sx, sy, r_) in ((14, 14, 1.8), (114, 15, 1.9), (20, 48, 1.3), (108, 47, 1.3)):
            _star4(F, sx, sy, r_, alpha(GOLD_H, 240), alpha(WHITE, 255))
        for _ in range(8):
            side = rng.random() < 0.5
            F.px(rng.uniform(5, 28) if side else rng.uniform(100, 123), rng.uniform(6, 56), alpha(sh(col, 0.55), 220))
    elif theme == "halo":
        for (sx, sy, r_) in ((13, 15, 2.0), (115, 14, 2.0), (19, 49, 1.5), (110, 48, 1.6), (9, 31, 1.2), (119, 33, 1.2)):
            _star4(F, sx, sy, r_, alpha(GOLD_H if evolved else col, 240), alpha(WHITE, 255))
        for _ in range(8):
            side = rng.random() < 0.5
            F.px(rng.uniform(4, 26) if side else rng.uniform(102, 124), rng.uniform(5, 58), alpha(sh(col, 0.5), 210))
    add_layer(L, F)


def _finish_plate(L, col):
    im = L.im
    mask = Image.new("L", (128, 64), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, 127, 63], radius=7, fill=255)
    im.putalpha(ImageChops.multiply(im.getchannel("A"), mask))
    rim = Layer(128, 64)
    rim.line([(9, 1), (118, 1)], alpha(sh(col, 0.5), 110), 1)
    rim.line([(22, 1), (105, 1)], alpha(sh(col, 0.8), 130), 1)
    rim.line([(9, 62), (118, 62)], alpha(sh(col, -0.55), 150), 1)
    rim.line([(10, 63), (117, 63)], alpha(col, 110), 1)
    rim.line([(1, 12), (1, 51)], alpha(col, 70), 1)
    rim.line([(126, 12), (126, 51)], alpha(col, 70), 1)
    add_layer(L, rim)
    return L


def build_card(key):
    col = C_W[key]
    evolved = key in EVOLVED_IDS
    theme = CARD_THEME[key]
    rng = random.Random(_seed(key))
    L = Layer(128, 64)
    _card_backdrop(L, key, col, evolved, theme, rng)
    soft_glow(L, 64, 32, 46, col, 0.30 if evolved else 0.24, 6, ry=34, power=1.7)
    soft_glow(L, 64, 34, 27, sh(col, 0.25), 0.26, 5, ry=21, power=1.9)
    em = Layer(128, 64)
    fx = Layer(128, 64)
    EMBLEMS[key](em, fx, 64.0, 31.0, 1.95, evolved)
    stamp(L, em, PLATE_INK)
    add_layer(L, fx)
    _card_fx(L, col, evolved, theme, rng)
    _finish_plate(L, col)
    return L.im.resize((256, 128), Image.NEAREST)


def write_cards():
    outdir = ART / "ui" / "card_art"
    outdir.mkdir(parents=True, exist_ok=True)
    outs = []
    for key in CARD_IDS:
        im = build_card(key)
        assert im.size == (256, 128) and im.mode == "RGBA", (key, im.size, im.mode)
        p = outdir / f"{key}.png"
        im.save(p, optimize=True)
        outs.append(p)
    return outs


# ===========================================================================
# Projectile frames — native small sprites, body pointing +X, ink #090d17
# ===========================================================================
PROJ_DIR = ART / "projectiles"
PROJ_NEW = ("fire_talisman", "peach_boomerang", "bamboo_sword")
PROJ_EXISTING = ("moon_slash", "moon_qi", "pear_needle", "poison_dart", "blood_slash")


def _fire_talisman(f):
    W_, H_ = 22, 14

    def draw(em, fx):
        if f == 0:
            outer = [(7.6, 3.0), (6.0, 3.0), (4.0, 4.0), (5.0, 5.0), (3.0, 5.0), (4.0, 6.0), (1.0, 7.0), (4.0, 8.0), (3.0, 9.0), (5.0, 9.0), (4.0, 10.0), (6.0, 11.0), (7.6, 11.0)]
            mid = [(7.4, 4.6), (6.0, 4.6), (4.8, 5.6), (5.6, 6.4), (4.2, 7.2), (5.6, 8.2), (4.8, 9.2), (6.4, 10.0), (7.4, 10.2)]
            core = [(7.2, 6.0), (6.0, 6.6), (5.2, 7.2), (6.4, 8.4), (7.2, 9.2)]
            head = [(18.6, 5.0), (20.4, 3.6), (19.8, 5.6), (21.4, 6.6), (19.4, 7.4), (20.6, 9.4), (18.6, 9.0)]
            head_in = [(19.0, 5.8), (20.3, 5.6), (20.5, 6.6), (19.4, 7.0)]
        else:
            outer = [(7.6, 3.4), (5.6, 3.0), (3.8, 4.2), (4.8, 5.2), (2.8, 5.4), (4.2, 6.4), (1.4, 6.8), (4.2, 8.0), (3.2, 9.2), (5.4, 9.4), (4.6, 10.4), (6.2, 11.0), (7.6, 11.0)]
            mid = [(7.4, 4.8), (6.2, 4.6), (4.8, 5.6), (5.6, 6.4), (4.0, 7.0), (5.6, 8.2), (4.8, 9.4), (6.6, 10.0), (7.4, 10.2)]
            core = [(7.2, 6.2), (5.8, 6.8), (5.0, 7.2), (6.4, 8.4), (7.2, 9.0)]
            head = [(18.6, 4.8), (20.0, 4.0), (20.2, 5.4), (21.2, 6.2), (20.2, 7.6), (20.4, 9.0), (18.8, 8.8)]
            head_in = [(19.0, 5.6), (19.9, 5.6), (20.3, 6.4), (19.4, 7.0)]
        em.poly(outer, rgb("#ff7a2e"))
        em.poly(mid, rgb("#ffb040"))
        em.poly(core, rgb("#fff0a0"))
        # paper talisman strip (crimson border, gold paper, red rune strokes)
        em.rrect(6.6, 3.2, 19.2, 10.6, 1, rgb("#b8241e"))
        em.rrect(7.8, 4.2, 18.0, 9.8, 1, rgb("#ffd670"))
        em.rect(8.2, 4.2, 17.0, 5.0, rgb("#fff0ad"))
        em.rect(17.0, 5.4, 18.0, 9.4, rgb("#e8b65c"))
        rk = rgb("#a8281c")
        em.line([(9, 5), (9, 8)], rk, 1)
        em.line([(11, 5), (13, 5)], rk, 1)
        em.line([(12, 5), (12, 8)], rk, 1)
        em.line([(11, 8), (14, 8)], rk, 1)
        em.line([(15, 6), (16, 7), (15, 8)], rk, 1)
        # flame licking the head
        em.poly(head, rgb("#ff8a3c"))
        em.poly(head_in, rgb("#ffe27a"))
        # fx
        if f == 0:
            fx.px(3.4, 2.4, GOLD_H); fx.px(1.6, 9.2, RH); fx.px(5.0, 12.4, GOLD_L)
            fx.px(16.6, 5.4, WHITE); fx.px(17.4, 6.4, GOLD_H)
            fx.px(20.4, 3.6, WHITE)
        else:
            fx.px(2.4, 3.0, GOLD_H); fx.px(3.0, 11.4, RH); fx.px(0.8, 6.0, GOLD_L)
            fx.px(15.6, 5.4, WHITE); fx.px(16.6, 8.2, GOLD_H)
            fx.px(19.8, 3.6, WHITE)

    em = Layer(W_, H_)
    fx = Layer(W_, H_)
    draw(em, fx)
    dst = Layer(W_, H_)
    stamp(dst, em, INK)
    add_layer(dst, fx)
    return dst.im


def _peach_boomerang(f):
    W_, H_ = 20, 18

    def draw(em, fx):
        cx, cy = 9.5, 8.5
        rot = 0.0 if f == 0 else 22.0
        arcs_crescent(em, cx, cy, 6.6, 120 + rot, 250 + rot, 2.4, rgb("#b8546b"), rgb("#e88fa2"), rgb("#ffd0d6"), n=16, power=0.6)
        for i in range(4):
            ang = i * 90 + 32 + rot
            a = math.radians(ang)
            px_, py_ = cx + math.cos(a) * 3.4, cy + math.sin(a) * 3.4
            petal(em, px_, py_, 6.8, 4.8, ang + 54, rgb("#e88fa2"), rgb("#ffd0d6"))
            petal(em, px_ + math.cos(a) * 0.5, py_ + math.sin(a) * 0.5, 4.2, 2.3, ang + 54, rgb("#ffd0d6"))
            ta = math.radians(ang + 54)
            em.circle(px_ + math.cos(ta) * 2.4, py_ + math.sin(ta) * 2.4, 0.8, rgb("#fff0f5"))
        em.circle(cx, cy, 2.4, rgb("#b8546b"))
        em.circle(cx, cy, 1.6, rgb("#fff0f5"))
        em.circle(cx, cy, 0.8, rgb("#d7a14f"))
        if f == 0:
            fx.px(2.2, 5.6, rgb("#fff0f5")); fx.px(1.4, 9.8, rgb("#ffd0d6")); fx.px(3.0, 12.6, rgb("#ffd0d6"))
            fx.px(17.6, 3.2, rgb("#fff0f5"))
        else:
            fx.px(2.4, 4.0, rgb("#fff0f5")); fx.px(1.6, 8.2, rgb("#ffd0d6")); fx.px(2.6, 12.0, rgb("#ffd0d6"))
            fx.px(12.6, 2.2, rgb("#fff0f5"))

    em = Layer(W_, H_)
    fx = Layer(W_, H_)
    draw(em, fx)
    dst = Layer(W_, H_)
    stamp(dst, em, INK)
    add_layer(dst, fx)
    return dst.im


def _bamboo_sword(f):
    W_, H_ = 24, 12

    def draw(em, fx):
        # red tassel at the pommel
        if f == 0:
            em.line([(3.4, 5.6), (1.8, 6.6), (0.9, 5.8), (0.4, 6.6)], rgb("#d9473a"), 1)
            em.line([(2.0, 6.8), (1.6, 8.2)], rgb("#d9473a"), 1)
        else:
            em.line([(3.4, 5.6), (1.8, 4.8), (0.8, 5.6), (0.4, 4.8)], rgb("#d9473a"), 1)
            em.line([(1.9, 4.8), (1.4, 3.4)], rgb("#d9473a"), 1)
        # pommel
        em.circle(3.2, 5.6, 1.5, GOLD)
        em.px(2.8, 5.1, GOLD_H)
        # hilt
        em.rect(3.8, 4.4, 6.8, 6.8, rgb("#1c514c"))
        em.rect(3.8, 6.2, 6.8, 6.8, rgb("#123b36"))
        for xx in (4.4, 5.4, 6.3):
            em.line([(xx, 4.2), (xx, 7.0)], GOLD, 1)
        # guard
        em.rrect(6.8, 2.8, 8.4, 8.4, 1, GOLD)
        em.rect(6.8, 7.0, 8.4, 8.4, GD)
        em.line([(7.2, 3.2), (8.2, 3.2)], GOLD_H, 1)
        # bamboo blade (light top facet, darker lower facet, node bands)
        em.poly([(8.4, 3.8), (18.4, 3.8), (21.6, 5.6), (18.4, 5.6), (8.4, 5.6)], BH)
        em.poly([(8.4, 5.6), (18.4, 5.6), (21.6, 5.6), (18.4, 7.4), (8.4, 7.4)], BL)
        em.rect(8.4, 3.8, 17.0, 4.2, rgb("#e4f6c0"))
        em.rect(12, 4, 12, 7, BD)
        em.rect(16, 4, 16, 7, BD)
        # fx glints
        gx = 15.6 if f == 0 else 11.4
        fx.line([(gx - 2.2, 3.2), (gx + 1.4, 3.2)], rgb("#ffffff"), 1)
        fx.px(gx + 0.4, 4.2, rgb("#ffffff"))
        fx.px(gx + 1.2, 3.6, GOLD_H)
        fx.line([(9.4, 4.4), (11.0, 4.4)], rgb("#ffffff"), 1)
        if f == 0:
            _star4(fx, 20.2, 4.2, 1.4, GOLD_H, rgb("#ffffff"))
            fx.px(22.4, 3.2, rgb("#e4f6c0"))
        else:
            _star4(fx, 19.6, 2.6, 1.4, GOLD_H, rgb("#ffffff"))
            fx.px(22.0, 6.8, rgb("#e4f6c0"))
            fx.px(10.2, 8.6, rgb("#e4f6c0"))

    em = Layer(W_, H_)
    fx = Layer(W_, H_)
    draw(em, fx)
    dst = Layer(W_, H_)
    stamp(dst, em, INK)
    add_layer(dst, fx)
    return dst.im


PROJ_BUILDERS = {
    "fire_talisman": _fire_talisman,
    "peach_boomerang": _peach_boomerang,
    "bamboo_sword": _bamboo_sword,
}


def write_projectiles():
    outs = []
    for name, fn in PROJ_BUILDERS.items():
        outdir = PROJ_DIR / name / "frames"
        outdir.mkdir(parents=True, exist_ok=True)
        for idx in (0, 1):
            im = fn(idx)
            assert im.mode == "RGBA", (name, idx, im.mode)
            p = outdir / f"fly_{idx}.png"
            im.save(p, optimize=True)
            outs.append(p)
    return outs


def build_icon_sheet(fname="contact_icons.png"):
    f_title, f_label, f_small = _font(18), _font(13), _font(11)
    pad = 22
    cw, ch = 128 + 22, 128 + 40
    w = pad * 2 + 8 * cw - 22
    h = pad + 34 + 2 * ch + 76
    sheet = Image.new("RGBA", (w, h), rgb("#0a101b"))
    d = ImageDraw.Draw(sheet)
    d.text((pad, 12), "Weapon icons — 64x64 RGBA, shown at 2x (left 8 = base, right 8 = evolved)", font=f_title, fill=rgb("#e9e3cf"))
    y = pad + 34
    for i, key in enumerate(ICON_IDS):
        cx_ = pad + (i % 8) * cw
        cy_ = y + (i // 8) * ch
        d.rectangle([cx_ - 2, cy_ - 2, cx_ + 130, cy_ + 130], fill=rgb("#101a2a"), outline=rgb("#263b55"))
        im = Image.open(ART / "ui" / "weapon_icons" / f"{key}.png").convert("RGBA")
        big = im.resize((128, 128), Image.NEAREST)
        sheet.alpha_composite(big, (cx_, cy_))
        d.text((cx_ + 2, cy_ + 134), key, font=f_label, fill=rgb("#f6d68a") if key in EVOLVED_IDS else rgb("#9fd9ec"))
    ys = y + 2 * ch + 10
    d.text((pad, ys), "HUD preview — 64px icon scaled to 36px (in-game slot is 40x40)", font=f_small, fill=rgb("#9fd9ec"))
    x = pad
    for key in ICON_IDS:
        d.rectangle([x, ys + 16, x + 38, ys + 54], fill=rgb("#141f31"), outline=rgb("#34506f"))
        im = Image.open(ART / "ui" / "weapon_icons" / f"{key}.png").convert("RGBA").resize((36, 36), Image.LANCZOS)
        sheet.alpha_composite(im, (x + 1, ys + 17))
        x += 46
    out = SHOT_DIR / fname
    sheet.convert("RGB").save(out)
    return out


def build_card_sheet(fname="contact_cards.png"):
    f_title, f_label = _font(18), _font(12)
    pad = 20
    cw, ch = 256 + 18, 128 + 30
    rows = (len(CARD_IDS) + 2) // 3
    sheet = Image.new("RGBA", (pad * 2 + 3 * cw - 18, pad + 34 + rows * ch + 10), rgb("#0a101b"))
    d = ImageDraw.Draw(sheet)
    d.text((pad, 12), "Card art — 256x128 RGBA at native size (16 weapons, 8 passives, rest)", font=f_title, fill=rgb("#e9e3cf"))
    for i, key in enumerate(CARD_IDS):
        cx_ = pad + (i % 3) * cw
        cy_ = pad + 34 + (i // 3) * ch
        im = Image.open(ART / "ui" / "card_art" / f"{key}.png").convert("RGBA")
        d.rectangle([cx_ - 2, cy_ - 2, cx_ + 258, cy_ + 130], fill=rgb("#101a2a"), outline=rgb("#263b55"))
        sheet.alpha_composite(im, (cx_, cy_))
        d.text((cx_ + 2, cy_ + 131), f"{key}  [{CARD_THEME[key]}]", font=f_label, fill=rgb("#f6d68a") if key in EVOLVED_IDS else rgb("#cfe3f2"))
    out = SHOT_DIR / fname
    sheet.convert("RGB").save(out)
    return out


def build_projectile_sheet(fname="contact_projectiles.png", zoom=6):
    names = list(PROJ_NEW) + [n for n in PROJ_EXISTING]
    cell_w, cell_h = 24 * zoom + 26, 18 * zoom + 26
    pad = 20
    w = pad * 2 + 2 * (cell_w + 26) + 110
    h = pad + 34 + len(names) * (cell_h + 26) + 12
    sheet = Image.new("RGBA", (w, h), rgb("#0a101b"))
    d = ImageDraw.Draw(sheet)
    f_title, f_label, f_small = _font(18), _font(13), _font(11)
    d.text((pad, 12), f"Projectiles at {zoom}x — new (top 3) vs existing (bottom 5); frames fly_0 | fly_1", font=f_title, fill=rgb("#e9e3cf"))
    y = pad + 34
    for name in names:
        d.text((pad, y + 4), name, font=f_label, fill=rgb("#f6d68a") if name in PROJ_NEW else rgb("#9fd9ec"))
        x = pad + 110
        for idx in (0, 1):
            box = (x, y, x + cell_w, y + cell_h)
            d.rectangle(box, fill=rgb("#12202e"), outline=rgb("#263b55"))
            im = Image.open(PROJ_DIR / name / "frames" / f"fly_{idx}.png").convert("RGBA")
            big = im.resize((im.width * zoom, im.height * zoom), Image.NEAREST)
            ox = x + (cell_w - big.width) // 2
            oy = y + (cell_h - big.height) // 2
            sheet.alpha_composite(big, (ox, oy))
            d.text((x + 4, y + cell_h - 15), f"fly_{idx}  {im.width}x{im.height}", font=f_small, fill=rgb("#8fa8c0"))
            x += cell_w + 26
        y += cell_h + 26
    out = SHOT_DIR / fname
    sheet.convert("RGB").save(out)
    return out


# ===========================================================================
# Review sheets
# ===========================================================================
def _font(size=14):
    for name in ("consola.ttf", "cour.ttf", "arial.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except Exception:  # noqa: BLE001
            continue
    return ImageFont.load_default()


def _checker_bg(w, h, a=rgb("#111c2c"), b=rgb("#16243a"), cell=8):
    im = Image.new("RGBA", (w, h), a)
    d = ImageDraw.Draw(im)
    for yy in range(0, h, cell):
        for xx in range(0, w, cell):
            if ((xx // cell) + (yy // cell)) % 2 == 0:
                d.rectangle([xx, yy, xx + cell - 1, yy + cell - 1], fill=b)
    return im


def build_boss_sheet(only=None, scale=3, title=None, fname="contact_bosses.png"):
    names = list(only) if only else list(BOSS_BUILDERS.keys())
    cell_w, cell_h = 56 * scale + 24, 72 * scale + 24
    label_h = 40
    pad = 18
    w = pad + len(BOSS_FRAMES) * (cell_w + 10) + pad
    h = pad + 34 + len(names) * (cell_h + label_h + 22) + 26
    sheet = Image.new("RGBA", (w, h), rgb("#0a101b"))
    d = ImageDraw.Draw(sheet)
    f_title, f_label, f_small = _font(18), _font(14), _font(12)
    d.text((pad, 12), title or f"Boss frames — generated pixel art (shown at {scale}x; 56x72 native)", font=f_title, fill=rgb("#e9e3cf"))
    y = pad + 34
    for name in names:
        d.text((pad, y + 2), name, font=f_label, fill=rgb("#f6d68a"))
        x = pad
        for fr in BOSS_FRAMES:
            box = (x, y + label_h, x + cell_w, y + label_h + cell_h)
            d.rectangle(box, fill=rgb("#101a2a"), outline=rgb("#263b55"))
            # subtle moonlit floor band
            d.rectangle([box[0] + 1, box[3] - 26, box[2] - 1, box[3] - 1], fill=rgb("#132331"))
            im = Image.open(ART / "characters" / name / "frames" / f"{fr}.png").convert("RGBA")
            big = im.resize((im.width * scale, im.height * scale), Image.NEAREST)
            sheet.alpha_composite(big, (x + 12, y + label_h + 12))
            d.text((x + 6, y + label_h - 16), fr, font=f_small, fill=rgb("#9fd9ec"))
            x += cell_w + 10
        y += cell_h + label_h + 22
    out = SHOT_DIR / fname
    out.parent.mkdir(parents=True, exist_ok=True)
    sheet.convert("RGB").save(out)
    return out


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", choices=("all", "bosses", "icons", "cards", "projectiles", "sheets"), default="all")
    ap.add_argument("--boss", default="", help="(debug) render only one boss; use with --only bosses/sheets")
    ap.add_argument("--scale", type=int, default=3, help="(debug) zoom factor for boss review sheet")
    args = ap.parse_args()
    SHOT_DIR.mkdir(parents=True, exist_ok=True)
    if args.only in ("all", "bosses"):
        for name, fn in BOSS_BUILDERS.items():
            if args.boss and name != args.boss:
                continue
            outdir = ART / "characters" / name / "frames"
            outdir.mkdir(parents=True, exist_ok=True)
            for fr in BOSS_FRAMES:
                im = fn(fr)
                assert im.size == (56, 72), (name, fr, im.size)
                im.save(outdir / f"{fr}.png", optimize=True)
                print("wrote", outdir / f"{fr}.png")
    if args.only in ("all", "icons"):
        outs = write_icons()
        print("wrote", len(outs), "weapon icons ->", outs[0].parent)
    if args.only in ("all", "cards"):
        outs = write_cards()
        print("wrote", len(outs), "card arts ->", outs[0].parent)
    if args.only in ("all", "projectiles"):
        outs = write_projectiles()
        print("wrote", len(outs), "projectile frames ->", PROJ_DIR)
    if args.only in ("all", "sheets"):
        if args.boss:
            print("wrote", build_boss_sheet(only=[args.boss], scale=args.scale, title=f"Debug zoom — {args.boss} ({args.scale}x)", fname=f"debug_{args.boss}.png"))
        else:
            print("wrote", build_boss_sheet())
        print("wrote", build_icon_sheet())
        print("wrote", build_card_sheet())
        print("wrote", build_projectile_sheet())


if __name__ == "__main__":
    main()
