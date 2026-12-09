use std::path::PathBuf;

use crate::color::ColorMode;

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Action {
    Help,
    Version,
    List {
        core_only: bool,
        states_only: bool,
        projects_only: bool,
    },
    All {
        core_only: bool,
        states_only: bool,
        projects_only: bool,
    },
    ShellInit {
        shell: String,
    },
    GuiColors {
        theme: String,
    },
    Install {
        dir: Option<PathBuf>,
    },
    Uninstall {
        dir: Option<PathBuf>,
    },
    Tgtify {
        command: String,
        args: Vec<String>,
    },
    Infect {
        file: PathBuf,
        backup: bool,
    },
    Disinfect {
        file: PathBuf,
        backup: bool,
    },
    ColorizeTextOrFile {
        positional: Vec<String>,
    },
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CliOptions {
    pub theme: Option<String>,
    pub mode: ColorMode,
    pub action: Action,
}

pub fn parse_args<I, S>(args: I, stdin_is_terminal: bool) -> Result<CliOptions, String>
where
    I: IntoIterator<Item = S>,
    S: AsRef<str>,
{
    let raw: Vec<String> = args.into_iter().map(|s| s.as_ref().to_string()).collect();

    let mut theme: Option<String> = None;
    let mut mode = ColorMode::Char;
    let mut core_only = false;
    let mut states_only = false;
    let mut projects_only = false;
    let mut backup = false;
    let mut dir: Option<PathBuf> = None;
    let mut shell_init: Option<String> = None;

    let mut want_help = false;
    let mut want_version = false;
    let mut want_all = false;
    let mut want_list = false;
    let mut want_install = false;
    let mut want_uninstall = false;
    let mut gui_theme: Option<String> = None;
    let mut tgtify_cmd: Option<(String, Vec<String>)> = None;
    let mut infect_file: Option<PathBuf> = None;
    let mut disinfect_file: Option<PathBuf> = None;
    let mut positional: Vec<String> = Vec::new();

    let mut i = 0usize;
    while i < raw.len() {
        let arg = &raw[i];

        if let Some(val) = arg
            .strip_prefix("--theme=")
            .or_else(|| arg.strip_prefix("-theme="))
        {
            theme = Some(val.to_string());
            i += 1;
            continue;
        }
        if let Some(val) = arg
            .strip_prefix("--mode=")
            .or_else(|| arg.strip_prefix("-mode="))
        {
            mode = ColorMode::parse(val).ok_or_else(|| {
                format!("Invalid mode '{val}'. Expected one of: char, word, line.")
            })?;
            i += 1;
            continue;
        }
        if let Some(val) = arg.strip_prefix("--dir=") {
            dir = Some(PathBuf::from(val));
            i += 1;
            continue;
        }

        match arg.as_str() {
            "-h" | "--help" => {
                want_help = true;
            }
            "-v" | "-V" | "--version" => {
                want_version = true;
            }
            "-a" | "-all" | "--all" => {
                want_all = true;
            }
            "-l" | "-list" | "--list" => {
                want_list = true;
            }
            "--core" => {
                core_only = true;
            }
            "--states" | "--state" => {
                states_only = true;
            }
            "--projects" | "--project" => {
                projects_only = true;
            }
            "--shell-init" | "-shell-init" => {
                i += 1;
                let val = raw
                    .get(i)
                    .ok_or_else(|| "Missing shell name (bash|zsh) after --shell-init.".to_string())?;
                shell_init = Some(val.clone());
            }
            "--backup" | "-b" => {
                backup = true;
            }
            "-install" | "--install" => {
                want_install = true;
            }
            "-uninstall" | "--uninstall" => {
                want_uninstall = true;
            }
            "--dir" => {
                i += 1;
                let val = raw
                    .get(i)
                    .ok_or_else(|| "Missing path after --dir.".to_string())?;
                dir = Some(PathBuf::from(val));
            }
            "-t" | "-theme" | "--theme" => {
                i += 1;
                let val = raw
                    .get(i)
                    .ok_or_else(|| format!("Missing theme name after {arg}."))?;
                theme = Some(val.clone());
            }
            "-m" | "-mode" | "--mode" => {
                i += 1;
                let val = raw
                    .get(i)
                    .ok_or_else(|| format!("Missing mode after {arg}."))?;
                mode = ColorMode::parse(val).ok_or_else(|| {
                    format!("Invalid mode '{val}'. Expected one of: char, word, line.")
                })?;
            }
            "--gui-colors" | "-gui-colors" => {
                i += 1;
                let val = raw
                    .get(i)
                    .ok_or_else(|| format!("Missing theme name after {arg}."))?;
                gui_theme = Some(val.clone());
            }
            "-TGTify" | "-tgtify" | "--tgtify" => {
                i += 1;
                let cmd = raw
                    .get(i)
                    .ok_or_else(|| format!("Missing command or script path after {arg}."))?
                    .clone();
                let rest = raw[i + 1..].to_vec();
                tgtify_cmd = Some((cmd, rest));
                break;
            }
            "-infect" | "--infect" => {
                i += 1;
                let val = raw
                    .get(i)
                    .ok_or_else(|| format!("Missing script path after {arg}."))?;
                infect_file = Some(PathBuf::from(val));
            }
            "-disinfect" | "--disinfect" => {
                i += 1;
                let val = raw
                    .get(i)
                    .ok_or_else(|| format!("Missing script path after {arg}."))?;
                disinfect_file = Some(PathBuf::from(val));
            }
            "--" => {
                positional.extend(raw[i + 1..].iter().cloned());
                break;
            }
            other if other.starts_with('-') && other.len() > 1 => {
                return Err(format!("Unknown option '{other}'. Run with --help for usage."));
            }
            _ => {
                positional.push(arg.clone());
            }
        }
        i += 1;
    }

    let action = if want_version {
        Action::Version
    } else if want_help {
        Action::Help
    } else if let Some(gt) = gui_theme {
        Action::GuiColors { theme: gt }
    } else if positional.len() == 2 && positional[1] == "THEME_COLORS_GUI" {
        Action::GuiColors {
            theme: positional[0].clone(),
        }
    } else if let Some(shell) = shell_init {
        Action::ShellInit { shell }
    } else if want_all {
        Action::All {
            core_only,
            states_only,
            projects_only,
        }
    } else if want_list {
        Action::List {
            core_only,
            states_only,
            projects_only,
        }
    } else if want_install {
        Action::Install { dir }
    } else if want_uninstall {
        Action::Uninstall { dir }
    } else if let Some((command, cmd_args)) = tgtify_cmd {
        Action::Tgtify {
            command,
            args: cmd_args,
        }
    } else if let Some(file) = infect_file {
        Action::Infect { file, backup }
    } else if let Some(file) = disinfect_file {
        Action::Disinfect { file, backup }
    } else if positional.is_empty() && stdin_is_terminal {
        Action::Help
    } else {
        Action::ColorizeTextOrFile { positional }
    };

    Ok(CliOptions {
        theme,
        mode,
        action,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_legacy_and_modern_flags() {
        let opts = parse_args(["-theme", "Tairy Greene", "Hello World"], true).unwrap();
        assert_eq!(opts.theme.as_deref(), Some("Tairy Greene"));
        assert_eq!(
            opts.action,
            Action::ColorizeTextOrFile {
                positional: vec!["Hello World".to_string()]
            }
        );

        let opts2 = parse_args(["--theme=fire", "-m", "word", "one", "two"], true).unwrap();
        assert_eq!(opts2.theme.as_deref(), Some("fire"));
        assert_eq!(opts2.mode, ColorMode::Word);
        assert_eq!(
            opts2.action,
            Action::ColorizeTextOrFile {
                positional: vec!["one".into(), "two".into()]
            }
        );
    }

    #[test]
    fn parses_legacy_gui_colors() {
        let opts = parse_args(["fire", "THEME_COLORS_GUI"], true).unwrap();
        assert_eq!(
            opts.action,
            Action::GuiColors {
                theme: "fire".into()
            }
        );
    }

    #[test]
    fn parses_tgtify_captures_remaining_args() {
        let opts = parse_args(["-theme", "fire", "-TGTify", "echo", "hi", "--raw"], true).unwrap();
        assert_eq!(opts.theme.as_deref(), Some("fire"));
        assert_eq!(
            opts.action,
            Action::Tgtify {
                command: "echo".into(),
                args: vec!["hi".into(), "--raw".into()]
            }
        );
    }

    #[test]
    fn bare_tty_shows_help_and_bare_pipe_reads_stdin() {
        assert_eq!(
            parse_args::<[&str; 0], _>([], true).unwrap().action,
            Action::Help
        );
        assert_eq!(
            parse_args::<[&str; 0], _>([], false).unwrap().action,
            Action::ColorizeTextOrFile { positional: vec![] }
        );
    }
}
