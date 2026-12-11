#!/usr/bin/env bash
# regress.sh — gshell 全量离线回归，一条命令（docs/04 G7 验收：快照套件 + vt golden +
# GUI 离线 E2E 一次通过；不含真机项——journey/e2e* 见 README「测试」）。
#
# 用法：bash tools/regress.sh            # 全量（含 vt 压力，约 5 分钟）
#       bash tools/regress.sh --fast     # 跳过 vt 压力套（约 3 分钟）
#
# 三段：
#   A. 快照回归 —— Shell（myssh）离线套件零修改跑在 gshell 快照副本（TABBY_PATH 指过来，
#      docs/00 §8；C10 零改动纪律是这条成立的前提）
#   B. gshell 自有 —— vt golden/键码/压力、view_files 纯函数+GUI、main 四自检（offscreen）
#   C. 工具件 —— C10 快照校验、describe 命名普查
set -u
FAST=0
[ "${1:-}" = "--fast" ] && FAST=1

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT" || exit 1

# Shell 基线仓库（与 c10_check.sh 同探测规则）
if [ -n "${SHELL_REPO:-}" ]; then
    :
elif [ -d "$ROOT/../Shell/.git" ]; then
    SHELL_REPO="$ROOT/../Shell"
elif [ -d "$ROOT/../myssh/.git" ]; then
    SHELL_REPO="$ROOT/../myssh"
else
    SHELL_REPO=""
fi

TABBY_BIN="${TABBY_BIN:-$(cd "$ROOT/../../Tabby/bin" 2>/dev/null && pwd)}"
TABBY_BIN="${TABBY_BIN//\\//}"
TABBY_BIN="${TABBY_BIN%/}"
case "$(uname -s)" in
    MINGW*|MSYS*|CYGWIN*|Windows_NT) EXE=.exe ;;
    *) EXE="" ;;
esac
[ -f "$TABBY_BIN/vm$EXE" ] || EXE=.exe
VM="$TABBY_BIN/vm$EXE"
OUT=/tmp/gshell_regress_out.txt

# G8：等宽链首钉住（selfcheck 等宽项 + GUI 截图对齐的前提）；用户已设 TABBY_GUI_FONT 优先
. "$ROOT/tools/mono_font.sh"
export TABBY_GUI_FONT="${TABBY_GUI_FONT:-$MONO_FONT}"

PASS_SUITES=0
FAIL_SUITES=0
SKIP_SUITES=0
TOTAL_ITEMS=0

# run <标签> <工作目录> <命令...>：跑一套，按输出口径判定（两套口径：`pass=N fail=N` /
# `PASS N FAIL N`），抽取项数入总计；无小结行（崩溃/超时）按失败计。
run() {
    local label="$1"; local wd="$2"; shift 2
    local t0=$(date +%s)
    (cd "$wd" && "$@" >"$OUT" 2>&1)
    local dt=$(( $(date +%s) - t0 ))
    if grep -aqE "FAIL [1-9]|fail=[1-9]|FAIL=[1-9]|fail [1-9]" "$OUT"; then
        FAIL_SUITES=$((FAIL_SUITES+1))
        echo "FAIL  $label  (${dt}s)"
        grep -E "^ *(FAIL|fail|✗)" "$OUT" | head -5 | sed 's/^/      | /'
        return
    fi
    if ! grep -aqE "fail=0|FAIL 0|FAIL=0|fail 0" "$OUT"; then
        FAIL_SUITES=$((FAIL_SUITES+1))
        echo "FAIL  $label  (${dt}s) —— 无小结行（崩溃？）"
        tail -5 "$OUT" | sed 's/^/      | /'
        return
    fi
    local n
    n=$(grep -aoE "(pass|PASS)[=: ]+[0-9]+" "$OUT" | grep -oE "[0-9]+" | tail -1)
    [ -z "$n" ] && n=0
    TOTAL_ITEMS=$((TOTAL_ITEMS+n))
    PASS_SUITES=$((PASS_SUITES+1))
    echo "ok    $label  (${n} 项, ${dt}s)"
}

echo "== gshell 全量离线回归（vm=$VM）=="
echo ""
echo "-- A. 快照回归（Shell 套件 × gshell 副本，TABBY_PATH=$ROOT）--"
if [ -z "$SHELL_REPO" ]; then
    echo "SKIP  未找到 Shell/myssh 仓库（设 SHELL_REPO 覆盖）"
    SKIP_SUITES=$((SKIP_SUITES+1))
else
    for t in test_wire test_crypto test_transport test_auth test_channel test_keys \
             test_config test_tasks test_sftp test_shfs test_scp test_fwd \
             test_reconnect_race test_agent_client test_agent_proto; do
        run "快照 $t" "$SHELL_REPO" env TABBY_PATH="$ROOT" "$VM" "testcase/$t.tb"
    done
    # agent.sh 行为套（需 WSL dash——G5 口径；无 WSL 环境跳过不计失败）
    if command -v wsl >/dev/null 2>&1; then
        to_wsl() { local p="${1//\\//}"; echo "$p" | sed -E 's|^/([a-zA-Z])/|/mnt/\L\1/|; s|^([a-zA-Z]):|/mnt/\L\1|'; }
        WSL_REPO=$(to_wsl "$SHELL_REPO")
        WSL_ROOT=$(to_wsl "$ROOT")
        WSL_VM="$(to_wsl "$TABBY_BIN")/vm"
        if wsl -e bash -lc "cd '$WSL_REPO' && TABBY_PATH='$WSL_ROOT' '$WSL_VM' testcase/test_agent_sh.tb" >"$OUT" 2>&1; then
            if grep -aqE "fail=0|FAIL 0|FAIL=0|fail 0" "$OUT" && ! grep -aqE "FAIL [1-9]|fail=[1-9]|FAIL=[1-9]" "$OUT"; then
                n=$(grep -aoE "(pass|PASS)[=: ]+[0-9]+" "$OUT" | grep -oE "[0-9]+" | tail -1)
                TOTAL_ITEMS=$((TOTAL_ITEMS+${n:-0}))
                PASS_SUITES=$((PASS_SUITES+1))
                echo "ok    快照 test_agent_sh（WSL dash）  (${n:-?} 项)"
            else
                FAIL_SUITES=$((FAIL_SUITES+1)); echo "FAIL  快照 test_agent_sh（WSL dash）"; tail -5 "$OUT" | sed 's/^/      | /'
            fi
        else
            echo "SKIP  快照 test_agent_sh（WSL 内不可跑）"
            SKIP_SUITES=$((SKIP_SUITES+1))
        fi
    else
        echo "SKIP  快照 test_agent_sh（无 WSL）"
        SKIP_SUITES=$((SKIP_SUITES+1))
    fi
fi

echo ""
echo "-- B. gshell 自有（vt / view_files / main 四自检）--"
run "vt golden 回放" "$ROOT" env TABBY_PATH="$ROOT" "$VM" testcase/test_vt_golden.tb
run "vt 键码表" "$ROOT" env TABBY_PATH="$ROOT" "$VM" testcase/test_vt_keys.tb
if [ "$FAST" -eq 0 ]; then
    run "vt 压力（yes/大输出/脏区批报）" "$ROOT" env TABBY_PATH="$ROOT" "$VM" testcase/test_vt_stress.tb
else
    echo "SKIP  vt 压力（--fast）"
    SKIP_SUITES=$((SKIP_SUITES+1))
fi
run "view_files 纯函数" "$ROOT" env TABBY_PATH="$ROOT" "$VM" testcase/test_view_files.tb
run "view_files GUI（offscreen）" "$ROOT" env TABBY_PATH="$ROOT" SDL_VIDEO_DRIVER=offscreen "$VM" testcase/test_view_files_gui.tb
run "main selfcheck（offscreen）" "$ROOT" env SDL_VIDEO_DRIVER=offscreen "$VM" main.tb selfcheck
run "main g4check（offscreen）" "$ROOT" env SDL_VIDEO_DRIVER=offscreen "$VM" main.tb g4check
run "main g5check（offscreen）" "$ROOT" env SDL_VIDEO_DRIVER=offscreen "$VM" main.tb g5check
run "main g6check（offscreen）" "$ROOT" env SDL_VIDEO_DRIVER=offscreen "$VM" main.tb g6check

echo ""
echo "-- C. 工具件 --"
if sh tools/c10_check.sh >/tmp/g7_c10.txt 2>&1; then
    PASS_SUITES=$((PASS_SUITES+1)); echo "ok    C10 快照零改动校验"
else
    FAIL_SUITES=$((FAIL_SUITES+1)); echo "FAIL  C10 快照零改动校验"; tail -5 /tmp/g7_c10.txt | sed 's/^/      | /'
fi
if python tools/describe_census.py >/tmp/g7_census.txt 2>&1; then
    PASS_SUITES=$((PASS_SUITES+1)); echo "ok    describe 命名普查"
else
    FAIL_SUITES=$((FAIL_SUITES+1)); echo "FAIL  describe 命名普查"; tail -8 /tmp/g7_census.txt | sed 's/^/      | /'
fi

echo ""
echo "== 回归小结: 套件 PASS=$PASS_SUITES FAIL=$FAIL_SUITES SKIP=$SKIP_SUITES · 累计断言 $TOTAL_ITEMS 项 =="
[ "$FAIL_SUITES" -eq 0 ] || exit 1
exit 0
