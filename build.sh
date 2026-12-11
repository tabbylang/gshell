#!/usr/bin/env bash
# build.sh — gshell 构建（Linux x86-64 / WSL2 / macOS；Windows 走 build.bat 或本脚本 Git Bash）
# 三段式工具链：cl 逐模块编译 → mk 打包 → 单 .t 产物（零二进制附件，docs/00 §5.1）。
# .t 为平台无关字节码：Windows 构建的产物在 Linux/macOS vm 上照跑（gui 原生插件由
# VM 运行期按平台解析 $TABBY_BIN/plugins/gui.{dll,so,dylib}——G0 R4 装配结论）。
set -e
echo "=== gshell Build ==="

HERE="$(cd "$(dirname "$0")" && pwd)"

# 工具链：env TABBY_BIN 优先；默认取同级 Tabby 仓库（与 main.manifest dep_path 同约定）
TABBY_BIN="${TABBY_BIN:-$(cd "$HERE/../../Tabby/bin" 2>/dev/null && pwd)}"
TABBY_BIN="${TABBY_BIN//\\//}"
TABBY_BIN="${TABBY_BIN%/}"
if [ -z "$TABBY_BIN" ] || [ ! -d "$TABBY_BIN" ]; then
    echo "找不到 Tabby 工具链：设 TABBY_BIN 环境变量（指向 bin 目录）" >&2
    exit 1
fi

# 平台后缀：Windows（Git Bash/MSYS）用 .exe；Linux/macOS 用原生二进制
case "$(uname -s)" in
    MINGW*|MSYS*|CYGWIN*|Windows_NT) EXE=.exe ;;
    *) EXE="" ;;
esac
if [ ! -x "$TABBY_BIN/cl$EXE" ] && [ ! -f "$TABBY_BIN/cl$EXE" ]; then
    # Linux 侧若无原生 cl，回退 .exe（WSL interop）
    EXE=.exe
fi
echo "工具链: $TABBY_BIN (cl$EXE)"

echo "[1/3] 清理旧 .tbc ..."
rm -f "$HERE"/.tbc/*.tbc

echo "[2/3] 编译模块 ..."
MODS="main gui_bus connmgr view_shell view_files view_tasks view_ports
view_mirror view_command agent_ui vt
ssh_wire ssh_crypto ssh_transport ssh_keys ssh_auth ssh_channel ssh_conn
sftp shfs scp fwd agent_proto agent_client tasks config ansi"
for m in $MODS; do
    "$TABBY_BIN/cl$EXE" "$HERE/$m.tb"
done

echo "[3/3] 打包 ..."
"$TABBY_BIN/mk$EXE" "$HERE/main.manifest"

echo ""
echo "=== Build complete ==="
ls -1 "$HERE"/*.t
echo "运行:  $TABBY_BIN/vm$EXE gshell_com.tabbyprojects.gshell_0.1.0.t [user@server]"
echo "验收:  bash tools/release_check.sh"
