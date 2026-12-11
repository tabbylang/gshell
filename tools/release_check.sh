#!/usr/bin/env bash
# release_check.sh — gshell 发布验收（docs/04 G7 验收项的离线部分，一条命令全跑）：
#   ① C10 快照零改动校验        ② describe 命名普查
#   ③ 纯 CLI 三形态（--version/--help/--selftest）直跑与打包**两形态**对拍
#   ④ offscreen selfcheck 两形态
# 真机项（journey/e2e* 套件）不在本脚本——见 docs/04 G7 交付注记与 README「测试」。
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"

TABBY_BIN="${TABBY_BIN:-$(cd "$ROOT/../../Tabby/bin" 2>/dev/null && pwd)}"
TABBY_BIN="${TABBY_BIN//\\//}"
TABBY_BIN="${TABBY_BIN%/}"
case "$(uname -s)" in
    MINGW*|MSYS*|CYGWIN*|Windows_NT) EXE=.exe ;;
    *) EXE="" ;;
esac
[ -f "$TABBY_BIN/vm$EXE" ] || EXE=.exe
VM="$TABBY_BIN/vm$EXE"

PKG=$(ls -1 "$ROOT"/*.t 2>/dev/null | head -1)

# G8：等宽链首候选（selfcheck 等宽项的前提；用户已设 TABBY_GUI_FONT 优先）
. "$ROOT/tools/mono_font.sh"

PASS=0
FAILN=0
step() {  # step <名称> <命令...>
    local name="$1"; shift
    if "$@" >/tmp/g7_rc_out.txt 2>&1; then
        PASS=$((PASS+1)); echo "ok    $name"
    else
        FAILN=$((FAILN+1)); echo "FAIL  $name"; sed 's/^/      | /' /tmp/g7_rc_out.txt | tail -8
    fi
}
step_grep() {  # step_grep <名称> <期望子串> <命令...>
    local name="$1"; local want="$2"; shift 2
    if "$@" >/tmp/g7_rc_out.txt 2>&1 && grep -qF "$want" /tmp/g7_rc_out.txt; then
        PASS=$((PASS+1)); echo "ok    $name"
    else
        FAILN=$((FAILN+1)); echo "FAIL  $name（期望含: $want）"; sed 's/^/      | /' /tmp/g7_rc_out.txt | tail -8
    fi
}

echo "== gshell 发布验收（$VM）=="
echo "产物: ${PKG:-<缺——先 build>}"

# ① 快照纪律 + ② 命名普查
step "C10 快照零改动（17 文件 vs Shell @3d3debc）" sh tools/c10_check.sh
step "describe 命名普查（166 控件）" python tools/describe_census.py

# ③ 纯 CLI 三形态 × 两形态（直跑源码 / 打包产物）——G6 CLI 面，G7 分发验收
VER=$(grep -m1 "^const string GSHELL_VERSION" main.tb | sed 's/.*`\([^`]*\)`.*/\1/')
step_grep "直跑 --version" "gshell $VER" "$VM" main.tb --version
step_grep "直跑 --help" "用法" "$VM" main.tb --help
step "直跑 --selftest" "$VM" main.tb --selftest
if [ -n "$PKG" ]; then
    step_grep "产物 --version" "gshell $VER" "$VM" "$PKG" --version
    step_grep "产物 --help" "用法" "$VM" "$PKG" --help
    step "产物 --selftest" "$VM" "$PKG" --selftest
    # ④ offscreen selfcheck 两形态（G8：钉等宽链首——selfcheck 含等宽项，未钉必 FAIL）
    step_grep "直跑 selfcheck（offscreen）" "FAIL=0" env TABBY_GUI_FONT="$MONO_FONT" SDL_VIDEO_DRIVER=offscreen "$VM" main.tb selfcheck
    step_grep "产物 selfcheck（offscreen）" "FAIL=0" env TABBY_GUI_FONT="$MONO_FONT" SDL_VIDEO_DRIVER=offscreen "$VM" "$PKG" selfcheck
else
    echo "SKIP  产物三项 + 产物 selfcheck（无 .t——先 bash build.sh）"
    FAILN=$((FAILN+1))
fi

# ⑤ 启动器钉链首（G8）：gshell.sh 自设 env 跑 selfcheck 应全绿；负向对照——卸 env 直跑
#    产物，selfcheck 必须报等宽 FAIL（判定失效即此处红）
step_grep "启动器 gshell.sh selfcheck（offscreen·链首已钉）" "FAIL=0" env SDL_VIDEO_DRIVER=offscreen bash gshell.sh selfcheck
# Windows 加测 gshell.bat（cmd 解析面：.bat 必须纯 ASCII——GBK 码页下 UTF-8 中文注释会
# 拆行炸解析，用户真机实测踩过；此处经 cmd /c 真跑一遍挡住回归）
case "$(uname -s)" in
    MINGW*|MSYS*|CYGWIN*|Windows_NT)
        ROOT_W="$(cygpath -w "$ROOT")"
        step_grep "启动器 gshell.bat selfcheck（offscreen·cmd 解析+链首已钉）" "FAIL=0" cmd //c "set SDL_VIDEO_DRIVER=offscreen&& ${ROOT_W}\\gshell.bat selfcheck" ;;
esac
if [ -n "$PKG" ]; then
    env -u TABBY_GUI_FONT SDL_VIDEO_DRIVER=offscreen "$VM" "$PKG" selfcheck >/tmp/g7_rc_neg.txt 2>&1
    if grep -qF "FAIL  等宽链首已钉" /tmp/g7_rc_neg.txt; then
        PASS=$((PASS+1)); echo "ok    未钉链首负向对照（selfcheck 报等宽 FAIL）"
    else
        FAILN=$((FAILN+1)); echo "FAIL  未钉链首负向对照（缺等宽 FAIL 行）"; sed 's/^/      | /' /tmp/g7_rc_neg.txt | tail -8
    fi
else
    echo "SKIP  未钉链首负向对照（无 .t）"
fi

echo ""
echo "发布验收小结: PASS=$PASS FAIL=$FAILN"
[ "$FAILN" -eq 0 ] || exit 1
exit 0
