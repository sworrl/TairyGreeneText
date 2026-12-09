use crate::color::{colorize_line, ColorMode};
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
         \x20   -a, -all, --all               Show examples of all themes (--core or --states)\n\
         \x20   -l, -list, --list             Print theme names, one per line (--core or --states)\n\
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
        out.push('\n');
    }

    out
}

pub fn render_all_themes(core_only: bool, states_only: bool) -> String {
    let mut out = String::from("Examples of all themes:\n\n");
    for theme in THEMES.iter().filter(|t| match (core_only, states_only) {
        (true, false) => t.category == ThemeCategory::Core,
        (false, true) => t.category == ThemeCategory::State,
        _ => true,
    }) {
        let label = if theme.category == ThemeCategory::Core {
            title_case(theme.name)
        } else {
            theme.name.to_string()
        };
        let padded = format!("{label:<16}");
        let colored_name = colorize_line(&padded, theme, ColorMode::Char, 0);
        let colored_sentence = colorize_line(theme.sentence, theme, ColorMode::Char, 0);
        out.push_str(&format!("{colored_name}: {colored_sentence}\n"));
    }
    out
}

pub fn render_list(core_only: bool, states_only: bool) -> String {
    let mut out = String::new();
    for theme in THEMES.iter().filter(|t| match (core_only, states_only) {
        (true, false) => t.category == ThemeCategory::Core,
        (false, true) => t.category == ThemeCategory::State,
        _ => true,
    }) {
        out.push_str(theme.name);
        out.push('\n');
    }
    out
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
