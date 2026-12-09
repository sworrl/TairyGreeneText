use std::env;
use std::fs;
use std::path::Path;

#[derive(Debug)]
enum JsonVal {
    Str(String),
    Num(i64),
    Bool(bool),
    Arr(Vec<JsonVal>),
    Obj(Vec<(String, JsonVal)>),
    Null,
}

struct Parser<'a> {
    bytes: &'a [u8],
    pos: usize,
}

impl<'a> Parser<'a> {
    fn new(src: &'a str) -> Self {
        Self {
            bytes: src.as_bytes(),
            pos: 0,
        }
    }

    fn skip_ws(&mut self) {
        while self.pos < self.bytes.len() {
            match self.bytes[self.pos] {
                b' ' | b'\t' | b'\r' | b'\n' => self.pos += 1,
                _ => break,
            }
        }
    }

    fn peek(&mut self) -> Option<u8> {
        self.skip_ws();
        self.bytes.get(self.pos).copied()
    }

    fn next_byte(&mut self) -> Result<u8, String> {
        if self.pos >= self.bytes.len() {
            return Err("Unexpected end of JSON".to_string());
        }
        let b = self.bytes[self.pos];
        self.pos += 1;
        Ok(b)
    }

    fn expect(&mut self, expected: u8) -> Result<(), String> {
        self.skip_ws();
        let b = self.next_byte()?;
        if b != expected {
            return Err(format!(
                "Expected '{}' at byte {}, found '{}'",
                expected as char,
                self.pos - 1,
                b as char
            ));
        }
        Ok(())
    }

    fn parse_value(&mut self) -> Result<JsonVal, String> {
        match self.peek() {
            Some(b'"') => self.parse_string().map(JsonVal::Str),
            Some(b'{') => self.parse_object(),
            Some(b'[') => self.parse_array(),
            Some(b't') => {
                self.consume_literal(b"true")?;
                Ok(JsonVal::Bool(true))
            }
            Some(b'f') => {
                self.consume_literal(b"false")?;
                Ok(JsonVal::Bool(false))
            }
            Some(b'n') => {
                self.consume_literal(b"null")?;
                Ok(JsonVal::Null)
            }
            Some(b'-') | Some(b'0'..=b'9') => self.parse_number().map(JsonVal::Num),
            Some(c) => Err(format!("Unexpected byte '{}' at {}", c as char, self.pos)),
            None => Err("Unexpected EOF".to_string()),
        }
    }

    fn consume_literal(&mut self, lit: &[u8]) -> Result<(), String> {
        self.skip_ws();
        if self.bytes[self.pos..].starts_with(lit) {
            self.pos += lit.len();
            Ok(())
        } else {
            Err(format!("Invalid literal at byte {}", self.pos))
        }
    }

    fn parse_string(&mut self) -> Result<String, String> {
        self.expect(b'"')?;
        let mut out = String::new();
        while self.pos < self.bytes.len() {
            let b = self.bytes[self.pos];
            if b == b'"' {
                self.pos += 1;
                return Ok(out);
            }
            if b == b'\\' {
                self.pos += 1;
                let esc = self.next_byte()?;
                match esc {
                    b'"' => out.push('"'),
                    b'\\' => out.push('\\'),
                    b'/' => out.push('/'),
                    b'b' => out.push('\u{0008}'),
                    b'f' => out.push('\u{000C}'),
                    b'n' => out.push('\n'),
                    b'r' => out.push('\r'),
                    b't' => out.push('\t'),
                    b'u' => {
                        let code = self.parse_hex4()?;
                        if (0xD800..=0xDBFF).contains(&code) {
                            if self.pos + 1 < self.bytes.len()
                                && self.bytes[self.pos] == b'\\'
                                && self.bytes[self.pos + 1] == b'u'
                            {
                                self.pos += 2;
                                let low = self.parse_hex4()?;
                                if !(0xDC00..=0xDFFF).contains(&low) {
                                    return Err("Invalid UTF-16 surrogate pair".to_string());
                                }
                                let cp = 0x10000
                                    + (((code as u32 - 0xD800) << 10) | (low as u32 - 0xDC00));
                                let ch = char::from_u32(cp)
                                    .ok_or_else(|| "Invalid Unicode code point".to_string())?;
                                out.push(ch);
                            } else {
                                return Err("Lone high surrogate in JSON".to_string());
                            }
                        } else {
                            let ch = char::from_u32(code as u32)
                                .ok_or_else(|| "Invalid Unicode escape".to_string())?;
                            out.push(ch);
                        }
                    }
                    other => return Err(format!("Unsupported escape \\{}", other as char)),
                }
            } else if b < 0x80 {
                out.push(b as char);
                self.pos += 1;
            } else {
                let s = std::str::from_utf8(&self.bytes[self.pos..])
                    .map_err(|e| format!("Invalid UTF-8 in JSON string: {e}"))?;
                let ch = s.chars().next().ok_or("Empty UTF-8 slice")?;
                out.push(ch);
                self.pos += ch.len_utf8();
            }
        }
        Err("Unterminated string in JSON".to_string())
    }

    fn parse_hex4(&mut self) -> Result<u16, String> {
        if self.pos + 4 > self.bytes.len() {
            return Err("Incomplete \\uXXXX escape".to_string());
        }
        let hex = std::str::from_utf8(&self.bytes[self.pos..self.pos + 4])
            .map_err(|e| format!("Invalid hex UTF-8: {e}"))?;
        let val = u16::from_str_radix(hex, 16).map_err(|e| format!("Invalid \\uXXXX: {e}"))?;
        self.pos += 4;
        Ok(val)
    }

    fn parse_number(&mut self) -> Result<i64, String> {
        self.skip_ws();
        let start = self.pos;
        if self.bytes.get(self.pos) == Some(&b'-') {
            self.pos += 1;
        }
        while self.pos < self.bytes.len() && self.bytes[self.pos].is_ascii_digit() {
            self.pos += 1;
        }
        let s = std::str::from_utf8(&self.bytes[start..self.pos])
            .map_err(|e| format!("Invalid number bytes: {e}"))?;
        s.parse::<i64>()
            .map_err(|e| format!("Invalid integer '{s}': {e}"))
    }

    fn parse_array(&mut self) -> Result<JsonVal, String> {
        self.expect(b'[')?;
        let mut items = Vec::new();
        if self.peek() == Some(b']') {
            self.pos += 1;
            return Ok(JsonVal::Arr(items));
        }
        loop {
            items.push(self.parse_value()?);
            match self.peek() {
                Some(b',') => {
                    self.pos += 1;
                }
                Some(b']') => {
                    self.pos += 1;
                    break;
                }
                other => {
                    return Err(format!(
                        "Expected ',' or ']' in array at {}, got {:?}",
                        self.pos,
                        other.map(|b| b as char)
                    ))
                }
            }
        }
        Ok(JsonVal::Arr(items))
    }

    fn parse_object(&mut self) -> Result<JsonVal, String> {
        self.expect(b'{')?;
        let mut fields = Vec::new();
        if self.peek() == Some(b'}') {
            self.pos += 1;
            return Ok(JsonVal::Obj(fields));
        }
        loop {
            let key = self.parse_string()?;
            self.expect(b':')?;
            let val = self.parse_value()?;
            fields.push((key, val));
            match self.peek() {
                Some(b',') => {
                    self.pos += 1;
                }
                Some(b'}') => {
                    self.pos += 1;
                    break;
                }
                other => {
                    return Err(format!(
                        "Expected ',' or '}}' in object at {}, got {:?}",
                        self.pos,
                        other.map(|b| b as char)
                    ))
                }
            }
        }
        Ok(JsonVal::Obj(fields))
    }
}

fn get_field<'a>(fields: &'a [(String, JsonVal)], key: &str) -> Result<&'a JsonVal, String> {
    fields
        .iter()
        .find(|(k, _)| k == key)
        .map(|(_, v)| v)
        .ok_or_else(|| format!("Missing required field '{key}'"))
}

fn as_str(v: &JsonVal) -> Result<&str, String> {
    match v {
        JsonVal::Str(s) => Ok(s.as_str()),
        _ => Err("Expected string".to_string()),
    }
}

fn as_bool(v: &JsonVal) -> Result<bool, String> {
    match v {
        JsonVal::Bool(b) => Ok(*b),
        _ => Err("Expected bool".to_string()),
    }
}

fn as_obj(v: &JsonVal) -> Result<&[(String, JsonVal)], String> {
    match v {
        JsonVal::Obj(o) => Ok(o.as_slice()),
        _ => Err("Expected object".to_string()),
    }
}

fn as_arr(v: &JsonVal) -> Result<&[JsonVal], String> {
    match v {
        JsonVal::Arr(a) => Ok(a.as_slice()),
        _ => Err("Expected array".to_string()),
    }
}

fn rust_str_lit(s: &str) -> String {
    let mut out = String::with_capacity(s.len() + 2);
    out.push('"');
    for ch in s.chars() {
        match ch {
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

fn main() {
    let manifest_dir = env::var("CARGO_MANIFEST_DIR").expect("CARGO_MANIFEST_DIR missing");
    let themes_path = Path::new(&manifest_dir).join("themes").join("themes.json");
    println!("cargo:rerun-if-changed={}", themes_path.display());

    let raw = fs::read_to_string(&themes_path).expect("Failed to read themes/themes.json");
    let mut parser = Parser::new(&raw);
    let root = parser.parse_value().expect("Failed to parse themes.json");
    let root_obj = as_obj(&root).expect("Root JSON must be an object");

    let version = as_str(get_field(root_obj, "version").expect("version")).expect("version str");
    let codename =
        as_str(get_field(root_obj, "codename").expect("codename")).expect("codename str");
    let themes_arr = as_arr(get_field(root_obj, "themes").expect("themes")).expect("themes array");

    if themes_arr.len() < 103 {
        panic!(
            "Expected at least 103 themes in themes.json, found {}",
            themes_arr.len()
        );
    }

    let mut code = String::new();
    code.push_str(&format!(
        "pub const VERSION: &str = {};\n",
        rust_str_lit(version)
    ));
    code.push_str(&format!(
        "pub const CODENAME: &str = {};\n",
        rust_str_lit(codename)
    ));
    code.push_str("pub const THEMES: &[Theme] = &[\n");

    for (idx, item) in themes_arr.iter().enumerate() {
        let obj = as_obj(item).unwrap_or_else(|e| panic!("Theme {idx}: {e}"));
        let name = as_str(get_field(obj, "name").unwrap()).unwrap();
        let category = as_str(get_field(obj, "category").unwrap()).unwrap();
        let source = get_field(obj, "source")
            .ok()
            .and_then(|v| as_str(v).ok())
            .unwrap_or("tgt");
        let dark = as_bool(get_field(obj, "dark").unwrap()).unwrap();
        let sentence = as_str(get_field(obj, "sentence").unwrap()).unwrap();
        let colors_val = as_arr(get_field(obj, "colors").unwrap()).unwrap();

        if name.is_empty() {
            panic!("Theme {idx} has empty name");
        }
        if sentence.is_empty() {
            panic!("Theme '{name}' has empty sentence");
        }
        if colors_val.is_empty() {
            panic!("Theme '{name}' has empty colors");
        }

        let cat_variant = match category {
            "core" => "ThemeCategory::Core",
            "state" => "ThemeCategory::State",
            "project" => "ThemeCategory::Project",
            other => panic!("Theme '{name}' has unknown category '{other}'"),
        };

        let mut color_bytes = Vec::with_capacity(colors_val.len());
        for cv in colors_val {
            match cv {
                JsonVal::Num(n) if (0..=255).contains(n) => color_bytes.push(*n as u8),
                JsonVal::Num(n) => panic!("Theme '{name}' has out-of-range color {n}"),
                _ => panic!("Theme '{name}' has non-integer color"),
            }
        }

        let colors_lit = color_bytes
            .iter()
            .map(|b| b.to_string())
            .collect::<Vec<_>>()
            .join(", ");

        code.push_str(&format!(
            "    Theme {{ name: {}, category: {}, source: {}, dark: {}, colors: &[{}], sentence: {} }},\n",
            rust_str_lit(name),
            cat_variant,
            rust_str_lit(source),
            dark,
            colors_lit,
            rust_str_lit(sentence),
        ));
    }

    code.push_str("];\n");

    let out_dir = env::var("OUT_DIR").expect("OUT_DIR missing");
    let dest = Path::new(&out_dir).join("themes_generated.rs");
    fs::write(&dest, code).expect("Failed to write themes_generated.rs");
}
