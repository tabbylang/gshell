#!/bin/sh
# c10_check.sh — C10 快照零改动校验（docs/00 §2/§3）
# 快照文件与 Shell 基线 5f3df6b 逐字节一致；任何差异即失败。
# 用法：sh tools/c10_check.sh   （在 gshell 根目录或任意目录均可）

set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
SHELL_REPO="${SHELL_REPO:-$ROOT/../Shell}"
BASE=5f3df6b

FILES="ssh_wire.tb ssh_crypto.tb ssh_transport.tb ssh_keys.tb ssh_auth.tb
ssh_channel.tb ssh_conn.tb sftp.tb shfs.tb scp.tb fwd.tb
agent_proto.tb agent_client.tb tasks.tb config.tb ansi.tb
agent.sh"

fail=0
for f in $FILES; do
    if ! git -C "$SHELL_REPO" cat-file -e "$BASE:$f" 2>/dev/null; then
        echo "MISS $f — Shell 基线中不存在该文件"
        fail=1
        continue
    fi
    if git -C "$SHELL_REPO" show "$BASE:$f" | cmp -s - "$ROOT/$f"; then
        echo "OK   $f"
    else
        echo "DIFF $f"
        fail=1
    fi
done

if [ "$fail" -ne 0 ]; then
    echo "C10 校验失败：快照与 Shell @$BASE 不一致"
    exit 1
fi
echo "C10 校验通过：17 个快照文件与 Shell @$BASE 逐字节一致"
