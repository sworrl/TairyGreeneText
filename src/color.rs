use std::fmt::Write as _;

use crate::themes::Theme;

pub const RESET: &str = "\x1b[0m";

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum ColorMode {
    #[default]
    Char,
    Word,
    Line,
}

impl ColorMode {
    pub fn parse(s: &str) -> Option<Self> {
        match s.trim().to_ascii_lowercase().as_str() {
            "char" | "chars" | "c" => Some(Self::Char),
            "word" | "words" | "w" => Some(Self::Word),
            "line" | "lines" | "l" => Some(Self::Line),
            _ => None,
        }
    }
}

pub fn colorize_line(text: &str, theme: &Theme, mode: ColorMode, line_idx: usize) -> String {
    if text.is_empty() {
        return String::new();
    }
    let colors = theme.colors;
    let mut out = String::with_capacity(text.len() * 12);

    match mode {
        ColorMode::Char => {
            for (i, ch) in text.chars().enumerate() {
                let code = colors[i % colors.len()];
                let _ = write!(out, "\x1b[38;5;{code}m{ch}");
            }
            out.push_str(RESET);
        }
        ColorMode::Word => {
            let mut word_idx = 0usize;
            let mut in_word = false;
            for ch in text.chars() {
                if ch.is_whitespace() {
                    if in_word {
                        out.push_str(RESET);
                        in_word = false;
                    }
                    out.push(ch);
                } else {
                    if !in_word {
                        let code = colors[word_idx % colors.len()];
                        let _ = write!(out, "\x1b[38;5;{code}m");
                        word_idx += 1;
                        in_word = true;
                    }
                    out.push(ch);
                }
            }
            if in_word {
                out.push_str(RESET);
            }
        }
        ColorMode::Line => {
            let code = colors[line_idx % colors.len()];
            let _ = write!(out, "\x1b[38;5;{code}m{text}{RESET}");
        }
    }

    out
}

pub fn strip_ansi(input: &str) -> String {
    let bytes = input.as_bytes();
    let mut out = String::with_capacity(input.len());
    let mut i = 0usize;

    while i < bytes.len() {
        if bytes[i] == 0x1B && i + 1 < bytes.len() && bytes[i + 1] == b'[' {
            if let Some(end) = find_sgr_end(bytes, i + 2) {
                i = end + 1;
                continue;
            }
        } else if bytes[i..].starts_with(b"\\x1b[") || bytes[i..].starts_with(b"\\033[") {
            if let Some(end) = find_sgr_end(bytes, i + 5) {
                i = end + 1;
                continue;
            }
        } else if bytes[i..].starts_with(b"\\u001b[") {
            if let Some(end) = find_sgr_end(bytes, i + 7) {
                i = end + 1;
                continue;
            }
        }

        let s = std::str::from_utf8(&bytes[i..]).expect("valid UTF-8");
        let ch = s.chars().next().expect("non-empty");
        out.push(ch);
        i += ch.len_utf8();
    }

    out
}

fn find_sgr_end(bytes: &[u8], start: usize) -> Option<usize> {
    let mut j = start;
    while j < bytes.len() {
        let b = bytes[j];
        if b.is_ascii_digit() || b == b';' {
            j += 1;
        } else if b == b'm' {
            return Some(j);
        } else {
            return None;
        }
    }
    None
}

#[cfg(windows)]
pub fn enable_virtual_terminal() {
    const STD_OUTPUT_HANDLE: u32 = (-11i32) as u32;
    const STD_ERROR_HANDLE: u32 = (-12i32) as u32;
    const ENABLE_VIRTUAL_TERMINAL_PROCESSING: u32 = 0x0004;

    extern "system" {
        fn GetStdHandle(nStdHandle: u32) -> isize;
        fn GetConsoleMode(hConsoleHandle: isize, lpMode: *mut u32) -> i32;
        fn SetConsoleMode(hConsoleHandle: isize, dwMode: u32) -> i32;
    }

    unsafe {
        for std_handle in [STD_OUTPUT_HANDLE, STD_ERROR_HANDLE] {
            let handle = GetStdHandle(std_handle);
            if handle != 0 && handle != -1 {
                let mut mode: u32 = 0;
                if GetConsoleMode(handle, &mut mode) != 0 {
                    let _ = SetConsoleMode(handle, mode | ENABLE_VIRTUAL_TERMINAL_PROCESSING);
                }
            }
        }
    }
}

#[cfg(not(windows))]
pub fn enable_virtual_terminal() {}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::themes::find_theme;

    #[test]
    fn empty_line_returns_empty() {
        let fire = find_theme("fire").unwrap();
        assert_eq!(colorize_line("", fire, ColorMode::Char, 0), "");
        assert_eq!(colorize_line("", fire, ColorMode::Word, 0), "");
        assert_eq!(colorize_line("", fire, ColorMode::Line, 0), "");
    }

    #[test]
    fn preserves_indentation_and_roundtrips_strip() {
        let ocean = find_theme("ocean").unwrap();
        let line = "    hello world";
        for mode in [ColorMode::Char, ColorMode::Word, ColorMode::Line] {
            let colored = colorize_line(line, ocean, mode, 2);
            assert!(colored.ends_with(RESET));
            assert_eq!(strip_ansi(&colored), line);
        }
    }

    #[test]
    fn strip_handles_escaped_and_real_codes() {
        let raw = "\x1b[38;5;196mHi\x1b[0m \\x1b[38;5;46mThere\\x1b[0m \\033[38;5;21m!\x1b[0m\\033[0m";
        assert_eq!(strip_ansi(raw), "Hi There !");
    }
}
