# Web 版构建与部署

**线上地址：<https://wujiansy.top/roguelike/>**（会 301 到带斜杠的 `/roguelike/`）

游戏以 **单线程 Web 导出**发布：不要求 SharedArrayBuffer / COOP / COEP 响应头，不启用 PWA，不使用 Service Worker，首次加载后靠浏览器正常缓存。面向桌面浏览器（Chrome / Edge / Firefox / Safari）与手机 / 平板触屏浏览器：桌面保持键盘 / 鼠标操作；触屏设备自动启用虚拟按键，竖屏时给出横屏提示并按横屏布局旋转呈现（详见文末「触屏 / 移动端适配」）。

## 1. 本地导出

- 引擎：Godot **4.8.stable** + 同版本 Web 导出模板（Editor → Manage Export Templates 安装即可）。
- 导出预设已纳入版本控制：根目录的 `export_presets.cfg`，预设名 `Web`。
  - `custom_template` 留空，使用本机安装的官方模板；
  - 自定义 HTML 壳：`web/shell.html`（品牌加载页、进度条、失败重试提示、加载完成后移除）；
  - 输出目录：`build/web/`（已在 `.gitignore` 中忽略）；
  - `exclude_filter="addons/*,tests/*,tools/*,docs/*,build/*"`，不把模板插件、测试与文档打进 PCK。
- 在编辑器中：Project → Export → `Web` → Export Project，路径保持 `build/web/index.html`。
- 命令行（项目根目录）：

  ```bash
  mkdir -p build/web
  godot --headless --path . --export-release "Web" build/web/index.html
  ```

  本次验证机（macOS）上模板被放在临时 `HOME` 下以避开沙箱限制，实际使用：

  ```bash
  HOME=/tmp/godot_web_home /path/to/Godot \
    --headless --path . --export-release "Web" build/web/index.html
  ```

  其中 `/tmp/godot_web_home/Library/Application Support/Godot/export_templates/4.8.stable/` 内需有 `web_nothreads_debug.zip`、`web_nothreads_release.zip`、`version.txt` 等官方模板文件。
- 正常导出结束时，`build/web/` 应有 9 个文件（`index.html`、`index.js`、`index.wasm`、`index.pck`、4 个图标 PNG、2 个 audio worklet JS），当前版本未压缩总体积约 51 MB；Nginx gzip 后的发布包约 28 MB。若 Godot 在 `build/web/` 下为导出的 PNG 额外生成 `*.import` 附属文件，打包前应删除，只保留这 9 个发布文件。
- 导出成功后仍应用 `tests/README.md` 的检查跑一遍；改动 UI 文案后先跑 GUI 冒烟，确认没有新增缺字（见文末“字体注意”）。

## 2. 服务器现状

- SSH 工具别名：`yuxin`（root@111.229.10.169，OpenCloudOS 9.4）。
- Nginx 1.26.3（宝塔编译版）：`/www/server/nginx/sbin/nginx`，配置 `/www/server/nginx/conf/nginx.conf`，站点 vhost：
  `/www/server/panel/vhost/nginx/html_111.229.10.169.conf`（`server_name wujiansy.top www.wujiansy.top;`，原站点根 `/www/wwwroot/nestjs-admin-web`）。
- 同域已有 `/blog/` 等站点与反代，**不要改它们的 location**，只新增 `/roguelike/`。
- 首次部署时 vhost 备份为：
  `/www/server/panel/vhost/nginx/html_111.229.10.169.conf.bak-roguelike-20261230-1740`。
- 游戏目录（独立于原站点）：

  ```text
  /www/wwwroot/roguelike-site/
  ├── releases/
  │   ├── 20261230-1740/          # 首版（保留用于回滚）
  │   ├── 20261230-1748/          # 保留用于回滚
  │   ├── 20261230-2148/          # 保留用于回滚：12 分钟长局 / 进化与幸运 / 局外成长 / 三 Boss 独立素材
│   ├── 20261231-1311/          # 保留用于回滚：平衡性调整 + 五段式难度曲线 + 手机触屏 / 横屏适配
│   ├── 20261231-1747/          # 保留用于回滚：国风×EDM 配乐（古筝/古琴/竹笛 + 128 BPM 鼓组）
│   ├── 20261231-2211/          # 保留用于回滚：战斗性能优化 + Web 配乐/音效修复
│   ├── 20261231-2314/          # 保留用于回滚：30 分钟长局 / 远程怪与弹幕上限 / AI 茅草屋 / AI 木桥 / 动态河流
│   ├── 20270101-1835/          # 当前生效：手机性能优化（屏外裁剪 / 伤害数字合批 / 特效限流 / 分离预算）+ 赤炉机坊六种新怪
│   └── <新时间戳>/              # 后续版本，每次新建一个目录
└── roguelike -> releases/20270101-1835   # 生效版本（符号链接）
  ```

  Nginx 的 `root` 是 `/www/wwwroot/roguelike-site`，所以 URL `/roguelike/` 实际映射到 `roguelike-site/roguelike/`。切换版本只需原子替换符号链接，不替换整个目录，旧版本保留用于回滚。

- vhost 中新增的片段（在 `location / {` 之前）：

  ```nginx
  # roguelike (managed by DSH deploy)
  location = /roguelike { return 301 /roguelike/; }
  location ^~ /roguelike/ {
      root /www/wwwroot/roguelike-site;
      try_files $uri $uri/ =404;
      add_header Cache-Control "no-cache";
      gzip on;
      gzip_types application/wasm application/javascript text/css application/json image/svg+xml application/octet-stream;
      gzip_comp_level 5;
      gzip_vary on;
  }
  ```

  - `application/wasm` 来自 Nginx 自带 `mime.types`，`index.wasm` 必须以此 MIME 返回；
  - `Cache-Control: no-cache` 让 `index.html` / `index.pck` / `index.wasm` 每次向服务器校验，避免新旧版本混用；
  - 额外把 `application/wasm`、`application/octet-stream`（PCK）纳入该 location 的 gzip；gzip 对网页版首包大小很关键。

## 3. 发布新版本（静态资源更新，不需要 reload Nginx）

在项目根目录执行，`<TAG>` 用新的时间戳（例如 `20261230-1800`）：

```bash
# 1) 重新导出到 build/web 后，打包并上传
tar -C build/web -czf /tmp/roguelike-web-<TAG>.tar.gz .
scp /tmp/roguelike-web-<TAG>.tar.gz yuxin@111.229.10.169:/tmp/roguelike-web-<TAG>.tar.gz
```

```bash
# 2) 在服务器上解压到全新 release、校验内容、切换符号链接
ssh yuxin@111.229.10.169 'bash -s' -- <TAG> <<'REMOTE'
set -euo pipefail
TAG="$1"
SITE=/www/wwwroot/roguelike-site
REL="$SITE/releases/$TAG"
[ ! -e "$REL" ] || { echo "release exists: $REL"; exit 1; }
mkdir -p "$REL"
tar -xzf "/tmp/roguelike-web-$TAG.tar.gz" -C "$REL"
# 可选但推荐：上传时把 `sha256sum` 清单放到同一 release 或 /tmp 后在 $REL 里 `sha256sum -c`。
chmod -R a+rX "$REL"
ln -sfn "releases/$TAG" "$SITE/roguelike.next"
mv -Tf "$SITE/roguelike.next" "$SITE/roguelike"
ls -ld "$SITE/roguelike"
REMOTE
```

macOS 的 `tar` 会写入 `com.apple.provenance` 扩展属性，Linux 解压时会打印 `Ignoring unknown extended header keyword`，不影响文件内容；介意可用 `COPYFILE_DISABLE=1 tar ...` 打包。

回滚到旧版本（无需 reload）：

```bash
ln -sfn releases/<旧TAG> /www/wwwroot/roguelike-site/roguelike.next
mv -Tf /www/wwwroot/roguelike-site/roguelike.next /www/wwwroot/roguelike-site/roguelike
```

## 4. 首次配置或修改 Nginx 时

1. 备份：`cp -a /www/server/panel/vhost/nginx/html_111.229.10.169.conf /www/server/panel/vhost/nginx/html_111.229.10.169.conf.bak-<tag>`。
2. 只在 `location / {` 之前插入上面的 `# roguelike` 片段；用脚本断言锚点唯一，不碰其它 location。
3. 校验并重载：

   ```bash
   /www/server/nginx/sbin/nginx -t && /www/server/nginx/sbin/nginx -s reload
   ```

   `nginx -t` 不通过时立即从备份恢复并停止，不要 reload。
4. 每次动完 Nginx 都回归验证原站点：`/`（200）、`/blog/`（200）、`/api/` 原有行为不变。

## 5. 上线验证清单

```bash
# 不带斜杠应 301 到带斜杠地址
curl -sSI https://wujiansy.top/roguelike | grep -Ei 'HTTP/|location:'

# HTML 200 + no-cache；WASM 为 application/wasm，且接受 gzip
curl -sSI https://wujiansy.top/roguelike/ | grep -Ei 'HTTP/|content-type|cache-control'
curl -sSI -H 'Accept-Encoding: gzip' https://wujiansy.top/roguelike/index.wasm | grep -Ei 'HTTP/|content-type|content-encoding|vary'

# 下载后校验 SHA-256（--compressed 才会走 gzip 传输；curl 自动解压）
curl -sS --compressed -o /tmp/index.wasm https://wujiansy.top/roguelike/index.wasm
sha256sum /tmp/index.wasm          # 应与本机 build/web/index.wasm 一致
```

浏览器端（本项目按全局约定使用 ego-browser）至少走一遍：加载页出现进度并自动进入主菜单 → 点击「踏入长夜」→ 开场 → 进入对局、自动出招、敌人出现 → `ESC` 暂停 / 恢复。本次实测为 Chromium（ego lite）：加载页从 1% 走到 100% 后自动进入主菜单；开局、出招、受击 HUD、暂停面板均正常。

### 加载耗时参考

在本次验证网络上，通过 Nginx gzip 实际传输量约为：`index.wasm` 9.68 MB、`index.pck` 10.72 MB、`index.js` 等其余资源约 1 MB；实测下载速度约 350 KB/s，首次冷加载约 **61 秒**（进度条可见），之后命中浏览器缓存再次进入明显更快。若想进一步缩短首包：换更快的线路或 CDN，并可精简 PCK 中未被引用的字体/资源后重新导出。

## 6. 字体注意（改 UI 文案前必读）

站酷小薇（`ZCOOLXiaoWei-Regular.ttf`，正文/主题默认字体）的 `回`（U+56DE）字形有缺陷：会被渲染成一个实心方块。为避免玩家看到“豆腐块”：

- 正文文案避免使用“回”字，改用“恢复”“长春诀”（心法 `breath` 的显示名）等；
- 不要在正文中放 `·`（U+00B7）、`›`、`↑`/`↓`/`→` 等字体缺失字符：分隔符统一用 `•`（U+2022），方向提示用 `W / S` 或文字；
- 按钮/标题使用马善政字体，不受 `回` 字缺陷影响；
- 新增或修改文案后，可打开 `tests/gui_smoke.gd` 重跑并检查 `flow_*.png`，或在浏览器实测对应界面。

这些约定已在当前源码中落实：`•` 替换了正文与标题中的 `·`，升级/暂停提示改为 `W / S 选择`、`第 N 重 升至 第 M 重`，“回复”改为“恢复”，“回春诀”改名为“长春诀”。

## 7. 已验证记录（2026-12-30 21:48，版本 `20261230-2148`）

- 本地导出：Godot 4.8.stable Web 预设，exit 0，导出日志无 ERROR / WARNING；清理 Godot 自动生成的 `*.import` 附属文件后共 9 个文件，未压缩 43,608,013 字节，tar.gz 20.66 MB。
- 线上 `https://wujiansy.top/roguelike/`（`20261230-2148`）：301 跳转正确；HTML 200 + `Cache-Control: no-cache`；WASM `application/wasm` + `gzip` + `Vary: Accept-Encoding`；PCK gzip 生效；全部 9 个文件下载后 SHA-256 与本机发布清单一致（`index.html` = `1456d0a1…`，`index.pck` = `927556f7…`，`index.wasm` = `ff9a6dd1…`）。加载页文案已同步为「走过十二分钟长夜」与「约 44 MB 资源」。
- 浏览器冒烟：Chrome headless（`--headless=new` + SwiftShader）冷加载线上版本，约 71.3 秒后 `#loader` 被移除、`canvas` 存在，WASM 启动成功。
- 原站点回归：`/` 200，`/blog/` 200，`/api/` 保持原有 404 JSON 行为；vhost 未改动。
- 本地质量门（本轮提交 `0b3f25a`）：升级/进化测试 33/0、局外成长测试 49/0、音频池与配乐测试失败 0、音频集成 64/0；整局模拟通关（`elapsed=720.02`、`kills=5204`、`level=37`、`coins=5413` 且已持久化）；GUI 冒烟 `FLOW_FAILURES=0`；菜单/局外流程 189/0；视觉截图 8 张；冷启动 exit 0。
- 回滚：`ln -sfn releases/20261230-1748 .../roguelike.next && mv -Tf .../roguelike.next .../roguelike` 即可回到上一线上版本（1740 为首版）。

## 8. 触屏 / 移动端适配（2026-12-31）

**范围**：Web 导出（`web/shell.html` 自定义壳 + 运行时脚本）；原生 Android / iOS 工程未构建。本版已上线为 `20261231-1311`（2026-12-31 13:11，见第 9 节），本地 `build/web/` 已按以下实现重新导出并验证。

### 8.1 宿主页与竖屏处理（`web/shell.html`）

- 自定义壳改为「宿主页 + 同源 iframe」：宿主页自身只保留背景、加载进度与竖屏提示；游戏本体在 `<iframe id="game-frame">` 中加载 `index.html?frame=1`。这样 Godot 引擎看到的 `window.innerWidth / innerHeight` 始终是横屏视口，`OS.get_window_size()`、Canvas 尺寸与触控坐标映射都不会受竖握影响（此前直接在顶层文档里旋转 Canvas 会导致引擎拿到竖屏尺寸、窗口被裁切）。
- 触屏判定：宿主页按 `pointer: coarse`、移动设备 UA（Android / iPhone / iPad / iPod / Mobile / HarmonyOS…）、或 `hover: none` 且 `maxTouchPoints > 0` 判定，并把结果经 `MINGYUE_IS_TOUCH` 交给 `TouchMode`；带触摸屏但仍有鼠标 / 键盘的桌面保持键盘提示；`TouchMode` 另有 `MINGYUE_TOUCH=1/0` 环境覆盖（仅用于测试）。是触屏且 `innerHeight > innerWidth` 即竖握：给 `<body>` 加 `portrait-touch`，把 iframe 舞台固定为 `innerHeight × innerWidth` 并绕左上角旋转 90°（`transform: rotate(90deg)`），按横屏布局呈现；同时显示提示卡：

  > **请横屏游玩**
  > 将手机横置，即可继续夜行
  > 画面已按横屏布局呈现

  提示层（`#rotate-hint`）在竖屏时覆盖整个视口并拦截触摸，防止误点被旋转的游戏；转为横屏（`orientationchange` / `resize`，带 120ms 防抖与 400ms 补布局）后隐藏提示、取消旋转。
- 宿主页通过 `postMessage` 把 `{type:'mingyue-host-state', touch, portrait}` 同步给 iframe（写入 `window.MINGYUE_IS_TOUCH` / `window.MINGYUE_IS_PORTRAIT`）；iframe 侧为 `window.MingyueFrame`，宿主页为 `window.MingyueMobileHost` / `window.MingyueMobile`。游戏帧启动完成后上报 `ready`，宿主页隐藏加载页。桌面端不旋转、不显示提示、不加 `touch-device` 类。
- 桌面键盘焦点：Godot 的键盘监听挂在 canvas 上，iframe 取得焦点后宿主页会再发 `{type:'mingyue-focus'}` 让帧内 `canvas.focus()`，保证桌面键盘无需先点击画面即可用。
- `web/shell.html` 全部逻辑内联，**无需额外构建步骤**；重新导出 Web 即包含。

### 8.2 运行时（`scripts/autoload/touch_mode.gd`、`scripts/game/touch_controls.gd`、`game.gd`）

- `TouchMode` 自动加载：`is_touch()` 在非 Web 平台用 `DisplayServer.is_touchscreen_available()`；Web 上优先读宿主页写入的 `window.MINGYUE_IS_TOUCH`，否则用与宿主页相同的浏览器特性判定；`is_web_portrait()` 优先读宿主页状态（`window.parent.MingyueMobileHost.isPortrait()`），其次 `MINGYUE_IS_PORTRAIT`，最后 `innerHeight > innerWidth`。全部提示文案由 `hint_move / hint_ult / hint_pause / hint_gameplay / hint_menu / hint_levelup / hint_pause_footer / hint_dialogue / hint_close_overlay` 按设备返回两套文本，桌面保持原键盘文案。
- `TouchControls`（`CanvasLayer`，触屏时创建）：左下虚拟摇杆（中心 `152,560`，半径 86、抓取半径 156、行程 68、旋钮半径 34；按下 / 拖动向 `move_forward/backward/left/right` 输入动作注入强度）、右下圆形「孤月斩 / 绝技」按钮（`1134,572`，半径 82、触摸命中半径 100；未就绪显示「蓄势 N%」，满能量高亮，冷却显示「余韵 N 秒」）、右上「心绪」（矩形 `1048,132,100,44`）与「暂歇」（`1156,132,100,44`）两个小圆钮。均避开顶部状态 / 倒计时 / 斩敌灵钱、底部兵器栏与小地图；只在 `RUNNING` 状态显示并拦截触摸，暂停 / 对话 / 升级 / 结算时隐藏（对话面板自带触屏「继续 / 合上心绪」按钮，暂停与升级卡片可直接点按）。支持多点触控（摇杆与按钮同时按），隐藏时释放仍按住的摇杆动作。桌面模式不创建 / 不显示、不响应触摸。
- `game.gd`：HUD 底部操作提示、大招条、对话、暂停、结算与升级提示等文案经 `TouchMode.hint()` 生成（桌面原键盘文案不变）；轮询 `is_web_portrait()`：对局 RUNNING 中转为竖握 → 记录 `_portrait_paused` 并自动 `_pause_game()` 显示暂停面板；转回横握 → 若仍为暂停且由竖握触发则自动 `_resume_game()`。手动暂停不受影响。主菜单与教程中的按键提示同样经 `TouchMode.hint()` 切换。

### 8.3 本地导出与浏览器验证

```bash
# 重新导出（含新 shell）
HOME=/tmp/godot_web_home .dev_scripts/godot48/Godot.app/Contents/MacOS/Godot \
  --headless --path . --export-release "Web" build/web/index.html
# 本地静态服务
python3 -m http.server 8765 -d build/web
```

用项目约定的 ego-browser + CDP 在 Chromium 中验证（2026-12-31）：

- **桌面** 1908×934（无触屏模拟）：宿主页 `host-mode game-ready`、不显示竖屏提示、无 `touch-device` 类；iframe 视口 1908×934；就绪后焦点在帧内 canvas，直接按 `Enter` 可开始对局，HUD 底部仍显示键盘提示（`WASD / 方向键 移动 • 空格 孤月斩 • E 心绪 • ESC / P 暂停`）。
- **手机竖屏** 390×844（触屏模拟 5 点，DPR 3）：宿主页 `portrait-touch`，提示卡显示「请横屏游玩 / 将手机横置，即可继续夜行 / 画面已按横屏布局呈现」，iframe 内为 844×390 横屏布局并旋转呈现；提示层 `elementFromPoint` 命中提示而非游戏，拦截误触；加载页在就绪后移除。
- **手机横屏** 844×390：提示隐藏、无旋转；开始对局后左下摇杆拖动使角色移动，点「心绪」打开对话并出现触屏「继续 / 合上心绪」按钮；点「暂歇」弹出暂停面板、点「继续前行」恢复；点「孤月斩 / 绝技」未蓄满时按钮高亮并显示「蓄势 N%」（满能量实际释放、多点触控、升级卡片点选与对话按钮由 `tests/test_touch_adaptation.gd` 的 headless 触屏回归覆盖）。由横转竖时对局自动暂歇并显示提示，再转回横屏自动恢复；手动暂停保持暂停。
- 无窗口回归（headless）：`MINGYUE_TOUCH=1` 的 `tests/test_touch_adaptation.gd` 63 PASS / 0 FAIL，`MINGYUE_TOUCH=0` 37 PASS / 0 FAIL；`test_progression_fusion` 45/0、`test_meta_progression` 49/0、`test_audio_director` failures=0、`test_audio_integration` 64/0、`gui_smoke` `FLOW_FAILURES=0`、`menu_meta_flow` `MENU_FLOW_FAILURES=0`、`sim_full_run` 通关（720.02s、kills=8597、level=42、coins=549）均通过。

**边界**：仅在 Chromium 桌面与手机模拟（DevTools 触屏 / 设备尺寸）中验证，未在 iOS Safari / Android 真机实测；未处理刘海 / 灵动岛 / 圆角屏安全区（横屏时按钮贴近但未越出逻辑 1280×720 画布）；原生 Android / iOS 导出未构建；手柄未测；线上站点已于 2026-12-31 13:11 发布为 `20261231-1311`。

## 9. 线上发布记录（2026-12-31 13:11，版本 `20261231-1311`）

- 包含：平衡性调整与五段式难度曲线（提交 `097204e`）+ 手机触屏 / 横屏适配（提交 `30f0a39`，`web/shell.html`、`TouchMode`、`TouchControls`、`game.gd` 等）。
- 发布：`COPYFILE_DISABLE=1 tar -C build/web -czf /tmp/roguelike-web-20261231-1311.tar.gz .`（20,707,361 字节）连同 `shasum -a 256` 清单上传到服务器 `/tmp/`；解压至 `/www/wwwroot/roguelike-site/releases/20261231-1311`（9 个文件，无 `*.import`），逐个 `sha256sum -c` 全部 OK，`chmod -R a+rX`，再 `ln -sfn releases/20261231-1311 roguelike.next && mv -Tf roguelike.next roguelike` 原子切换。未改动 Nginx 配置。
- 线上校验（`https://wujiansy.top/roguelike/`）：`/roguelike` 301 → `/roguelike/`；HTML 200 + `Cache-Control: no-cache`；WASM `application/wasm` + `gzip` + `Vary: Accept-Encoding`。下载后 SHA-256 与本机发布清单一致：`index.html` = `dbb80083…`、`index.pck` = `199d7a18…`、`index.wasm` = `ff9a6dd1…`（与上版相同，仅脚本改动）、`index.js` = `c430d0e8…`；线上 `index.html` 已含新壳标记 `mingyue-focus` 与「请横屏游玩」文案。原站点 `/` 200、`/blog/` 200 正常。
- 浏览器冒烟（ego-browser Chromium，桌面视口 1908×991）：约 73.9 秒进入 `game-ready`；宿主页 `host-mode game-ready`，`iframe src=https://wujiansy.top/roguelike/?frame=1`，帧内 canvas 存在，`MINGYUE_IS_TOUCH=false`、`MINGYUE_IS_PORTRAIT=false`、帧视口 1908×991；主菜单渲染正常，底部显示原键盘提示。
- 回滚到上一线上版本：`ln -sfn releases/20261230-2148 /www/wwwroot/roguelike-site/roguelike.next && mv -Tf /www/wwwroot/roguelike-site/roguelike.next /www/wwwroot/roguelike-site/roguelike`（无需 reload Nginx）。

## 10. 线上发布记录（2026-12-31 17:48，版本 `20261231-1747`）

- 包含：国风×EDM 配乐重做（提交 `5ccedb8`：128 BPM / D 羽调式 / 30 秒无缝循环，古筝 / 古琴 / 竹笛 / 洞箫 + EDM 鼓组、滚动贝斯与合成器主奏）。
- 发布：`COPYFILE_DISABLE=1 tar -C build/web -czf /tmp/roguelike-web-20261231-1747.tar.gz .`（28,317,269 字节，9 个文件，未压缩 51,351,978 字节）连同 `shasum -a 256` 清单上传服务器 `/tmp/`；解压至 `/www/wwwroot/roguelike-site/releases/20261231-1747`，逐个 `sha256sum -c` 全部 OK，`chmod -R a+rX` 后原子切换符号链接。Nginx 配置未改动。
- 线上校验（`https://wujiansy.top/roguelike/`）：`/roguelike` 301 → `/roguelike/`；HTML 200 + `Cache-Control: no-cache`；WASM `application/wasm` + `gzip` + `Vary: Accept-Encoding`；PCK `gzip` 生效。9 个文件下载后 SHA-256 与本机清单全部一致：`index.pck` = `3d716baa…`、`index.html` = `a7d7e671…`、`index.js` = `c430d0e8…`、`index.wasm` = `ff9a6dd1…`；线上 PCK 内含新配乐脚本 `res://scripts/audio/audio_music_library.gd`。原站点 `/` 200、`/blog/` 200、`/api/` 保持 404 JSON。
- 浏览器冒烟（ego-browser Chromium，桌面视口 1908×934）：宿主页 `host-mode game-ready`、加载遮罩 `#loader` 已移除，iframe 源 `https://wujiansy.top/roguelike/?frame=1`，帧内 canvas 存在，`MINGYUE_IS_TOUCH=false`、`MINGYUE_IS_PORTRAIT=false`，主菜单渲染正常。
- 回滚到上一线上版本：`ln -sfn releases/20261231-1311 /www/wwwroot/roguelike-site/roguelike.next && mv -Tf /www/wwwroot/roguelike-site/roguelike.next /www/wwwroot/roguelike-site/roguelike`（无需 reload Nginx）。

## 11. 线上发布记录（2026-12-31 22:11，版本 `20261231-2211`）

- 包含：提交 `ab171bc`（战斗性能优化：敌人空间网格、投射物/障碍物宽相位剪枝、缓存美术资源与 UI 样式、减少每帧 HUD / 控件刷新，`allow_hidpi=false` 与画布 `image-rendering: pixelated`；Web 配乐与音效修复：无多线程构建音乐起播修复、网页端「点击进入长夜」首次手势门解锁 AudioContext、Web 音频播放类型改为 Stream）。
- 发布：Godot 4.8.stable 本地导出到 `build/web/`，清理 3 个自动生成的 `*.import` 后为 9 个文件、51,376,685 字节；`tar -C build/web -czf` 产包 28,331,852 字节（SHA-256 `16bd950e…`），连同 `sha256` 清单上传服务器 `/tmp/`。解压至 `/www/wwwroot/roguelike-site/releases/20261231-2211`，`sha256sum -c` 逐个 OK，`chmod -R a+rX` 后原子切换符号链接。Nginx 配置未改动。
- 线上校验（`https://wujiansy.top/roguelike/`）：`/roguelike` 301 → `/roguelike/`；HTML 200 + `Cache-Control: no-cache`；WASM `application/wasm` + `gzip` + `Vary: Accept-Encoding`；PCK `gzip` 生效。9 个文件下载后 SHA-256 与本机发布文件夹全部一致：`index.pck` = `4d05be46…`、`index.html` = `7e4f6a8f…`、`index.js` = `c430d0e8…`、`index.wasm` = `ff9a6dd1…`。原站点 `/` 200、`/blog/` 200、`/api/` 保持 404 JSON。
- 浏览器实测（无头 Chrome，桌面 1280×800，`--mute-audio`，禁用缓存冷加载约 93.5 秒）：宿主页 `host-mode game-ready`，iframe canvas 1258×702；点击前 `AudioContext` 为 `suspended`、主输出 RMS 为 0；真实鼠标点击后 `AudioContext` 变为 `running`，幕门淡出显示主菜单，之后约 5.5 秒内三个采样窗平均 RMS 为 `0.057 / 0.051 / 0.053`、最大 RMS `0.072 / 0.073 / 0.075`、峰值 `0.27–0.30`，控制台异常 0。探针浏览器已关闭，无残留进程。
- 回滚到上一线上版本：`ln -sfn releases/20261231-1747 /www/wwwroot/roguelike-site/roguelike.next && mv -Tf /www/wwwroot/roguelike-site/roguelike.next /www/wwwroot/roguelike-site/roguelike`（无需 reload Nginx）。

## 12. 线上发布记录（2026-12-31 23:15，版本 `20261231-2314`）

- 包含：30 分钟长局与五阶段波次 / 血潮 / 雾起 / 精英 / Boss 重排（Boss 07:00 / 16:00 / 27:00，30:00 判定）；后期远程怪权重压低、敌方弹幕上限 `min(24, 10 + floor(elapsed/125))`；竹影血夜 AI 像素茅草屋三套暖窗配色 + 整栋实体箱体碰撞；AI 青石木桥 + 程序化动态河面与河岸，河流不可涉水、仅桥可通行（沿河每 640 像素一座），刷怪点对齐玩家所在河岸；加载壳文案同步为「三十分钟长夜」与资源大小；新增 `tests/test_environment_features.gd` 27/0 及相应文档。
- 发布：Godot 4.8.stable 本地导出到 `build/web/`，9 个文件、52,332,725 字节（无 `*.import`）；`tar -C build/web -czf` 产包 29,279,420 字节（SHA-256 `fcb0f88b…`），连同 `sha256` 清单上传服务器 `/tmp/`。解压至 `/www/wwwroot/roguelike-site/releases/20261231-2314`，`sha256sum -c` 9 个文件全部 OK，`chmod -R a+rX` 后原子切换符号链接。Nginx 配置未改动。
- 线上校验（`https://wujiansy.top/roguelike/`）：`/roguelike` 301 → `/roguelike/`；HTML 200 + `Cache-Control: no-cache`；WASM `application/wasm` + `gzip` + `Vary: Accept-Encoding`；PCK `gzip` 生效。9 个文件下载后 SHA-256 与本机发布文件夹全部一致：`index.pck` = `80d1c133…`、`index.html` = `f9546cd2…`、`index.js` = `c430d0e8…`、`index.wasm` = `ff9a6dd1…`；线上 HTML 已包含「三十分钟长夜」新文案。原站点 `/` 200、`/blog/` 200、`/api/` 保持 404。
- 浏览器实测（无头 Chrome，桌面 1280×800，SwiftShader，`--mute-audio`，冷加载约 95.8 秒）：宿主页 `host-mode game-ready`，iframe canvas 1258×702；真实鼠标点击后加载遮罩移除、进入主菜单；再按 Enter 进入对局，截图确认顶部倒计时为 `29:58`，场景中可见 AI 屋舍、青蓝动态河面、青石木桥与河岸；控制台无脚本异常或资源加载错误（仅有 `allowfullscreen` 属性提示与 SwiftShader `ReadPixels` 性能警告）。探针浏览器已关闭。
- 回滚到上一线上版本：`ln -sfn releases/20261231-2211 /www/wwwroot/roguelike-site/roguelike.next && mv -Tf /www/wwwroot/roguelike-site/roguelike.next /www/wwwroot/roguelike-site/roguelike`（无需 reload Nginx）。

## 13. 线上发布记录（2027-01-01 18:35，版本 `20270101-1835`）

- 包含：手机端性能优化（屏外敌人 / 拾取物停渲染并暂停动画、伤害数字同帧合批与上限、命中特效令牌桶、敌人分离帧预算、HUD 10Hz 刷新）与赤炉机坊六种新怪（巡查机兵 / 猎杀仿生人 / 电弧织机 / 缝合壁垒 / 熔岩猎犬 / 熔岩喷吐者）。该版本发布后一直在线生效，本轮发布前 `build/web/` 的 9 个文件与服务器 `releases/20270101-1835/` 完全一致（`index.pck` 19,993,544 字节，SHA-256 `036bf0b3…`）。
- 回滚（从 `20270101-2141` 回退）：`ln -sfn releases/20270101-1835 /www/wwwroot/roguelike-site/roguelike.next && mv -Tf /www/wwwroot/roguelike-site/roguelike.next /www/wwwroot/roguelike-site/roguelike`（无需 reload Nginx）。

## 14. 线上发布记录（2027-01-01 21:41，版本 `20270101-2141`）

- 包含：两张地图的 AI 生图素材接入（竹影血夜土路 `road_bamboo.png`、赤炉机坊钢板地面 `floor_foundry.png`；岩石、竹箱 / 铁箱、木桶 / 铁桶、机关、招募石碑共 9 种可破坏物 / 摆件透明抠图），以及配套的土路沿弯道 UV 铺贴、机坊地面无缝平铺、`obstacle.gd` 贴图缓存、verify_art 环境覆盖校验、`tests/capture_map_art.gd` 与回归断言。线上旧版 `20270101-1835` 的其余内容全部保留。
- 构建方式：`/tmp/godot_web_home/Library/Application Support/Godot/export_templates/4.8.stable/` 当时为空（无 Web 导出模板），因此没有重新导出 WASM / JS / HTML，而是用同一 Godot 4.8.stable 执行 `HOME=/tmp/godot_web_home .dev_scripts/godot48/Godot.app/Contents/MacOS/Godot --headless --path . --export-pack "Web" build/web/index.pck` 仅重打项目包；引擎文件与上一版字节一致：`index.html` SHA-256 `a7d7e671…`、`index.js` `c430d0e8…`、`index.wasm` `ff9a6dd1…`，新 `index.pck` 20,290,472 字节、SHA-256 `c769e09a4f2e62afca947cc75ede2d41ab28a0d5c80ab8a012797b3a136ee203`。`build/web/` 清理 3 个自动生成的 `*.import` 后为 9 个文件、52,674,390 字节；`tar -C build/web -czf /tmp/roguelike-web-20270101-2141.tar.gz .` 产包 29,614,692 字节（SHA-256 `a5cb7a74d4b60da1d4a2e4865df1300ee7964a4089d913637c60e307757085fe`）。
- 发布：tar 包与 sha256 清单上传到服务器 `/tmp/`；解压至全新 `/www/wwwroot/roguelike-site/releases/20270101-2141/`（9 个文件，无 `*.import`），tar 包与解压后 9 个文件 `sha256sum -c` 全部 OK；清单存为 `releases/20270101-2141.sha256`，`chmod -R a+rX` 后 `ln -sfn releases/20270101-2141 roguelike.next && mv -Tf roguelike.next roguelike` 原子切换。Nginx 配置未改动。
- 线上校验（`https://wujiansy.top/roguelike/`）：`/roguelike` 301 → `/roguelike/`；HTML 200 + `Cache-Control: no-cache`；WASM `application/wasm` + `gzip` + `Vary: Accept-Encoding`；PCK `application/octet-stream` + `gzip` + `Vary: Accept-Encoding`。下载后 4 个关键文件 SHA-256 与本机发布清单一致：`index.html` `a7d7e671…`、`index.js` `c430d0e8…`、`index.wasm` `ff9a6dd1…`、`index.pck` `c769e09a…`。原站点 `/` 200、`/blog/` 200、`/api/` 404。
- 浏览器实测（ego-browser Chromium，桌面视口 1788×984）：本地 `python3 -m http.server 8765 -d /tmp/mg_web_new` 加载新 PCK，约 20 秒出现 `body.host-mode.game-ready`，加载遮罩消失后点击进入主菜单、按 Enter 进入竹影血夜，倒计时 `29:55`，截图确认 AI 土路沿弯道连续铺开，AI 岩石 / 竹箱 / 木桶 / 石碑 / 竹屋 / 木桥渲染正常、无白块。线上 `https://wujiansy.top/roguelike/?frame=1` 冷加载后显示「点击进入长夜」，点击并 Enter 后进入对局，倒计时 `29:54`，实机截图与本地一致（AI 土路、岩石、竹箱、木桶、石碑、竹屋与木桥均可见），截图存于 `docs/screenshots/map_art_online_2141.png`。`?frame=1` 在顶层打开时处于 `frame-mode`，`game-ready` 只通过 `postMessage` 通知父页，不会加到 `body`，判定就绪应看画布首屏。
- 回滚到上一线上版本：`ln -sfn releases/20270101-1835 /www/wwwroot/roguelike-site/roguelike.next && mv -Tf /www/wwwroot/roguelike-site/roguelike.next /www/wwwroot/roguelike-site/roguelike`（无需 reload Nginx）。

## 15. 线上发布记录（2027-01-01 22:00，版本 `20270101-2158`）

- 包含：竹影血夜土路从 AI 位图 `road_bamboo.png` 改回程序化绘制——新增 `scripts/game/road_layer.gd`（`RoadLayer` 着色器层，挂在 `arena_ground.gd` 的 `bamboo` 主题下、z=0，位于地面 z=-100 与河面 z=1 之间），沿 `_path_y` 弯道生成带状多边形，片元着色器按世界坐标 2px 网格绘制路沿起伏、踩实土带、干湿土斑、两条随路弯曲且断续的车辙、碎石与苔边，并随相机中心平移；无贴图、无弧长映射，弯道自然且不再出现横向条纹/拼缝。删除 `assets/art/ai_generated/environment/road_bamboo.png`（含 `.import`）与 `docs/art_sources/environment/road_bamboo_raw.jpg`，`tools/art/process_map_ai_art.py` 的 `TILES` 只保留 `floor_foundry`，`tools/art/verify_art.py` 现校验 **29 个覆盖文件**（14 张环境：1 张 256×256 机坊钢板 + 13 张透明摆件/可破坏物）；`tests/test_environment_features.gd` 更新为断言 `RoadLayer` 已挂载、材质为含 `road_cy` 的 `ShaderMaterial`、`environment/road_bamboo.png` 不再存在，并保留机坊地板与 9 种摆件贴图断言（**70 PASS / 0 FAIL**）；`test_stele_minimap.gd` 45 PASS / 0 FAIL；赤炉机坊钢板地面与全部 AI 摆件、竹屋、木桥保持不变。文档（README、tests/README、ART_PIPELINE、AI 目录 README）同步更新并新增截图 `docs/screenshots/map_art_online_2158.png`。
- 构建方式：Web 导出模板仍为空，沿用 Godot 4.8.stable 执行 `HOME=/tmp/godot_web_home .dev_scripts/godot48/Godot.app/Contents/MacOS/Godot --headless --path . --export-pack "Web" build/web/index.pck` 仅重打项目包；引擎文件与上一版字节一致：`index.html` SHA-256 `a7d7e671…`、`index.js` `c430d0e8…`、`index.wasm` `ff9a6dd1…`。新 `index.pck` **20,177,616 字节**、SHA-256 `9c6a5bc5a1711aba18cd1d566d22112e919ac0c792cc4cedb6239e4a856c8835`（PCK 内容含 `scripts/game/road_layer.gd` 编译后的 `.gdc` 与 `floor_foundry` 贴图，不含 `road_bamboo`）；清理 3 个自动生成的 `*.import` 后 `build/web/` 为 9 个文件、共 **52,561,534 字节**。干净 tar 包 `/tmp/roguelike-web-20270101-2158.tar.gz` **29,502,744 字节**、SHA-256 `321c62618acfd24d80e334e19e7ab2bed4eabc5bfd96d1b473c61f2da3c202fa`（打包时用 `COPYFILE_DISABLE=1 tar --no-mac-metadata`，避免带入 `._*` 资源叉文件）。
- 发布：tar 包与 sha256 清单上传到服务器 `/tmp/`，tar 包 `sha256sum -c` 通过；解压至全新 `/www/wwwroot/roguelike-site/releases/20270101-2158/`，清理 BSD tar 产生的 `._*` 附属文件后为 9 个文件、无 `*.import`，`sha256sum -c` 9 个文件全部 OK；清单存为 `releases/20270101-2158.sha256`，`chmod -R a+rX` 后 `ln -sfn releases/20270101-2158 roguelike.next && mv -Tf roguelike.next roguelike` 原子切换，`readlink /www/wwwroot/roguelike-site/roguelike` 指向 `releases/20270101-2158`。Nginx 配置未改动。
- 线上校验（`https://wujiansy.top/roguelike/`）：`/roguelike` 301 → `/roguelike/`；HTML 200 + `Cache-Control: no-cache`；WASM `application/wasm` + `Vary: Accept-Encoding` + `Cache-Control: no-cache`；PCK `application/octet-stream` + `Vary: Accept-Encoding` + `Cache-Control: no-cache`；带 `Accept-Encoding: gzip` 请求时 WASM 与 PCK 均 `Content-Encoding: gzip`。在线下载校验 SHA-256 与本机一致：`index.html` `a7d7e671…`、`index.js` `c430d0e8…`、`index.wasm` `ff9a6dd1…`、`index.pck` `9c6a5bc5…`。原站点 `/` 200、`/blog/` 200、`/api/` 404。
- 浏览器实测（ego-browser Chromium，桌面视口 1788×984）：本地 `python3 -m http.server 8765 -d build/web` 加载新 PCK，`body.host-mode game-ready` 后点击进入主菜单、按 Enter 进入竹影血夜，倒计时 `29:58`，场景中程序化土路顺弯道铺开并带双车辙，AI 岩石 / 竹箱 / 木桶 / 石碑 / 竹屋 / 木桥显示正常。线上 `https://wujiansy.top/roguelike/?v=2158` 等待 `body.host-mode game-ready` 后点击并 Enter 进入对局，倒计时 `29:57`，新土路与 AI 环境素材渲染与本地一致、无白块/洋红边，实机截图存于 `docs/screenshots/map_art_online_2158.png`（1788×984，430,874 字节）。
- 回滚到上一线上版本（`20270101-2141`）：`ln -sfn releases/20270101-2141 /www/wwwroot/roguelike-site/roguelike.next && mv -Tf /www/wwwroot/roguelike-site/roguelike.next /www/wwwroot/roguelike-site/roguelike`（无需 reload Nginx）。

## 16. 线上发布记录（2027-01-01 22:19，版本 `20270101-2218`）

- 包含：竹影血夜土路与木桥对位修复（提交见仓库最新 `git log`，基线 `bc40774`）。根因：主桥跨度为横向矩形 `x∈[cx-150, cx+150]`、桥心 `by=92.9`，而原土路路心线在桥左端 `x=cx-150` 处高约 27px、右端高约 14px，且路面半宽 50 / 可见路沿半宽约 40 与桥半高 40 不一致，路面斜穿桥头停在桥面上沿。改法：`scripts/game/game_data.gd` 新增 `ROAD_BRIDGE_FADE = 360.0`、`road_base_y(x)`、`road_bridge_cx()`、`road_y(x)`——主桥范围 `|x-cx|<=150` 内路心恒等于 `BRIDGE_ANCHOR_Y=92.9`，范围外 360px（`150..510`）以 `smoothstep` 平滑接回原正弦弯道；`scripts/game/road_layer.gd` 着色器新增 `uniform vec4 u_bridge = vec4(cx, by, 150, 510)` 并按同一混合计算路心，多边形使用 `GameData.road_y`；`scripts/game/arena_ground.gd::_path_y` 统一调用 `GameData.road_y`。`tests/test_environment_features.gd` 新增 4 条桥路对齐断言，**74 PASS / 0 FAIL**；`test_progression_fusion.gd` 49 PASS / 0 FAIL；`test_stele_minimap.gd` 用隔离存档重跑 45 PASS / 0 FAIL；`tools/art/verify_art.py` 29 个覆盖文件全部通过。真实窗口重采集 `tests/shots/map_bamboo_night.png`（1280×720，333,437 字节），确认土路从桥正中进入、路沿与桥面齐平；AI 岩石 / 箱子 / 木桶 / 机关 / 石碑 / 竹屋 / 木桥与机坊钢板素材均保留。
- 构建方式：Web 导出模板仍为空，沿用 Godot 4.8.stable 执行 `HOME=/tmp/godot_web_home .dev_scripts/godot48/Godot.app/Contents/MacOS/Godot --headless --path . --export-pack "Web" build/web/index.pck` 仅重打项目包；引擎文件与上一版字节一致：`index.html` SHA-256 `a7d7e671…`、`index.js` `c430d0e8…`、`index.wasm` `ff9a6dd1…`。新 `index.pck` **20,178,032 字节**、SHA-256 `b078173af5e866b25e0f8827c24506d4b516c0c8efb76f665875f94bc5e72bae`；清理 3 个自动生成的 `*.import` 后 `build/web/` 为 9 个文件、共 **52,561,950 字节**。干净 tar 包 `/tmp/roguelike-web-20270101-2218.tar.gz` **29,503,242 字节**、SHA-256 `74eb54f0c5408989817eebe5091bf28b399519b3b22ac19f5764d43b44b94880`（`COPYFILE_DISABLE=1 tar --no-mac-metadata -C build/web -czf ... .`）。
- 发布：tar 包与 sha256 清单上传到服务器 `/tmp/`；解压至全新 `/www/wwwroot/roguelike-site/releases/20270101-2218/`（9 个文件，无 `*.import`、无 `._*`），tar 包与 9 个文件 `sha256sum -c` 全部 OK；清单存为 `releases/20270101-2218.sha256`，`chmod -R a+rX` 后 `ln -sfn releases/20270101-2218 roguelike.next && mv -Tf roguelike.next roguelike` 原子切换，`readlink` 指向 `releases/20270101-2218`。Nginx 配置未改动。
- 线上校验（`https://wujiansy.top/roguelike/`）：`/roguelike` 301 → `/roguelike/`；HTML 200 + `Cache-Control: no-cache`；WASM `application/wasm` + `Vary: Accept-Encoding` + `Cache-Control: no-cache`；PCK `application/octet-stream` + `Vary: Accept-Encoding` + `Cache-Control: no-cache`；带 `Accept-Encoding: gzip` 请求时 WASM 与 PCK 均 `Content-Encoding: gzip`。在线下载 `index.pck` SHA-256 与本机一致 `b078173a…`；原站点 `/` 200、`/blog/` 200、`/api/` 404。
- 浏览器实测（ego-browser Chromium，桌面视口 1788×984）：线上 `https://wujiansy.top/roguelike/?v=2218` 等待 `body.host-mode game-ready` 后点击并 Enter 进入竹影血夜，倒计时 `29:56`；截图确认程序化土路从木桥正中接入、路沿与桥面上下缘齐平，AI 岩石 / 竹箱 / 木桶 / 石碑 / 竹屋 / 木桥显示正常、无白块/洋红边。截图存于 `docs/screenshots/map_art_online_2218.png`（1788×984 PNG，429,683 字节）。
- 回滚到上一线上版本（`20270101-2158`）：`ln -sfn releases/20270101-2158 /www/wwwroot/roguelike-site/roguelike.next && mv -Tf /www/wwwroot/roguelike-site/roguelike.next /www/wwwroot/roguelike-site/roguelike`（无需 reload Nginx）。

## 17. 线上发布记录（2027-01-01 22:35，版本 `20270101-2234`）

- 包含：小地图精简（`scripts/game/minimap.gd`）——移除 `bamboo_night` 雷达上的河道圆点与木桥横条绘制，移除 `obstacles` 循环里小屋方块、山石圆点、可破坏物（竹箱 / 铁箱 / 木桶 / 铁桶 / 机关）方块的点位绘制，循环只用于查找 `kind == "stele"` 的目标位置；保留玩家、敌人（普通 / 精英 / Boss）、石碑或掉落招募令的菱形指引 / 外沿方向箭头 / 「石碑名 · 方位」与「约 N 步」，以及「石碑已碎 / 招募令已得」提示。`tests/test_stele_minimap.gd` 新增 3 条断言（不引用河流 `RIVER_VISUAL_HALF` 与 `bridges_in_range`、不包含障碍 / 可破坏物点位绘制、保留石碑与「招募令」指引），**48 PASS / 0 FAIL**；`tests/test_environment_features.gd` **74 PASS / 0 FAIL**（隔离存档重跑）。真实窗口截图 `tests/shots/map_bamboo_night.png` 重新采集，游戏世界本体与 AI 环境素材未变。
- 构建方式：Web 导出模板仍为空，沿用 Godot 4.8.stable 执行 `HOME=/tmp/godot_web_home .dev_scripts/godot48/Godot.app/Contents/MacOS/Godot --headless --path . --export-pack "Web" build/web/index.pck` 仅重打项目包；引擎文件与上一版字节一致：`index.html` SHA-256 `a7d7e671…`、`index.js` `c430d0e8…`、`index.wasm` `ff9a6dd1…`。新 `index.pck` **20,176,912 字节**、SHA-256 `dc5991c3bb7f74d35283a343994c0525df8c6c78e8748f8a7bbd560179ebcfb3`；清理 3 个自动生成的 `*.import` 后 `build/web/` 为 9 个文件、共 **52,560,830 字节**。干净 tar 包 `/tmp/roguelike-web-20270101-2234.tar.gz` **29,502,089 字节**、SHA-256 `40f7b642d5042a49ec463eb92a23c59d28af1042aee6028b01b2589335c2931c`（`COPYFILE_DISABLE=1 tar --no-mac-metadata -C build/web -czf ... .`）。
- 发布：tar 包与 sha256 清单上传到服务器 `/tmp/`；解压至全新 `/www/wwwroot/roguelike-site/releases/20270101-2234/`（9 个文件，无 `*.import`、无 `._*`），tar 包与 9 个文件 `sha256sum -c` 全部 OK；清单存为 `releases/20270101-2234.sha256`，`chmod -R a+rX` 后 `ln -sfn releases/20270101-2234 roguelike.next && mv -Tf roguelike.next roguelike` 原子切换，`readlink` 指向 `releases/20270101-2234`。Nginx 配置未改动。
- 线上校验（`https://wujiansy.top/roguelike/`）：`/roguelike` 301 → `/roguelike/`；HTML 200 + `Cache-Control: no-cache`；WASM `application/wasm` + `Vary: Accept-Encoding` + `Cache-Control: no-cache`；PCK `application/octet-stream` + `Vary: Accept-Encoding` + `Cache-Control: no-cache`。在线下载 `index.pck` SHA-256 与本机一致 `dc5991c3…`；原站点 `/` 200、`/blog/` 200、`/api/` 404。
- 浏览器实测（ego-browser Chromium，桌面视口 1788×984）：线上 `https://wujiansy.top/roguelike/?v=2234` 等待 `body.host-mode game-ready` 后点击并 Enter 进入竹影血夜；截图确认右上角小地图只包含玩家白蓝点、8 个红色敌人点与金色石碑 / 招募令菱形指引，不再出现蓝色河道、木桥黄条、小屋 / 山石 / 箱桶等点位；主场景地图本体仍显示程序化土路、AI 岩石 / 竹箱 / 木桶 / 石碑 / 竹屋 / 木桥，无白块或缺失。截图存于 `docs/screenshots/map_art_online_2234.png`（1788×984 PNG，393,456 字节）。
- 回滚到上一线上版本（`20270101-2218`）：`ln -sfn releases/20270101-2218 /www/wwwroot/roguelike-site/roguelike.next && mv -Tf /www/wwwroot/roguelike-site/roguelike.next /www/wwwroot/roguelike-site/roguelike`（无需 reload Nginx）。

## 18. 线上发布记录（2027-01-01 23:48，版本 `20270101-2348`）

- 包含：对局 HUD 重排（`scripts/game/game.gd`、`scripts/game/player.gd`、`tests/test_hud_layout.gd`、`tests/test_touch_adaptation.gd`、`tests/visual_capture.gd`）——顶部新增全宽 14px 经验条 `XpBar`；左上原 372×104 状态面板改为 (12,18) 的「境界 / 福缘」紧凑徽章 `LevelBadge`；兵器 / 心法背包固定在 (12,54)、尺寸 304×76，兵器上排 34×34 图标、心法下排 24×24 图标并保留完整词条 tooltip，心法空态显示「尚未习得」；删除旧左上大血条与气血 / 修为数字，玩家脚下新增 `HpBarRoot → HealthBar`（46×7，抵消 1.5× 镜头缩放保持屏幕尺寸，按 >50% 绿 / >28% 琥珀 / 其余红变色，受击同步、倒地隐藏）；计时盒缩为 (430,18)、420×120 并下移 Boss 提示卡、提示条至 (340,130)、600×34，击杀面板 / 小地图 / 技能条 / 暂停按钮保留功能且无重叠；桌面与触屏左上背包同位置，对话期间背包收起；触屏 Boss 提示卡下移至 (22,178)。新增 `tests/test_hud_layout.gd`（桌面 56 PASS / 0 FAIL、触屏 59 PASS / 0 FAIL）；`test_touch_adaptation.gd` 更新为触屏 65 PASS / 0 FAIL、桌面 39 PASS / 0 FAIL；`test_environment_features.gd` 74/0、`test_stele_minimap.gd` 48/0、`test_progression_fusion.gd` 49/0；`tools/art/verify_art.py` 29 个覆盖文件全部通过。真实窗口 `tests/visual_capture.gd` 重采 8 张 `tests/shots/game_*.png`，人工确认 `game_hud`（6 兵器 + 6 心法、68% 气血）、`game_boss_0`、`game_dialogue`（背包收起）、`game_levelup_art`、`game_result` 无溢出 / 叠字；`docs/screenshots/gameplay.png` 已更新为新 HUD（取自 `tests/shots/game_hud.png`，327,025 字节），另存线上实机截图 `docs/screenshots/hud_online_2348.png`。
- 构建方式：Web 导出模板仍为空，沿用 Godot 4.8.stable 执行 `HOME=/tmp/godot_web_home .dev_scripts/godot48/Godot.app/Contents/MacOS/Godot --headless --path . --export-pack "Web" build/web/index.pck` 仅重打项目包；引擎文件与上一版字节一致：`index.html` SHA-256 `a7d7e67178edf47d7125f98cb60d04f6b16d5abb77567051d22d0ef969e1e1f4`、`index.js` `c430d0e8fbfdbb756b1809ef7b5bb5a3131325ed100bd23c8ff9f353129bbd16`、`index.wasm` `ff9a6dd128625680e56144c68144397c3ae8118f7b4af23ade85e5adee4446e0`。新 `index.pck` **20,177,360 字节**、SHA-256 `9cd9e1c6b6fcb0aefb3428c0701558ffc10707ec07f39c712119a3f7f6234ead`；清理 3 个自动生成的 `*.import` 后 `build/web/` 为 9 个文件、共 **52,561,278 字节**。干净 tar 包 `/tmp/roguelike-web-20270101-2348.tar.gz` **29,501,057 字节**、SHA-256 `7dc71ebcc87d501c318df252ec805982da4984b756543c928b86c3ab8541ece6`（`COPYFILE_DISABLE=1 tar --no-mac-metadata -C build/web -czf ... .`）。
- 发布：tar 包与 sha256 清单（`releases/20270101-2348.sha256`）上传到服务器 `/tmp/`；解压至全新 `/www/wwwroot/roguelike-site/releases/20270101-2348/`（9 个文件，无 `*.import`、无 `._*`），tar 包与 9 个文件 `sha256sum -c` 全部 OK；`chmod -R a+rX` 后 `ln -sfn releases/20270101-2348 roguelike.next && mv -Tf roguelike.next roguelike` 原子切换，`readlink` 指向 `releases/20270101-2348`。Nginx 配置未改动。
- 线上校验（`https://wujiansy.top/roguelike/`）：`/roguelike` 301 → `/roguelike/`；HTML 200 + `Cache-Control: no-cache`；WASM `application/wasm` + `Vary: Accept-Encoding` + `Cache-Control: no-cache` + `Content-Encoding: gzip`；PCK `application/octet-stream` + `Vary: Accept-Encoding` + `Cache-Control: no-cache` + `Content-Encoding: gzip`。在线下载 `index.pck` SHA-256 与本机一致 `9cd9e1c6…`（20,177,360 字节），`index.html` 一致 `a7d7e671…`。
- 浏览器实测（ego-browser Chromium，桌面视口 1788×1041）：线上 `https://wujiansy.top/roguelike/?v=2348` 等待 `body.host-mode game-ready` 后点击加载遮罩、再点主菜单「踏入长夜」进入竹影血夜，倒计时 `29:55`；截图确认顶部全宽经验条、左上「境界 1 重 / 福缘 5」徽章、左上兵器 / 心法背包（含空态与 1 个初始兵器）、主角脚下绿色血条、倒计时 / 斩杀面板 / 迷你地图 / 底部绝技与暂停按钮显示正常，地图与 AI 环境素材无异常。截图存于 `docs/screenshots/hud_online_2348.png`（1788×1041 PNG，379,540 字节）。本地 `build/web` 亦通过本地静态服务同样验证。
- 回滚到上一线上版本（`20270101-2234`）：`ln -sfn releases/20270101-2234 /www/wwwroot/roguelike-site/roguelike.next && mv -Tf /www/wwwroot/roguelike-site/roguelike.next /www/wwwroot/roguelike-site/roguelike`（无需 reload Nginx）。

## 19. 线上发布记录（2027-01-02 00:06，版本 `20270102-0006`）

- 包含：**Boss 全屏登场演出**（新增 `scripts/game/boss_intro.gd`，`scripts/game/game.gd` 接入；`tests/test_boss_intro.gd` 69 项断言；`tests/test_hud_layout.gd` 60/62、`test_touch_adaptation.gd` 39/65、`test_environment_features.gd` 74/0、`test_boss_telegraph.gd` 43/0、`test_stele_minimap.gd` 48/0 全部通过；`tests/visual_capture.gd` 重采 8 张于 `tests/shots/`；真实窗口 `tests/capture_showcase.gd` 的 Boss 画面已更新到 `docs/screenshots/boss.png`，1280×720、679,394 字节）——3.6 秒时间轴：顶部墨色横幅落下（终局 `blood_lord` 显示「最终决战」金线标签），104px 马善政体 Boss 名逐字下落、主题色外发光 + 深墨描边 + 朱砂影 + 象牙字面，副标题 0.52s 淡入；底部 560px AI 半身立绘 0.30s 起升起、ease_out_back(0.7) 在 0.94s 落位、overshoot 最低 top=426.1（保持 ≥420 不压中央带），落位触发一次 0.38s 震屏 + 主题色能量弧 + 余烬火星；末 0.55s 整体淡出并 `finished` 一次。`BossIntro` 挂在 HUD 最上层、`mouse_filter=IGNORE` 不拦输入；旧的 `BossIntroCard` / `_boss_intro_card` / `_boss_intro_timer` 已从 `game.gd` 移除（仅 `test_boss_intro.gd` 断言它们为空）；六位 Boss 主题色与无立绘回退墨影均在代码与测试中覆盖。文档同步：`README.md`、`docs/DESIGN.md`、`docs/ART_PIPELINE_AI_HANDOFF.md` 与 `tests/README.md`。
- 构建方式：Web 导出模板仍为空，沿用 Godot 4.8.stable 执行 `HOME=/tmp/godot_web_home .dev_scripts/godot48/Godot.app/Contents/MacOS/Godot --headless --path . --export-pack "Web" build/web/index.pck` 仅重打项目包；引擎文件与上一版字节一致：`index.html` SHA-256 `a7d7e671…`、`index.js` `c430d0e8…`、`index.wasm` `ff9a6dd1…`。新 `index.pck` **20,190,572 字节**、SHA-256 `aab0bcb4969e9cfc4d9c44aed04bb316483bd373aa4e4f517d80637ce15accf4`；清理 3 个自动生成的 `*.import` 后 `build/web/` 为 9 个文件、共 **52,574,490 字节**。干净 tar 包 `/tmp/roguelike-web-20270102-0006.tar.gz` **29,514,443 字节**、SHA-256 `63ad5c552972c1ecd44ca75ca5df149f36e1c6eca2be76dc9df1832c5aa77b03`（`COPYFILE_DISABLE=1 tar --no-mac-metadata -C build/web -czf ... .`；解包时 BSD 扩展头 `LIBARCHIVE.xattr.com.apple.provenance` 告警不影响内容）。
- 发布：tar 包与 sha256 清单上传到服务器 `/tmp/`；远端校验 tar SHA-256 通过，解压至全新 `/www/wwwroot/roguelike-site/releases/20270102-0006/`（9 个文件，无 `*.import`、无 `._*`），tar 包与 9 个文件 `sha256sum -c` 全部 OK；清单存为 `releases/20270102-0006.sha256`，`chmod -R a+rX` 后 `ln -sfn releases/20270102-0006 roguelike.next && mv -Tf roguelike.next roguelike` 原子切换，`readlink` 指向 `releases/20270102-0006`。Nginx 配置未改动。
- 线上校验（`https://wujiansy.top/roguelike/`）：`/roguelike` 301 → `/roguelike/`；HTML 200 + `Cache-Control: no-cache`；WASM `application/wasm` + `Vary: Accept-Encoding` + `Cache-Control: no-cache`；带 `Accept-Encoding: gzip` 请求 PCK：`application/octet-stream` + `Vary: Accept-Encoding` + `Cache-Control: no-cache` + `Content-Encoding: gzip`。在线下载 `index.pck` 20,190,572 字节、SHA-256 `aab0bcb4…` 与本机一致，且包内 `boss_intro` 标记出现 4 次；原站点 `/` 200、`/blog/` 200、`/api/` 404。
- 浏览器实测（ego-browser Chromium，桌面视口 1788×984）：线上 `https://wujiansy.top/roguelike/?v=20270102-0006` 等待 `body.host-mode game-ready` 后点击加载遮罩进入主菜单（`#game-frame` 源 `https://wujiansy.top/roguelike/?frame=1`），点击「踏入长夜」进入竹影血夜，3.2s 后实机截图确认倒计时 `29:57`、HUD / 小地图 / 程序化土路 / AI 岩石竹箱木桶竹屋木桥等渲染正常，新 PCK 启动无异常。对局截图存于 `docs/screenshots/web_online_20270102-0006.png`（1788×984 PNG，396,118 字节）。**说明**：线上冒烟只覆盖到进入对局，没有在浏览器内等到 07:00 Boss 出场；Boss 全屏登场演出由 `test_boss_intro.gd` 69 项 headless 断言与真实窗口 `capture_showcase.gd` 截图（`docs/screenshots/boss.png`）验证，线上与本地使用同一 `index.pck`（SHA-256 一致）。
- 回滚到上一线上版本（`20270101-2348`）：`ln -sfn releases/20270101-2348 /www/wwwroot/roguelike-site/roguelike.next && mv -Tf /www/wwwroot/roguelike-site/roguelike.next /www/wwwroot/roguelike-site/roguelike`（无需 reload Nginx）。
