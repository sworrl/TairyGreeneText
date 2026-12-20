# Tairy Greene Text (TGT) v3.2.0

Tairy Greene Text colorizes terminal text, piped output, files, and script output using 267 256-color ANSI themes (53 core themes, all 50 US states, and 164 project themes).

v3.2.0 replaces the old Python script with two native implementations backed by one shared [themes.json](themes/themes.json) file: a PowerShell module for Windows PowerShell 5.1 and PowerShell 7, and a zero-dependency Rust CLI (`tgt`) for Linux and Windows.

## Install

PowerShell 7 and Windows PowerShell 5.1:

```powershell
irm https://raw.githubusercontent.com/sworrl/TairyGreeneText/main/install.ps1 | iex
```

Linux:

```sh
curl -fsSL https://raw.githubusercontent.com/sworrl/TairyGreeneText/main/install.sh | sh
```

Both installers detect existing installs, compare versions and SHA-256 hashes, and update in place without overwriting your saved theme. Pass `-NoPrompt` on PowerShell to skip `$PROFILE` prompt setup, or `-Uninstall` / `--uninstall` to remove it.

## Screenshots

PowerShell 7 TUI (`tairy greene` theme: gradient prompt, `PSReadLine` syntax colors, `$PSStyle` extensions, and OSC 10/11/12 terminal tinting):

![PowerShell 7 TUI](docs/screenshots/powershell-tui.png)

Theme showcase across Core, US State, and Local Project palettes:

![Theme Showcase](docs/screenshots/themes-showcase.png)

Interactive TUI theme picker (`tgt -Browse`):

![Interactive Theme Picker](docs/screenshots/theme-picker.png)

One-line PowerShell installer with ASCII banner, live progress bar, and version detection:

![One-Line Installer](docs/screenshots/installer.png)

## PowerShell (Windows PowerShell 5.1 and PowerShell 7)

If you cloned the repo locally, run the root installer (installs for both PowerShell 7 and Windows PowerShell 5.1 and wires `$PROFILE`):

```powershell
pwsh -NoProfile -File .\install.ps1
```

Once installed, `tgt` auto-loads in new PowerShell 7 and 5.1 sessions with tab completion for all 267 theme names:

```powershell
tgt -Theme "Tairy Greene" "Hello World"
"This is piped" | tgt -Theme ocean -Mode Word
Get-Content .\notes.txt | tgt -Theme neon -Mode Line
tgt .\notes.txt -Theme fire
tgt -All -Category Project
tgt -List -Category Project
tgt -TGTify .\my_script.ps1 -Theme cyberpunk
tgt -ScriptBlock { Get-Date; Get-Location } -Theme sunset
tgt -Prompt "hatsune miku"
tgt -Prompt random
tgt -Browse
tgt -ResetPrompt
```

By default `install.ps1` adds a fast profile hook to `$PROFILE` (lazy-loads `themes.json` and skips Roslyn `Add-Type` on PowerShell 7) that enables:

- **2-line stylized directory prompt** (`TwoLine` default, `-PromptStyle Compact` for single-line): top line shows the directory (`~` for `$HOME`, bold leaf folder), an `[ADMIN]` badge when elevated, the git branch read straight from `.git/HEAD` (no `git.exe` spawn), and `[exit <code>]` if the previous command failed.
- **Live command validation (`zsh-syntax-highlighting` / `fish` style)**: cached `Get-Command` / path lookup turns unknown commands red as you press Space/Backspace and keeps valid commands in the active theme color. Pass `-NoLiveValidation` to turn it off.
- **Inline history autosuggestions (`zsh-autosuggestions` style)**: enables `PSReadLine` `History` predictions in `InlineView` on PSReadLine 2.1+ (pass `-NoPredictions` to turn it off).
- **Theme colors across the whole TUI**: `PSReadLine` syntax tokens, PowerShell 7 `$PSStyle` output and `$PSStyle.FileInfo.Extension` file types (`.dll`, `.ps1`, `.rs`, `.json`, etc.), and OSC 10/11/12 terminal foreground/background/cursor tinting (pass `-NoTerminalColors` to keep stock terminal colors).

Exported PowerShell commands:

- `Write-TairyGreeneText` (aliased to `tgt`)
- `Format-TairyGreeneText`
- `Get-TairyGreeneTheme`
- `Show-TairyGreeneThemes`
- `Invoke-TairyGreeneScript`
- `Set-TairyGreeneTheme` (aliased to `Set-TairyGreenePrompt`)
- `Reset-TairyGreeneTheme` (aliased to `Reset-TairyGreenePrompt`)
- `Select-TairyGreeneTheme`
- `Install-TairyGreeneText` / `Uninstall-TairyGreeneText`

Run the PowerShell test suite in both shells:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\powershell\test.ps1
pwsh -NoProfile -File .\powershell\test.ps1
```

## Linux (Native Rust CLI)

Build and install `tgt` from a local clone:

```sh
./install.sh
```

Or with Cargo directly:

```sh
cargo build --release
./target/release/tgt -install
```

By default `install.sh` and `-install` copy `tgt` to `/usr/local/bin/tgt` if writable, or `$HOME/.local/bin/tgt`. Pass `--enable-prompt` to `install.sh` to wire `tgt --shell-init` into your shell rc.

Linux usage and shell prompt init:

```sh
eval "$(tgt --shell-init bash -theme "corset obsidian")"
tgt -theme "Tairy Greene" "Hello World"
echo "This is piped" | tgt -theme ocean -mode word
tgt ./notes.txt -theme fire -mode line
tgt -TGTify ./my_script.sh -theme fire
tgt -infect ./app.py -theme neon --backup
tgt -disinfect ./app.py
tgt -all --projects
tgt -list --projects
```

## Windows Native Binary (`tgt.exe`)

If you also want a standalone Windows `.exe` outside PowerShell:

```powershell
cargo build --release
.\target\release\tgt.exe -install
```

This installs `tgt.exe` to `%LOCALAPPDATA%\Programs\TairyGreeneText\` and adds that directory to your user `PATH`.

## Options and Color Modes

Both the Rust CLI and PowerShell module accept the legacy single-dash flags (`-theme`, `-all`, `-TGTify`, `-infect`, `-disinfect`, `-install`, `-uninstall`, `-v`) and modern flags (`--theme`, `--mode`, `--list`, `--core`, `--projects`, `--states`, `--shell-init`, `--backup`, `--gui-colors`, `--version`, `--help`).

Three color modes are supported:

- `char` (default): cycles theme colors per character.
- `word`: cycles theme colors per word while keeping whitespace intact.
- `line`: cycles theme colors per line.

Theme names are matched case-insensitively with spaces, hyphens, and underscores treated the same (`"Tairy Greene"`, `"tairy-greene"`, and `"New_York"` all resolve). If `-theme` is omitted, a random theme is picked.

## Themes (267 Total)

- **53 core themes**: `fire`, `ice`, `earth`, `rainbow`, `forest`, `ocean`, `seafoam`, `usa`, `easter`, `fart`, `sprite`, `pepsi`, `windows 98`, `windows xp`, `macos`, `xbox`, `playstation`, `bigfoot`, `dankpods`, `alien`, `mardi gras`, `gunmetal`, `google`, `gemini`, `sunset`, `mint`, `cyberpunk`, `coffee`, `strawberry`, `lavender`, `neon`, `autumnal`, `70s`, `80s`, `90s`, `darkness`, `midnight`, `shadow`, `obsidian`, `nightsky`, `deepsea`, `tairy greene`, `beef floater`, `diarrhea times`, `pills`, `wet asphalt`, `tv static`, `grape soda`, `lime jello`, `blue raspberry`, `cotton candy`, `circuit board`, `toxic waste`.
- **50 US states**: `Alabama` through `Wyoming` with each state's slogan.
- **164 project themes**: curated palettes from `ANUS`, `arcobocconotto`, `AssemView`, `SLAP`, and `Tetra` (run `tgt -list --projects` to see all of them).

All 267 themes use legible xterm-256 colors (`17..255`) with system-16 and near-black foreground stops filtered out so text stays readable on dark terminals.

## License

GNU General Public License v3.0. See [LICENSE](LICENSE).

Justin (Falcon Technix)
