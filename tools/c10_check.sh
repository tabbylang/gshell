#!/bin/sh
# c10_check.sh — C10 快照零改动校验（docs/00 §2/§3）
# 快照文件与 Shell 基线 5f3df6b 逐字节一致；任何差异即失败。
# 用法：sh tools/c10_check.sh   （在 gshell 根目录或任意目录均可）

set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
# Shell 基线仓库：默认自动探测同级 Shell / myssh（项目曾改名），可用 SHELL_REPO 覆盖。
if [ -n "${SHELL_REPO:-}" ]; then
    :
elif [ -d "$ROOT/../Shell/.git" ]; then
    SHELL_REPO="$ROOT/../Shell"
elif [ -d "$ROOT/../myssh/.git" ]; then
    SHELL_REPO="$ROOT/../myssh"
else
    SHELL_REPO="$ROOT/../Shell"
fi
# 基线提交：3e8bd84 = 5e76c1c + shfs 下载终结判定修复（exit-status 可先于缓冲数据到达——
# gshell G3 live 发现文件静默截断，按 docs/00 §10 ADR-1 双打纪律回灌 myssh 并 bump 基线于此。
# 前史：5e76c1c = 5f3df6b + 同进程二次连接修复（crypto session_id 重置，G2 双打）。
BASE=3e8bd84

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
