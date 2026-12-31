#!/usr/bin/env python3
"""Generate dedicated 32x32 pixel-art frames for the two expansion heroes.

铁山客 hammerer : bald, red headband, huge black beard, iron pauldrons,
                  oversized war hammer resting on the right shoulder.
夜枭   night_owl: slim, owl-eared indigo hood, glowing cyan eyes, feather
                  mantle, twin curved daggers, tattered speed cloak.

Output: tools/art/preview_new_roster.png (contact sheet, not shipped)
        assets/art/characters/<hero>/frames/{idle_0,idle_1,walk_0..3}.png
"""
import math
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
W = H = 32

HAMMER_PAL = {
    "k": (26, 20, 23), "h": (43, 35, 32), "H": (78, 61, 52),
    "r": (169, 51, 44), "R": (226, 92, 68), "c": (124, 38, 34),
    "s": (207, 148, 99), "S": (164, 106, 66), "l": (235, 186, 137),
    "m": (139, 150, 166), "M": (205, 215, 228), "n": (90, 102, 117), "N": (57, 66, 79),
    "g": (196, 138, 62), "G": (242, 200, 115), "o": (133, 84, 36),
    "b": (56, 41, 31), "B": (106, 80, 64),
    "t": (42, 32, 36), "T": (63, 49, 56),
    "w": (122, 87, 51), "W": (165, 123, 72), "e": (242, 226, 196),
}

OWL_PAL = {
    "k": (16, 14, 28), "u": (19, 19, 38), "v": (33, 34, 66), "V": (52, 55, 102),
    "U": (82, 92, 150), "y": (120, 134, 196),
    "d": (32, 84, 108), "c": (98, 204, 232), "C": (190, 246, 255), "e": (232, 252, 255),
    "f": (214, 222, 240), "F": (160, 174, 204), "g": (244, 248, 255),
    "h": (188, 186, 216), "H": (240, 238, 255), "G": (140, 138, 174),
    "w": (232, 242, 255), "s": (158, 180, 210), "n": (92, 116, 150),
    "b": (44, 40, 70), "B": (70, 66, 112),
    "p": (120, 84, 190), "P": (166, 128, 230),
}


def grid():
    return [["." for _ in range(W)] for _ in range(H)]


def put(g, y, x, text):
    for i, ch in enumerate(text):
        xx = x + i
        if 0 <= xx < W and 0 <= y < H and ch != ".":
            g[y][xx] = ch


def put_m(g, y, x, text):
    """Stamp then mirror around the body axis x=15.5 (text starts at x)."""
    put(g, y, x, text)
    put(g, y, W - x - len(text), text[::-1])


def stamp(g, x0, y0, rows):
    for dy, row in enumerate(rows):
        put(g, y0 + dy, x0, row)


def to_image(g, pal):
    img = Image.new("RGBA", (W, H))
    px = img.load()
    for y in range(H):
        for x in range(W):
            ch = g[y][x]
            if ch != ".":
                r, gg, b = pal[ch]
                px[x, y] = (r, gg, b, 255)
    return img


def outlined(g):
    """Add dark 'k' outline pixels around solid clusters (4-neighbourhood)."""
    add = []
    for y in range(H):
        for x in range(W):
            if g[y][x] == ".":
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    xx, yy = x + dx, y + dy
                    if 0 <= xx < W and 0 <= yy < H and g[yy][xx] not in (".", "k"):
                        add.append((y, x))
                        break
    for y, x in add:
        g[y][x] = "k"


def oval(g, cx, cy, rx, ry, ch, inside_only=False):
    for y in range(H):
        for x in range(W):
            if ((x + 0.5 - cx) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2 <= 1.0:
                if inside_only and g[y][x] == ".":
                    continue
                g[y][x] = ch


# ==========================================================================
# 铁山客 hammerer
# ==========================================================================
def hammer_upper(g, o=0):
    # --- torso: dark iron cuirass with bronze cross straps -----------------
    for y in range(15 + o, 22 + o):
        put(g, y, 7, "k" + ("m" if y == 15 + o else "n") * 12 + "k")
    for x in range(8, 20):
        g[15 + o][x] = "M" if x in (9, 10, 11, 18, 19) else "m"
        g[21 + o][x] = "n"
    for y in range(15 + o, 22 + o):
        g[y][13] = "g"
        g[y][14] = "G" if y % 2 == (15 + o) % 2 else "g"
    for x in range(7, 21):
        g[18 + o][x] = "G" if x in (13, 14) else "g"
        g[19 + o][x] = "e" if x in (13, 14) else "o"
    for rx, ry in ((9, 16), (11, 16), (18, 16), (16, 16)):
        g[ry + o][rx] = "G"
    # red waist sash with bronze buckle
    for x in range(7, 21):
        g[21 + o][x] = "c" if x < 12 else "r" if x < 14 else "R" if x < 16 else "r" if x < 18 else "c"
    g[21 + o][13] = "G"
    g[21 + o][14] = "G"
    g[22 + o][13] = "o"
    g[22 + o][14] = "o"

    # --- huge pauldrons (mirrored) -----------------------------------------
    put_m(g, 12 + o, 4, "kmMmk")
    put_m(g, 13 + o, 3, "kMMmmNk")
    put_m(g, 14 + o, 2, "kMMmmmmNnk")
    put_m(g, 15 + o, 2, "kMmmmmmNnk")
    put_m(g, 16 + o, 3, "kMmmNnnk")
    put_m(g, 16 + o, 4, "ggGgo")

    # --- bare muscular arms (mirrored) -------------------------------------
    for y in range(16 + o, 20 + o):
        put_m(g, y, 1, "kSsssk")
    put_m(g, 17 + o, 2, "l")
    put_m(g, 18 + o, 2, "l")
    put_m(g, 19 + o, 2, "s")
    put_m(g, 20 + o, 1, "ogGgo")

    # --- neck --------------------------------------------------------------
    put(g, 14 + o, 11, "kSSssSSk")

    # --- bald head with red headband + huge black beard -------------------
    put(g, 4 + o, 11, "hhhhhh")
    put(g, 5 + o, 9, "khhhhhhhhk")
    # knot tails streaming left
    put(g, 6 + o, 3, "rrr")
    put(g, 7 + o, 1, "Rrrr")
    put(g, 8 + o, 0, "Rrr")
    put(g, 9 + o, 2, "rr")
    put(g, 6 + o, 9, "k")
    put(g, 6 + o, 10, "RRrrrrRr")
    put(g, 6 + o, 18, "k")
    put(g, 7 + o, 9, "k")
    put(g, 7 + o, 10, "SssssssS")
    put(g, 7 + o, 18, "k")
    put(g, 8 + o, 9, "kkkSssSkkk")
    put(g, 9 + o, 9, "kSskssksSk")
    put(g, 10 + o, 9, "kSssssssSk")
    put(g, 11 + o, 9, "kSllsslSk")
    put(g, 12 + o, 9, "khhsSSshhk")
    put(g, 13 + o, 9, "khHhhhhHhk")
    put(g, 14 + o, 8, "khHhhhhhhHhk")
    put(g, 15 + o, 9, "khHhhhhHhk")
    put(g, 16 + o, 10, "khhHHhhk")




def hammer_weapon(g, o=0):
    x0, y0 = 25, 9 + o
    x1, y1 = 11, 23 + o
    steps = max(abs(x1 - x0), abs(y1 - y0))
    for i in range(steps + 1):
        t = i / steps
        x = round(x0 + (x1 - x0) * t)
        y = round(y0 + (y1 - y0) * t)
        if 0 <= y < H:
            if x + 1 < W:
                g[y][x + 1] = "o"
            g[y][max(0, x)] = "w"
            if x - 1 >= 0:
                g[y][x - 1] = "W"
    for i in range(steps + 1):
        t = i / steps
        x = round(x0 + (x1 - x0) * t)
        y = round(y0 + (y1 - y0) * t)
        if y in (13 + o, 14 + o, 15 + o, 19 + o, 20 + o, 21 + o):
            for dx in (-1, 0, 1):
                if 0 <= x + dx < W:
                    g[y][x + dx] = "b" if (i + dx) % 2 == 0 else "B"
    head = [
        "..kMMMMMMMk..",
        ".kMMMMMMMMMk.",
        "kMMgGGMMMGGMk",
        "kMMgGoMMMGoMk",
        "kMMgGoMMMGoMk",
        "kMmMMMMMMMmMk",
        "knnnnnnnnnnnk",
        "knNNnnnnnNNnk",
    ]
    stamp(g, 19, 1 + o, head)
    g[2 + o][25] = "e"
    g[3 + o][21] = "G"
    g[3 + o][29] = "G"

    # hands gripping the shaft
    for hx, hy in ((19, 14), (13, 20)):
        yy = hy + o
        put(g, yy - 1, hx - 1, "kSsk")
        put(g, yy, hx - 1, "Ssss" if hy == 14 else "lSss")
        put(g, yy + 1, hx - 1, "kSSk")


HAMMER_LEG = [
    "kttTTttk",
    "ktTTTTtk",
    "ktTTTTtk",
    "kMmmnnnk",
    "kbnnnNnk",
    "kBbBBbbk",
    "kBBbbbBk",
    "kbbBbbbk",
    "kkkkkkkk",
]


def hammer_legs(g, pose):
    # pose: 0 idle, 1 stride, 2 pass, 3 stride other side, 4 idle
    table = {
        0: ((6, 21), (18, 21)),
        1: ((4, 19), (19, 21)),
        2: ((8, 21), (16, 21)),
        3: ((6, 21), (20, 19)),
        4: ((6, 21), (18, 21)),
    }
    (lx, ly), (rx, ry) = table[pose]
    stamp(g, lx, ly, HAMMER_LEG)
    stamp(g, rx, ry, [r[::-1] for r in HAMMER_LEG])


def hammer_frame(pose, bob):
    g = grid()
    hammer_legs(g, pose)
    # waist fill so bobbing never opens a gap above the legs
    for y in range(21, 24):
        for x in range(8, 24):
            if g[y][x] == ".":
                g[y][x] = "t"
    # torso/arms should sit above the legs: re-stamp legs' top under torso
    hammer_upper(g, bob)
    outlined(g)
    hammer_weapon(g, bob)
    return to_image(g, HAMMER_PAL)


def build_hammerer():
    frames = {
        "idle_0": hammer_frame(0, 0),
        "idle_1": hammer_frame(4, 1),
        "walk_0": hammer_frame(1, 0),
        "walk_1": hammer_frame(2, -1),
        "walk_2": hammer_frame(3, 0),
        "walk_3": hammer_frame(2, 1),
    }
    write_frames("hammerer", frames)
    return frames


# ==========================================================================
# 夜枭 night_owl
# ==========================================================================
def owl_legs(g, pose):
    # slim wrapped legs, 5 wide each; pose 0/4 = standing, 1..3 = stride
    leg = [
        "kvvvk",
        "kVVvk",
        "kvvbk",
        "kbBbk",
        "kbBbk",
        "kbbbk",
        "kBBBk",
        "kkkkk",
    ]
    table = {
        0: ((11, 22), (16, 22)),
        1: ((9, 21), (17, 22)),
        2: ((13, 21), (16, 22)),
        3: ((17, 22), (9, 21)),
        4: ((16, 22), (13, 21)),
    }
    (lx, ly), (rx, ry) = table[pose]
    stamp(g, lx, ly, leg)
    if rx != lx:
        stamp(g, rx, ry, leg)


def owl_cloak(g, phase, bob=0):
    """Tattered violet speed cloak streaming left behind the body."""
    rows = {
        0: [(15, 9, "kVv"), (16, 7, "kVvv"), (17, 5, "kVvvv"), (18, 4, "kVvvvv"),
            (19, 3, "kUVvvv"), (20, 3, "kVvvvv"), (21, 4, "kVvvv"), (22, 4, "kPpp"),
            (23, 5, "kpp"), (24, 7, "kv"), (25, 8, "k")],
        1: [(15, 9, "kVv"), (16, 6, "kVvv"), (17, 4, "kVvvv"), (18, 3, "kVvvvv"),
            (19, 2, "kUVvvv"), (20, 1, "kVvvvv"), (21, 1, "kVvvv"), (22, 2, "kPpp"),
            (23, 3, "kpp"), (24, 5, "kv"), (25, 7, "k")],
        2: [(15, 9, "kVv"), (16, 7, "kVvv"), (17, 5, "kVvvv"), (18, 4, "kVvvvv"),
            (19, 4, "kUVvvv"), (20, 4, "kVvvvv"), (21, 5, "kVvvv"), (22, 5, "kPpp"),
            (23, 6, "kpp"), (24, 8, "kv"), (25, 9, "k")],
        3: [(15, 9, "kVv"), (16, 6, "kVvv"), (17, 4, "kVvvv"), (18, 3, "kVvvvv"),
            (19, 2, "kUVvvv"), (20, 2, "kVvvvv"), (21, 2, "kVvvv"), (22, 3, "kPpp"),
            (23, 4, "kpp"), (24, 6, "kv"), (25, 8, "k")],
    }
    for y, x, text in rows[phase]:
        put(g, y + bob, x, text)


def owl_upper(g, o=0):
    # --- slim torso ---------------------------------------------------------
    for y in range(14 + o, 22 + o):
        put(g, y, 12, "k")
        for x in range(13, 19):
            g[y][x] = "v" if y < 16 + o else "V" if x in (14, 15) else "v"
        put(g, y, 19, "k")
    # cyan sash / belt
    for x in range(12, 20):
        g[19 + o][x] = "d"
        g[20 + o][x] = "c" if x in (13, 14, 16, 17, 18) else "d"
    g[19 + o][15] = "g"
    g[19 + o][16] = "g"
    g[20 + o][15] = "F"
    g[20 + o][16] = "e"
    # belt tails hanging left
    put(g, 21 + o, 10, "kdc")
    put(g, 22 + o, 8, "kdc")
    put(g, 23 + o, 6, "kdc")
    put(g, 24 + o, 5, "kc")

    # --- owl-eared hood (procedural silhouette) ----------------------------
    # tufts first so the dome outline overlaps their roots
    put_m(g, 0 + o, 10, "kUU")
    put_m(g, 1 + o, 11, "VV")
    put_m(g, 2 + o, 10, "kVV")
    put_m(g, 3 + o, 10, "kVVk")
    # dome: dark rim, indigo mid, lit upper-left
    oval(g, 15.5, 7.2 + o, 7.0, 5.6, "k")
    oval(g, 15.5, 7.2 + o, 6.0, 4.6, "V")
    for y in range(H):
        for x in range(W):
            if g[y][x] == "V":
                dx, dy = x - 15.5, y - (7.2 + o)
                if dy < -1.0 and dx < 1.5:
                    g[y][x] = "U" if dy < -2.6 or dx < -3.0 else "y" if dx < -1.5 else "U"
                elif dy > 2.2:
                    g[y][x] = "v"
    # hood inner shadow + face opening
    oval(g, 15.5, 9.4 + o, 4.0, 3.5, "k")
    oval(g, 15.5, 9.4 + o, 3.1, 2.7, "u")
    # pale face (lower half of the opening)
    oval(g, 15.5, 10.3 + o, 2.3, 1.9, "f")
    for x in (14, 17):
        g[12 + o][x] = "F"
    if o == 0:
        g[12][15] = "F"
        g[12][16] = "F"
    # silver bangs hanging over the forehead
    put(g, 7 + o, 12, "hHh")
    put(g, 8 + o, 12, "HhHHh")
    put(g, 8 + o, 17, "Hh")
    put(g, 9 + o, 12, "h")
    put(g, 9 + o, 18, "h")
    put(g, 10 + o, 12, "G")
    put(g, 10 + o, 19, "G")
    # glowing owl eyes (two bright cyan blocks flanking the nose bridge)
    put(g, 10 + o, 13, "Ce")
    put(g, 10 + o, 17, "eC")
    g[9 + o][14] = "U"
    g[9 + o][17] = "U"

    # --- feather mantle -----------------------------------------------------
    # solid shoulder cape rows: (y, x0, x1)
    for yy, xa, xb in ((12, 9, 22), (13, 7, 24), (14, 6, 25), (15, 7, 24)):
        for x in range(xa, xb + 1):
            edge = x in (xa, xb)
            g[yy + o][x] = "k" if edge else "V"
    for x in range(10, 22):
        g[12 + o][x] = "U" if 11 <= x <= 20 else "V"
    for x in range(8, 24):
        if g[13 + o][x] == "V":
            g[13 + o][x] = "U" if x < 15 else "V"
    for x in range(7, 25):
        if g[15 + o][x] == "V":
            g[15 + o][x] = "v"
    # feather scallops along the bottom edge
    for fx in (7, 11, 15, 19, 23):
        tip = "c" if fx in (7, 23) else "y"
        put(g, 16 + o, fx, "k" + tip + "k")
        if fx not in (7, 23):
            put(g, 15 + o, fx, "U")
    # extra long wing feathers at the shoulders
    put_m(g, 16 + o, 4, "kUUVk")
    put_m(g, 17 + o, 3, "kUVVvk")
    put_m(g, 18 + o, 2, "kUVvvk")
    put_m(g, 19 + o, 2, "kUvvk")

    # --- arms + twin daggers (mirrored) ------------------------------------
    put_m(g, 15 + o, 4, "kfUk")
    put_m(g, 16 + o, 3, "kfvk")
    put_m(g, 17 + o, 3, "kfsk")
    # dagger hilts / guards
    put_m(g, 17 + o, 2, "kgg")
    # blades sweep down and outwards
    blade = [(18, 2, "kws"), (19, 1, "wsc"), (20, 0, "wsk"), (21, 0, "wsk"),
             (22, 0, "swk"), (23, 1, "swk"), (24, 2, "ksk")]
    for yy, xx, tx in blade:
        put_m(g, yy + o, xx, tx)
    # bright edge glint near the tip
    g[19 + o][2] = "e"
    g[18 + o][3] = "C"
    g[22 + o][30] = "w"


def owl_frame(pose, bob, cloak_phase, body_bob=0):
    g = grid()
    owl_legs(g, pose)
    owl_cloak(g, cloak_phase, bob)
    # hip fill under the tunic
    for y in range(21, 23):
        for x in range(12, 20):
            if g[y][x] == ".":
                g[y][x] = "v"
    owl_upper(g, bob)
    outlined(g)
    return to_image(g, OWL_PAL)


def build_owl():
    frames = {
        "idle_0": owl_frame(0, 0, 0),
        "idle_1": owl_frame(4, 1, 1),
        "walk_0": owl_frame(1, 0, 1),
        "walk_1": owl_frame(2, 1, 2),
        "walk_2": owl_frame(3, 0, 3),
        "walk_3": owl_frame(4, 1, 0),
    }
    write_frames("night_owl", frames)
    return frames


# ==========================================================================
# export
# ==========================================================================
def write_frames(hero_dir, frames):
    out = ROOT / "assets" / "art" / "characters" / hero_dir / "frames"
    out.mkdir(parents=True, exist_ok=True)
    for name, img in frames.items():
        img.save(out / f"{name}.png")


def contact_sheet(hammer, owl, path):
    names = ["idle_0", "idle_1", "walk_0", "walk_1", "walk_2", "walk_3"]
    zoom = 6
    cell = 32 * zoom + 16
    sheet = Image.new("RGBA", (cell * 6, cell * 2 + 24), (24, 30, 44, 255))
    for r, frames in enumerate((hammer, owl)):
        for c, nm in enumerate(names):
            big = frames[nm].resize((32 * zoom, 32 * zoom), Image.NEAREST)
            sheet.alpha_composite(big, (c * cell + 8, r * cell + 8))
    sheet.save(path)


def main():
    hammer = build_hammerer()
    owl = build_owl()
    contact_sheet(hammer, owl, ROOT / "tools" / "art" / "preview_new_roster.png")
    print("generated hammerer + night_owl frames")


if __name__ == "__main__":
    main()
