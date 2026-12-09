#!/usr/bin/env sh
set -eu

REPO_ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
cd "$REPO_ROOT"

if ! command -v cargo >/dev/null 2>&1; then
    echo "Error: cargo not found. Install Rust via https://rustup.rs/ first." >&2
    exit 1
fi

echo "Building tgt (release)..."
cargo build --release

BIN="$REPO_ROOT/target/release/tgt"
if [ ! -f "$BIN" ]; then
    echo "Error: compiled binary not found at $BIN" >&2
    exit 1
fi

if [ -d "/usr/local/bin" ] && [ -w "/usr/local/bin" ]; then
    DEST="/usr/local/bin/tgt"
    install -m 0755 "$BIN" "$DEST"
else
    mkdir -p "$HOME/.local/bin"
    DEST="$HOME/.local/bin/tgt"
    install -m 0755 "$BIN" "$DEST"
    case ":$PATH:" in
        *":$HOME/.local/bin:"*) ;;
        *)
            echo "Note: $HOME/.local/bin is not in your PATH."
            echo "Add: export PATH=\"\$HOME/.local/bin:\$PATH\""
            ;;
    esac
fi

echo "Installed tgt to $DEST"
