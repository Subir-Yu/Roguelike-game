#!/usr/bin/env python3
"""Small code-drawn VFX textures + palette-swapped player crescent.

Outputs:
  assets/art/vfx/glow.png        warm radial light (64x64)
  assets/art/vfx/shadow.png      soft ground shadow (48x18)
  assets/art/projectiles/moon_slash/frames/fly_0.png / fly_1.png
  assets/art/vfx/preview_vfx.png contact sheet for review
"""
from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "assets" / "art"
VFX = ART / "vfx"

# blood-red enemy crescent -> pale moonlit player crescent
SLASH_REMAP = {
    "#b2303c": "#6fb6d9",  # mid blade body
    "#e15843": "#eefaff",  # hot core
    "#681d2d": "#2f6590",  # deep edge
    "#3d1220": "#132b48",  # shadow edge
    "#f6d68a": "#fff3c4",  # sparks become pale glints
    "#d7a14f": "#b7dff2",
}


def hex_to_rgb(value: str) -> tuple[int, int, int]:
    value = value.lstrip("#")
    return tuple(int(value[i:i + 2], 16) for i in (0, 2, 4))


def make_glow() -> Image.Image:
    size = 64
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    px = img.load()
    cx = cy = (size - 1) / 2
    for y in range(size):
        for x in range(size):
            d = ((x - cx) ** 2 + (y - cy) ** 2) ** 0.5 / (size / 2)
            if d >= 1:
                continue
            a = (1 - d) ** 2.1
            # banded alpha gives it a subtle pixel-art falloff
            a = round(a * 12) / 12
            px[x, y] = (255, 232, 186, int(255 * a))
    return img


def make_shadow() -> Image.Image:
    w, h = 48, 18
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = img.load()
    for y in range(h):
        for x in range(w):
            nx = (x - (w - 1) / 2) / (w / 2)
            ny = (y - (h - 1) / 2) / (h / 2)
            d = nx * nx + ny * ny
            if d >= 1:
                continue
            a = (1 - d) ** 0.8
            a = round(a * 8) / 8
            px[x, y] = (4, 9, 14, int(190 * a))
    return img


def make_moon_slash() -> None:
    src = ART / "projectiles" / "blood_slash" / "frames"
    out = ART / "projectiles" / "moon_slash" / "frames"
    out.mkdir(parents=True, exist_ok=True)
    mapping = {hex_to_rgb(k): hex_to_rgb(v) for k, v in SLASH_REMAP.items()}
    for i in range(2):
        im = Image.open(src / f"fly_{i}.png").convert("RGBA")
        px = im.load()
        unexplained: set[tuple[int, int, int]] = set()
        for y in range(im.height):
            for x in range(im.width):
                r, g, b, a = px[x, y]
                if a == 0:
                    continue
                target = mapping.get((r, g, b))
                if target is not None:
                    px[x, y] = (*target, a)
                else:
                    unexplained.add((r, g, b))
        im.save(out / f"fly_{i}.png")
        print(f"moon_slash fly_{i}: {im.size}, unmapped colours: {sorted(unexplained)}")


def make_boss_telegraph() -> Image.Image:
    """Ground warning ellipse shown while a boss winds up its dash."""
    w, h = 112, 64
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    cx, cy = w // 2, h // 2
    # soft blood-red fill
    draw.ellipse((8, 8, w - 9, h - 9), fill=(214, 62, 52, 48))
    draw.ellipse((20, 16, w - 21, h - 17), fill=(255, 128, 84, 40))
    # outer + inner rings
    draw.ellipse((5, 5, w - 6, h - 6), outline=(255, 150, 112, 235), width=3)
    draw.ellipse((11, 10, w - 12, h - 11), outline=(214, 62, 52, 210), width=2)
    draw.ellipse((cx - 16, cy - 8, cx + 16, cy + 8), outline=(255, 210, 150, 225), width=2)
    # four inward-facing ticks at the cardinal points
    draw.rectangle((cx - 2, 0, cx + 1, 10), fill=(255, 190, 130, 245))
    draw.rectangle((cx - 2, h - 11, cx + 1, h - 1), fill=(255, 190, 130, 245))
    draw.rectangle((0, cy - 2, 9, cy + 1), fill=(255, 190, 130, 245))
    draw.rectangle((w - 10, cy - 2, w - 1, cy + 1), fill=(255, 190, 130, 245))
    # centre glint
    draw.rectangle((cx - 3, cy - 1, cx + 2, cy + 0), fill=(255, 238, 200, 235))
    draw.rectangle((cx - 1, cy - 3, cx, cy + 2), fill=(255, 238, 200, 235))
    return img


def main() -> None:
    VFX.mkdir(parents=True, exist_ok=True)
    glow = make_glow()
    glow.save(VFX / "glow.png")
    shadow = make_shadow()
    shadow.save(VFX / "shadow.png")
    make_boss_telegraph().save(VFX / "boss_telegraph.png")
    make_moon_slash()
    # tiny review sheet
    sheet = Image.new("RGBA", (64 + 48 + 18 * 2 + 40, 80), (10, 18, 28, 255))
    sheet.alpha_composite(glow, (6, 8))
    sheet.alpha_composite(shadow, (80, 30))
    for i in range(2):
        sl = Image.open(ART / "projectiles" / "moon_slash" / "frames" / f"fly_{i}.png").convert("RGBA").resize((36, 24), Image.NEAREST)
        sheet.alpha_composite(sl, (138 + i * 40, 26))
    sheet.resize((sheet.width * 4, sheet.height * 4), Image.NEAREST).save(VFX / "preview_vfx.png")
    meta = {
        "schema": "codeart2d.codeart_meta.v1",
        "art_source": "code",
        "placeholder": False,
        "disclosure": "code-drawn VFX + palette remap of agent-sprite-forge crescent",
        "generator": "tools/art/generate_vfx.py",
        "palette_remap": SLASH_REMAP,
    }
    (ART / "projectiles" / "moon_slash" / "codeart-meta.json").write_text(json.dumps(meta, indent=2), encoding="utf-8")
    print("wrote", VFX / "glow.png", VFX / "shadow.png", VFX / "boss_telegraph.png")


if __name__ == "__main__":
    main()
