# 《孤刃长夜》设计文档

> 适用版本：Godot 4.8，本地最新版（**30 分钟长局**、20 兵器 / 10 心法、两关共六位数据驱动 Boss（AI 半身立绘 + 代码像素动画帧）、四名可操作侠客（侠客录 AI 半身立绘 + 专属兵器图谱 + 代码像素行走帧）、AI 主菜单背景、AI 茅草屋与木桥、不可涉水只能走桥的河与实体箱体房屋碰撞、精英与磁铁、局外成长、纯代码音频）。
> 数值来源：`scripts/game/game_data.gd`、`player.gd`、`game.gd`、`enemy.gd`、`pickup.gd`、`scripts/autoload/meta_progression.gd`。改数值请直接改这些文件并同步 `tests/test_progression_fusion.gd`、`tests/test_environment_features.gd` 与本文档。网页版发布记录见 `docs/WEB_DEPLOY.md`。

## 1. 一局怎么走

主菜单（`scenes/menus/main_menu/main_menu.tscn`）→「踏入长夜」→ `scenes/game/game.tscn`：

1. 由 `MetaProgression.get_selected_character()` 决定出战侠客与初始兵器；由 `get_equipped_ultimate()` 决定大招（可能未装备）。初始境界第 1 重、经验 0 / 15（门槛 14.852）。
2. 对局自动出招，玩家只负责移动与走位；`空格` 在能量满时放大招，`E` 开启 / 推进入夜对话，`ESC` / `P` 暂停。主菜单、暂停、升级与结算页均有独立流程。
3. 击杀会直接累计灵钱并掉落修为魂火（9 秒后自动吸引）、走近即自动吸取的回春葫芦（满血也会被拾取消耗）；精英必掉磁吸符，Boss 掉治疗、磁吸符与五枚天品魂火。
4. 07:00 血衣护法、16:00 血衣长老、27:00 血衣宗主依次现身，三人可同场并存；30:00 时若宗主仍存活则直接落败，已击杀宗主并撑到 30:00 即「天明 • 凯旋」。气血归零则「魂归长夜」。
5. 结算调用 `MetaProgression.record_run({"time", "kills", "victory", "coins"})`，累计魂火、最长存活、最高斩敌、灵钱与总场次，并写入本地存档（`user://mingyue_progress.cfg`，可用 `MINGYUE_SAVE_PATH` 隔离覆盖）。结算页提供「再战一场」与「返回山门」。

## 2. 节奏与难度曲线

### 2.1 关键时间点

| 时间 | 事件 |
| :--- | :--- |
| 00:00 | 开局，1 级 / 修为 0 / 15 / 初始兵器 1 重；灵钱、击杀清零 |
| 02:00 (120s) | 精英「血刃舞姬」1（相对同时段普通怪总倍率 13.0× 气血；`elite=true` 视觉与体型放大） |
| 02:30 (150s) | 血潮 1：四周环形压入 10 只混编怪 |
| 05:00 (300s) | 进入「血潮渐起」阶段；05:00–05:45 雾起：视野压低、拾取半径 ×0.75 |
| 05:30 (330s) | 血潮 2：12 只 |
| 06:30 (390s) | 精英「铁甲护院」（15.0× 气血） |
| 07:00 (420s) | Boss 1 血衣护法 / 熔炉执法者（2400 气血） |
| 08:30 (510s) | 血潮 3：15 只 |
| 11:00 (660s) | 精英「血刃舞姬」（15.0× 气血）；11:00–11:45 雾起 |
| 11:30 (690s) | 血潮 4：18 只 |
| 14:30 (870s) | 血潮 5：20 只 |
| 15:30 (930s) | 精英「铁甲护院」（16.0× 气血） |
| 16:00 (960s) | Boss 2 血衣长老 / 电弧主控（10000 气血）；进入「剑意冲霄」阶段 |
| 17:00–17:45 (1020–1065s) | 雾起：视野压低、拾取半径 ×0.75 |
| 17:30 (1050s) | 血潮 6：22 只 |
| 20:00 (1200s) | 精英「血刃舞姬」（17.0× 气血） |
| 20:30 (1230s) | 血潮 7：24 只 |
| 22:00–22:45 (1320–1365s) | 雾起：视野压低、拾取半径 ×0.75 |
| 23:30 (1410s) | 血潮 8：26 只 |
| 24:30 (1470s) | 精英「铁甲护院」（18.0× 气血） |
| 25:00–25:45 (1500–1545s) | 雾起：视野压低、拾取半径 ×0.75 |
| 26:00 (1560s) | 血潮 9：28 只；终局狂暴起点 `FINAL_BOSS_TIME=1560`（`RUN_DURATION-240`） |
| 27:00 (1620s) | Boss 3 血衣宗主 / 天工主宰（42000 气血）；进入「宗主临世」阶段 |
| 29:00 (1740s) | 血潮 10：30 只；进入「血月收命」阶段 |
| 30:00 (`RUN_DURATION=1800`) | 仍存活则检查 `final_boss_dead`：已击杀宗主 → 「天明 • 凯旋」；未击杀 → 直接落败（`on_player_died` 路径） |

精英实际基础气血 = 同时段 `(1+elapsed/84)` × 阶段系数 × 传入总倍率；`_spawn_elite` 内部先除以 `Enemy` 的 6.5 精英倍率，避免双重放大。时间点集中在 `GameData.ELITE_SCHEDULE`（120/390/660/930/1200/1470）、`GameData.TIDES`（150/330/510/690/870/1050/1230/1410/1560/1740）、`GameData.FOG_WINDOWS`（300–345、660–705、1020–1065、1320–1365、1500–1545）、`GameData.BOSS_SCHEDULE`（420/960/1620）。

### 2.2 升级曲线：前快后慢

`Player.xp_needed(for_level) = 10 + 4L + 0.8L² + 0.04L³ + 0.012L⁴`；初始门槛 ≈14.9，每升一重按**新等级 L** 计算下一门槛（`xp_to_next=xp_needed(level)`）。该曲线每一重所需修为都高于旧曲线（旧：`8 + 2L + L² + 0.015L³ + 0.008L⁴`）。

| 升级 | L2→3 | L5→6 | L10→11 | L20→21 | L30→31 | L40→41 |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| 所需修为 | ≈21.7 | 62.5 | 290 | 2650 | 11650 | 34730 |

每级自动「境界淬体」（`mastery_multiplier`）：最大气血 +2、移动速度 +0.3%、全部伤害 +3%（乘法叠在侠客 / 心法倍率之外），升级瞬间回复新增的气血上限量。经验来源：击杀基础修为（山匪 5、刺客 7、武僧 10、血刃舞姬 9、铁甲护院 15、寒符弟子 13；Boss 48 / 76 / 120）乘以 `_xp_reward_multiplier() = 1 + floor(elapsed / 180)`（每 3 分钟 ×1，30 分钟时 ×10），再乘心法聚灵诀的 +12%/重与魂火天品 / Boss ×1.6 系数；精英与 Boss 额外 +20% 当前修为。升级消耗的是修为而非固定值；`add_xp` 支持一次连升多级。

### 2.3 怪潮曲线

- **五段式阶段**（`GameData.PHASES` / `phase_for(elapsed)`）：暮色初临 0–300s（教学缓冲，只出零散山匪）、血潮渐起 300–960s（爬坡最吃力的阶段）、剑意冲霄 960–1620s（神兵成型爽感期）、宗主临世 1620–1740s（高潮 Boss 战）、血月收命 1740–1800s（终局压测）。顶部 HUD 与 Boss 条会显示当前阶段名与「距下一事件」倒计时。
- **出怪间隔**：按阶段分段——暮色 `lerp(0.95, 0.80)`、血潮 `lerp(0.82, 0.48)`、剑意 `lerp(0.50, 0.38)`、宗主 0.36、收命 `lerp(0.36, 0.30)` 秒；`_spawn_interval` 按每阶段自身的 `(start,end)` 做线性插值；Boss 存活时 ×1.06；最终 Boss 已死且 `elapsed >= RUN_DURATION` 时设为 10 秒（停止实质刷怪）。`_update_spawning` 每帧最多补 8 拨；同屏上限 `MAX_ENEMIES = 180`。
- **单拨数量**：暮色 1 只（170 秒后 35% 概率 +1）；血潮 `2 + floor((elapsed-300)/120)`；剑意 `5 + floor((elapsed-960)/240)`；宗主 7；收命 7（1760 秒后 8）。非暮色阶段再按 `clamp(progress×0.5, 0, 0.45)` 概率 +1；`_spawn_wave` 最终将每拨人数乘 `WAVE_GROUP_MULT = 1.3`（向上取整），再进入混编小队或普通刷怪。每个敌人刷在玩家周围 510–590px 环上；Boss 生成在玩家上方 `BOSS_HUD_OFFSET = 445px`（镜头缩小、可见半径变大后仍保证出现在屏幕外，避免贴脸瞬现）；秽气拆物按玩家周围 300–360px 环刷怪。镜头缩放 `GameData.CAMERA_ZOOM = 1.5`（`player.gd` 的 Camera2D），相比旧 2.0 角色 / 敌人占屏缩小约 25%、可见世界面积约 1.78 倍，因此在相同敌人数量下屏幕内更密。
- **混编小队**：血潮起每拨按概率整队出混编小队（`GameData.SQUADS`）：血潮 `0.28 + 0.12×progress`、剑意 0.42、宗主 0.52、收命 0.56；小队人数 = `min(max(group, 队伍人数), 12)`。队伍模板随阶段解锁：`[bandit,bandit,assassin]`（180–720s）、`[bandit,assassin,assassin]`（360–1080s）、`[iron_monk,assassin,bandit,bandit]`（540–1200s）、`[iron_monk,assassin,assassin,bandit]`（780–1500s）、`[iron_monk,iron_monk,assassin,bandit,bandit]`（1080s 后）、`[iron_monk,assassin,assassin,bandit]`（1320s 后）；均只含近战，不再整队出现远程怪。
- **敌人种类权重**（`_pick_enemy_kind` → `GameData.stage_enemy_weights`）：暮色仅山匪；竹影血夜血潮 `t=clamp((elapsed-300)/660,0,1)`，山匪 `0.70→0.48`、刺客 `0.20→0.28`、武僧 `0.08→0.07`、铁甲护院 `0.02→0.12`、寒符弟子 `0→0.05`；剑意 / 宗主 / 收命分别为山匪 0.28/0.22/0.20、刺客 0.26/0.26/0.28、武僧 0.06/0.05/0.05、铁甲护院 0.34/0.40/0.41、寒符弟子 0.06/0.07/0.06，归一化抽签。武僧与寒符合计后期仅 12% / 12% / 11%（旧版 40% 以上）。赤炉机坊：巡逻机兵 / 军刀仿生人 / 电弧织机（远程）/ 壁垒机兵，电弧织机在血潮 3%、剑意 / 宗主 / 收命 6%，不超 8%。铁甲护院护甲 7（随 `elapsed/420` 抬升，受伤按 `max(伤害×0.25, 伤害-护甲)`）；寒符弟子远程符火 7 伤、命中后移速 ×0.62 持续 2.2 秒。
- **个体缩放**：阶段系数 `0.90 / 1.08 / 1.0 / 1.12 / 1.25`；普通与精英 `hp_mult=(1+elapsed/84)×hp_scale×phase_mult`、`dmg_mult=(1+elapsed/270)×(1+(phase_mult-1)×0.6)`（精英另乘 6.5 基础气血及 `_spawn_elite` 传入倍率；Boss 见 §4）。普通怪移速另乘 `1 + clamp(elapsed/900, 0, 0.55)`，最多 +55%。
- **Boss 期间**：出怪间隔仅 ×1.06，不暂停普通刷怪；Boss 半血召唤援军（普通 4 只 / 最终 5 只，继承同时段缩放并乘 `hp_scale=0.85`）。多 Boss 可同场并存，`_boss` 指向当前仍在场的第一个 Boss，全部击杀后清空。
- **血潮与雾起**：`TIDES` 在 150/330/510/690/870/1050/1230/1410/1560/1740 秒环形压入 10/12/15/18/20/22/24/26/28/30 只混编怪；`FOG_WINDOWS` 五段雾起（300–345、660–705、1020–1065、1320–1365、1500–1545s）压低视野并把玩家拾取半径 ×0.75。
- **敌方弹幕上限**：`game._enemy_projectile_limit()` 返回 `min(24, 10 + int(floor(elapsed / 125.0)))`；敌方施法者（含 Boss / 精英）在现存在场敌方弹幕达到上限时暂缓新增弹幕（`projectile.gd` 中 `team=="enemy"` 分支判定），玩家弹幕不受限。
- **破境馈赠**：每 5 重（`MILESTONE_INTERVAL=5`）升级时必出可合成神兵牌或已持有兵器 / 心法的高阶牌（`GameData.milestone_choices`），作为中期战力跳变节点；其余升级仍按幸运与权重出牌。
- **经验节奏**：击杀修为倍率每 180 秒 +1 档（×1 → ×10）；若继续拉长时长或提高怪量，应同步评估 `xp_needed`、`_xp_reward_multiplier` 与灵钱价格，而非只调一个数。

## 3. 兵器、心法与合成

### 3.1 构筑规则

- 同屏最多持有 `MAX_WEAPONS = 6` 把兵器；基础兵器 1→5 重，神兵 1 重封顶并**替换**原基础兵器（不占新槽）；心法 1→5 重。每次升级生成 3 张互不重复的候选牌；无可用牌则给「调息」（回复 30% 气血 + 30 修为）。
- 抽牌顺序：先检查已满足条件的合成（每种基础兵器 5 重 + 对应心法 ≥3 重，且未拥有其神兵；每种各自以 `evolution_chance(luck)` 掷一次且上限 3 张）→ 合成牌必占候选栏 → 再补权重的兵器 / 心法牌（两池按 52% / 48% 倾向交错且去重）。只剩一种池时从该池补满；全空给调息。
- 卡面：每张牌有独立 256×128 卡图；兵器牌另有 64×64 兵器图标，心法与调息牌用 glyph 徽记作为小图标。卡面同时显示类别标签、等级、当前/下一重数值或配方。UI 在 `game.gd` 的 `_show_levelup` / `_build_choice_card`。

### 3.2 幸运值如何提高「凑齐合成」的机会

幸运 `luck = 侠客自带 + 5 + 8×福缘重数 + 4×聚宝诀重数`；孤刃客基础 5，满 5 重福缘 + 5 重聚宝诀 = 65（绯月剑姬自带 +4，满配 69）。

1. **合成出现率**：`clamp(0.35 + 0.015×luck, 0, 0.95)`；幸运 5 = 42.5%，幸运 45 = 100% 但封顶 95%，幸运 65 = 95%。只在材料（基础兵器 5 重 + 心法 3 重）齐备时才进行该掷骰。
2. **更容易刷出可合成的新基础兵器**：当心法池里已有某兵器的催化心法（≥1 重）时，该新兵器池权重 `+ round(luck × 0.08)` 份；幸运 5 时 +0~1 份，幸运 65 时 +5 份，前期新兵器基础 2 份、已有 2 把后 1 份。没有催化心法时该加成不生效。
3. **对应催化心法更常出现**：若已持有某基础兵器（未神兵化、心法未达 3 重），该心法池复制份数为 `max(1, 1 + floor(luck/18) + focus)`，其中 `focus=3`（兵器 5 重）、`1`（兵器 ≥3 重）、`0`（否则）。幸运越高，凑合成链条的另一半越快到手。
4. **附加掉落收益**：天品魂火概率 `min(0.45, 0.12 + luck×0.012)`（双倍修为）；葫芦掉率 `min(0.10, 0.012 + luck×0.0015)`。福缘与聚宝诀同时把幸运推向高值。

### 3.3 兵器数据（1 重 → 5 重；神兵为 1 重）

冷却单位为秒；伤害为单次命中（毒 / 火持续伤害按 tick 单独计算，均受玩家 `damage_mult` 与暴击影响，暴击 ×1.6）。完整列表见 `GameData.WEAPONS`。

| 基础兵器（id） | 冷却 | 单次伤害 | 数量 / 连锁 / 范围 | 穿透或持续 | 神兵（id）与进化后要点 |
| :--- | :---: | :---: | :--- | :--- | :--- |
| 明月斩 `moon_slash` | 0.78→0.48 | 18→60 | 1 发，射程 330 / 速 430 | 穿透 2→5 | 月蚀天斩 `moon_eclipse`：0.36s、92×3 发、穿透 8、射程 380、速 520 |
| 梨花针 `pear_rain` | 1.35→0.95 | 11→30 | 3→8 发，射程 360 / 速 470 / 扇 44° | 穿透 1→3 | 千锋暴雨 `pear_storm`：0.72s、44×18 发、穿透 5、扇 200° |
| 月华环 `moon_ring` | 2.50→1.70 | 15→42 | 3→8 枚，射程 250 / 速 210 / 存续 1.7s | 穿透 2→5 | 太阴星环 `moon_singularity`：1.15s、74×14 枚、穿透 9、存续 2.2s |
| 葫芦瘴 `gourd_venom` | 2.60→1.80 | 8→22 | 瘴池半径 52→78，射程 300 / 存续 3.8s | 每 0.45s 跳毒伤 | 无涯瘴海 `venom_abyss`：1.35s、44 / 半径 118 / 存续 5.0s / 0.35s tick |
| 惊雷令 `thunder_seal` | 2.00→1.40 | 24→68 | 连锁 2→4，射程 340 / 链距 190 | 每跳衰减 0.9 | 九霄雷罚 `thunder_punish`：0.85s、120×7 连、射程 380 / 链距 230 / 衰减 0.92 |
| 烈阳符 `flame_talisman` | 2.20→1.60 | 26→70 | 火海半径 58→84，射程 340；灼烧 6→17/跳 | 灼烧 1.8→2.2s，0.45s tick | 赤日焚天 `sun_blaze`：0.85s、150 / 半径 132、灼烧 34 持续 2.8s / 0.4s tick |
| 青竹剑阵 `bamboo_swords` | 4.20→3.40 | 18→55 | 2→6 把环身剑（每重 +1），轨道 70→88、存续 3.2s、2.2→3.0 rad/s | 重击间隔 0.55s，命中半径 18 | 万竹剑域 `bamboo_domain`：2.5s、82×8 把、轨道 114、3.5 rad/s、重击 0.42s |
| 桃花飞旋镖 `peach_boomerang` | 1.80→1.40 | 16→50 | 2→4 枚往返，射程 320 / 速 380 / 扇 34° | 穿透 4→6，旋转 13 | 落樱风暴 `blossom_gale`：0.72s、88×8 枚、穿透 9、360° 放射、射程 360 |
| 血饮刀 `blood_blade` | 0.95→0.62 | 26→78 | 1 发，射程 300 / 速 420 | 穿透 2→5 | 血河饮夜 `blood_river`：0.50s、105×4 发、穿透 10、扇 30°、射程 380 |
| 金钱镖 `coin_darts` | 1.50→1.10 | 14→43 | 2→5 枚往返，射程 330 / 速 400 / 扇 38° | 穿透 3→5 | 金玉满堂 `money_storm`：0.68s、82×10 枚、穿透 8、360° 放射、射程 370 |

**合成配方（10 组唯一）**：明月斩+剑心通明（3 重）→月蚀天斩；梨花针+疾风诀→千锋暴雨；月华环+聚灵诀→太阴星环；葫芦瘴+长春诀→无涯瘴海；惊雷令+玄铁护体→九霄雷罚；烈阳符+养气诀→赤日焚天；青竹剑阵+踏月步→万竹剑域；桃花飞旋镖+福缘→落樱风暴；血饮刀+饮血诀→血河饮夜；金钱镖+聚宝诀→金玉满堂。

### 3.4 心法（各 5 重）

| id | 名称 | 每重效果 |
| :--- | :--- | :--- |
| `qi_blood` | 养气诀 | 最大气血 +20，并立即治疗 20（烈阳符的催化心法） |
| `light_step` | 踏月步 | 移速 +5% |
| `iron_robe` | 玄铁护体 | 每次受伤 -1（最低 1） |
| `keen_eye` | 剑心通明 | 全部伤害 +12%，暴击率 +3% |
| `spirit_gather` | 聚灵诀 | 拾取范围 +20%，修为获取 +12% |
| `breath` | 长春诀 | 每秒回复 0.4 气血 |
| `swift_blade` | 疾风诀 | 出招间隔 -8%（等价攻速 +8%） |
| `lucky_star` | 福缘 | 幸运 +8 / 重；驱动合成与掉落 |
| `gilded_luck` | 聚宝诀 | 灵钱获取 +20%，幸运 +4 / 重 |
| `soul_siphon` | 饮血诀 | 全部伤害 +5%，每次击杀回复 0.15 气血 |

基础暴击率 5%（`+剑心通明×3% + 侠客加成`），暴击倍率 1.6×。注意：养气诀既是心法又是「烈阳符→赤日焚天」的催化心法；其余 9 个心法分别对应 9 组基础兵器。

## 4. Boss 与精英

| 单位 | 气血 / 速度 / 接触伤 | 招式机制 |
| :--- | :--- | :--- |
| 精英·血刃舞姬（02:00 / 11:00 / 20:00） | 基础 42×6.5，受同时段缩放与 13.0× / 15.0× / 17.0× 总倍率 | 高速近战；独立 6 帧（待机 2 + 行走 4，32×32），暗红血衣配色；死后 3 灵钱 + 磁吸符 |
| 精英·铁甲护院（06:30 / 15:30 / 24:30） | 铁甲护院 96×6.5，总倍率 15.0× / 16.0× / 18.0× | 高护甲近战（护甲 7×同时段缩放）；被精英化放大并带金色光晕；死后 3 灵钱 + 磁吸符 |
| 机坊精英（02:00 / 06:30 / 11:00 / 15:30 / 20:00 / 24:30） | 精英·猎杀仿生人 / 精英·缝合壁垒 / 精英·熔岩喷吐者 / 精英·熔岩猎犬轮换，13.0×–18.0× | 以 `ELITE_SCHEDULE_FOUNDRY` 为准；精英血刃舞姬与铁甲护院交替出现，不再生成远程精英「寒符法师」 |
| Boss1 血衣护法（07:00，竹影血夜） | 2400 / 54 / 16×时间系数，缩放 1.05，偏好 96 | `shadow_dash` 直线冲锋（红线 330×76，0.4s，位移 = 线长）、`twin_slash` 扇形斩、`whirl_blades` 自身旋斩、`blade_wave` 扇形符弹、`blood_rush` 三段连锁地裂；半血解锁处决技 |
| Boss2 血衣长老（16:00） | 10000 / 56 / 19×时间系数，缩放 1.20，偏好 190 | `talisman_fan` 5 发扇形符弹、`curse_bloom` 锁定玩家落点的圆形预警（半径 96）、`blood_cocoon` 自身范围、`soul_palm` 扇形掌、`blood_array` 连锁地裂；半血解锁处决技 |
| Boss3 血衣宗主（27:00） | 42000 / 58 / 22×时间系数，缩放 1.40，偏好 112 | `titan_charge` 直线冲锋、`cleave` 大扇形斩、`blood_moon_ring` 自身大范围、`blood_moon_fall` 连锁地裂、`blade_storm` 环射（半血解锁，弹数由 12 降为 8）；半血另有处决技 |
| Boss4 熔炉执法者（07:00，赤炉机坊） | 2400 / 54 / 16×时间系数，缩放 1.05 | `furnace_charge` 直线冲锋、`hammer_sweep` 扇形锤击、`steam_burst` 自身范围蒸汽、`molten_eruption` 连锁熔岩、`iron_rain` 扇形弹幕；半血解锁处决技 |
| Boss5 电弧主控（16:00） | 10000 / 56 / 19×时间系数，缩放 1.20 | `arc_volley` 扇形电弧弹、`thunder_field` 连锁落雷区、`arc_overload` 自身范围过载、`static_whip` 扇形电鞭、`thunder_strike` 锁定玩家落点的大圆雷击；半血解锁处决技 |
| Boss6 天工主宰（27:00） | 42000 / 58 / 22×时间系数，缩放 1.40 | `edict_dash` 直线冲锋（420×96，0.46s）、`heaven_cleave` 大扇形斩、`gear_storm` 自身范围、`heaven_fall` 连锁地裂、`golden_wheel` 环射（半血解锁）；半血另有处决技 |

**数据驱动招式与预警**：每个 Boss 的招式定义在 `GameData.ENEMIES[kind].moves`（每位 6 招，含 1 个 `execution_only` 处决技），按 `min_range / max_range` 距离窗口、权重与阶段抽取；同一招连续被选时权重 ×0.25 防复读，`enrage_only` 需狂暴，`execution_only` 仅在半血以下出现。每招都有 0.55–1.0s 前摇与 `Telegraph` 地面预警（`scripts/game/telegraph.gd`），预警与伤害判定共用同一组几何参数：圆 `radius`、扇形 `half_angle + length`、直线 `length + width`、自身范围 `radius`、连锁 `zones` 各段 `center + radius + (wt + delay)`；**填充进度走满才结算**，暂停 / 升级选牌期间不推进。处决技在 `tests/test_boss_telegraph.gd` 有半血前后与伤害时机断言。冲锋类招式在 `_execute_boss_move` 时把冲刺速度设为 `length / dash_time`（`_dash_speed_px`），因此实际位移精确等于预警线长（旧版按 5× 速度移动会冲出线尾，已修）；轨迹仍由 `_move_with_collision` 处理，不能穿实体障碍。六位 Boss 各有 32 帧 72×88 代码像素动画（idle 4 / dash 4 / slash 3 / spin 4 / cast 4 / slam 4 / hit 3 / death 6），由 `tools/gen_boss_art.py` 生成；`attack_anims` 将招式 `anim` 映射到对应帧集，旧版 `pattern / cast_anims` 已移除。半身立绘为 **512×512 RGBA AI 图**（`minimax-image-h3` 生成 2048×2048 原图后用 LANCZOS 缩小，存于 `assets/art/ai_generated/characters/<kind>/portrait.png`）；`BossIntro` 通过 `ArtRegistry.texture("characters/<kind>/portrait", "res://assets/art/characters/<kind>/portrait.png")` 读取，优先用 AI 立绘，原 288×248 代码立绘保留回退。动作表现：`Enemy._build_visuals` 为 Boss 创建 `_charge_aura`（`vfx/glow.png`），`_update_charge_aura` 在 `_casting` 且存活时按 `_telegraph_color` 脉动 alpha / scale，施法前摇一眼可见，非蓄力 / 取消 / 死亡时隐藏；冲锋阶段每 0.07s 由 `_spawn_dash_ghost` 调用 `Game.spawn_boss_afterimage` 复制当前动作帧到 `_fx_root`，0.24s 内 alpha 0.42→0、scale ×1.06 淡出（六位中血衣护法 / 血衣宗主 / 熔炉执法者 / 天工主宰带冲锋招式）。受击：`Enemy.take_damage` 在存活、Boss、非施法 / 非冲刺且 `_hit_anim_cd <= 0` 时记录 0.2s `_hit_anim_timer`（0.7s 冷却）并播放 `hit`，期间不切回移动动画；死亡：`Game.on_enemy_killed` 调 `Enemy.play_death()`，Boss 播 `death` 0.64s 后由 `_process` 自行 `queue_free`，不再立即释放。Boss 首次生成时调用 `Game._show_boss_intro(boss)` 播放 `BossIntro`（`scripts/game/boss_intro.gd`）3.6 秒全屏登场演出：`Control` 全屏自绘 + `MOUSE_FILTER_IGNORE`，内部时间轴由 `_update_boss_intro(delta)` 推进，暂停 / 升级选牌期间冻结；顶部墨色横幅（y −258→0，0.26s）与「强敌现身」/「最终决战」标签位于上方三分之一，底边 `TOP_BAND_BOTTOM=232`；Boss 名用 104px 马善政体逐字自上方 190px 处以 ease_out_back 下落（`NAME_DROP_START=0.08`、`NAME_DROP_STAGGER=0.055`、`NAME_DROP_TIME=0.38`），主色 `ENEMIES[kind].telegraph_color` 描边 + 朱砂投影 + 象牙字面，0.72s 起副标题口诀淡入；底部 `PORTRAIT_SIZE=560` 的 AI 立绘从 y=748 于 0.30s 起 ease_out_back(0.7) 上升 0.64s 停在 `PORTRAIT_REST_Y=442`，带椭圆光晕、对称刃翼笔触与 26 枚余烬火星，0.94s 落位时 `impact` 信号触发 `Game._on_boss_intro_impact()` 把 `_shake` 抬到 0.38；全程立绘顶边不低于约 426，配合 180px 的 `get_clear_band()` 把 y 232–412 留给中央的主角，顶部横幅与底部立绘都不遮它；末 0.55s（`FADE_OUT_TIME`）整体 alpha 淡出并 `hide()`。`Game._finish_run()` 与测试截图脚本用 `stop()` 立即收场；`tests/test_boss_intro.gd` 断言时间轴 / 落位震屏 / 主角空带 / 六位立绘与主题色 / 最终标签 / 重开重置，`tests/test_hud_layout.gd` 校验布局几何；不拦截输入、不改对局状态机。

共同机制：Boss 接触伤害与符弹伤害随出场时间抬升 `1 + clamp(elapsed/600, 0, 1.5)×0.8`（最多 ×2.2）；半血触发一次召唤（普通 Boss 4 只、终局 Boss 5 只；`hp_scale=0.85`）；被击杀后掉 2 个治疗葫芦（各 30）、1 个磁吸符、5 枚天品魂火（合计经验 = `boss.xp_value × 经验倍率 × 1.6`），并按其 `BOSS_SCHEDULE*.coins` 加 6 / 10 / 16 灵钱、6 点大招能量。前摇与出手时播 `boss_cast` 音效；终局 Boss 击杀后提示「撑到天明即可脱身」，不再安排新 Boss，普通怪继续刷新并照常给经验 / 掉落；30:00 时 `final_boss_dead` 为真才触发胜利，否则直接落败。`boss_index` 按 `GameData.stage_boss_schedule(stage_id)` 推进，阶段条同样读取当前关卡的下一名 Boss（旧版误用竹林表导致赤炉机坊显示错误 Boss 名，已修）。同一关卡的三名 Boss 可同场并存（`_bosses` 列表，`_boss` 为最后生成且仍存活者）。终局 Boss 狂暴（`FINAL_BOSS_TIME=1560`，即 26:00 起仍存活）：移速与接触伤害 ×1.25、施法冷却 ×0.72、符弹伤害 ×1.25，预警前摇 ×0.86，广播 `boss_enraged` 并切换配乐层增益。

## 5. 掉落、灵钱、幸存与拾取

- 击杀普通怪：灵钱 `0.035 × (1 + 0.20×聚宝诀重数)`（小数累计、满 1 入账，见 `_add_coins`）；经验球分「玄铁 / 天品」两种稀有度；普通怪 45% 上限概率出天品（基础 12% + 幸运×1.2%），经验 ×2。精英 +3 灵钱并必掉磁吸符，另加 20% 当前修为。Boss 见 §4。
- 葫芦掉率（普通怪）：`min(0.10, 0.012 + 幸运×0.0015)`，回复 22；Boss 必掉两个 30；精英 / Boss 磁吸符；葫芦进入拾取范围后会被自动吸来并在 22px 内被拾取消耗，**满血时也会被消耗**，不再长期堆留在地图上。
- 磁吸符：拾取后 `magnet_time=10s`，拾取半径 ×1.6（`MAGNET_PICKUP_MULT`），灵蕴以 470 + 等级×8 速度被吸向玩家；精英、Boss 掉落；未拾取的灵蕴 9 秒后自动归吸，磁吸符 10 秒后归吸。
- 灵钱结算：击杀掉落即时累加到 `game.coins`；`_finish_run(victory)` 先加胜利奖励 +15，再把 `coins` 传入 `MetaProgression.record_run`，所以结算面板显示本局全额、存档 `MetaProgression.coins` 真正增加。魂火是记录货币：`floor(存活秒×0.5) + kills + (胜利 ? 120 : 0)`，不用于消费，只累计与展示。
- 受伤：`take_damage(raw)` 在 0.36s 无敌帧内免疫后续；实际扣 `max(1, raw - 玄铁护体重数)`；归零调用 `on_player_died` → 失败结算。

## 6. 侠客与局外成长

### 6.1 可选侠客（`GameData.CHARACTERS`）

| 侠客 | 解锁价 | 气血 | 移速 | 攻速倍率 | 暴击加成 | 幸运加成 | 拾取倍率 | 初始兵器 |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :--- |
| 孤刃客 `swordsman` | 0（默认拥有） | 100 | 145 | ×1.00 | +0% | +0 | ×1.00 | 明月斩 |
| 绯月剑姬 `blade_dancer` | 180 灵钱 | 82 | 158 | ×1.12 | +5% | +4 | ×1.05 | 桃花飞旋镖 |

购买即自动切换出战；之后可在侠客录自由切换。选择在每局开始时读取并写入 `game.gd`。**绯月剑姬专属技「绯月剑舞」**：每 6 秒（受攻速倍率影响，`skill_cooldown / attack_speed_mult`）向四周旋出 10 枚绯月飞花镖（回旋镖弹道，射程 260、速度 400、回程速度 500、穿透 3、伤害 26×全伤倍率），独立于兵器与大招循环；孤刃客没有专属技。移速公式：`侠客移速 × (1 + 0.05×踏月步重数 + 0.003×(境界-1))`。

**本地未发布扩展**：另有两名侠客——**铁山客 `hammerer`**（气血 170 / 移速 124 / 初始兵器 `war_hammer` 镇岳锤，可合成 `earth_breaker` 裂地崩山锤；高血高伤低攻速）与 **夜枭 `assassin`**（气血 68 / 移速 178 / 攻速 ×1.32 / 暴击 +12% / 初始兵器 `twin_fangs` 追魂双匕，可合成 `phantom_reapers` 无常双刃；高机动低血量）。两人解锁条件为灵钱 + 指定招募令或通关成就（`unlock_item = iron_edict / wraith_mask`，`unlock_achievement = clear_bamboo / clear_iron_foundry`）；旧信物 id 保持不变以兼容存档。第二关 **赤炉机坊 `iron_foundry`** 在通关竹影血夜（成就 `clear_bamboo`）后开放，主题 `foundry`，场景使用 `scripts/game/arena_ground.gd` 的 `foundry` 分支与赛博配乐 `cyborg_stage`。 两名新侠客均使用独立 32×32 像素帧（`assets/art/characters/hammerer/frames` 与 `assets/art/characters/night_owl/frames`，各 idle×2 + walk×4，`art_key` 分别为 `characters/hammerer` / `characters/night_owl`），不再复用旧侠客立绘或 `tint` 换色；帧由 `tools/art/generate_new_roster_art.py` 逐像素生成（无水印）。

**侠客美术（2026-12-31 AI 立绘与专属兵器图谱）**：四名可操作侠客在侠客录中各有一张 **512×512 RGBA AI 半身立绘**（`assets/art/ai_generated/characters/<art_key>/portrait.png`，`art_key` 依次为 `swordsman` / `blade_dancer` / `hammerer` / `night_owl`，夜枭用 `night_owl` 而非角色 id `assassin`）和一张 **512×512 RGBA 专属兵器图谱**（`assets/art/ai_generated/weapons/moon_slash|peach_boomerang|war_hammer|twin_fangs.png`，覆盖键 `weapons/<start_weapon>`）。`_build_portrait_content` 优先显示 AI 立绘（`PortraitArt`，STRETCH_KEEP_ASPECT_COVERED，未拥有整体 0.65 暗化），否则回退到 `frames/idle_0.png` 的 32×32 像素帧，再否则回退到字形底板。卡片底部新增 `WeaponShowcase`（48×48 图谱缩略图 `WeaponArt` + 「专属兵器」小标与 17px 武器名），没有图谱时回退 `assets/art/ui/weapon_icons/<id>.png` 64px 图标；侠客录面板由 1025×655 调整为 **1065×633 @ (107,43)**（`info` 间距 5→2、卡片组间距 10→8），仍保持 1280×720 内无溢出。局内 HUD 的 64px 兵器图标与角色行走动画不使用立绘 / 图谱。主菜单背景优先读取 `assets/art/ai_generated/ui/menu_backdrop.png`（1920×1080 AI 月夜竹林，原 1280×720 像素图保留回退）。

### 6.1.1 招募令石碑与迷你地图

- **石碑**：`STAGES[id].tomb_name / tomb_pos / relic` 配置。竹影血夜「镇岳石碑」位于 `(-1880,1720)`（距出生点约 2548），赤炉机坊「无相石碑」位于 `(1840,-1760)`（约 2574）；`Obstacle.kind = "stele"`（`scripts/game/obstacle.gd`，实体、可破坏、160 气血、radius 30，`_draw_stele` 随主题绘青石 / 金属碑体、须弥座、发光剑纹 / 电路与裂纹）。`game._spawn_stage_stele()` 在 `_build_world` 注册；`arena_ground.gd` 的 `_near_tomb` 在碑周围 120 内不放置箱桶 / 山石 / 小屋。
- **招募令**：击碎时 `game.on_obstacle_destroyed` 掉出 `pickup_type = "relic"`（`relic_id` 为配置的 `iron_edict / wraith_mask`，金边令牌带「令」字、颜色随主题），地图中靠近 / 14 秒后自动吸附；`_collect_relic` 调 `MetaProgression.grant_relic` 写档并提示可招募侠客；已持有时改掉两枚气血 26 葫芦并清场。
- **注意**：`Obstacle.take_damage` 在调用 `game.on_obstacle_destroyed` 前已置 `alive=false`；`on_obstacle_destroyed` 只检查实例有效与 `destroyed_rewarded`（防重复触发），不要再用 `ob.alive` 做入口守卫，否则不掉落。
- **迷你地图**：`scripts/game/minimap.gd`（`class_name MiniMap`，Control 自绘）实例由 `game._build_hud()` 创建于 HUD 右上 `Vector2(1086,196)`；`WORLD_RANGE = 900`、`RADAR_RADIUS = 70`，世界坐标相对玩家按 70/900 缩放到雷达圆内并裁剪；**只显示玩家白蓝点、敌人红点（精英金 / Boss 橙大点，最多 160）、石碑或招募令菱形标记与脉冲光晕**；按用户要求不绘制河流、木桥等地形，也不绘制小屋、山石、箱桶、机关等障碍 / 可破坏物点位，雷达保持干净。目标超出范围时在圆边画指向箭头并钳制显示；底部两行显示「石碑名 · 方位」（`_dir_text` 八方位：东 / 东南 / 南 / 西南 / 西 / 西北 / 北 / 东北）与「约 N 步」；鼠标过滤忽略，不拦截触屏。桌面上始终可见，触屏模式下位于顶部按钮下方、不压摇杆 / 绝技 / 对话暂停按钮。`tests/test_stele_minimap.gd` 覆盖。

### 6.2 局外大招（`GameData.ULTIMATES`、修行阁）

| 大招 | 参悟价 | 基础 | 施放 |
| :--- | :---: | :--- | :--- |
| 孤月斩 `lone_moon` | 0（默认拥有并装备） | 1 段，半径 225，70 伤害 | 以玩家为圆心瞬发范围伤害；音效 `ultimate_cast` |
| 赤霄敕 `sunfire_edict` | 220 灵钱 | 3 段 × 42 伤害，半径 250，每段间隔 0.5s、持续 1.0s | 连续范围爆炸；音效 `ultimate_sunfire` |
| 万剑归宗 `myriad_swords` | 320 灵钱 | 6 段 × 24 伤害，半径 230，每段间隔 0.3s、持续 1.5s | 连续剑雨范围伤害；音效 `ultimate_myriad` |

- 淬炼：每种已拥有大招三条线——蓄力（上限 4 级，每级蓄力速度 +25%）、伤害（每级 +30%）、范围（每级 +15%）；花费 `基础价 × (当前级+1)`，基础价分别为蓄力 40、伤害 55、范围 35 → 升满总投入 400 / 550 / 350 灵钱。
- 蓄力：局内大招能量 0–100；自然回复 0.9/s × 蓄力倍率；普通击杀 +1.6、精英击杀 +3.6（普通 1.6 + 额外 2.0）、Boss 击杀 +6.0。满 100 后提示且可释放；施放会清空能量并进入技能持续 / 后摇，同时触发 **18 秒余韵冷却**（`ULT_COOLDOWN`）：冷却期间不蓄力、不可再次释放，界面底部依次显示「蓄势 / 已就绪 / 余韵 N 秒」。未装备大招时仍可蓄能但不触发释放（`空格`只响提示）。
- 大招伤害与半径按修行阁等级应用（`GameData.ult_stat_multiplier`、`ult_damage_per_pulse`、`ult_radius`）；对可受击敌人结算并可触发暴击特效。未满时按键会响 `ui_click` / 提示，不消耗能量。
- 修行阁 UI：三张卡选择后显示已拥有状态、装备按钮、三条淬炼按钮（+1 级 / 满级 / 灵钱不足）、当前倍率 / 每段伤害 / 半径；点击消耗灵钱并保存。允许卸下当前大招（`equip_ultimate("")`），卸下后局内不释放。

### 6.3 修行阁与侠客录入口

- 主菜单按钮（左栏 `MenuButtons`，y=456 起）：首行「踏入长夜」通栏，下方两列网格依次为「修行阁」「侠客录」、「江湖状态」「关卡选择」、「成就信物」「江湖设置」，最后一行「退出江湖」。主菜单主体不再平铺战绩卡，标题 / 按钮 / 底部提示保持 1280×720 内不重叠。
- **江湖状态**（`StatusOverlay` / `StatusPanel`）：点击「江湖状态」打开居中浮层（`_open_status()` → `_rebuild_status()`），九宫格 3×3 数据卡（每格 276×62）：魂火、持有金币、当前关卡、最长存活、最高斩敌、出征次数、通关次数、通关率、侠客收集；下方信息条显示「当前侠客 · 当前绝学」及已集招募令 / 已达成成就进度。`_refresh_menu_stats()` 会同时刷新 `_stat_values` 供状态浮层使用；空档时通关率显示「—」，其余为 0 / 默认侠客 / 默认关卡。ESC 或「返回」关闭并恢复主菜单焦点到「江湖状态」。
- 修行阁 / 侠客录以全屏面板叠在菜单上，ESC 返回并自动保存；焦点在面板内循环，`W/S` 或方向键与鼠标都可操作；修行阁里购买 / 装备 / 淬炼后若灵钱不足会显示提示条而非静默失败。侠客录卡片显示 AI 半身立绘与专属兵器图谱（原像素帧 / 64px 图标保留回退），实现见 `scripts/menus/main_menu/main_menu.gd` 的 `_build_portrait_content` 和 `_build_roster_card`。
- 设置（音量 / 音乐 / 音效 / 全屏等）写入 `user://mingyue_settings.cfg`（`MINGYUE_SETTINGS_PATH` 可隔离），与存档分离。`AudioUI` 在 `AudioDirector` 总线变化时同步滑块。

## 7. 音频（纯代码合成）

- `scripts/audio/audio_sfx_library.gd`：46 个 SFX 条目 = 20 种兵器攻击（每把基础 / 神兵各一独立音色）+ 脚步 A/B、命中、死亡、施法、受伤、拾取、对话、UI 等 26 个；全部用包络、滤波、FM / 噪声 / 扫频生成 `AudioStreamWAV` 并缓存，不读外部音频文件。
- `audio_music_library.gd` / `audio_director.gd`：纯合成的 6 层同步循环配乐（128 BPM、D 羽调式、30 秒 / 720000 采样 @24kHz，循环点对齐）：`pad` 古琴散音 + 泛音 / 洞箫 / 暖色铺底，`pluck` 古筝旋律 / 琶音 / 摇指 / 刮奏，`bass` EDM 滚动十六分贝斯，`combat_drums` 四拍底鼓 / 拍手 / 军鼓 / 踩镲 / 梆子，`boss_drums` 中国大鼓重拍 + 军鼓过门 + 锣镲 + 噪声上扬，`boss_lead` 竹笛主奏（叠音 / 倚音 / 指颤）+ 合成器琶音。鼓组 / 古筝 / 主奏在层内做轻量 tanh 饱和以压低峰值因子、提高同等峰值下的密度；`AudioDirector` 用 AudioStreamSynchronized 对齐，`LAYER_BASE_DB` 平衡各层电平，`Music` 总线用 `AudioEffectHardLimiter`（默认 ceiling -0.3 dB）兜底瞬态峰。**对局中无 Boss 时配乐静音**（`boss_active=false` 时各层目标增益 0、`SILENT_DB`）；Boss 出现后按 `_layer_target_gain` 叠加：`combat_drums` ×0.55、`boss_drums` / `boss_lead` ×1.0（终局狂暴时 ×1.18 / ×1.15）、基础三轨 ×0.85；Boss 击杀后回落静音；主菜单与结算保留基础三轨。各层目标增益在 `_process` 里按各自淡入时间收敛。
- `audio_director.gd`：SFX 池按 id 分池，每池最多 4 个并发通道，同一 id 触发后 50ms 冷却（`AudioPool`）；每次播放随机 ±10% 变速（pitch 随机在 0.9–1.1 附近）并微调音高，映射到随机可用 / 最旧通道并接总线；脚步、兵器、受击、Boss 施法、对话等由 `game.gd` / `player.gd` / `enemy.gd` 调用 `AudioDirector.play_sfx`。
- 压低 6 dB（`DUCK_DB = -6.0`）作用于音乐总线：大招用 `duck_for("ultimate", max(1.8s, 技能时长 + 0.4s))`，对话用 `duck_for("dialogue", 3600.0)` 常驻请求并在关闭时 `release_duck("dialogue")`；同一 reason 取较大剩余时间，不同 reason 同时存在时只压一次，全部释放后平滑恢复；与 Boss 切换叠加。
- `AudioUI` 自动加载提供音量滑块绑定；菜单 / 对局设置滑块调用 `AudioDirector.set_master_volume/music_volume/sfx_volume` 并持久化；`AudioDirector.end_run()` 在离开对局时收尾音效池、恢复总线与 Boss / duck token，避免跨局串音。
- 集成测试与设计数值见 `tests/README.md`；全部音频回归（46 id 目录、4 通道 / 50ms、±10% 速度 / 音高、6 轨、Boss 层、duck 6 dB、成对恢复）通过。

## 8. 场景、状态机与 UI 约定

- `game.gd` 的 `State`：`RUNNING`、`LEVEL_UP`、`PAUSED`、`RESULT`、`DIALOGUE`；所有计时只在 RUNNING 累积（`elapsed`、实体、大招、刷怪、音频等都以 `state == RUNNING` 为门），暂停不会偷跑时间。
- 主循环顺序：输入 / 暂停 → 玩家移动与无敌帧 → 武器与大招 → 敌人 AI 与碰撞 → 弹幕 / 毒池 / 拾取 → 死亡与升级队列 → 刷怪 / 精英 / Boss → HUD 与音频。升级 / 对话打开时冻结 `elapsed` 与移动。实际实现以 `game.gd` 的 `_process` 为准；升级选择 `_choose_upgrade`、快照备份 `_snapshot` / `_restore_snapshot` 支持暂停重开。
- 失败 / 胜利流程：`_finish_run(victory)` 先关闭升级 / 暂停 / 对话叠层、停音效与配乐，然后写局外记录并展示结算；`state` 置 RESULT 后不会被重复调用。
- UI：1280×720 逻辑分辨率；左上角色名 / 境界（26px 高亮）/ 气血 / 修为条（条内显示 `修为 当前 / 所需`）；顶部倒计时与 Boss 条；右上斩敌 / 灵钱，其下（1086,196 起，172×208）为程序绘制的迷你地图；左下兵器栏（最多 6 格图标，图标按 `weapon_id` 从 `assets/art/ui/weapon_icons` 读）、心法栏（glyph 徽记与叠加数）；底部中央蓄势条与提示。破境界面顶部显示「当前境界 第 N 重 → 下一境 第 N+1 重 • 修为 x / y」，卡片右侧徽章标出「合成 · 第 1 重 / 第 N 重 → 第 N+1 重 / 新得 · 第 1 重」。升级面板、对话面板、暂停、设置与结算为自建 Theme 控件；截图见 `docs/screenshots/`。
- 字体：马善政（书法标题）、站酷小薇（标题 / 按钮）、缝合像素（正文）；因站酷小薇的 `回` 会渲染成实心方块，正文统一写作「恢复」，桃花镖名字使用「桃花飞旋镖」，分隔符用 `•`；新增文案请避免「回」并复跑 `tests/gui_smoke.gd`。
- 随机：`game.rng` 是唯一对局随机源，默认种子 1；`MINGYUE_SEED` 环境变量可为测试固定种子。

### 8.1 网页端触屏 / 移动端适配

- **设备判定**：自动加载脚本 `scripts/autoload/touch_mode.gd`（`project.godot` 的 `[autoload]` 注册为 `TouchMode`）。`is_touch()` 在原生平台用 `DisplayServer.is_touchscreen_available()`；Web 上优先读宿主页写入的 `window.MINGYUE_IS_TOUCH`（宿主页按粗指针 `pointer: coarse`、移动 UA、或 `hover: none` 且 `maxTouchPoints > 0` 判定，带触摸屏但仍有鼠标 / 键盘的桌面保持键盘提示），否则用同样的浏览器特性判定；环境变量 `MINGYUE_TOUCH=1/0` 可强制开关（测试用）。`is_web()` 用 `OS.has_feature("web")`；`is_web_portrait()` 在 Web 上经 `JavaScriptBridge` 优先读宿主页 `window.parent.MingyueMobileHost.isPortrait()`，其次 `window.MINGYUE_IS_PORTRAIT`，最后视口高度 > 宽度。提示文案由 `hint_move()` / `hint_ult(name)` / `hint_pause()` / `hint_gameplay(ult_name)` / `hint_menu()` / `hint_levelup()` / `hint_pause_footer()` / `hint_dialogue()` / `hint_close_overlay()` 按设备返回两套文本（触屏文案含「左侧摇杆」「绝技」「心绪」「暂歇」「点选一张机缘牌」等，桌面返回原键盘文案）。
- **触屏 UI**：`scripts/game/touch_controls.gd` 是 `CanvasLayer`（layer 20），运行时挂到对局里；只在 `TouchMode.is_touch()` 且对局 `state == RUNNING` 时可见（对话、升级、暂停、结算状态下隐藏并释放按住的摇杆），并拦截触摸事件避免穿透。左下是虚拟摇杆（中心 `152,560`、半径 86、抓取半径 156、行程 68、旋钮半径 34，按下 / 拖动把归一化偏移写入 `move_*` 输入动作强度），右下是圆形「孤月斩 / 绝技」按钮（中心 `1134,572`、半径 82、触摸命中半径 100），右上两个小圆钮「心绪」（矩形 `1048,132,100,44`）与「暂歇」（`1156,132,100,44`），均与 HUD 区域（顶部状态条、右上角斩敌灵钱、底部兵器栏 / 小地图）错开，不遮挡核心战斗区域。大招按钮在能量未满时显示「蓄势 N%」并发出提示音，满能量后高亮「绝技」，冷却时显示「余韵 N 秒」。摇杆通过 `Input.action_press / action_release` 注入与键盘相同的 `move_*` 动作强度，按钮直接调用 `game.gd` 的 `_try_cast_ultimate()` / `_open_dialogue()` / `_pause_game()`，不绕过既有逻辑；支持多点触控（一根手指摇杆、另一根同时按绝技）。桌面模式下不显示、不响应触摸事件。
- **界面按键提示替换**：`game.gd` 中 HUD（底部移动 / 大招 / 心绪 / 暂停提示、大招条「空格释放」、对话面板「E 继续」、暂停面板说明、结算 / 升级提示等）、`main_menu.gd`（主菜单 / 设置 / 修行阁 / 侠客录按钮与提示）以及对话 / 升级卡片上的键位文案统一经 `TouchMode.hint_*()` 生成；触屏设备显示对应的虚拟按键 / 点按提示（如「左侧摇杆移动 • 右侧「绝技」孤月斩 • 「心绪」对话 • 「暂歇」暂停」「点选一张机缘牌继续」「点按「继续前行」返回战斗」），并隐藏桌面版的大招蓄势条与底部键位提示，改用虚拟按键上的蓄势 / 余韵状态；桌面保持原有键盘提示不变。对话中的「继续 / 合上心绪」在触屏上以可点按钮呈现（替换底部「E / 空格 继续」文案）。
- **竖屏提示与横屏布局（Web 宿主页）**：`web/shell.html` 是 Web 导出用的自定义宿主页（`export_presets.cfg` 的 `html/custom_html_shell`）。宿主页在 `<iframe id="game-frame">` 里加载 `index.html?frame=1`（游戏本体不再直接挂在顶层文档），这样 Godot 引擎的 `window.innerWidth/Height` 始终等于横屏游戏视口。页面在 `innerHeight > innerWidth` 且触屏时判定为竖握：宿主页给 body 加 `portrait-touch`，把 iframe 舞台固定为 `innerHeight × innerWidth` 并旋转 90°（`transform: rotate(90deg)`）按横屏布局呈现；同时显示居中的提示卡「请横屏游玩 / 将手机横置，即可继续夜行 / 画面已按横屏布局呈现」，提示层拦截触摸防误触。宿主页通过 `postMessage` 把 `{touch, portrait}` 同步给游戏帧（`MINGYUE_IS_TOUCH` / `MINGYUE_IS_PORTRAIT`），`game.gd` 每 0.2s 轮询该状态：从 RUNNING 变为竖屏时自动暂歇并显示暂停面板，转回横屏（或竖屏尺寸回到 `portrait=false`）时自动恢复；手动暂停的 `_portrait_paused` 标记互不干扰。桌面端（无触屏）不旋转、不显示提示，宿主页只负责居中显示与加载进度，键盘焦点在就绪后由宿主页 `frame.focus()` + `postMessage('mingyue-focus')` 转交给帧内 canvas，保证桌面键盘输入可用。宿主页逻辑全部内联在 `web/shell.html`，**无需额外构建步骤**，重新导出 Web 即生效。
- **验证**：`tests/test_touch_adaptation.gd`（`MINGYUE_TOUCH=1` 触屏 63 PASS、`MINGYUE_TOUCH=0` 桌面 37 PASS）、平衡 / 音频 / GUI 回归全绿（见 `tests/README.md`）；Web 构建用 Chromium 手机模拟（390×844 竖屏 / 844×390 横屏，多点触控）与桌面（1908×934）实测通过。

## 9. 存档与兼容

- `MetaProgression`（自动加载，`scripts/autoload/meta_progression.gd`）保存：`embers`、`total_runs`、`victories`、`best_time`、`best_kills`、`coins`、`equipped_ultimate`、`selected_character`、`ultimate_levels`（`id -> charge/damage/range`）与 `owned_characters`。默认 `user://mingyue_progress.cfg`，可由 `MINGYUE_SAVE_PATH` 覆盖。
- 旧档兼容：`load_progress` 对缺失 section / 键使用默认值（孤月斩与孤刃客保底），等级 clamp 至 0–4，未知 / 未拥有的已选角色 / 大招回退默认；`record_run` 对旧数据安全。购买 / 装备 / 淬炼 / 切换 / 结算后立即 `save_progress()`。
- 设置与存档分离（`main_menu.gd` 的 `settings_path()`，默认 `user://mingyue_settings.cfg`，可被 `MINGYUE_SETTINGS_PATH` 覆盖）。

## 10. 测试覆盖与已知边界

已通过（Godot 4.8.stable；初版 Windows，2026-12-31 平衡性调整后无窗口与真实窗口流程在 macOS 重跑；同日侠客 AI 立绘 / 专属兵器图谱 / 主菜单 AI 背景与侠客录改版后再次回归）：

- `tests/test_progression_fusion.gd`：47 PASS / 0 FAIL。覆盖五段阶段 / 雾起 / 血潮 / 精英 / Boss 时间点、经验四次曲线严格递增、门槛与真实 `add_xp` 升级曲线、境界淬体、移速成长（踏月步 5% / 每重 +0.3%）、青竹剑阵每重 +1 剑、20 兵器 / 10 心法的种类与唯一合成映射、幸运 5 / 45 / 65 的合成率、材料齐备时合成牌出现与权重倾向、破境馈赠必出合成牌或高阶牌、心法权重、精英与 Boss 参数、六位 Boss 数据驱动招式（≥5 招 / 各自处决技 / 独立帧集）与 20 图标 / 31 卡图 / 绯月剑姬 / 磁铁资源存在。
- `tests/test_stele_minimap.gd`：45 PASS / 0 FAIL，退出码 0。
- `tests/test_boss_telegraph.gd`：42 PASS / 0 FAIL，退出码 0（2026-12-31 新增）。覆盖六位 Boss 气血（1150 / 3000 / 8400）与数据驱动招式（每位 ≥5 招、移除旧的 `pattern` 字段）、每招预警几何与实际结算一致（直线 / 扇形 / 圆 / 自身范围 / 连锁 zones / 环射）、处决技半血前不出现半血后进入、超距不选招、圆形 AOE 先预警后伤害且圈外安全、暂停 / 升级选牌期间预警冻结、旋斩前摇不伤到时命中、扇形斩正前 / 背后 / 侧面判定、冲锋预警期原地且冲刺阶段命中并位移等于线长、横向走位可躲、连锁地裂按时间分段结算且生成后走出全部红圈可躲、真实 `_spawn_boss` 生成 1150 血护法并在 2.4s 内出手生成预警、取消后预警节点清空。覆盖两关石碑配置（远离出生点 >1800、碑名含「碑」、招募令名称 / 「令」字图标、无 coffin 字段残留）、角色解锁仍绑定原信物 id、实机生成石碑为实体可破坏障碍且出生点附近可通行、石碑阻挡弹幕与站立、HUD 迷你地图存在 / 尺寸 / 不压击杀面板与对话暂停按钮、八方位文字、击碎石碑掉对应招募令并写入局外存档、招募令 + 金币双门槛、第二关石碑名称与位置。
- `tests/test_meta_progression.gd`：49 PASS / 0 FAIL。覆盖灵钱累计、`record_run` 幂等 / 多局累计（旧预期 160 已按灵钱语义更新）、三档大招购买 / 装备 / 淬炼费用 / 4 级上限、角色解锁 / 切换、存档往返与旧档回退。
- `tests/test_audio_director.gd`：`failures=0`；46 个 SFX 全注册、池容量 4 / 50ms、随机 ±10%、6 轨对齐与循环、Boss 淡入 / 击杀回落、duck -6 dB 与多重 token 恢复。
- `tests/test_audio_integration.gd`：64 PASS / 0 FAIL，真实 `game.tscn` 上的脚步 / 攻击 / 大招压低 / 对话压低 / Boss 层与狂暴 / 击杀后恢复。
- `tests/sim_full_run.gd`（seed 1，2026-12-31 侠客 AI 美术更新后重跑；无对局逻辑改动，结果与上一轮逐项一致）：`bamboo_night / swordsman` 阵亡 `elapsed=274.17`、`kills=1618`、`coins=78`、`level=22`、`hurt_by=enemy_shot`（`SIM_EXIT=1`）；`iron_foundry / assassin` 通关 `elapsed=720.02`、`kills=8191`、`coins=503`、`level=41`；`iron_foundry / blade_dancer` 通关 `elapsed=720.02`、`kills=8137`、`coins=444`、`level=42`；`iron_foundry / hammerer` 通关 `elapsed=720.02`、`kills=10223`、`coins=649`、`level=43`。四组均 `COINS_PERSISTED=true`。
- `tests/gui_smoke.gd`：`FLOW_FAILURES=0`，退出码 0（设置自动保存、开始、暂停、升级选牌与属性变化、暂停重开、失败 / 胜利结算、再战、返回菜单与累计）。
- `tests/test_roster_art.gd`：38 PASS / 0 FAIL，退出码 0（四名侠客 AI 半身立绘与专属兵器图谱加载、方形 ≥256；原 idle_0 帧与 64px 兵器图标回退仍可用）。
- `tests/menu_meta_flow.gd`：236 PASS / 0 FAIL，退出码 0（主菜单 AI 背景覆盖 / 不含旧战绩卡 / 江湖状态浮层数据与焦点 / 修行阁 / 侠客录四张卡显示 AI 立绘与专属兵器图谱 / 回退路径 / 焦点圈定 / 设置兼容 / 版式 / 存读档；1280×720 真实窗口，15 张截图）。
- `tests/test_touch_adaptation.gd`：触屏模式 63 PASS / 0 FAIL、桌面模式 37 PASS / 0 FAIL，退出码 0（触屏检测、提示切换、虚拟摇杆注入、多点触控、大招 / 心绪 / 暂歇 / 对话按钮、升级与暂停浮层提示、不与 HUD 重叠、桌面忽略触屏输入）。
- `tests/visual_capture.gd`：8 张 1280×720 实际渲染截图；人工查看无溢出。
- 冷启动主菜单：`--headless --quit-after 120` 退出码 0，无 ERROR / WARNING。

**已知边界（如实记录）**：

1. **机器人不代表真人**：`sim_full_run.gd` 使用固定折线走位、不会主动识别并走出 Boss 地面预警；只回归默认种子 1，可用 `MINGYUE_STAGE` / `MINGYUE_CHARACTER` 指定关卡与角色（仅测试内存，不写回存档）。12 分钟难度、升级速率、合成节奏与 Boss 预警目前是「公式 + 自动化断言 + 单种子/多角色自动化验证」层面的可信，**仍缺真人试玩与多种子统计**。真人试玩后优先微调 `xp_needed`、`_spawn_interval` / `_spawn_wave`、`enemy` 缩放与灵钱价格。
2. **角色与 Boss 美术**：四名侠客各有独立 6 帧 32×32 像素行走帧与 **512×512 AI 半身立绘**、**512×512 专属兵器图谱**（侠客录展示，原像素帧 / 64px 图标保留回退）；六位 Boss 各有 32 帧（idle / dash / slash / spin / cast / slam / hit / death，72×88）代码像素画 + **512×512 AI 半身立绘**（原 288×248 保留回退），已具备受击 / 死亡动画、蓄力同色光晕、冲锋残影与 3.6s **全屏登场演出**（顶部水墨横幅大字逐字落下 + 底部 560px 立绘升起 + 落位震屏 / 余烬火星 + 淡出，中央留给主角）；但动画帧本体仍为代码像素画，Boss 招式仍共用动作帧，没有逐招专属动作、八向行走动画或皮肤；精英「血刃舞姬」与可选角色共用帧集（精英靠放大、暗色调制与名字区分）；`assets/art/characters/boss/` 为旧版 4 帧素材，已不被配置引用。
3. **美术精度**：动画帧、场景、特效、局内 20 枚 64×64 兵器图标 / 31 张 256×128 升级卡插画（以及 Boss 72×88 × 32 帧 / 位）仍为 Pillow 代码生成的像素画；6 位 Boss 与 4 名侠客的 512×512 半身立绘、4 张 512×512 专属兵器图谱与 1 张 1920×1080 主菜单背景已由 AI 生图模型（`minimax-image-h3`，2048×2048 原图缩至目标尺寸，无水印）覆盖到 `assets/art/ai_generated/`。AI 覆盖协议覆盖角色（含 Boss / 侠客立绘） / 专属兵器图谱 `weapons/<id>` / 弹道 / 拾取物 / 特效 / 菜单背景 / 应用图标；升级卡与局内 64px 图标需直接换同名 PNG，见 `docs/ART_PIPELINE_AI_HANDOFF.md`。
4. **音频**：46 音效 + 6 层配乐全运行时合成，无配音 / 人声 / 外录音乐；冷启动与桌面实测通过，但未在多声道 / 不同采样率设备上做硬件兼容矩阵。音频测试与视觉采集脚本退出时可能出现引擎 `ObjectDB instances were leaked at exit` 警告（SceneTree 生命周期遗留，退出码 0）；`gui_smoke` 与冷启动无该警告。
5. **输入与平台**：键鼠已实测；网页版触屏适配已实现并在 Chromium 手机模拟（390×844 竖屏 / 844×390 横屏 / 多点触控）与桌面（1908×934）实测通过；原生 Android / iOS 工程未构建、真机未测；手柄轴向映射在 `project.godot` 保留但未测试；无键位重绑定 / 分辨率缩放 UI，未适配刘海 / 灵动岛等安全区；逻辑分辨率 1280×720。
6. **发布物**：本轮在本地重新导出了 Web 版（`build/web/`，含触屏适配）并用 Chromium 验证；**未上传线上站点**，线上仍是旧版本；桌面发行包未重新打包；仓库内 `addons/maaack*` 模板插件、备用 `opening.tscn` / `options_menu` / `windows` 仍保留但主流程不直接使用。
7. **画面与压力**：镜头缩放当前固定为 `GameData.CAMERA_ZOOM = 1.5`，未提供玩家可调缩放；`WAVE_GROUP_MULT = 1.3` 让每拨怪更多，配合 1.5× 镜头能在一屏看到更多敌人，但也提高前中期压力与经验 / 灵钱产出；旧配色 / 逐招动作 / 八向行走仍待美术迭代。
8. **局外规模**：当前 4 名侠客（孤刃客、绯月剑姬、铁山客、夜枭）、2 张地图（竹影血夜、赤炉机坊）、2 枚招募令（镇岳招募令 / 无相招募令，内部 id 仍为 `iron_edict / wraith_mask`）与 2 个通关成就；3 个大招（各 3 条 4 级淬炼）；魂火只作记录累计，消费货币为灵钱；暂无更多地图、皮肤。

## 11. 后续建议（按投入回报排序）

1. **真人试玩 + 多随机种子机器统计**：记录不同构筑的通关率、到达 Boss 等级、后期存活曲线，再调 `GameData` / `game.gd` 的曲线常量；可把模拟机器人升级为「会躲预警 / 优先吃磁吸符」的启发式，并运行 10–20 个种子。
2. **美术升级**：按 `docs/ART_PIPELINE_AI_HANDOFF.md` 统一画风；六位 Boss 与四名侠客半身立绘、四张专属兵器图谱与主菜单背景已接入 AI 图；下一步优先替换主角 6 帧、普通敌人与 Boss 动作帧，随后替换 31 张卡图与局内 20 枚 64px 图标。确保每套一起换，避免像素 / 手绘混用。
3. **内容扩展**：新增第 3 位侠客（可用现有 `GameData.CHARACTERS` 与 `characters/` 帧集结构）、更多基础兵器 / 心法 / 神兵（复制 WEAPON_ORDER、PASSIVES、卡图与图标），以及更多敌人种类 / 地图 / 事件。
4. **发布回归**：重建 Web 导出并更新 `docs/WEB_DEPLOY.md` 流程与线上站点；补做手柄、不同分辨率、音频设备与长时稳定性回归。
