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

pub fn xterm256_to_rgb(code: u8) -> (u8, u8, u8) {
    const BASIC: [(u8, u8, u8); 16] = [
        (0, 0, 0),
        (128, 0, 0),
        (0, 128, 0),
        (128, 128, 0),
        (0, 0, 128),
        (128, 0, 128),
        (0, 128, 128),
        (192, 192, 192),
        (128, 128, 128),
        (255, 0, 0),
        (0, 255, 0),
        (255, 255, 0),
        (0, 0, 255),
        (255, 0, 255),
        (0, 255, 255),
        (255, 255, 255),
    ];
    if code < 16 {
        return BASIC[code as usize];
    }
    if code < 232 {
        let n = code - 16;
        const LEVELS: [u8; 6] = [0, 95, 135, 175, 215, 255];
        return (
            LEVELS[(n / 36) as usize],
            LEVELS[((n / 6) % 6) as usize],
            LEVELS[(n % 6) as usize],
        );
    }
    let v = 8 + (code - 232) * 10;
    (v, v, v)
}

pub fn theme_osc_colors(colors: &[u8]) -> (String, String, String) {
    let c0 = xterm256_to_rgb(colors.first().copied().unwrap_or(231));
    let c1 = xterm256_to_rgb(colors.get(1).copied().unwrap_or_else(|| colors.first().copied().unwrap_or(231)));

    let avg_r = (c0.0 as f64 + c1.0 as f64) / 2.0;
    let avg_g = (c0.1 as f64 + c1.1 as f64) / 2.0;
    let avg_b = (c0.2 as f64 + c1.2 as f64) / 2.0;

    let fg_r = (0.38 * avg_r + 0.62 * 242.0).round().clamp(0.0, 255.0) as u8;
    let fg_g = (0.38 * avg_g + 0.62 * 244.0).round().clamp(0.0, 255.0) as u8;
    let fg_b = (0.38 * avg_b + 0.62 * 248.0).round().clamp(0.0, 255.0) as u8;

    let bg_r = (8.0 + 0.09 * c0.0 as f64).round().clamp(0.0, 255.0) as u8;
    let bg_g = (8.0 + 0.09 * c0.1 as f64).round().clamp(0.0, 255.0) as u8;
    let bg_b = (10.0 + 0.09 * c0.2 as f64).round().clamp(0.0, 255.0) as u8;

    (
        format!("#{fg_r:02x}{fg_g:02x}{fg_b:02x}"),
        format!("#{bg_r:02x}{bg_g:02x}{bg_b:02x}"),
        format!("#{:02x}{:02x}{:02x}", c0.0, c0.1, c0.2),
    )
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

    #[test]
    fn osc_colors_keep_safe_luminance_across_all_themes() {
        fn parse_lum(hex: &str) -> f64 {
            let r = u8::from_str_radix(&hex[1..3], 16).unwrap() as f64;
            let g = u8::from_str_radix(&hex[3..5], 16).unwrap() as f64;
            let b = u8::from_str_radix(&hex[5..7], 16).unwrap() as f64;
            0.2126 * r + 0.7152 * g + 0.0722 * b
        }
        for t in crate::themes::THEMES {
            let (fg, bg, cur) = theme_osc_colors(t.colors);
            assert_eq!(fg.len(), 7);
            assert_eq!(bg.len(), 7);
            assert_eq!(cur.len(), 7);
            let fg_lum = parse_lum(&fg);
            let bg_lum = parse_lum(&bg);
            assert!(fg_lum >= 165.0, "fg lum {} too dark for {}", fg_lum, t.name);
            assert!(bg_lum <= 38.0, "bg lum {} too bright for {}", bg_lum, t.name);
        }
    }
}
