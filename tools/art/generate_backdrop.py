#!/usr/bin/env python3
"""Paint the pixel-art main-menu backdrop and the app icon for 《孤刃长夜》.

The backdrop is code-drawn (Pillow polygons, gradients and dithering) at
320x180 so that it upscales crisply to 1280x720 with nearest filtering. It
re-uses the agent-sprite-forge bamboo and stone-lantern frames so the menu
and the battlefield share one visual vocabulary.
"""
from __future__ import annotations

import math
import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "assets" / "art"
ENV = ART / "environment"
OUT = ART / "ui"
W, H = 320, 180
BAYER = ((0, 8, 2, 10), (12, 4, 14, 6), (3, 11, 1, 9), (15, 7, 13, 5))


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def sky_colour(y: int) -> tuple[int, int, int]:
    stops = [
        (0, (6, 9, 22)),
        (38, (9, 16, 34)),
        (78, (16, 30, 48)),
        (108, (25, 48, 56)),
        (132, (40, 71, 64)),
        (148, (48, 82, 68)),
        (H, (11, 26, 28)),
    ]
    for (y0, c0), (y1, c1) in zip(stops, stops[1:]):
        if y0 <= y <= y1:
            return lerp(c0, c1, (y - y0) / max(1, y1 - y0))
    return stops[-1][1]


def rgba_layer() -> Image.Image:
    return Image.new("RGBA", (W, H), (0, 0, 0, 0))


def soft_circle(overlay: Image.Image, cx: float, cy: float, r: float, colour, alpha: int) -> None:
    d = ImageDraw.Draw(overlay)
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(*colour, alpha))


def ridge_line(draw: ImageDraw.ImageDraw, pts: list[tuple[int, int]], colour: tuple[int, int, int]) -> None:
    """Fill a mountain ridge polygon down to below the horizon."""
    poly = [(0, H)] + pts + [(W, H)]
    draw.polygon(poly, fill=colour)
    # moonlit rim along upward slopes and a thin line of reflected light
    rim = tuple(min(255, c + 22) for c in colour)
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        n = max(1, abs(x1 - x0))
        for i in range(n + 1):
            t = i / n
            x = int(round(x0 + (x1 - x0) * t))
            y = int(round(y0 + (y1 - y0) * t))
            if x1 < x0:  # facing the moon on the right
                draw.point((x, y), fill=rim)
                if i % 3 == 0:
                    draw.point((x, y + 1), fill=tuple(min(255, c + 10) for c in colour))


def leaf_poly(draw: ImageDraw.ImageDraw, x: float, y: float, dx: float, dy: float, colour) -> None:
    """A narrow pointed bamboo leaf as a 5-point polygon."""
    length = math.hypot(dx, dy) or 1
    nx, ny = -dy / length, dx / length
    mx, my = x + dx * 0.42, y + dy * 0.42
    w = max(1.0, length * 0.085)
    pts = [
        (x, y),
        (mx + nx * w, my + ny * w),
        (x + dx, y + dy),
        (mx - nx * w, my - ny * w),
    ]
    draw.polygon(pts, fill=colour)


def bamboo_silhouette(draw: ImageDraw.ImageDraw, rng: random.Random, xs: range, base_y: int, top_min: int, top_max: int,
                      colours: list[tuple[int, int, int]], leaf_colours: list[tuple[int, int, int]], count: int) -> None:
    for _ in range(count):
        cx = rng.choice(xs)
        top = rng.randint(top_min, top_max)
        w = rng.choice((1, 1, 2, 2, 3))
        lean = rng.uniform(-0.07, 0.07)
        col = rng.choice(colours)
        hi = tuple(min(255, c + 12) for c in col)
        for y in range(top, base_y + 1):
            x = int(round(cx + lean * (base_y - y)))
            for k in range(w):
                c = hi if (w >= 2 and k == 0 and y % 4 != 0) else col
                draw.point((x + k, y), fill=c)
            if (base_y - y) % rng.randint(17, 24) == 0:
                draw.line((x - 1, y, x + w, y), fill=col)
        # leaf spray near the top and two upper nodes
        for s in range(rng.randint(3, 5)):
            sx = cx + lean * (base_y - top) + rng.uniform(-2, 2)
            sy = top + rng.randint(0, 26)
            for _ in range(rng.randint(2, 5)):
                angle = rng.uniform(-0.35, 0.7)
                side = rng.choice((-1, 1))
                dx = side * rng.uniform(9, 22) * math.cos(angle)
                dy = rng.uniform(2, 20)
                leaf_poly(draw, sx, sy, dx, dy, rng.choice(leaf_colours))


def make_backdrop() -> Image.Image:
    rng = random.Random(20261230)
    img = Image.new("RGB", (W, H), (8, 13, 26))
    px = img.load()
    # dithered night-sky gradient
    for y in range(0, 150):
        base = sky_colour(y)
        for x in range(W):
            th = BAYER[y % 4][x % 4] / 16.0 - 0.47
            q = 5
            vals = []
            for v in base:
                vv = v + th * 9.0
                vals.append(max(0, min(255, int(round(vv / q) * q))))
            px[x, y] = tuple(vals)

    # stars
    for _ in range(115):
        x, y = rng.randrange(W), rng.randrange(0, 100)
        if (x - 238) ** 2 + (y - 45) ** 2 < 38 ** 2:
            continue
        b = rng.random()
        col = (190, 204, 210) if b < 0.55 else (126, 155, 170) if b < 0.85 else (240, 231, 200)
        px[x, y] = col
        if b > 0.84:
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                if 0 <= x + dx < W and 0 <= y + dy < H:
                    px[x + dx, y + dy] = (112, 137, 151)
    for sx, sy, arm in ((42, 25, 3), (132, 41, 2), (186, 17, 3), (300, 62, 2), (90, 68, 2), (206, 63, 2)):
        px[sx, sy] = (249, 242, 220)
        for d in range(1, arm + 1):
            c = (188, 200, 204) if d == 1 else (108, 132, 148)
            for dx, dy in ((d, 0), (-d, 0), (0, d), (0, -d)):
                if 0 <= sx + dx < W and 0 <= sy + dy < H:
                    px[sx + dx, sy + dy] = c

    # moon halo
    glow = rgba_layer()
    for r, a in ((66, 5), (54, 8), (44, 11), (36, 14), (31, 18)):
        soft_circle(glow, 238, 45, r, (196, 214, 204), a)
    img = Image.alpha_composite(img.convert("RGBA"), glow)

    # moon disc on its own transparent layer so the dithered sky stays visible
    moon = rgba_layer()
    md = ImageDraw.Draw(moon)
    md.ellipse((238 - 27, 45 - 27, 238 + 27, 45 + 27), fill=(238, 230, 201, 255))
    md.ellipse((238 - 26, 45 - 26, 238 + 26, 45 + 26), outline=(252, 246, 222, 255), width=2)
    # shaded lower-left limb
    md.ellipse((238 - 31, 45 - 22, 238 + 19, 45 + 32), fill=(218, 211, 183, 255))
    for dx, dy, rx, ry in ((-10, -7, 6, 4), (8, 4, 8, 5), (-5, 11, 4, 3), (11, -10, 4, 3), (-16, 3, 3, 2), (2, -14, 3, 2)):
        md.ellipse((238 + dx - rx, 45 + dy - ry, 238 + dx + rx, 45 + dy + ry), fill=(197, 190, 165, 255))
        md.arc((238 + dx - rx, 45 + dy - ry, 238 + dx + rx, 45 + dy + ry), 200, 320, fill=(249, 243, 221, 255), width=1)
    # keep craters strictly inside the disc
    disc_mask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(disc_mask).ellipse((238 - 27, 45 - 27, 238 + 27, 45 + 27), fill=255)
    clipped = rgba_layer()
    clipped.paste(moon, (0, 0), disc_mask)
    img = Image.alpha_composite(img, clipped)
    draw = ImageDraw.Draw(img)
    # night clouds drifting across the sky (behind mountain silhouettes)
    for cx, cy, rw, rh, col in ((43, 52, 33, 4, (21, 38, 55)), (64, 55, 26, 3, (27, 47, 62)),
                                (178, 82, 45, 5, (24, 44, 57)), (240, 74, 40, 3, (22, 41, 55)),
                                (283, 80, 24, 3, (29, 51, 61)), (120, 61, 24, 3, (17, 33, 49))):
        draw.ellipse((cx - rw, cy - rh, cx + rw, cy + rh), fill=col)
        draw.line((cx - rw + 6, cy - rh, cx + rw - 30, cy - rh), fill=tuple(min(255, c + 12) for c in col))
    draw.ellipse((216, 67, 262, 72), fill=(21, 40, 54))
    draw.line((228, 67, 248, 67), fill=(44, 70, 78))

    # distant mountain ridges
    far = [(0, 106), (26, 98), (48, 87), (61, 75), (69, 82), (78, 91), (94, 86), (110, 97), (131, 93), (146, 81),
           (153, 71), (160, 80), (169, 96), (187, 101), (205, 93), (224, 102), (246, 87), (257, 82), (268, 88),
           (279, 78), (288, 70), (297, 82), (308, 96), (320, 100)]
    ridge_line(draw, far, (22, 47, 55))
    # tiny snow line highlights on the far peaks
    for (sx, sy) in ((60, 75), (62, 74), (64, 76), (152, 71), (154, 72), (156, 74), (287, 70), (289, 72), (291, 74)):
        draw.point((sx, sy), fill=(91, 113, 116))
    # distant pagoda on the right ridge
    px0, py0 = 275, 83
    pag = (9, 23, 32)
    pag_hi = (34, 59, 66)
    for i, (half, yy) in enumerate(((9, 4), (8, 0), (7, -5), (6, -10), (5, -15))):
        cy = py0 + i * 4 - 1
        draw.polygon([(px0 - half - 2, cy), (px0 - half + 1, cy - 3), (px0 + half - 1, cy - 3), (px0 + half + 2, cy),
                      (px0 + half - 1, cy + 2), (px0 - half + 1, cy + 2)], fill=pag)
        draw.line((px0 - half, cy, px0 + half, cy), fill=pag_hi)
        draw.rectangle((px0 - half + 1, cy + 1, px0 + half - 1, cy + 5), fill=pag)
        if i < 4:
            draw.point((px0, cy + 2), fill=(224, 170, 82))
            if i % 2 == 0:
                draw.point((px0, cy + 3), fill=(160, 103, 56))
    draw.line((px0, py0 - 18, px0, py0 - 27), fill=pag, width=1)
    draw.point((px0, py0 - 28), fill=pag_hi)
    # second, lower ridge
    mid = [(0, 117), (34, 111), (68, 117), (96, 113), (128, 119), (160, 114), (198, 119), (224, 112), (250, 118),
           (284, 112), (306, 116), (320, 113)]
    ridge_line(draw, mid, (14, 34, 43))
    near = [(0, 130), (42, 126), (83, 130), (120, 127), (164, 130), (202, 126), (238, 130), (279, 127), (320, 129)]
    ridge_line(draw, near, (8, 24, 32))

    # world ground below the horizon
    for y in range(133, H):
        t = (y - 133) / (H - 133)
        base = lerp((12, 31, 33), (7, 17, 22), t)
        for x in range(W):
            th = BAYER[y % 4][x % 4] / 16.0
            n = rng.random() * 0.25 + th * 0.35
            c = tuple(max(0, min(255, int(v * (1 + n * 0.25)))) for v in base)
            px[x, y] = c

    # winding stone path drawn in perspective, widening toward the viewer
    path = [(156, 132), (166, 132), (200, 180), (116, 180)]
    draw.polygon(path, fill=(25, 44, 45))

    def path_edges(y: int) -> tuple[int, int]:
        t = (y - 132) / 48.0
        return int(156 - 40 * t), int(166 + 34 * t)

    # slab seams and moonlit rim on alternate stones
    row = 0
    y = 134
    while y < H:
        l, r = path_edges(y)
        draw.line((l, y, r, y), fill=(13, 29, 32))
        draw.line((l, y + 1, r, y + 1), fill=(31, 54, 53))
        row += 1
        y += 4 + row
    for k in range(6):
        y0 = 134 + k * 6 + (k * k) // 5
        if y0 >= H:
            break
        l0, r0 = path_edges(y0)
        l1, r1 = path_edges(min(H - 1, y0 + 6 + k))
        xm0 = l0 + (r0 - l0) * (0.33 if k % 2 else 0.62)
        xm1 = l1 + (r1 - l1) * (0.37 if k % 2 else 0.68)
        draw.line((xm0, y0, xm1, min(H - 1, y0 + 6 + k)), fill=(14, 31, 34))
    # path kerb stones
    for k in range(15):
        y = 133 + k * 3
        l, r = path_edges(y)
        if k % 2 == 0:
            draw.point((l - 1, y), fill=(39, 67, 64))
            draw.point((r + 1, y + 1), fill=(31, 55, 54))
            draw.point((l, y), fill=(18, 37, 39))

    # ground mist
    mist = rgba_layer()
    mdraw = ImageDraw.Draw(mist)
    for cx, cy, rw, rh, a in ((70, 132, 76, 6, 30), (170, 138, 84, 5, 25), (250, 132, 64, 5, 25),
                              (118, 147, 76, 4, 14), (228, 152, 54, 3, 12)):
        mdraw.ellipse((cx - rw, cy - rh, cx + rw, cy + rh), fill=(108, 143, 137, a))
    img = Image.alpha_composite(img, mist)
    draw = ImageDraw.Draw(img)

    # background bamboo groves (mid-distance silhouettes)
    bamboo_silhouette(draw, rng, range(2, 110), 146, -8, 76,
                      [(11, 29, 35), (14, 35, 39), (17, 42, 42)],
                      [(10, 26, 31), (15, 37, 39), (22, 50, 46)], 17)
    bamboo_silhouette(draw, rng, range(232, 318), 148, 10, 88,
                      [(10, 27, 34), (13, 33, 38), (17, 41, 42), (22, 50, 48)],
                      [(9, 24, 31), (14, 35, 39), (21, 48, 46)], 14)

    # grass tufts along the ground edges
    for _ in range(90):
        x = rng.choice([*range(0, 128), *range(198, W)])
        y = rng.randrange(140, H - 3)
        col = rng.choice(((13, 33, 33), (19, 45, 41), (28, 61, 50)))
        draw.line((x, y, x - 1, y - rng.randint(1, 3)), fill=col)
        if rng.random() < 0.5:
            draw.line((x + 1, y, x + 2, y - rng.randint(1, 3)), fill=col)

    # re-use the agent-sprite-forge bamboo frames as foreground framing
    def paste_scaled(path: Path, xy: tuple[int, int], scale: float, darken: float = 1.0) -> None:
        sp = Image.open(path).convert("RGBA")
        nw, nh = int(round(sp.width * scale)), int(round(sp.height * scale))
        sp = sp.resize((nw, nh), Image.NEAREST)
        if darken != 1.0:
            r, g, b, a = sp.split()
            r, g, b = (c.point(lambda v: int(v * darken)) for c in (r, g, b))
            sp = Image.merge("RGBA", (r, g, b, a))
        img.paste(sp, xy, sp)

    paste_scaled(ENV / "bamboo/frames/sway_0.png", (20, 74), 1.0, 0.72)
    paste_scaled(ENV / "bamboo/frames/sway_0.png", (-24, 46), 2.0, 0.95)
    paste_scaled(ENV / "bamboo/frames/sway_0.png", (260, 50), 2.0, 0.92)

    # warm glow rising from the lantern window before the lantern is pasted
    glow = rgba_layer()
    for i, (r, a) in enumerate(((54, 5), (42, 8), (32, 11), (24, 15), (17, 20), (11, 26))):
        soft_circle(glow, 242, 138, r, (255, 168, 78), a)
    img = Image.alpha_composite(img, glow)
    paste_scaled(ENV / "stone_lantern/frames/burn_0.png", (214, 91), 2.0, 0.96)

    # fireflies near the lantern and path
    draw = ImageDraw.Draw(img)
    for fx, fy, col in ((205, 118, (246, 214, 138)), (196, 132, (213, 170, 92)), (266, 124, (255, 221, 142)),
                       (280, 139, (214, 175, 104)), (124, 116, (173, 206, 139)), (136, 124, (146, 185, 133))):
        draw.point((fx, fy), fill=col)
        draw.point((fx + 1, fy), fill=(110, 131, 104))
        draw.point((fx, fy + 1), fill=(92, 112, 95))

    # corner vignette
    vig = rgba_layer()
    vd = ImageDraw.Draw(vig)
    for i in range(8):
        vd.rectangle((i * 3, i * 2, W - 1 - i * 3, H - 1 - i * 2), outline=(3, 7, 14, 19), width=1)
    img = Image.alpha_composite(img, vig)
    return img.convert("RGB")


def make_icon() -> Image.Image:
    S = 128
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # lacquer-red seal with an ink-blue night disc and a single silver blade
    d.rounded_rectangle((4, 4, S - 5, S - 5), radius=22, fill=(15, 22, 37, 255), outline=(215, 161, 79, 255), width=3)
    d.rounded_rectangle((11, 11, S - 12, S - 12), radius=17, outline=(72, 44, 35, 255), width=2)
    # moon
    d.ellipse((66, 16, 110, 60), fill=(238, 228, 198, 255))
    d.ellipse((76, 20, 108, 52), fill=(201, 191, 161, 255))
    d.ellipse((66, 16, 110, 60), outline=(250, 243, 219, 255), width=2)
    # two ink mountains and bamboo
    d.polygon([(12, 98), (38, 68), (54, 88), (67, 75), (96, 100), (116, 94), (116, 116), (12, 116)], fill=(24, 49, 57, 255))
    d.line((12, 98, 38, 68, 54, 88, 67, 75, 96, 100), fill=(92, 129, 126, 255), width=2)
    d.line((24, 116, 24, 52), fill=(44, 95, 74, 255), width=3)
    d.line((31, 116, 31, 66), fill=(59, 124, 95, 255), width=2)
    for x, y, dx, dy in ((24, 56, -9, 7), (25, 62, 10, 5), (24, 66, -8, 9), (31, 70, 10, 3), (32, 78, 9, 6)):
        d.line((x, y, x + dx, y + dy), fill=(132, 200, 161, 255), width=2)
    # blood-red sun / seal behind the vertical blade
    d.ellipse((58, 56, 104, 102), fill=(176, 44, 53, 255))
    d.ellipse((64, 60, 101, 97), outline=(225, 88, 67, 255), width=2)
    # sword: diagonal silver blade from lower-left to upper-right
    blade = [(36, 92), (78, 36), (95, 22), (92, 40), (50, 99)]
    d.polygon(blade, fill=(225, 227, 216, 255))
    d.line((42, 90, 90, 29), fill=(250, 248, 236, 255), width=2)
    d.line((52, 96, 93, 37), fill=(126, 151, 166, 255), width=2)
    d.polygon([(45, 100), (36, 96), (30, 111), (35, 108)], fill=(107, 58, 40, 255))
    d.line((42, 99, 31, 113), fill=(215, 161, 79, 255), width=3)
    d.line((46, 94, 52, 102), fill=(246, 214, 138, 255), width=3)
    # vermilion seal with the character 刃 (blade edge)
    d.rounded_rectangle((14, 84, 46, 116), radius=3, fill=(150, 35, 43, 255), outline=(246, 214, 138, 255), width=2)
    try:
        font = ImageFont.truetype(str(ROOT / "assets/fonts/MaShanZheng-Regular.ttf"), 30)
        bbox = d.textbbox((0, 0), "刃", font=font)
        tx = 30 - (bbox[2] - bbox[0]) / 2 - bbox[0]
        ty = 100 - (bbox[3] - bbox[1]) / 2 - bbox[1]
        d.text((tx, ty), "刃", font=font, fill=(250, 243, 225, 255))
    except OSError:
        d.line((22, 100, 38, 100), fill=(250, 243, 225, 255), width=2)
    return img


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    backdrop = make_backdrop()
    backdrop.save(OUT / "menu_backdrop.png", optimize=True)
    backdrop.resize((W * 4, H * 4), Image.NEAREST).save(OUT / "menu_backdrop@4x.png", optimize=True)
    icon = make_icon()
    icon.resize((256, 256), Image.NEAREST).save(OUT / "icon.png", optimize=True)
    icon.save(OUT / "icon_128.png", optimize=True)
    print(f"wrote {OUT / 'menu_backdrop.png'} ({backdrop.size})")
    print(f"wrote {OUT / 'icon.png'} (256x256)")


if __name__ == "__main__":
    main()
