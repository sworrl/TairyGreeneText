import json
import os
import re
import shutil
import subprocess
import tempfile
import uuid
from PIL import Image, ImageDraw, ImageFont

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(REPO_ROOT, "docs", "screenshots")
TGT_EXE = os.path.join(REPO_ROOT, "target", "release", "tgt.exe")
THEMES_JSON = os.path.join(REPO_ROOT, "themes", "themes.json")

FONT_REG_PATH = r"C:\Windows\Fonts\consola.ttf"
FONT_BOLD_PATH = r"C:\Windows\Fonts\consolab.ttf"

ESC = "\x1b"
RESET = "\x1b[0m"


def xterm_rgb(idx: int):
    basic = [
        (12, 12, 12), (197, 15, 31), (19, 161, 14), (193, 156, 0),
        (0, 55, 218), (136, 23, 152), (58, 150, 221), (204, 204, 204),
        (118, 118, 118), (231, 72, 86), (22, 198, 12), (249, 241, 165),
        (59, 120, 255), (180, 0, 158), (97, 214, 214), (242, 242, 242),
    ]
    if idx < 16:
        return basic[max(0, idx)]
    if idx < 232:
        n = idx - 16
        levels = [0, 95, 135, 175, 215, 255]
        return (levels[n // 36], levels[(n // 6) % 6], levels[n % 6])
    v = 8 + (idx - 232) * 10
    return (v, v, v)


def parse_ansi_lines(lines, default_fg=(235, 238, 244), default_bg=None):
    """Parse ANSI SGR sequences into list of runs: [(text, fg_rgb, bg_rgb_or_none, bold)]."""
    sgr_re = re.compile(r"\x1b\[([0-9;]*)m")
    parsed_lines = []
    for line in lines:
        fg = default_fg
        bg = default_bg
        bold = False
        runs = []
        pos = 0
        for m in sgr_re.finditer(line):
            if m.start() > pos:
                runs.append((line[pos:m.start()], fg, bg, bold))
            params_raw = m.group(1)
            params = [int(p) if p else 0 for p in params_raw.split(";")] if params_raw else [0]
            i = 0
            while i < len(params):
                p = params[i]
                if p == 0:
                    fg = default_fg
                    bg = default_bg
                    bold = False
                elif p == 1:
                    bold = True
                elif p == 22:
                    bold = False
                elif p == 39:
                    fg = default_fg
                elif p == 49:
                    bg = default_bg
                elif 30 <= p <= 37:
                    fg = xterm_rgb(p - 30)
                elif 90 <= p <= 97:
                    fg = xterm_rgb(p - 90 + 8)
                elif 40 <= p <= 47:
                    bg = xterm_rgb(p - 40)
                elif 100 <= p <= 107:
                    bg = xterm_rgb(p - 100 + 8)
                elif p == 38 and i + 2 < len(params) and params[i + 1] == 5:
                    fg = xterm_rgb(params[i + 2])
                    i += 2
                elif p == 48 and i + 2 < len(params) and params[i + 1] == 5:
                    bg = xterm_rgb(params[i + 2])
                    i += 2
                i += 1
            pos = m.end()
        if pos < len(line):
            runs.append((line[pos:], fg, bg, bold))
        parsed_lines.append(runs)
    return parsed_lines


def render_terminal_png(
    lines,
    out_path,
    title="Windows PowerShell",
    bg_rgb=(12, 14, 18),
    fg_rgb=(235, 238, 244),
    font_size=19,
    min_cols=88,
):
    font_reg = ImageFont.truetype(FONT_REG_PATH, font_size)
    font_bold = ImageFont.truetype(FONT_BOLD_PATH, font_size)
    font_ui = ImageFont.truetype(FONT_REG_PATH, 14)

    char_w = max(10, int(round(font_reg.getlength("M"))))
    line_h = int(font_size * 1.42)

    parsed = parse_ansi_lines(lines, default_fg=fg_rgb, default_bg=None)
    max_chars = max(
        [min_cols] + [sum(len(txt) for txt, _, _, _ in row) for row in parsed]
    )

    pad_x = 26
    pad_y = 22
    title_h = 40
    content_w = max_chars * char_w + pad_x * 2
    content_h = len(parsed) * line_h + pad_y * 2
    width = content_w
    height = title_h + content_h

    img = Image.new("RGB", (width, height), bg_rgb)
    draw = ImageDraw.Draw(img)

    # Chrome title bar
    chrome_bg = (26, 29, 36)
    tab_bg = bg_rgb
    tab_w = min(width - 130, max(240, int(round(font_ui.getlength(title))) + 38))
    draw.rectangle([(0, 0), (width, title_h)], fill=chrome_bg)
    draw.rounded_rectangle([(12, 7), (12 + tab_w, title_h)], radius=6, fill=tab_bg)
    draw.text((28, 13), title, font=font_ui, fill=(220, 224, 232))

    # Minimal window buttons (minimize, maximize, close)
    btn_y = title_h // 2
    draw.line([(width - 96, btn_y), (width - 84, btn_y)], fill=(170, 175, 185), width=1)
    draw.rectangle([(width - 62, btn_y - 5), (width - 52, btn_y + 5)], outline=(170, 175, 185), width=1)
    draw.line([(width - 30, btn_y - 5), (width - 20, btn_y + 5)], fill=(200, 110, 110), width=2)
    draw.line([(width - 30, btn_y + 5), (width - 20, btn_y - 5)], fill=(200, 110, 110), width=2)

    # Subtle outer border
    draw.rectangle([(0, 0), (width - 1, height - 1)], outline=(52, 58, 70), width=1)

    y = title_h + pad_y
    for row in parsed:
        x = pad_x
        for txt, rfg, rbg, bold in row:
            fnt = font_bold if bold else font_reg
            if rbg is not None:
                draw.rectangle([(x, y - 2), (x + len(txt) * char_w, y + line_h - 4)], fill=rbg)
            for ch in txt:
                if ch != " ":
                    draw.text((x, y), ch, font=fnt, fill=rfg)
                x += char_w
        y += line_h

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    img.save(out_path, "PNG")
    print(f"Wrote {out_path} ({width}x{height})")


def colorize_tgt(text, theme, mode="char"):
    out = subprocess.check_output(
        [TGT_EXE, "-theme", theme, "-mode", mode, text],
        text=True,
        encoding="utf-8",
    )
    return out.rstrip("\r\n")


def build_powershell_tui_png():
    with open(THEMES_JSON, "r", encoding="utf-8") as f:
        doc = json.load(f)
    tg = next(t for t in doc["themes"] if t["name"] == "tairy greene")
    c = tg["colors"]

    # Tairy greene OSC 10/11 tinted palette
    fg = (239, 248, 154)   # #eff89a
    bg = (22, 23, 10)      # subtle #1f1f0a / dark olive tint

    def c256(idx, txt):
        return f"\x1b[38;5;{idx}m{txt}{RESET}"

    prompt_top = (
        f"{c256(c[0], '┌─ ')}\x1b[1;38;5;196m[ADMIN]{RESET} "
        f"{c256(c[1], '~/Projects/')}\x1b[1;38;5;{c[0]}mTGT{RESET} "
        f"{c256(c[2], '(main)')}"
    )
    prompt_bot = colorize_tgt("└─ PS>", "tairy greene")
    tq = '"tairy greene"'
    cmd1 = f"{c256(c[0], 'tgt')} {c256(c[1], '-Prompt')} {c256(c[2], tq)}"
    confirm = colorize_tgt(
        "PowerShell TUI theme set to 'tairy greene' (TwoLine, Char mode).", "tairy greene"
    )
    cmd2 = f"{c256(c[0], 'Get-ChildItem')} {c256(c[1], '-Name')} \x1b[38;5;244m# history prediction{RESET}"
    cmd_bad = f"\x1b[38;5;196mnotacommand{RESET} foo"

    hdr_dir = c256(c[1], "    Directory: C:\\Projects\\TGT")
    tbl_hdr = c256(c[0], "Mode                 LastWriteTime         Length Name")
    tbl_bar = "----                 -------------         ------ ----"

    rows = [
        ("d----         12/20/2026     16:22                ", c256(c[1], "docs")),
        ("d----         12/20/2026     16:22                ", c256(c[1], "powershell")),
        ("d----         12/20/2026     16:22                ", c256(c[1], "src")),
        ("-a---         12/20/2026     16:22           3148 ", c256(c[3], "Cargo.toml")),
        ("-a---         12/20/2026     16:22           9842 ", c256(c[0], "install.ps1")),
        ("-a---         12/20/2026     16:22          11044 ", c256(c[0], "install.sh")),
        ("-a---         12/20/2026     16:22           4210 ", c256(c[4], "README.md")),
        ("-a---         12/20/2026     16:22          54272 ", c256(c[1], "tgt_core.dll")),
        ("-a---         12/20/2026     16:22         567824 ", c256(c[3], "tgt.exe")),
    ]

    lines = [
        "PowerShell 7.7.1",
        "Loading personal and system profiles took 278ms.",
        prompt_top,
        f"{prompt_bot} {cmd1}",
        confirm,
        "",
        prompt_top,
        f"{prompt_bot} {cmd2}",
        "",
        hdr_dir,
        "",
        tbl_hdr,
        tbl_bar,
    ] + [meta + name for meta, name in rows] + [
        "",
        prompt_top,
        f"{prompt_bot} {cmd_bad}",
    ]

    render_terminal_png(
        lines,
        os.path.join(OUT_DIR, "powershell-tui.png"),
        title="PowerShell 7 - Tairy Greene TUI",
        bg_rgb=bg,
        fg_rgb=fg,
        min_cols=82,
    )


def build_themes_showcase_png():
    with open(THEMES_JSON, "r", encoding="utf-8") as f:
        doc = json.load(f)
    by_name = {t["name"]: t for t in doc["themes"]}

    featured = [
        "tairy greene",
        "hatsune miku",
        "corset obsidian",
        "cyberpunk",
        "synthwave",
        "blade runner",
        "chrono trigger",
        "aqua teen",
        "frutiger aero",
        "gruvbox dark",
        "tokyo night",
        "fire",
        "ocean",
        "neon",
        "Texas",
        "California",
        "tetra",
        "arcobocconotto",
    ]

    lines = [
        colorize_tgt("Tairy Greene Text v3.2.0 - 267 Themes (Core / States / Local Projects)", "tairy greene"),
        "",
    ]
    for name in featured:
        t = by_name[name]
        swatches = "".join(f"\x1b[48;5;{c}m  {RESET}" for c in t["colors"][:6])
        pad_sw = "  " * max(0, 6 - len(t["colors"][:6]))
        colored_name = colorize_tgt(f"{name:<18}", name)
        colored_sent = colorize_tgt(t["sentence"], name)
        cat_tag = f"\x1b[38;5;244m[{t['source']:<14}]{RESET}"
        lines.append(f"{swatches}{pad_sw} {colored_name} {cat_tag} {colored_sent}")

    render_terminal_png(
        lines,
        os.path.join(OUT_DIR, "themes-showcase.png"),
        title="tgt -All (Theme Showcase)",
        bg_rgb=(12, 14, 18),
        min_cols=108,
    )


def build_theme_picker_png():
    with open(THEMES_JSON, "r", encoding="utf-8") as f:
        doc = json.load(f)
    miku_themes = [t for t in doc["themes"] if "miku" in t["name"]]
    selected = next(t for t in miku_themes if t["name"] == "hatsune miku")

    lines = [
        colorize_tgt("Tairy Greene Text v3.2.0 - TUI Theme Picker", "hatsune miku"),
        f"Category [Tab]: Project | Search: miku_ | Matches: {len(miku_themes)}",
        "Keys: Up/Down Move | Tab Category | Type Filter | Enter Apply | Esc Cancel",
        "-" * 78,
    ]

    for idx, item in enumerate(miku_themes[:8]):
        prefix = "> " if item["name"] == "hatsune miku" else "  "
        label = f"{item['name']:<24} [{item['source']}]"
        lines.append(prefix + colorize_tgt(label, item["name"]))

    lines.append("-" * 78)
    swatches = " ".join(f"\x1b[48;5;{c}m   {RESET}" for c in selected["colors"])
    sample_prompt = colorize_tgt(r"PS C:\Projects\TGT>", "hatsune miku")
    lines.append(f"Palette : {swatches}")
    lines.append(f'Prompt  : {sample_prompt} Get-ChildItem | tgt -Theme "hatsune miku"')
    lines.append(f"Preview : {colorize_tgt(selected['sentence'], 'hatsune miku')}")

    render_terminal_png(
        lines,
        os.path.join(OUT_DIR, "theme-picker.png"),
        title="tgt -Browse (Interactive Theme Picker)",
        bg_rgb=(11, 16, 22),
        min_cols=84,
    )


def build_installer_png():
    tmp_root = tempfile.mkdtemp(prefix="tgt_shot_inst_")
    try:
        inst_ps1 = os.path.join(REPO_ROOT, "install.ps1")
        out = subprocess.check_output(
            ["pwsh", "-NoProfile", "-File", inst_ps1, "-InstallRoot", tmp_root],
            text=True,
            encoding="utf-8",
        )
        lines = [line.rstrip("\r") for line in out.splitlines()]
        # Trim trailing empty line if needed
        while lines and not lines[-1]:
            lines.pop()
        render_terminal_png(
            lines,
            os.path.join(OUT_DIR, "installer.png"),
            title="irm https://raw.githubusercontent.com/sworrl/TairyGreeneText/main/install.ps1 | iex",
            bg_rgb=(12, 14, 18),
            min_cols=88,
        )
    finally:
        shutil.rmtree(tmp_root, ignore_errors=True)


if __name__ == "__main__":
    build_powershell_tui_png()
    build_themes_showcase_png()
    build_theme_picker_png()
    build_installer_png()
