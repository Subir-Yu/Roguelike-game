#!/usr/bin/env python3
"""Process WorkBuddy AI-generated map art into game-ready overrides.

Raw outputs live in docs/art_sources/environment/<name>_raw.jpg (2048x2048 JPEG,
generated on a magenta chroma-key background).  This script:

  * keys out the magenta background (border-connected, colour-distance matte),
  * removes the magenta fringe from edge pixels (unmix + despill),
  * crops to the opaque bounding box and scales (premultiplied LANCZOS) into
    assets/art/ai_generated/environment/<name>.png,
  * turns the seamless foundry floor texture into a 256x256 tile.
  * The bamboo dirt road is NOT an image asset: it is drawn procedurally by
    scripts/game/road_layer.gd and has no entry here.

Run with the bundled Python (Pillow + numpy):
    <bundled-python> tools/art/process_map_ai_art.py
"""
from __future__ import annotations

import io
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
RAW = ROOT / "docs" / "art_sources" / "environment"
OUT = ROOT / "assets" / "art" / "ai_generated" / "environment"

# name -> (raw file stem, max width, max height) in world pixels.
SPRITES = {
    "rock_0": ("rock_0_raw", 56, 52),
    "rock_1": ("rock_1_raw", 56, 52),
    "crate_bamboo": ("crate_bamboo_raw", 52, 52),
    "barrel_bamboo": ("barrel_bamboo_raw", 42, 50),
    "stele_bamboo": ("stele_bamboo_raw", 84, 100),
    "crate_foundry": ("crate_foundry_raw", 54, 54),
    "barrel_foundry": ("barrel_foundry_raw", 42, 50),
    "machine_foundry": ("machine_foundry_raw", 80, 76),
    "stele_foundry": ("stele_foundry_raw", 82, 98),
}

# name -> (raw file stem, tile size)
TILES = {
    "floor_foundry": ("floor_foundry_raw", 256),
}


def estimate_bg(rgb: np.ndarray) -> np.ndarray:
    """Median colour of the outer frame (the generated background)."""
    band = max(4, rgb.shape[0] // 64)
    border = np.concatenate(
        [
            rgb[:band].reshape(-1, 3),
            rgb[-band:].reshape(-1, 3),
            rgb[:, :band].reshape(-1, 3),
            rgb[:, -band:].reshape(-1, 3),
        ]
    )
    return np.median(border, axis=0).astype(np.float32)


def key_magenta(im: Image.Image) -> Image.Image:
    """Border-connected magenta key -> RGBA with decontaminated edges."""
    rgb = np.asarray(im.convert("RGB"), dtype=np.float32)
    h, w, _ = rgb.shape
    bg = estimate_bg(rgb)

    # Colour distance to the sampled background colour.
    dist = np.linalg.norm(rgb - bg, axis=2)

    # How magenta-ish is the pixel? Background has high R, low G, B > G.
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    magenta = np.minimum(r, b) - g  # large (>60) on the generated backdrop
    bg_like = (dist < 115.0) | ((magenta > 70.0) & (dist < 210.0))

    # Border-connected flood fill so interior magenta-ish reflections survive.
    from collections import deque

    visited = np.zeros((h, w), dtype=bool)
    mask = np.zeros((h, w), dtype=bool)
    dq: deque[tuple[int, int]] = deque()
    for x in range(w):
        for y in (0, h - 1):
            if bg_like[y, x] and not visited[y, x]:
                visited[y, x] = True
                dq.append((y, x))
    for y in range(h):
        for x in (0, w - 1):
            if bg_like[y, x] and not visited[y, x]:
                visited[y, x] = True
                dq.append((y, x))
    while dq:
        y, x = dq.popleft()
        mask[y, x] = True
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            ny, nx = y + dy, x + dx
            if 0 <= ny < h and 0 <= nx < w and not visited[ny, nx] and bg_like[ny, nx]:
                visited[ny, nx] = True
                dq.append((ny, nx))

    alpha = np.where(mask, 0.0, 1.0).astype(np.float32)

    # Soft matte on the 2px rim touching the keyed background.
    def dilate(a: np.ndarray) -> np.ndarray:
        out = a.copy()
        out[1:, :] = np.maximum(out[1:, :], a[:-1, :])
        out[:-1, :] = np.maximum(out[:-1, :], a[1:, :])
        out[:, 1:] = np.maximum(out[:, 1:], a[:, :-1])
        out[:, :-1] = np.maximum(out[:, :-1], a[:, 1:])
        return out

    rim = (dilate(mask) & ~mask)
    rim2 = (dilate(dilate(mask)) & ~mask & ~rim)
    edge = rim | rim2
    soft = np.clip((dist - 34.0) / 120.0, 0.0, 1.0)
    alpha = np.where(edge, np.minimum(alpha, soft), alpha)

    # Unmix background colour on partially transparent pixels.
    a = np.clip(alpha, 1e-3, 1.0)[..., None]
    fg = (rgb - (1.0 - a) * bg[None, None, :]) / a
    fg = np.clip(fg, 0.0, 255.0)
    # Extra despill: kill residual magenta cast along the edge.
    fr, fg_, fb = fg[..., 0], fg[..., 1], fg[..., 2]
    spill = np.maximum(0.0, np.minimum(fr, fb) - fg_ - 12.0) * 0.85
    fg[..., 0] = fr - spill
    fg[..., 2] = fb - spill
    fg[..., 1] = fg_ + spill * 0.25
    out = np.concatenate([np.clip(fg, 0, 255), (alpha * 255.0)[..., None]], axis=2)
    return Image.fromarray(out.astype(np.uint8), "RGBA")


def fit_premultiplied(im: Image.Image, max_w: int, max_h: int) -> Image.Image:
    w, h = im.size
    scale = min(max_w / w, max_h / h)
    tw, th = max(1, round(w * scale)), max(1, round(h * scale))
    arr = np.asarray(im, dtype=np.float32) / 255.0
    prem = arr.copy()
    prem[..., :3] *= prem[..., 3:4]
    chans = []
    for c in range(4):
        ch = Image.fromarray(prem[..., c], "F").resize((tw, th), Image.Resampling.LANCZOS)
        chans.append(np.asarray(ch, dtype=np.float32))
    res = np.stack(chans, axis=2)
    a = np.clip(res[..., 3:4], 1e-4, 1.0)
    res[..., :3] = np.clip(res[..., :3] / a, 0.0, 1.0)
    res[..., 3] = np.clip(res[..., 3], 0.0, 1.0)
    return Image.fromarray((res * 255.0 + 0.5).astype(np.uint8), "RGBA")


def process_sprite(name: str, raw_stem: str, max_w: int, max_h: int) -> None:
    src = RAW / f"{raw_stem}.jpg"
    keyed = key_magenta(Image.open(src))
    bbox = keyed.getbbox()
    if bbox is None:
        raise RuntimeError(f"{src} keyed to an empty image")
    cropped = keyed.crop(bbox)
    final = fit_premultiplied(cropped, max_w, max_h)
    OUT.mkdir(parents=True, exist_ok=True)
    dst = OUT / f"{name}.png"
    final.save(dst, optimize=True)
    print(f"SPRITE {name}: bbox={bbox} -> {final.size}  {dst.relative_to(ROOT)}")


def process_tile(name: str, raw_stem: str, size: int) -> None:
    """Colour tile: center-crop square, then optionally wrap-seamless."""
    src = RAW / f"{raw_stem}.jpg"
    im = Image.open(src).convert("RGB")
    side = min(im.size)
    left = (im.width - side) // 2
    top = (im.height - side) // 2
    im = im.crop((left, top, left + side, top + side))
    im = im.resize((size, size), Image.Resampling.LANCZOS)
    im = im.filter(ImageFilter.UnsharpMask(radius=1.0, percent=45, threshold=2))
    OUT.mkdir(parents=True, exist_ok=True)
    dst = OUT / f"{name}.png"
    im.save(dst, optimize=True)
    print(f"TILE   {name}: {im.size}  {dst.relative_to(ROOT)}")


def main() -> int:
    only = sys.argv[1:] or None
    for name, (stem, w, h) in SPRITES.items():
        if only and name not in only:
            continue
        process_sprite(name, stem, w, h)
    for name, (stem, size) in TILES.items():
        if only and name not in only:
            continue
        process_tile(name, stem, size)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
