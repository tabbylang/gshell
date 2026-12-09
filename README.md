# gshell — 图形界面的全能 SSH 客户端

> **当前状态：设计定稿，待实现（按 [docs/04-任务卡规划.md](docs/04-任务卡规划.md) G0 起排）。** gshell 是 [Shell（myssh）](../Shell/README.md) 的 **GUI 版本**：SSH 协议栈、SFTP、端口转发、agent 扩展协议、任务注册表、config 全部**快照复制**自 Shell（基线 `5f3df6b`，零改动纪律），新增的是图形交互层与**终端仿真器**；GUI 载体为 Tabby 标准库 `gui`（tkinter 风格库 + `gui` 原生插件，SDL3 自绘控件，三平台一致）。业务代码仍是 100% 纯 `.tb`，经 `cl → mk → vm` 三段式工具链构建。

```
vm --gui-automation gshell gshell_com.tabbyprojects.gshell_0.1.0.t [user@server]
```

启动后进连接管理器（已存别名/新建/删除），连接后主窗口呈六标签页（`Ctrl+1..6`/`Ctrl+Tab` 切换）：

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

- **Shell** — 真终端仿真（VT/xterm 子集：vim/htop 全功能、UTF-8/CJK 宽字符、备用屏、滚动区、回看、亮暗主题、resize 即时生效、SGR 鼠标透传、IME 与粘贴）；按键默认全量透传，仅极少数全局键保留（myssh 的 `Ctrl+]` 逃逸键在 GUI 版废除）。
- **Files** — SFTP 浏览与上传/下载（流水线、进度、速度快照、取消、sha256 校验；无 SFTP 服务器由 shfs 兜底）；目录/保存路径走**原生文件对话框**。
- **Tasks** — 本地/远端统一任务列表、日志尾随、终止确认、新建远端命令。
- **Ports** — -L/-R/-D（SOCKS5）规则管理与实时统计。
- **Mirror** — 本地⇄远端目录镜像/同步（diff 预览、逐条选边、模式切换、断点续传、逐文件哈希）。
- **Command** — 可保存命令控制台（`~/.myssh/config.json` 旁路的 `commands.json` 与 myssh 共格式），破坏性命令二次确认。

> agent（`agent_client`/`agent_proto`/`agent.sh`）与 myssh 同为底层技术架构：连接即自动部署/连接，缺席时 Mirror 降级为部署指引、其余不受影响。config 别名表、CLI 参数（`-p/-i/-L/-R/-D/--config/-v`）、认证（publickey/口令）、`~/.myssh/config.json` 格式与 myssh 完全互通——两客户端共享同一份配置。

## 与 myssh 的差异（GUI 带来的升级与取舍）

| 升级 | 取舍（v1） |
|---|---|
| 原生文件/目录选择器、模态确认/输入对话框、菜单栏 | 无右键菜单；无多列列表（文本对齐绕行） |
| 亮/暗主题跟随系统、DPI 感知、三平台一致（macOS 原生在列） | 字体链与等宽/粗体限制见 [docs/00](docs/00-总览与架构.md) §4 缺口表（N1/N4） |
| 多窗口/对话框能力在库中（本项目 v1 用单窗口状态机） | 标签页不能关闭/拖拽（库限制） |
| **GUI 自动化协议**（`--gui-automation` + MCP，E2E 可被脚本/AI agent 驱动） | 无不确定进度条 |

## 构建与运行

前置条件：Tabby 语言工具链（https://tabby.org ，含 `gui` 插件与标准库、`json` 插件）。开发态直跑源码树，发布态 `cl → mk` 打单 `.t`（装配路线 G0 实测固化）。

```bash
vm gshell.tb user@server              # 开发态直跑（use gui 由工具链解析）
vm --gui-automation gshell <产物.t>   # 带自动化接口运行（测试/截图/E2E）
```

## 平台支持（v1）

| 平台 | 状态 | 说明 |
|---|---|---|
| Windows x64 | **主验证平台** | gui 插件原生支持，无需另装任何东西 |
| Linux x86-64（X11/Wayland） | 计划内实测 | 运行需显示库与 CJK 字体（见 tabby skill `stdlib/gui.md` 安装表） |
| macOS | 计划内（超集于 myssh） | gui 插件 Cocoa+Metal 原生支持，Retina 2x |

## 测试

- **快照回归**：Shell 的 20 套 2026 项离线单测**零修改**跑在 gshell 的快照副本上（`TABBY_PATH` 指过来即可）——快照零改动纪律（C10，`git diff` 校验）是这条的基础。
- **vt golden**：录制字节流 → 屏幕快照全文比对 ≥60 例；键码表逐条单测；全离线。
- **GUI E2E**：`SDL_VIDEO_DRIVER=offscreen` + 自动化协议（find/wait/act/sync/screenshot）+ golden 截图。
- **真机 E2E**：继承 Shell `test_*_live.tb` 七件 + `test_vt_live`（vim/htop 拓扑等价），凭据 CLI 传入。

## 测试红线

所有集成与 E2E 测试仅连接**本地自建 sshd**（WSL2 或容器 openssh-server，监听 `127.0.0.1:2222`，专建测试用户与临时密钥，测试后销毁），**绝不连接任何生产服务器**。

## 文档导航

| 文档 | 内容 |
|---|---|
| [docs/00-总览与架构.md](docs/00-总览与架构.md) | 目标与非目标、快照关系与纪律、硬约束、可行性与缺口、分层与模块布局、并发模型、里程碑、测试策略、风险、ADR |
| [docs/01-终端仿真层设计.md](docs/01-终端仿真层设计.md) | vt：解析器状态机、缓冲模型、键盘编码、鼠标、IME/剪贴板天线、渲染方案 A/B、测试 |
| [docs/02-GUI框架与并发模型.md](docs/02-GUI框架与并发模型.md) | gui_bus、主线程事件框架、主窗口/菜单/状态栏、事件路由、对话框纪律、自动化钩子 |
| [docs/03-视图层设计.md](docs/03-视图层设计.md) | 六视图 + 连接管理器设计、Shell 键位→GUI 交互对照表 |
| [docs/04-任务卡规划.md](docs/04-任务卡规划.md) | G0–G7 任务卡（执行入口） |
