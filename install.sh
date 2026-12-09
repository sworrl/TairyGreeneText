#!/usr/bin/env sh
set -eu

REPO_SLUG="sworrl/TairyGreeneText"
REF="main"
CUSTOM_DIR=""
FORCE=0
UNINSTALL=0
ENABLE_PROMPT=0
PROMPT_THEME="tairy greene"
QUIET=0

while [ "$#" -gt 0 ]; do
    case "$1" in
        --uninstall)
            UNINSTALL=1
            shift
            ;;
        --force)
            FORCE=1
            shift
            ;;
        --dir)
            [ "$#" -ge 2 ] || { echo "Error: --dir requires a path" >&2; exit 1; }
            CUSTOM_DIR="$2"
            shift 2
            ;;
        --ref)
            [ "$#" -ge 2 ] || { echo "Error: --ref requires a branch or tag" >&2; exit 1; }
            REF="$2"
            shift 2
            ;;
        --enable-prompt)
            ENABLE_PROMPT=1
            shift
            ;;
        --theme)
            [ "$#" -ge 2 ] || { echo "Error: --theme requires a theme name" >&2; exit 1; }
            PROMPT_THEME="$2"
            shift 2
            ;;
        --quiet|-q)
            QUIET=1
            shift
            ;;
        -h|--help)
            cat <<'EOF'
Tairy Greene Text (TGT) Linux Installer

Usage:
  curl -fsSL https://raw.githubusercontent.com/sworrl/TairyGreeneText/main/install.sh | sh
  ./install.sh [options]

Options:
  --dir <path>      Install binary into <path> instead of /usr/local/bin or ~/.local/bin
  --ref <ref>       GitHub branch or tag to install from (default: main)
  --enable-prompt   Add tgt --shell-init snippet to ~/.bashrc (and ~/.zshrc if present)
  --theme <name>    Theme for --enable-prompt (default: "tairy greene")
  --force           Rebuild and reinstall even if already at latest version
  --uninstall       Remove installed tgt binary and shell prompt hook
  --quiet, -q       Suppress banner and progress output
EOF
            exit 0
            ;;
        *)
            echo "Error: Unknown option '$1'. Run with --help." >&2
            exit 1
            ;;
    esac
done

IS_TTY=0
if [ -t 1 ]; then
    IS_TTY=1
fi

print_banner() {
    [ "$QUIET" -eq 0 ] || return 0
    if [ "$IS_TTY" -eq 1 ]; then
        printf '\n'
        printf '\033[38;5;226m * * * * }===============================================}\033[0m\n'
        printf '\033[38;5;190m  * * *  }  TAIRY GREENE TEXT  //  FALCON TECHNIX        }\033[0m\n'
        printf '\033[38;5;154m * * * * }  THE TAIRY GREENE MACHINE - MAXIMUM YELLING!  }\033[0m\n'
        printf '\033[38;5;118m=========================================================}\033[0m\n'
        printf '\033[38;5;82mOOOOOOOO }  "It\047s Tairy.. and it\047s Yellowish-Greene!"    }\033[0m\n'
        printf '\n'
    else
        printf '\n'
        printf ' * * * * }===============================================}\n'
        printf '  * * *  }  TAIRY GREENE TEXT  //  FALCON TECHNIX        }\n'
        printf ' * * * * }  THE TAIRY GREENE MACHINE - MAXIMUM YELLING!  }\n'
        printf '=========================================================}\n'
        printf 'OOOOOOOO }  "It'\''s Tairy.. and it'\''s Yellowish-Greene!"    }\n'
        printf '\n'
    fi
}

draw_progress() {
    [ "$QUIET" -eq 0 ] || return 0
    pct="$1"
    step="$2"
    detail="$3"
    filled=$((pct * 24 / 100))
    empty=$((24 - filled))
    bar=""
    i=0
    while [ "$i" -lt "$filled" ]; do
        bar="${bar}#"
        i=$((i + 1))
    done
    while [ "$i" -lt 24 ]; do
        bar="${bar}."
        i=$((i + 1))
    done

    if [ "$IS_TTY" -eq 1 ]; then
        printf '\r\033[38;5;154m[%s]\033[0m %3d%%  %s: %s   ' "$bar" "$pct" "$step" "$detail"
        if [ "$pct" -ge 100 ]; then
            printf '\n'
        fi
    else
        printf '[%s] %3d%%  %s: %s\n' "$bar" "$pct" "$step" "$detail"
    fi
}

parse_cargo_version() {
    sed -n 's/^version *= *"\([^"]*\)".*/\1/p' "$1" | head -n 1
}

parse_installed_version() {
    bin_path="$1"
    if [ -x "$bin_path" ]; then
        out="$("$bin_path" --version 2>/dev/null || true)"
        printf '%s' "$out" | sed -n 's/.*version \([0-9][0-9.]*\).*/\1/p' | head -n 1
    fi
}

fetch_to_file() {
    url="$1"
    dest="$2"
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL "$url" -o "$dest"
    elif command -v wget >/dev/null 2>&1; then
        wget -qO "$dest" "$url"
    else
        echo "Error: neither curl nor wget is installed." >&2
        exit 1
    fi
}

strip_rc_block() {
    rc_file="$1"
    [ -f "$rc_file" ] || return 0
    tmp_rc="${rc_file}.tgt_tmp.$$"
    awk '
        /^# >>> TairyGreeneText theme >>>$/ { skip=1; next }
        /^# <<< TairyGreeneText theme <<<$/ { skip=0; next }
        !skip { print }
    ' "$rc_file" > "$tmp_rc"
    mv "$tmp_rc" "$rc_file"
}

add_rc_block() {
    rc_file="$1"
    shell_name="$2"
    strip_rc_block "$rc_file"
    {
        printf '\n# >>> TairyGreeneText theme >>>\n'
        printf 'if command -v tgt >/dev/null 2>&1; then\n'
        printf '    eval "$(tgt --shell-init %s -theme "%s")"\n' "$shell_name" "$PROMPT_THEME"
        printf 'fi\n'
        printf '# <<< TairyGreeneText theme <<<\n'
    } >> "$rc_file"
}

pick_install_dir() {
    if [ -n "$CUSTOM_DIR" ]; then
        printf '%s' "$CUSTOM_DIR"
    elif [ -d "/usr/local/bin" ] && [ -w "/usr/local/bin" ]; then
        printf '/usr/local/bin'
    else
        printf '%s/.local/bin' "$HOME"
    fi
}

STAGE_DIR=""
cleanup() {
    if [ -n "$STAGE_DIR" ] && [ -d "$STAGE_DIR" ]; then
        rm -rf "$STAGE_DIR"
    fi
}
trap cleanup EXIT INT TERM

print_banner

TARGET_DIR="$(pick_install_dir)"
DEST="$TARGET_DIR/tgt"

if [ "$UNINSTALL" -eq 1 ]; then
    draw_progress 30 "Detect" "Checking installed tgt binary"
    if [ -f "$DEST" ]; then
        rm -f "$DEST"
        STATUS="Removed $DEST"
    else
        STATUS="No installed binary found at $DEST"
    fi
    strip_rc_block "$HOME/.bashrc"
    strip_rc_block "$HOME/.zshrc"
    draw_progress 100 "Done" "$STATUS"
    exit 0
fi

draw_progress 15 "Detect" "Checking existing installation in $TARGET_DIR"
INSTALLED_VER="$(parse_installed_version "$DEST")"

# Determine if running inside local repository checkout
SCRIPT_DIR=""
if [ -n "${0:-}" ] && [ -f "$0" ]; then
    SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
fi

LOCAL_REPO=""
if [ -n "$SCRIPT_DIR" ] && [ -f "$SCRIPT_DIR/Cargo.toml" ] && [ -f "$SCRIPT_DIR/themes/themes.json" ]; then
    LOCAL_REPO="$SCRIPT_DIR"
elif [ -f "./Cargo.toml" ] && [ -f "./themes/themes.json" ]; then
    LOCAL_REPO="$(pwd)"
fi

draw_progress 35 "Source" "Checking latest available TGT version"

if [ -n "$LOCAL_REPO" ]; then
    TARGET_VER="$(parse_cargo_version "$LOCAL_REPO/Cargo.toml")"
    BUILD_DIR="$LOCAL_REPO"
else
    STAGE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/tgt_install.XXXXXX")"
    REMOTE_CARGO="$STAGE_DIR/Cargo.toml"
    fetch_to_file "https://raw.githubusercontent.com/$REPO_SLUG/$REF/Cargo.toml" "$REMOTE_CARGO"
    TARGET_VER="$(parse_cargo_version "$REMOTE_CARGO")"
fi

if [ -z "$TARGET_VER" ]; then
    echo "Error: could not determine target version from Cargo.toml." >&2
    exit 1
fi

NEED_BUILD=1
STATUS_MSG="INSTALL  v$TARGET_VER"

if [ -n "$INSTALLED_VER" ] && [ "$INSTALLED_VER" = "$TARGET_VER" ] && [ "$FORCE" -eq 0 ]; then
    if [ -n "$LOCAL_REPO" ] && [ -f "$LOCAL_REPO/target/release/tgt" ] && command -v sha256sum >/dev/null 2>&1; then
        H_SRC="$(sha256sum "$LOCAL_REPO/target/release/tgt" | awk '{print $1}')"
        H_DST="$(sha256sum "$DEST" | awk '{print $1}')"
        if [ "$H_SRC" = "$H_DST" ]; then
            NEED_BUILD=0
            STATUS_MSG="UP TO DATE v$TARGET_VER"
        else
            STATUS_MSG="UPDATE   v$TARGET_VER (binary refreshed)"
        fi
    else
        NEED_BUILD=0
        STATUS_MSG="UP TO DATE v$TARGET_VER"
    fi
elif [ -n "$INSTALLED_VER" ] && [ "$INSTALLED_VER" != "$TARGET_VER" ]; then
    STATUS_MSG="UPDATE   v$INSTALLED_VER -> v$TARGET_VER"
fi

if [ "$NEED_BUILD" -eq 1 ]; then
    if ! command -v cargo >/dev/null 2>&1; then
        echo "" >&2
        echo "Error: cargo not found. Install Rust via https://rustup.rs/ first." >&2
        exit 1
    fi

    if [ -z "$LOCAL_REPO" ]; then
        draw_progress 50 "Download" "Fetching source tarball ($REF)"
        TAR_FILE="$STAGE_DIR/src.tar.gz"
        fetch_to_file "https://github.com/$REPO_SLUG/archive/refs/heads/$REF.tar.gz" "$TAR_FILE"
        tar -xzf "$TAR_FILE" -C "$STAGE_DIR"
        BUILD_DIR="$(find "$STAGE_DIR" -mindepth 1 -maxdepth 1 -type d | head -n 1)"
    fi

    draw_progress 70 "Build" "Compiling release binary (zero external deps)"
    (cd "$BUILD_DIR" && cargo build --release --quiet)

    BIN="$BUILD_DIR/target/release/tgt"
    [ -f "$BIN" ] || { echo "Error: compiled binary not found at $BIN" >&2; exit 1; }

    draw_progress 88 "Install" "Installing $DEST"
    mkdir -p "$TARGET_DIR"
    install -m 0755 "$BIN" "$DEST"
else
    draw_progress 88 "Check" "Binary already matches v$TARGET_VER"
fi

if [ "$ENABLE_PROMPT" -eq 1 ]; then
    add_rc_block "$HOME/.bashrc" "bash"
    if [ -f "$HOME/.zshrc" ]; then
        add_rc_block "$HOME/.zshrc" "zsh"
    fi
fi

FINAL_VER="$("$DEST" --version 2>/dev/null || printf 'Tairy Greene Text v%s' "$TARGET_VER")"
draw_progress 100 "Ready" "$STATUS_MSG"

if [ "$QUIET" -eq 0 ]; then
    printf '\n'
    printf '  Binary : %s\n' "$DEST"
    printf '  Status : %s\n' "$STATUS_MSG"
    printf '  Check  : %s\n' "$FINAL_VER"
    case ":$PATH:" in
        *":$TARGET_DIR:"*) ;;
        *)
            printf '\nNote: %s is not in your PATH.\n' "$TARGET_DIR"
            printf 'Add: export PATH="%s:$PATH"\n' "$TARGET_DIR"
            ;;
    esac
    if [ "$ENABLE_PROMPT" -eq 0 ]; then
        printf '\nOptional Linux prompt & OSC terminal tinting:\n'
        printf '  eval "$(%s --shell-init bash -theme "%s")"\n' "$DEST" "$PROMPT_THEME"
    fi
fi
