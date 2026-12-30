# Attribution & Licenses

本项目（《孤刃长夜》/ “孤刃长夜” 原型）在下列第三方成果之上构建；此文件不改变各原作品的许可条款。

## 1. 项目基座与模板

### Maaack / Godot Game Template

- 作者：Marek Belski and contributors
- 来源：<https://github.com/Maaack/Godot-Game-Template>
- 许可：MIT License，原始许可全文见仓库根目录 [LICENSE.txt](LICENSE.txt)
- 使用范围：项目目录结构、Godot 项目设置起点、菜单 / 选项等分层与部分场景引用、`addons/maaack*` 四个插件的未修改源码（当前未启用）。主菜单、对局、存档、UI 主题与全部玩法脚本由本项目重写。
- 说明：上游模板 README 提到其原仓库对提交内容有“no AI/LLM-generated output”的 jam 政策（见上游仓库）。本项目是对该 MIT 模板的独立二次开发，不属于上游仓库；若向上游贡献改动，请遵守上游政策。保留的模板源码与原始许可未做删改。

### Godot Engine

- 作者：Juan Linietsky、Ariel Manzur 及 Godot contributors
- 来源：<https://godotengine.org>，<https://github.com/godotengine/godot>
- 许可：MIT License
- 使用范围：运行与编辑本项目（实测版本 4.8.stable）。仓库内不包含 Godot 引擎二进制。

## 2. 字体

以下字体放在 `assets/fonts/`，各自许可证全文随字体一并保留。字体本身未被修改，仅通过 Godot 动态字体渲染。

| 字体 | 文件 | 版权 / 作者 | 许可 | 许可文件 |
| :--- | :--- | :--- | :--- | :--- |
| Ma Shan Zheng（马善政） | `MaShanZheng-Regular.ttf` | Copyright 2018 The Ma Shan Zheng Project Authors（<https://github.com/googlefonts/mashanzheng>） | SIL Open Font License 1.1 | `MaShanZheng-OFL.txt` |
| ZCOOL XiaoWei（站酷小薇） | `ZCOOLXiaoWei-Regular.ttf` | Copyright 2018 The ZCOOL XiaoWei Project Authors（<https://github.com/googlefonts/zcool-xiaowei/>） | SIL Open Font License 1.1 | `ZCOOLXiaoWei-OFL.txt` |
| 缝合像素字体 Fusion Pixel Font（简体中文 10px + Latin） | `fusion-pixel-10px-zh_hans.ttf`、`fusion-pixel-10px-latin.ttf` | Copyright (c) 2022 TakWolf（<https://github.com/TakWolf/fusion-pixel-font>） | SIL Open Font License 1.1；仓库另附 MIT 与 OFL | `FUSION_PIXEL_OFL.txt`、`FUSION_PIXEL_REPO_LICENSE_MIT.txt`、`FUSION_PIXEL_REPO_LICENSE_OFL.txt` |

## 3. 美术与辅助工具

### 当前美术

`assets/art/` 下的角色、敌人、Boss、兵器弹道、拾取物、技能图标、场景摆件、VFX、菜单背景与图标，由本仓库的 `tools/art/generate_specs.py`、`generate_backdrop.py`、`generate_vfx.py` 使用 Python + Pillow 生成，源规格在 `tools/art/specs/`，可用 `tools/art/verify_art.py` 重新校验。**没有**使用或复制第三方游戏（包括《吸血鬼幸存者》《土豆兄弟》）的美术、音频、名称或代码。

### agent-sprite-forge

- 来源：公开的 agent-sprite-forge 技能 / 工作流（制作时通过 `npx skills add` 安装后研读其文档与校验脚本；其原始仓库地址请以技能包内信息为准）
- 使用方式：以其精灵规格（尺寸、帧网格、方向 / 锚点、调色板、逐帧检查、无抗锯齿）与可重复校验的思路组织本项目的规格与生成脚本；具体绘图逻辑为本项目自写 Pillow 脚本。若后续引入其代码或示例资产，请按其仓库 LICENSE 补充署名。

### Pillow

- 作者：Secret Labs AB / Jeffrey A. Clark 及 contributors
- 来源：<https://python-pillow.org>，<https://github.com/python-pillow/Pillow>
- 许可：HPND License
- 使用范围：仅在 `tools/art/` 的离线生成 / 校验脚本中使用；不随游戏运行时分发。

### Python

- 来源：<https://www.python.org>，PSF License；仅用于离线美术工具与文档校验。

## 4. 模板中曾引用、现已不再使用的资源

模板原始的示例 Logo、演示媒体、模板主题与图标引用已从项目的启用路径中移除；`addons/` 中保留的第三方插件源码可能包含各自的 LICENSE / 作者声明，以其目录内文件为准。`assets/audio/` 当前为空，不包含任何音乐或音效。

## 5. 本项目原创部分与许可

除非另有说明，本仓库内的 GDScript 脚本、像素画生成脚本及其输出、设计文档与测试脚本为本项目原创，建议以 MIT License 发布（与根目录 `LICENSE.txt` 的 MIT 条款一致；若正式对外发布，请在其中补充本项目版权人与年份）。二次分发时请保留本文件、`LICENSE.txt`、`assets/fonts/` 下各许可证以及 `addons/` 目录内插件自带许可声明。
