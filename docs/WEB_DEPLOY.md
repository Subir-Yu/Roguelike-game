# Web 版构建与部署

**线上地址：<https://wujiansy.top/roguelike/>**（会 301 到带斜杠的 `/roguelike/`）

游戏以 **单线程 Web 导出**发布：不要求 SharedArrayBuffer / COOP / COEP 响应头，不启用 PWA，不使用 Service Worker，首次加载后靠浏览器正常缓存。当前只面向带键盘的桌面浏览器（Chrome / Edge / Firefox / Safari），未做触屏适配。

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
- 正常导出结束时，`build/web/` 应有 9 个文件（`index.html`、`index.js`、`index.wasm`、`index.pck`、4 个图标 PNG、2 个 audio worklet JS），未压缩总体积约 44 MB；Nginx gzip 后实际传输约 20 MB。若 Godot 在 `build/web/` 下为导出的 PNG 额外生成 `*.import` 附属文件，打包前应删除，只保留这 9 个发布文件。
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
  │   ├── 20261230-2148/          # 当前生效：12 分钟长局 / 进化与幸运 / 局外成长 / 三 Boss 独立素材
  │   └── <新时间戳>/              # 后续版本，每次新建一个目录
  └── roguelike -> releases/20261230-2148   # 生效版本（符号链接）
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
