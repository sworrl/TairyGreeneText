# Tairy Greene Text (TGT) v3.0.0

Tairy Greene Text colorizes terminal text, piped output, files, and script output using 103 256-color ANSI themes (53 core themes and all 50 US states).

v3.0.0 replaces the old Python script with two native implementations backed by one shared [themes.json](themes/themes.json) file: a PowerShell module for Windows PowerShell 5.1 and PowerShell 7, and a zero-dependency Rust CLI (`tgt`) for Linux and Windows.

## PowerShell (Windows PowerShell 5.1 and PowerShell 7)

Install the module into your user Modules folders (both PowerShell 7 and Windows PowerShell 5.1):

```powershell
pwsh -NoProfile -File .\powershell\install.ps1
```

Once installed, `tgt` auto-loads in new PowerShell 7 and 5.1 sessions with tab completion for all 103 theme names:

```powershell
tgt -Theme "Tairy Greene" "Hello World"
"This is piped" | tgt -Theme ocean -Mode Word
Get-Content .\notes.txt | tgt -Theme neon -Mode Line
tgt .\notes.txt -Theme fire
tgt -All
tgt -List
tgt -TGTify .\my_script.ps1 -Theme cyberpunk
tgt -ScriptBlock { Get-Date; Get-Location } -Theme sunset
```

You can also call the PowerShell cmdlets directly:

- `Write-TairyGreeneText` (aliased to `tgt`)
- `Format-TairyGreeneText` (returns ANSI-colored strings in the pipeline)
- `Get-TairyGreeneTheme` (returns theme objects with `Name`, `Category`, `Dark`, `Colors`, `Sentence`, `Preview`)
- `Show-TairyGreeneThemes`
- `Invoke-TairyGreeneScript`
- `Install-TairyGreeneText` / `Uninstall-TairyGreeneText`

To run the PowerShell test suite in both shells:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\powershell\test.ps1
pwsh -NoProfile -File .\powershell\test.ps1
```

## Linux (Native Rust CLI)

Build and install `tgt` on Linux:

```sh
./scripts/install.sh
```

Or with Cargo directly:

```sh
cargo build --release
./target/release/tgt -install
```

By default `-install` copies `tgt` to `/usr/local/bin/tgt` if writable, or `$HOME/.local/bin/tgt`.

Linux usage:

```sh
tgt -theme "Tairy Greene" "Hello World"
echo "This is piped" | tgt -theme ocean -mode word
tgt ./notes.txt -theme fire -mode line
tgt -TGTify ./my_script.sh -theme fire
tgt -infect ./app.py -theme neon --backup
tgt -disinfect ./app.py
tgt -all
tgt -list
```

## Windows Native Binary (`tgt.exe`)

If you also want a standalone Windows `.exe` outside PowerShell:

```powershell
cargo build --release
.\target\release\tgt.exe -install
```

This installs `tgt.exe` to `%LOCALAPPDATA%\Programs\TairyGreeneText\` and adds that directory to your user `PATH`.

## Options and Color Modes

Both the Rust CLI and PowerShell module accept the legacy single-dash flags (`-theme`, `-all`, `-TGTify`, `-infect`, `-disinfect`, `-install`, `-uninstall`, `-v`) and modern flags (`--theme`, `--mode`, `--list`, `--core`, `--states`, `--backup`, `--gui-colors`, `--version`, `--help`).

Three color modes are supported:

- `char` (default): cycles theme colors per character.
- `word`: cycles theme colors per word while keeping whitespace intact.
- `line`: cycles theme colors per line.

Theme names are matched case-insensitively with spaces, hyphens, and underscores treated the same (`"Tairy Greene"`, `"tairy-greene"`, and `"New_York"` all resolve). If `-theme` is omitted, a random theme is picked.

## Themes (103 Total)

53 core themes:

- `fire`, `ice`, `earth`, `rainbow`, `forest`, `ocean`, `seafoam`, `usa`, `easter`, `fart`
- `sprite`, `pepsi`, `windows 98`, `windows xp`, `macos`, `xbox`, `playstation`, `bigfoot`, `dankpods`, `alien`
- `mardi gras`, `gunmetal`, `google`, `gemini`, `sunset`, `mint`, `cyberpunk`, `coffee`, `strawberry`, `lavender`
- `neon`, `autumnal`, `70s`, `80s`, `90s`, `darkness`, `midnight`, `shadow`, `obsidian`, `nightsky`
- `deepsea`, `tairy greene`, `beef floater`, `diarrhea times`, `pills`, `wet asphalt`, `tv static`, `grape soda`, `lime jello`, `blue raspberry`
- `cotton candy`, `circuit board`, `toxic waste`

Plus all 50 US states (`Alabama` through `Wyoming`) with each state's slogan.

## License

GNU General Public License v3.0. See [LICENSE](LICENSE).

Justin (Falcon Technix)
