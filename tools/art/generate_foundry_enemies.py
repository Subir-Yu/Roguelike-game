#!/usr/bin/env python3
"""Generate dedicated pixel-art animation frames for the six Iron Foundry enemies.

Each enemy gets its own silhouette, palette and material language:
  patrol_bot    : steel-blue patrol automaton (baton trooper)
  saber_android : porcelain-faced synthetic assassin with a crimson energy saber
  arc_weaver    : floating tesla-coil war machine crackling with cyan arc
  bulwark_frame : stitched flesh golem bolted into scrap armour and a scrap shield
  magma_hound   : basalt quadruped with glowing magma fissures
  magma_crawler : furnace-mouthed lava crawler with a cracked basalt shell

Output: assets/art/characters/<kind>/frames/{idle_0,idle_1,walk_0..walk_3}.png
Preview: tools/art/preview_foundry_enemies.png (not shipped)
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "assets" / "art" / "characters"
PREVIEW = Path(__file__).resolve().parent / "preview_foundry_enemies.png"


def C(h, a=255):
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


class Sprite:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.img)

    def px(self, x, y, col):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.img.putpixel((int(x), int(y)), col)

    def rect(self, x0, y0, x1, y1, col):
        for y in range(int(y0), int(y1) + 1):
            for x in range(int(x0), int(x1) + 1):
                self.px(x, y, col)

    def ellipse(self, cx, cy, rx, ry, col):
        for y in range(self.h):
            for x in range(self.w):
                if ((x + 0.5 - cx) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2 <= 1.0:
                    self.px(x, y, col)

    def thick_line(self, p0, p1, width, col):
        x0, y0 = p0
        x1, y1 = p1
        steps = max(abs(x1 - x0), abs(y1 - y0), 1)
        r = width // 2
        for i in range(int(steps) + 1):
            t = i / steps
            x = round(x0 + (x1 - x0) * t)
            y = round(y0 + (y1 - y0) * t)
            self.rect(x - r, y - r, x - r + width - 1, y - r + width - 1, col)

    def poly(self, pts, col, outline=None):
        if outline:
            self.d.polygon([(x, y) for x, y in pts], fill=col, outline=outline)
        else:
            self.d.polygon([(x, y) for x, y in pts], fill=col)

    def arc(self, cx, cy, r, a0, a1, col):
        import math
        for deg in range(int(a0), int(a1) + 1):
            a = math.radians(deg)
            self.px(round(cx + math.cos(a) * r), round(cy + math.sin(a) * r), col)

    def outline(self, col, diag=False):
        src = self.img.load()
        add = []
        nbrs = [(1, 0), (-1, 0), (0, 1), (0, -1)] + ([(1, 1), (-1, 1), (1, -1), (-1, -1)] if diag else [])
        for y in range(self.h):
            for x in range(self.w):
                if src[x, y][3] != 0:
                    continue
                for dx, dy in nbrs:
                    xx, yy = x + dx, y + dy
                    if 0 <= xx < self.w and 0 <= yy < self.h and src[xx, yy][3] != 0 and src[xx, yy] != col:
                        add.append((x, y))
                        break
        for x, y in add:
            self.px(x, y, col)

    def save(self, path):
        path.parent.mkdir(parents=True, exist_ok=True)
        self.img.save(path)


def limb(s, p0, p1, width, dark, mid, light=None):
    s.thick_line(p0, p1, width + 2, dark)
    s.thick_line(p0, p1, width, mid)
    if light:
        s.thick_line((p0[0], p0[1] - 1), (p1[0], p1[1] - 1), 1, light)


# ==========================================================================
# 1. patrol_bot 巡查机兵 (34x34)
# ==========================================================================
def patrol_bot(phase, idle=None):
    s = Sprite(34, 34)
    ink = C("#0c1218")
    dark = C("#223345")
    mid = C("#41627d")
    light = C("#7fa6c2")
    hi = C("#c6e2f2")
    yellow = C("#e2a52e")
    yhi = C("#ffd76a")
    eye_c = C("#3fe8ff")
    eye_hi = C("#d6fbff")
    if idle is None:
        bob = [0, -1, 0, -1][phase]
        ldx = [0, 2, 0, -2][phase]
        rdx = -ldx
        bright = True
    else:
        bob = [0, -1][idle]
        ldx = rdx = 0
        bright = idle == 0

    def leg(hx, dx, lift, front):
        top = 25 + bob
        s.thick_line((hx, top), (hx + dx, 28), 4, dark)
        s.thick_line((hx + dx, 28), (hx + dx, 30 - lift), 3, mid)
        s.thick_line((hx + dx - 1, 28), (hx + dx - 1, 29 - lift), 1, light)
        fy = 30 - lift
        s.rect(hx + dx - 2, fy, hx + dx + 2, fy + 1, dark)
        s.rect(hx + dx - 2, fy, hx + dx + 1, fy, mid)
        s.px(hx + dx + 2, fy, light)
        if front:
            s.px(hx + dx - 1, 28, yellow)

    leg(13, ldx, 1 if ldx > 0 else 0, True)
    leg(21, rdx, 1 if rdx > 0 else 0, False)

    # backpack / power unit
    s.rect(8, 18 + bob, 11, 23 + bob, dark)
    s.rect(9, 19 + bob, 10, 21 + bob, mid)
    s.px(9, 22 + bob, yellow if bright else C("#7a5a20"))

    # torso
    s.poly([(11, 16 + bob), (23, 16 + bob), (22, 25 + bob), (12, 25 + bob), (10, 21 + bob)], ink)
    s.poly([(12, 17 + bob), (22, 17 + bob), (21, 24 + bob), (13, 24 + bob), (11, 21 + bob)], mid)
    s.rect(12, 17 + bob, 21, 19 + bob, light)
    s.rect(13, 17 + bob, 18, 17 + bob, hi)
    # chest reactor + hazard stripes
    s.rect(15, 20 + bob, 18, 23 + bob, dark)
    s.rect(16, 21 + bob, 17, 22 + bob, yellow if bright else C("#8a6a25"))
    if bright:
        s.px(16, 21 + bob, yhi)
    s.px(13, 23 + bob, yellow)
    s.px(15, 23 + bob, yellow)
    s.px(19, 23 + bob, yellow)
    s.px(21, 23 + bob, yellow)
    s.rect(12, 24 + bob, 21, 24 + bob, dark)
    s.rect(16, 24 + bob, 17, 24 + bob, light)
    # abdomen vent
    s.rect(15, 25 + bob, 19, 26 + bob, dark)
    s.px(16, 25 + bob, light)

    # left arm (hanging)
    limb(s, (9, 20 + bob), (7, 25 + bob), 2, ink, mid, light)
    s.ellipse(7, 26 + bob, 2, 2, dark)
    s.px(7, 25 + bob, mid)

    # right arm + shock baton
    limb(s, (25, 20 + bob), (28, 24 + bob), 2, ink, mid, light)
    s.ellipse(28, 25 + bob, 2.2, 2.2, dark)
    s.px(28, 24 + bob, light)
    s.thick_line((28, 26 + bob), (32, 31), 3, ink)
    s.thick_line((29, 26 + bob), (32, 30), 1, mid)
    s.rect(31, 28, 32, 29, yellow)
    s.px(31, 28, yhi if bright else light)
    if bright:
        s.px(33, 30, eye_c)

    # neck
    s.rect(15, 15 + bob, 19, 17 + bob, dark)
    s.rect(16, 15 + bob, 18, 16 + bob, light)

    # head dome
    s.ellipse(17, 11 + bob, 6.4, 5.4, ink)
    s.ellipse(17, 11 + bob, 5.6, 4.6, mid)
    s.ellipse(17, 9.5 + bob, 5, 2.8, light)
    s.ellipse(16, 8.5 + bob, 3, 1.3, hi)
    # visor band
    s.rect(11, 10 + bob, 23, 13 + bob, dark)
    s.rect(12, 11 + bob, 22, 12 + bob, C("#102027"))
    if bright:
        s.rect(13, 11 + bob, 16, 12 + bob, eye_c)
        s.rect(18, 11 + bob, 21, 12 + bob, eye_c)
        s.rect(14, 11 + bob, 15, 11 + bob, eye_hi)
        s.rect(19, 11 + bob, 20, 11 + bob, eye_hi)
    else:
        s.rect(13, 11 + bob, 16, 11 + bob, eye_c)
        s.rect(18, 11 + bob, 21, 11 + bob, eye_c)
    # jaw grille
    s.rect(15, 14 + bob, 19, 15 + bob, dark)
    s.px(16, 14 + bob, light)
    s.px(18, 14 + bob, light)
    # ear / antenna
    s.ellipse(11, 12 + bob, 1.5, 2.2, dark)
    s.rect(22, 11 + bob, 23, 13 + bob, dark)
    s.px(23, 12 + bob, yellow if bright else dark)
    s.thick_line((20, 7 + bob), (22, 3 + bob), 1, dark)
    s.thick_line((20, 7 + bob), (22, 3 + bob), 1, light) if False else None
    s.px(21, 5 + bob, light)
    s.rect(21, 2 + bob, 23, 3 + bob, yellow if bright else C("#7a5a20"))
    s.px(22, 2 + bob, yhi)

    s.outline(ink)
    return s.img


# ==========================================================================
# 2. saber_android 猎杀仿生人 (32x36)
# ==========================================================================
def saber_android(phase, idle=None):
    s = Sprite(32, 36)
    ink = C("#120d1a")
    dark = C("#221a33")
    mid = C("#3f2f60")
    light = C("#755fae")
    hi = C("#bca6ff")
    skin = C("#dcd5ea")
    skin_sh = C("#9d91b8")
    hair = C("#edf2fb")
    hair_sh = C("#94a3c2")
    red = C("#ff3b63")
    red_hi = C("#ffc2cf")
    if idle is None:
        bob = [0, -1, 0, -1][phase]
        ldx = [0, 2, 0, -2][phase]
        rdx = -ldx
        arm_sw = [0, -1, 0, 1][phase]
        bright = True
    else:
        bob = [0, -1][idle]
        ldx = rdx = arm_sw = 0
        bright = idle == 0

    # back arm
    limb(s, (11, 16 + bob), (9, 22 + bob), 2, ink, dark, None)
    limb(s, (9, 22 + bob), (10, 25 + bob + arm_sw // 2), 2, ink, mid, None)
    s.ellipse(10, 26 + bob + arm_sw // 2, 1.6, 1.8, dark)

    # legs (synthetic, slender with knee joints)
    def leg(hx, dx, lift, front):
        knee_x = hx + dx // 2
        knee_y = 29 - (1 if lift else 0)
        limb(s, (hx, 25 + bob), (knee_x, knee_y), 2, ink, mid, None)
        limb(s, (knee_x, knee_y), (hx + dx, 33 - lift), 2, ink, dark, None)
        s.ellipse(knee_x, knee_y, 1.4, 1.4, light)
        s.px(knee_x, knee_y, hi)
        # pointed boot
        fx = hx + dx
        fy = 33 - lift
        s.rect(fx - 1, fy, fx + 2, fy + 0, ink)
        s.px(fx + 2, fy, mid)
        s.px(fx + 3, fy, mid)
        s.rect(fx - 1, fy, fx + 1, fy, mid if front else dark)
        s.px(fx, fy, light)
        if front and bright:
            s.px(fx - 1, 25 + bob, red)

    leg(13, ldx, 1 if ldx > 0 else 0, False)
    leg(19, rdx, 1 if rdx > 0 else 0, True)

    # torso: sleek hourglass shape
    s.poly([(10, 15 + bob), (22, 15 + bob), (20, 21 + bob), (19, 25 + bob), (13, 25 + bob), (12, 21 + bob)], ink)
    s.poly([(11, 16 + bob), (21, 16 + bob), (19, 21 + bob), (18, 24 + bob), (14, 24 + bob), (13, 21 + bob)], mid)
    # chest armour plates
    s.poly([(12, 16 + bob), (20, 16 + bob), (18, 20 + bob), (14, 20 + bob)], light)
    s.poly([(13, 16 + bob), (17, 16 + bob), (17, 17 + bob), (14, 19 + bob)], hi)
    # exposed spine/core line
    s.rect(16, 20 + bob, 17, 23 + bob, dark)
    s.px(16, 21 + bob, red if bright else C("#8a2438"))
    s.px(17, 22 + bob, red if bright else C("#8a2438"))
    if bright:
        s.px(16, 21 + bob, red_hi)
    # collar + belt
    s.rect(13, 15 + bob, 19, 16 + bob, dark)
    s.rect(13, 24 + bob, 19, 25 + bob, dark)
    s.rect(15, 24 + bob, 17, 25 + bob, light)
    s.px(16, 24 + bob, red)
    # hip plates
    s.poly([(12, 25 + bob), (15, 25 + bob), (14, 27 + bob), (11, 26 + bob)], light)
    s.poly([(17, 25 + bob), (20, 25 + bob), (21, 26 + bob), (18, 27 + bob)], mid)

    # neck cables
    s.rect(15, 13 + bob, 18, 15 + bob, dark)
    s.px(15, 14 + bob, light)
    s.px(18, 14 + bob, red if bright else dark)

    # head: porcelain face, swept silver crest, twin crimson optics
    s.ellipse(17, 10 + bob, 4.6, 4.8, ink)
    s.ellipse(17, 10.3 + bob, 4.0, 4.1, skin_sh)
    s.ellipse(17.3, 10 + bob, 3.7, 3.7, skin)
    # jaw shade
    s.ellipse(17.5, 12.5 + bob, 2.8, 1.6, skin_sh)
    s.ellipse(17.5, 12 + bob, 2.6, 1.4, skin)
    # swept hair crest streaming to the left
    s.poly([(15, 5 + bob), (20, 5 + bob), (22, 8 + bob), (19, 8 + bob), (15, 7 + bob)], hair)
    s.poly([(16, 6 + bob), (13, 4 + bob), (10, 5 + bob), (8, 7 + bob), (12, 7 + bob)], hair)
    s.poly([(14, 7 + bob), (10, 7 + bob), (7, 9 + bob), (11, 9 + bob)], hair)
    s.poly([(12, 9 + bob), (9, 10 + bob), (6, 12 + bob), (10, 11 + bob)], hair_sh)
    s.rect(16, 5 + bob, 19, 5 + bob, hair_sh)
    s.px(11, 5 + bob, hair_sh)
    s.px(20, 6 + bob, hi)
    # fringe
    s.rect(14, 7 + bob, 19, 7 + bob, hair_sh)
    s.px(15, 8 + bob, hair)
    s.px(19, 8 + bob, hair)
    # face seams (synthetic panel lines)
    s.px(14, 11 + bob, skin_sh)
    s.px(20, 11 + bob, skin_sh)
    s.rect(16, 13 + bob, 18, 13 + bob, skin_sh)
    # optics
    if bright:
        s.rect(15, 9 + bob, 16, 10 + bob, red)
        s.rect(19, 9 + bob, 20, 10 + bob, red)
        s.px(15, 9 + bob, red_hi)
        s.px(19, 9 + bob, red_hi)
    else:
        s.rect(15, 10 + bob, 16, 10 + bob, red)
        s.rect(19, 10 + bob, 20, 10 + bob, red)
    # temple jack + wiring
    s.px(12, 10 + bob, dark)
    s.px(12, 11 + bob, light)
    s.thick_line((13, 13 + bob), (14, 15 + bob), 1, light)

    # front arm holding energy saber
    sx, sy = 21, 16 + bob
    ex, ey = 24, 21 + bob
    hx, hy = 27, 20 + bob + arm_sw
    limb(s, (sx, sy), (ex, ey), 2, ink, mid, hi)
    limb(s, (ex, ey), (hx, hy), 2, ink, light, hi)
    s.ellipse(hx, hy, 2.1, 2.1, dark)
    s.px(hx, hy - 1, light)

    # energy saber: hilt + long crimson blade pointing up-right
    s.thick_line((hx + 1, hy - 1), (hx + 3, hy - 3), 2, ink)
    s.rect(hx + 1, hy - 2, hx + 2, hy - 1, light)
    s.thick_line((hx + 2, hy - 2), (31, 5 + bob), 3, ink)
    s.thick_line((hx + 2, hy - 2), (31, 5 + bob), 2, red if bright else C("#a82744"))
    # bright core along the blade
    for i, t in enumerate([0.08, 0.22, 0.36, 0.5, 0.64, 0.78, 0.9]):
        bx = round((hx + 2) + (31 - (hx + 2)) * t)
        by = round((hy - 2) + (5 + bob - (hy - 2)) * t)
        s.px(bx, by, red_hi)
        s.px(bx, by + 1, red)
    s.px(31, 5 + bob, red_hi)
    s.px(30, 7 + bob, red_hi)

    s.outline(ink)
    return s.img


# ==========================================================================
# 3. arc_weaver 电弧织机 (40x44)
# ==========================================================================
def _jag(s, p0, p1, seed, col, jitter=2.0, width=1, core=None):
    import random
    rng = random.Random(seed)
    x0, y0 = p0
    x1, y1 = p1
    dx, dy = x1 - x0, y1 - y0
    ln = max(1.0, (dx * dx + dy * dy) ** 0.5)
    nx, ny = -dy / ln, dx / ln
    n = max(3, int(ln // 3))
    pts = [(x0, y0)]
    for i in range(1, n):
        t = i / n
        j = rng.uniform(-jitter, jitter)
        pts.append((round(x0 + dx * t + nx * j), round(y0 + dy * t + ny * j)))
    pts.append((x1, y1))
    for a, b in zip(pts, pts[1:]):
        s.thick_line(a, b, width, col)
    if core:
        for i, (x, y) in enumerate(pts):
            if i % 3 == 1:
                s.px(x, y, core)


def arc_weaver(phase, idle=None):
    s = Sprite(40, 44)
    ink = C("#0b0e16")
    steel_d = C("#22303e")
    steel = C("#3c5266")
    steel_l = C("#7e9bb2")
    cop_d = C("#5b2a12")
    cop = C("#a3521f")
    cop_l = C("#d9863f")
    cop_hi = C("#ffc37e")
    arc = C("#49e6ff")
    arc_core = C("#e0fcff")
    if idle is None:
        bob = [0, -1, 0, -1][phase]
        sway = [0, 1, 0, -1][phase]
        bright = True
    else:
        bob = [0, -1][idle]
        sway = [0, 1][idle]
        bright = idle == 0
    cy = 18 + bob
    cx = 20

    # hanging cable tendrils (behind body)
    tips = [(9 + sway, 38), (14, 40 + (1 if sway > 0 else 0)), (26, 40 + (1 if sway < 0 else 0)), (31 - sway, 38)]
    roots = [(14, 24 + bob), (17, 27 + bob), (23, 27 + bob), (26, 24 + bob)]
    for i, (root, tip) in enumerate(zip(roots, tips)):
        mid = ((root[0] + tip[0]) // 2 + (2 if i < 2 else -2), (root[1] + tip[1]) // 2)
        s.thick_line(root, mid, 3, ink)
        s.thick_line(mid, tip, 3, ink)
        s.thick_line(root, mid, 1, cop if i in (0, 3) else steel_l)
        s.thick_line(mid, tip, 1, steel if i in (0, 3) else cop)
        s.rect(mid[0] - 1, mid[1] - 1, mid[0] + 1, mid[1] + 1, steel)
        s.px(mid[0], mid[1] - 1, steel_l)
        s.rect(tip[0] - 1, tip[1] - 1, tip[0], tip[1], cop_l)
        s.px(tip[0], tip[1] - 1, cop_hi)
        if bright and i in (1, 2):
            s.px(tip[0] - 1, tip[1] + 1, arc)

    # crown prongs
    rods = [((15, 13 + bob), (12, 5 + bob)), ((25, 13 + bob), (28, 5 + bob)), ((20, 9 + bob), (20, 2 + bob))]
    for i, (a, b) in enumerate(rods):
        s.thick_line(a, b, 3, ink)
        s.thick_line(a, b, 1, cop_l)
        s.px(b[0], b[1], cop_hi)
        s.ellipse(b[0] + 0.5, b[1], 2.0, 2.0, ink)
        s.ellipse(b[0] + 0.5, b[1], 1.3, 1.3, arc if bright else steel_l)
        s.px(b[0], b[1] - 1, arc_core if bright else steel_l)

    # side capacitor stacks
    for side in (-1, 1):
        bx = 8 if side < 0 else 32
        s.thick_line((cx + side * 7, cy + 1), (bx, cy - 1), 3, ink)
        s.thick_line((cx + side * 7, cy + 1), (bx, cy - 1), 1, steel_l)
        for k in range(4):
            yy = cy - 5 + k * 3
            s.ellipse(bx + 0.5, yy + 0.5, 3.2, 1.9, ink)
            s.ellipse(bx + 0.5, yy + 0.5, 2.6, 1.3, cop if k % 2 == 0 else cop_l)
            s.rect(bx - 1, yy - 1, bx + 1, yy - 1, cop_hi)
        s.rect(bx - 1, cy - 8, bx + 1, cy - 6, steel_l)
        s.px(bx, cy - 7, ink)

    # main orb / chassis
    s.ellipse(cx, cy, 10.5, 10.0, ink)
    s.ellipse(cx, cy, 9.6, 9.2, cop_d)
    s.ellipse(cx, cy, 9.0, 8.6, steel)
    s.ellipse(cx - 0.5, cy - 0.5, 8.3, 7.9, steel_l)
    s.ellipse(cx, cy, 7.8, 7.6, C("#16222e"))
    # copper banding
    for ang in (-70, -20, 30, 80, 130, 180, 230):
        s.px(cx + 8.6 * __import__("math").cos(__import__("math").radians(ang)),
             cy + 8.3 * __import__("math").sin(__import__("math").radians(ang)), cop_hi)
    s.arc(cx, cy, 8.6, 200, 290, cop_hi)
    s.arc(cx, cy, 9.2, 20, 110, cop)
    # big lens eye
    s.ellipse(cx, cy, 5.4, 6.0, ink)
    s.ellipse(cx, cy, 4.6, 5.2, cop_d)
    s.ellipse(cx, cy, 3.9, 4.5, arc if bright else C("#1b8fb0"))
    s.ellipse(cx - 0.2, cy + 0.2, 2.8, 3.3, arc_core if bright else C("#2cbfe0"))
    s.ellipse(cx - 0.6, cy - 0.4, 1.2, 1.7, C("#ffffff"))
    s.px(cx - 1, cy - 4, arc_core)
    # shutter marks
    s.px(cx - 3, cy + 1, C("#1b7f99"))
    s.px(cx + 3, cy - 2, C("#1b7f99"))
    # lower vent
    s.rect(cx - 4, cy + 8, cx + 4, cy + 9, ink)
    s.rect(cx - 3, cy + 9, cx + 3, cy + 10, cop)
    s.rect(cx - 1, cy + 10, cx + 1, cy + 11, cop_l)

    s.outline(ink)

    # live electric arcs (drawn above the outline so they read as light)
    if bright:
        seed = phase * 7 + (0 if idle is None else 31)
        _jag(s, (13, 5 + bob), (20, 2 + bob), seed + 1, arc, 2.2, 1, arc_core)
        _jag(s, (20, 2 + bob), (28, 5 + bob), seed + 2, arc, 2.4, 1, arc_core)
        _jag(s, (9 + sway, 33), (14, 40), seed + 3, arc, 1.6, 1)
        _jag(s, (31 - sway, 33), (26, 40), seed + 4, arc, 1.6, 1, arc_core)
        s.px(12, 5 + bob, arc_core)
        s.px(28, 5 + bob, arc_core)
        s.px(20, 2 + bob, C("#ffffff"))
    else:
        s.px(13, 12 + bob, arc)
        s.px(27, 12 + bob, arc)
        s.px(20, 9 + bob, arc)
    # stray sparks
    for k in range(3):
        sx = (11 + phase * 5 + k * 9) % 38
        sy = (6 + phase * 3 + k * 7 + (idle or 0) * 2) % 10 + 1
        s.px(sx, sy, arc_core if k == 0 else arc)
    return s.img


# ==========================================================================
# 4. bulwark_frame 缝合壁垒 (48x48)
# ==========================================================================
def bulwark_frame(phase, idle=None):
    s = Sprite(48, 48)
    ink = C("#0d0f13")
    iron_d = C("#2a3038")
    iron = C("#4f5b67")
    iron_m = C("#5e6c7a")
    iron_l = C("#8ea0ae")
    iron_hi = C("#c7d4dd")
    rust_d = C("#5e3018")
    rust = C("#96502a")
    rust_l = C("#c47a43")
    flesh_d = C("#4a1f2a")
    flesh = C("#823a41")
    flesh_l = C("#b65a56")
    flesh_hi = C("#e08c7a")
    stitch = C("#efdcb2")
    amber = C("#ffb347")
    amber_hi = C("#ffe9a8")
    yellow = C("#d9a02c")
    if idle is None:
        bob = [0, -1, 0, -1][phase]
        ldx = [0, 3, 0, -3][phase]
        rdx = -ldx
        arm_sw = [0, 1, 0, -1][phase]
        bright = True
    else:
        bob = [0, -1][idle]
        ldx = rdx = arm_sw = 0
        bright = idle == 0

    # ---- behind: massive clamp arm (left side of the body) ----
    sh = (10, 24 + bob)
    el = (7, 32 + bob + arm_sw)
    hand = (8 + arm_sw, 38 + bob)
    limb(s, sh, el, 5, ink, iron_d, None)
    limb(s, el, hand, 6, ink, iron, iron_l)
    # hydraulic pistons
    s.thick_line((9, 24 + bob), (8, 37 + bob), 1, rust_d)
    s.thick_line((11, 25 + bob), (10, 36 + bob), 1, iron_l)
    # clamp jaws (two spread pincers)
    s.poly([(4, 38 + bob), (9, 38 + bob), (12, 44 + bob), (8, 43 + bob), (5, 40 + bob)], ink)
    s.poly([(5, 38 + bob), (8, 38 + bob), (10, 42 + bob), (8, 41 + bob)], iron_l)
    s.poly([(10, 38 + bob), (13, 39 + bob), (15, 44 + bob), (12, 42 + bob)], ink)
    s.poly([(11, 39 + bob), (12, 40 + bob), (13, 42 + bob)], iron)
    s.px(11, 42 + bob, rust)
    s.rect(8, 38 + bob, 10, 39 + bob, iron_m)

    # ---- legs / armoured boots ----
    def leg(hx, dx, lift, near):
        fy = 44 - lift
        top = 34 + bob
        kx = hx + dx // 2
        s.thick_line((hx, top + 2), (kx, 39), 7, ink)
        s.thick_line((hx, top + 2), (kx, 39), 5, iron_d if near else iron)
        s.thick_line((hx - 1, top + 2), (hx - 1, 36), 1, iron_m if near else iron_d)
        s.thick_line((kx, 39), (kx + dx, fy - 1), 5, ink)
        s.thick_line((kx, 39), (kx + dx, fy - 2), 3, iron if near else iron_d)
        s.px(kx, 39, iron_l if near else iron)
        # boot
        fx = kx + dx
        s.rect(fx - 4, fy - 2, fx + 3, fy + 1, ink)
        s.rect(fx - 3, fy - 2, fx + 2, fy, iron if near else iron_d)
        s.rect(fx - 3, fy - 2, fx + 1, fy - 2, iron_l if near else iron)
        s.rect(fx - 3, fy + 1, fx + 3, fy + 1, ink)
        s.px(fx + 2, fy, rust)
        s.px(fx - 1, fy - 1, rust_l)
        if bright:
            s.px(fx, fy + 1, yellow)

    leg(17, ldx, 1 if ldx > 0 else 0, False)
    leg(31, rdx, 1 if rdx > 0 else 0, True)

    # ---- massive torso fused with scrap plates ----
    s.ellipse(24, 27 + bob, 15.0, 12.0, ink)
    s.ellipse(24, 27 + bob, 14.2, 11.2, iron_d)
    s.ellipse(24, 26.2 + bob, 12.8, 10.2, iron)
    # upper chest plate
    s.poly([(12, 20 + bob), (35, 19 + bob), (33, 25 + bob), (15, 26 + bob)], ink)
    s.poly([(13, 21 + bob), (34, 20 + bob), (32, 24 + bob), (16, 25 + bob)], iron_m)
    s.poly([(14, 21 + bob), (24, 20 + bob), (22, 22 + bob), (16, 23 + bob)], iron_l)
    s.rect(15, 22 + bob, 18, 22 + bob, rust_l)
    # flesh window cut into the cuirass
    s.ellipse(24, 28 + bob, 6.0, 7.0, ink)
    s.ellipse(24, 28 + bob, 5.3, 6.3, flesh_d)
    s.ellipse(24, 28 + bob, 4.6, 5.6, flesh)
    s.ellipse(23, 26.5 + bob, 2.2, 3.0, flesh_l)
    s.ellipse(22.4, 25.5 + bob, 1.2, 1.5, flesh_hi)
    # stitches down the seam (alternating pale bars)
    for i, yy in enumerate(range(23, 34, 2)):
        s.rect(20, yy + bob, 27, yy + bob, ink)
        for xx in (20, 22, 24, 26):
            if (xx + i) % 4 != 0:
                s.px(xx + (1 if i % 2 else 0), yy + bob, stitch)
        s.px(21 + (i % 3), yy + bob + 1, flesh_d)
    s.rect(23, 24 + bob, 24, 31 + bob, flesh_d)
    # lower belly plate
    s.ellipse(24, 34 + bob, 10, 4.2, ink)
    s.ellipse(24, 33.5 + bob, 9, 3.4, iron_d)
    s.rect(18, 32 + bob, 29, 33 + bob, iron)
    for xx in (19, 23, 27, 30):
        s.px(xx, 33 + bob, iron_hi)
    # side iron ribs framing the window
    for side in (-1, 1):
        x = 24 + side * 8
        s.thick_line((x, 21 + bob), (24 + side * 10, 33 + bob), 3, ink)
        s.thick_line((x, 22 + bob), (24 + side * 10, 32 + bob), 1, iron_l)
        s.px(x, 24 + bob, rust_l)
        s.px(x + side, 28 + bob, rust)

    # ---- hunched head: steel skullcap + stitched jaw + one amber eye ----
    s.rect(23, 16 + bob, 29, 19 + bob, ink)
    s.ellipse(27, 13 + bob, 6.2, 5.4, ink)
    s.ellipse(27, 13 + bob, 5.4, 4.6, iron_d)
    s.ellipse(26.5, 11.5 + bob, 4.8, 3.6, iron_m)
    s.ellipse(25.5, 10.5 + bob, 3.0, 1.8, iron_l)
    s.rect(23, 14 + bob, 31, 17 + bob, ink)
    s.rect(24, 14 + bob, 30, 15 + bob, flesh)
    s.rect(25, 18 + bob, 29, 19 + bob, flesh_d)
    s.px(25, 16 + bob, stitch)
    s.px(28, 16 + bob, stitch)
    s.rect(25, 17 + bob, 27, 17 + bob, flesh_l)
    # single goggle eye
    s.rect(27, 12 + bob, 30, 14 + bob, ink)
    s.rect(28, 12 + bob, 29, 13 + bob, amber if bright else C("#a06a25"))
    s.px(28, 12 + bob, amber_hi if bright else amber)
    s.px(27, 11 + bob, rust)
    # breathing hose to the back
    for k in range(4):
        s.rect(20 - k, 15 + bob + k, 21 - k, 16 + bob + k, ink)
        s.px(20 - k, 15 + bob + k, iron_l)
    # scar on the cap
    s.thick_line((30, 9 + bob), (33, 12 + bob), 1, ink)
    s.px(31, 11 + bob, stitch)

    # ---- scrapped pauldrons with spikes ----
    for side, cx0 in ((-1, 9), (1, 39)):
        s.ellipse(cx0, 21 + bob, 7.0, 6.0, ink)
        s.ellipse(cx0, 21 + bob, 6.0, 5.0, iron_d)
        s.ellipse(cx0, 20 + bob, 5.0, 3.8, iron_m)
        s.ellipse(cx0 - 1.5 * side, 19 + bob, 3.0, 1.8, iron_l)
        s.px(cx0 - 3, 19 + bob, iron_hi)
        s.px(cx0 + 1, 23 + bob, rust_l)
        s.px(cx0 + 3, 22 + bob, rust)
        s.px(cx0 - 2, 24 + bob, ink)
        # inward spike
        s.poly([(cx0 + side * 4, 16 + bob), (cx0 + side * 7, 12 + bob), (cx0 + side * 3, 18 + bob)], ink)
        s.poly([(cx0 + side * 4, 16 + bob), (cx0 + side * 6, 13 + bob), (cx0 + side * 4, 18 + bob)], iron_l)
        s.px(cx0 + side * 5, 14 + bob, iron_hi)

    # ---- front: great scrap tower shield covering the right arm ----
    ox = 2
    oy = bob
    pts_o = [(33 + ox, 23 + oy), (44 + ox, 21 + oy), (47 + ox, 28 + oy), (46 + ox, 36 + oy), (44 + ox, 42 + oy), (37 + ox, 43 + oy), (34 + ox, 38 + oy), (35 + ox, 31 + oy)]
    pts_i = [(34 + ox, 24 + oy), (43 + ox, 22 + oy), (46 + ox, 28 + oy), (45 + ox, 36 + oy), (43 + ox, 41 + oy), (38 + ox, 42 + oy), (35 + ox, 37 + oy), (36 + ox, 31 + oy)]
    # keep the shield inside the 48px canvas
    pts_o = [(min(x, 47), y) for x, y in pts_o]
    pts_i = [(min(x, 47), y) for x, y in pts_i]
    s.poly(pts_o, ink)
    s.poly(pts_i, iron_d)
    s.poly([(35 + ox, 25 + oy), (43 + ox, 23 + oy), (45 + ox, 27 + oy), (37 + ox, 29 + oy)], iron_m)
    s.poly([(36 + ox, 25 + oy), (42 + ox, 24 + oy), (44 + ox, 26 + oy), (37 + ox, 27 + oy)], iron_l)
    # rivets
    for rx, ry in ((37, 27), (43, 25), (44, 31), (43, 38), (39, 40), (37, 35)):
        s.px(rx + ox, ry + oy, iron_hi)
        s.px(rx + ox, ry + 1 + oy, rust)
    # rust streaks
    s.rect(39 + ox, 31 + oy, 40 + ox, 36 + oy, rust_d)
    s.px(39 + ox, 32 + oy, rust_l)
    s.px(40 + ox, 35 + oy, rust)
    s.px(42 + ox, 40 + oy, ink)
    # painted hazard chevrons
    for k in range(4):
        s.rect(38 + ox + k * 2, 32 + oy + k, 39 + ox + k * 2, 33 + oy + k, yellow if k % 2 == 0 else ink)
        s.rect(39 + ox + k * 2, 32 + oy + k, 40 + ox + k * 2, 32 + oy + k, yellow if k % 2 == 0 else iron_d)
    # central emblem: old welded plate with crossed bars
    s.rect(40 + ox, 27 + oy, 42 + ox, 29 + oy, ink)
    s.rect(41 + ox, 27 + oy, 41 + ox, 29 + oy, rust_l)
    s.rect(40 + ox, 28 + oy, 42 + ox, 28 + oy, rust)
    # jagged bottom-edge scrap
    s.poly([(37 + ox, 41 + oy), (40 + ox, 44 + oy), (41 + ox, 41 + oy)], iron)
    s.px(38 + ox, 41 + oy, iron_l)
    # top spikes
    s.poly([(39 + ox, 23 + oy), (41 + ox, 19 + oy), (42 + ox, 23 + oy)], ink)
    s.poly([(40 + ox, 23 + oy), (41 + ox, 20 + oy), (41 + ox, 23 + oy)], iron_l)
    s.poly([(44 + ox, 22 + oy), (46 + ox, 18 + oy), (46 + ox, 22 + oy)], ink)
    s.px(45 + ox, 20 + oy, iron_l)

    s.outline(ink)
    # ember / steam flecks around the exhaust pipe
    if bright:
        s.px(18, 12 + bob, amber)
        s.px(15, 9 + bob, rust_l)
        if phase % 2 == 0:
            s.px(13, 6 + bob, amber_hi)
    return s.img


# ==========================================================================
# 5. magma_hound 熔岩猎犬 (40x32)
# ==========================================================================
def magma_hound(phase, idle=None):
    s = Sprite(40, 32)
    ink = C("#120a0b")
    rock_d = C("#1f1415")
    rock = C("#35221e")
    rock_l = C("#5a372a")
    rock_hi = C("#8a5638")
    lava_d = C("#a62a0c")
    lava = C("#ff5a1f")
    lava_hi = C("#ffb347")
    core = C("#ffe9a8")
    tooth = C("#ffd9a0")
    if idle is None:
        bob = [0, -1, 0, -1][phase]
        stride = [0, 2, 0, -2][phase]
        tail_sw = [0, 1, 0, -1][phase]
        bright = True
    else:
        bob = [0, -1][idle]
        stride = 0
        tail_sw = [0, 1][idle]
        bright = idle == 0

    # tail (behind)
    s.thick_line((8, 17 + bob), (4, 14 + bob + tail_sw), 4, ink)
    s.thick_line((4, 14 + bob + tail_sw), (2, 9 + bob + tail_sw // 2), 3, ink)
    s.thick_line((8, 17 + bob), (4, 14 + bob + tail_sw), 2, rock)
    s.thick_line((4, 14 + bob + tail_sw), (2, 9 + bob + tail_sw // 2), 1, rock_l)
    s.px(1, 8 + bob + tail_sw // 2, lava if bright else lava_d)
    s.px(2, 7 + bob + tail_sw // 2, lava_hi)
    s.px(2, 10 + bob, rock_l)

    # far-side legs
    def leg(hx, dx, lift, col, hi):
        hy = 20 + bob
        fx = hx + dx
        fy = 29 - lift
        s.thick_line((hx, hy), (hx + dx // 2, 25), 4, ink)
        s.thick_line((hx + dx // 2, 25), (fx, fy - 1), 4, ink)
        s.thick_line((hx, hy), (hx + dx // 2, 25), 2, col)
        s.thick_line((hx + dx // 2, 25), (fx, fy - 1), 2, col)
        s.rect(fx - 2, fy, fx + 2, fy + 1, ink)
        s.rect(fx - 2, fy, fx + 1, fy, col)
        s.rect(fx - 1, fy, fx, fy, hi)
        s.px(fx + 2, fy, col)
        s.px(fx - 1, fy, lava_d)
        s.px(fx, fy, lava if hi and bright else lava_d)

    leg(26, -stride, 1 if -stride > 0 else 0, rock_d, rock)      # far front
    leg(11, stride, 1 if stride > 0 else 0, rock_d, rock)        # far back

    # body: basalt hound torso
    s.ellipse(18, 17 + bob, 12.4, 7.4, ink)
    s.ellipse(18, 17 + bob, 11.6, 6.6, rock_d)
    s.ellipse(18, 16.2 + bob, 11.2, 6.0, rock)
    # back ridge highlight
    s.ellipse(16, 12 + bob, 8.5, 2.2, rock_l)
    s.ellipse(14, 11.4 + bob, 4.5, 1.2, rock_hi)
    s.px(8, 13 + bob, rock_hi)
    s.px(26, 13 + bob, rock_l)
    # belly shadow
    s.ellipse(18, 21 + bob, 9, 2, rock_d)

    # dorsal spikes (behind/hugging the back)
    for sx0, sy0, h in ((10, 12, 4), (15, 11, 6), (21, 11, 5), (26, 13, 4)):
        s.poly([(sx0 - 2, sy0 + bob), (sx0 + 1, sy0 - h + bob), (sx0 + 2, sy0 + bob)], ink)
        s.poly([(sx0 - 1, sy0 + bob), (sx0 + 1, sy0 - h + 1 + bob), (sx0 + 1, sy0 + bob)], rock_l)
        s.px(sx0, sy0 - 1 + bob, rock_hi)
        s.px(sx0, sy0 - h + 2 + bob, lava if bright else lava_d)

    # glowing magma fissures across the flank
    cracks = [((8, 17), (11, 20), (14, 17), (18, 20), (22, 17), (25, 19)),
              ((12, 14), (15, 16), (16, 19)),
              ((21, 14), (20, 16), (23, 17))]
    for line in cracks:
        pts = [(x, y + bob) for x, y in line]
        for a, b in zip(pts, pts[1:]):
            s.thick_line(a, b, 3, ink)
        for a, b in zip(pts, pts[1:]):
            s.thick_line(a, b, 1, lava if bright else lava_d)
        for i, (x, y) in enumerate(pts):
            if i % 2 == 1:
                s.px(x, y, lava_hi)
        # little side branch glowing
        x0, y0 = pts[1]
        s.px(x0, y0 + 1, lava)
        s.px(x0 + 1, y0 + 1, lava_hi if bright else lava)

    # near-side legs
    leg(30, stride, 1 if stride > 0 else 0, rock_l, rock_hi)      # near front
    leg(10, -stride, 1 if -stride > 0 else 0, rock_l, rock_hi)    # near back
    # shoulder armour scutes
    s.ellipse(11, 18 + bob, 3.0, 3.2, ink)
    s.ellipse(11, 18 + bob, 2.2, 2.4, rock_l)
    s.px(10, 17 + bob, rock_hi)
    s.ellipse(28, 18 + bob, 3.2, 3.4, ink)
    s.ellipse(28, 18 + bob, 2.4, 2.6, rock_l)
    s.px(27, 17 + bob, rock_hi)
    s.px(28, 20 + bob, lava)

    # head: upper skull + hinged lower jaw with furnace maw
    s.ellipse(31, 14 + bob, 6.8, 5.6, ink)
    s.ellipse(30, 13 + bob, 6.0, 4.6, rock)
    s.ellipse(29.5, 12 + bob, 4.8, 2.4, rock_l)
    s.ellipse(28, 11 + bob, 2.4, 1.2, rock_hi)
    # snout
    s.poly([(33, 12 + bob), (38, 14 + bob), (37, 17 + bob), (31, 17 + bob)], ink)
    s.poly([(33, 13 + bob), (37, 14 + bob), (36, 16 + bob), (31, 16 + bob)], rock_l)
    s.px(36, 14 + bob, rock_hi)
    s.px(35, 15 + bob, lava_d)
    # horns / ears
    s.poly([(27, 10 + bob), (25, 5 + bob), (30, 8 + bob)], ink)
    s.poly([(27, 9 + bob), (26, 6 + bob), (29, 8 + bob)], rock_l)
    s.px(26, 6 + bob, rock_hi)
    s.poly([(33, 9 + bob), (35, 5 + bob), (35, 10 + bob)], ink)
    s.px(34, 7 + bob, rock_l)
    # eye + brow
    s.rect(30, 11 + bob, 33, 11 + bob, ink)
    if bright:
        s.rect(31, 11 + bob, 32, 12 + bob, lava_hi)
        s.px(31, 11 + bob, core)
        s.px(32, 13 + bob, lava)
        s.px(29, 12 + bob, lava_d)
    else:
        s.rect(31, 12 + bob, 32, 12 + bob, lava)
        s.px(31, 12 + bob, lava_hi)
    # open maw
    s.poly([(28, 17 + bob), (37, 17 + bob), (36, 20 + bob), (30, 21 + bob), (27, 19 + bob)], ink)
    s.poly([(29, 17 + bob), (36, 17 + bob), (35, 19 + bob), (30, 20 + bob)], C("#3d0d08"))
    s.ellipse(32.5, 18.6 + bob, 3.0, 1.6, lava_d)
    s.ellipse(32.5, 18.6 + bob, 2.2, 1.0, lava if bright else lava_d)
    s.rect(31, 18 + bob, 33, 18 + bob, lava_hi)
    s.px(32, 18 + bob, core)
    # upper teeth
    for tx in (29, 32, 35):
        s.px(tx, 17 + bob, tooth)
    # lower jaw
    s.poly([(28, 20 + bob), (36, 20 + bob), (35, 23 + bob), (30, 24 + bob), (27, 22 + bob)], ink)
    s.poly([(29, 21 + bob), (35, 21 + bob), (34, 22 + bob), (30, 23 + bob), (28, 22 + bob)], rock_d)
    s.px(30, 21 + bob, rock_l)
    s.px(33, 21 + bob, tooth)
    s.px(31, 21 + bob, tooth)
    # ember drool
    if bright:
        s.px(34, 22 + bob, lava)
        s.px(35, 23 + bob, lava_d)

    s.outline(ink)
    # flying embers (drawn after outline as pure light)
    if bright:
        s.px(20 + phase, 6 + bob, lava_hi)
        s.px(23 + phase, 4 + bob, lava)
        s.px(18 - phase, 4 + bob, core)
        s.px(35 - phase, 9 + bob, lava_hi)
    else:
        s.px(21, 7 + bob, lava_d)
        s.px(35, 11 + bob, lava)
    return s.img


# ==========================================================================
# 6. magma_crawler 熔岩爬行者 (38x38)
# ==========================================================================
def magma_crawler(phase, idle=None):
    s = Sprite(38, 38)
    ink = C("#120a0b")
    rock_d = C("#1f1415")
    rock = C("#35221e")
    rock_l = C("#5a372a")
    rock_hi = C("#8a5638")
    ash = C("#6e5a52")
    ash_l = C("#9a8378")
    lava_d = C("#a62a0c")
    lava = C("#ff5a1f")
    lava_hi = C("#ffb347")
    core = C("#ffe9a8")
    if idle is None:
        bob = [0, -1, 0, -1][phase]
        stride = [0, 2, 0, -2][phase]
        glow = 0
        ember = 0
    else:
        bob = [0, -1][idle]
        stride = 0
        glow = idle
        ember = idle

    # far legs
    def leg(hx, dx, lift, col, hi, claw=True):
        top = 28 + bob
        fx = hx + dx
        fy = 34 - lift
        s.thick_line((hx, top), (fx, fy - 1), 4, ink)
        s.thick_line((hx, top), (fx, fy - 1), 2, col)
        s.rect(fx - 2, fy, fx + 2, fy + 1, ink)
        s.rect(fx - 2, fy, fx + 1, fy, col)
        s.px(fx, fy, hi)
        if claw:
            s.px(fx + 2, fy + 1, ash_l)
            s.px(fx - 2, fy + 1, ash)

    leg(13, -stride, 1 if -stride > 0 else 0, rock_d, rock)
    leg(27, stride, 1 if stride > 0 else 0, rock_d, rock)
    leg(17, stride, 1 if stride > 0 else 0, rock_d, rock)
    leg(11, -stride, 1 if -stride > 0 else 0, rock_d, rock)

    # furnace gut / lower body
    s.ellipse(20, 26 + bob, 12.5, 7.0, ink)
    s.ellipse(20, 25.5 + bob, 11.8, 6.2, rock_d)
    s.ellipse(19.5, 25 + bob, 11.0, 5.4, rock)
    # belly plates with molten seams
    for seg in [((11, 26), (15, 29), (20, 27), (25, 29), (30, 26)), ((12, 24), (16, 26), (21, 24))]:
        pts = [(x, y + bob) for x, y in seg]
        for a, b in zip(pts, pts[1:]):
            s.thick_line(a, b, 3, rock_d)
        for a, b in zip(pts, pts[1:]):
            s.thick_line(a, b, 1, lava_d)
        for i, (x, y) in enumerate(pts):
            if i % 2 == 0:
                s.px(x, y, lava if TRUE else lava_d)
    s.ellipse(15, 27 + bob, 4, 1.6, rock_l)
    s.ellipse(20, 24 + bob, 3.4, 1.4, rock_l)

    # near legs
    leg(14, stride, 1 if stride > 0 else 0, rock_l, rock_hi)
    leg(24, -stride, 1 if -stride > 0 else 0, rock_l, rock_hi)
    # stubby claw arms / mandibles near the mouth
    s.thick_line((29, 26 + bob), (33, 30 + bob), 4, ink)
    s.thick_line((29, 26 + bob), (33, 30 + bob), 2, rock_l)
    s.px(33, 31 + bob, ash_l)
    s.px(34, 30 + bob, ash_l)
    s.px(31, 27 + bob, lava)

    # great cracked basalt shell leaning over the back
    s.ellipse(17, 19 + bob, 13.4, 12.0, ink)
    s.ellipse(17, 19 + bob, 12.6, 11.2, rock_d)
    s.ellipse(17, 18.5 + bob, 11.8, 10.0, rock)
    s.ellipse(15, 14 + bob, 7.5, 4.6, rock_l)
    s.ellipse(12.5, 12 + bob, 4.2, 2.0, rock_hi)
    # shell rim shading
    s.arc(17, 19 + bob, 11.6, 20, 160, rock_l)
    s.arc(17, 19 + bob, 12.3, 30, 150, rock_d)
    # cracks across the shell
    cracks = [
        [(17, 8), (19, 13), (15, 18), (17, 25)],
        [(10, 15), (15, 18), (11, 21)],
        [(24, 13), (19, 13), (25, 18), (21, 21)],
        [(6, 21), (11, 21), (14, 24)],
    ]
    for line in cracks:
        pts = [(x, y + bob) for x, y in line]
        for a, b in zip(pts, pts[1:]):
            s.thick_line(a, b, 3, rock_d)
        for a, b in zip(pts, pts[1:]):
            s.thick_line(a, b, 1, lava_d)
    # molten lava seams glowing from inside
    seams = [[(19, 14 + bob), (15, 18 + bob), (17, 24 + bob)],
             [(15, 18 + bob), (11, 21 + bob)],
             [(19, 13 + bob), (24, 18 + bob), (21, 21 + bob)]]
    for line in seams:
        for a, b in zip(line, line[1:]):
            s.thick_line(a, b, 1, lava if (glow == 1 or idle is None) else lava_hi)
    s.px(15, 18 + bob, core)
    s.px(17, 24 + bob, lava_hi)
    s.px(24, 18 + bob, lava_hi)
    # crust plates
    for px0, py0 in ((8, 15), (11, 11), (20, 10), (24, 15), (9, 22), (23, 22)):
        s.px(px0, py0 + bob, ash)
        s.px(px0 + 1, py0 + bob, rock_hi)
        s.px(px0, py0 + 1 + bob, rock_d)
    s.px(26, 21 + bob, rock_hi)
    s.px(7, 18 + bob, rock_l)

    # shell spikes (basalt cones)
    for sx0, sy0, h in ((10, 13, 4), (17, 10, 5), (24, 14, 4)):
        s.poly([(sx0 - 2, sy0 + bob), (sx0, sy0 - h + bob), (sx0 + 2, sy0 + bob)], ink)
        s.poly([(sx0 - 1, sy0 + bob), (sx0, sy0 - h + 1 + bob), (sx0 + 1, sy0 + bob)], rock_l)
        s.px(sx0, sy0 - 1 + bob, ash_l)
        s.px(sx0, sy0 - h + 2 + bob, lava_d)
    # exhaust chimney on the shell
    s.thick_line((23, 14 + bob), (27, 8 + bob), 4, ink)
    s.thick_line((23, 14 + bob), (27, 8 + bob), 2, ash)
    s.thick_line((24, 13 + bob), (27, 9 + bob), 1, ash_l)
    s.rect(25, 6 + bob, 29, 8 + bob, ink)
    s.rect(26, 6 + bob, 28, 7 + bob, rock_d)
    s.rect(27, 7 + bob, 28, 7 + bob, lava_hi if ember == 1 else lava)
    s.px(27, 6 + bob, core if ember == 1 else lava_hi)

    # furnace head / maw at the front
    s.ellipse(30, 23 + bob, 7.2, 7.0, ink)
    s.ellipse(30, 23 + bob, 6.4, 6.2, rock)
    s.ellipse(29, 21 + bob, 4.8, 3.2, rock_l)
    s.ellipse(28, 19.6 + bob, 2.6, 1.4, rock_hi)
    # eyes: two narrow ember slits above the maw
    s.rect(26, 20 + bob, 28, 20 + bob, ink)
    s.rect(31, 19 + bob, 33, 19 + bob, ink)
    if glow == 1 or idle is None:
        s.rect(27, 20 + bob, 28, 20 + bob, lava_hi)
        s.rect(32, 19 + bob, 33, 19 + bob, lava_hi)
        s.px(27, 20 + bob, core)
        s.px(32, 19 + bob, core)
    else:
        s.px(27, 20 + bob, lava)
        s.px(32, 19 + bob, lava)
    # glowing furnace maw
    maw_r = 4.4 if (glow == 1 or idle is None) else 4.0
    s.ellipse(32, 25 + bob, maw_r + 0.8, maw_r + 0.4, ink)
    s.ellipse(32, 25 + bob, maw_r, maw_r - 0.4, lava_d)
    s.ellipse(32, 25 + bob, maw_r - 1.0, maw_r - 1.3, lava)
    s.ellipse(32, 25 + bob, maw_r - 2.0, maw_r - 2.4, lava_hi)
    s.ellipse(32, 25 + bob, maw_r - 3.2, maw_r - 3.5, core)
    # maw ring teeth
    for ang in (200, 235, 270, 305, 340, 20):
        import math
        tx = round(32 + math.cos(math.radians(ang)) * (maw_r - 0.3))
        ty = round(25 + bob + math.sin(math.radians(ang)) * (maw_r - 0.6))
        s.px(tx, ty, ink)
    # lower chin plate
    s.arc(32, 26 + bob, 5.2, 30, 150, rock_l)
    s.arc(32, 26 + bob, 5.8, 40, 140, rock_hi)
    s.px(29, 31 + bob, rock_l)
    s.px(34, 30 + bob, ash)

    s.outline(ink)

    # live embers / smoke from the chimney and maw
    if glow == 1 or idle is None:
        s.px(29 + phase, 3 + bob, lava_hi)
        s.px(31 - phase, 1 + bob, lava)
        s.px(35, 18 + bob, lava_hi)
        s.px(36, 16 + bob, lava)
        s.px(34, 15 + bob, core)
    else:
        s.px(29, 4 + bob, lava)
        s.px(36, 20 + bob, lava_d)
    return s.img


TRUE = True

GENERATORS = {
    "patrol_bot": (patrol_bot, (34, 34)),
    "saber_android": (saber_android, (32, 36)),
    "arc_weaver": (arc_weaver, (40, 44)),
    "bulwark_frame": (bulwark_frame, (48, 48)),
    "magma_hound": (magma_hound, (40, 32)),
    "magma_crawler": (magma_crawler, (38, 38)),
}


def main(only=None):
    wrote = 0
    for kind, (fn, (w, h)) in GENERATORS.items():
        if only and kind not in only:
            continue
        outdir = ART / kind / "frames"
        outdir.mkdir(parents=True, exist_ok=True)
        for phase in range(4):
            img = fn(phase, None)
            assert img.size == (w, h), (kind, img.size)
            check(img, kind)
            img.save(outdir / f"walk_{phase}.png")
            wrote += 1
        for i in range(2):
            img = fn(0, i)
            assert img.size == (w, h), (kind, img.size)
            check(img, kind)
            img.save(outdir / f"idle_{i}.png")
            wrote += 1
        print(f"{kind}: 6 frames {w}x{h}")
    build_preview()
    print("wrote", wrote, "frames")


def check(img, kind):
    px = img.load()
    opaque = sum(1 for y in range(img.height) for x in range(img.width) if px[x, y][3] > 0)
    if opaque < img.width * img.height * 0.15:
        raise SystemExit(f"{kind}: suspiciously empty frame ({opaque} px)")
    corners = [px[0, 0][3], px[img.width - 1, 0][3], px[0, img.height - 1][3], px[img.width - 1, img.height - 1][3]]
    if any(corners):
        # allow corner pixels only if they are outline; warn instead of failing
        print(f"WARN {kind}: corner opaque {corners}")


def build_preview(scale=4, only=None):
    names = [k for k in GENERATORS if (not only or k in only)]
    frames = ["walk_0", "walk_1", "walk_2", "walk_3", "idle_0", "idle_1"]
    cell = 48 * scale
    pad = 16
    label_w = 240
    row_h = cell + pad
    width = label_w + len(frames) * (cell + pad) + pad
    height = 70 + len(names) * row_h
    out = Image.new("RGBA", (width, height), C("#151a24"))
    d = ImageDraw.Draw(out)
    try:
        font = ImageFont.truetype("/System/Library/Fonts/PingFang.ttc", 22)
        font_s = ImageFont.truetype("/System/Library/Fonts/PingFang.ttc", 16)
    except Exception:
        font = ImageFont.load_default()
        font_s = font
    d.text((pad, 18), "IRON FOUNDRY - six dedicated enemy sprite sets (4x)", font=font, fill=C("#f2e6cf"))
    for r, kind in enumerate(names):
        y0 = 70 + r * row_h
        d.text((pad, y0 + 10), kind, font=font, fill=C("#ffd08a"))
        d.text((pad, y0 + 42), f"{GENERATORS[kind][1][0]}x{GENERATORS[kind][1][1]}  idle 0-1 / walk 0-3", font=font_s, fill=C("#9fb0c4"))
        for c, fr in enumerate(frames):
            p = ART / kind / "frames" / f"{fr}.png"
            if not p.exists():
                continue
            im = Image.open(p).convert("RGBA")
            im = im.resize((im.width * scale, im.height * scale), Image.NEAREST)
            x = label_w + c * (cell + pad)
            # checker tile for transparency
            for ty in range(0, cell, 16):
                for tx in range(0, cell, 16):
                    col = C("#1d2430") if (tx // 16 + ty // 16) % 2 == 0 else C("#232c3a")
                    d.rectangle([x + tx, y0 + ty, x + tx + 15, y0 + ty + 15], fill=col)
            out.alpha_composite(im, (x + (cell - im.width) // 2, y0 + (cell - im.height) // 2))
            d.text((x + 4, y0 + cell - 2), fr, font=font_s, fill=C("#8d9cb0"))
    out.convert("RGB").save(PREVIEW)
    print("preview ->", PREVIEW)


if __name__ == "__main__":
    import sys
    main(set(sys.argv[1:]) or None)
