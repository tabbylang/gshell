# 02 GUI 框架与并发模型（gui_bus 与主窗口）

> 本文档定义 gshell 的运行时骨架：主线程事件框架、`gui_bus` 总线、主窗口布局（菜单栏/标签页/状态栏）、事件路由分层、对话框纪律、定时器与节流、自动化钩子。控件语义依据 Tabby 标准库 `gui`（tkinter 风格库 + `gui` 原生插件），不在此重复；本文只写「本项目怎么用、边界在哪」。

## 1. 总则

- **一个主循环**：`main` 末尾进入 `gui.mainloop()`；除此之外主线程不阻塞。全部 UI 状态变更只发生在 mainloop 派发的回调里（事件 handler / `after/every` 定时器 / `post` 队列），控件状态无需加锁。
- **一个总线**：GUI 层与快照层（L1/L3）之间的全部数据流经 `gui_bus`；视图模块永不直接摸共享 dict（继承 Shell「跨层通信经共享 dict + mutex，模块变量对外只读、改经导出函数」的纪律，SKILL 约定 40）。
- **快照模块零改动**（[00](00-总览与架构.md) §2/C10）：它们被「照原样调用」——主线程直调导出函数；它们内部本就为「主循环轮询 + 常驻 emit + 发送队列」设计，gshell 照单执行（§3）。

## 2. 运行时框架

```
主线程（唯一 GUI 执行体）
  gui.mainloop()                       ← 等输入时释放解释器锁，emit 任务在此期间运行
   ├─ 控件事件 handler（click/change/submit/select/key/resize/close/drop/file_dialog）
   ├─ 菜单 handler（gui.menu → menu 事件）
   ├─ 定时器（gui.after/every）：
   │    bus_tick      30ms   拉快照层上报面 + 脏则刷新当前视图
   │                         （G5 增：远端任务日志拉取 1s 节流——active remote 任务
   │                          agent_task_log 增量入 tasks 环形日志、终态收尾一次；
   │                          NTF 只推状态不推日志，「日志尾随」的数据面在此）
   │    speed_tick     1s    任务/传输速度快照差分（继承 Shell §8 毫秒墙钟快照）
   │    ping_tick      5s    agent 就绪时 agent_ping_to(2000)（继承 Shell M7.1 行为；
   │                         G5 实装：RTT 入状态栏 `● 已连接 · Nms`，未就绪/失败不显示）
   │    render_flush ≥33ms   vt 脏区批渲染（[01](01-终端仿真层设计.md) §8）
   └─ post 队列回调 ← emit 任务经 gui.post(fn, arg) 投递（唯一跨线程入口）
后台（emit 任务，照 Shell 原架构）
   SSH 读泵（ssh_transport 常驻 emit，独占 tcp_recv）
   转发合并读泵（fwd——Shell M5 记录在案偏离：主线程内联 io_wait(0)；
                 gshell 落在 bus_tick 里执行，节拍 30ms）
   agent 会话状态机（agent_poll 在 bus_tick 内驱动；STARTING 阶段一次性有界阻塞可接受）
```

**忙则顺延**：`mainloop` 等输入才轮到 emit 跑——handler 与定时器必须微秒级（只读写共享状态 + 调 gui），任何阻塞等待（文件、网络、有界 join）留在 emit 任务里。`sftp_poll` 每路传输是「消费已到达块 + 投递请求」，不阻塞——照 Shell M4 设计即合规。**记录在案的主线程有界阻塞例外**（均为快照同步 op 直调，docs/02 §3 下行既定）：sftp/shfs 同步 op（≤15s，G3）、shfs_run 命令执行（≤20s，G5 Command 页）、agent 请求族（diff 预览/应用/TASK_START，≤15–30s，G5）、ping_tick（≤2s，继承 Shell M7.1）——一律带 bus_connecting 守卫（连接建立期拒绝，G2 单读者教训）。

**G0 实测注记**：`update(timeout_ms)` 的语义是「最多等 `timeout_ms` 等**第一个**事件」——启动时窗口获得焦点会把焦点自动交给 Tab 顺序第一个可获得焦点控件并派发 focus 事件，一次 `update` 可能因此提前返回；凡「等某事件发生再断言」的代码一律写有界轮询循环，别指望单次长超时。**G5 补充实测**：主循环忙时（bus_tick 30ms/render 40ms 常驻）`update(500)` 几乎每拍即返——「guard × update(timeout)」的等待循环墙钟远短于名义值（40×500ms 名义 20s、实际 ~1.2s，5s 周期的 ping_tick 根本轮不到触发）；E2E 等待一律用 `timestamp_ms()` 墙钟 deadline 限界。

## 3. `gui_bus` 模块

GUI 层与快照层（L1/L3）之间的数据总线。职责：

| 面 | 内容 |
|---|---|
| 下行（UI→快照） | 视图对快照模块导出函数直接调用（主线程，无锁）：`conn_*`（连接生命周期/重连）、`chan_*`、`sftp_start_upload/download` 与同步 op、`fwd_add_rule/remove/enable/disable`、`tasks_register/request_stop/prune_done`、`agent_connect/deploy/ping/task_start/sync_apply/rpc_run`、`config` 加载/保存 |
| 上行（快照→UI） | bus_tick 拉取：连接状态、channel 事件队列、任务注册表快照（`tasks_snapshot`）、转发规则表、agent 状态机状态、SFTP 目录缓存/传输进度；发现变化 → 调当前视图 `refresh()` |
| 即时通道 | emit 任务里 `gui.post(bus_onpost, tag)`——tag 是整数（铁律：emit 只传 int），回调在主线程读共享 dict 后派发；仅「必须亚 tick 级」的事件用它（连接完成/断开、传输完成/失败） |
| 视图注册表 | `bus_register_view(name, build_fn, refresh_fn, on_show_fn, on_hide_fn, on_reserve_key_fn)`；`bus_set_input_sink(sink_widget)` 注册键盘保留键处理入口（[01](01-终端仿真层设计.md) §6/§7） |

**视图统一协议**（六视图 + 连接管理器页共同实现，`main` 装配）：

```
build(page_frame)        // 建控件树并布局（一次性）
on_show() / on_hide()    // 焦点/懒初始化/天线显隐（对齐 Shell on_focus/on_blur 语义）
refresh()                // bus_tick 检测到数据面变化时调用；自取所需快照，幂等
on_reserve_key(key,mods) // 全局保留键命中时路由到此；返回 1=已消费
```

## 4. 主窗口与布局

**单窗口状态机**（ADR-4）：`gui.window(title, 1024, 680)` 一个窗口两副面孔：

1. **登录页**（无参数启动）：已存别名 listbox（来自 config `servers`，行 = `名字 → user@host:port [key]/[pw]`）+ 工具条（连接/新建/编辑/复制/删除/刷新 + 直输 user@host[:port] 输入框 + 口令框）+ 常驻消息行。新建/编辑/复制 = 页内表单态（七字段，私钥「浏览…」经 bus 文件对话框队列）；删除 = 页内 confirm 态（G6 实装，§6 纪律）。**口令补全待决态**（Shell prompt_password 的 GUI 等价）：目标无私钥文件且无已存口令 → 预填直输框 + 聚焦口令框，输入后以 待决 cfg + 口令 建连。连接成功 → 原地切主页；断开 → 回登录页（列表保留，待决清空）。`myssh ubuntu` 式直连（CLI 别名/`user@host`/`-p/-i/-L/-R/-D/--config/-v` 参数继承 Shell config 模块）跳过登录页直接进主页（缺口令 → 落登录页待决态）。
2. **主页**：`gui.tabs` 六页（Shell/Files/Tasks/Ports/Mirror/Command——页即 frame，各视图 build 进去），底部**状态栏**（连接态 + RTT（`[已连接] · Nms`，5s 自刷，继承 Shell）+ 活动任务数/速度 + 当前视图 hint 区）。状态栏三件：`STATUS_LBL`（连接态+活动任务数/速度，速度经 `tasks.format_speed`）+ `HINT_LBL`（当前视图 hint，靠右）+ 焦点锚点；**pack 顺序锚点先占右端**——pack 切片按调用顺序，长文本标签会把后 pack 的控件挤成 0 宽（G4 实测挤爆锚点导致 `gui.focus` 抛错），溢出时裁状态标签（文本被裁不致命，控件 0 宽则焦点崩）。

```
┌ gshell — ubuntu ────────────────────────────────┐
│ 会话(S) 视图(V) 工具(T) 帮助(H)        ← 菜单栏  │
│ [Shell][Files][Tasks][Ports][Mirror][Command]   │  ← gui.tabs（标题=各视图，
│ ┌─────────────────────────────────────────────┐ │    OSC 标题 [01] §8 写这里）
│ │                                             │ │
│ │            当前页（各视图）                 │ │
│ │                                             │ │
│ ├─────────────────────────────────────────────┤ │
│ │ ● 已连接 · 12ms │ 2 任务 · 3.4 MB/s │ <hint>│ │  ← 状态栏
└─────────────────────────────────────────────────┘
```

- **菜单栏**（一层下拉，无自定义快捷键——库限制；G6 全量实装）：会话（新建连接…=断开回登录页/断开/重连/退出=关窗确认同路径）、视图（六页跳转 = `tab_select` + 主题：跟随系统/亮色/暗色）、工具（部署 agent/打开配置目录（平台 opener + 延迟收割）/立即自检（wire 往返+GUI 件→dialog 结果页））、帮助（关于/版本）。参数化动作（跳页）经窗口 `menu` 事件按项 ID 分发，无参动作直接挂 command。
- **关窗确认（G6 裁决）**：窗口 `close` 事件绑定即接管（库不再默认关窗）。有活动任务（tasks_snapshot active >0）或连接建立中 → **模态子窗口**（`parent:` 主窗 + `modal: true`，按需创建、答完销毁）[仍要退出]/[取消]，Esc=取消；否则直接退出。载体裁决：**不用主窗内 place 覆盖层**——实测被后布局的 listbox 命中测试压住（act 拒点「covered by」，兄弟 z 序不受创建序控制）；**不用 gui.dialog**（阻塞事件循环，G4 裁决）。模态子窗口不跑嵌套事件循环（mainloop/bus_tick 照转）、按钮真控件（act 同路径）。**退出收口纪律**：`bus_stop()`（after_cancel 注销 bus_tick/render/ping 三个 every 句柄）先于 `gui.destroy(W)`——否则已排队的一拍 timer 写已销毁控件（stderr `timer failed: gui_set unknown handle`，e2eg6 实测）。
- **全局保留键**（窗口 handler 层截获，先于透传）：`Ctrl+Tab`/`Ctrl+Shift+Tab`/`Ctrl+PageDown/U` 切页；`Ctrl+1..6` 跳页；`Ctrl+Shift+V` 粘贴（路由给终端页/聚焦天线）；`Ctrl+Shift+I` 中文输入（聚焦天线）。其余按键默认透传（[01](01-终端仿真层设计.md) §6）。焦点在某页输入控件（搜索框/天线）时该控件吃掉的键不再全局化——各页 hint 行写明当页键位。关窗确认窗开着时主窗保留键整体吞掉（准模态；Esc=取消经确认窗自己的 key handler）。
- **标题栏**：窗口标题 = `gshell — <当前会话>`；各标签页标题 = 视图名（Shell 会话页可被 OSC 标题改写）。

## 5. 事件路由分层（键盘）

```
按键 → 焦点控件（输入框/天线/textarea 渲染载体）消化 → 消化不掉 → 窗口 handler（全局保留键）
                                                        → 再消化不掉 → 当前视图 on_reserve_key → 透传编码
无焦点控件时：全部按键直达窗口 handler —— shell 页默认形态（ADR-5）
鼠标：各控件自受（click/press/drag/wheel/motion-需订阅）；shell 页鼠标事件 → vt 编码（远端开了鼠标模式）或滚动（回看）
```

**G0 尖峰②实测确认（2026-12-10，`spikes/spike2_key_matrix.tb`，矩阵存档 `spikes/out/spike2_matrix.txt`）**：上述分层与库实测行为逐条一致——无焦点时打印字符/Tab/F 键全部达窗口 handler；输入控件吃掉的键（字符、方向、编辑快捷键、回车）不产生 key event，控件自身 `on(key)` 绑定优先于窗口 handler；`mods` 位掩码实测：`shift=1`、`ctrl=64`、`alt=256`、`primary`(cmd)=`1024`（注入端写法 `primary` 三平台通用，非 macOS 即 64）。键盘路由与全局保留键按此实现。

**实测补充：程序化「取消焦点」无通道**。`focus(窗口)` 实测不清空（`focus` 属性仍指向上一个被聚焦控件——与 gui 库文档「传窗口则清空焦点」的口径不符，已记语言维护方台账）；`focus(0)` 抛 unknown handle。影响：「无焦点→窗口 handler」只在窗口内**从未聚焦过任何可聚焦控件**时稳定成立；天线一旦聚焦无法退回无焦点态。落地方案：Esc 退出天线 = 焦点交给我方预置的**隐形焦点锚点**（一个常驻、近零尺寸、可聚焦的 button，`enabled` 但视觉隐藏于状态栏角落，Tab 顺序置末），它持有焦点时各键无控件消耗 → 照常落窗口 handler。各视图实现时统一走 `gui_bus` 的这一个锚点。

**G4 实测修订（2026-12-11）**：锚点实装为 `·` 字形的可见小 button（真零宽不可行——0 宽控件被库拒焦）；`bus_focus_anchor` 以 try/catch 吞 focus 异常（停车失败不致命，视图切换不因状态栏溢出崩）。挤爆根因同节状态栏条目：hint 曾在 `STATUS_LBL` 与 `HINT_LBL` 双份展示，长 hint 填满状态栏把末位 pack 的锚点挤成 0 宽 → 每次切页 `gui.focus` 抛错（g4check 暴露，已修为 hint 单份 + 锚点先 pack）。

**G2 实测修订（2026-12-10，`spikes/spike4_anchor_routing.tb`）**：锚点 button 的透传性逐键实测——打印字符/方向/Home/End/PgUp/PgDn/Delete/Backspace/F 键/Esc/Ctrl+字母/Alt+字母/Ctrl+Tab/Ctrl+PageUp 在无绑定时**确实照常落窗口 handler** ✓；但**空格与回车触发的是 button 自身的激活 click（且两者不可分辨）、Tab 直接移焦**——button 自身会消耗这三个键。另：文档「可获得焦点」清单里的 checkbox 实测 `gui_focus` 拒绝（运行时报错，不可编程聚焦）。结论修正：**锚点适合「不需要键盘输入」的视图停车**（G3+ 各页的输入框/列表聚焦态退出）；**终端页例外**——方案 A 主 textarea 直接当天线（[01](01-终端仿真层设计.md) §7「免天线」行），默认焦点就驻 textarea（打字/IME/粘贴/Enter/退格走 change diff，光标导航键走 select 位移解读，剩余键经其 key 绑定上送路由），锚点不参与 shell 页日常输入。

**各页输入焦点默认**：Files/Tasks/Ports/Mirror/Command 各有常驻输入框/列表（焦点自然落控件）；Shell 页默认无焦点（按键全达），天线按需聚焦——[01](01-终端仿真层设计.md) §7。

## 6. 对话框与文件对话框纪律

- `gui.dialog`（确认/输入收集/新建表单）：**对话框里不能再开对话框**（库抛错）——所有「对话框中再问一步」的流程（如 Mirror 的选目录 + diff + 应用）设计成**页内多态**（browse/input/confirm 三态，继承 Shell 视图三态惯例），跨页选择用 `gui.file_dialog`。
- `gui.file_dialog` 异步（结果经 `file_dialog` 事件派发到窗口 handler，按请求 id 关联）：**同一父窗口同时只允许一个在途请求**——gui_bus 排队（串行发起，`bus_file_dialog(cb, kind, multiple, location)`，G3 实装）。视图不直接调 `gui.file_dialog`。
- **file_dialog 结果无库级注入通道**（`inject_*` 只覆盖键鼠/拖放，docs/00 §4 N5）：gui_bus 队列带**测试注入模式**（`bus_fd_inject_mode(1)` + `bus_fd_inject({status, paths})`）——请求不打原生对话框，`after(1)` 异步派发预置应答（未预置 = cancel），id 关联/回调/排队语义与真对话框一致。G3 E2E「对话框注入」即此路径；offscreen 下不经它 Windows 会弹真 Win32 对话框挂住自动化。
- 每个对话框入口控件用 `gui.describe(name:/hint:)` 命名（自动化依赖，§8）。

## 7. 主题、字体与 DPI

- 主题跟随系统亮/暗（库默认），`gui.theme(accent:…)` 允许品牌微调；亮暗切换即时生效（库保证）。**G6 实装**：视图菜单「主题 → 跟随系统/亮色/暗色」运行期切换（`gui.theme(dark: null/false/true)`，即时生效）+ 持久化 `~/.myssh/gui.json` 的 `theme` 键（读改写，保留其它键）；启动时窗口创建前应用（避免首帧闪变）。
- **`~/.myssh/gui.json`（G6，GUI 层自有文件——不入 config 快照，快照 defaults 未知字段会告警）**：`{"theme":"system|light|dark", "font_size":6..96, "accent":"#rrggbb", "fonts":["path.ttf",…]}`。`font_size/accent` 经 `gui.theme`（改了会重排，库行为）；`fonts` 逐个 `gui.font_add` 追加链尾 = **G0 尖峰①结论的组合字体入口**（「拉丁+CJK 宽度比匹配」的字体文件放这里即参与回退链，消除混合行列漂移；等宽链首仍由 `TABBY_GUI_FONT` 部署侧决定，运行期不可改）；缺失字体文件跳过并告警不崩。启动应用仅一次；运行期菜单只暴露 theme（font_size/accent/fonts 改文件后重启生效）。
- **字体**：UI 用库默认链（Inter + 系统 CJK）；终端区等宽按 G0 尖峰①实测落定（见 [01](01-终端仿真层设计.md) §8：ASCII 网格达标、CJK 按码点宽不达网格）——部署侧按平台清单把等宽字体顶到链首（`TABBY_GUI_FONT`：Windows `consola.ttf;CascadiaMono.ttf`、Linux `DejaVuSansMono.ttf;NotoSansMonoCJKsc`、macOS `SF Mono`，`font_add`/`font_add_data` 追加通道实测可用）。**G8 固化落地：启动器 `gshell.bat`/`gshell.sh`**（候选共用件 `tools/mono_font.sh`，用户已设 `TABBY_GUI_FONT` 永远优先；regress/release_check 同源钉链首）——链首只能进程启动时钉（gui 插件加载期读一次 env，运行期无 API 可改），绕过启动器直跑 vm 回比例 Inter 链首：Shell/Files 按字符数补白像素不对齐（spike1 ①），启动控制台告警 + selfcheck 等宽项 FAIL + 关于对话框同判定（`main_mono_head_ok`）。
- DPI 全逻辑像素，跨缩放显示器自动重排（库保证）；字号变更后各视图按度量重算格数（[01](01-终端仿真层设计.md) §9）。

## 8. 自动化与测试钩子

- 运行：`vm --gui-automation gshell <产物>`（或 `.tb` 直跑模式）——gui 库自动起 IPC 监听 + token 文件；`--deny ipc`/`json` 插件缺席时自动降级关闭（库行为）。**协议本身项目侧零代码**，纪律两条：① 所有输入控件 `describe` 命名；② 所有破坏性动作（断开/删除/终止/应用）可经 automation `act` 触发（即必须是真按钮/列表项，不得只绑键盘）。
- **命名普查落定（G7，`tools/describe_census.py` 双规则门禁，166 控件全绿）**：纪律①按实测细化为二分口径——**输入件**（entry/textarea/listbox/tableview/combobox/slider，树节点带 `value`/`items`）必须 `describe(name:)`；**动态文字的 label/button 只可 `describe(hint:)`**——文字型节点无 `value` 字段，name 槽被占后 `set_text` 的活文字对自动化树不可见（缺口 N7），name 槽必须留给可见文字（协议侧 `find contains` 直达状态文本，状态栏/消息/计数全靠这条读）。静态文字按钮可自由命名。普查即回归门禁：违规（缺名/遮蔽）退出码非零。
- E2E（G7 已交付）：外部协议剧本 `testcase/g7_journey.tb`（spawn `--gui-automation` 实例 → ND-JSON hello/find/wait/act/screenshot/sync 驱动全流程 + `gui_mcp.t` MCP 路径验证）；进程内测试直接用库的 `tree/act/inject/snapshot`（e2e* 各套）。golden 口径：未连接态截图 sha 逐字节；连接态用 canonical 树文本（RTT/速度归一）+ 截图参考产物——状态栏 RTT 数字跨运行漂移，不做像素基线（G3「易变列不入基线」同款裁决）。
- 剧本实测纪律（G7，回写自 journey 调试）：**act `type` 的文本不要带 `\n`**——文本经 change 路径 `\n→\r` 直发、type 的 Return 键再发一个 `\r`，远端双执行；文本与 Return 分两步（e2e_type/e2e_enter 同款）。**注入前必 settle**（sync + 数百 ms）——poll 命中瞬间可能正在 render_flush，立刻注入撞重画会丢显示行（G2 限制①在协议侧的复现：vt 屏正确、textarea 显示面丢行，而树 `value` 读的正是显示面）。
- `gui.info()` 的 `paint_ms/event_ms` 进 perf 冒烟报表（性能预算：[01](01-终端仿真层设计.md) §8 帧节流下 handler P95 < 5ms）。

## 9. 语言铁律映射（GUI 层特有部分）

| 铁律（SKILL 约定） | gshell 落实 |
|---|---|
| gui 主线程专属（库规则） | C8：emit 任务只准 `gui.post`；全部控件调用在主线程回调内 |
| 一个 socket 一个读者 | SSH socket 唯一读者=读泵（快照照旧）；本地转发 socket 唯一读者=合并读泵；**天线/文件对话框不涉 socket** |
| emit/await 只传 int，payload 走共享 dict | gui_bus 上行为准；`post(fn, arg)` 的 arg 只传 int 标签 |
| 发送走队列（txq） | 不变（快照模块内部） |
| 模块变量对外只读，改经导出函数 | gui_bus 与快照模块之间全部经导出函数/共享 dict 读写函数 |
| `notfound` 只进 `any`；跨类型比较抛错；事件属性块跨行；单行多语句只执行第一条 | 全域通用，无 GUI 豁免——事件 handler 即普通函数 |
| `var` 函数级作用域/块不占层级 | 视图控件句柄一律模块顶层 `var`（前缀 `w_`/页名），与 Shell「每 tab 一组句柄」惯例对齐 |
| 字符串反引号；注释只有 `//`；`stream` 存二进制 | 继承 |
