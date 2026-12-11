# mono_font.sh — TABBY_GUI_FONT 候选挑选（G8 部署侧固化的共用件）
#
# 用法：. tools/mono_font.sh   → 设 MONO_FONT（空串 = 没找到候选；不覆盖调用方已设的
#       TABBY_GUI_FONT——用户显式钉的永远优先）。调用方自行 export。
#
# 为什么需要：gui 回退链首 = 内置比例 Inter，Shell/Files 的按字符数补白在比例链首下
# 像素不对齐（spike1 ① 实测 FAIL）；链首只能由 TABBY_GUI_FONT 在进程启动时钉
# （插件加载期读一次 env，运行期无 API 可改——stdlib/gui.md「字体」节）。
# 候选 = docs/02 §7 平台清单：每平台取第一个存在的等宽字体文件。
#
# 纪律：只设 MONO_FONT/_mf_* 变量——**绝不动调用方的位置参数**（set -- 会吃掉
# 启动器的 "$@"，G8 首版就因此把候选清单当 vm 参数 exec 出去挂住）。

_mono_pick() {
    MONO_FONT="${TABBY_GUI_FONT:-}"
    [ -n "$MONO_FONT" ] && return 0
    case "$(uname -s)" in
        Darwin)
            for _mf_f in "/System/Library/Fonts/Menlo.ttc" \
                         "/System/Library/Fonts/Supplemental/Courier New.ttf"; do
                [ -f "$_mf_f" ] && { MONO_FONT="$_mf_f"; return 0; }
            done ;;
        MINGW*|MSYS*|CYGWIN*|Windows_NT)
            _mf_w="${WINDIR:-C:\\Windows}"
            _mf_w="${_mf_w//\\//}"
            for _mf_f in "$_mf_w/Fonts/consola.ttf" \
                         "$_mf_w/Fonts/CascadiaMono.ttf" \
                         "$_mf_w/Fonts/cournew.ttf"; do
                [ -f "$_mf_f" ] && { MONO_FONT="$_mf_f"; return 0; }
            done ;;
        *)
            for _mf_f in /usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf \
                         /usr/share/fonts/dejavu/DejaVuSansMono.ttf \
                         /usr/share/fonts/TTF/DejaVuSansMono.ttf \
                         /usr/share/fonts/truetype/noto/NotoSansMono-Regular.ttf \
                         /usr/share/fonts/noto/NotoSansMono-Regular.ttf; do
                [ -f "$_mf_f" ] && { MONO_FONT="$_mf_f"; return 0; }
            done ;;
    esac
    MONO_FONT=""
    return 0
}
_mono_pick
