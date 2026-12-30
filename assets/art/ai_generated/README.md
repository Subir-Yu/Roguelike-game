# AI 美术覆盖目录（预留）

把 AI 生成的 PNG 按覆盖键放在这里，即可在 **不改代码** 的情况下替换同名代码美术。
某个帧没有 AI 版时会自动回退到 `assets/art/` 下的原图。

- 完整键名、帧名、尺寸与提示词模板：`docs/ART_PIPELINE_AI_HANDOFF.md`
- 示例：`ai_generated/characters/swordsman/idle_0.png`、`ai_generated/ui/menu_backdrop.png`
- 放好图片后：`godot --headless --path . --import`
- 校验：`python tools/art/verify_art.py`（需要 Pillow）

需要透明的版本请使用 RGBA PNG，并按文档保持原画布尺寸。当前没有已接入的 AI 图。
