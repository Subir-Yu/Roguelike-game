# AI 美术覆盖目录

把 AI 生成的 PNG 按覆盖键放在这里，即可在 **不改代码** 的情况下替换同名代码美术。
某个帧没有 AI 版时会自动回退到 `assets/art/` 下的原图。

- 完整键名、帧名、尺寸与提示词模板：`docs/ART_PIPELINE_AI_HANDOFF.md`
- 示例：`ai_generated/characters/swordsman/idle_0.png`、`ai_generated/ui/menu_backdrop.png`
- 放好图片后：`godot --headless --path . --import`
- 校验：`python tools/art/verify_art.py`（需要 Pillow）

需要透明的版本请使用 RGBA PNG，并按文档保持原画布尺寸。

当前已接入 29 张 AI 覆盖图（均由 `minimax-image-h3` 生成、无水印，2048×2048 原图经 LANCZOS 缩至目标尺寸）：

- **Boss 半身立绘 6 张**：`characters/boss_guardian|boss_elder|boss_lord|boss_furnace|boss_core|boss_overseer/portrait.png`（512×512 RGBA，允许不透明背景，游戏内显示在 88×88 的 Boss 出场提示卡框内；`assets/art/characters/<kind>/portrait.png` 原图保留回退）。
- **侠客半身立绘 4 张**：`characters/swordsman|blade_dancer|hammerer|night_owl/portrait.png`（512×512 RGBA；夜枭的 `art_key` 是 `characters/night_owl`，不与敌方刺客共用；显示在侠客录 96×96 头像框内，原 `frames/idle_0.png` 保留回退）。
- **专属兵器图谱 4 张**：`weapons/moon_slash|peach_boomerang|war_hammer|twin_fangs.png`（512×512 RGBA；覆盖键 `weapons/<weapon_id>`，显示在侠客录卡片底部的 `WeaponShowcase` 48×48 缩略图；原 `assets/art/ui/weapon_icons/<id>.png` 64px 图标保留为回退和局内 HUD 图标）。
- **主菜单背景 1 张**：`ui/menu_backdrop.png`（1920×1080 RGB，16:9；覆盖 `ui/menu_backdrop`，原 `assets/art/ui/menu_backdrop@4x.png` 1280×720 像素图保留回退）。
- **地图环境 14 张**：`environment/` 下 3 张竹屋 `hut_0～2.png`、木桥 `bridge.png`、1 张 256×256 不透明机坊钢板地面 `floor_foundry.png`，以及 9 张透明抠图可破坏物/摆件 `rock_0/1`、`crate_bamboo/foundry`、`barrel_bamboo/foundry`、`machine_foundry`、`stele_bamboo/foundry`；由 `tools/art/process_map_ai_art.py` 从 `docs/art_sources/environment/*_raw.jpg` 处理生成。竹影血夜的弯曲土路不采用 AI 位图，由 `scripts/game/road_layer.gd` 的 `RoadLayer` 着色器按 `GameData.road_y(x)` 程序绘制；在主桥跨度内（`|x-cx|<=150`）路心对齐桥心 `y=92.9`，两侧 360px 平滑接回原弯道（`ROAD_BRIDGE_FADE`、着色器 `u_bridge`）。

其余角色动画帧、升级卡插画、局内兵器图标与特效继续使用 `assets/art/` 下的代码像素原图（另有相关的 32×32 行走帧 / 64px 图标回退）。`tools/art/verify_art.py` 会校验以上全部覆盖键与尺寸，规则见 `docs/ART_PIPELINE_AI_HANDOFF.md`。
