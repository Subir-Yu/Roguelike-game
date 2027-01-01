# 美术资源与 AI 生图接入说明

本文档写给“后续接入生图模型 / 人工美术”的使用者与 Agent。目标：**不改游戏逻辑，只靠放入图片文件，就能把当前代码生成的美术逐项替换为 AI 生成或手绘的高质量素材。**

> 当前状态：角色动画帧、图标、升级卡插画与特效仍主要是代码生成的像素美术；`assets/art/ai_generated/` 已接入 **29 张 AI 覆盖图**（`minimax-image-h3`，无水印）：6 张 Boss 与 4 名可操作侠客的半身立绘（`characters/<key>/portrait.png`，各 512×512 RGBA，允许不透明背景）、4 张专属兵器图谱（`weapons/<weapon_id>.png`，各 512×512 RGBA，显示在侠客录卡片）、1 张主菜单背景（`ui/menu_backdrop.png`，1920×1080 RGB，16:9）与 14 张环境覆盖（`environment/`：3 张竹屋、木桥、1 张 256×256 机坊钢板地面 `floor_foundry.png` 与 9 张透明抠图摆件/可破坏物），AI 图均由 2048×2048 原图缩至目标尺寸。其余帧、卡图、局内 64px 图标与场景仍为 Pillow 代码生成像素画；竹影血夜土路与河面为程序化着色器绘制。

---

## 1. 接入方式一览

| 优先级 | 资源 | 放置位置 | 是否需要改代码 |
| :---: | :--- | :--- | :--- |
| A | 角色、敌人、Boss、侠客、弹道、拾取物、地面、场景摆件、特效 | `assets/art/ai_generated/<覆盖键>/<帧文件名>.png` | 不需要 |
| B | 主菜单 / 开场背景 | `assets/art/ai_generated/ui/menu_backdrop.png` | 不需要（已接入 1920×1080 AI 版） |
| C | 应用图标 | 覆盖根目录 `icon.png`（256×256）；可选同步 `assets/art/ui/` | 不需要 |
| D | 新增角色、武器种类、Boss 皮肤、配音等 | 新文件 + `GameData` / `ArtRegistry` 注册 | 需要 |
| E | 侠客录专属兵器图谱（`weapons/<weapon_id>.png`，512×512 RGBA，方形 ≥256） | `assets/art/ai_generated/weapons/<weapon_id>.png` | 不需要（回退为 64px 兵器图标） |

覆盖读取由 `scripts/art/art_registry.gd` 完成：

- `ArtRegistry.texture(key, fallback)`：先看 `res://assets/art/ai_generated/<key>.png`，存在则用 AI 版，否则加载 `fallback`。
- `ArtRegistry.sprite_frames(base_dir, anims, override_key)`：**逐帧**检查 `res://assets/art/ai_generated/<override_key>/<帧文件名>.png`，某一帧有 AI 版就替换该帧，其余帧继续用原图。因此可以只补关键帧，也能整套替换。
- 新文件加入后需要让 Godot 重新导入：在编辑器中打开项目，或执行 `godot --headless --path . --import`。游戏在导入后即可识别覆盖。
- 如果只想整体换风格，最省事的是覆盖同名 `fallback` 原图；使用 `ai_generated/` 的好处是文件分开放、随时删除即可回退。

---

## 2. 自动覆盖键名表（A 类）

“覆盖键”是 `ai_generated/` 下的相对路径（不含 `.png`）。**同一动画的所有帧必须保持和原图相同的画布尺寸**，脚底 / 旋转中心不要移动，否则碰撞与站位会看起来错位。

### 2.1 角色与敌人

| 逻辑单位 | 覆盖键 | 需要帧文件（放在 `ai_generated/<覆盖键>/`） | 原尺寸 | 说明 |
| :--- | :--- | :--- | :---: | :--- |
| 主角·孤刃客 | `characters/swordsman` | `idle_0.png`、`idle_1.png`（6 fps 循环）、`walk_0.png`～`walk_3.png`（10 fps 循环） | 32×32 | 箬笠、深蓝夜行衣、腰间与刀柄一点朱红。攻击是刀气，不需要单独攻击帧 |
| 山匪 | `characters/bandit` | `walk_0.png`～`walk_3.png`（8 fps） | 30×30 | 粗布短打、破斗笠、柴刀，近战杂兵 |
| 疾影刺客 | `characters/assassin` | `walk_0.png`～`walk_3.png`（11 fps） | 26×30 | 暗红蒙面、速度最快的近战杂兵 |
| 邪教武僧 | `characters/monk` | `walk_0.png`～`walk_3.png`（7 fps） | 40×40 | 暗红袈裟、念珠，远程符火术士 |
| 血衣护法（Boss） | `characters/boss_guardian` | `idle_0.png`、`idle_1.png`（5 fps 循环）、`cast_windup.png`、`cast_strike.png`（4 fps，不循环） | 56×72 | 金甲双刀护法；`cast_windup` 双刀蓄势，`cast_strike` 前冲交叉斩。代码缩放 1.05 |
| 血衣长老（Boss） | `characters/boss_elder` | `idle_0.png`、`idle_1.png`（5 fps 循环）、`cast_windup.png`、`cast_strike.png`（4 fps，不循环） | 56×72 | 红袍紫帽白须、持青光法杖的长老；`cast_windup` 举杖蓄力，`cast_strike` 点地引动血符弹幕。代码缩放 1.20 |
| 血衣宗主（最终 Boss） | `characters/boss_lord` | `idle_0.png`、`idle_1.png`（5 fps 循环）、`cast_windup.png`、`cast_strike.png`（4 fps，不循环） | 56×72 | 高冠红缨、紫甲红披风、手持大刀的宗主；`cast_windup` 拖刀蓄势，`cast_strike` 劈斩落地血环。代码缩放 1.40 |
| 第二侠客·绯月剑姬 | `characters/blade_dancer` | `idle_0.png`、`idle_1.png`（6 fps 循环）、`walk_0.png`～`walk_3.png`（10 fps 循环） | 32×32 | 局外解锁角色（180 灵钱）；绯红披帛、紫衣飞旋的飞刀剑姬，初始携带桃花飞旋镖，攻速 ×1.12、身法 172、气血 82、幸运 +4、拾取 +5% |
| 第三侠客·铁山客 | `characters/hammerer` | `idle_0.png`、`idle_1.png`、`walk_0.png`～`walk_3.png` | 32×32 | 局外解锁角色（240 灵钱 + 镇岳招募令或通关竹影血夜）；光头、红抹额（飘带向左）、浓密黑须、双肩铁甲、赤铜交叉胸带，右肩扛一柄占满右上角的巨锤；独立帧不再复用孤刃客，无 tint，`sprite_scale` 1.08 |
| 第四侠客·夜枭 | `characters/night_owl` | `idle_0.png`、`idle_1.png`、`walk_0.png`～`walk_3.png` | 32×32 | 局外解锁角色（260 灵钱 + 无相招募令或通关赤炉机坊）；瘦削、靛蓝鸮耳兜帽、泛青光的双目、银白刘海、扇开的羽披风、双手各一柄弯月双匕、身后向左拖曳的紫尾斗篷；独立帧不复用绯月剑姬，无 tint，`sprite_scale` 0.95。注意角色 id 仍是 `assassin`，但美术目录用 `night_owl`，避免与敌方疾影刺客的 `characters/assassin` 目录冲突 |

> 动画配置的权威来源：`scripts/game/game_data.gd` 的 `ENEMIES`，主角在 `scripts/game/player.gd` 的 `_build_visuals()`。表中是当前值。

**角色半身立绘覆盖键**：`characters/<art_key>/portrait`（放在 `ai_generated/characters/<art_key>/portrait.png`，要求正方形 RGBA 且边长 ≥256，允许不透明背景）。已接入 6 位 Boss（`boss_guardian` / `boss_elder` / `boss_lord` / `boss_furnace` / `boss_core` / `boss_overseer`）与 4 名侠客（`swordsman` / `blade_dancer` / `hammerer` / `night_owl`；夜枭角色 id 是 `assassin`，但 `art_key` 是 `characters/night_owl`）。Boss 全屏登场演出（`scripts/game/boss_intro.gd`）通过 `ArtRegistry.texture("characters/<kind>/portrait", ...)` 读取，原 288×248 代码立绘作回退；侠客录 `_build_portrait_content` 先找 `AI_OVERRIDE_ROOT + art_key + "/portrait.png"`，否则加载 `cfg.frames/idle_0.png`（32×32 像素帧），再否则显示字形底板。**专属兵器图谱覆盖键**：`weapons/<start_weapon>`（已接入 `moon_slash` 明月斩、`peach_boomerang` 桃花飞旋镖、`war_hammer` 镇岳锤、`twin_fangs` 追魂双匕，512×512 RGBA，方形 ≥256，允许不透明背景），`ArtRegistry.texture("weapons/<id>", "res://assets/art/ui/weapon_icons/<id>.png")` 回退到 64px 图标；侠客录卡片在 `WeaponShowcase` 的 `WeaponArt` 48×48 缩略图中读取并配名称文案。局内 HUD 的 64px 兵器图标仍直接读 `assets/art/ui/weapon_icons/<weapon_id>.png`，不受覆盖键影响。

### 2.2 弹道

| 逻辑名称 | 覆盖键 | 帧 | 原尺寸 | 说明 |
| :--- | :--- | :--- | :---: | :--- |
| 明月斩（主角） | `projectiles/moon_slash` | `fly_0.png`、`fly_1.png`（12 fps） | 18×12 | 青白月牙刀气，朝右绘制，代码自动旋转；当前素材在 2× 镜头下会偏小，AI 版可在同画布内画满 |
| 梨花针（主角） | `projectiles/pear_needle` | `fly_0.png`、`fly_1.png`（12 fps） | 12×8 | 细长银白针，可带淡青流光 |
| 月华珠（主角） | `projectiles/moon_qi` | `fly_0.png`、`fly_1.png`（10 fps） | 20×10 | 青蓝月华气旋 / 月牙 |
| 毒葫芦飞弹（主角） | `projectiles/poison_dart` | `fly_0.png`、`fly_1.png`（12 fps） | 14×8 | 墨绿毒液 / 小葫芦 |
| 烈阳符（主角） | `projectiles/fire_talisman` | `fly_0.png`、`fly_1.png`（12 fps） | 22×14 | 金橙符纸带火焰拖尾，朝右绘制 |
| 桃花回风镖（主角） | `projectiles/peach_boomerang` | `fly_0.png`、`fly_1.png`（12 fps） | 20×18 | 粉白桃瓣形回旋镖，带青玉色点缀，代码会旋转 |
| 青竹剑影（主角） | `projectiles/bamboo_sword` | `fly_0.png`、`fly_1.png`（12 fps） | 24×12 | 青竹短剑 / 叶形剑气，朝右绘制，绕身旋转 |
| 血刃（敌人） | `projectiles/blood_slash` | `fly_0.png`、`fly_1.png`（12 fps） | 18×12 | 血衣术士、Boss 的猩红刀气 |

投射物本体都会叠加柔光（`vfx/glow`），所以透明背景上保持边缘干净、发光柔和即可。

### 2.3 拾取物

| 逻辑名称 | 覆盖键 | 帧 | 原尺寸 | 说明 |
| :--- | :--- | :--- | :---: | :--- |
| 玄铁魂火（普通经验） | `pickups/qi_orb/steel` | `orb_0.png`～`orb_2.png`（6 fps） | 12×12 | 冷青蓝矿石 / 魂火 |
| 天品魂火（精英 / Boss 经验） | `pickups/qi_orb/heaven` | `orb_0.png`～`orb_2.png`（7 fps） | 12×12 | 金色发光魂火；也可以按同尺寸画成更华丽的品种 |
| 回春葫芦（回复） | `pickups/gourd` | `bob_0.png`、`bob_1.png`（4 fps） | 14×18 | 翠绿葫芦，代码会轻微上下浮动 |
| 磁吸符（全屏聚灵） | `pickups/magnet` | `magnet_0.png`、`magnet_1.png`（4.5 fps，循环） | 16×20 | 精英必掉、Boss 也会掉落；拾取后 10 秒大拾取范围并强力吸附灵蕴，金蓝符纸造型 |

`assets/art/pickups/qi_orb/heal/` 是早期素材目录，当前逻辑未读取，可以不补。

### 2.4 场景与地面

| 逻辑名称 | 覆盖键 / 文件 | 帧 | 原尺寸 | 说明 |
| :--- | :--- | :--- | :---: | :--- |
| 月下石砖地面 | `environment/moon_ground/tile_0.png`、`tile_1.png`、`tile_2.png` | 3 张 64×64 | 64×64 | 最底层大面积平铺，**必须四边可无缝衔接**；主题为深青石砖、缝隙藏暗苔。这张图不经过 `ArtRegistry`，直接按路径读取 |
| 幽竹 | `environment/bamboo/sway_0.png`、`sway_1.png`（2 fps） | 2 | 40×64 | 场景摆件，轻微摇曳 |
| 石灯笼 | `environment/stone_lantern/burn_0.png`～`burn_2.png`（5 fps） | 3 | 28×44 | 暖黄灯焰循环；场景会自动放置多盏 |
| 竹影血夜土路 | 无位图覆盖（`scripts/game/road_layer.gd` 的 `RoadLayer`，着色器层） | — | 程序化 | 沿 `GameData.road_y(x)`（`arena_ground._path_y` 同源）生成带状多边形，片元着色器按世界坐标 2px 像素网格绘制路沿起伏、踩实土带、干湿土斑、两条随路弯曲且断续的车辙、碎石与苔边；跟随相机中心平移。道路在木桥跨度 `|x-cx|<=150` 内水平对齐桥心 `y=92.9`，两侧 150–510px 以 `smoothstep` 接回原正弦弯道（`ROAD_BRIDGE_FADE=360`）；着色器通过 `u_bridge=(cx, by, 150, 510)` 使用同一混合。不使用位图/AI 图：土路弯弯曲曲，位图沿弧长铺贴会出现横向条纹与拉伸，已试过后改回程序化。`arena_ground.gd` 的 `setup()` 在 `bamboo` 主题挂载它，位于地面 z=-100 与河面 z=1 之间 |
| 赤炉机坊钢板地面 | `environment/floor_foundry.png` | 1 | 256×256（RGB，不透明） | 俯视深蓝铆接钢板、青橙反光；必须四边可循环平铺，按世界坐标 256 对齐平铺，上方仍叠加热流管线与霓虹灯带 |
| 可破坏物 / 场景摆件 | `environment/rock_0.png`、`rock_1.png`、`crate_bamboo.png`、`crate_foundry.png`、`barrel_bamboo.png`、`barrel_foundry.png`、`machine_foundry.png`、`stele_bamboo.png`、`stele_foundry.png` | 各 1 | 透明 RGBA，16～192px | 俯视 3/4 像素风硬边剪影、透明底、无地面投影（引擎另画椭圆阴影）。`obstacle.gd` 按主题/种子读取，`stele_*` 是招募石碑，`machine_foundry` 是机坊机关；所有绘制分支在无图时回退程序绘制。 |
| 竹屋 / 木桥（既有） | `environment/hut_0.png`～`hut_2.png`、`bridge.png` | 各 1 | 透明 RGBA（竹屋约 90×100；木桥约 2014×536） | 竹屋三变体与横跨河面的木桥；`hut_*` 同样由 `ArtRegistry.texture` 读取，`bridge.png` 由 `bridge_layer.gd` 读取 |

> **环境覆盖的两段式键**：`environment/<name>.png` 没有旧图回退（未接入前全是程序化绘制），由 `ArtRegistry.texture("environment/<name>", path)` 读取。**注意**：在 Node2D 的 `_draw()` 里取贴图一定要走 `ArtRegistry` 的静态缓存，不要临时 `load()` 后只留局部变量——`_draw` 返回后资源被释放，渲染指令会退化成白色矩形。
>
> **原始生图与处理脚本**：10 张 2048×2048 原始 JPG 存在 `docs/art_sources/environment/<name>_raw.jpg`（机坊地板为中心裁方缩放 256 无缝底图；摆件去背景后按连通域裁切、硬边化、缩小到目标尺寸）；竹影血夜土路原稿与 `road_bamboo.png` 已随改回程序化绘制一并删除。`tools/art/process_map_ai_art.py` 只处理 `TILES = {floor_foundry}` 与 `PROPS` 摆件，把结果写入 `assets/art/ai_generated/environment/`。重新处理：`python tools/art/process_map_ai_art.py`，然后 `godot --headless --path . --import`。

### 2.5 特效（单图或静态）

| 键 | 文件 | 原尺寸 | 用途 |
| :--- | :--- | :---: | :--- |
| `vfx/glow` | `ai_generated/vfx/glow.png` | 64×64 | 径向柔光，叠加在经验球、弹道、屏幕粒子上；**白色 / 透明**，颜色由代码调节 |
| `vfx/shadow` | `ai_generated/vfx/shadow.png` | 48×18 | 脚下椭圆投影，**纯黑 + 透明**，代码按角色缩放 |
| `vfx/boss_telegraph` | `ai_generated/vfx/boss_telegraph.png` | 112×64 | Boss 蓄力时的地面红色预警圈，居中绘制，外圈清楚 |

### 2.6 主菜单 / 开场背景（B 类）

- 覆盖键：`ui/menu_backdrop` → 文件 `assets/art/ai_generated/ui/menu_backdrop.png`。
- 原图：`assets/art/ui/menu_backdrop@4x.png`（1280×720，16:9）；主菜单与开场场景共用。
- 画面会以 `STRETCH_KEEP_ASPECT_COVERED` 铺满 16:9 画面，主菜单还会在**左侧、顶部、底部加暗色渐变**并叠标题与按钮。因此：
  - 建议 16:9、1280×720 或更高（1920×1080）；
  - 主体（圆月、竹林、石灯笼、持刀远行者）放中右侧；左侧保持较暗、较空，方便压字；
  - **不要把“孤刃长夜”标题和按钮画进背景**，它们是代码叠加的独立 UI。
- 首版背景是 `tools/art/generate_backdrop.py` 用代码生成的像素竹林夜月图，可作构图参考。AI 版可延续“东方武侠 × 月夜竹林”的氛围，但不强制像素风。
- **已接入**：`assets/art/ai_generated/ui/menu_backdrop.png` 为 1920×1080 RGB AI 月夜竹林背景（`minimax-image-h3` 生成原图缩至 1920×1080）；主菜单 `_build_ui` 通过 `ArtRegistry.texture("ui/menu_backdrop", "res://assets/art/ui/menu_backdrop@4x.png")` 读取，左侧暗角/遮罩与标题、按钮由代码叠加；删除该覆盖 PNG 即回退到原 1280×720 像素背景。

### 2.7 应用图标（C 类）

- 项目根目录 `icon.png`（256×256，RGBA，圆角金框 + 斜置长刀 + 血月 + “刃”字朱印）。Godot 通过 `project.godot` 的 `application/config/icon` 引用它。
- `assets/art/ui/icon.png`（256×256）与 `icon_128.png`（128×128）保留作图标源文件。若重新生成应用图标，请同步替换根目录 `icon.png`。

### 2.8 兵器图标与升级卡插画（无 `ai_generated` 覆盖层）

- 兵器图标：`assets/art/ui/weapon_icons/<weapon_id>.png`，64×64 RGBA，共 20 枚（10 基础 + 10 神兵，含本轮新增 `blood_blade`、`blood_river`、`coin_darts`、`money_storm`）。
- 升级卡插画：`assets/art/ui/card_art/<card_id>.png`，256×128 RGBA，共 31 张（20 兵器 + 10 心法 + `rest`；本轮新增 `blood_blade`、`blood_river`、`coin_darts`、`money_storm`、`gilded_luck`、`soul_siphon`）。
- 这些 UI 图由 `scripts/game/game.gd` 直接按 `res://assets/art/ui/...` 路径读取，**不经过 `ArtRegistry` 的 AI 覆盖协议**；若改用 AI 生图，直接替换同名 PNG 即可（保持尺寸、透明通道与卡面右侧留给文字的空间）。
- 侠客录展示的**专属兵器图谱**（`weapons/<weapon_id>` → `ai_generated/weapons/<weapon_id>.png`）是独立的 AI 覆盖键，与上述局内 64px 兵器图标并存：前者为 512×512 大图展示、后者保留为回退和 HUD 图标。

---

## 3. 当前画风基准（喂给生图模型时使用）

- 题材：东方武侠、月夜、竹林、朱砂血衣邪教；基调清冷克制，不是西式奇幻。
- 视角：主角与敌人为 3/4 俯视（能看见斗笠顶和一点正脸），场景为斜俯视；2D 精灵在地面上站立，不是横版侧面。
- 像素规格（沿用现素材时）：硬边像素、无抗锯齿、无半透明描边；小画布（12–64 px）画满是关键，避免大量透明留白。若改用高清手绘 / 插画风，则整套一起换，不要同一角色混用两种精度。
- 推荐色板（完整 `agent-sprite-forge` 规范见 `tools/art/specs/*.json` 与 `tools/art/generate_specs.py`）：
  - 夜色 `#0b1622` / `#142536` / `#1e3548`
  - 月金 `#f3e7c4` / `#e8d6a8` / `#d6b97c`
  - 竹青 `#1f5a4a` / `#3f8f6f` / `#7fc99b`
  - 血朱 `#7a1f2b` / `#b3323a` / `#e05a4a`
  - 象牙白 `#fff8e6`、玄铁 `#66798b`
- 禁止：水印、画内文字（图标“刃”字除外）、多余投影/地面（角色脚下阴影由代码绘制）、背景色块、棋盘格假透明、被裁掉的肢体、多出来的武器。

### 可直接复制的角色 / 敌人提示词模板

```text
[主体] + [动作与朝向] +，东方武侠，月夜竹林，3/4 俯视 2D 游戏精灵，
像素风硬边、无抗锯齿，16-bit 质感，深蓝墨色轮廓，月金与朱红点睛，
单个角色居中、脚底贴近画布下沿、背景透明，
画布 [宽]×[高] 像素，不要文字、水印、地面、边框、棋盘格。
负向：模糊、渐变光晕、3D 渲染、写实照片、侧面视角、多人物、多肢体、裁切、白色背景。
```

示例（山匪）：`粗布短打的山匪，破斗笠，右手提柴刀，迈步向右的行走循环第 1 帧，东方武侠，3/4 俯视 2D 游戏精灵，像素风硬边、无抗锯齿……画布 30×30 像素……`

### 主菜单背景提示词模板

```text
东方武侠、月夜竹林、圆月、石灯笼、持刀旅人的背影，1280–1920 宽、16:9 游戏主菜单背景，
深靛蓝与青绿为主色，金色月光，右侧为主体构图，左侧留出暗色留白给标题与按钮，
电影感氛围，无文字、无 UI、无水印、无角色特写。
```

（若继续像素路线：补充 `像素艺术、硬边、限色、无抗锯齿`。）

---

## 4. 后续接入生图模型的推荐流程

1. **已补上最显眼的展示位**：`ui/menu_backdrop`、六位 Boss 与四名侠客的半身立绘（`characters/<key>/portrait`）、四张专属兵器图谱（`weapons/<weapon_id>`）。下一步优先 `characters/swordsman` 等**动作帧**（6 帧 / 套，32×32）→ 普通敌人与 Boss 动作帧 → 主角 / Boss 弹道（见 §2.2）→ 31 张升级卡插画与 20 枚局内 64px 兵器图标（这两类无覆盖层，需直接换同名 PNG）。同一角色 / 同一套动作应成组替换，避免像素与手绘精度混用；单张立绘或图谱可在保留像素动作的同时作为菜单展示。
2. 由外部脚本调用生图模型，按本文章节 2 的键名与帧名保存 RGBA PNG 到 `assets/art/ai_generated/...`；多帧模型输出可用 PIL 切帧，透明背景建议先生成纯色底再抠图，最后缩小到目标尺寸（缩小像素图用 `Image.Resampling.NEAREST` 或按套图重采样）。
3. 运行 `python tools/art/verify_art.py` 检查 `ai_generated/` 下每张图的文件名、尺寸、RGBA 与透明通道；它不会修改文件。
4. `godot --headless --path . --import`，再运行游戏核对：菜单文字压在背景左侧是否清晰、角色脚底有没有错位、弹道朝向是否正确、血条和升级面板有没有被大图干扰。
5. 需要回退某一项：删除 `ai_generated/` 下对应 PNG 再重新导入即可，原素材始终保留。

### 当前实现情况与尚未预留的能力

- 已落地：**20 枚兵器图标**（`assets/art/ui/weapon_icons/<weapon_id>.png`，64×64）与 **31 张升级卡插画**（`assets/art/ui/card_art/<card_id>.png`，256×128，覆盖 20 兵器 + 10 心法 + `rest`）；六套独立 Boss 帧集（`assets/art/characters/boss_guardian|boss_elder|boss_lord|boss_furnace|boss_core|boss_overseer/frames`，各 32 帧 72×88，代码生成）与 **29 张 AI 覆盖图**：6 张 Boss 半身立绘 + 4 张侠客半身立绘（`ai_generated/characters/<kind>/portrait.png`、`ai_generated/characters/swordsman|blade_dancer|hammerer|night_owl/portrait.png`，各 512×512 RGBA；原 288×248 Boss 立绘与英雄 32×32 `frames/idle_0.png` 保留作回退）、4 张专属兵器图谱（`ai_generated/weapons/<weapon_id>.png`，512×512 RGBA，回退为 64px 图标）、1 张主菜单背景（`ai_generated/ui/menu_backdrop.png`，1920×1080 RGB，回退为原 1280×720 像素图）与 **14 张场景 AI 覆盖图**（`ai_generated/environment/`：3 张竹屋 `hut_0～2.png`、木桥 `bridge.png`、1 张机坊钢板地面 `floor_foundry.png`、9 张可破坏物与摆件 `rock_0/1`、`crate_bamboo/foundry`、`barrel_bamboo/foundry`、`machine_foundry`、`stele_bamboo/foundry`；无图时全部回退程序绘制）。竹影血夜土路为 `RoadLayer` 程序化着色器、河面为 `RiverLayer` 着色器，均无位图覆盖；四名英雄各有 6 帧 32×32 行走帧（`swordsman` / `blade_dancer` / `hammerer` / `night_owl`）；磁吸符 2 帧（`pickups/magnet`，16×20）；三组扩展弹道帧（`fire_talisman`、`peach_boomerang`、`bamboo_sword`）。
- 生成脚本分工：基础图标 / 卡图 / Boss 帧 / 扩展弹道由 `tools/art/generate_expansion_art.py` 生成；本轮新增的 4 枚兵器图标、6 张卡图、绯月剑姬 6 帧与磁吸符 2 帧由 `tools/art/generate_meta_art.py` 生成（支持 `--only icons|cards|character|pickups`）。
- `ArtRegistry` 与 `verify_art.py` 的 AI 覆盖覆盖 §2 表中的角色（含 Boss / 侠客立绘） / 专属兵器图谱 / 弹道 / 拾取物 / 特效 / 菜单背景；**升级卡插画与局内 64px 兵器图标没有 `ai_generated/` 覆盖层**，要换成 AI 生图需直接替换 `assets/art/ui/weapon_icons` 与 `card_art` 下的同名 PNG（保持尺寸与透明通道），或扩展 `game.gd` 的加载路径。侠客录用的专属兵器图谱已由 `weapons/<weapon_id>` 键单独支持。
- 生图 API 客户端 / 自动任务队列（当前只预留文件协议，不绑定具体模型或厂商）。
- 对话头像、更多 / NPC 角色的半身立绘（Boss 六人与四名可操作侠客的 AI 半身立绘已落地）、高分辨率手绘版升级卡与局内图标；目前升级卡为 2× 逻辑分辨率（256×128）的代码像素插画。
- 音频已改为运行时纯代码合成（`scripts/audio/audio_*`），不再从 `assets/audio` 读取外部文件；本交接文档不再负责音频资源规格。

---

## 5. 现有美术生产链

| 文件 | 作用 |
| :--- | :--- |
| `tools/art/generate_specs.py` | 生成 `agent-sprite-forge` 的像素规格 JSON：主角、山匪、刺客、武僧、旧版 Boss、弹道、拾取物、地面 / 摆件等 |
| `tools/art/generate_expansion_art.py` | 生成扩展内容：三位独立 Boss 的 4 帧（待机 2 + 施法 2）、16 枚兵器图标、25 张升级卡插画、三组新弹道帧与对照 contact sheets；纯 Python + Pillow，支持 `--only bosses|icons|cards|projectiles|sheets` |
| `tools/art/generate_meta_art.py` | 生成本轮成长系统素材：绯月剑姬 6 帧、磁吸符 2 帧、4 枚新兵器图标、6 张新卡图；纯 Python + Pillow，支持 `--only icons|cards|character|pickups`（与上一支脚本合计 20 枚图标 / 31 张卡图） |
| `tools/art/specs/*.json` | 上述规格，可作为重绘或换皮时的像素结构参考 |
| `tools/art/generate_backdrop.py` | 生成主菜单 / 开场的像素夜月竹林背景与图标（原像素图保留作回退；当前主菜单优先使用 `ai_generated/ui/menu_backdrop.png`） |
| `tools/art/generate_new_roster_art.py` | 生成铁山客（`hammerer`）与夜枭（`night_owl`）的 32×32 独立角色帧（idle×2 + walk×4）与对照图 `tools/art/preview_new_roster.png`；纯 Python + Pillow（需用打包的 Python 3.12），巨锤 / 光头黑须 / 鸮耳兜帽 / 发光青眼 / 羽披风 / 双匕 / 紫尾斗篷均为逐像素绘制，无水印、无 AI 生图依赖 |
| `tools/art/generate_vfx.py` | 生成 `vfx/glow.png`、`shadow.png`、`boss_telegraph.png` |
| `tools/art/process_map_ai_art.py` | 把 `docs/art_sources/environment/*_raw.jpg` 生图原稿处理成 `assets/art/ai_generated/environment/` 下的游戏贴图：摆件边缘连通去背 + 裁切 + 硬边化 + 目标尺寸缩小；机坊地板中心裁方缩放为 256×256 无缝底图；竹影土路由 `scripts/game/road_layer.gd` 程序绘制，不在此脚本内。依赖 Pillow，可重复运行 |
| `tools/art/verify_art.py` | 校验 `ai_generated/` 覆盖图是否与当前帧规格匹配（不依赖 Godot）：角色立绘 `characters/<kind>/portrait` 优先回退到 `assets/art/characters/<kind>/portrait.png`（Boss 6 人），否则回退到 `assets/art/characters/<kind>/frames/idle_0.png`（侠客 `swordsman` / `blade_dancer` / `hammerer` / `night_owl`）；立绘均要求 RGBA、正方形 ≥256，允许不透明背景。`weapons/<id>` 回退到 `assets/art/ui/weapon_icons/<id>.png`，要求 RGBA、正方形 ≥256；`ui/menu_backdrop.png` 要求 16:9 且至少 1280×720；`environment/<name>.png`：`floor_foundry` 要求 256×256 不透明底图，其余 13 个摆件要求 RGBA 透明底、同时有透明与不透明像素并落在各自尺寸区间内。现有 **29 个覆盖文件全部通过**；不检查 `ui/weapon_icons` 本身与 `ui/card_art` |
| `assets/art/**` | 已导入的游戏素材（PNG + Godot `.import`） |
| `assets/art/ai_generated/README.md` | 覆盖目录的快速提示 |

字体（`assets/fonts/`）：`Fusion Pixel 10px`（正文）、`ZCOOL XiaoWei`（标题 / 按钮）、`Ma Shan Zheng`（书法主标题），均附有 OFL 许可证文本。

**字体注意**：`ZCOOL XiaoWei` 的 `回` 字形会显示成实心方块。正文统一改写为「恢复」，桃花镖定名「桃花飞旋镖」，分隔符用 `•`；新 UI 文案请避开 `回` 字。卡面若自行重绘，也请保留右侧的文字留白区，避免与 `game.gd` 的数值文字重叠。
