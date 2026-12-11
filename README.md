# gshell — 图形界面的全能 SSH 客户端

> **状态：v0.1.0 已实现**（G0–G7 全交付，见 [docs/04-任务卡规划.md](docs/04-任务卡规划.md)）。gshell 是 [Shell（myssh）](../myssh/README.md) 的 **GUI 版本**：SSH 协议栈、SFTP、端口转发、agent 扩展协议、任务注册表、config 全部**快照复制**自 Shell（基线 `3d3debc`，零改动纪律 C10），新增的是图形交互层与**终端仿真器**（vt）。GUI 载体为 Tabby 标准库 `gui`（tkinter 风格 API + `gui` 原生插件，SDL3 自绘控件，三平台一致）。业务代码 100% 纯 `.tb`，经 `cl → mk → vm` 三段式工具链构建，发布物是**单个平台无关的 `.t` 文件**。

```
vm --gui-automation gshell gshell_com.tabbyprojects.gshell_0.1.0.t [user@server]
```

启动后进连接管理器（已存别名/新建/编辑/复制/删除），连接后主窗口呈六标签页（`Ctrl+1..6`/`Ctrl+Tab` 切换）：

```
┌ gshell — ubuntu ────────────────────────────────┐
│ 会话(S) 视图(V) 工具(T) 帮助(H)                 │
│ [Shell][Files][Tasks][Ports][Mirror][Command]   │
│ ┌─────────────────────────────────────────────┐│
│ │  $ npm run build                            ││
│ │  > build started...                         ││
│ └─────────────────────────────────────────────┘│
│ ● 已连接 · 12ms │ 2 任务 · 3.4 MB/s │   hint    │
└─────────────────────────────────────────────────┘
```

## 核心特性（对应六个标签页）

- **Shell** — 真终端仿真（VT/xterm 子集：vim/htop 全功能、UTF-8/CJK 宽字符、备用屏、滚动区、回看 10000 行、亮暗主题、resize 即时生效、SGR 鼠标透传、输入法与粘贴）；按键默认全量透传，仅极少数全局键保留（myssh 的 `Ctrl+]` 逃逸键在 GUI 版废除）。
- **Files** — SFTP 浏览与上传/下载（流水线、进度、速度快照、取消、暂停/继续、sha256 校验；无 SFTP 服务器由 shfs 兜底）；目录/保存路径走**原生文件对话框**；远端文件双击预览（独立只读子窗口）。
- **Tasks** — 本地/远端统一任务列表、日志尾随、终止（页内确认，按任务族真取消）、清理历史、新建远端命令（经 agent 后台执行）。
- **Ports** — -L/-R/-D（SOCKS5）规则管理（页内表单增删改、双击启停）与实时连接数/流量统计；CLI 给的转发规则连接后自动注入。
- **Mirror** — 本地⇄远端目录镜像/同步（diff 预览、冲突**逐条选边**、上传/下载/双向模式、删除确认、按主机持久化）；agent 缺席时降级为一键部署指引。
- **Command** — 可保存命令控制台（`~/.myssh/commands.json` 与 myssh 共格式），双击填入、回车执行（SSH exec，不依赖 agent）。

> **agent**（`agent_client`/`agent_proto`/`agent.sh`）与 myssh 同一套底层架构：**连接即自动部署/心跳**（状态栏显示 RTT），缺席时 Mirror 降级、其余不受影响。config 别名表、CLI 参数（`-p/-i/-L/-R/-D/--config/-v`）、认证（publickey/口令）、`~/.myssh/config.json` 格式与 myssh 完全互通——**两客户端共享同一份配置**。

## 安装与构建

**前置条件**：Tabby 语言工具链（含 `vm`/`cl`/`mk`、`gui` 与 `json` 原生插件、`gui` 标准库——即发行包的 `bin/` 目录）。运行期 `vm` 须能解析 `TABBY_BIN`（或把 `bin/` 放在程序目录旁）：打包产物已静态包含 `gui` 的字节码，但**原生插件**（`gui.dll`/`gui.so`/`gui.dylib`）由 VM 按平台从 `$TABBY_BIN/plugins/` 运行期加载。

**构建**（Windows 与 Linux/macOS 产物互通——`.t` 是平台无关字节码）：

```bash
# Windows
build.bat
# Linux / macOS / WSL / Git Bash
TABBY_BIN=/path/to/Tabby/bin bash build.sh
```

产物：`gshell_com.tabbyprojects.gshell_0.1.0.t`。构建后可跑发布验收（C10 快照校验 + 命名普查 + 两形态 CLI/selfcheck）：

```bash
bash tools/release_check.sh
```

## 运行

```bash
bash gshell.sh                                   # 启动器（推荐）：钉等宽链首 + 产物/源码自适应
bash gshell.sh ubuntu                            # config 别名直连
bash gshell.sh user@host -p 2222 -i ~/.ssh/id_ed25519
bash gshell.sh user@host -L 8080:localhost:80 -D 1080
gshell.bat …                                     # Windows 等价启动器
vm gshell_com.tabbyprojects.gshell_0.1.0.t …     # 直跑产物（不经启动器：等宽链首未钉，见下）
vm main.tb …                                     # 开发态直跑源码（等价）
```

> **等宽链首**：Shell/Files 的列对齐依赖回退链首为等宽字体；链首只能由 `TABBY_GUI_FONT`
> 在进程启动时钉（gui 插件加载期读一次 env，运行期不可改）。启动器按平台候选清单自动钉
> （`tools/mono_font.sh`；用户已设 `TABBY_GUI_FONT` 优先）。绕过启动器直跑 vm 会回到内置
> 比例 Inter 链首 → 列错位：启动时控制台告警、自检报等宽 FAIL、关于对话框同判定提示。

| 参数 | 说明 |
|---|---|
| `[[user@]host\|别名]` | 直连目标；别名查 `config.json` 的 servers 表 |
| `-p <port>` | 端口（默认 22） |
| `-i <path>` | identity 私钥 |
| `-L/-R/-D <spec>` | 端口转发规则（可多条；连接成功后自动注入 Ports 页） |
| `--config <path>` | 指定 config.json 路径（登录页/表单/连接全链生效） |
| `-v` | 打印版本/目标/identity 后照常进入 GUI（逃逸键在 GUI 版废除，如实注记） |
| `--version` / `-h` `--help` / `--selftest` | 纯 CLI 形态，不开窗口（与 Shell `run()` 对拍；selftest = ssh_wire RFC 4251 编解码往返，退出码 = 失败数） |

**登录页**：别名双击直连；无私钥且无已存口令的目标进「口令补全待决态」（预填直输框、聚焦口令框）；新建/编辑/复制/删除走工具条（页内表单，删除有页内确认）。

**环境变量**：

| 变量 | 作用 |
|---|---|
| `TABBY_GUI_FONT` | 等宽字体链首（gui 插件加载期读一次 env，运行期不可改；启动器按 `tools/mono_font.sh` 候选自动钉，用户显式设置优先） |
| `TABBY_BIN` | 工具链 `bin/` 目录（原生插件与标准库解析） |
| `SDL_VIDEO_DRIVER=offscreen` | 无显示运行（测试/CI；配合 `--gui-automation`） |

## 配置文件

| 文件 | 归属 | 内容 |
|---|---|---|
| `~/.myssh/config.json` | **与 myssh 共享** | 别名（servers 表）、defaults、agent 心跳/部署源等 |
| `~/.myssh/commands.json` | **与 myssh 共享** | Command 页可保存命令 |
| `~/.myssh/mirror.json` | 与 myssh 共格式 | Mirror 按主机持久化（目录对/模式/选边） |
| `~/.myssh/gui.json` | gshell 专属 | `{"theme":"system\|light\|dark","font_size":6..96,"accent":"#rrggbb","fonts":["path.ttf",…]}`——启动窗口创建前应用；`fonts` 为组合字体入口（`font_add` 链尾追加，拉丁+CJK 宽度比匹配的字体放这里即参与回退链）；主题菜单切换即时生效并持久化 |

## 快捷键

全局（任何页）：

| 键 | 动作 |
|---|---|
| `Ctrl+1..6` | 跳到第 N 页 |
| `Ctrl+Tab` / `Ctrl+Shift+Tab` | 循环切页 |
| `Ctrl+PageUp` / `Ctrl+PageDown` | 循环切页 |
| `Ctrl+Shift+V` | 粘贴到终端（Shell 页） |
| `Ctrl+Shift+I` | 输入法聚焦（Shell 页，中文输入/粘贴天线） |

各页（状态栏 hint 行实时提示当前页键位）：

| 页 | 键位 |
|---|---|
| Shell | 按键**全量透传**给远端（vt 编码：DECCKM/Alt/括号粘贴/SGR 鼠标）；点击输入区启用输入法；滚轮回看 |
| Files | 双击=进入目录/预览文件 · `Ctrl`/`Shift`+点击=多选 · 空格=切换选中 · `F5`=刷新 · `Del`=删除 |
| Tasks | 选中即日志尾随 · `k`=终止（页内确认） · `r`/`F5`=清理历史 |
| Ports | 双击=停用/启用 · `r`/`F5`=刷新 · 添加/编辑/删除=工具条 |
| Mirror | diff 预览 → 冲突逐条选边 → 应用 · 模式 radio 切向 · `b`/`r`=部署重试（agent 缺席时） |
| Command | 双击=填入输入区 · 回车/[执行]=SSH exec · 添加/删除=工具条 |
| 页内确认态 | `y`=确认 · `n`/`Esc`=取消 |
| 关窗 | 有活动任务（或连接建立中）→ 模态确认子窗口；否则直接退出 |

## 与 myssh 的差异（GUI 带来的升级与取舍）

| 升级 | 取舍（v1） |
|---|---|
| 原生文件/目录选择器、页内确认/输入态、菜单栏 | 无右键菜单；无多列列表（文本拼接对齐，库缺口 N4） |
| 亮/暗主题跟随系统 + 菜单即时切换、DPI 感知、三平台一致 | CJK 按码点宽渲染，混合行不严格对齐网格（等宽链 ASCII 达标；组合字体经 gui.json `fonts`，缺口 N1） |
| 状态栏常驻连接态/RTT/任务/速度 | 无系统剪贴板 API（缺口 N2）：粘贴经输入天线 |
| **GUI 自动化协议**（`--gui-automation` + MCP，E2E 可被脚本/AI agent 驱动） | textarea 聚焦时部分 `Ctrl` 组合键被控件消费（缺口 N3/R2）——信号键走 `Ctrl+Shift` 变体或远端 tmux |
| 终端页输入法/选区/回看原生（textarea 载体，ADR-3 方案 A） | 大量输出时快速打字可能与重画竞态（真人见 prompt 再打天然规避） |
| 逃逸键废除（无终端 TUI 的 `Ctrl+]` 语义） | 标签页不能关闭/拖拽（库限制）；`escape_key` 配置字段无 GUI 按键语义 |

## 平台支持

| 平台 | 状态 | 说明 |
|---|---|---|
| Windows x64 | **主验证平台**（G0–G7 全程） | gui 插件原生支持，无需另装任何东西 |
| Linux x86-64（X11/Wayland） | **WSL2 实测通过**（G7）：原生 cl/mk 构建、offscreen selfcheck 19/19 + g6check 38/38、WSLg 桌面冒烟（x11/opengl/SDL 3.4.20 真窗+snapshot）、Windows 构建的 `.t` 直跑 | 运行需显示库与 CJK 字体（见 tabby skill `stdlib/gui.md` 安装表）；`gui.so` 静态链 SDL3，无额外动态依赖 |
| macOS | 随工具链（未实测） | gui 插件 Cocoa+Metal 原生支持，Retina 2x；`.t` 平台无关，构建产物直接可跑 |

## 测试

**离线全量回归**（一条命令，约 4 分钟；快照套件 + vt golden/键码/压力 + view_files + 四自检 + C10 + 命名普查）：

```bash
bash tools/regress.sh            # --fast 跳过 vt 压力套
```

**发布验收**（两形态 CLI 对拍 + selfcheck + 快照/普查）：

```bash
bash tools/release_check.sh
```

**真机 E2E**（凭据 CLI 传入；仅连本地自建 sshd）：

```bash
# G7 自动化剧本：外部 automation 协议（+MCP 路径）驱动全流程——
# 起程 → 登录页建别名 → 连接 → Shell 跑命令 → Files 下载 → Tasks → 截屏/golden
vm testcase/g7_journey.tb 127.0.0.1 2222 <user> <口令|私钥路径> [-w] [-p]
# 各卡真机套件（进程内驱动）
SDL_VIDEO_DRIVER=offscreen vm main.tb e2e       <host> <port> <user> <cred> [-w]   # G2 shell/vim/htop/重连
SDL_VIDEO_DRIVER=offscreen vm main.tb e2efiles  <host> <port> <user> <cred> [-w]   # G3 files/100MB/shfs
SDL_VIDEO_DRIVER=offscreen vm main.tb e2eg4     <host> <port> <user> <cred> [-w]   # G4 -L/-R/-D/并发
SDL_VIDEO_DRIVER=offscreen vm main.tb e2eg5     <host> <port> <user> <cred> [-w]   # G5 agent/Mirror/Command
SDL_VIDEO_DRIVER=offscreen vm main.tb e2eg6     <host> <port> <user> <cred> [-w]   # G6 登录页/CLI/主题/关窗
```

**自动化协议 / MCP**：任何形态加 `--gui-automation <name>` 启动即在 IPC 名上提供 ND-JSON 协议（`hello/find/wait/act/screenshot/sync`，token 文件鉴权）；AI agent 经 `$TABBY_BIN/stdlib/gui/gui_mcp.t`（stdio MCP 服务）直接看树、点按钮、截图。gshell 侧纪律：所有输入控件 `describe` 命名（`tools/describe_census.py` 普查门禁）、所有破坏性动作是真按钮（automation `act` 同路径）。

## 测试红线

所有集成与 E2E 测试仅连接**本地自建 sshd**（WSL2 或容器 openssh-server，监听 `127.0.0.1:2222`，专建测试用户与临时密钥，测试后销毁），**绝不连接任何生产服务器**。

## 文档导航

| 文档 | 内容 |
|---|---|
| [docs/00-总览与架构.md](docs/00-总览与架构.md) | 目标与非目标、快照关系与纪律、硬约束、可行性与缺口（N1–N7）、分层与模块布局、并发模型、里程碑、测试策略、风险、ADR |
| [docs/01-终端仿真层设计.md](docs/01-终端仿真层设计.md) | vt：解析器状态机、缓冲模型、键盘编码、鼠标、输入法/剪贴板天线、渲染方案 A、测试 |
| [docs/02-GUI框架与并发模型.md](docs/02-GUI框架与并发模型.md) | gui_bus、主线程事件框架、主窗口/菜单/状态栏、事件路由、对话框纪律、自动化钩子 |
| [docs/03-视图层设计.md](docs/03-视图层设计.md) | 六视图 + 连接管理器设计、Shell 键位→GUI 交互对照表 |
| [docs/04-任务卡规划.md](docs/04-任务卡规划.md) | G0–G7 任务卡与各卡交付记录（执行入口） |
