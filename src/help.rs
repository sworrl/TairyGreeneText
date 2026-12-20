use crate::color::{colorize_line, theme_osc_colors, ColorMode};
use crate::themes::{find_theme, random_theme, ThemeCategory, CODENAME, THEMES, VERSION};

const FLAG_ART: &[&str] = &[
    " * * * * * * }OOOOOOOO0OOOOOOOOOOOOOOOOOOOOOOOO}",
    "  * * * * *  }=================================}",
    " * * * * * * }OOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOO}",
    "  * * * * *  }=================================}",
    " * * * * * * }OOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOO}",
    "  * * * * *  }=================================}",
    " * * * * * * }OOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOO}",
    "===============================================}",
    "OOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOO0OOOOOOOO}",
    "===============================================}",
    "OOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOO0OOOOOOO}",
    "===============================================}",
    "OOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOO0OOOOOO}",
];

fn box_line(text: &str, theme: &crate::themes::Theme) -> String {
    let padded = format!("{text:<56}");
    format!("| {} |", colorize_line(&padded, theme, ColorMode::Char, 0))
}

pub fn render_help() -> String {
    let mut out = String::new();
    let flag_theme = random_theme();
    for line in FLAG_ART {
        out.push_str(&colorize_line(line, flag_theme, ColorMode::Char, 0));
        out.push('\n');
    }

    let t_ver = random_theme();
    let t_justin = random_theme();
    let border = "------------------------------------------------------------";
    let version_text = format!("Tairy Greene Text version {VERSION} ({CODENAME})");
    let credit_text = "BROUGHT TO YOU BY: JUSTIN / FALCON TECHNIX";

    out.push_str(border);
    out.push('\n');
    out.push_str(&box_line(&version_text, t_ver));
    out.push('\n');
    out.push_str(&box_line(credit_text, t_justin));
    out.push('\n');
    out.push_str(border);
    out.push('\n');
    out.push_str("| Licensed under the GNU General Public License v3.0       |\n");
    out.push_str("| (https://www.gnu.org/licenses/gpl-3.0.html)              |\n");
    out.push_str(border);
    out.push_str("\n\n");

    let ex_theme = random_theme();
    let ex_label = colorize_line(&title_case(ex_theme.name), ex_theme, ColorMode::Char, 0);
    let ex_body = colorize_line(
        &format!("This text is using the '{}' theme.", ex_theme.name),
        ex_theme,
        ColorMode::Char,
        0,
    );
    out.push_str("Random Theme Example:\n");
    out.push_str(&format!("{ex_label}: {ex_body}\n\n"));

    out.push_str(
        "Usage: tgt [-theme THEME] [-mode char|word|line] [-all] [-list] [-install] [-uninstall]\n\
         \x20          [-TGTify <cmd> [args...]] [-infect <file> -theme <THEME>] [-disinfect <file>]\n\
         \x20          [TEXT or FILE]\n\n\
         Options:\n\
         \x20   -t, -theme, --theme THEME     Specify a color theme (random if omitted)\n\
         \x20   -m, -mode, --mode MODE        Colorize per char (default), word, or line\n\
         \x20   -a, -all, --all               Show examples of all themes (--core, --projects, --states)\n\
         \x20   -l, -list, --list             Print theme names (--core, --projects, --states)\n\
         \x20   --shell-init <bash|zsh|reset> Print prompt & OSC color init snippet\n\
         \x20   -TGTify, --tgtify CMD         Run a script or command and colorize stdout/stderr\n\
         \x20   -infect, --infect FILE        Replace tgt_placeholder(\"text\", \"theme\") in FILE\n\
         \x20   -disinfect, --disinfect FILE  Strip ANSI color codes from FILE\n\
         \x20   --backup                      Write <FILE>.bak before -infect or -disinfect\n\
         \x20   -install, --install           Install tgt binary into user/system PATH\n\
         \x20   -uninstall, --uninstall       Remove installed tgt binary\n\
         \x20   --gui-colors THEME            Print GUI color values for THEME\n\
         \x20   -v, --version                 Show version and exit\n\
         \x20   -h, --help                    Show this help message and exit\n\n\
         Examples:\n\
         \x20   tgt -theme \"Tairy Greene\" \"Hello World\"\n\
         \x20   echo \"This is piped\" | tgt -theme ocean -mode word\n\
         \x20   tgt -TGTify ./my_script.sh -theme fire\n\
         \x20   tgt -infect ./app.py -theme neon --backup\n\n\
         Available themes:\n",
    );

    let core: Vec<_> = THEMES
        .iter()
        .filter(|t| t.category == ThemeCategory::Core)
        .collect();
    for (idx, theme) in core.iter().enumerate() {
        let padded = format!("{:<16}", theme.name);
        out.push_str(&colorize_line(&padded, theme, ColorMode::Char, 0));
        if (idx + 1) % 5 == 0 {
            out.push('\n');
        }
    }
    if core.len() % 5 != 0 {
        out.push('\n');
    }
    if let Some(usa) = find_theme("usa") {
        out.push_str(&colorize_line("***ALL US STATES***", usa, ColorMode::Char, 0));
        out.push(' ');
    }
    let proj_count = THEMES
        .iter()
        .filter(|t| t.category == ThemeCategory::Project)
        .count();
    if let Some(miku) = find_theme("hatsune miku") {
        out.push_str(&colorize_line(
            &format!("+ {proj_count} LOCAL PROJECT THEMES (`tgt -list --projects`)"),
            miku,
            ColorMode::Char,
            0,
        ));
        out.push('\n');
    }

    out
}

fn filter_matches(cat: ThemeCategory, core_only: bool, states_only: bool, projects_only: bool) -> bool {
    if !core_only && !states_only && !projects_only {
        return true;
    }
    (core_only && cat == ThemeCategory::Core)
        || (states_only && cat == ThemeCategory::State)
        || (projects_only && cat == ThemeCategory::Project)
}

pub fn render_all_themes(core_only: bool, states_only: bool, projects_only: bool) -> String {
    let mut out = String::from("Examples of all themes:\n\n");
    for theme in THEMES
        .iter()
        .filter(|t| filter_matches(t.category, core_only, states_only, projects_only))
    {
        let label = if theme.category == ThemeCategory::State {
            theme.name.to_string()
        } else {
            title_case(theme.name)
        };
        let padded = format!("{label:<22}");
        let colored_name = colorize_line(&padded, theme, ColorMode::Char, 0);
        let colored_sentence = colorize_line(theme.sentence, theme, ColorMode::Char, 0);
        out.push_str(&format!("{colored_name}: {colored_sentence}\n"));
    }
    out
}

pub fn render_list(core_only: bool, states_only: bool, projects_only: bool) -> String {
    let mut out = String::new();
    for theme in THEMES
        .iter()
        .filter(|t| filter_matches(t.category, core_only, states_only, projects_only))
    {
        out.push_str(theme.name);
        out.push('\n');
    }
    out
}

pub fn render_shell_init(shell: &str, theme: &crate::themes::Theme) -> Result<String, String> {
    let c = theme.colors;
    let c0 = c[0];
    let c1 = c.get(1).copied().unwrap_or(c0);
    let c2 = c.get(2).copied().unwrap_or(c1);
    let c3 = c.get(3).copied().unwrap_or(c0);
    let (fg, bg, cur) = theme_osc_colors(c);

    match shell.trim().to_ascii_lowercase().as_str() {
        "bash" => Ok(format!(
            "# Tairy Greene Text prompt theme: {}\n\
             _tgt_git_branch() {{\n\
             \x20 local d=\"$PWD\" h\n\
             \x20 while [ -n \"$d\" ] && [ \"$d\" != \"/\" ]; do\n\
             \x20   if [ -f \"$d/.git/HEAD\" ]; then\n\
             \x20     h=$(<\"$d/.git/HEAD\")\n\
             \x20     case \"$h\" in\n\
             \x20       \"ref: refs/heads/\"*) printf ' (%s)' \"${{h#ref: refs/heads/}}\" ;;\n\
             \x20       *) printf ' (%s)' \"${{h:0:7}}\" ;;\n\
             \x20     esac\n\
             \x20     return\n\
             \x20   fi\n\
             \x20   d=\"${{d%/*}}\"\n\
             \x20 done\n\
             }}\n\
             _tgt_root_tag() {{ [ \"${{EUID:-$(id -u)}}\" -eq 0 ] && printf '\\[\\e[1;38;5;196m\\][ROOT]\\[\\e[0m\\] '; }}\n\
             export PS1=\"\\[\\e[38;5;{c0}m\\]┌─ \\[\\e[0m\\]\\$(_tgt_root_tag)\\[\\e[38;5;{c1}m\\]\\u@\\h  \\[\\e[1;38;5;{c0}m\\]\\w\\[\\e[38;5;{c2}m\\]\\$(_tgt_git_branch)\\[\\e[0m\\]\\n\\[\\e[38;5;{c0}m\\]└─ \\[\\e[38;5;{c3}m\\]\\$ \\[\\e[0m\\]\"\n\
             [ -t 1 ] && printf '\\e]10;{fg}\\e\\\\\\e]11;{bg}\\e\\\\\\e]12;{cur}\\e\\\\'\n",
            theme.name
        )),
        "zsh" => Ok(format!(
            "# Tairy Greene Text prompt theme: {}\n\
             _tgt_git_branch() {{\n\
             \x20 local d=\"$PWD\" h\n\
             \x20 while [[ -n \"$d\" && \"$d\" != \"/\" ]]; do\n\
             \x20   if [[ -f \"$d/.git/HEAD\" ]]; then\n\
             \x20     h=$(<\"$d/.git/HEAD\")\n\
             \x20     if [[ \"$h\" == \"ref: refs/heads/\"* ]]; then\n\
             \x20       print -rn -- \" (${{h#ref: refs/heads/}})\"\n\
             \x20     else\n\
             \x20       print -rn -- \" (${{h[1,7]}})\"\n\
             \x20     fi\n\
             \x20     return\n\
             \x20   fi\n\
             \x20   d=\"${{d:h}}\"\n\
             \x20 done\n\
             }}\n\
             setopt PROMPT_SUBST\n\
             export PROMPT=\"%F{{{c0}}}┌─ %f%(#.%B%F{{196}}[ROOT]%f%b .)%F{{{c1}}}%n@%m  %B%F{{{c0}}}%~%b%F{{{c2}}}\\$(_tgt_git_branch)%f\n%F{{{c0}}}└─ %F{{{c3}}}%# %f\"\n\
             [ -r /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ] && source /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh\n\
             [ -r /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh ] && source /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh\n\
             [ -t 1 ] && printf '\\e]10;{fg}\\e\\\\\\e]11;{bg}\\e\\\\\\e]12;{cur}\\e\\\\'\n",
            theme.name
        )),
        "reset" => Ok(
            "# Reset Tairy Greene Text terminal OSC colors\n\
             [ -t 1 ] && printf '\\e]110\\e\\\\\\e]111\\e\\\\\\e]112\\e\\\\'\n"
                .to_string(),
        ),
        other => Err(format!(
            "Unsupported shell '{other}' for --shell-init. Expected 'bash', 'zsh', or 'reset'."
        )),
    }
}

fn title_case(s: &str) -> String {
    s.split(' ')
        .map(|word| {
            let mut chars = word.chars();
            match chars.next() {
                None => String::new(),
                Some(first) => {
                    let mut w = String::new();
                    for u in first.to_uppercase() {
                        w.push(u);
                    }
                    w.push_str(chars.as_str());
                    w
                }
            }
        })
        .collect::<Vec<_>>()
        .join(" ")
}
