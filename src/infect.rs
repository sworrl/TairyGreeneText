use std::fs;
use std::path::Path;

use crate::color::{colorize_line, strip_ansi, ColorMode};
use crate::themes::{find_theme, normalize_name, Theme};

pub struct InfectResult {
    pub replaced: usize,
    pub backup_path: Option<String>,
}

pub fn infect_file(
    path: &Path,
    theme: &Theme,
    mode: ColorMode,
    backup: bool,
) -> Result<InfectResult, String> {
    if !path.is_file() {
        return Err(format!("Script not found: {}", path.display()));
    }
    let content = fs::read_to_string(path)
        .map_err(|e| format!("Failed to read '{}': {e}", path.display()))?;

    let (modified, replaced) = replace_placeholders(&content, theme, mode);

    let backup_path = if backup && replaced > 0 {
        let bak = format!("{}.bak", path.display());
        fs::write(&bak, &content)
            .map_err(|e| format!("Failed to write backup '{bak}': {e}"))?;
        Some(bak)
    } else {
        None
    };

    if replaced > 0 {
        fs::write(path, modified)
            .map_err(|e| format!("Failed to write '{}': {e}", path.display()))?;
    }

    Ok(InfectResult {
        replaced,
        backup_path,
    })
}

pub fn disinfect_file(path: &Path, backup: bool) -> Result<(bool, Option<String>), String> {
    if !path.is_file() {
        return Err(format!("Script not found: {}", path.display()));
    }
    let content = fs::read_to_string(path)
        .map_err(|e| format!("Failed to read '{}': {e}", path.display()))?;
    let cleaned = strip_ansi(&content);
    let changed = cleaned != content;

    let backup_path = if backup && changed {
        let bak = format!("{}.bak", path.display());
        fs::write(&bak, &content)
            .map_err(|e| format!("Failed to write backup '{bak}': {e}"))?;
        Some(bak)
    } else {
        None
    };

    if changed {
        fs::write(path, cleaned)
            .map_err(|e| format!("Failed to write '{}': {e}", path.display()))?;
    }

    Ok((changed, backup_path))
}

pub fn replace_placeholders(input: &str, target_theme: &Theme, mode: ColorMode) -> (String, usize) {
    const PREFIX: &str = "tgt_placeholder(";
    let mut out = String::with_capacity(input.len());
    let mut pos = 0usize;
    let mut count = 0usize;
    let target_norm = normalize_name(target_theme.name);

    while let Some(rel) = input[pos..].find(PREFIX) {
        let call_start = pos + rel;
        out.push_str(&input[pos..call_start]);

        let args_start = call_start + PREFIX.len();
        if let Some((end_paren, text_arg, theme_arg)) = parse_placeholder_args(&input[args_start..])
        {
            let use_theme = match theme_arg.as_deref() {
                Some(name) if normalize_name(name) == target_norm => Some(*target_theme),
                Some(name) if normalize_name(name) != target_norm => {
                    // Only infect placeholders matching the requested theme, matching TGT.py
                    let _ = find_theme(name);
                    None
                }
                None => Some(*target_theme),
                _ => None,
            };

            if let Some(t) = use_theme {
                let colored = colorize_line(&text_arg, &t, mode, count);
                out.push_str(&format_escaped_double_quoted(&colored));
                count += 1;
            } else {
                out.push_str(&input[call_start..args_start + end_paren + 1]);
            }
            pos = args_start + end_paren + 1;
        } else {
            out.push_str(PREFIX);
            pos = args_start;
        }
    }

    out.push_str(&input[pos..]);
    (out, count)
}

fn parse_placeholder_args(s: &str) -> Option<(usize, String, Option<String>)> {
    let mut idx = skip_ws(s, 0);
    let (text, after_text) = parse_quoted(s, idx)?;
    idx = skip_ws(s, after_text);

    match s.as_bytes().get(idx).copied() {
        Some(b')') => Some((idx, text, None)),
        Some(b',') => {
            idx = skip_ws(s, idx + 1);
            let (theme, after_theme) = parse_quoted(s, idx)?;
            idx = skip_ws(s, after_theme);
            if s.as_bytes().get(idx).copied() == Some(b')') {
                Some((idx, text, Some(theme)))
            } else {
                None
            }
        }
        _ => None,
    }
}

fn skip_ws(s: &str, mut idx: usize) -> usize {
    let bytes = s.as_bytes();
    while idx < bytes.len() && bytes[idx].is_ascii_whitespace() {
        idx += 1;
    }
    idx
}

fn parse_quoted(s: &str, idx: usize) -> Option<(String, usize)> {
    let bytes = s.as_bytes();
    let quote = *bytes.get(idx)?;
    if quote != b'"' && quote != b'\'' {
        return None;
    }
    let mut i = idx + 1;
    let mut out = String::new();
    while i < bytes.len() {
        let b = bytes[i];
        if b == quote {
            return Some((out, i + 1));
        }
        if b == b'\\' {
            i += 1;
            let esc = *bytes.get(i)?;
            match esc {
                b'n' => out.push('\n'),
                b'r' => out.push('\r'),
                b't' => out.push('\t'),
                b'\\' => out.push('\\'),
                b'"' => out.push('"'),
                b'\'' => out.push('\''),
                other => {
                    out.push('\\');
                    out.push(other as char);
                }
            }
            i += 1;
        } else {
            let ch = s[i..].chars().next()?;
            out.push(ch);
            i += ch.len_utf8();
        }
    }
    None
}

fn format_escaped_double_quoted(s: &str) -> String {
    let mut out = String::with_capacity(s.len() + 16);
    out.push('"');
    for ch in s.chars() {
        match ch {
            '\x1b' => out.push_str("\\x1b"),
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c => out.push(c),
        }
    }
    out.push('"');
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::themes::find_theme;

    #[test]
    fn infect_and_disinfect_roundtrip() {
        let neon = find_theme("neon").unwrap();
        let src = "print(tgt_placeholder(\"Hello!\", \"neon\"))\nprint(tgt_placeholder(\"Other\", \"fire\"))\n";
        let (infected, count) = replace_placeholders(src, neon, ColorMode::Char);
        assert_eq!(count, 1);
        assert!(infected.contains("\\x1b[38;5;"));
        assert!(infected.contains("\\x1b[0m"));
        assert!(infected.contains("tgt_placeholder(\"Other\", \"fire\")"));

        let cleaned = strip_ansi(&infected);
        assert_eq!(
            cleaned,
            "print(\"Hello!\")\nprint(tgt_placeholder(\"Other\", \"fire\"))\n"
        );
    }

    #[test]
    fn single_arg_placeholder_uses_selected_theme() {
        let fire = find_theme("fire").unwrap();
        let src = "msg = tgt_placeholder(\"Burn\")\n";
        let (infected, count) = replace_placeholders(src, fire, ColorMode::Line);
        assert_eq!(count, 1);
        assert_eq!(strip_ansi(&infected), "msg = \"Burn\"\n");
    }
}
