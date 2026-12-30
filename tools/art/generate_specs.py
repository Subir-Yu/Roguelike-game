#!/usr/bin/env python3
"""Build Agent-Sprite-Forge PixelSpec files for 《孤刃长夜》.

The specs are plain JSON (codeart2d.pixelspec.v1). Rendering is done by
agent-sprite-forge's render_pixelspec.py, not by this script.
"""
from __future__ import annotations

import argparse
import json
import math
import random
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
SPEC_DIR = ROOT / "tools" / "art" / "specs"

# ---------------------------------------------------------------------------
# Palette — 冷月、墨色、竹青、朱砂、古金。All sprites share this wuxia palette.
# ---------------------------------------------------------------------------
PALETTE = {
    "k": "#090d17",  # ink outline
    "n": "#141f31",  # ink navy
    "N": "#263b55",  # slate blue
    "B": "#496883",  # moonlit blue highlight
    "w": "#e9e3cf",  # moon white / steel edge
    "W": "#fff8e6",  # pure highlight
    "s": "#9eabb5",  # cold steel / silver
    "g": "#3b927a",  # jade
    "G": "#84d9ad",  # jade glow
    "j": "#1c514c",  # deep jade
    "r": "#b2303c",  # vermilion
    "R": "#e15843",  # vermilion highlight
    "d": "#681d2d",  # wine / dark red
    "v": "#3d1220",  # blood cloak shadow
    "a": "#2c5f48",  # bamboo shade
    "A": "#5c9a62",  # bamboo
    "q": "#a5d37d",  # bamboo moonlit leaf
    "y": "#d7a14f",  # old gold / straw
    "Y": "#f6d68a",  # gold highlight
    "o": "#8f5e37",  # straw shade / leather
    "l": "#4b3028",  # dark leather
    "L": "#7d543b",  # leather highlight
    "h": "#171217",  # black hair
    "p": "#e2af89",  # skin
    "P": "#b67a62",  # skin shade
    "e": "#c7b9a0",  # grey hair
    "E": "#8e8883",  # grey hair shade
    "z": "#13252a",  # night ground
    "Z": "#1b3235",  # night ground patch
    "t": "#27443f",  # moss
    "u": "#3a5a4d",  # moss light
    "m": "#0c181e",  # deep ground shadow
}


def make_spec(
    name: str,
    canvas: tuple[int, int],
    anchor: tuple[int, int],
    layers: list[dict],
    frames: list[dict],
    clips: dict | None = None,
    *,
    palette: dict | None = None,
    variants: dict | None = None,
    poses: dict | None = None,
    outline: bool = True,
    outline_color: str = "k",
) -> dict:
    """Assemble and sanity-check a PixelSpec dictionary."""
    w, h = canvas
    poses = poses or {}

    def resolve(rows):
        if isinstance(rows, str):
            if rows not in poses:
                raise ValueError(f"{name}: unknown pose {rows!r}")
            return poses[rows]
        return rows

    def check_rows(rows: list[str], where: str) -> None:
        if not isinstance(rows, list) or not rows:
            raise ValueError(f"{name}: {where} rows must be a non-empty list")
        for i, row in enumerate(rows):
            if len(row) != len(list(row)):
                raise ValueError(f"{name}: {where} row {i} has unexpected chars")
            if any(ch != "." and ch not in (palette or PALETTE) for ch in row):
                bad = [ch for ch in set(row) if ch != "." and ch not in (palette or PALETTE)]
                raise ValueError(f"{name}: {where} row {i} uses unknown palette chars {bad}")

    for item in layers:
        item["rows"] = resolve(item["rows"])
        check_rows(item["rows"], f"layer {item['name']}")
    for item in frames:
        for lname, override in item.get("layers", {}).items():
            if "rows" in override:
                override["rows"] = resolve(override["rows"])
                check_rows(override["rows"], f"frame {item['name']} layer {lname}")
    spec = {
        "schema": "codeart2d.pixelspec.v1",
        "name": name,
        "canvas": [w, h],
        "anchor_px": [anchor[0], anchor[1]],
        "palette": palette or PALETTE,
        "outline": {"mode": "solid", "color": outline_color} if outline else {"mode": "none"},
        "layers": layers,
        "frames": frames,
    }
    if variants:
        spec["variants"] = variants
    if clips:
        spec["clips"] = clips
    return spec


def layer(name: str, z: int, origin: tuple[int, int], rows: str | list[str]) -> dict:
    return {"name": name, "z": z, "origin": [origin[0], origin[1]], "rows": rows}


def frame(name: str, **layer_overrides) -> dict:
    out = {"name": name}
    if layer_overrides:
        out["layers"] = {k: v for k, v in layer_overrides.items()}
    return out


def ov(rows: str | None = None, dx: int = 0, dy: int = 0, **extra) -> dict:
    d: dict = {}
    if rows is not None:
        d["rows"] = rows
    if dx:
        d["dx"] = dx
    if dy:
        d["dy"] = dy
    d.update(extra)
    return d


class PxCanvas:
    """Tiny pixel painter used to compose ASCII layers for the PixelSpec."""

    def __init__(self, w: int, h: int, fill: str = "."):
        self.w = w
        self.h = h
        self.g = [[fill for _ in range(w)] for _ in range(h)]

    def px(self, x: int, y: int, c: str) -> None:
        if 0 <= x < self.w and 0 <= y < self.h and c != ".":
            self.g[int(y)][int(x)] = c

    def cut(self, x: int, y: int) -> None:
        if 0 <= x < self.w and 0 <= y < self.h:
            self.g[int(y)][int(x)] = "."

    def rect(self, x0: int, y0: int, x1: int, y1: int, c: str) -> None:
        for y in range(int(min(y0, y1)), int(max(y0, y1)) + 1):
            for x in range(int(min(x0, x1)), int(max(x0, x1)) + 1):
                self.px(x, y, c)

    def hline(self, y: int, x0: int, x1: int, c: str) -> None:
        for x in range(int(min(x0, x1)), int(max(x0, x1)) + 1):
            self.px(x, y, c)

    def vline(self, x: int, y0: int, y1: int, c: str) -> None:
        for y in range(int(min(y0, y1)), int(max(y0, y1)) + 1):
            self.px(x, y, c)

    def ellipse(self, cx: float, cy: float, rx: float, ry: float, c: str, only_on: str | None = None) -> None:
        for y in range(int(cy - ry) - 1, int(cy + ry) + 2):
            for x in range(int(cx - rx) - 1, int(cx + rx) + 2):
                if ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1.0001:
                    if c == ".":
                        self.cut(x, y)
                    elif only_on is None or (0 <= x < self.w and 0 <= y < self.h and self.g[y][x] == only_on):
                        self.px(x, y, c)

    def line(self, x0: int, y0: int, x1: int, y1: int, c: str, width: int = 1, only_on: str | None = None) -> None:
        dx, dy = abs(x1 - x0), -abs(y1 - y0)
        sx = 1 if x0 < x1 else -1
        sy = 1 if y0 < y1 else -1
        err = dx + dy
        x, y = x0, y0
        while True:
            if width <= 1:
                if only_on is None or (0 <= x < self.w and 0 <= y < self.h and self.g[y][x] == only_on):
                    self.px(x, y, c)
            else:
                r = width // 2
                for yy in range(y - r, y + (width - r)):
                    for xx in range(x - r, x + (width - r)):
                        if only_on is None or (0 <= xx < self.w and 0 <= yy < self.h and self.g[yy][xx] == only_on):
                            self.px(xx, yy, c)
            if x == x1 and y == y1:
                break
            e2 = 2 * err
            if e2 >= dy:
                err += dy
                x += sx
            if e2 <= dx:
                err += dx
                y += sy

    def rows(self) -> list[str]:
        return ["".join(row) for row in self.g]

    def copy(self) -> "PxCanvas":
        out = PxCanvas(self.w, self.h)
        out.g = [row[:] for row in self.g]
        return out


def full_layer(name: str, z: int, canvas: PxCanvas) -> dict:
    return layer(name, z, (0, 0), canvas.rows())


# ===========================================================================
# 剑客 — the lone swordsman. 32x32, two idle frames and four walk frames.
# ===========================================================================
def build_swordsman() -> dict:
    poses = {
        # Cloak streams to the left; vermilion lining catches the moonlight.
        "cape_a": [
            "......NNNNNN..",
            "....nNNNNNNNB.",
            "...nNNNNNNNNB.",
            "..nNNNNNNNNN..",
            "..nNNNNNNNN...",
            ".nNNNNNNNB....",
            ".nNNNNNNN.....",
            "nNNNNNNNN.....",
            "nNNNNNNNn.....",
            "nNNNNNNn......",
            "nRRRRRdd......",
            ".RRRddd.......",
            "..ddd.........",
        ],
        "cape_b": [
            ".....NNNNNN...",
            "...nNNNNNNNNB.",
            "..nNNNNNNNNNB.",
            ".nNNNNNNNNNN..",
            ".nNNNNNNNNN...",
            "nNNNNNNNNB....",
            "nNNNNNNNN.....",
            "nNNNNNNNn.....",
            ".nNNNNNNn.....",
            ".nNNNNNNn.....",
            ".nRRRRRdd.....",
            "..RRRddd......",
            "...ddd........",
        ],
        "leg_l": [
            ".nNNn",
            ".nNNn",
            ".nNNn",
            ".nNNn",
            ".wsw.",
            ".wsw.",
            ".klk.",
            ".klk.",
            ".kkk.",
            ".kkk.",
        ],
        "torso": [
            "....nNwwNn......",
            "...nNNWwwNNn....",
            "...nNNnwwnNNn...",
            "..nNNNnwwnNNNn..",
            "..nNNNNnnNNNNn..",
            "..nNNNNNrNNNNn..",
            "..nNNNNrRrNNNn..",
            "..nNNNNrdrNNNn..",
            "..nNNNNn.nnNNn..",
            "..nNNNn...nNNn..",
            "..nNNn.....nNn..",
            "..nNn.......nn..",
        ],
        "head": [
            "........Yy........",
            ".......YYyy.......",
            "......YYYyyy......",
            ".....YYYyyyyyy....",
            "....YYYyyyyyoo....",
            "...YYYyyyyyyooo...",
            "..YYYyyyyyyooooo..",
            "YyyyYYYYYYYYyyyyoo",
            ".yoooooooooooood..",
            ".....nhkkkkhn.....",
            "......hpPPPh......",
        ],
        "ribbon": [
            "r....",
            "Rr...",
            ".rR..",
            ".Rr..",
            "..r..",
        ],
        "sword": [
            ".dR........",
            ".dR........",
            ".yYy.......",
            "..wW.......",
            "...wW......",
            "...wW......",
            "....wW.....",
            "....wW.....",
            ".....wW....",
            ".....Ww....",
            "......Ww...",
            "......Ww...",
            ".......Ww..",
            ".......Ww..",
            "........W..",
        ],
    }
    layers = [
        layer("cape", 0, (2, 13), "cape_a"),
        layer("ribbon", 1, (3, 8), "ribbon"),
        layer("leg_l", 2, (11, 20), "leg_l"),
        layer("leg_r", 3, (17, 20), "leg_l"),
        layer("torso", 4, (8, 12), "torso"),
        layer("head", 5, (7, 2), "head"),
        layer("sword", 6, (21, 14), "sword"),
    ]
    frames = [
        frame("idle_0"),
        frame("idle_1", head=ov(dy=1), torso=ov(dy=1), cape=ov(rows="cape_b"), sword=ov(dy=1), ribbon=ov(dx=0)),
        frame("walk_0", leg_l=ov(dx=-1, dy=-1), leg_r=ov(dx=1, dy=1), head=ov(dy=0), torso=ov(dy=0), cape=ov(rows="cape_b", dx=1), sword=ov(dy=0), ribbon=ov(dx=1)),
        frame("walk_1", leg_l=ov(dx=0, dy=0), leg_r=ov(dx=0, dy=-2), head=ov(dy=-1), torso=ov(dy=-1), cape=ov(rows="cape_a", dx=0), sword=ov(dy=-1), ribbon=ov(dx=0)),
        frame("walk_2", leg_l=ov(dx=1, dy=1), leg_r=ov(dx=-1, dy=-1), head=ov(dy=0), torso=ov(dy=0), cape=ov(rows="cape_b", dx=-1), sword=ov(dy=0), ribbon=ov(dx=-1)),
        frame("walk_3", leg_l=ov(dx=0, dy=-2), leg_r=ov(dx=0, dy=0), head=ov(dy=-1), torso=ov(dy=-1), cape=ov(rows="cape_a", dx=0), sword=ov(dy=-1), ribbon=ov(dx=0)),
    ]
    clips = {
        "idle": {"frames": ["idle_0", "idle_1"], "duration_ms": [520, 680], "loop": True},
        "walk": {"frames": ["walk_0", "walk_1", "walk_2", "walk_3"], "duration_ms": 110, "loop": True},
    }
    return make_spec("swordsman", (32, 32), (16, 31), layers, frames, clips, poses=poses)


# ===========================================================================
# 蒙面山贼 — bulky leather-clad sabre bandit. 28x30, 4-frame lumbering walk.
# ===========================================================================
def build_bandit() -> dict:
    poses = {
        "leg": [
            ".lLl.",
            ".lLl.",
            ".lLl.",
            ".Lyl.",
            ".Lyl.",
            ".ooo.",
            ".kkk.",
            ".kkk.",
            ".kkk.",
        ],
        "torso": [
            "...lLLLyyLLLl...",
            "..lLLLLyyLLLLl..",
            "..lLLLpppLLLLl..",
            "..lLLpLyyLpLLl..",
            "..lLLpLyYyLpLl..",
            "...lLLpRRpLLl...",
            "...lLLyRRyLLl...",
            "....lLLyyLLl....",
            "....lLL..LLl....",
            "...lLLl..lLLl...",
            "...lLLl..lLLl...",
        ],
        "head": [
            "....hhhhhh....",
            "...hrrrrrrh...",
            "..hrrRRRRrrh..",
            "..hpppppppph..",
            "..hpkppppkph..",
            "..hprrrrrrph..",
            "...hrRrrrrh...",
            "....hpph......",
        ],
        "sabre": [
            ".rL......",
            ".rL......",
            ".rL......",
            "oyYy.....",
            "..sws....",
            "..swWw...",
            "...swWw..",
            "...swWw..",
            "....swWw.",
            "....swWw.",
            ".....swWw",
            ".....swWw",
            ".....swww",
            "......sww",
            "......ww.",
        ],
    }
    # Trim the head rows to width 14 to keep the layering compact.
    poses["head"] = [row + "." * (14 - len(row)) if len(row) < 14 else row[:14] for row in poses["head"]]
    layers = [
        layer("leg_l", 0, (9, 19), "leg"),
        layer("leg_r", 1, (15, 19), "leg"),
        layer("torso", 2, (7, 11), "torso"),
        layer("head", 3, (8, 4), "head"),
        layer("sabre", 4, (20, 10), "sabre"),
    ]
    frames = [
        frame("walk_0", leg_l=ov(dx=-1, dy=-1), leg_r=ov(dx=1, dy=1), torso=ov(dy=0), head=ov(dy=0), sabre=ov(dy=0)),
        frame("walk_1", leg_l=ov(dx=0, dy=0), leg_r=ov(dx=0, dy=-1), torso=ov(dy=-1), head=ov(dy=-1), sabre=ov(dy=-1)),
        frame("walk_2", leg_l=ov(dx=1, dy=1), leg_r=ov(dx=-1, dy=-1), torso=ov(dy=0), head=ov(dy=0), sabre=ov(dy=0)),
        frame("walk_3", leg_l=ov(dx=0, dy=-1), leg_r=ov(dx=0, dy=0), torso=ov(dy=-1), head=ov(dy=-1), sabre=ov(dy=-1)),
    ]
    clips = {"walk": {"frames": ["walk_0", "walk_1", "walk_2", "walk_3"], "duration_ms": 160, "loop": True}}
    return make_spec("bandit", (30, 30), (15, 29), layers, frames, clips, poses=poses)


# ===========================================================================
# 黑衣刺客 — swift, hooded duelist with twin daggers and a crimson scarf.
# ===========================================================================
def build_assassin() -> dict:
    poses = {
        "scarf": [
            "......rR.",
            ".....rR..",
            "....rR...",
            "...rR....",
            "..rR.....",
            ".rR......",
            ".r.......",
        ],
        "leg": [
            ".nNn",
            ".nNn",
            ".nNn",
            ".BNn",
            ".wsw",
            ".wsw",
            ".kkk",
            ".kkk",
        ],
        "torso": [
            "....nNNNNn....",
            "...nNNNNNNn...",
            "...nNBBBNNn...",
            "...nNnNNnNn...",
            "..nNNNrrNNNn..",
            "..nNNNrRrNNn..",
            "..nNNnrrrnNn..",
            "...nNN..NNn...",
            "...nNn..nNn...",
            "...nNn..nNn...",
        ],
        "head": [
            "...nnnn...",
            "..nNNNNn..",
            ".nNNnnNNn.",
            ".nNpkkpNn.",
            ".nNrrrrNn.",
            ".nRRrrRRn.",
            "..nrrrrn..",
            "...nnnn...",
        ],
        "blade_r": [
            ".s.......",
            ".sw......",
            "..swW....",
            "...swW...",
            "....sWw..",
            ".....sw..",
            ".....s...",
        ],
        "blade_l": [
            ".......s.",
            "......ws.",
            "....Wws..",
            "...Wws...",
            "..ws.....",
            "..s......",
        ],
    }
    layers = [
        layer("scarf", 0, (2, 8), "scarf"),
        layer("leg_l", 1, (10, 20), "leg"),
        layer("leg_r", 2, (15, 20), "leg"),
        layer("torso", 3, (7, 11), "torso"),
        layer("blade_l", 4, (3, 15), "blade_l"),
        layer("head", 5, (9, 3), "head"),
        layer("blade_r", 6, (18, 14), "blade_r"),
    ]
    frames = [
        frame("walk_0", leg_l=ov(dx=-1, dy=-1), leg_r=ov(dx=1, dy=1), torso=ov(dy=0), head=ov(dy=0), scarf=ov(dx=0, dy=0), blade_r=ov(dy=0), blade_l=ov(dy=0)),
        frame("walk_1", leg_l=ov(dx=0, dy=0), leg_r=ov(dx=0, dy=-2), torso=ov(dy=-1), head=ov(dy=-1), scarf=ov(rows=[
            ".....rR..", "....rR...", "...rR....", "..rR.....", ".rR......", ".r.......", "........."
        ]), blade_r=ov(dy=-1), blade_l=ov(dy=-1)),
        frame("walk_2", leg_l=ov(dx=1, dy=1), leg_r=ov(dx=-1, dy=-1), torso=ov(dy=0), head=ov(dy=0), scarf=ov(dx=1, dy=0), blade_r=ov(dy=0), blade_l=ov(dy=0)),
        frame("walk_3", leg_l=ov(dx=0, dy=-2), leg_r=ov(dx=0, dy=0), torso=ov(dy=-1), head=ov(dy=-1), scarf=ov(dx=0, dy=1), blade_r=ov(dy=-1), blade_l=ov(dy=-1)),
    ]
    clips = {"walk": {"frames": ["walk_0", "walk_1", "walk_2", "walk_3"], "duration_ms": 90, "loop": True}}
    return make_spec("assassin", (26, 30), (13, 29), layers, frames, clips, poses=poses)


# ===========================================================================
# 铁衣武僧 — armoured warrior monk with prayer beads and an iron khakkhara.
# 38x40, 4-frame heavy walk.
# ===========================================================================
def build_monk() -> dict:
    W, H = 40, 40

    # --- legs ---
    legs = PxCanvas(W, H)
    for cx in (14, 22):
        legs.ellipse(cx, 29, 4, 4, "o")
        legs.ellipse(cx - 1, 28, 2, 2, "L")
        legs.ellipse(cx + 1, 31, 2, 1, "l")
        legs.rect(cx - 3, 32, cx + 3, 33, "w")
        for x in range(cx - 3, cx + 4):
            if (x + cx) % 2 == 0:
                legs.px(x, 33, "s")
        legs.rect(cx - 3, 34, cx + 3, 35, "l")
        legs.rect(cx - 4, 35, cx + 3, 36, "l")
        legs.hline(36, cx - 3, cx + 2, "k")
        legs.px(cx - 2, 35, "L")
        legs.px(cx + 1, 35, "L")

    # --- robe body ---
    body = PxCanvas(W, H)
    body.ellipse(18, 24, 12, 9, "o")
    # crop the lower dome so it flares into a robe hem rather than a ball
    for y in range(34, H):
        for x in range(W):
            body.cut(x, y)
    body.rect(7, 29, 29, 33, "o")
    # shading on the right side and under the belly
    body.ellipse(23, 26, 7, 7, "l", only_on="o")
    body.ellipse(17, 19, 6, 3, "L", only_on="o")
    # vertical folds on the skirt
    for x, col in ((10, "l"), (14, "L"), (22, "l"), (26, "l")):
        body.vline(x, 30, 33, col)
    # crimson kasaya sash, lower-left shoulder to right hip
    body.line(9, 17, 25, 29, "d", 5)
    body.line(10, 17, 25, 28, "r", 3)
    body.line(10, 16, 24, 27, "R", 1)
    # gold border stitches on the sash
    body.line(7, 19, 22, 31, "y", 1)
    # waist belt
    body.rect(7, 28, 29, 30, "l")
    body.hline(28, 8, 28, "L")
    body.rect(16, 28, 20, 31, "y")
    body.rect(17, 29, 19, 30, "R")
    body.px(18, 29, "W")
    # gold hem trim
    body.hline(33, 8, 28, "y")
    body.hline(34, 9, 27, "o")
    # neckline V
    for i in range(6):
        y = 14 + i
        x0, x1 = 16 - i // 2, 20 + i // 2
        body.hline(y, x0 + 1, x1 - 1, "p")
        body.px(x0, y, "y")
        body.px(x1, y, "y")
    body.vline(18, 17, 20, "P")
    # shoulders: iron pauldrons with gold rims
    for cx in (9, 27):
        body.ellipse(cx, 18, 3, 3, "N")
        body.ellipse(cx - 1, 17, 1, 1, "B")
        body.hline(21, cx - 2, cx + 2, "y")
        body.px(cx - 3, 20, "y")
        body.px(cx + 3, 20, "y")
    # bare arms and bronze bracers
    for cx in (6, 30):
        body.ellipse(cx, 23, 3, 4, "p")
        body.ellipse(cx + (1 if cx < 18 else -1), 24, 2, 3, "P", only_on="p")
        if cx < 18:
            body.rect(cx - 2, 25, cx + 2, 27, "l")
            body.hline(25, cx - 2, cx + 2, "y")
            body.hline(27, cx - 2, cx + 2, "y")
        else:
            body.rect(cx - 2, 25, cx + 2, 27, "l")
            body.hline(25, cx - 2, cx + 2, "y")
            body.hline(27, cx - 2, cx + 2, "y")

    # --- prayer beads ---
    beads = PxCanvas(W, H)
    import math
    for i in range(11):
        t = math.pi * i / 10
        bx = int(round(18 - 8.5 * math.cos(t)))
        by = int(round(20 + 7.5 * math.sin(t)))
        beads.rect(bx - 1, by - 1, bx, by, "y")
        beads.px(bx - 1, by - 1, "Y")
        beads.px(bx, by, "o")

    # --- head ---
    head = PxCanvas(W, H)
    head.rect(16, 13, 20, 16, "p")
    head.vline(19, 15, 16, "P")
    head.ellipse(18, 10, 6, 6, "p")
    head.ellipse(20, 12, 4, 3, "P", only_on="p")
    head.ellipse(15, 7, 2, 1, "W", only_on="p")
    # ears
    head.px(11, 11, "P")
    head.px(12, 11, "P")
    head.px(24, 11, "P")
    head.px(25, 11, "P")
    # stern brows and eyes
    for x, y in ((14, 9), (15, 9), (16, 9), (20, 9), (21, 9), (22, 9)):
        head.px(x, y, "h")
    for x, y in ((13, 10), (23, 10)):
        head.px(x, y, "h")
    head.rect(15, 11, 16, 11, "k")
    head.rect(20, 21 if False else 11, 21, 11, "k")
    head.px(15, 12, "P")
    head.px(21, 12, "P")
    # nose and mouth
    head.px(18, 12, "P")
    head.px(19, 12, "P")
    head.hline(14, 16, 20, "h")
    head.px(15, 14, "P")
    head.px(21, 14, "P")
    # ordination dots on the forehead
    for x, y in ((16, 6), (18, 6), (20, 6), (17, 7), (19, 7)):
        head.px(x, y, "P")

    # --- iron khakkhara (monk's staff) ---
    staff = PxCanvas(W, H)
    staff.ellipse(30, 7, 4, 4, "s")
    staff.ellipse(29, 6, 2, 2, "W", only_on="s")
    staff.ellipse(30, 7, 2, 2, ".")
    staff.px(28, 5, "B")
    # loose rings on either side of the finial
    for cx in (23, 36):
        staff.rect(cx, 8, cx + 1, 9, "y")
        staff.px(cx, 8, "Y")
        staff.px(cx + 1, 9, "o")
    # finial cap and pole
    staff.rect(29, 2, 31, 3, "y")
    staff.hline(2, 29, 31, "Y")
    staff.rect(29, 11, 31, 19, "N")
    staff.vline(29, 11, 19, "s")
    staff.vline(31, 11, 19, "n")
    staff.rect(29, 18, 31, 18, "y")
    # hand over the staff and lower pole
    staff.rect(29, 20, 31, 35, "N")
    staff.vline(29, 20, 35, "s")
    staff.vline(31, 20, 35, "n")
    for yy in (25, 31):
        staff.rect(29, yy, 31, yy, "y")
    staff.rect(28, 36, 32, 37, "y")
    staff.hline(37, 28, 32, "o")
    staff.px(28, 36, "Y")
    # right hand wraps around the shaft
    staff.ellipse(31, 28, 2, 2, "p")
    staff.px(32, 29, "P")
    staff.px(30, 27, "W")

    layers = [
        full_layer("legs", 0, legs),
        full_layer("body", 1, body),
        full_layer("beads", 2, beads),
        full_layer("head", 3, head),
        full_layer("staff", 4, staff),
    ]
    upper = {"body": ov(dy=-1), "beads": ov(dy=-1), "head": ov(dy=-1), "staff": ov(dy=-1)}
    frames = [
        frame("walk_0", legs=ov(dx=0, dy=0)),
        frame("walk_1", **upper),
        frame("walk_2", legs=ov(dx=0, dy=0), body=ov(dx=1), beads=ov(dx=1), head=ov(dx=1), staff=ov(dx=1)),
        frame("walk_3", legs=ov(dy=-1), body=ov(dy=-1), beads=ov(dy=-1), head=ov(dy=-1), staff=ov(dy=-1, dx=1)),
    ]
    clips = {"walk": {"frames": ["walk_0", "walk_1", "walk_2", "walk_3"], "duration_ms": 190, "loop": True}}
    return make_spec("monk", (W, H), (18, 39), layers, frames, clips)


# ===========================================================================
# 血衣楼主·厉无咎 — the crimson-robed final boss with a crescent guandao.
# 50x60, idle and cast frames.
# ===========================================================================
def build_boss() -> dict:
    W, H = 50, 60
    CX = 24

    def mirrored(x: int) -> int:
        return 2 * CX - x

    # --- 0. great cape billowing behind ---
    cape = PxCanvas(W, H)
    cape.ellipse(24, 40, 19, 14, "v")
    for y in range(25, H):
        for x in range(W):
            if y > 54 or (y == 54 and (x // 2) % 3 == 0) or (y == 53 and (x // 3) % 4 == 1):
                cape.cut(x, y)
    # ragged black lining touches at the hem, crimson sheen on the folds
    for x0, y0, x1, y1 in ((7, 33, 5, 52), (12, 38, 10, 53), (39, 35, 41, 52), (33, 40, 35, 53)):
        cape.line(x0, y0, x1, y1, "d", 1, only_on="v")
    for x0, y0, x1, y1 in ((9, 34, 7, 50), (36, 36, 38, 51)):
        cape.line(x0, y0, x1, y1, "k", 1, only_on="v")
    for x in range(7, 43, 3):
        for y in range(48, 55):
            if cape.g[y][x] == "v" and y >= 48:
                cape.px(x, y, "k")
                break
    # bright rim along the left windward edge
    for y in range(31, 52):
        for x in range(1, 22):
            if cape.g[y][x] != ".":
                if (y + x) % 3 == 0:
                    cape.px(x, y, "d")
                break

    # --- 1. boots ---
    boots = PxCanvas(W, H)
    for x0, x1 in ((15, 22), (26, 33)):
        boots.rect(x0, 51, x1, 58, "k")
        boots.vline(x1 - 1, 52, 56, "n")
        boots.hline(58, x0, x1, "y")
        boots.hline(57, x0, x0 + 2, "Y")
        boots.hline(51, x0, x1, "l")
        boots.px(x0 + 1, 53, "R")

    # --- 2. crimson robe ---
    body = PxCanvas(W, H)
    body.ellipse(24, 26, 11, 10, "r")
    for y in range(34, 53):
        half = int(round(9 + (y - 34) * 0.30))
        body.hline(y, CX - half, CX + half, "r")
        # shaded right flank, moonlit left flank
        body.px(CX + half, y, "d")
        body.px(CX + half - 1, y, "d")
        if y % 4 != 0:
            body.px(CX - half + 1, y, "R")
    # upper body shading
    body.ellipse(28, 28, 6, 8, "d", only_on="r")
    body.ellipse(19, 22, 5, 3, "R", only_on="r")
    body.line(30, 22, 33, 31, "l", 1, only_on="r")
    # hanging folds
    body.line(18, 37, 14, 51, "R", 1, only_on="r")
    body.line(20, 38, 19, 51, "d", 1, only_on="r")
    body.line(31, 37, 34, 51, "d", 1, only_on="r")
    body.line(29, 39, 30, 51, "k", 1, only_on="r")
    # crossed lapels framing a dark inner robe
    for y in range(16, 32):
        half = min(4, int((y - 16) * 0.32))
        for x in range(CX - half, CX + half + 1):
            body.px(x, y, "n" if (x + y) % 3 else "l")
    body.line(17, 16, 24, 31, "y", 2)
    body.line(17, 16, 24, 31, "Y", 1, only_on="y")
    body.line(31, 16, 24, 31, "y", 2)
    body.line(31, 16, 24, 30, "o", 1, only_on="y")
    # brooch closing the collar
    body.ellipse(24, 30, 2, 2, "y")
    body.px(24, 30, "R")
    body.px(23, 29, "Y")
    # wide black belt with a gold blood-moon buckle
    body.rect(14, 33, 34, 36, "l")
    body.hline(33, 15, 33, "L")
    body.hline(36, 15, 33, "k")
    body.rect(20, 32, 28, 37, "y")
    body.rect(21, 33, 27, 36, "Y")
    body.rect(23, 33, 25, 36, "d")
    body.px(24, 34, "R")
    body.px(24, 35, "R")
    body.px(22, 34, "y")
    body.px(26, 34, "y")
    # front opening of the long robe
    body.rect(23, 37, 25, 52, "l")
    body.vline(24, 37, 52, "k")
    body.vline(22, 37, 52, "y")
    body.vline(26, 37, 52, "y")
    for y in range(39, 52, 3):
        body.px(23, y, "R")
        body.px(25, y, "R")
    # gold hem and crescent-moon embroidery
    for x in range(W):
        if body.g[52][x] != ".":
            body.px(x, 52, "y")
        if body.g[51][x] in "rd" and (x < 21 or x > 27) and x % 2 == 0:
            body.px(x, 51, "o")
    body.ellipse(15, 44, 3, 3, "y", only_on="r")
    body.ellipse(16, 44, 2, 2, "r", only_on="y")
    body.vline(14, 44, 45, "Y")
    body.line(31, 46, 34, 43, "y", 1, only_on="r")
    body.px(33, 46, "y")
    body.px(34, 45, "y")
    # left sleeve hanging from the shoulder
    body.ellipse(10, 29, 4, 8, "r")
    body.ellipse(12, 32, 2, 5, "d", only_on="r")
    body.ellipse(8, 26, 1, 3, "R", only_on="r")
    body.rect(6, 36, 13, 38, "l")
    body.hline(36, 7, 13, "y")
    body.hline(38, 7, 13, "y")
    body.ellipse(9, 40, 2, 2, "p")
    body.px(9, 41, "P")
    body.px(8, 40, "P")
    # right sleeve reaching for the guandao
    body.ellipse(35, 28, 4, 5, "r")
    body.ellipse(37, 31, 4, 4, "r")
    body.ellipse(37, 30, 2, 3, "R", only_on="r")
    body.ellipse(39, 33, 2, 3, "d", only_on="r")
    body.rect(37, 33, 42, 35, "l")
    body.hline(33, 38, 42, "y")
    body.ellipse(40, 35, 2, 2, "p")
    body.px(40, 36, "P")
    body.px(41, 35, "W")

    # --- 3. long grey hair falling behind the collar ---
    hair = PxCanvas(W, H)
    hair.ellipse(16, 18, 3, 8, "e")
    hair.ellipse(32, 18, 3, 8, "e")
    for cx, sign in ((16, 1), (32, -1)):
        hair.ellipse(cx + sign, 20, 2, 5, "E", only_on="e")
        hair.line(cx - sign * 2, 11, cx - sign * 2, 22, "w", 1, only_on="e")
        hair.line(cx, 22, cx + sign, 26, "e", 1)
    hair.ellipse(15, 23, 2, 3, "E", only_on="e")
    hair.ellipse(33, 23, 2, 3, "E", only_on="e")

    # --- 4. upturned collar and black fur mantle ---
    fur = PxCanvas(W, H)
    # high collar wings behind the face
    for y in range(12, 25):
        t = y - 12
        lx0, lx1 = 10 + int(t * 0.25), 18 + int(t * 0.18)
        fur.hline(y, lx0, lx1, "k")
        fur.hline(y, lx1 - 1, lx1, "r")
        fur.px(lx0 + 1, y, "N" if y % 2 else "k")
        rx0, rx1 = mirrored(lx1), mirrored(lx0)
        fur.hline(y, rx0, rx1, "k")
        fur.hline(y, rx0, rx0 + 1, "d")
        fur.px(rx1 - 1, y, "N" if y % 2 else "k")
    # mantle across the shoulders
    fur.ellipse(14, 22, 5, 3, "k")
    fur.ellipse(34, 22, 5, 3, "k")
    fur.ellipse(24, 23, 10, 4, "k")
    # jagged fur tips
    for x in range(9, 40, 2):
        for y in range(26, 20, -1):
            if fur.g[y][x] == "k":
                fur.px(x, y + 1, "k")
                break
    # silver-blue moonlit tufts
    for x in range(10, 39, 3):
        for y in range(18, 27):
            if fur.g[y][x] == "k":
                fur.px(x, y, "N")
                if y + 1 < H and fur.g[y + 1][x] == "k":
                    fur.px(x, y + 1, "n")
                if x + 18 < 40 and x < 24:
                    fur.px(x + 1, y, "B")
                break
    for x, y in ((13, 21), (19, 21), (30, 21), (36, 21), (15, 24), (25, 25), (33, 24)):
        if fur.g[y][x] != ".":
            fur.px(x, y, "E" if x % 2 else "B")
    # golden chain clasp across the fur
    for x in range(19, 30, 2):
        fur.px(x, 25, "y")
        fur.px(x, 26, "o")
    fur.px(24, 25, "R")
    fur.px(24, 26, "R")

    # --- 5. face, crown and beard ---
    head = PxCanvas(W, H)
    # ears
    head.px(17, 12, "p")
    head.px(18, 12, "P")
    head.px(30, 12, "p")
    head.px(31, 12, "P")
    # face
    head.ellipse(24, 12, 6, 7, "p")
    head.ellipse(27, 14, 3, 4, "P", only_on="p")
    head.ellipse(21, 9, 2, 1, "W", only_on="p")
    # silver hair cap, sideburns, centre parting
    head.ellipse(24, 6, 7, 3, "e")
    for x, y in ((19, 6), (20, 6), (22, 5), (24, 5), (26, 5), (28, 6), (29, 6)):
        head.px(x, y, "w")
    for x in (21, 27, 30, 18):
        for y in range(6, 11):
            if head.g[y][x] == "e":
                head.px(x, y, "E")
    head.vline(18, 8, 12, "e")
    head.vline(19, 9, 11, "e")
    head.vline(30, 8, 12, "e")
    head.vline(29, 9, 11, "E")
    head.px(23, 7, "e")
    head.px(24, 8, "e")
    head.px(25, 7, "e")
    # topknot and gold crown
    head.ellipse(24, 4, 3, 2, "e")
    head.px(23, 3, "W")
    head.px(25, 4, "E")
    for x in range(21, 28):
        if head.g[5][x] == "e":
            head.px(x, 5, "y")
        if head.g[6][x] == "e":
            head.px(x, 6, "y")
    head.px(23, 5, "Y")
    head.px(24, 5, "Y")
    head.px(25, 6, "R")
    head.px(22, 6, "o")
    # fierce silver brows and dark eyes with a crimson glint
    for x, y in ((18, 10), (19, 10), (20, 11), (21, 11), (22, 11)):
        head.px(x, y, "E")
    for x, y in ((30, 10), (29, 10), (28, 11), (27, 11), (26, 11)):
        head.px(x, y, "E")
    for x, y in ((20, 12), (21, 12), (27, 12), (28, 12)):
        head.px(x, y, "k")
    head.px(20, 12, "R")
    head.px(28, 12, "R")
    # nose, moustache
    head.px(24, 13, "P")
    head.px(23, 14, "P")
    head.px(25, 14, "P")
    for x in (19, 20, 21, 22, 26, 27, 28, 29):
        head.px(x, 15, "e")
    head.px(21, 14, "e")
    head.px(27, 14, "e")
    head.px(24, 15, "P")
    # long beard
    for y in range(16, 26):
        if y < 19:
            half = 2 + (y - 16)
        elif y < 23:
            half = 4 - (y - 19) // 2
        else:
            half = max(0, 22 - y)
        for x in range(24 - half, 24 + half + 1):
            if y == 16 and abs(x - 24) < 1:
                continue
            head.px(x, y, "e")
    head.ellipse(26, 20, 2, 3, "E", only_on="e")
    head.ellipse(23, 19, 1, 3, "w", only_on="e")
    head.px(24, 25, "w")
    head.px(22, 23, "E")
    head.px(26, 23, "E")
    # old scar across the left brow
    head.line(18, 10, 21, 14, "R", 1, only_on="p")
    head.px(19, 12, "d")

    # --- 6. crescent guandao ---
    weapon = PxCanvas(W, H)
    # shaft from the right fist up behind the shoulder
    weapon.line(36, 51, 42, 17, "l", 3)
    weapon.line(36, 51, 42, 17, "L", 1, only_on="l")
    for yy in (23, 30, 37, 44):
        # gold wraps perpendicular to the shaft
        xx = 36 + int(round((51 - yy) * 6 / 34))
        weapon.rect(xx - 1, yy, xx + 2, yy, "y")
        weapon.px(xx - 1, yy, "Y")
    weapon.rect(34, 50, 38, 52, "y")
    weapon.px(34, 50, "Y")
    weapon.px(35, 51, "o")
    # guard
    weapon.line(39, 16, 45, 16, "y", 2)
    weapon.hline(16, 40, 44, "Y")
    weapon.px(42, 15, "R")
    # a huge crescent blade: outer disc minus an off-centre inner disc
    weapon.ellipse(42, 9, 6, 7, "s")
    weapon.ellipse(41, 8, 4, 5, "w", only_on="s")
    weapon.ellipse(46, 11, 2, 4, "B", only_on="s")
    # inner cutting edge is removed so the robe shows through the hook
    weapon.ellipse(38, 11, 5, 6, ".")
    # hard moon-white edge along the bitten inner curve and outer glint
    for y in range(2, 17):
        # rightmost blade pixel
        for x in range(W - 1, 35, -1):
            if weapon.g[y][x] not in ".k":
                weapon.px(x, y, "W" if y in (6, 7, 8, 9, 10) else weapon.g[y][x])
                break
        # inner cutting edge: first blade pixel right of the cut
        for x in range(36, W - 1):
            if weapon.g[y][x] != "." and weapon.g[y][x - 1] == ".":
                weapon.px(x, y, "W")
                if x + 1 < W and weapon.g[y][x + 1] != ".":
                    weapon.px(x + 1, y, "w")
                break

    layers = [
        full_layer("cape", 0, cape),
        full_layer("boots", 1, boots),
        full_layer("body", 2, body),
        full_layer("hair", 3, hair),
        full_layer("fur", 4, fur),
        full_layer("head", 5, head),
        full_layer("weapon", 6, weapon),
    ]
    frames = [
        frame("idle_0"),
        frame("idle_1", cape=ov(dx=-1), body=ov(dy=1), hair=ov(dy=1), fur=ov(dy=1), head=ov(dy=1), weapon=ov(dy=0)),
        frame("cast_windup", cape=ov(dx=-1), hair=ov(dy=-1), head=ov(dy=-1), weapon=ov(dy=1)),
        frame("cast_strike", cape=ov(dx=1), body=ov(dx=1, dy=1), hair=ov(dx=1, dy=1), fur=ov(dx=1, dy=1), head=ov(dx=1, dy=1), weapon=ov(dy=2)),
    ]
    clips = {
        "idle": {"frames": ["idle_0", "idle_1"], "duration_ms": [620, 700], "loop": True},
        "cast": {"frames": ["cast_windup", "cast_strike"], "duration_ms": [260, 180], "loop": False},
    }
    return make_spec("boss", (W, H), (25, 59), layers, frames, clips)


# ===========================================================================
# 灵气珠 — three colour variants (回春/玄铁/天罡) sharing one spec.
# ===========================================================================
QI_PALETTE = {
    **PALETTE,
    "c": "#2a7fb8",  # orb body
    "C": "#56b8e6",  # orb glow
    "x": "#bfeaff",  # orb core
}


def build_qi_orb() -> dict:
    W = H = 12
    canvases = []
    for hx, hy, sx, sy in ((5, 5, 8, 8), (6, 5, 7, 8), (5, 6, 8, 7)):
        c = PxCanvas(W, H)
        c.ellipse(6, 6, 4, 4, "c")
        # shaded lower-right swirl and a roaming bright core
        c.ellipse(sx, sy, 2, 2, "N", only_on="c")
        c.ellipse(hx - 1, hy, 2, 2, "C", only_on="c")
        c.ellipse(hx, hy, 1, 1, "x", only_on="C")
        c.px(hx - 1, hy, "W")
        c.px(hx, hy, "W")
        canvases.append(c)
    layers = [full_layer("orb", 0, canvases[0])]
    frames = [frame("orb_0")] + [frame(f"orb_{i}", orb=ov(canvases[i].rows())) for i in (1, 2)]
    clips = {"float": {"frames": ["orb_0", "orb_1", "orb_2"], "duration_ms": [150, 150, 170], "loop": True}}
    variants = {
        "heal": {"c": "#2e8b74", "C": "#69d6a8", "N": "#1c514c", "x": "#d6ffdf", "W": "#f4fff0"},
        "steel": {"c": "#4b6482", "C": "#9bb8cf", "N": "#263b55", "x": "#f0f6ff", "W": "#ffffff"},
        "heaven": {"c": "#b17a2a", "C": "#e9b24b", "N": "#6b4420", "x": "#fff1a8", "W": "#fffbe0"},
    }
    return make_spec("qi_orb", (W, H), (6, 6), layers, frames, clips, palette=QI_PALETTE, variants=variants)


def build_gourd() -> dict:
    W, H = 14, 18
    c = PxCanvas(W, H)
    # lower bulb
    c.ellipse(7, 12, 4, 4, "g")
    c.ellipse(5, 11, 2, 2, "G", only_on="g")
    c.ellipse(9, 14, 2, 3, "j", only_on="g")
    c.px(5, 12, "W")
    # waist cord
    c.hline(9, 4, 10, "r")
    c.px(7, 9, "R")
    c.px(8, 9, "d")
    c.px(6, 10, "R")
    c.px(9, 10, "d")
    # upper bulb
    c.ellipse(7, 7, 3, 3, "g")
    c.ellipse(6, 7, 1, 2, "G", only_on="g")
    c.ellipse(9, 8, 1, 2, "j", only_on="g")
    c.px(5, 7, "W")
    # neck and cork
    c.rect(6, 3, 8, 4, "g")
    c.px(6, 3, "G")
    c.rect(6, 2, 8, 2, "y")
    c.hline(1, 6, 8, "y")
    c.px(6, 1, "Y")
    c.px(7, 1, "y")
    c.px(8, 2, "o")
    # a small leaf tucked behind the waist cord
    c.px(11, 9, "A")
    c.px(12, 8, "q")
    c.px(11, 10, "a")
    layers = [layer("gourd", 0, (0, 0), c.rows())]
    frames = [frame("bob_0"), frame("bob_1", gourd=ov(dx=-1))]
    clips = {"float": {"frames": ["bob_0", "bob_1"], "duration_ms": [460, 460], "loop": True}}
    return make_spec("gourd", (W, H), (7, 17), layers, frames, clips)


def build_moon_qi() -> dict:
    """A crescent of moonlit sword energy flying to the right."""
    W, H = 20, 10
    # two frames with slightly different crescent thickness and trailing wisps
    canvases = []
    for ccx, tail in ((4, 3), (3, 2)):
        c = PxCanvas(W, H)
        c.ellipse(9, 5, 9, 3, "c")
        c.ellipse(11, 4, 3, 2, "C", only_on="c")
        c.ellipse(14, 5, 2, 2, "w", only_on="c")
        c.px(15, 4, "W")
        c.px(15, 6, "W")
        c.ellipse(ccx, 5, 8, 3, ".")
        # trailing qi from the two tips
        c.line(9, 2, tail, 1, "c", 1)
        c.line(9, 8, tail, 8, "c", 1)
        c.px(tail, 1, "C")
        c.px(tail, 8, "C")
        canvases.append(c)
    layers = [full_layer("wave", 0, canvases[0])]
    frames = [frame("fly_0"), frame("fly_1", wave=ov(canvases[1].rows()))]
    clips = {"fly": {"frames": ["fly_0", "fly_1"], "duration_ms": [90, 90], "loop": True}}
    return make_spec("moon_qi", (W, H), (10, 5), layers, frames, clips, palette=QI_PALETTE)


def build_blood_slash() -> dict:
    W, H = 18, 12
    canvases = []
    for i, (ccx, ccy) in enumerate(((3, 6), (4, 5))):
        c = PxCanvas(W, H)
        c.ellipse(8, 6, 8, 4, "r")
        c.ellipse(10, 5, 3, 2, "R", only_on="r")
        c.ellipse(13, 6, 2, 2, "w", only_on="r")
        c.px(14, 5, "W")
        c.px(14, 8, "R")
        c.ellipse(ccx, ccy, 7, 4, ".")
        # blood-red droplets trailing from the crescent horns
        c.px(2, 3, "r")
        c.px(4, 2, "d")
        c.px(1, 8, "r")
        c.px(4, 10, "d")
        canvases.append(c)
    layers = [full_layer("slash", 0, canvases[0])]
    frames = [frame("fly_0"), frame("fly_1", slash=ov(canvases[1].rows()))]
    clips = {"fly": {"frames": ["fly_0", "fly_1"], "duration_ms": [85, 85], "loop": True}}
    return make_spec("blood_slash", (W, H), (9, 6), layers, frames, clips)


def build_poison_dart() -> dict:
    W, H = 14, 8
    canvases = []
    for i, dx in enumerate((0, 0)):
        c = PxCanvas(W, H)
        # tail leaf
        c.ellipse(3, 4, 2, 1, "g")
        c.px(2, 4, "G")
        c.px(3, 3, "j")
        # shaft
        c.rect(4, 4, 10, 4, "g")
        c.hline(5, 4, 9, "G")
        # barbed jade head
        c.ellipse(10, 4, 2, 2, "g")
        c.px(10, 3, "G")
        c.px(11, 4, "W")
        c.px(12, 4, "G")
        # venom bead
        c.px(7, 6, "G" if i == 0 else "g")
        canvases.append(c)
    layers = [full_layer("dart", 0, canvases[0])]
    frames = [frame("fly_0"), frame("fly_1", dart=ov(canvases[1].rows()))]
    clips = {"fly": {"frames": ["fly_0", "fly_1"], "duration_ms": [70, 70], "loop": True}}
    return make_spec("poison_dart", (W, H), (7, 4), layers, frames, clips)


def build_pear_needle() -> dict:
    W, H = 12, 8
    canvases = []
    for i in range(2):
        c = PxCanvas(W, H)
        # two white pear-blossom petals at the tail
        c.ellipse(2, 2, 1, 1, "w")
        c.ellipse(2, 5, 1, 1, "w")
        c.px(2, 2, "R" if i == 0 else "y")
        c.px(1, 2, "W")
        c.px(2, 5, "y")
        c.px(1, 5, "w")
        # needle shaft and point
        c.hline(4, 3, 8, "s")
        c.hline(4, 4, 8, "w")
        c.px(7, 3, "w")
        c.px(8, 3, "s")
        c.px(9, 4, "w")
        c.px(10, 4, "W")
        if i == 1:
            c.px(5, 3, "w")
            c.px(6, 3, "W")
        canvases.append(c)
    layers = [full_layer("needle", 0, canvases[0])]
    frames = [frame("fly_0"), frame("fly_1", needle=ov(canvases[1].rows()))]
    clips = {"fly": {"frames": ["fly_0", "fly_1"], "duration_ms": [65, 65], "loop": True}}
    return make_spec("pear_needle", (W, H), (6, 4), layers, frames, clips)


def build_ground_tile() -> dict:
    """Seamless 64px moonlit slate courtyard tile, three shimmer frames."""
    S = 64

    def tset(c: PxCanvas, x: int, y: int, col: str) -> None:
        c.px(x % S, y % S, col)

    def base_canvas() -> PxCanvas:
        c = PxCanvas(S, S, "z")
        # Four courses of flagstones, 16px tall, half-offset joints.
        for row in range(4):
            y0 = row * 16
            for x in range(S):
                tset(c, x, y0, "m")
                if (x + row) % 7 == 0:
                    tset(c, x, y0, "z")
            off = (row % 2) * 8 + 2
            for j in range(4):
                x = off + j * 16
                for y in range(1, 16):
                    if y == 5 and j % 2 == 0:
                        continue
                    tset(c, x, y0 + y, "m")
            # a soft cool highlight near the upper-left of each slab
            for j in range(4):
                sx = off + j * 16
                for x in (sx + 3, sx + 4, sx + 5):
                    if (x + row * 3 + j) % 2 == 0:
                        tset(c, x, y0 + 3, "Z")
                tset(c, (sx + 7) % S, y0 + 6, "Z")
        rng = random.Random(20261230)
        # worn pale veins and dark cracks scattered inside the slabs
        for _ in range(26):
            x = rng.randrange(S)
            y = rng.randrange(1, S)
            if c.g[y][x] == "z":
                c.px(x, y, "Z")
            if rng.random() < 0.45:
                nx, ny = (x + rng.choice((-1, 1))) % S, (y + rng.choice((0, 1))) % S
                if c.g[ny][nx] == "z":
                    c.px(nx, ny, "Z")
        # moss creeping over the joints
        for _ in range(14):
            x = rng.randrange(S)
            y = rng.randrange(S)
            rx, ry = rng.choice((2, 3)), rng.choice((1, 2))
            for yy in range(y - ry, y + ry + 1):
                for xx in range(x - rx, x + rx + 1):
                    qx, qy = xx % S, yy % S
                    if c.g[qy][qx] in "zmZ" and rng.random() < 0.75:
                        c.px(qx, qy, "t")
                    if c.g[qy][qx] == "t" and rng.random() < 0.32:
                        c.px(qx, qy, "u")
        return c

    base = base_canvas()
    canvases = [base]
    for i in (1, 2):
        c = base.copy()
        rng = random.Random(900 + i)
        # a few tiny drifting qi glints make the courtyard feel alive
        for _ in range(5):
            x = rng.randrange(S)
            y = rng.randrange(1, S)
            if c.g[y][x] in "ztZ":
                c.px(x, y, "u" if i == 1 else "B")
        canvases.append(c)
    layers = [full_layer("ground", 0, canvases[0])]
    frames = [
        frame("tile_0"),
        frame("tile_1", ground=ov(canvases[1].rows())),
        frame("tile_2", ground=ov(canvases[2].rows())),
    ]
    clips = {"idle": {"frames": ["tile_0", "tile_1", "tile_2"], "duration_ms": [1400, 1400, 1400], "loop": True}}
    return make_spec("moon_ground", (S, S), (32, 32), layers, frames, clips, outline=False)


def build_bamboo() -> dict:
    W, H = 40, 64
    stalks = PxCanvas(W, H)

    def draw_stalk(c: PxCanvas, x: int, top: int, bottom: int, phase: int) -> None:
        for y in range(top, bottom + 1):
            c.px(x, y, "a")
            c.px(x + 1, y, "A")
            c.px(x + 2, y, "A")
            c.px(x + 3, y, "q" if (y + phase) % 5 == 0 else "A")
        for y in range(bottom - phase, top - 1, -11):
            c.hline(y, x - 1, x + 4, "a")
            c.hline(y + 1, x - 1, x + 4, "A")
            c.px(x - 1, y, "q")
            c.px(x + 4, y, "a")
            c.px(x + 5, y + 1, "a")

    draw_stalk(stalks, 8, 12, 61, 3)
    draw_stalk(stalks, 19, 5, 61, 8)
    draw_stalk(stalks, 29, 21, 61, 1)

    leaves = PxCanvas(W, H)

    def leaf(c: PxCanvas, x: float, y: float, dx: float, dy: float, col: str = "A", thick: bool = False) -> None:
        n = int(max(abs(dx), abs(dy)))
        for i in range(n + 1):
            t = i / max(n, 1)
            xx = min(max(int(round(x + dx * t)), 2), W - 3)
            yy = min(max(int(round(y + dy * t + (t * t) * 1.5)), 1), H - 2)
            c.px(xx, yy, col)
            if thick and i < n * 0.6:
                c.px(xx, yy + 1, "a")
            if i == n:
                c.px(xx, yy, "q")
            elif i == n - 2 and col != "a":
                c.px(xx, yy, "A")

    # drooping leaf sprays from each stalk node
    sprays = [
        (8, 13, -1, 0.2), (8, 24, -1, 0.1), (8, 35, -1, 0.35),
        (19, 6, 1, -0.3), (19, 17, -1, 0.0), (19, 17, 1, 0.1),
        (19, 28, -1, 0.2), (19, 28, 1, 0.3),
        (29, 22, -1, 0.0), (29, 22, 1, 0.2), (29, 33, 1, 0.3),
    ]
    rng = random.Random(77)
    for (bx, by, direction, droop) in sprays:
        for _ in range(4):
            dx = direction * rng.randint(5, 9)
            dy = rng.randint(2, 8) + int(droop * 4)
            sx = bx + (4 if direction > 0 else -1)
            sy = by + rng.randint(0, 3)
            leaf(leaves, sx, sy, dx, dy + 2, rng.choice(("A", "a", "A", "q")))
    # top plume
    for dx, dy in ((-7, 4), (-5, 7), (-3, 9), (3, 8), (6, 5), (8, 3), (-2, 5)):
        leaf(leaves, 22, 5, dx, dy, "A")
    layers = [full_layer("stalks", 0, stalks), full_layer("leaves", 1, leaves)]
    frames = [frame("sway_0"), frame("sway_1", leaves=ov(dx=1, dy=0))]
    clips = {"idle": {"frames": ["sway_0", "sway_1"], "duration_ms": [1100, 1100], "loop": True}}
    # Leafy bamboo has many two-pixel-wide dark green stems; an automatic ink
    # outline turns every leaf junction into an L-shaped ink blob, so this prop
    # deliberately uses its own dark bamboo shadow colour as the silhouette.
    return make_spec("bamboo", (W, H), (20, 62), layers, frames, clips, outline=False)


def build_lantern() -> dict:
    W, H = 28, 44
    stone = PxCanvas(W, H)
    # plinth
    stone.rect(4, 39, 23, 42, "s")
    stone.hline(39, 5, 22, "w")
    stone.hline(42, 5, 22, "N")
    stone.hline(41, 5, 22, "n")
    stone.px(4, 40, "N")
    # pillar
    stone.rect(11, 27, 16, 38, "s")
    stone.vline(11, 27, 38, "w")
    stone.vline(12, 28, 38, "s")
    stone.vline(15, 28, 38, "N")
    stone.vline(16, 27, 38, "n")
    # lantern box
    stone.rect(6, 20, 21, 26, "s")
    stone.hline(20, 6, 21, "w")
    stone.hline(26, 7, 20, "N")
    stone.vline(6, 20, 26, "w")
    stone.vline(21, 20, 26, "n")
    stone.rect(8, 21, 19, 25, "k")
    # roof: five tapering tiles with upturned eaves
    roof = [(13, 16), (11, 18), (9, 20), (7, 22), (5, 24), (3, 25)]
    for i, (x0, x1) in enumerate(roof):
        y = 13 + i
        stone.hline(y, x0, x1, "N")
        stone.hline(y, x0, min(x1, x0 + 3), "B")
        if i in (1, 3):
            stone.px((x0 + x1) // 2, y, "s")
    stone.hline(19, 1, 26, "N")
    stone.hline(20, 3, 24, "s")
    stone.px(1, 18, "B")
    stone.px(26, 18, "B")
    stone.px(2, 19, "s")
    stone.px(25, 19, "s")
    # finial
    stone.rect(13, 10, 14, 12, "B")
    stone.hline(9, 12, 15, "s")
    stone.px(13, 8, "N")
    stone.px(14, 8, "y")
    stone.px(14, 10, "s")
    flames = [
        ["...yY...", "..yYYy..", "..yWWY..", "..yWWy..", "...yy..."],
        ["...Y....", "..yYYy..", "..yYWY..", "..yWWy..", "..yyy..."],
        ["..y.....", "..yYy...", "..yWWy..", "..yYWy..", "...yyy.."],
    ]
    def lit(rows: list[str]) -> PxCanvas:
        c = stone.copy()
        for r, row in enumerate(rows):
            for q, ch in enumerate(row):
                if ch != ".":
                    c.px(10 + q, 21 + r, ch)
        return c

    layers = [full_layer("lantern", 0, lit(flames[0]))]
    frames = [
        frame("burn_0"),
        frame("burn_1", lantern=ov(lit(flames[1]).rows())),
        frame("burn_2", lantern=ov(lit(flames[2]).rows())),
    ]
    clips = {"idle": {"frames": ["burn_0", "burn_1", "burn_2"], "duration_ms": [180, 120, 140], "loop": True}}
    return make_spec("stone_lantern", (W, H), (14, 42), layers, frames, clips)


BUILDERS = {
    "swordsman": build_swordsman,
    "bandit": build_bandit,
    "assassin": build_assassin,
    "monk": build_monk,
    "boss": build_boss,
    "qi_orb": build_qi_orb,
    "gourd": build_gourd,
    "moon_qi": build_moon_qi,
    "blood_slash": build_blood_slash,
    "poison_dart": build_poison_dart,
    "pear_needle": build_pear_needle,
    "moon_ground": build_ground_tile,
    "bamboo": build_bamboo,
    "stone_lantern": build_lantern,
}


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("names", nargs="*", help="spec names to write (default: all)")
    args = parser.parse_args()
    names = args.names or sorted(BUILDERS)
    SPEC_DIR.mkdir(parents=True, exist_ok=True)
    for name in names:
        if name not in BUILDERS:
            raise SystemExit(f"unknown spec: {name}")
        spec = BUILDERS[name]()
        path = SPEC_DIR / f"{name}.pixelspec.json"
        path.write_text(json.dumps(spec, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
        print(f"wrote {path.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
