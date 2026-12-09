use std::sync::atomic::{AtomicU64, Ordering};
use std::time::{SystemTime, UNIX_EPOCH};

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ThemeCategory {
    Core,
    State,
    Project,
}

#[derive(Debug, Clone, Copy)]
pub struct Theme {
    pub name: &'static str,
    pub category: ThemeCategory,
    #[allow(dead_code)]
    pub source: &'static str,
    #[allow(dead_code)]
    pub dark: bool,
    pub colors: &'static [u8],
    pub sentence: &'static str,
}

include!(concat!(env!("OUT_DIR"), "/themes_generated.rs"));

static RNG_COUNTER: AtomicU64 = AtomicU64::new(0);

pub fn normalize_name(input: &str) -> String {
    let mut out = String::with_capacity(input.len());
    let mut prev_space = true;
    for ch in input.trim().chars() {
        if ch.is_whitespace() || ch == '-' || ch == '_' {
            if !prev_space {
                out.push(' ');
                prev_space = true;
            }
        } else {
            for lc in ch.to_lowercase() {
                out.push(lc);
            }
            prev_space = false;
        }
    }
    if out.ends_with(' ') {
        out.pop();
    }
    out
}

pub fn find_theme(query: &str) -> Option<&'static Theme> {
    let norm = normalize_name(query);
    if norm.is_empty() {
        return None;
    }
    THEMES
        .iter()
        .find(|t| normalize_name(t.name) == norm)
}

pub fn suggest_themes(query: &str, max: usize) -> Vec<&'static str> {
    let norm = normalize_name(query);
    if norm.is_empty() {
        return Vec::new();
    }

    let mut scored: Vec<(usize, &'static str)> = THEMES
        .iter()
        .filter_map(|t| {
            let tn = normalize_name(t.name);
            if tn.contains(&norm) || norm.contains(&tn) {
                Some((0, t.name))
            } else {
                let dist = edit_distance(&norm, &tn);
                if dist <= 3 {
                    Some((dist + 1, t.name))
                } else {
                    None
                }
            }
        })
        .collect();

    scored.sort_by(|a, b| a.0.cmp(&b.0).then_with(|| a.1.cmp(b.1)));
    scored.into_iter().take(max).map(|(_, n)| n).collect()
}

fn edit_distance(a: &str, b: &str) -> usize {
    let a_chars: Vec<char> = a.chars().collect();
    let b_chars: Vec<char> = b.chars().collect();
    let mut prev: Vec<usize> = (0..=b_chars.len()).collect();
    let mut curr = vec![0; b_chars.len() + 1];

    for (i, ca) in a_chars.iter().enumerate() {
        curr[0] = i + 1;
        for (j, cb) in b_chars.iter().enumerate() {
            let cost = usize::from(ca != cb);
            curr[j + 1] = (prev[j + 1] + 1)
                .min(curr[j] + 1)
                .min(prev[j] + cost);
        }
        std::mem::swap(&mut prev, &mut curr);
    }
    prev[b_chars.len()]
}

fn next_u64() -> u64 {
    let nanos = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_nanos() as u64)
        .unwrap_or(0x9E37_79B9_7F4A_7C15);
    let pid = std::process::id() as u64;
    let seq = RNG_COUNTER.fetch_add(1, Ordering::Relaxed).wrapping_add(1);

    let mut z = nanos
        ^ pid.wrapping_mul(0xBF58_476D_1CE4_E5B9)
        ^ seq.wrapping_mul(0x9E37_79B9_7F4A_7C15);
    z = (z ^ (z >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
    z = (z ^ (z >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
    z ^ (z >> 31)
}

pub fn random_theme() -> &'static Theme {
    let idx = (next_u64() as usize) % THEMES.len();
    &THEMES[idx]
}

pub fn format_gui_colors(theme: &Theme) -> String {
    let c = theme.colors;
    let bg = c[0];
    let fg = c[c.len() - 1];
    let menu_bg = c.get(1).copied().unwrap_or(bg);
    let menu_fg = if c.len() >= 2 { c[c.len() - 2] } else { fg };
    format!(
        "background=\x1b[38;5;{bg}m\n\
         foreground=\x1b[38;5;{fg}m\n\
         menu_bg=\x1b[38;5;{menu_bg}m\n\
         menu_fg=\x1b[38;5;{menu_fg}m"
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn theme_counts_and_palette_legibility() {
        assert!(THEMES.len() >= 253);
        let core = THEMES
            .iter()
            .filter(|t| t.category == ThemeCategory::Core)
            .count();
        let state = THEMES
            .iter()
            .filter(|t| t.category == ThemeCategory::State)
            .count();
        let project = THEMES
            .iter()
            .filter(|t| t.category == ThemeCategory::Project)
            .count();
        assert_eq!(core, 53);
        assert_eq!(state, 50);
        assert!(project >= 150);
        assert_eq!(THEMES.iter().filter(|t| t.dark).count(), 11);

        for t in THEMES {
            assert!(!t.colors.is_empty(), "empty palette on {}", t.name);
            for &c in t.colors {
                assert!(
                    c >= 17 && !matches!(c, 232..=235),
                    "illegible or SYS16 color {} in {}",
                    c,
                    t.name
                );
            }
        }
    }

    #[test]
    fn lookup_is_case_and_separator_insensitive() {
        assert_eq!(find_theme("Tairy Greene").unwrap().name, "tairy greene");
        assert_eq!(find_theme("tairy-greene").unwrap().name, "tairy greene");
        assert_eq!(find_theme("tairy_greene").unwrap().name, "tairy greene");
        assert_eq!(find_theme("texas").unwrap().name, "Texas");
        assert_eq!(find_theme("New_York").unwrap().name, "New York");
        assert!(find_theme("not a real theme").is_none());
    }

    #[test]
    fn suggestions_work() {
        let s = suggest_themes("tairy", 5);
        assert!(s.contains(&"tairy greene"));
    }

    #[test]
    fn gui_colors_match_format() {
        let fire = find_theme("fire").unwrap();
        let gui = format_gui_colors(fire);
        let lines: Vec<&str> = gui.lines().collect();
        assert_eq!(lines.len(), 4);
        assert_eq!(lines[0], "background=\x1b[38;5;196m");
        assert_eq!(lines[1], "foreground=\x1b[38;5;229m");
        assert_eq!(lines[2], "menu_bg=\x1b[38;5;202m");
        assert_eq!(lines[3], "menu_fg=\x1b[38;5;226m");
    }
}
