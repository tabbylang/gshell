#!/usr/bin/env bash
# gshell.sh — gshell 启动器（G8 部署侧固化：等宽字体钉链首 + 产物/源码自适应）
#
# 用法：bash gshell.sh [gshell 参数…]        # 例：bash gshell.sh root@host
#       bash gshell.sh selfcheck              # 离线自检也走它（release_check ⑤ 用）
#
# 做两件事：
#   ① TABBY_GUI_FONT 未设时按平台候选清单（tools/mono_font.sh）钉等宽链首——gui 插件
#      加载期读一次 env，运行期改不了；不经过本启动器直跑 vm 会回到比例 Inter 链首，
#      Shell/Files 列错位（spike1 ①）。用户已设 TABBY_GUI_FONT 则尊重不覆盖。
#   ② 有打包产物 .t 跑产物，没有则回退直跑 main.tb（开发态）。
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"

# 工具链：env TABBY_BIN 优先；其次脚本同级 vm；再回退同级 Tabby 仓库（与 build.sh 同约定）
if [ -n "${TABBY_BIN:-}" ]; then
    :
elif [ -f "$HERE/vm" ] || [ -f "$HERE/vm.exe" ]; then
    TABBY_BIN="$HERE"
else
    TABBY_BIN="$(cd "$HERE/../../Tabby/bin" 2>/dev/null && pwd)"
fi
TABBY_BIN="${TABBY_BIN//\\//}"
TABBY_BIN="${TABBY_BIN%/}"
case "$(uname -s)" in
    MINGW*|MSYS*|CYGWIN*|Windows_NT) EXE=.exe ;;
    *) EXE="" ;;
esac
[ -f "$TABBY_BIN/vm$EXE" ] || EXE=.exe
VM="$TABBY_BIN/vm$EXE"
if [ ! -f "$VM" ]; then
    echo "gshell: 找不到 vm（设 TABBY_BIN 环境变量指向 Tabby bin 目录）" >&2
    exit 1
fi

# ① 等宽链首（用户已钉则不覆盖）
. "$HERE/tools/mono_font.sh"
if [ -n "$MONO_FONT" ]; then
    export TABBY_GUI_FONT="$MONO_FONT"
else
    echo "gshell: 警告: 未找到等宽字体候选且 TABBY_GUI_FONT 未设——Shell/Files 列将错位" >&2
fi

# ② 产物优先，源码回退
PKG=$(ls -1 "$HERE"/*.t 2>/dev/null | head -1)
if [ -n "$PKG" ]; then
    exec "$VM" "$PKG" "$@"
fi
exec "$VM" "$HERE/main.tb" "$@"
