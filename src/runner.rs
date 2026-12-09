use std::io::{BufRead, BufReader};
use std::path::Path;
use std::process::{Command, Stdio};
use std::sync::{Arc, Mutex};
use std::thread;

use crate::color::{colorize_line, ColorMode};
use crate::themes::Theme;

pub fn run_tgtify(
    command: &str,
    args: &[String],
    theme: &Theme,
    mode: ColorMode,
) -> Result<i32, String> {
    let mut child = spawn_target(command, args)?;

    let stdout = child.stdout.take();
    let stderr = child.stderr.take();
    let io_lock = Arc::new(Mutex::new(()));

    let out_handle = stdout.map(|stream| {
        let lock = Arc::clone(&io_lock);
        let t = *theme;
        thread::spawn(move || {
            let reader = BufReader::new(stream);
            for (idx, line_res) in reader.lines().enumerate() {
                if let Ok(line) = line_res {
                    let colored = colorize_line(&line, &t, mode, idx);
                    let _guard = lock.lock().unwrap_or_else(|e| e.into_inner());
                    println!("{colored}");
                }
            }
        })
    });

    let err_handle = stderr.map(|stream| {
        let lock = Arc::clone(&io_lock);
        let t = *theme;
        thread::spawn(move || {
            let reader = BufReader::new(stream);
            for (idx, line_res) in reader.lines().enumerate() {
                if let Ok(line) = line_res {
                    let colored = colorize_line(&line, &t, mode, idx);
                    let _guard = lock.lock().unwrap_or_else(|e| e.into_inner());
                    eprintln!("{colored}");
                }
            }
        })
    });

    if let Some(h) = out_handle {
        let _ = h.join();
    }
    if let Some(h) = err_handle {
        let _ = h.join();
    }

    let status = child
        .wait()
        .map_err(|e| format!("Failed waiting on '{command}': {e}"))?;
    Ok(status.code().unwrap_or(1))
}

#[cfg(unix)]
fn spawn_target(command: &str, args: &[String]) -> Result<std::process::Child, String> {
    use std::io::ErrorKind;

    match Command::new(command)
        .args(args)
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
    {
        Ok(child) => Ok(child),
        Err(err)
            if matches!(err.kind(), ErrorKind::PermissionDenied | ErrorKind::NotFound)
                && Path::new(command).is_file() =>
        {
            let ext = Path::new(command)
                .extension()
                .and_then(|e| e.to_str())
                .map(|s| s.to_ascii_lowercase());
            let interp = match ext.as_deref() {
                Some("sh") => "sh",
                Some("py") => "python3",
                _ => {
                    return Err(format!("Failed to execute '{command}': {err}"));
                }
            };
            Command::new(interp)
                .arg(command)
                .args(args)
                .stdout(Stdio::piped())
                .stderr(Stdio::piped())
                .spawn()
                .map_err(|e| format!("Failed to execute '{command}' via '{interp}': {e}"))
        }
        Err(err) => Err(format!("Failed to execute '{command}': {err}")),
    }
}

#[cfg(windows)]
fn spawn_target(command: &str, args: &[String]) -> Result<std::process::Child, String> {
    let ext = Path::new(command)
        .extension()
        .and_then(|e| e.to_str())
        .map(|s| s.to_ascii_lowercase());

    let mut cmd = match ext.as_deref() {
        Some("ps1") => {
            let shell = if command_exists("pwsh") {
                "pwsh"
            } else {
                "powershell"
            };
            let mut c = Command::new(shell);
            c.args(["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", command])
                .args(args);
            c
        }
        Some("bat") | Some("cmd") => {
            let mut c = Command::new("cmd");
            c.args(["/C", command]).args(args);
            c
        }
        Some("py") => {
            let mut c = Command::new("python");
            c.arg(command).args(args);
            c
        }
        _ => {
            let mut c = Command::new(command);
            c.args(args);
            c
        }
    };

    cmd.stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .map_err(|e| format!("Failed to execute '{command}': {e}"))
}

#[cfg(windows)]
fn command_exists(name: &str) -> bool {
    if let Some(paths) = std::env::var_os("PATH") {
        for dir in std::env::split_paths(&paths) {
            for ext in ["", ".exe", ".cmd", ".bat"] {
                let candidate = dir.join(format!("{name}{ext}"));
                if candidate.is_file() {
                    return true;
                }
            }
        }
    }
    false
}
