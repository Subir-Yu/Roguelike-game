#!/usr/bin/env python3
"""生成六名 Boss 的多帧像素美术（72×88，透明底）。

用法:
  python3 tools/gen_boss_art.py            # 生成全部 Boss 帧到 assets/art/characters/<kind>/frames
  python3 tools/gen_boss_art.py --sheet /tmp/boss_sheet.png   # 额外输出对照表

每个 Boss 的帧结构（Enemy._build_visuals / GameData.ENEMIES 的 attack_anims 读取）：
  idle_0..3            4 帧待机呼吸
  dash_0..3            直线冲锋（蓄势→压身→突进→收势）
  slash_0..2           近身斩击（举刃→横斩→收刃）
  spin_0..3            旋身范围技（刀轮 / 法环四向）
  cast_0..3            术法 / 弹幕起手（聚气→聚气→爆光→推出）
  slam_0..3            地面重击（高举→砸地→地裂→余波）
  hit_0..2             受击硬直（后仰→卸力→回身）
  death_0..5           力竭倒地（坍缩→倾覆→碎散成灵息）

另外在 `assets/art/characters/<kind>/portrait.png` 输出 4 倍放大的半身立绘
（取 idle_0 上半身，288×248，透明底），用于 Boss 登场横幅。

第三方依赖：Pillow（本机使用内置 Pillow 的 Python 运行）。
"""
import math
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

W, H = 72, 88
OUTLINE = (20, 10, 24, 255)
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


# ------------------------------------------------------------------ helpers
def clamp(v, lo=0, hi=255):
    return max(lo, min(hi, int(round(v))))


def mix(a, b, t):
    return tuple(clamp(a[k] + (b[k] - a[k]) * t) for k in range(3)) + (255,)


def rgba(c, a=255):
    return (c[0], c[1], c[2], a)


def rot(origin, deg, length):
    a = math.radians(deg)
    return (origin[0] + math.cos(a) * length, origin[1] + math.sin(a) * length)


def thick_line(d, p1, p2, col, width):
    d.line([p1, p2], fill=col, width=int(round(width)))
    r = width * 0.5
    for p in (p1, p2):
        d.ellipse([p[0] - r, p[1] - r, p[0] + r, p[1] + r], fill=col)


def ell(d, cx, cy, rx, ry, fill, outline=None, width=1):
    d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=fill, outline=outline, width=width)


def outline_layer(img, color=OUTLINE, px=1):
    alpha = img.getchannel("A").point(lambda v: 255 if v > 36 else 0)
    dil = alpha.filter(ImageFilter.MaxFilter(px * 2 + 1))
    base = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    solid = Image.new("RGBA", (W, H), color)
    base.paste(solid, (0, 0), dil)
    base.alpha_composite(img)
    return base


def glow_blob(layer, cx, cy, r, color, alpha=120):
    d = ImageDraw.Draw(layer)
    d.ellipse([cx - r * 1.7, cy - r * 1.7, cx + r * 1.7, cy + r * 1.7], fill=rgba(color, int(alpha * 0.28)))
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=rgba(color, alpha))


def fx_line(layer, pts, color, alpha=200, width=2):
    ImageDraw.Draw(layer).line(pts, fill=rgba(color, alpha), width=width)


def fx_arc(layer, cx, cy, r, a0, a1, color, alpha=200, width=3):
    ImageDraw.Draw(layer).arc([cx - r, cy - r, cx + r, cy + r], a0, a1, fill=rgba(color, alpha), width=width)


# ------------------------------------------------------------------ palettes
GUARDIAN = dict(
    dark=(38, 28, 46), mid=(72, 54, 86), light=(122, 102, 138),
    trim=(196, 138, 54), trim_hi=(248, 208, 112),
    cloth=(150, 26, 36), cloth_dark=(86, 14, 24), cloth_hi=(226, 70, 58),
    glow=(255, 96, 80), glow_hi=(255, 196, 156),
    blade=(206, 216, 228), blade_hi=(255, 255, 255), blade_dark=(104, 116, 142),
    wood=(110, 70, 44), wood_hi=(180, 130, 80),
)
ELDER = dict(
    dark=(44, 26, 62), mid=(86, 48, 110), light=(140, 96, 172),
    trim=(206, 160, 72), trim_hi=(255, 224, 140),
    cloth=(96, 28, 110), cloth_dark=(52, 16, 66), cloth_hi=(166, 64, 180),
    glow=(196, 120, 255), glow_hi=(240, 214, 255),
    blade=(150, 100, 60), blade_hi=(216, 170, 110), blade_dark=(78, 48, 34),
    bone=(232, 224, 208), bone_dark=(170, 160, 146),
    wood=(112, 68, 48), wood_hi=(190, 140, 92),
)
LORD = dict(
    dark=(42, 22, 28), mid=(84, 40, 48), light=(140, 78, 82),
    trim=(206, 150, 56), trim_hi=(255, 222, 124),
    cloth=(178, 24, 32), cloth_dark=(96, 12, 20), cloth_hi=(246, 74, 58),
    glow=(255, 72, 56), glow_hi=(255, 194, 146),
    blade=(190, 198, 214), blade_hi=(255, 255, 255), blade_dark=(86, 92, 116),
    wood=(80, 44, 40), wood_hi=(140, 90, 70),
)
FURNACE = dict(
    dark=(42, 40, 46), mid=(82, 76, 74), light=(140, 128, 108),
    trim=(200, 120, 54), trim_hi=(255, 196, 92),
    cloth=(120, 48, 26), cloth_dark=(70, 28, 18), cloth_hi=(240, 120, 40),
    glow=(255, 140, 40), glow_hi=(255, 236, 170),
    blade=(150, 142, 132), blade_hi=(238, 234, 220), blade_dark=(70, 64, 62),
    wood=(70, 50, 40), wood_hi=(120, 92, 70),
)
CORE = dict(
    dark=(26, 34, 56), mid=(56, 84, 126), light=(126, 170, 220),
    trim=(208, 160, 72), trim_hi=(255, 228, 140),
    cloth=(40, 70, 130), cloth_dark=(20, 32, 70), cloth_hi=(90, 150, 230),
    glow=(96, 214, 255), glow_hi=(230, 250, 255),
    blade=(170, 200, 232), blade_hi=(255, 255, 255), blade_dark=(58, 76, 110),
)
OVERSEER = dict(
    dark=(32, 38, 62), mid=(70, 88, 128), light=(140, 166, 206),
    trim=(204, 162, 70), trim_hi=(255, 232, 140),
    cloth=(36, 58, 120), cloth_dark=(20, 30, 72), cloth_hi=(70, 120, 210),
    glow=(110, 214, 255), glow_hi=(230, 250, 255),
    blade=(190, 214, 240), blade_hi=(255, 255, 255), blade_dark=(86, 112, 156),
    wood=(60, 66, 96), wood_hi=(120, 132, 170),
)

STYLES = {
    "boss_guardian": dict(pal=GUARDIAN, helmet="plume", shoulders="spiked", cape=True,
                          robe=False, weapon="saber", dual=True, legs="armor"),
    "boss_elder": dict(pal=ELDER, helmet="hood", shoulders="robed", cape=False,
                       robe=True, weapon="staff", dual=False, legs="robe"),
    "boss_lord": dict(pal=LORD, helmet="crown", shoulders="spiked", cape=True,
                      robe=False, weapon="greatsword", dual=False, legs="armor"),
    "boss_furnace": dict(pal=FURNACE, helmet="mech", shoulders="furnace", cape=False,
                         robe=False, weapon="hammer", dual=False, legs="armor"),
    "boss_overseer": dict(pal=OVERSEER, helmet="emperor", shoulders="royal", cape=True,
                          robe=False, weapon="royal_sword", dual=False, legs="armor"),
}


# ------------------------------------------------------------------ weapons
def draw_saber(d, P, hand, ang, length=28.0, width=5.0, curve=0.22):
    hx, hy = hand
    a = math.radians(ang)
    dx, dy = math.cos(a), math.sin(a)
    nx, ny = -dy, dx
    spine = []
    for k in range(7):
        t = k / 6.0
        s = length * t
        c = curve * length * t * t
        spine.append((hx + dx * s + nx * c, hy + dy * s + ny * c))
    # blade body (two-tone): thick dark core + light edge
    d.line(spine, fill=rgba(P["blade_dark"], 255), width=max(2, int(round(width))))
    inner = []
    for k, pt in enumerate(spine):
        t = k / 6.0
        w = width * 0.30 * (1.0 - 0.7 * t)
        inner.append((pt[0] + nx * w - dx * 2, pt[1] + ny * w - dy * 2))
    d.line(inner, fill=rgba(P["blade"], 255), width=max(1, int(round(width * 0.55))))
    hi = []
    for k, pt in enumerate(spine):
        t = k / 6.0
        w = width * 0.18 * (1.0 - 0.8 * t)
        hi.append((pt[0] + nx * w, pt[1] + ny * w))
    d.line(hi[2:], fill=rgba(P["blade_hi"], 255), width=1)
    # tip glint
    tip = spine[-1]
    ell(d, tip[0], tip[1], 1.4, 1.4, rgba(P["blade_hi"], 255))
    # guard + grip + pommel
    thick_line(d, (hx - nx * 5.5, hy - ny * 5.5), (hx + nx * 5.5, hy + ny * 5.5), rgba(P["trim"], 255), 2.6)
    thick_line(d, (hx - dx * 1, hy - dy * 1), (hx - dx * 7, hy - dy * 7), rgba(P["dark"], 255), 3.4)
    ell(d, hx - dx * 8, hy - dy * 8, 2.2, 2.2, rgba(P["trim_hi"], 255))
    ell(d, hx - dx * 1, hy - dy * 1, 2.4, 2.4, rgba(P["trim"], 255))


def draw_greatsword(d, P, hand, ang, length=40.0, width=9.0):
    hx, hy = hand
    a = math.radians(ang)
    dx, dy = math.cos(a), math.sin(a)
    nx, ny = -dy, dx

    def pt(s, w):
        return (hx + dx * s + nx * w, hy + dy * s + ny * w)

    # broad blade: base width 9 → 7 near tip → point
    poly = [pt(3, -width / 2), pt(length - 7, -width / 2), pt(length, 0),
            pt(length - 7, width / 2), pt(3, width / 2)]
    d.polygon(poly, fill=rgba(P["blade_dark"], 255))
    mid = [pt(4, -width / 2 + 2), pt(length - 8, -width / 2 + 2), pt(length - 2, 0),
           pt(length - 8, width / 2 - 2.5), pt(4, width / 2 - 2.5)]
    d.polygon(mid, fill=rgba(P["blade"], 255))
    d.line([pt(5, -1), pt(length - 8, -1)], fill=rgba(P["blade_hi"], 255), width=1)
    d.line([pt(5, width / 2 - 2), pt(length - 8, width / 2 - 2)], fill=rgba(P["blade_hi"], 200), width=1)
    d.line([pt(6, 0), pt(length - 9, 0)], fill=rgba(P["blade_dark"], 220), width=1)
    # runes along fuller
    for s in (10, 17, 24):
        ell(d, pt(s, 0)[0], pt(s, 0)[1], 1.0, 1.0, rgba(P["glow"], 230))
    # guard / grip / pommel
    thick_line(d, pt(1, -8), pt(1, 8), rgba(P["trim"], 255), 3.4)
    thick_line(d, pt(-1, -5), pt(-1, 5), rgba(P["trim_hi"], 255), 1.2)
    thick_line(d, pt(-1, 0), pt(-11, 0), rgba(P["dark"], 255), 3.6)
    thick_line(d, pt(-4, 0), pt(-9, 0), rgba(P["cloth"], 255), 2.0)
    ell(d, pt(-12, 0)[0], pt(-12, 0)[1], 2.6, 2.6, rgba(P["trim_hi"], 255))


def draw_hammer(d, P, hand, ang, length=30.0, head=15.0):
    hx, hy = hand
    a = math.radians(ang)
    dx, dy = math.cos(a), math.sin(a)
    nx, ny = -dy, dx
    # haft
    thick_line(d, (hx - dx * 5, hy - dy * 5), (hx + dx * length, hy + dy * length), rgba(P["wood"], 255), 4.2)
    thick_line(d, (hx - dx * 4, hy - dy * 4), (hx + dx * (length - 2), hy + dy * (length - 2)), rgba(P["wood_hi"], 255), 1.4)
    # pommel
    ell(d, hx - dx * 6, hy - dy * 6, 2.6, 2.6, rgba(P["trim"], 255))
    # head: big block perpendicular at end
    cx, cy = hx + dx * (length - 1), hy + dy * (length - 1)
    hw, hh = head * 0.55, head * 0.95
    pts = []
    for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        pts.append((cx + nx * hw * sx + dx * hh * sy * -1, cy + ny * hw * sx + dy * hh * sy * -1))
    d.polygon(pts, fill=rgba(P["blade_dark"], 255))
    inner = []
    for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        inner.append((cx + nx * (hw - 1.6) * sx + dx * (hh - 1.8) * sy * -1,
                      cy + ny * (hw - 1.6) * sx + dy * (hh - 1.8) * sy * -1))
    d.polygon(inner, fill=rgba(P["blade"], 255))
    # brass bands + molten core vents
    for k in (-0.55, 0.55):
        p1 = (cx + dx * hh * k - nx * hw, cy + dy * hh * k - ny * hw)
        p2 = (cx + dx * hh * k + nx * hw, cy + dy * hh * k + ny * hw)
        thick_line(d, p1, p2, rgba(P["trim"], 255), 2.2)
    for k in (-0.22, 0.0, 0.22):
        p1 = (cx + dx * hh * k - nx * hw * 0.6, cy + dy * hh * k - ny * hw * 0.6)
        p2 = (cx + dx * hh * k + nx * hw * 0.6, cy + dy * hh * k + ny * hw * 0.6)
        thick_line(d, p1, p2, rgba(P["glow"], 255), 1.8)
    ell(d, cx, cy, 2.0, 2.0, rgba(P["glow_hi"], 255))


def draw_staff(d, P, hand, ang, length=38.0, glow=1.0):
    hx, hy = hand
    a = math.radians(ang)
    dx, dy = math.cos(a), math.sin(a)
    nx, ny = -dy, dx
    # shaft
    thick_line(d, (hx - dx * 9, hy - dy * 9), (hx + dx * (length - 6), hy + dy * (length - 6)), rgba(P["wood"], 255), 3.0)
    thick_line(d, (hx - dx * 8, hy - dy * 8), (hx + dx * (length - 7), hy + dy * (length - 7)), rgba(P["wood_hi"], 255), 1.0)
    # bands
    for s in (-4, 10, 22):
        thick_line(d, (hx + dx * s - nx * 2.4, hy + dy * s - ny * 2.4), (hx + dx * s + nx * 2.4, hy + dy * s + ny * 2.4), rgba(P["trim"], 255), 1.8)
    # head: orb held in crescent claw
    cx, cy = hx + dx * (length - 4), hy + dy * (length - 4)
    r = 5.6
    ell(d, cx, cy, r + 2.0, r + 2.0, rgba(P["dark"], 255))
    # crescent claw arcs
    ImageDraw.Draw(d._image).arc([cx - r - 2, cy - r - 2, cx + r + 2, cy + r + 2], 30, 210, fill=rgba(P["trim_hi"], 255), width=2)
    k = max(0.0, min(1.0, glow))
    orb = mix(P["glow"], P["glow_hi"], 0.25 + 0.5 * k)
    ell(d, cx, cy, r, r, rgba(orb, 255))
    ell(d, cx - 1.5, cy - 1.8, r * 0.5, r * 0.5, rgba(P["glow_hi"], 255))
    ell(d, cx + 1.5, cy + 1.5, r + 1.6, r + 1.6, None, outline=rgba(P["glow"], 160), width=1)


def draw_royal_sword(d, P, hand, ang, length=36.0, width=8.0):
    draw_greatsword(d, P, hand, ang, length=length, width=width)
    # azure halo ring on the guard + wing guard
    hx, hy = hand
    a = math.radians(ang)
    dx, dy = math.cos(a), math.sin(a)
    nx, ny = -dy, dx

    def pt(s, w):
        return (hx + dx * s + nx * w, hy + dy * s + ny * w)
    # wings
    d.polygon([pt(2, -6), pt(-3, -11), pt(1, -14), pt(4, -7)], fill=rgba(P["trim"], 255))
    d.polygon([pt(2, 6), pt(-3, 11), pt(1, 14), pt(4, 7)], fill=rgba(P["trim"], 255))
    d.line([pt(2, -6), pt(0, -12)], fill=rgba(P["trim_hi"], 255), width=1)
    d.line([pt(2, 6), pt(0, 12)], fill=rgba(P["trim_hi"], 255), width=1)
    ell(d, pt(1, 0)[0], pt(1, 0)[1], 2.2, 2.2, rgba(P["glow_hi"], 255))


def draw_gauntlet(d, P, hand, ang, size=6.0):
    hx, hy = hand
    ell(d, hx, hy, size, size, rgba(P["blade_dark"], 255))
    ell(d, hx - 0.8, hy - 0.8, size - 1.4, size - 1.4, rgba(P["blade"], 255))
    ell(d, hx - 1.6, hy - 1.8, size * 0.45, size * 0.45, rgba(P["blade_hi"], 255))
    a = math.radians(ang)
    dx, dy = math.cos(a), math.sin(a)
    nx, ny = -dy, dx
    for k in (-2.4, 0.0, 2.4):
        thick_line(d, (hx + dx * 2 - nx * k, hy + dy * 2 - ny * k), (hx + dx * 5.5 - nx * k, hy + dy * 5.5 - ny * k), rgba(P["trim"], 255), 1.8)


# ------------------------------------------------------------------ heads
def draw_head_plume(d, st, hx, hy, flare=0.0):
    P = st["pal"]
    # flowing red plume behind helmet
    plume = [(hx + 1, hy - 10), (hx - 3, hy - 14), (hx - 8, hy - 16), (hx - 13, hy - 14 + flare * 0.3), (hx - 17 - flare, hy - 10 + flare)]
    rad = [3.2, 3.4, 2.8, 2.2, 1.5]
    for i, (px, py) in enumerate(plume):
        ell(d, px, py, rad[i], rad[i], rgba(P["cloth"] if i % 2 == 0 else P["cloth_hi"], 255))
    ell(d, hx - 5, hy - 15, 1.6, 1.0, rgba(P["cloth_hi"], 255))
    # helmet dome
    ell(d, hx, hy, 8, 9, rgba(P["dark"], 255))
    ell(d, hx - 2, hy - 3, 6, 5.5, rgba(P["mid"], 255))
    ell(d, hx - 3.5, hy - 5.0, 2.6, 2.0, rgba(P["light"], 220))
    # crest holder
    d.polygon([(hx - 3, hy - 9), (hx + 2, hy - 11), (hx + 4, hy - 8), (hx - 2, hy - 6)], fill=rgba(P["trim"], 255))
    thick_line(d, (hx - 2.5, hy - 10), (hx + 2.5, hy - 10.5), rgba(P["trim_hi"], 255), 1.0)
    # face mask
    ell(d, hx, hy + 3, 5.2, 5.8, rgba(P["mid"], 255))
    d.rectangle([hx - 5, hy, hx + 5, hy + 3], fill=rgba(P["light"], 255))
    d.rectangle([hx - 5, hy + 1.2, hx + 5, hy + 3], fill=rgba(P["dark"], 255))
    d.rectangle([hx - 4, hy + 1.5, hx - 1.5, hy + 2.6], fill=rgba(P["glow"], 255))
    d.rectangle([hx + 1.5, hy + 1.5, hx + 4, hy + 2.6], fill=rgba(P["glow"], 255))
    d.rectangle([hx - 4, hy + 1.5, hx - 3, hy + 1.9], fill=rgba(P["glow_hi"], 255))
    d.rectangle([hx + 1.5, hy + 1.5, hx + 2.5, hy + 1.9], fill=rgba(P["glow_hi"], 255))
    # cheek & jaw plate
    d.polygon([(hx - 6, hy + 4), (hx - 3, hy + 5), (hx - 2, hy + 9), (hx, hy + 8), (hx + 2, hy + 9), (hx + 3, hy + 5), (hx + 6, hy + 4), (hx + 4, hy + 9), (hx, hy + 10), (hx - 4, hy + 9)], fill=rgba(P["dark"], 255))
    thick_line(d, (hx - 1.2, hy + 5.5), (hx - 1.2, hy + 8.5), rgba(P["mid"], 255), 1.0)
    thick_line(d, (hx + 1.2, hy + 5.5), (hx + 1.2, hy + 8.5), rgba(P["mid"], 255), 1.0)
    # gold brow trim
    thick_line(d, (hx - 7, hy - 1), (hx + 7, hy - 1), rgba(P["trim"], 255), 1.6)
    ell(d, hx, hy - 2.2, 1.4, 1.4, rgba(P["glow_hi"], 255))


def draw_head_hood(d, st, hx, hy, flare=0.0):
    P = st["pal"]
    # hood outer
    ell(d, hx, hy - 1, 10, 12, rgba(P["cloth_dark"], 255))
    ell(d, hx - 2, hy - 3, 8.4, 9.5, rgba(P["cloth"], 255))
    ell(d, hx - 4.5, hy - 6.5, 4.4, 3.8, rgba(P["cloth_hi"], 220))
    # pointed hood tip curling back
    d.polygon([(hx - 2, hy - 11), (hx - 10 - flare, hy - 15), (hx - 7, hy - 8)], fill=rgba(P["cloth_dark"], 255))
    d.polygon([(hx - 2, hy - 11), (hx - 8 - flare, hy - 13.5), (hx - 5, hy - 9)], fill=rgba(P["cloth"], 255))
    # face shadow
    ell(d, hx + 1, hy + 1, 6, 7, rgba((26, 16, 30), 255))
    ell(d, hx + 1, hy + 2, 5.2, 6.0, rgba((38, 24, 42), 255))
    # glowing eyes
    d.rectangle([hx - 2.5, hy + 0.5, hx, hy + 2.2], fill=rgba(P["glow"], 255))
    d.rectangle([hx + 2.5, hy + 0.5, hx + 5, hy + 2.2], fill=rgba(P["glow"], 255))
    d.rectangle([hx - 1.8, hy + 0.8, hx - 0.8, hy + 1.4], fill=rgba(P["glow_hi"], 255))
    d.rectangle([hx + 3.2, hy + 0.8, hx + 4.2, hy + 1.4], fill=rgba(P["glow_hi"], 255))
    # long beard
    beard = [(hx - 4, hy + 6), (hx + 5, hy + 6), (hx + 4.5, hy + 12), (hx + 2.5, hy + 15), (hx + 0.5, hy + 20), (hx - 1.5, hy + 16), (hx - 4, hy + 12)]
    d.polygon(beard, fill=rgba(P["bone"], 255))
    d.polygon([(hx - 4, hy + 6), (hx - 1, hy + 7), (hx - 2, hy + 14), (hx - 4, hy + 12)], fill=rgba(P["bone_dark"], 255))
    thick_line(d, (hx + 1, hy + 9), (hx + 0.5, hy + 17), rgba(P["bone_dark"], 255), 1.0)
    # mustache
    thick_line(d, (hx - 4, hy + 5), (hx + 5, hy + 5), rgba(P["bone"], 255), 1.8)
    # hood gold trim
    ImageDraw.Draw(d._image).arc([hx - 9, hy - 11, hx + 9, hy + 8], 200, 330, fill=rgba(P["trim"], 255), width=2)
    ell(d, hx + 1, hy - 7, 1.6, 1.6, rgba(P["glow"], 255))
    ell(d, hx + 1, hy - 7, 0.7, 0.7, rgba(P["glow_hi"], 255))


def draw_head_crown(d, st, hx, hy, flare=0.0):
    P = st["pal"]
    # side horns
    d.polygon([(hx - 8, hy - 3), (hx - 17, hy - 10), (hx - 12, hy + 3)], fill=rgba(P["dark"], 255))
    d.polygon([(hx + 8, hy - 3), (hx + 17, hy - 10), (hx + 12, hy + 3)], fill=rgba(P["dark"], 255))
    thick_line(d, (hx - 9, hy - 4), (hx - 15, hy - 9), rgba(P["light"], 255), 1.2)
    thick_line(d, (hx + 9, hy - 4), (hx + 15, hy - 9), rgba(P["light"], 255), 1.2)
    # helm
    ell(d, hx, hy + 1, 8.6, 9, rgba(P["dark"], 255))
    ell(d, hx - 2, hy - 2, 6, 5.4, rgba(P["mid"], 255))
    # face mask
    ell(d, hx, hy + 4, 5.6, 6, rgba(P["light"], 255))
    d.rectangle([hx - 5.5, hy + 2, hx + 5.5, hy + 4.4], fill=rgba(P["dark"], 255))
    d.rectangle([hx - 4.6, hy + 2.4, hx - 1.2, hy + 3.8], fill=rgba(P["glow"], 255))
    d.rectangle([hx + 1.2, hy + 2.4, hx + 4.6, hy + 3.8], fill=rgba(P["glow"], 255))
    d.rectangle([hx - 4.2, hy + 2.6, hx - 2.8, hy + 3.1], fill=rgba(P["glow_hi"], 255))
    d.rectangle([hx + 1.6, hy + 2.6, hx + 3.0, hy + 3.1], fill=rgba(P["glow_hi"], 255))
    # jaw grille
    for k in (-3, -1, 1, 3):
        thick_line(d, (hx + k, hy + 5.5), (hx + k, hy + 8), rgba(P["dark"], 255), 1.0)
    # crown of spikes
    crown = [(hx - 9, hy - 4), (hx - 11, hy - 15), (hx - 6, hy - 9), (hx - 4.5, hy - 19), (hx, hy - 11),
             (hx + 4.5, hy - 19), (hx + 6, hy - 9), (hx + 11, hy - 15), (hx + 9, hy - 4)]
    d.polygon(crown, fill=rgba(P["trim"], 255))
    d.line([(hx - 8, hy - 5), (hx - 10, hy - 13)], fill=rgba(P["trim_hi"], 255), width=1)
    d.line([(hx - 4, hy - 5), (hx - 4, hy - 16)], fill=rgba(P["trim_hi"], 255), width=1)
    d.line([(hx + 4, hy - 5), (hx + 4, hy - 16)], fill=rgba(P["trim_hi"], 255), width=1)
    d.line([(hx + 8, hy - 5), (hx + 10, hy - 13)], fill=rgba(P["trim_hi"], 255), width=1)
    # crown gem
    ell(d, hx, hy - 7, 2.2, 2.2, rgba(P["glow"], 255))
    ell(d, hx - 0.5, hy - 7.6, 0.8, 0.8, rgba(P["glow_hi"], 255))


def draw_head_mech(d, st, hx, hy, flare=0.0):
    P = st["pal"]
    # twin exhaust stacks behind
    for sx, top, w in ((-6.5, hy - 17, 3.4), (4.5, hy - 15, 3.0)):
        d.rectangle([hx + sx - w / 2, top, hx + sx + w / 2, hy - 6], fill=rgba(P["mid"], 255))
        d.rectangle([hx + sx - w / 2, top, hx + sx - w / 2 + 1.2, hy - 6], fill=rgba(P["light"], 255))
        d.rectangle([hx + sx - w / 2 - 0.8, top - 1.5, hx + sx + w / 2 + 0.8, top + 1.6], fill=rgba(P["trim"], 255))
        ell(d, hx + sx, top - 2.6, 1.4, 1.2, rgba(P["glow"], 235))
    # helmet block
    ell(d, hx, hy, 10.5, 9.5, rgba(P["dark"], 255))
    ell(d, hx - 1.5, hy - 2.5, 8.2, 6.4, rgba(P["mid"], 255))
    ell(d, hx - 3.5, hy - 5.2, 3.8, 2.2, rgba(P["light"], 220))
    # rivets
    for rx, ry in ((-7, -3), (7, -3), (-5, 5), (5, 5)):
        ell(d, hx + rx, hy + ry, 1.0, 1.0, rgba(P["trim_hi"], 255))
    # ear caps
    ell(d, hx - 11, hy + 1, 2.6, 3.4, rgba(P["trim"], 255))
    ell(d, hx + 11, hy + 1, 2.6, 3.4, rgba(P["trim"], 255))
    # visor band
    d.rectangle([hx - 8.5, hy - 2.2, hx + 8.5, hy + 2.4], fill=rgba((22, 16, 18), 255))
    d.rectangle([hx - 7, hy - 1.2, hx + 7, hy + 1.3], fill=rgba(P["glow"], 255))
    d.rectangle([hx - 6, hy - 1.0, hx + 6, hy + 0.1], fill=rgba(P["glow_hi"], 255))
    # eye slits cut back in
    d.rectangle([hx - 4.5, hy - 1.2, hx - 2.0, hy + 1.3], fill=rgba(P["glow_hi"], 255))
    d.rectangle([hx + 2.0, hy - 1.2, hx + 4.5, hy + 1.3], fill=rgba(P["glow_hi"], 255))
    # jaw grille
    d.rectangle([hx - 6.5, hy + 3.2, hx + 6.5, hy + 8.2], fill=rgba(P["dark"], 255))
    for k in (-4, -2, 0, 2, 4):
        thick_line(d, (hx + k, hy + 3.6), (hx + k, hy + 7.8), rgba(P["blade_dark"], 255), 1.0)
    thick_line(d, (hx - 7, hy + 3.2), (hx + 7, hy + 3.2), rgba(P["blade_dark"], 255), 1.4)
    # brow plate
    thick_line(d, (hx - 8, hy - 3.5), (hx + 8, hy - 3.5), rgba(P["trim"], 255), 1.6)


def draw_head_emperor(d, st, hx, hy, flare=0.0):
    P = st["pal"]
    # gear halo behind head
    ell(d, hx, hy - 2, 18, 18, None, outline=rgba(P["trim_hi"], 90), width=3)
    ell(d, hx, hy - 2, 14, 14, None, outline=rgba(P["trim"], 200), width=1)
    for k in range(8):
        ang = k * 45 + 22.5
        tx, ty = rot((hx, hy - 2), ang, 18.5)
        ell(d, tx, ty, 2.4, 2.4, rgba(P["trim"], 255))
        ell(d, tx - 0.5, ty - 0.5, 1.0, 1.0, rgba(P["trim_hi"], 255))
    # side hair plates
    d.polygon([(hx - 9, hy - 4), (hx - 12, hy + 8), (hx - 8, hy + 12), (hx - 6, hy + 2)], fill=rgba(P["mid"], 255))
    d.polygon([(hx + 9, hy - 4), (hx + 12, hy + 8), (hx + 8, hy + 12), (hx + 6, hy + 2)], fill=rgba(P["mid"], 255))
    # gold crown
    crown = [(hx - 9, hy - 4), (hx - 10, hy - 12), (hx - 6, hy - 8), (hx - 5, hy - 17), (hx - 1.5, hy - 10),
             (hx + 1.5, hy - 10), (hx + 5, hy - 17), (hx + 6, hy - 8), (hx + 10, hy - 12), (hx + 9, hy - 4)]
    d.polygon(crown, fill=rgba(P["trim"], 255))
    d.line([(hx - 8, hy - 5), (hx - 9, hy - 11)], fill=rgba(P["trim_hi"], 255), width=1)
    d.line([(hx - 4.5, hy - 5), (hx - 4.5, hy - 15)], fill=rgba(P["trim_hi"], 255), width=1)
    d.line([(hx + 4.5, hy - 5), (hx + 4.5, hy - 15)], fill=rgba(P["trim_hi"], 255), width=1)
    d.line([(hx + 8, hy - 5), (hx + 9, hy - 11)], fill=rgba(P["trim_hi"], 255), width=1)
    ell(d, hx, hy - 9, 2.4, 2.4, rgba(P["glow"], 255))
    ell(d, hx - 0.6, hy - 9.6, 0.9, 0.9, rgba(P["glow_hi"], 255))
    # porcelain face
    ell(d, hx, hy + 2, 7.2, 8.2, rgba((242, 232, 212), 255))
    ell(d, hx + 2.5, hy + 3, 3.6, 6.4, rgba((206, 190, 170), 255))
    ell(d, hx - 3.5, hy - 1.5, 2.4, 2.6, rgba((255, 248, 234), 255))
    # brow / eyes
    thick_line(d, (hx - 6, hy - 1), (hx - 1, hy - 2.2), rgba(P["dark"], 255), 1.4)
    thick_line(d, (hx + 2, hy - 2.2), (hx + 6, hy - 1), rgba(P["dark"], 255), 1.4)
    d.rectangle([hx - 5, hy + 0.5, hx - 2, hy + 2.6], fill=rgba((18, 24, 36), 255))
    d.rectangle([hx + 2, hy + 0.5, hx + 5, hy + 2.6], fill=rgba((18, 24, 36), 255))
    d.rectangle([hx - 4.2, hy + 1, hx - 2.8, hy + 1.9], fill=rgba(P["glow"], 255))
    d.rectangle([hx + 2.8, hy + 1, hx + 4.2, hy + 1.9], fill=rgba(P["glow"], 255))
    # forehead sigil
    ell(d, hx, hy - 2.5, 1.0, 1.6, rgba(P["glow"], 255))
    # mouth
    thick_line(d, (hx - 2, hy + 6), (hx + 2, hy + 6), rgba(P["dark"], 255), 1.0)
    # gold cheek guards
    thick_line(d, (hx - 8, hy + 2), (hx - 6.5, hy + 9), rgba(P["trim"], 255), 1.8)
    thick_line(d, (hx + 8, hy + 2), (hx + 6.5, hy + 9), rgba(P["trim"], 255), 1.8)


# ------------------------------------------------------------------ body pieces
def draw_cape(d, P, px, py, gy, flare):
    pts = [(px - 15, py - 13), (px - 20 - flare * 0.5, gy - 4), (px - 16 - flare, gy - 1),
           (px - 10 - flare, gy - 6), (px - 4 - flare, gy - 1), (px + 2, gy - 6), (px + 8 + flare, gy - 1),
           (px + 14 + flare, gy - 6), (px + 19 + flare * 0.5, gy - 2), (px + 15, py - 13)]
    d.polygon(pts, fill=rgba(P["cloth_dark"], 255))
    inner = [(px - 12, py - 10), (px - 16 - flare * 0.4, gy - 8), (px - 11 - flare * 0.6, gy - 8),
             (px - 8, gy - 13), (px - 3, gy - 8), (px - 1, gy - 5), (px - 4, py - 8)]
    d.polygon(inner, fill=rgba(P["cloth"], 255))
    d.line([(px - 9, py - 8), (px - 12 - flare * 0.3, gy - 7)], fill=rgba(P["cloth_hi"], 255), width=1)
    d.line([(px + 6, py - 9), (px + 9 + flare * 0.4, gy - 7)], fill=rgba(P["cloth"], 255), width=2)


def draw_legs_armor(d, P, px, py, gy, squat, stride=0.0):
    for side in (-1, 1):
        s = stride * side
        hip = (px + side * 6.5, py + 2)
        knee = (px + side * (8.5 + squat * 0.55) + s * 0.5, gy - 19 + squat * 0.35)
        foot = (px + side * (9.0 + squat * 0.3) + s, gy - 4)
        thick_line(d, hip, knee, rgba(P["dark"], 255), 10)
        thick_line(d, knee, foot, rgba(P["dark"], 255), 9)
        thick_line(d, (hip[0] - 1.2, hip[1] + 1), (knee[0] - 1.4, knee[1]), rgba(P["mid"], 255), 5)
        thick_line(d, (knee[0] - 1.4, knee[1] + 1), (foot[0] - 1.4, foot[1] - 2), rgba(P["mid"], 255), 4)
        thick_line(d, (hip[0] - 2.2, hip[1] + 2), (knee[0] - 2.6, knee[1] - 2), rgba(P["light"], 230), 1.4)
        # knee plate
        ell(d, knee[0], knee[1], 3.6, 3.2, rgba(P["mid"], 255))
        ell(d, knee[0] - 0.6, knee[1] - 0.8, 2.2, 1.8, rgba(P["light"], 220))
        ell(d, knee[0], knee[1] + 0.2, 1.2, 1.2, rgba(P["trim"], 255))
        # boot
        ell(d, foot[0] + side * 1.2, foot[1], 6.2, 3.8, rgba(P["dark"], 255))
        ell(d, foot[0] + side * 1.6, foot[1] - 0.6, 5.0, 2.6, rgba(P["mid"], 255))
        thick_line(d, (foot[0] + side * 0.5, foot[1] - 1.8), (foot[0] + side * 5.0, foot[1] - 1.2), rgba(P["trim"], 255), 1.4)
        ell(d, foot[0] + side * 4.0, foot[1] - 2.2, 1.2, 1.0, rgba(P["trim_hi"], 255))


def draw_robe(d, P, px, py, gy, squat, flare=0.0):
    top = py - 15
    bot = gy - 1
    # main robe silhouette
    pts = [(px - 14, top), (px + 14, top), (px + 18, py + 8), (px + 23 + flare, bot),
           (px + 15 + flare, bot - 3), (px + 9 + flare * 0.6, bot + 1), (px + 3, bot - 4),
           (px - 3, bot + 1), (px - 9 - flare * 0.6, bot - 4), (px - 15 - flare, bot + 1), (px - 23 - flare, bot), (px - 18, py + 8)]
    d.polygon(pts, fill=rgba(P["cloth_dark"], 255))
    # mid folds
    d.polygon([(px - 11, top + 4), (px + 2, top + 4), (px + 5, bot - 4), (px - 10 - flare * 0.4, bot - 6)], fill=rgba(P["cloth"], 255))
    d.polygon([(px - 9, top + 8), (px - 4, top + 10), (px - 7 - flare * 0.3, bot - 8), (px - 12 - flare * 0.4, bot - 6)], fill=rgba(P["cloth_hi"], 190))
    # right side shade
    d.polygon([(px + 6, top + 4), (px + 12, top + 6), (px + 19 + flare, bot - 2), (px + 12 + flare * 0.6, bot - 4), (px + 8, py + 14)], fill=rgba(P["dark"], 235))
    # front stole with runes
    d.polygon([(px - 3.2, top + 2), (px + 4.2, top + 2), (px + 5.5, bot - 5), (px, bot - 1), (px - 5.0, bot - 6)], fill=rgba(P["mid"], 255))
    d.line([(px - 2.6, top + 4), (px - 4.2, bot - 7)], fill=rgba(P["trim"], 255), width=1)
    d.line([(px + 3.6, top + 4), (px + 4.8, bot - 7)], fill=rgba(P["trim"], 255), width=1)
    for k, yy in enumerate((top + 10, top + 19, top + 28, top + 37)):
        if yy < bot - 8:
            ell(d, px + (0.6 if k % 2 else -0.4), yy, 1.4, 1.4, rgba(P["glow"], 235))
            ell(d, px - 0.2, yy - 0.4, 0.6, 0.6, rgba(P["glow_hi"], 255))
    # sash
    d.polygon([(px - 15, py + 1), (px + 15, py + 1), (px + 16.5, py + 6), (px - 16.5, py + 6)], fill=rgba(P["trim"], 255))
    d.line([(px - 15, py + 2), (px + 15, py + 2)], fill=rgba(P["trim_hi"], 255), width=1)
    ell(d, px + 0.5, py + 3.8, 2.6, 2.4, rgba(P["glow"], 255))
    ell(d, px - 0.2, py + 3.2, 1.0, 0.9, rgba(P["glow_hi"], 255))
    # hem trim
    d.line([(px - 21 - flare, bot - 1), (px - 15 - flare, bot - 4), (px - 9 - flare * 0.6, bot - 1), (px - 3, bot - 6), (px + 3, bot - 2), (px + 9 + flare * 0.6, bot - 6), (px + 15 + flare, bot - 4), (px + 22 + flare, bot - 2)], fill=rgba(P["trim"], 255), width=1)


def draw_torso_armor(d, st, px, py, glow=1.0):
    P = st["pal"]
    # main cuirass
    ell(d, px, py - 6, 15, 15, rgba(P["dark"], 255))
    ell(d, px - 1.2, py - 8, 12.4, 12.6, rgba(P["mid"], 255))
    ell(d, px - 5.5, py - 11.5, 6.2, 7.2, rgba(P["light"], 215))
    ell(d, px + 6.5, py - 3, 4.6, 8.0, rgba(P["dark"], 130))
    # collar
    ell(d, px, py - 18, 8.5, 4.4, rgba(P["dark"], 255))
    thick_line(d, (px - 6.5, py - 19), (px + 6.5, py - 19), rgba(P["trim"], 255), 1.6)
    # ab plates
    for k, yy in enumerate((py + 2, py + 6, py + 10)):
        thick_line(d, (px - 8 + k, yy), (px + 8 - k, yy), rgba(P["dark"], 200), 1.4)
        ell(d, px - 6 + k, yy + 0.4, 1.0, 1.0, rgba(P["trim"], 255))
        ell(d, px + 5 - k, yy + 0.4, 1.0, 1.0, rgba(P["trim"], 255))
    # belt
    d.rectangle([px - 13, py + 3, px + 13, py + 6], fill=rgba(P["trim"], 255))
    d.rectangle([px - 13, py + 3, px + 13, py + 3], fill=rgba(P["trim_hi"], 255))
    d.polygon([(px, py + 1), (px + 3.4, py + 4.5), (px, py + 8), (px - 3.4, py + 4.5)], fill=rgba(P["dark"], 255))
    ell(d, px, py + 4.5, 2.0, 2.2, rgba(P["glow"], 255))
    ell(d, px - 0.4, py + 4.0, 0.8, 0.8, rgba(P["glow_hi"], 255))


def draw_chest_emblem(d, st, px, py, glow=1.0, style="gem"):
    P = st["pal"]
    if style == "furnace":
        # circular furnace grate with glowing slits
        ell(d, px, py - 7, 7.2, 7.2, rgba(P["blade_dark"], 255))
        ell(d, px, py - 7, 6.2, 6.2, rgba(P["dark"], 255))
        for k in (-3.2, 0.0, 3.2):
            d.rectangle([px + k - 1.0, py - 11, px + k + 1.0, py - 3], fill=rgba(P["glow"], 255))
            d.rectangle([px + k - 0.4, py - 9, px + k + 0.6, py - 4.5], fill=rgba(P["glow_hi"], 255))
        ImageDraw.Draw(d._image).arc([px - 7.6, py - 14.6, px + 7.6, py + 0.6], 0, 360, fill=rgba(P["trim"], 255), width=2)
    elif style == "gear":
        ell(d, px, py - 8, 6.4, 6.4, rgba(P["dark"], 255))
        for k in range(8):
            tx, ty = rot((px, py - 8), k * 45, 6.2)
            ell(d, tx, ty, 1.6, 1.6, rgba(P["trim"], 255))
        ell(d, px, py - 8, 4.2, 4.2, rgba(P["blade"], 255))
        ell(d, px, py - 8, 2.6, 2.6, rgba(P["glow"], 255))
        ell(d, px - 0.8, py - 8.8, 1.1, 1.1, rgba(P["glow_hi"], 255))
    else:
        # crimson diamond gem with gold frame
        d.polygon([(px, py - 16), (px + 6.5, py - 8.5), (px, py - 1), (px - 6.5, py - 8.5)], fill=rgba(P["trim"], 255))
        d.polygon([(px, py - 14.2), (px + 4.8, py - 8.5), (px, py - 2.8), (px - 4.8, py - 8.5)], fill=rgba(P["glow"], 255))
        d.polygon([(px - 1.2, py - 12), (px + 1.8, py - 8.5), (px - 1.2, py - 5), (px - 3.2, py - 8.5)], fill=rgba(P["glow_hi"], 235))


def draw_shoulders(d, st, px, py, glow=1.0):
    P = st["pal"]
    kind = st["shoulders"]
    for side in (-1, 1):
        sx = px + side * 16
        sy = py - 13
        if kind == "robed":
            ell(d, sx, sy + 1, 8.5, 6.0, rgba(P["cloth_dark"], 255))
            ell(d, sx - 1, sy - 0.5, 6.6, 4.4, rgba(P["cloth"], 255))
            ell(d, sx - 2.2, sy - 2.2, 3.4, 1.8, rgba(P["cloth_hi"], 210))
            thick_line(d, (sx - side * 5, sy + 4.2), (sx + side * 6.5, sy + 4.6), rgba(P["trim"], 255), 1.6)
            ell(d, sx + side * 5.5, sy + 1.5, 1.6, 1.6, rgba(P["glow"], 255))
        elif kind == "furnace":
            ell(d, sx, sy, 10.5, 8.2, rgba(P["dark"], 255))
            ell(d, sx - 1, sy - 1.2, 8.6, 6.4, rgba(P["mid"], 255))
            ell(d, sx - 2.4, sy - 3.2, 4.4, 2.6, rgba(P["light"], 230))
            thick_line(d, (sx - 8, sy + 3.2), (sx + 8, sy + 3.2), rgba(P["trim"], 255), 2.2)
            for k in (-4.5, 0.0, 4.5):
                ell(d, sx + k, sy - 1.0, 1.0, 1.0, rgba(P["trim_hi"], 255))
            # exhaust pipe stub on top
            thick_line(d, (sx + side * 3, sy - 8), (sx + side * 5.5, sy - 13), rgba(P["mid"], 255), 3.2)
            ell(d, sx + side * 5.5, sy - 13.2, 2.4, 1.8, rgba(P["trim"], 255))
            ell(d, sx + side * 5.5, sy - 14.2, 1.4, 1.0, rgba(P["glow"], 235))
        elif kind == "royal":
            ell(d, sx, sy, 9.6, 6.8, rgba(P["dark"], 255))
            ell(d, sx - 1, sy - 1.2, 7.8, 5.0, rgba(P["mid"], 255))
            ell(d, sx - 2.2, sy - 2.8, 4.0, 2.2, rgba(P["light"], 230))
            thick_line(d, (sx - 7.4, sy + 2.6), (sx + 7.4, sy + 2.6), rgba(P["trim"], 255), 2.0)
            # gold wing fin
            d.polygon([(sx + side * 6, sy - 3), (sx + side * 13, sy - 9), (sx + side * 10, sy + 2)], fill=rgba(P["trim_hi"], 255))
            d.polygon([(sx + side * 7, sy - 1), (sx + side * 10.5, sy - 5), (sx + side * 8.6, sy + 1.6)], fill=rgba(P["trim"], 255))
        else:  # spiked
            ell(d, sx, sy, 10.0, 7.6, rgba(P["dark"], 255))
            ell(d, sx - 1, sy - 1.2, 8.2, 5.8, rgba(P["mid"], 255))
            ell(d, sx - 2.4, sy - 3.0, 4.2, 2.4, rgba(P["light"], 230))
            thick_line(d, (sx - 8, sy + 3.0), (sx + 8, sy + 3.0), rgba(P["trim"], 255), 2.0)
            # outer spike
            d.polygon([(sx + side * 6, sy - 4), (sx + side * 13.5, sy - 11), (sx + side * 10, sy + 1.5)], fill=rgba(P["trim"], 255))
            d.line([(sx + side * 7.2, sy - 4.2), (sx + side * 12, sy - 9.2)], fill=rgba(P["trim_hi"], 255), width=1)
            ell(d, sx, sy - 1.2, 2.2, 2.0, rgba(P["glow"], 255))
            ell(d, sx - 0.5, sy - 1.6, 0.8, 0.8, rgba(P["glow_hi"], 255))


def draw_arm(d, P, shoulder, hand, dark=True, width=8.0):
    midp = ((shoulder[0] + hand[0]) * 0.5, (shoulder[1] + hand[1]) * 0.5)
    thick_line(d, shoulder, midp, rgba(P["dark"], 255), width)
    thick_line(d, midp, hand, rgba(P["dark"], 255), width * 0.86)
    thick_line(d, shoulder, midp, rgba(P["mid"], 255), width * 0.62)
    thick_line(d, midp, hand, rgba(P["mid"], 255), width * 0.52)
    # vambrace highlight
    thick_line(d, (midp[0] - 1.2, midp[1] - 1.2), (hand[0] - 1.2, hand[1] - 1.2), rgba(P["light"], 200), 1.3)
    # elbow guard
    ell(d, midp[0], midp[1], width * 0.52, width * 0.52, rgba(P["dark"], 255))
    ell(d, midp[0] - 0.6, midp[1] - 0.8, width * 0.34, width * 0.34, rgba(P["mid"], 255))
    ell(d, midp[0], midp[1], 1.3, 1.3, rgba(P["trim"], 255))


def hand_pos(shoulder, ang, length=15.0):
    return rot(shoulder, ang, length)


# ------------------------------------------------------------------ humanoid boss
def draw_humanoid(img, st, p):
    P = st["pal"]
    d = ImageDraw.Draw(img)
    cx, gy = 36, 86
    bob = p.get("bob", 0)
    lean = p.get("lean", 0)
    squat = p.get("squat", 0)
    px = cx + lean
    py = 56 + bob + squat
    flare = p.get("flare", 0.0)
    glow = p.get("glow", 0.6)
    # ---- back cape
    if st["cape"]:
        draw_cape(d, P, px, py, gy, flare)
    # ---- legs / robe
    if st["robe"]:
        draw_robe(d, P, px, py, gy, squat, flare)
    else:
        draw_legs_armor(d, P, px, py, gy, squat, p.get("stride", 0.0))
        # tassets / skirt in front of thighs
        if st["weapon"] in ("greatsword", "royal_sword") or st["helmet"] in ("plume", "mech"):
            d.polygon([(px - 13, py + 1), (px + 13, py + 1), (px + 12, py + 11), (px + 2, py + 13), (px - 2, py + 13), (px - 12, py + 11)], fill=rgba(P["dark"], 255))
            d.polygon([(px - 10, py + 2), (px + 10, py + 2), (px + 9, py + 8), (px, py + 11), (px - 9, py + 8)], fill=rgba(P["cloth"], 255))
            thick_line(d, (px - 9, py + 8.5), (px, py + 11.5), rgba(P["trim"], 255), 1.4)
            thick_line(d, (px + 9, py + 8.5), (px, py + 11.5), rgba(P["trim"], 255), 1.4)
    # ---- torso
    if st["robe"]:
        # upper robe chest (smaller, shoulders cover)
        ell(d, px, py - 8, 14, 13, rgba(P["cloth_dark"], 255))
        ell(d, px - 1, py - 9, 11.5, 11, rgba(P["cloth"], 255))
        ell(d, px - 5, py - 13, 4.8, 5.4, rgba(P["cloth_hi"], 200))
        # collar V
        d.polygon([(px - 6, py - 19), (px + 6, py - 19), (px, py - 10)], fill=rgba(P["bone"] if "bone" in P else P["light"], 255))
        thick_line(d, (px - 6.5, py - 19), (px, py - 10), rgba(P["trim"], 255), 2.0)
        thick_line(d, (px + 6.5, py - 19), (px, py - 10), rgba(P["trim"], 255), 2.0)
        # pendant
        ell(d, px, py - 11.5, 2.4, 2.4, rgba(P["glow"], 255))
        ell(d, px - 0.6, py - 12.2, 0.9, 0.9, rgba(P["glow_hi"], 255))
    else:
        draw_torso_armor(d, st, px, py, glow)
        if st["weapon"] == "hammer":
            draw_chest_emblem(d, st, px, py, glow, "furnace")
        elif st["weapon"] == "royal_sword":
            draw_chest_emblem(d, st, px, py, glow, "gear")
        else:
            draw_chest_emblem(d, st, px, py, glow, "gem")
    # ---- shoulders
    draw_shoulders(d, st, px, py, glow)
    # ---- head
    hx, hy = px, py - 32
    helm = st["helmet"]
    if helm == "plume":
        draw_head_plume(d, st, hx, hy, flare)
    elif helm == "hood":
        draw_head_hood(d, st, hx, hy, flare)
    elif helm == "crown":
        draw_head_crown(d, st, hx, hy, flare)
    elif helm == "mech":
        draw_head_mech(d, st, hx, hy, flare)
    else:
        draw_head_emperor(d, st, hx, hy, flare)
    # ---- arms & weapons
    sh_r = (px + 14, py - 13)
    sh_l = (px - 14, py - 13)
    arm_r = p.get("arm_r", 60.0)
    arm_l = p.get("arm_l", 120.0)
    hand_r = hand_pos(sh_r, arm_r, 15.0)
    hand_l = hand_pos(sh_l, arm_l, 15.0)
    w_r = p.get("w_r", arm_r + 5.0)
    w_l = p.get("w_l", arm_l - 5.0)
    # left (far) side weapon for dual wielders (draw before near arm)
    if st["dual"]:
        draw_saber(d, P, hand_l, w_l, length=27.0, width=5.0, curve=-0.2)
    # left arm
    draw_arm(d, P, sh_l, hand_l, width=8.0)
    if st["weapon"] == "royal_sword" or st["weapon"] == "staff":
        # bare/gauntlet left hand
        ell(d, hand_l[0], hand_l[1], 3.4, 3.4, rgba(P["dark"], 255))
        ell(d, hand_l[0] - 0.5, hand_l[1] - 0.6, 2.6, 2.6, rgba(P["mid"], 255))
        ell(d, hand_l[0] - 1.0, hand_l[1] - 1.2, 1.0, 1.0, rgba(P["light"], 255))
    elif st["weapon"] == "hammer":
        draw_gauntlet(d, P, hand_l, arm_l, size=6.4)
    elif st["weapon"] == "greatsword":
        ell(d, hand_l[0], hand_l[1], 4.0, 4.0, rgba(P["dark"], 255))
        ell(d, hand_l[0] - 0.5, hand_l[1] - 0.6, 3.0, 3.0, rgba(P["mid"], 255))
        ell(d, hand_l[0], hand_l[1], 1.4, 1.4, rgba(P["trim"], 255))
    else:
        ell(d, hand_l[0], hand_l[1], 3.6, 3.6, rgba(P["mid"], 255))
        ell(d, hand_l[0] - 0.6, hand_l[1] - 0.8, 1.4, 1.4, rgba(P["light"], 255))
    # right (near) weapon behind or in front of hand: draw weapon then hand/arm over grip
    wkind = st["weapon"]
    if wkind == "saber":
        draw_saber(d, P, hand_r, w_r, length=29.0, width=5.2, curve=0.22)
    elif wkind == "greatsword":
        draw_greatsword(d, P, hand_r, w_r, length=42.0, width=9.0)
    elif wkind == "royal_sword":
        draw_royal_sword(d, P, hand_r, w_r, length=38.0, width=8.0)
    elif wkind == "hammer":
        draw_hammer(d, P, hand_r, w_r, length=31.0, head=17.0)
    elif wkind == "staff":
        draw_staff(d, P, hand_r, w_r, length=38.0, glow=glow)
    draw_arm(d, P, sh_r, hand_r, width=8.2)
    # hand on grip
    ell(d, hand_r[0], hand_r[1], 3.6, 3.6, rgba(P["dark"], 255))
    ell(d, hand_r[0] - 0.5, hand_r[1] - 0.5, 2.8, 2.8, rgba(P["mid"], 255))
    ell(d, hand_r[0] - 0.8, hand_r[1] - 1.0, 1.1, 1.1, rgba(P["light"], 255))
    return px, py, gy


# ------------------------------------------------------------------ humanoid FX
def humanoid_fx(layer, st, p):
    P = st["pal"]
    anim = p.get("anim", "idle")
    i = p.get("f", 0)
    px, py, gy = p["_px"], p["_py"], p["_gy"]
    glow = P["glow"]
    ghi = P["glow_hi"]
    if anim == "idle":
        if st["helmet"] in ("crown", "mech", "emperor"):
            # drifting embers / energy motes
            for k in range(3):
                yy = py - 18 - ((i * 4 + k * 11) % 30)
                xx = px + (k - 1) * 9 + math.sin((i + k) * 1.7) * 2.0
                ell(ImageDraw.Draw(layer), xx, yy, 1.1, 1.1, rgba(glow if k % 2 else ghi, 150 + 40 * k))
    elif anim == "dash":
        if i >= 1:
            for k in range(4):
                yy = gy - 60 + k * 13 + (i * 3) % 5
                x0 = px - 16 - k * 2
                x1 = px - 32 - i * 4 - k * 3
                fx_line(layer, [(x0, yy), (x1, yy)], glow, 150 if i == 1 else 220, 2 if k % 2 else 3)
            for k in range(3):
                ell(ImageDraw.Draw(layer), px - 12 - k * 7 - i * 2, gy - 3, 4 - k * 0.8, 2.0, rgba(P["light"], 110 - k * 20))
        if i in (1, 2):
            # speed flash at weapon tip
            glow_blob(layer, px + 20, py - 13, 6, glow, 90)
    elif anim == "slash":
        cx_a, cy_a = px + 6, py - 12
        if i == 0:
            tx, ty = rot((px + 12, py - 10), p.get("w_r", -80), 34)
            glow_blob(layer, tx, ty, 5 + 2 * p.get("glow", 0.6), glow, 150)
            fx_arc(layer, cx_a, cy_a, 30, -140, -70, ghi, 120, 2)
        elif i == 1:
            fx_arc(layer, cx_a, cy_a, 31, -95, 55, glow, 235, 6)
            fx_arc(layer, cx_a, cy_a, 27, -85, 45, ghi, 235, 3)
            fx_arc(layer, cx_a, cy_a, 34, -70, 30, glow, 110, 2)
            glow_blob(layer, px + 34, py - 2, 8, glow, 120)
        else:
            fx_arc(layer, cx_a, cy_a, 30, -10, 70, glow, 130, 3)
            fx_arc(layer, cx_a, cy_a, 26, 5, 60, ghi, 110, 2)
    elif anim == "spin":
        cy_s = py - 6
        base = i * 45.0
        for k in range(3):
            a0 = base + k * 120
            fx_arc(layer, px, cy_s, 27, a0, a0 + 80, glow, 210 - k * 40, 4)
            fx_arc(layer, px, cy_s, 31, a0 + 20, a0 + 80, ghi, 170 - k * 30, 2)
        for k in range(6):
            ang = base + k * 60
            p1 = rot((px, cy_s), ang, 22)
            p2 = rot((px, cy_s), ang, 33)
            fx_line(layer, [p1, p2], ghi, 150, 1)
    elif anim == "cast":
        # ground sigil
        ell(ImageDraw.Draw(layer), px, gy - 2, 27, 8, None, outline=rgba(glow, 170), width=2)
        ell(ImageDraw.Draw(layer), px, gy - 2, 19, 5.5, None, outline=rgba(ghi, 140), width=1)
        for k in range(6):
            ang = k * 60 + i * 15
            tx = px + math.cos(math.radians(ang)) * 24
            ty = gy - 2 + math.sin(math.radians(ang)) * 7
            ell(ImageDraw.Draw(layer), tx, ty, 1.3, 1.0, rgba(ghi, 180))
        # gathering energy above the head / raised hand
        sr = 4 + i * 3.6
        gx, gy2 = px + (2 if st["weapon"] == "staff" else 0), py - 34
        glow_blob(layer, gx, gy2, sr, glow, 90 + i * 35)
        if i >= 2:
            for k in range(8):
                ang = k * 45 + i * 12
                p1 = rot((gx, gy2), ang, sr * 0.8)
                p2 = rot((gx, gy2), ang, sr * 1.9 if i == 2 else sr * 1.4)
                fx_line(layer, [p1, p2], ghi if k % 2 == 0 else glow, 220 if i == 2 else 140, 2 if i == 2 else 1)
        if i == 3:
            for k in range(4):
                ang = 20 + k * 55
                p1 = rot((gx, gy2), ang, 10 + k * 2)
                p2 = rot((gx, gy2), ang, 20 + k * 3)
                ell(ImageDraw.Draw(layer), p2[0], p2[1], 1.4, 1.4, rgba(ghi, 160))
    elif anim == "slam":
        ix, iy = px + 10, gy - 2
        if i == 0:
            tx, ty = px - 2, py - 42
            glow_blob(layer, tx, ty, 8, glow, 140)
        elif i == 1:
            for ang in (-155, -115, -65, -25):
                p2 = rot((ix, iy), ang, 16)
                fx_line(layer, [(ix, iy), p2], glow, 220, 2)
            ell(ImageDraw.Draw(layer), ix, iy - 3, 10, 3, rgba(ghi, 150))
        elif i == 2:
            for k, ang in enumerate((-160, -130, -100, -70, -40, -15)):
                ln = 20 + (k % 3) * 5
                p2 = rot((ix, iy), ang, ln)
                fx_line(layer, [(ix, iy), p2], glow, 235, 2)
                p3 = rot(p2, ang + (35 if k % 2 == 0 else -35), 6)
                fx_line(layer, [p2, p3], ghi, 180, 1)
            for k in range(4):
                ex = ix + (k - 1.5) * 11
                ell(ImageDraw.Draw(layer), ex, gy - 3 - (k % 2) * 2, 5, 2.4, rgba(P["light"], 110))
            glow_blob(layer, ix, iy - 4, 13, glow, 120)
        else:
            for k, ang in enumerate((-150, -100, -55, -20)):
                p2 = rot((ix, iy), ang, 12 + k * 2)
                fx_line(layer, [(ix, iy), p2], glow, 90, 1)
            for k in range(3):
                ex = ix + (k - 1) * 12
                ell(ImageDraw.Draw(layer), ex, gy - 4 - k % 2, 6, 2.2, rgba(P["light"], 70))
    elif anim == "hit":
        if i == 0:
            cx_h, cy_h = px + 2, py - 10
            glow_blob(layer, cx_h, cy_h, 12, P["light"], 165)
            for k in range(4):
                ang = -55 + k * 35
                p2 = rot((cx_h, cy_h), ang, 16 + (k % 2) * 7)
                fx_line(layer, [(cx_h, cy_h), p2], P["glow_hi"], 240, 2)
        elif i == 1:
            for k in range(3):
                ang = -40 + k * 30
                p1 = rot((px - 8, py - 8), ang, 8 + k * 3)
                p2 = rot((px - 8, py - 8), ang, 17 + k * 4)
                fx_line(layer, [p1, p2], P["glow"], 170, 1)
        else:
            for k in range(3):
                ell(ImageDraw.Draw(layer), px - 12 - k * 4, py - 14 + k * 6, 1.4, 1.4, rgba(P["glow"], 90))


# ------------------------------------------------------------------ core boss (电弧主控)
def draw_core_frame(img, anim, i, n):
    """电弧主控：悬空的特斯拉主控核心，环绕电极、机械环与电弧。"""
    P = CORE
    d = ImageDraw.Draw(img)
    cx = 36
    bob = 0.0
    lean = 0.0
    tilt = 0.0
    charge = 0.0
    if anim == "idle":
        bob = [0, -1, -2, -1][i]
    elif anim == "dash":
        lean = [-3, 5, 7, 2][i]
        tilt = [-6, 14, 18, 4][i]
        bob = [2, 0, -1, 1][i]
    elif anim == "slash":
        charge = [-0.4, 0.7, 0.3][i]
        lean = [-2, 3, 2][i]
        tilt = [-10, 14, 6][i]
    elif anim == "spin":
        charge = 0.2 + 0.2 * i
        tilt = i * 22
    elif anim == "cast":
        charge = [0.3, 0.6, 1.0, 0.5][i]
        bob = [-1, -2, -4, -1][i]
    elif anim == "slam":
        bob = [-3, 7, 4, 2][i]
        charge = [0.6, 1.0, 0.7, 0.3][i]
    elif anim == "hit":
        lean = [4, -3, 1][i]
        tilt = [-10, 10, -3][i]
        bob = [1, 0, -1][i]
        charge = [-0.1, 0.0, 0.1][i]
    ox = cx + lean
    oy = 38 + bob
    # thruster flame under core
    fl_len = 12 + (4 if anim in ("dash", "cast") else 0) + (3 if i in (1, 2) else 0)
    for k in range(3):
        w = 6 - k * 1.8
        ell(d, ox + math.sin(i * 1.3 + k) * 1.2, oy + 20 + k * fl_len * 0.33, w, 4.0 - k * 0.6, rgba(P["glow"] if k < 2 else P["glow_hi"], 220 - k * 50))
    ell(d, ox, oy + 18, 8.5, 3.0, rgba(P["dark"], 255))
    # hanging cables
    for k, sx in enumerate((-11, 11)):
        pts = [(ox + sx, oy + 8), (ox + sx * 1.3, oy + 18), (ox + sx * 0.9 + (k * 2 - 1) * 2, oy + 25)]
        ImageDraw.Draw(img).line(pts, fill=rgba(P["dark"], 255), width=2)
        ImageDraw.Draw(img).line(pts, fill=rgba(P["mid"], 255), width=1)
        ell(d, pts[-1][0], pts[-1][1], 1.8, 1.8, rgba(P["trim"], 255))
    # outer orbit rings (behind body)
    ring_rx = [22, 24, 26][i % 3] if anim == "spin" else 21
    ring_ry = 7 + i * 1.2
    ImageDraw.Draw(img).arc([ox - ring_rx, oy - ring_ry - 3, ox + ring_rx, oy + ring_ry - 3], 0, 180, fill=rgba(P["light"], 210), width=2)
    ImageDraw.Draw(img).arc([ox - ring_rx, oy - ring_ry + 4, ox + ring_rx, oy + ring_ry + 4], 0, 180, fill=rgba(P["dark"], 230), width=2)
    # side coil pods
    for side in (-1, 1):
        px = ox + side * 20
        py = oy - 6
        ell(d, px, py, 6.4, 7.6, rgba(P["dark"], 255))
        ell(d, px - 0.6, py - 0.8, 5.0, 6.2, rgba(P["mid"], 255))
        ell(d, px - 1.4, py - 2.2, 2.4, 3.0, rgba(P["light"], 220))
        for k in range(3):
            thick_line(d, (px - 4.6, py - 3 + k * 3.4), (px + 4.6, py - 3 + k * 3.4), rgba(P["trim"], 255), 1.2)
        ell(d, px, py, 2.2, 2.2, rgba(P["glow"], 255))
        ell(d, px - 0.5, py - 0.5, 0.9, 0.9, rgba(P["glow_hi"], 255))
        # antenna
        thick_line(d, (px + side * 2, py - 7), (px + side * 4.5, py - 12), rgba(P["dark"], 255), 2.2)
        ell(d, px + side * 4.5, py - 12.6, 1.6, 1.6, rgba(P["glow"], 255))
    # central armored sphere
    ell(d, ox, oy, 14.0, 14.0, rgba(P["dark"], 255))
    ell(d, ox - 1, oy - 1.2, 12.2, 12.2, rgba(P["mid"], 255))
    ell(d, ox - 4.4, oy - 4.6, 6.2, 5.6, rgba(P["light"], 205))
    # shell plates
    ImageDraw.Draw(img).arc([ox - 12, oy - 12, ox + 12, oy + 12], 200, 300, fill=rgba(P["blade"], 230), width=2)
    ImageDraw.Draw(img).arc([ox - 13, oy - 13, ox + 13, oy + 13], 20, 110, fill=rgba(P["dark"], 230), width=3)
    # glowing lens core
    ell(d, ox, oy, 7.6, 7.6, rgba(P["glow"], 255))
    ell(d, ox, oy, 6.0 + charge * 1.0, 6.0 + charge * 1.0, rgba(P["glow_hi"], 255))
    ell(d, ox, oy, 3.4, 3.4, rgba((255, 255, 255), 255))
    # eye ring
    ImageDraw.Draw(img).arc([ox - 8.6, oy - 8.6, ox + 8.6, oy + 8.6], 0, 360, fill=rgba(P["dark"], 240), width=1)
    # crown gear arch
    p0 = rot((ox, oy), -90 + tilt, 0)
    for k in range(5):
        ang = -62 + k * 31 + tilt * 0.6
        tx, ty = rot((ox, oy), ang - 90, 15)
        ell(d, tx, ty, 1.8, 1.8, rgba(P["trim"], 255))
        ell(d, tx - 0.4, ty - 0.4, 0.8, 0.8, rgba(P["trim_hi"], 255))
    # energy arcs around core
    fold = (i % 2)
    for k in range(2):
        a0 = 30 + k * 150 + i * 37
        fx_arc(img, ox, oy, 17 + k * 3, a0, a0 + 60, P["glow"], 210 if fold == 0 else 150, 1)
    return ox, oy


def core_fx(layer, anim, i, P):
    # computed in draw_core_frame; this draws extra bright arcs / impacts
    cx = 36
    if anim == "dash":
        lean = [-3, 5, 7, 2][i]
        bob = [2, 0, -1, 1][i]
        if i >= 1:
            for k in range(4):
                yy = 22 + k * 13 + (i * 3) % 5
                fx_line(layer, [(cx + lean - 22, yy), (cx + lean - 42 - i * 4, yy)], P["glow"], 150 if i == 1 else 215, 2 if k % 2 else 3)
            for k in range(3):
                ell(ImageDraw.Draw(layer), cx + lean - 15 - k * 8, 78 - k, 4.5, 2.0, rgba(P["light"], 105))
    elif anim == "slash":
        ax, ay = cx + 16, 26
        if i == 0:
            fx_line(layer, [(ax - 4, ay - 8), (ax + 4, ay - 18)], P["glow"], 200, 2)
            glow_blob(layer, ax + 2, ay - 14, 6, P["glow"], 160)
        elif i == 1:
            fx_arc(layer, ax, ay, 30, -80, 65, P["glow"], 235, 6)
            fx_arc(layer, ax, ay, 26, -70, 55, P["glow_hi"], 235, 3)
            fx_arc(layer, ax, ay, 34, -55, 40, P["glow"], 120, 2)
        else:
            fx_arc(layer, ax, ay, 29, 0, 75, P["glow"], 125, 3)
    elif anim == "spin":
        for k in range(3):
            a0 = i * 90 + k * 120
            fx_arc(layer, cx, 44, 30, a0, a0 + 95, P["glow"], 210 - k * 30, 5)
            fx_arc(layer, cx, 44, 26, a0 + 30, a0 + 95, P["glow_hi"], 170, 2)
        for k in range(8):
            ang = i * 45 + k * 45
            p1 = rot((cx, 44), ang, 20)
            p2 = rot((cx, 44), ang, 35)
            fx_line(layer, [p1, p2], P["glow"], 150, 1)
    elif anim == "cast":
        gx, gy = cx, 26
        sr = 5 + i * 4.5
        glow_blob(layer, gx, 10, sr, P["glow"], 90 + i * 35)
        for k in range(8):
            ang = k * 45 + i * 15
            p1 = rot((cx, 14), ang, sr * 0.8)
            p2 = rot((cx, 14), ang, sr * 1.9 if i == 2 else sr * 1.4)
            fx_line(layer, [p1, p2], P["glow_hi"] if k % 2 == 0 else P["glow"], 220 if i == 2 else 140, 2 if i == 2 else 1)
        ell(ImageDraw.Draw(layer), cx, 84, 28, 7, None, outline=rgba(P["glow"], 170), width=2)
    elif anim == "slam":
        ix, iy = cx + 8, 82
        if i == 0:
            glow_blob(layer, cx, 12, 8, P["glow"], 170)
        elif i == 1:
            for ang in (-160, -115, -65, -20):
                p2 = rot((ix, iy), ang, 15)
                fx_line(layer, [(ix, iy), p2], P["glow"], 210, 2)
            ell(ImageDraw.Draw(layer), ix, iy - 2, 16, 4, rgba(P["light"], 140))
        elif i == 2:
            for k, ang in enumerate((-165, -135, -105, -75, -45, -15)):
                p2 = rot((ix, iy), ang, 22 + (k % 3) * 5)
                fx_line(layer, [(ix, iy), p2], P["glow"], 235, 2)
                fx_line(layer, [p2, rot(p2, ang + (30 if k % 2 else -30), 6)], P["glow_hi"], 185, 1)
            fx_arc(layer, ix, iy - 2, 20, 190, 350, P["glow"], 210, 3)
            for k in range(4):
                ell(ImageDraw.Draw(layer), ix + (k - 1.5) * 11, 82 - (k % 2) * 2, 5, 2.4, rgba(P["light"], 110))
        else:
            fx_arc(layer, ix, iy - 2, 16, 200, 340, P["glow"], 110, 2)
    elif anim == "hit":
        if i == 0:
            glow_blob(layer, cx + 4, 38, 13, P["light"], 150)
            for k in range(4):
                ang = -60 + k * 40
                p2 = rot((cx + 4, 38), ang, 17 + (k % 2) * 5)
                fx_line(layer, [(cx + 4, 38), p2], P["glow_hi"], 235, 2)
        elif i == 1:
            for k in range(4):
                ang = k * 90 + 20
                p1 = rot((cx - 2, 38), ang, 12)
                p2 = rot((cx - 2, 38), ang, 20)
                fx_line(layer, [p1, p2], P["glow"], 170, 1)
        else:
            for k in range(3):
                ell(ImageDraw.Draw(layer), cx - 12 - k * 5, 34 + k * 6, 1.3, 1.3, rgba(P["glow"], 90))


# ------------------------------------------------------------------ poses
def humanoid_pose(style, anim, i, n):
    p = dict(anim=anim, f=i)
    pal = style["pal"]
    if anim == "idle":
        p["bob"] = [0, 1, 2, 1][i % 4]
        p["flare"] = [0.0, 0.8, 1.4, 0.8][i % 4]
        p["arm_r"] = 62 + [0, 2, 3, 1][i % 4]
        p["w_r"] = p["arm_r"] + 6
        p["arm_l"] = 118 - [0, 1, 2, 1][i % 4]
        p["w_l"] = p["arm_l"] - 6
        p["glow"] = 0.55 + 0.1 * math.sin(i * 1.5)
    elif anim == "dash":
        if i == 0:
            p.update(lean=-3, squat=2, bob=1, arm_r=205, w_r=185, arm_l=160, w_l=175, flare=0.0, glow=0.7)
        elif i == 1:
            p.update(lean=4, squat=0, bob=0, arm_r=-12, w_r=-4, arm_l=22, w_l=8, flare=2.0, glow=0.9)
        elif i == 2:
            p.update(lean=6, squat=0, bob=0, arm_r=-6, w_r=4, arm_l=18, w_l=12, flare=3.0, glow=1.0)
        else:
            p.update(lean=3, squat=1, bob=1, arm_r=38, w_r=44, arm_l=100, w_l=122, flare=1.2, glow=0.75)
    elif anim == "slash":
        if i == 0:
            p.update(lean=-2, bob=-1, arm_r=-100, w_r=-82, arm_l=-72, w_l=-104, flare=0.5, glow=0.85)
        elif i == 1:
            p.update(lean=2, bob=0, arm_r=25, w_r=16, arm_l=10, w_l=-26, flare=1.6, glow=1.0)
        else:
            p.update(lean=1, bob=1, arm_r=74, w_r=56, arm_l=110, w_l=128, flare=1.0, glow=0.8)
    elif anim == "spin":
        base = i * 90.0
        p.update(bob=1, lean=0, flare=1.2 + 0.4 * i, glow=0.9)
        p["arm_r"] = base
        p["w_r"] = base - 12
        p["arm_l"] = base + 180.0
        p["w_l"] = base + 180.0 + 12
    elif anim == "cast":
        if i == 0:
            p.update(bob=-1, arm_r=-78, w_r=-98, arm_l=-98, w_l=-76, flare=0.6, glow=0.6)
        elif i == 1:
            p.update(bob=-2, arm_r=-84, w_r=-100, arm_l=-104, w_l=-82, flare=1.0, glow=0.85)
        elif i == 2:
            p.update(bob=-2, arm_r=-88, w_r=-98, arm_l=-108, w_l=-84, flare=1.6, glow=1.0)
        else:
            p.update(bob=0, arm_r=-20, w_r=10, arm_l=196, w_l=168, flare=1.2, glow=0.7)
    elif anim == "slam":
        if i == 0:
            p.update(bob=-2, squat=0, arm_r=-96, w_r=-92, arm_l=-86, w_l=-94, flare=0.8, glow=0.85)
        elif i == 1:
            p.update(bob=0, squat=3, lean=1, arm_r=70, w_r=86, arm_l=108, w_l=96, flare=1.4, glow=1.0)
        elif i == 2:
            p.update(bob=1, squat=4, lean=1, arm_r=74, w_r=92, arm_l=112, w_l=100, flare=1.0, glow=1.0)
        else:
            p.update(bob=0, squat=2, lean=0, arm_r=44, w_r=54, arm_l=120, w_l=112, flare=0.6, glow=0.7)
    elif anim == "hit":
        if i == 0:
            # 被重击命中：躯干后仰，兵刃被震开
            p.update(lean=5, bob=-1, squat=1, arm_r=-34, w_r=-16, arm_l=150, w_l=166, flare=2.4, glow=0.38)
        elif i == 1:
            # 卸力回弹
            p.update(lean=-4, bob=1, squat=2, arm_r=28, w_r=46, arm_l=94, w_l=82, flare=1.5, glow=0.32)
        else:
            # 稳住身形，重新举起兵刃
            p.update(lean=1, bob=0, squat=1, arm_r=58, w_r=66, arm_l=120, w_l=112, flare=0.8, glow=0.5)
    if style["weapon"] == "staff":
        # 长老的法杖始终高举过头（法器顶端宝珠在头顶上方），不随手臂垂下
        if anim == "idle":
            p["w_r"] = -82 + [0, 1, 2, 1][i % 4]
        elif anim == "dash":
            p["w_r"] = [-78, -62, -58, -30][i]
        elif anim == "slash":
            p["w_r"] = [-112, -6, 52][i]
        elif anim == "spin":
            p["w_r"] = p.get("arm_r", 0) + 180.0 - 12
        elif anim == "cast":
            p["w_r"] = [-92, -98, -98, -6][i]
        elif anim == "slam":
            p["w_r"] = [-96, 84, 92, 54][i]
        elif anim == "hit":
            p["w_r"] = [-34, 30, -78][i]
            p["arm_r"] = [-34, 30, 58][i]
        p["arm_r"] = 58 if anim == "idle" else p.get("arm_r", 58)
    return p


# ------------------------------------------------------------------ render
def death_fx(layer, P, i, n, px, py, gy):
    """力竭消散：首帧碎光迸散，随后灵息自地面升起、逐渐熄灭。"""
    d = ImageDraw.Draw(layer)
    if i == 0:
        glow_blob(layer, px, py - 12, 18, P["glow_hi"], 150)
        for k in range(6):
            ang = k * 60 + 15
            p2 = rot((px, py - 12), ang, 22 + (k % 2) * 7)
            fx_line(layer, [(px, py - 12), p2], P["glow_hi"] if k % 2 == 0 else P["light"], 215, 2)
    for k in range(8):
        life = ((i * 0.8 + k * 0.9) % n) / float(n)
        x = px + math.sin(k * 1.9 + i * 0.8) * (9 + k * 2.2) + (k - 3.5) * 1.8
        y = gy - 8 - life * 42 - (k % 3) * 3
        alpha = int(220 * (1.0 - life))
        r = max(0.7, 2.5 * (1.0 - life * 0.55))
        ell(d, x, y, r, r, rgba(P["glow"] if k % 2 else P["glow_hi"], alpha))
    if i >= 1:
        fade = 1.0 - float(i) / float(n)
        for k in range(5):
            sx = px - 18 + k * 9 + (i % 2) * 3
            sy = gy - 4 - (k % 2) * 3
            ell(d, sx, sy, 2.4, 1.3, rgba(P["glow"], int(150 * fade)))


def collapse_image(src, i, n=6):
    """死亡帧：围绕脚底锚点逐渐倾倒、压扁，并在后段碎散消隐。"""
    if i <= 0:
        return src
    k = min(i, n - 1)
    rot_deg = [0.0, -6.0, 12.0, 27.0, 42.0, 56.0][k]
    sy = [1.0, 0.95, 0.86, 0.70, 0.52, 0.36][k]
    sx = [1.0, 1.0, 1.02, 1.04, 1.02, 0.94][k]
    sink = [0.0, 2.0, 4.0, 6.0, 7.0, 7.0][k]
    ax, ay = 36.0, 86.0
    th = math.radians(rot_deg)
    ct, st = math.cos(th), math.sin(th)
    # 输出像素 (x,y) → 输入像素 (u,v)：减去锚点与下沉 → 反向旋转 → 除以缩放 → 加回锚点
    a = ct / sx
    b = st / sx
    c = ax - a * ax - b * (ay + sink)
    dd = -st / sy
    e = ct / sy
    f = ay - dd * ax - e * (ay + sink)
    out = src.transform(src.size, Image.AFFINE, (a, b, c, dd, e, f), resample=Image.NEAREST)
    erode = [0.0, 0.0, 0.0, 0.20, 0.48, 0.74][k]
    if erode > 0.0:
        pixels = out.load()
        for y in range(H):
            for x in range(W):
                r, g, bl, alpha = pixels[x, y]
                if alpha <= 0:
                    continue
                h = ((x * 73856093) ^ (y * 19349663) ^ (k * 83492791)) & 0xFFFF
                roll = (h % 1000) / 1000.0
                if roll < erode:
                    pixels[x, y] = (r, g, bl, 0)
                elif roll < erode + 0.14:
                    pixels[x, y] = (r, g, bl, int(alpha * 0.45))
    return out


def render_boss(kind):
    out_dir = os.path.join(ROOT, "assets", "art", "characters", kind, "frames")
    os.makedirs(out_dir, exist_ok=True)
    frames = []
    all_anims = (("idle", 4), ("dash", 4), ("slash", 3), ("spin", 4), ("cast", 4), ("slam", 4), ("hit", 3), ("death", 6))
    for anim, count in all_anims:
        for i in range(count):
            char = Image.new("RGBA", (W, H), (0, 0, 0, 0))
            fx = Image.new("RGBA", (W, H), (0, 0, 0, 0))
            if kind == "boss_core":
                # 死亡帧以待机首帧为基底做整体坍缩；电弧核心没有四肢，只熄灭与碎散。
                base_anim = "idle" if anim == "death" else anim
                base_i = 0 if anim == "death" else i
                draw_core_frame(char, base_anim, base_i, 4 if anim == "death" else count)
                if anim == "death":
                    char = collapse_image(char, i, count)
                outlined = outline_layer(char)
                if anim == "death":
                    death_fx(fx, CORE, i, count, 36, 38, 86)
                else:
                    core_fx(fx, anim, i, CORE)
            else:
                st = STYLES[kind]
                base_anim = "idle" if anim == "death" else anim
                base_i = 0 if anim == "death" else i
                p = humanoid_pose(st, base_anim, base_i, 4 if anim == "death" else count)
                px, py, gy = draw_humanoid(char, st, p)
                if anim == "death":
                    char = collapse_image(char, i, count)
                p["_px"], p["_py"], p["_gy"] = px, py, gy
                outlined = outline_layer(char)
                if anim == "death":
                    death_fx(fx, st["pal"], i, count, px, py, gy)
                else:
                    humanoid_fx(fx, st, p)
            outlined.alpha_composite(fx)
            name = f"{anim}_{i}.png" if anim != "slash" else f"slash_{i}.png"
            outlined.save(os.path.join(out_dir, name))
            frames.append((f"{anim}_{i}", outlined))
    # 半身立绘：截取待机首帧上半身并放大 4 倍，供 Boss 登场横幅使用。
    portrait_src = None
    for name, im in frames:
        if name == "idle_0":
            portrait_src = im
            break
    if portrait_src is not None:
        bust = portrait_src.crop((0, 0, W, 62))
        portrait = bust.resize((W * 4, 62 * 4), Image.NEAREST)
        portrait.save(os.path.join(ROOT, "assets", "art", "characters", kind, "portrait.png"))
    return frames


def main():
    sheet_all = []
    kinds = ["boss_guardian", "boss_elder", "boss_lord", "boss_furnace", "boss_core", "boss_overseer"]
    for kind in kinds:
        frames = render_boss(kind)
        # clean legacy 2-frame files
        out_dir = os.path.join(ROOT, "assets", "art", "characters", kind, "frames")
        for old in ("idle_0.png",):
            pass
        for old in ("idle_1.png", "cast_windup.png", "cast_strike.png", "idle_2.png", "idle_3.png", "walk_0.png", "walk_1.png", "walk_2.png", "walk_3.png"):
            fp = os.path.join(out_dir, old)
            # keep only files that our current run produced
            pass
        sheet_all.append((kind, frames))
        print(f"{kind}: {len(frames)} frames -> {out_dir}")
    sheet_path = None
    if "--sheet" in sys.argv:
        sheet_path = sys.argv[sys.argv.index("--sheet") + 1]
    if sheet_path:
        cols = 6
        rows = len(sheet_all) * 4
        sheet = Image.new("RGBA", (cols * W, rows * H), (22, 20, 30, 255))
        for r, (kind, frames) in enumerate(sheet_all):
            for c, (name, im) in enumerate(frames):
                if c >= cols:
                    break
                sheet.alpha_composite(im, (c * W, r * H))
        sheet.save(sheet_path)
        print("sheet:", sheet_path)


if __name__ == "__main__":
    main()
