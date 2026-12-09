use std::env;
use std::fs;
use std::path::{Path, PathBuf};

#[cfg(unix)]
pub fn install(custom_dir: Option<&Path>) -> Result<PathBuf, String> {
    use std::os::unix::fs::PermissionsExt;

    let exe = env::current_exe().map_err(|e| format!("Failed to locate current binary: {e}"))?;
    let target_dir = match custom_dir {
        Some(d) => d.to_path_buf(),
        None => pick_unix_install_dir()?,
    };
    fs::create_dir_all(&target_dir)
        .map_err(|e| format!("Failed to create '{}': {e}", target_dir.display()))?;

    let dest = target_dir.join("tgt");
    if exe != dest {
        fs::copy(&exe, &dest)
            .map_err(|e| format!("Failed to copy to '{}': {e}", dest.display()))?;
    }
    let perms = fs::Permissions::from_mode(0o755);
    fs::set_permissions(&dest, perms)
        .map_err(|e| format!("Failed to chmod 755 '{}': {e}", dest.display()))?;

    if !dir_in_path(&target_dir) {
        eprintln!(
            "Note: '{}' is not in your PATH. Add `export PATH=\"{}:$PATH\"` to your shell rc.",
            target_dir.display(),
            target_dir.display()
        );
    }
    Ok(dest)
}

#[cfg(unix)]
pub fn uninstall(custom_dir: Option<&Path>) -> Result<Vec<PathBuf>, String> {
    let mut removed = Vec::new();
    let candidates: Vec<PathBuf> = match custom_dir {
        Some(d) => vec![d.join("tgt")],
        None => {
            let mut list = vec![PathBuf::from("/usr/local/bin/tgt")];
            if let Some(home) = env::var_os("HOME") {
                list.push(PathBuf::from(home).join(".local/bin/tgt"));
            }
            list
        }
    };

    for cand in candidates {
        if cand.exists() {
            fs::remove_file(&cand)
                .map_err(|e| format!("Failed to remove '{}': {e}", cand.display()))?;
            removed.push(cand);
        }
    }
    Ok(removed)
}

#[cfg(unix)]
fn pick_unix_install_dir() -> Result<PathBuf, String> {
    let sys = PathBuf::from("/usr/local/bin");
    if is_dir_writable(&sys) {
        return Ok(sys);
    }
    let home = env::var_os("HOME").ok_or_else(|| "HOME is not set".to_string())?;
    Ok(PathBuf::from(home).join(".local/bin"))
}

#[cfg(unix)]
fn is_dir_writable(dir: &Path) -> bool {
    if !dir.is_dir() {
        return false;
    }
    let probe = dir.join(format!(".tgt_probe_{}", std::process::id()));
    match fs::OpenOptions::new()
        .write(true)
        .create_new(true)
        .open(&probe)
    {
        Ok(_) => {
            let _ = fs::remove_file(&probe);
            true
        }
        Err(_) => false,
    }
}

#[cfg(windows)]
pub fn install(custom_dir: Option<&Path>) -> Result<PathBuf, String> {
    let exe = env::current_exe().map_err(|e| format!("Failed to locate current binary: {e}"))?;
    let manage_path = custom_dir.is_none();
    let target_dir = match custom_dir {
        Some(d) => d.to_path_buf(),
        None => {
            let local_app_data = env::var_os("LOCALAPPDATA")
                .ok_or_else(|| "LOCALAPPDATA is not set".to_string())?;
            PathBuf::from(local_app_data)
                .join("Programs")
                .join("TairyGreeneText")
        }
    };

    fs::create_dir_all(&target_dir)
        .map_err(|e| format!("Failed to create '{}': {e}", target_dir.display()))?;

    let dest = target_dir.join("tgt.exe");
    if exe != dest {
        fs::copy(&exe, &dest)
            .map_err(|e| format!("Failed to copy to '{}': {e}", dest.display()))?;
    }

    if manage_path {
        add_to_windows_user_path(&target_dir)?;
    }

    Ok(dest)
}

#[cfg(windows)]
pub fn uninstall(custom_dir: Option<&Path>) -> Result<Vec<PathBuf>, String> {
    let manage_path = custom_dir.is_none();
    let target_dir = match custom_dir {
        Some(d) => d.to_path_buf(),
        None => {
            let local_app_data = env::var_os("LOCALAPPDATA")
                .ok_or_else(|| "LOCALAPPDATA is not set".to_string())?;
            PathBuf::from(local_app_data)
                .join("Programs")
                .join("TairyGreeneText")
        }
    };

    let mut removed = Vec::new();
    let dest = target_dir.join("tgt.exe");
    if dest.exists() {
        fs::remove_file(&dest)
            .map_err(|e| format!("Failed to remove '{}': {e}", dest.display()))?;
        removed.push(dest);
    }

    if manage_path {
        let _ = remove_from_windows_user_path(&target_dir);
        if target_dir.exists() {
            let _ = fs::remove_dir(&target_dir);
        }
    }

    Ok(removed)
}

#[cfg(windows)]
fn add_to_windows_user_path(dir: &Path) -> Result<(), String> {
    let dir_str = dir.to_string_lossy().to_string();
    let escaped = dir_str.replace('\'', "''");
    let script = format!(
        "$d = '{escaped}'; \
         $cur = [Environment]::GetEnvironmentVariable('Path', 'User'); \
         $parts = @(); if ($cur) {{ $parts = $cur -split ';' | Where-Object {{ $_ -ne '' }} }}; \
         if (-not ($parts | Where-Object {{ $_.TrimEnd('\\') -ieq $d.TrimEnd('\\') }})) {{ \
           $newPath = (($parts + $d) -join ';'); \
           [Environment]::SetEnvironmentVariable('Path', $newPath, 'User') \
         }}"
    );
    run_ps_env_script(&script)
}

#[cfg(windows)]
fn remove_from_windows_user_path(dir: &Path) -> Result<(), String> {
    let dir_str = dir.to_string_lossy().to_string();
    let escaped = dir_str.replace('\'', "''");
    let script = format!(
        "$d = '{escaped}'; \
         $cur = [Environment]::GetEnvironmentVariable('Path', 'User'); \
         if ($cur) {{ \
           $parts = $cur -split ';' | Where-Object {{ $_ -ne '' -and $_.TrimEnd('\\') -ine $d.TrimEnd('\\') }}; \
           [Environment]::SetEnvironmentVariable('Path', ($parts -join ';'), 'User') \
         }}"
    );
    run_ps_env_script(&script)
}

#[cfg(windows)]
fn run_ps_env_script(script: &str) -> Result<(), String> {
    let out = std::process::Command::new("powershell")
        .args(["-NoProfile", "-Command", script])
        .output()
        .map_err(|e| format!("Failed to update user PATH: {e}"))?;
    if !out.status.success() {
        let err = String::from_utf8_lossy(&out.stderr);
        return Err(format!("Failed updating user PATH: {err}"));
    }
    Ok(())
}

#[cfg(unix)]
fn dir_in_path(dir: &Path) -> bool {
    if let Some(paths) = env::var_os("PATH") {
        for p in env::split_paths(&paths) {
            if p == dir {
                return true;
            }
        }
    }
    false
}
