#!/usr/bin/env python3
# gen_vt_golden.py — 生成 vt golden 语料 testcase/vt_golden/*.in（精确字节）。
# 每个 case 的注释 = 设计判点（vt_design.md / docs/01）；.txt 期望由 runner -w 生成后逐条人工复核锁定。
import os

OUT = os.path.join(os.path.dirname(__file__), "..", "testcase", "vt_golden")

cases = {}

def case(name, data):
    assert name not in cases, name
    cases[name] = data

# —— C0（≥3 配额，做 4）——
case("c0_bs_ht", "abc\x08\x08X\tZ")                       # BS 回退覆盖 b；HT 停 col8
case("c0_del_nul", "a\x7fb\x00c\x06d")                     # DEL/NUL/ENQ 吞 → abcd
case("c0_vt_ff", "l1\x0bl2\x0cl3")                        # VT/FF 同 LF → 3 行
case("c0_bel", "x\x07y\x07z")                             # BEL 计数 2

# —— ESC 单字符（≥3，做 5）——
case("esc_save_restore", "ab\x1b7XY\x1b8Z")                # DECSC/DECRC：Z 落 col2 → abZY
case("esc_ind_ri", "x\x1bDy\x1bMz")                       # IND 下行；RI 上行
case("esc_nel", "ab\x1bEcd")                              # NEL = CR+LF
case("esc_charset", "\x1b(0lqk\x1b(Bmnp")                  # DEC 映射 l q k；切回 ASCII
case("esc_hts", "\x1b[5H\x1bHx\ty")                       # ESC H = HTS 置 col4

# —— CSI 光标（≥3）——
case("cursor_cup", "\x1b[3;5HX\x1b[2;3fY\x1b[4dZ\x1b[6Gq")  # CUP/HVP/f/d/G
case("cursor_moves", "X\x1b[B\x1b[C Y\x1b[A\x1b[D!\x1b[E#\x1b[F@")
case("cursor_wrap_pending", "abcdefghij" * 8 + "AB")       # 80 格满挂起，第 81 字符换行

# —— 擦除/插删（≥3，做 4）——
case("erase_el", "HELLO WORLD\x1b[6K\x1b[5H\x1b[1Kx\x1b[2Ky") # EL0（cursor 起含）/EL1/EL2
case("erase_ed", "r1r2r3\x1b[2;2Hx\x1b[0J")                # ED0：cursor 起（含）到屏末
case("erase_ich_dch", "ABCDE\x1b[2@\x1b[2;1HFGHIJ\x1b[2P")   # IRM off：ICH 覆盖；DCH 左移
case("erase_il_dl", "row1\x1b[2L\x1b[3;1Hx\x1b[1M")        # IL 插 blank 行；DL 删行

# —— 滚动区（≥6，做 6）——
case("region_full_scroll", "line1\nline2\nline3\x1b[24;1HX\n")  # 底行 LF → 顶行进回看
case("region_sub", "\x1b[3;10rAAA\nBBB\nCCC\nDDD\x1b[10;1HZZZ\n")  # 区内滚动，屏顶行不动、不进回看
case("region_decom_home", "\x1b[?6h\x1b[3;10rAA\x1b[HBB")   # DECOM：home = 区顶
case("region_ri_scroll", "\x1b[3;10r\x1b[HAA\nBB\x1bM")      # RI 在区顶 → 区下滚
case("region_il_dl", "\x1b[2;1Hp1\np2\np3\x1b[2;1H\x1b[1L\x1b[3;1H\x1b[1M")
case("region_wrap_scroll", "\x1b[3;6r\x1b[3;1H" + "abcdefghij" * 3 + "xy")  # 区内 delayed-wrap → 滚动

# —— 备用屏族（≥6，做 7）——
case("alt_1049_enter", "mainline\n\x1b[?1049halt")           # 主屏进回看；alt 清空+home；1049 存光标
case("alt_1049_roundtrip", "mainline\n\x1b[?1049halt1\nalt2\x1b[?1049lback")  # 回主屏（内容保留），alt 丢弃
case("alt_1047", "mainline\n\x1b[?1047halt")                 # 切+清+home，不存光标
case("alt_47", "mainline\n\x1b[47halt")
case("alt_exit", "\x1b[?1049hmain\x1b[?1049lalt")            # 退：回主（不追加回看）
case("alt_scroll_no_sb", "\x1b[?1049hhdr\n" + "\n".join("r%d" % i for i in range(30)) + "\x1b[Htop")  # alt 滚动不进回看
case("alt_reenter", "\x1b[?1049hA\x1b[?1049lB\x1b[?1049hC")  # 重进：主屏再整屏进回看

# —— SGR + 调色板（≥8，做 8）——
case("sgr_basic", "\x1b[31mRED\x1b[0m \x1b[34;1mBLUE-BOLD\x1b[0m \x1b[7mREV\x1b[0m normal")
case("sgr_off_codes", "\x1b[1;4;7mX\x1b[22mY\x1b[24mZ\x1b[27mW")   # 21-29 逐一关闭
case("sgr_bright", "\x1b[91mBRIGHT-RED\x1b[100m BG-BRIGHT-BLUE\x1b[0m")
case("sgr_palette256", "\x1b[38;5;208mORANGE\x1b[0m\x1b[48;5;21m BG\x1b[0m")
case("sgr_truecolor", "\x1b[38;2;255;136;0mTCTEXT\x1b[0m normal")
case("sgr_osc4", "\x1b]4;5;aabbcc\x07\x1b[38;5;5mPALETTE5\x1b[0m")
case("sgr_osc_colors", "\x1b]10;112233\x07\x1b]11;445566\x07\x1b]12;778899\x07text\x1b]110\x07\x1b]111\x07")
case("sgr_attrs_all", "\x1b[1;2;3;4;5;7;8;9mall\x1b[0mreset")

# —— UTF-8 / CJK / 宽（≥8，做 8）——
case("utf8_basic", "café 中文 ☺test")                       # 2/3 字节 + Ambiguous ☺=1
case("utf8_combining", "ééz")                         # 组合附标并入前格（é+◌́）
case("utf8_vs16", "☺️A")                          # VS16 提升 ☺ 为 2 列（R7）
case("utf8_cjk_wide", "中文テスト한국어")                    # 全 W
case("utf8_fullwidth", "ａｂ（）￥")                        # FF 区 W
case("utf8_emoji", "😀😁🤣x")                             # emoji W 区
case("utf8_mixed_grid", "ab中cd日ef")                       # 混排对齐
case("utf8_kanaHangul", "アイウエオ가나다")                   # W

# —— UTF-8 中途 C0（≥3，做 3）——
case("c0mid_utf8_bs", "中\x08ab")                           # 多字节中间 BS：立即执行
case("c0mid_utf8_cr_lf", "中\x0dX\x0aY")                    # CR/LF 立即
case("c0mid_utf8_bel_ht", "日\x07\x09Z")                    # BEL/HT 立即

# —— 未知吞并（≥4，做 4）——
case("unk_csi_final", "\x1b[?1045h\x1b[?77hpure")            # 未知私有模式吞并
case("unk_csi_cpr", "\x1b[2;3Rtext")                        # CPR 收到：吞并记录
case("unk_esc_inter", "\x1b#3\x1b(Apure")                   # 非子集设计字符吞
case("unk_c1_raw", "\x9bHpure")                             # C1（真字节）：吞并记录
case("unk_dcs", "\x1bPq;t;1;1;1;0\x1b\\pure")           # DCS 整段吞

# —— 模式族（≥3，做 3）——
case("mode_decckm", "\x1b[?1h\x1b[?7l\x1b[HAA\x1b[3;3HB")   # DECCKM/DECAWM off 记录
case("mode_decom", "\x1b[?6h\x1b[H\x1b[3;10r\x1b[HAA")      # DECOM 后 home = 区顶
case("mode_set_reset", "\x1b[?6h\x1b[?6l\x1b[3;10rAA")      # 设后复位 → home 屏顶
case("mode_mouse_paste", "\x1b[?1000;1006;2004h\x1b[?25lcursor-hidden")

# —— 回看/resize（≥3，做 3）——
case("sb_scrollback_fill", "\n".join("row%d" % i for i in range(30)))  # 屏 24 + 回看 6
case("sb_ed3_clear", "\n".join("row%d" % i for i in range(30)) + "\x1b[3J")  # ED3 清回看
case("sb_resize_wrap", "\x1b[8;20tignore\nrow\n")           # （resize 走 API，golden 只测 feed；见 test_vt_resize）

# —— 回放子集（vim/htop/ls/vttest，≥3，做 4）——
case("replay_ls_color", "\x1b[0m\x1b[01;34mdir\x1b[0m  \x1b[01;32mexe\x1b[0m\nplain\n")
case("replay_vim_screen", "\x1b[?1049h\x1b[H\x1b[2Jvim~\n~\n\x1b[7m -- INSERT --\x1b[0m\x1b[Hv")
case("replay_htop_boxes", "\x1b(0tqquk\x1b(B\n\x1b(0x hello world x\x1b(B\n\x1b(0mnnnjk")
case("replay_vttest_charset", "\x1b(0abfnmqxjk\x1b(B|clean")

# —— 键码表（golden 走 encode 测试，这里各录一条代表性回显）——
case("keys_arrows", "\x1b[HOK")                             # 编码测试见 test_vt_keys.tb
case("keys_ss3_decckm", "\x1b[?1h\x1b[HOK")

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for name, data in sorted(cases.items()):
        with open(os.path.join(OUT, name + ".in"), "wb") as f:
            f.write(data.encode("utf-8"))
    print("cases:", len(cases))
