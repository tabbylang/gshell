#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""describe_census.py — G7 describe 命名普查（docs/02 §8 纪律①）。

静态扫描全部 GUI 模块的控件创建点，核对 gui.describe 命名覆盖：

  - 输入类控件（entry/textarea/listbox/tableview/combobox/scale/checkbox/radio）
    **必须**有 describe name——自动化树里 name 是 agent/脚本找到它的唯一途径
    （按钮/标签的可见文字自带 name，输入框没有名字时 name 为空，gui.md「节点」）。
  - 按钮/标签文字为变量或空串（动态文本）时建议命名，仅告警不计失败。
  - frame/tabs/menu 等结构件不计。

用法（gshell 根目录）：
    python tools/describe_census.py            # 普查报表；有未命名输入件时退出码 1
    python tools/describe_census.py --list     # 只列违规行（file:line: 句柄 kind）
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

MODULES = [
    "main.tb", "gui_bus.tb", "connmgr.tb", "agent_ui.tb",
    "view_shell.tb", "view_files.tb", "view_tasks.tb",
    "view_ports.tb", "view_mirror.tb", "view_command.tb",
]

# 创建函数白名单（gui.tb 的控件构造函数；text/get/act 等 getter 不算）
CREATE_KINDS = {
    "window", "frame", "label", "button", "entry", "textarea", "checkbox",
    "radio", "slider", "progress", "scrollframe", "scrollbar", "listbox",
    "tableview", "tabs", "combobox", "canvas", "menu", "menu_item",
}
# 控件种类 → 是否输入类（必须有 name）
INPUT_KINDS = {
    "entry", "textarea", "listbox", "tableview", "combobox",
    "slider", "checkbox", "radio",
}
# 结构件：不进普查口径（canvas 的语义件走 `ai` 标签，由程序决定）
STRUCT_KINDS = {"frame", "tabs", "menu", "scrollframe", "scrollbar",
                "canvas", "progress", "window"}
# 自名件：非空字面文字即自带 name（gui.md「节点」：没有 describe 时用控件上的文字）
SELF_NAME_KINDS = {"button", "label", "checkbox", "radio", "menu_item"}

# HANDLE = gui.kind(  /  var int HANDLE = gui.kind(  /  gui.pack(gui.kind(
RE_CREATE = re.compile(
    r"(?:(?:var|const)\s+\w+\s+)?(\w+)?\s*=\s*gui\.(\w+)\(|gui\.(\w+)\(")
RE_DESCRIBE = re.compile(
    r"gui\.describe\(\s*(\w+)\s*(?:,\s*name:\s*(`[^`]*`|\"[^\"]*\"|[^,)]+))?"
    r"\s*(?:,\s*hint:\s*(`[^`]*`|\"[^\"]*\"|[^)]+))?\s*\)")
# 第二个位置参数是字面文字（按钮/标签的可见文字）
RE_TEXT_ARG = re.compile(r"gui\.\w+\(\s*[\w.]+\s*,\s*(`[^`]*`|\"[^\"]*\")")
RE_SET_TEXT = re.compile(r"gui\.set_text\(\s*(\w+)")

# 文字型种类：树节点没有 value 字段，name 槽被 describe 占走后 set_text 的活文字
# 对自动化树不可见（实测：label 带 name 时节点只剩 name/description，无文字）。
# 这类控件动态文本时只应 describe(hint:)，把 name 槽留给可见文字。
TEXTUAL_KINDS = {"label", "button", "checkbox", "radio", "menu_item"}


def strip_comments(line):
    out, i, n = [], 0, len(line)
    while i < n:
        if line[i] == "`":
            j = i + 1
            while j < n and line[j] != "`":
                j += 1
            out.append(line[i:j + 1])
            i = j + 1
        elif line.startswith("//", i):
            break
        else:
            out.append(line[i])
            i += 1
    return "".join(out)


def scan(path):
    """→ (creates, describes, dynamic)
    creates: [(lineno, handle|None, kind, text_literal)]
    describes: {handle: {name, hint, line}}
    dynamic: 被 gui.set_text 动态改写文字的句柄集合"""
    creates, describes, dynamic = [], {}, set()
    with open(path, encoding="utf-8") as f:
        lines = f.readlines()
    for idx, raw in enumerate(lines, 1):
        line = strip_comments(raw.rstrip("\n"))
        for m in RE_SET_TEXT.finditer(line):
            dynamic.add(m.group(1))
        for m in RE_DESCRIBE.finditer(line):
            handle = m.group(1)
            name = m.group(2)
            hint = m.group(3)
            describes.setdefault(handle, {"line": idx})
            if name is not None:
                describes[handle]["name"] = name.strip("`\"")
            if hint is not None:
                describes[handle]["hint"] = hint.strip("`\"")
        for m in RE_CREATE.finditer(line):
            kind = m.group(2) or m.group(3)
            handle = m.group(1)
            if kind not in CREATE_KINDS or kind in STRUCT_KINDS:
                continue
            tm = RE_TEXT_ARG.search(line)
            text = tm.group(1).strip("`\"") if tm else None
            creates.append((idx, handle, kind, text))
    return creates, describes, dynamic


def main():
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    list_only = "--list" in sys.argv
    total = named = 0
    violations, masked, warnings = [], [], []
    per_module = []
    for mod in MODULES:
        path = os.path.join(ROOT, mod)
        if not os.path.exists(path):
            print("MISS " + mod)
            continue
        creates, describes, dynamic = scan(path)
        kinds = {}
        for lineno, handle, kind, text in creates:
            if handle:
                kinds[handle] = (kind, lineno)
        m_total = m_named = m_gap = m_warn = 0
        for lineno, handle, kind, text in creates:
            if kind not in INPUT_KINDS and kind not in SELF_NAME_KINDS:
                continue  # canvas/progress/window 等：非本普查口径
            m_total += 1
            d = describes.get(handle) if handle else None
            has_name = bool(d and d.get("name"))
            if has_name:
                m_named += 1
                # 第二道：name 遮蔽动态文字（label/button 节点无 value 字段）
                if kind in TEXTUAL_KINDS and handle in dynamic:
                    masked.append("%s:%d: %s %s（name=`%s` 遮蔽 set_text 活文字，改 hint）"
                                  % (mod, d["line"], handle, kind, d["name"]))
                continue
            if kind in INPUT_KINDS:
                # checkbox/radio 带非空字面文字 = 自名，可过
                if kind in ("checkbox", "radio") and text:
                    m_named += 1
                    continue
                m_gap += 1
                violations.append("%s:%d: %s %s" % (
                    mod, lineno, handle or "<匿名>", kind))
            elif text:
                m_named += 1  # 按钮/标签：可见文字即 name
            elif d and d.get("hint"):
                m_named += 1  # 动态文本 + hint：推荐形态（name 槽留给活文字）
            elif handle:
                # 动态文本的具名按钮/标签：name 槽应留给活文字，建议 describe(hint:)
                m_warn += 1
                warnings.append("%s:%d: %s %s（动态/空文本，建议 describe(hint:)，name 槽留给文字）" % (
                    mod, lineno, handle, kind))
            else:
                m_named += 1  # 匿名动态文本件（多为测试脚手架/内联标签），不计
        total += m_total
        named += m_named
        per_module.append((mod, m_total, m_named, m_gap, m_warn))

    if list_only:
        for v in violations + masked:
            print(v)
        sys.exit(1 if (violations or masked) else 0)

    print("== describe 命名普查（docs/02 §8 纪律①：输入控件必须有 name；")
    print("   动态文字的 label/button 只可 hint——name 槽被占后活文字对自动化树不可见）==")
    print("%-22s %6s %6s %6s %6s" % ("模块", "控件", "已名", "缺名", "告警"))
    for mod, t, n, g, w in per_module:
        flag = "" if g == 0 else "  <-- 缺名"
        print("%-22s %6d %6d %6d %6d%s" % (mod, t, n, g, w, flag))
    print("%-22s %6d %6d %6d %6d" % ("合计", total, named,
                                      len(violations), len(warnings)))
    if violations:
        print("\n未命名输入件（必须补 gui.describe(name:)）：")
        for v in violations:
            print("  " + v)
    if masked:
        print("\nname 遮蔽动态文字（必须改 describe(hint:)，name 槽留给可见文字）：")
        for v in masked:
            print("  " + v)
    if warnings:
        print("\n告警（动态文本未描述，建议 hint，不计失败）：")
        for w in warnings:
            print("  " + w)
    if violations or masked:
        print("\n普查失败：缺名 %d · 遮蔽 %d" % (len(violations), len(masked)))
        sys.exit(1)
    print("\n普查通过：输入件全命名（%d/%d）· 无 name 遮蔽动态文字 · 告警 %d 条"
          % (named, total, len(warnings)))
    sys.exit(0)


if __name__ == "__main__":
    main()
