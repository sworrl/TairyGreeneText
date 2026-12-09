mod cli;
mod color;
mod help;
mod infect;
mod install;
mod runner;
mod themes;

use std::fs;
use std::io::{self, BufRead, IsTerminal};
use std::path::Path;
use std::process::ExitCode;

use cli::{parse_args, Action};
use color::{colorize_line, enable_virtual_terminal};
use themes::{find_theme, format_gui_colors, random_theme, suggest_themes, Theme, CODENAME, VERSION};

fn resolve_theme(requested: Option<&str>) -> Result<&'static Theme, String> {
    match requested {
        None => Ok(random_theme()),
        Some(name) => find_theme(name).ok_or_else(|| {
            let suggestions = suggest_themes(name, 5);
            if suggestions.is_empty() {
                format!("Theme '{name}' not found. Run `tgt -list` to see all themes.")
            } else {
                format!(
                    "Theme '{name}' not found. Did you mean: {}?",
                    suggestions.join(", ")
                )
            }
        }),
    }
}

fn run() -> Result<i32, String> {
    enable_virtual_terminal();

    let stdin_is_tty = io::stdin().is_terminal();
    let opts = parse_args(std::env::args().skip(1), stdin_is_tty)?;

    match opts.action {
        Action::Version => {
            println!("Tairy Greene Text version {VERSION} ({CODENAME})");
            Ok(0)
        }
        Action::Help => {
            print!("{}", help::render_help());
            Ok(0)
        }
        Action::All {
            core_only,
            states_only,
            projects_only,
        } => {
            print!("{}", help::render_all_themes(core_only, states_only, projects_only));
            Ok(0)
        }
        Action::List {
            core_only,
            states_only,
            projects_only,
        } => {
            print!("{}", help::render_list(core_only, states_only, projects_only));
            Ok(0)
        }
        Action::ShellInit { shell } => {
            let theme = resolve_theme(opts.theme.as_deref())?;
            let snippet = help::render_shell_init(&shell, theme)?;
            print!("{snippet}");
            Ok(0)
        }
        Action::GuiColors { theme: name } => {
            let theme = resolve_theme(Some(&name))?;
            println!("{}", format_gui_colors(theme));
            Ok(0)
        }
        Action::Install { dir } => {
            let dest = install::install(dir.as_deref())?;
            println!("Installed tgt to {}", dest.display());
            Ok(0)
        }
        Action::Uninstall { dir } => {
            let removed = install::uninstall(dir.as_deref())?;
            if removed.is_empty() {
                println!("No installed tgt binary found.");
            } else {
                for p in removed {
                    println!("Removed {}", p.display());
                }
            }
            Ok(0)
        }
        Action::Tgtify { command, args } => {
            let theme = resolve_theme(opts.theme.as_deref())?;
            runner::run_tgtify(&command, &args, theme, opts.mode)
        }
        Action::Infect { file, backup } => {
            let name = opts
                .theme
                .as_deref()
                .ok_or_else(|| "Please specify a theme with -theme when using -infect.".to_string())?;
            let theme = resolve_theme(Some(name))?;
            let res = infect::infect_file(&file, theme, opts.mode, backup)?;
            if let Some(bak) = res.backup_path {
                println!("Backup written to {bak}");
            }
            println!(
                "Infected '{}' ({} replacement(s)) using '{}'.",
                file.display(),
                res.replaced,
                theme.name
            );
            Ok(0)
        }
        Action::Disinfect { file, backup } => {
            let (changed, bak) = infect::disinfect_file(&file, backup)?;
            if let Some(b) = bak {
                println!("Backup written to {b}");
            }
            if changed {
                println!("Disinfected '{}'.", file.display());
            } else {
                println!("No TGT color codes found in '{}'.", file.display());
            }
            Ok(0)
        }
        Action::ColorizeTextOrFile { positional } => {
            let theme = resolve_theme(opts.theme.as_deref())?;
            if positional.len() == 1 && Path::new(&positional[0]).is_file() {
                let raw = fs::read_to_string(&positional[0])
                    .map_err(|e| format!("Error reading '{}': {e}", positional[0]))?;
                let normalized = raw.replace("\r\n", "\n");
                for (idx, line) in normalized.lines().enumerate() {
                    println!("{}", colorize_line(line, theme, opts.mode, idx));
                }
            } else if !positional.is_empty() {
                let text = positional.join(" ");
                println!("{}", colorize_line(&text, theme, opts.mode, 0));
            } else {
                let stdin = io::stdin();
                for (idx, line_res) in stdin.lock().lines().enumerate() {
                    let line = line_res.map_err(|e| format!("Error reading stdin: {e}"))?;
                    println!("{}", colorize_line(&line, theme, opts.mode, idx));
                }
            }
            Ok(0)
        }
    }
}

fn main() -> ExitCode {
    match run() {
        Ok(code) => ExitCode::from(code.clamp(0, 255) as u8),
        Err(err) => {
            eprintln!("\x1b[31mError: {err}\x1b[0m");
            ExitCode::from(1)
        }
    }
}
