use std::fs;
use std::io::Write;
use std::process::{Command, Stdio};

fn bin_path() -> &'static str {
    env!("CARGO_BIN_EXE_tgt")
}

#[test]
fn version_and_list() {
    let ver = Command::new(bin_path()).arg("--version").output().unwrap();
    assert!(ver.status.success());
    let stdout = String::from_utf8_lossy(&ver.stdout);
    assert!(stdout.contains("3.2.0"));
    assert!(stdout.contains("Maximum Yelling!"));

    let list = Command::new(bin_path()).arg("-list").output().unwrap();
    assert!(list.status.success());
    let lines: Vec<&str> = std::str::from_utf8(&list.stdout).unwrap().lines().collect();
    assert!(lines.len() >= 253);

    let proj = Command::new(bin_path())
        .args(["-list", "--projects"])
        .output()
        .unwrap();
    assert!(proj.status.success());
    let proj_lines: Vec<&str> = std::str::from_utf8(&proj.stdout).unwrap().lines().collect();
    assert!(proj_lines.len() >= 150);
    assert!(proj_lines.contains(&"corset obsidian"));
    assert!(proj_lines.contains(&"hatsune miku"));
}

#[test]
fn shell_init_emits_ps1() {
    let out = Command::new(bin_path())
        .args(["--shell-init", "bash", "-theme", "hatsune miku"])
        .output()
        .unwrap();
    assert!(out.status.success());
    let s = String::from_utf8_lossy(&out.stdout);
    assert!(s.contains("export PS1="));
    assert!(s.contains("hatsune miku"));
    assert!(s.contains("┌─"));
    assert!(s.contains("└─"));
    assert!(s.contains("_tgt_git_branch"));
    assert!(s.contains("\\e]10;#"));
    assert!(s.contains("\\e]11;#"));
    assert!(s.contains("\\e]12;#"));

    let rst = Command::new(bin_path())
        .args(["--shell-init", "reset"])
        .output()
        .unwrap();
    assert!(rst.status.success());
    let rs = String::from_utf8_lossy(&rst.stdout);
    assert!(rs.contains("\\e]110"));
}

#[test]
fn piped_stdin_preserves_indentation() {
    let mut child = Command::new(bin_path())
        .args(["-theme", "Tairy Greene"])
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()
        .unwrap();

    child
        .stdin
        .as_mut()
        .unwrap()
        .write_all(b"    indented line\nsecond line\n")
        .unwrap();
    let out = child.wait_with_output().unwrap();
    assert!(out.status.success());
    let s = String::from_utf8_lossy(&out.stdout);
    assert!(s.contains("\x1b[38;5;226m "));
    assert!(s.contains("\x1b[0m"));
}

#[test]
fn file_input_and_modes() {
    let dir = std::env::temp_dir().join(format!("tgt_test_{}", std::process::id()));
    fs::create_dir_all(&dir).unwrap();
    let file = dir.join("sample.txt");
    fs::write(&file, "  hello world\nsecond line\n").unwrap();

    let out = Command::new(bin_path())
        .args(["-theme", "fire", "-mode", "word", file.to_str().unwrap()])
        .output()
        .unwrap();
    assert!(out.status.success());
    let s = String::from_utf8_lossy(&out.stdout);
    assert!(s.starts_with("  \x1b[38;5;196mhello\x1b[0m \x1b[38;5;202mworld\x1b[0m"));

    let _ = fs::remove_dir_all(&dir);
}

#[test]
fn unknown_theme_suggests_close_match() {
    let out = Command::new(bin_path())
        .args(["-theme", "tairy", "hi"])
        .output()
        .unwrap();
    assert!(!out.status.success());
    let err = String::from_utf8_lossy(&out.stderr);
    assert!(err.contains("tairy greene"));
}

#[test]
fn infect_and_disinfect_cli_roundtrip() {
    let dir = std::env::temp_dir().join(format!("tgt_inf_{}", std::process::id()));
    fs::create_dir_all(&dir).unwrap();
    let file = dir.join("demo.py");
    fs::write(&file, "print(tgt_placeholder(\"Hello\", \"neon\"))\n").unwrap();

    let inf = Command::new(bin_path())
        .args(["-infect", file.to_str().unwrap(), "-theme", "neon", "--backup"])
        .output()
        .unwrap();
    assert!(inf.status.success());
    assert!(dir.join("demo.py.bak").exists());
    let infected_txt = fs::read_to_string(&file).unwrap();
    assert!(infected_txt.contains("\\x1b[38;5;226m"));

    let dis = Command::new(bin_path())
        .args(["-disinfect", file.to_str().unwrap()])
        .output()
        .unwrap();
    assert!(dis.status.success());
    let cleaned_txt = fs::read_to_string(&file).unwrap();
    assert_eq!(cleaned_txt, "print(\"Hello\")\n");

    let _ = fs::remove_dir_all(&dir);
}

#[test]
fn install_and_uninstall_custom_dir() {
    let dir = std::env::temp_dir().join(format!("tgt_inst_{}", std::process::id()));
    let _ = fs::remove_dir_all(&dir);

    let inst = Command::new(bin_path())
        .args(["-install", "--dir", dir.to_str().unwrap()])
        .output()
        .unwrap();
    assert!(inst.status.success());

    #[cfg(windows)]
    let expected = dir.join("tgt.exe");
    #[cfg(not(windows))]
    let expected = dir.join("tgt");
    assert!(expected.is_file());

    let uninst = Command::new(bin_path())
        .args(["-uninstall", "--dir", dir.to_str().unwrap()])
        .output()
        .unwrap();
    assert!(uninst.status.success());
    assert!(!expected.exists());

    let _ = fs::remove_dir_all(&dir);
}
