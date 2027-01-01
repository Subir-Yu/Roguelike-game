#!/usr/bin/env python3
"""Validate AI-generated art overrides in assets/art/ai_generated/.

Checks file names, frame dimensions, RGBA mode and transparency against the
current code-generated fallback art. Character portraits (bosses and the four
playable heroes) and exclusive weapon illustrations are square RGBA images
(>=256x256) and may keep an opaque illustration background. Map overrides
(environment/floor_foundry.png and the prop sprites next to it) follow their
own contract: seamless opaque 256x256 tile for the foundry floor, transparent
RGBA cutouts for props. The bamboo road is drawn procedurally by RoadLayer
and intentionally has no bitmap override. Never modifies any file.

Usage:
    python tools/art/verify_art.py
Exit code is 0 when every override is valid (or none exist), 1 otherwise.
"""

from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "assets" / "art"
OVERRIDES = ART / "ai_generated"

# 环境覆盖：两段式键 environment/<name>（没有旧图回退，未接入时全部是程序化绘制）。
# 机坊地面是循环平铺的 256x256 不透明底图；其余是带透明通道的贴图剪影。
ENV_TILE_SIZE = 256
ENV_PROPS: dict[str, tuple[int, int, int, int]] = {
    # name: (min_w, min_h, max_w, max_h)
    "rock_0": (16, 16, 128, 128),
    "rock_1": (16, 16, 128, 128),
    "crate_bamboo": (16, 16, 128, 128),
    "crate_foundry": (16, 16, 128, 128),
    "barrel_bamboo": (12, 16, 96, 128),
    "barrel_foundry": (12, 16, 96, 128),
    "machine_foundry": (24, 24, 192, 192),
    "stele_bamboo": (24, 24, 160, 192),
    "stele_foundry": (24, 24, 160, 192),
    "hut_0": (48, 48, 256, 256),
    "hut_1": (48, 48, 256, 256),
    "hut_2": (48, 48, 256, 256),
    "bridge": (512, 64, 4096, 1024),
}
ENV_TILES = {"floor_foundry"}


def resolve_fallback(key: Path) -> Path | None:
    """Map an ai_generated relative key (without suffix) to its base image."""
    parts = key.parts
    if len(parts) == 2 and parts[0] == "vfx":
        return ART / "vfx" / key.name if (ART / "vfx" / key.name).exists() else None
    if len(parts) == 2 and parts[0] == "weapons":
        # 专属兵器图谱：原 64x64 像素图标仅作无 AI 图时的回退，不要求同尺寸。
        icon = ART / "ui" / "weapon_icons" / f"{parts[1]}.png"
        return icon if icon.exists() else None
    if parts == ("ui", "menu_backdrop"):
        return ART / "ui" / "menu_backdrop@4x.png"
    if len(parts) == 3 and parts[0] == "characters" and parts[2] == "portrait":
        # 六位 Boss 有专门的回退半身像；四名可操作侠客（含夜枭的 night_owl）回退到
        # 各自的 idle_0 像素帧；只有敌人帧的 characters/assassin 不会被误认为侠客立绘。
        folder = ART / "characters" / parts[1]
        legacy = folder / "portrait.png"
        if legacy.exists():
            return legacy
        idle = folder / "frames" / "idle_0.png"
        return idle if idle.exists() else None
    if len(parts) == 3 and parts[0] == "characters":
        return ART / "characters" / parts[1] / "frames" / f"{parts[2]}.png"
    if len(parts) == 3 and parts[0] == "environment":
        return ART / "environment" / parts[1] / "frames" / f"{parts[2]}.png"
    if len(parts) == 3 and parts[0] == "projectiles":
        return ART / "projectiles" / parts[1] / "frames" / f"{parts[2]}.png"
    if len(parts) == 3 and parts[:2] == ("pickups", "gourd"):
        return ART / "pickups" / "gourd" / "frames" / f"{parts[2]}.png"
    if len(parts) == 4 and parts[:2] == ("pickups", "qi_orb"):
        return ART / "pickups" / "qi_orb" / parts[2] / f"{parts[3]}.png"
    return None


def validate(path: Path) -> tuple[list[str], list[str]]:
    errors: list[str] = []
    notes: list[str] = []
    rel = path.relative_to(OVERRIDES)
    key = rel.with_suffix("")
    if len(key.parts) == 2 and key.parts[0] == "environment":
        return _validate_environment(path, rel, key.parts[1])
    fallback = resolve_fallback(key)
    if fallback is None or not fallback.exists():
        return [f"未知的覆盖键，未在 ArtRegistry 契约中定义：{rel.as_posix()}"], notes

    try:
        with Image.open(path) as im:
            im.load()
            if im.format != "PNG":
                errors.append(f"{rel}: 必须是 PNG（当前 {im.format}）")
            ref = Image.open(fallback).size
            if key.parts == ("ui", "menu_backdrop"):
                w, h = im.size
                if w < 1280 or h < 720 or abs(w / h - 16 / 9) > 0.015:
                    errors.append(f"{rel}: 菜单背景建议 16:9 且不小于 1280x720（当前 {w}x{h}）")
                else:
                    notes.append(f"{rel}: {w}x{h}（16:9）")
            elif len(key.parts) == 3 and key.parts[0] == "characters" and key.parts[2] == "portrait":
                w, h = im.size
                if w != h or w < 256:
                    errors.append(f"{rel}: 角色立绘需为边长不小于 256 的正方形（当前 {w}x{h}）")
                elif im.mode != "RGBA":
                    errors.append(f"{rel}: 角色立绘需为 RGBA（当前 {im.mode}）")
                else:
                    notes.append(f"{rel}: {w}x{h}（AI 立绘，允许不透明背景）")
            elif len(key.parts) == 2 and key.parts[0] == "weapons":
                w, h = im.size
                if w != h or w < 256:
                    errors.append(f"{rel}: 专属兵器图谱需为边长不小于 256 的正方形（当前 {w}x{h}）")
                elif im.mode != "RGBA":
                    errors.append(f"{rel}: 专属兵器图谱需为 RGBA（当前 {im.mode}）")
                else:
                    notes.append(f"{rel}: {w}x{h}（专属兵器图谱，允许不透明背景）")
            else:
                if im.size != ref:
                    errors.append(f"{rel}: 尺寸应为 {ref[0]}x{ref[1]}，当前 {im.size[0]}x{im.size[1]}")
                if im.mode != "RGBA":
                    errors.append(f"{rel}: 必须是 RGBA 透明 PNG（当前 {im.mode}）")
                elif im.getchannel("A").getextrema()[0] > 0:
                    errors.append(f"{rel}: 没有任何透明像素，疑似把背景 / 棋盘格一起导出了")
                elif key.parts[:2] not in {("vfx", "glow")} and not _touches_edge(im):
                    notes.append(f"{rel}: 提示 — 前景离画布边缘至少 1px；请确认不是被裁切")
    except Exception as exc:  # noqa: BLE001 - report any decode failure to the artist
        errors.append(f"{rel}: 无法读取 PNG（{exc}）")
    return errors, notes


def _validate_environment(path: Path, rel: Path, name: str) -> tuple[list[str], list[str]]:
    errors: list[str] = []
    notes: list[str] = []
    if name not in ENV_PROPS and name not in ENV_TILES:
        known = ", ".join(sorted(ENV_TILES | set(ENV_PROPS)))
        return [f"未知的环境覆盖键：{rel.as_posix()}（可用：{known}）"], notes
    try:
        with Image.open(path) as im:
            im.load()
            if im.format != "PNG":
                errors.append(f"{rel}: 必须是 PNG（当前 {im.format}）")
            w, h = im.size
            if name in ENV_TILES:
                if im.mode not in ("RGB", "RGBA"):
                    errors.append(f"{rel}: 环境底图需为 RGB/RGBA（当前 {im.mode}）")
                elif im.mode == "RGBA" and im.getchannel("A").getextrema()[0] < 255:
                    errors.append(f"{rel}: 循环平铺底图必须完全不透明")
                if (w, h) != (ENV_TILE_SIZE, ENV_TILE_SIZE):
                    errors.append(f"{rel}: 环境底图需为 {ENV_TILE_SIZE}x{ENV_TILE_SIZE}（当前 {w}x{h}）")
                else:
                    notes.append(f"{rel}: {w}x{h}（无缝平铺底图）")
            else:
                min_w, min_h, max_w, max_h = ENV_PROPS[name]
                if im.mode != "RGBA":
                    errors.append(f"{rel}: 环境摆件/可破坏物需为 RGBA 透明贴图（当前 {im.mode}）")
                else:
                    alpha = im.getchannel("A").getextrema()
                    if alpha[0] > 0:
                        errors.append(f"{rel}: 没有任何透明像素，疑似把背景一起导出了")
                    elif alpha[1] < 255:
                        errors.append(f"{rel}: 没有完全不透明的前景像素")
                if not (min_w <= w <= max_w and min_h <= h <= max_h):
                    errors.append(
                        f"{rel}: 尺寸应在 {min_w}..{max_w} x {min_h}..{max_h} 之间（当前 {w}x{h}）"
                    )
                else:
                    notes.append(f"{rel}: {w}x{h}（透明抠图摆件）")
    except Exception as exc:  # noqa: BLE001 - report any decode failure to the artist
        errors.append(f"{rel}: 无法读取 PNG（{exc}）")
    return errors, notes


def _touches_edge(im: Image.Image) -> bool:
    width, height = im.size
    alpha = im.getchannel("A")
    opaque = lambda x, y: alpha.getpixel((x, y)) > 0
    return (
        any(opaque(x, 0) for x in range(width))
        or any(opaque(x, height - 1) for x in range(width))
        or any(opaque(0, y) for y in range(height))
        or any(opaque(width - 1, y) for y in range(height))
    )


def main() -> int:
    if not OVERRIDES.exists():
        print(f"尚未创建覆盖目录：{OVERRIDES}")
        return 0
    # Godot 导入会生成 *.png.import，只校验真正的 PNG 覆盖图。
    files = sorted(p for p in OVERRIDES.rglob("*") if p.is_file() and p.suffix.lower() == ".png")
    if not files:
        print("ai_generated/ 下还没有覆盖图，游戏会继续使用全部原素材。")
        return 0
    errors: list[str] = []
    notes: list[str] = []
    for path in files:
        e, n = validate(path)
        errors.extend(e)
        notes.extend(n)
    print(f"检查了 {len(files)} 个覆盖文件。")
    for note in notes:
        print("  ·", note)
    for err in errors:
        print("  ✗", err)
    if errors:
        print(f"发现 {len(errors)} 个问题；修复后重新运行本脚本。")
        return 1
    print("全部通过。记得执行 `godot --headless --path . --import` 再进游戏查看。")
    return 0


if __name__ == "__main__":
    sys.exit(main())
