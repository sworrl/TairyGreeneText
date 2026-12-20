Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$rootThemesPath = Join-Path (Join-Path $repoRoot 'themes') 'themes.json'
$modDir = Join-Path $PSScriptRoot 'TairyGreeneText'
$modThemesPath = Join-Path $modDir 'themes.json'
$psd1Path = Join-Path $modDir 'TairyGreeneText.psd1'

function Assert-True {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) {
        throw "ASSERTION FAILED: $Message"
    }
}

$esc = [char]27
function Strip-Ansi {
    param([string]$Text)
    return [System.Text.RegularExpressions.Regex]::Replace($Text, '(?:\x1b\[[0-9;]*m|\\x1b\[[0-9;]*m|\\033\[[0-9;]*m)', '')
}

Write-Output ("Running TGT PowerShell tests on PowerShell {0} ({1})..." -f $PSVersionTable.PSVersion, $PSVersionTable.PSEdition)

# 1. Verify themes.json sync, counts, and color legibility
$rootBytes = [System.IO.File]::ReadAllBytes($rootThemesPath)
$modBytes = [System.IO.File]::ReadAllBytes($modThemesPath)
Assert-True ($rootBytes.Length -eq $modBytes.Length) 'themes.json byte length mismatch between root and module'
for ($i = 0; $i -lt $rootBytes.Length; $i++) {
    if ($rootBytes[$i] -ne $modBytes[$i]) {
        throw "themes.json content mismatch at byte $i"
    }
}

Import-Module $psd1Path -Force

$allThemes = @(Get-TairyGreeneTheme)
Assert-True ($allThemes.Count -ge 253) ("Expected >= 253 themes, got {0}" -f $allThemes.Count)
Assert-True ((@($allThemes | Where-Object { $_.Category -eq 'core' })).Count -eq 53) 'Expected 53 core themes'
Assert-True ((@($allThemes | Where-Object { $_.Category -eq 'state' })).Count -eq 50) 'Expected 50 state themes'
Assert-True ((@($allThemes | Where-Object { $_.Category -eq 'project' })).Count -ge 150) 'Expected >= 150 project themes'
Assert-True ((@($allThemes | Where-Object { $_.Dark })).Count -eq 11) 'Expected 11 dark themes'

foreach ($th in $allThemes) {
    Assert-True ($th.Colors.Count -ge 3) ("Theme '{0}' has fewer than 3 colors" -f $th.Name)
    foreach ($code in $th.Colors) {
        Assert-True ($code -ge 17 -and ($code -lt 232 -or $code -gt 235)) ("Illegible or SYS16 color $code in theme '{0}'" -f $th.Name)
    }
}

$hi = Get-TairyGreeneTheme -Name 'Hawaii'
Assert-True ($hi.Sentence -match 'Pono') 'Hawaii slogan missing'
$mn = Get-TairyGreeneTheme -Name 'Minnesota'
Assert-True ($mn.Sentence -match 'Nord') 'Minnesota slogan missing'

# 2. Case/separator-insensitive lookup (including imported project themes)
Assert-True ((Get-TairyGreeneTheme -Name 'Tairy Greene').Name -eq 'tairy greene') 'Title case lookup failed'
Assert-True ((Get-TairyGreeneTheme -Name 'tairy-greene').Name -eq 'tairy greene') 'Hyphen lookup failed'
Assert-True ((Get-TairyGreeneTheme -Name 'texas').Name -eq 'Texas') 'Lowercase state lookup failed'
Assert-True ((Get-TairyGreeneTheme -Name 'New_York').Name -eq 'New York') 'Underscore state lookup failed'
Assert-True ((Get-TairyGreeneTheme -Name 'Corset-Obsidian').Name -eq 'corset obsidian') 'Project theme lookup failed (AssemView)'
Assert-True ((Get-TairyGreeneTheme -Name 'hatsune_miku').Name -eq 'hatsune miku') 'Project theme lookup failed (Arcobocconotto)'
Assert-True ((Get-TairyGreeneTheme -Name 'Chrono Trigger').Name -eq 'chrono trigger') 'Project theme lookup failed (ANUS)'

# 3. Modes, pipeline, indentation preservation
$charOut = Format-TairyGreeneText -InputObject '  hello world' -Theme fire -Mode Char
Assert-True ($charOut.StartsWith("$esc[38;5;196m ")) 'Char mode did not preserve/color leading space'
Assert-True ((Strip-Ansi $charOut) -eq '  hello world') 'Char mode roundtrip failed'

$wordOut = Format-TairyGreeneText -InputObject '  hello world' -Theme fire -Mode Word
Assert-True ($wordOut.StartsWith("  $esc[38;5;196mhello$esc[0m $esc[38;5;202mworld$esc[0m")) ("Word mode unexpected: $wordOut")

$lineOut = @('one', 'two') | tgt -Theme fire -Mode Line
Assert-True ($lineOut.Count -eq 2) 'Pipeline line count failed'
Assert-True ($lineOut[0] -eq "$esc[38;5;196mone$esc[0m") 'Line mode line 0 failed'
Assert-True ($lineOut[1] -eq "$esc[38;5;202mtwo$esc[0m") 'Line mode line 1 failed'

# 4. Version, Help, All, List, Category, GuiColors, legacy THEME_COLORS_GUI
$ver = tgt -Version
Assert-True ($ver -match '3\.2\.0' -and $ver -match 'Maximum Yelling!') 'Version output mismatch'

$listAll = @(tgt -List)
Assert-True ($listAll.Count -eq $allThemes.Count) 'tgt -List count mismatch'

$listProj = @(tgt -List -Category Project)
Assert-True ($listProj.Count -ge 150) 'tgt -List -Category Project count mismatch'

$allCore = @(tgt -All -Category Core)
Assert-True ($allCore.Count -gt 53) 'tgt -All -Category Core output too short'

$helpOut = tgt -Help
Assert-True ($helpOut -match 'GNU General Public License v3\.0') 'Help GPL notice missing'
Assert-True ($helpOut -match '-Prompt') 'Help missing -Prompt documentation'

$gui1 = @(tgt -GuiColors -Theme fire)
$gui2 = @(tgt fire THEME_COLORS_GUI)
Assert-True ($gui1.Count -eq 4 -and $gui2.Count -eq 4) 'GuiColors count mismatch'
Assert-True ($gui1[0] -eq $gui2[0] -and $gui1[3] -eq $gui2[3]) 'GuiColors legacy vs flag mismatch'

# 5. Prompt + PSReadLine + PS7 PSStyle + config persistence + TabExpansion2
$tmpDir = Join-Path ([System.IO.Path]::GetTempPath()) ("tgt_ps_test_" + [System.Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null
$prevCfgEnv = $env:TGT_CONFIG_PATH
$env:TGT_CONFIG_PATH = Join-Path $tmpDir 'prompt.json'

try {
    $null = tgt -Prompt fire
    Assert-True (Test-Path -LiteralPath $env:TGT_CONFIG_PATH) 'prompt.json not written'
    $cfgFire = [System.IO.File]::ReadAllText($env:TGT_CONFIG_PATH, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
    Assert-True ($null -ne $cfgFire.colors -and $cfgFire.colors.Count -ge 3) 'prompt.json did not cache theme colors for fast startup'
    $promptStr = & (Get-Command prompt)
    $promptPlain = Strip-Ansi $promptStr
    Assert-True ($promptStr -match [regex]::Escape("$esc[38;5;196m")) 'global:prompt did not emit fire ANSI color'
    Assert-True ($promptPlain.StartsWith(([string][char]0x250C) + ([string][char]0x2500))) ("TwoLine prompt missing top box corner: $promptPlain")
    Assert-True ($promptPlain.Contains(([string][char]0x2514) + ([string][char]0x2500) + ' PS>')) ("TwoLine prompt missing bottom input line: $promptPlain")

    $null = tgt -Prompt fire -PromptStyle Compact
    $compactPlain = Strip-Ansi (& (Get-Command prompt))
    Assert-True ($compactPlain.StartsWith('PS ') -and (-not $compactPlain.Contains("`n"))) ("Compact prompt mismatch: $compactPlain")
    $null = tgt -Prompt fire -PromptStyle TwoLine

    # Verify cached command validator (zsh-syntax-highlighting style)
    $valOk1 = & (Get-Module TairyGreeneText) { script:Test-TgtCommandValid 'Get-ChildItem' }
    $valOk2 = & (Get-Module TairyGreeneText) { script:Test-TgtCommandValid 'if' }
    $valOk3 = & (Get-Module TairyGreeneText) { script:Test-TgtCommandValid 'tgt' }
    $valBad = & (Get-Module TairyGreeneText) { script:Test-TgtCommandValid 'definitely_not_a_real_cmd_xyz_999' }
    Assert-True ($valOk1 -and $valOk2 -and $valOk3 -and (-not $valBad)) 'Test-TgtCommandValid returned unexpected result'

    if (Get-Command Get-PSReadLineOption -ErrorAction SilentlyContinue) {
        $psrl = Get-PSReadLineOption
        Assert-True ($psrl.CommandColor -eq "$esc[38;5;196m") ("PSReadLine CommandColor mismatch: {0}" -f $psrl.CommandColor)
    }

    if ($PSVersionTable.PSVersion.Major -ge 7 -and $null -ne (Get-Variable -Name PSStyle -ErrorAction SilentlyContinue)) {
        Assert-True ($PSStyle.Formatting.TableHeader -eq "$esc[38;5;196m") 'PS7 PSStyle TableHeader not themed'
        Assert-True ($PSStyle.FileInfo.Extension['.dll'] -eq "$esc[38;5;202m") ("PS7 FileInfo .dll not themed: {0}" -f $PSStyle.FileInfo.Extension['.dll'])
        Assert-True ($PSStyle.FileInfo.Extension['.ps1'] -eq "$esc[38;5;196m") 'PS7 FileInfo .ps1 not themed'
        Assert-True ($PSStyle.FileInfo.Extension['.json'] -eq "$esc[38;5;214m") 'PS7 FileInfo .json not themed'
    }

    $oscErrors = @(& (Get-Module TairyGreeneText) {
        script:Ensure-TgtThemesLoaded
        $errs = @()
        foreach ($th in $script:Themes) {
            $pal = Get-TgtTerminalPalette -ThemeObj $th
            if ($pal.Foreground -notmatch '^#[0-9a-f]{6}$' -or $pal.Background -notmatch '^#[0-9a-f]{6}$' -or $pal.Cursor -notmatch '^#[0-9a-f]{6}$') {
                $errs += "Invalid hex on $($th.Name)"
                continue
            }
            $fr = [Convert]::ToInt32($pal.Foreground.Substring(1, 2), 16)
            $fg = [Convert]::ToInt32($pal.Foreground.Substring(3, 2), 16)
            $fb = [Convert]::ToInt32($pal.Foreground.Substring(5, 2), 16)
            $flum = 0.2126 * $fr + 0.7152 * $fg + 0.0722 * $fb
            if ($flum -lt 165) { $errs += "FG too dark ($flum) on $($th.Name)" }

            $br = [Convert]::ToInt32($pal.Background.Substring(1, 2), 16)
            $bg = [Convert]::ToInt32($pal.Background.Substring(3, 2), 16)
            $bb = [Convert]::ToInt32($pal.Background.Substring(5, 2), 16)
            $blum = 0.2126 * $br + 0.7152 * $bg + 0.0722 * $bb
            if ($blum -gt 38) { $errs += "BG too bright ($blum) on $($th.Name)" }

            if (-not ($pal.ApplySequence.Contains(']10;#') -and $pal.ApplySequence.Contains(']11;#') -and $pal.ApplySequence.Contains(']12;#'))) {
                $errs += "ApplySequence missing OSC codes on $($th.Name)"
            }
            if (-not ($pal.ResetSequence.Contains(']110') -and $pal.ResetSequence.Contains(']111') -and $pal.ResetSequence.Contains(']112'))) {
                $errs += "ResetSequence missing OSC reset codes on $($th.Name)"
            }
        }
        return $errs
    })
    Assert-True ($oscErrors.Count -eq 0) ("OSC palette errors: {0}" -f ($oscErrors -join '; '))

    $null = tgt -Use 'corset obsidian'
    $cfgJson = [System.IO.File]::ReadAllText($env:TGT_CONFIG_PATH, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
    Assert-True ($cfgJson.theme -eq 'corset obsidian') 'Config did not persist corset obsidian'

    $null = tgt -Prompt 'hatsune miku'
    $promptMiku = & (Get-Command prompt)
    Assert-True ((Strip-Ansi $promptMiku) -match 'PS>') 'Miku prompt failed'

    $null = tgt -Prompt random
    $cfgRand = [System.IO.File]::ReadAllText($env:TGT_CONFIG_PATH, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
    Assert-True ($cfgRand.theme -eq 'random') 'Config did not persist random'

    $null = tgt -ResetPrompt -Quiet
    Assert-True (-not (Test-Path -LiteralPath $env:TGT_CONFIG_PATH)) 'ResetPrompt did not remove temp config'
    $restoredPrompt = & (Get-Command prompt)
    Assert-True ($restoredPrompt -notmatch [regex]::Escape("$esc[38;5;")) 'ResetPrompt left ANSI escape in prompt'
    if ($PSVersionTable.PSVersion.Major -ge 7 -and $null -ne (Get-Variable -Name PSStyle -ErrorAction SilentlyContinue)) {
        Assert-True (-not $PSStyle.FileInfo.Extension.ContainsKey('.dll')) 'ResetPrompt did not restore PS7 FileInfo .dll extension'
    }

    $comp1 = @(TabExpansion2 -inputScript 'tgt -Prompt tairy' -cursorColumn 17).CompletionMatches | ForEach-Object { $_.CompletionText }
    Assert-True ($comp1 -contains "'tairy greene'") 'TabExpansion2 missing tairy greene on -Prompt'
    $comp2 = @(TabExpansion2 -inputScript 'tgt -Prompt rand' -cursorColumn 16).CompletionMatches | ForEach-Object { $_.CompletionText }
    Assert-True ($comp2 -contains 'random') 'TabExpansion2 missing random on -Prompt'
    $comp3 = @(TabExpansion2 -inputScript 'tgt -Theme "chrono' -cursorColumn 18).CompletionMatches | ForEach-Object { $_.CompletionText }
    Assert-True ($comp3 -contains "'chrono trigger'") 'TabExpansion2 missing chrono trigger on -Theme'

    # 6. File input, TGTify (.ps1 & ScriptBlock), Infect/Disinfect
    $txtFile = Join-Path $tmpDir 'sample.txt'
    [System.IO.File]::WriteAllText($txtFile, "  alpha`r`nbeta`r`n", [System.Text.Encoding]::UTF8)
    $fileOut = @(tgt $txtFile -Theme ocean)
    Assert-True ($fileOut.Count -eq 2 -and (Strip-Ansi $fileOut[0]) -eq '  alpha') 'File input failed'

    $psScript = Join-Path $tmpDir 'echo_test.ps1'
    [System.IO.File]::WriteAllText($psScript, "Write-Output 'line one'`r`nWrite-Output 'line two'`r`n", [System.Text.Encoding]::ASCII)
    $tgtifyOut = @(tgt -TGTify $psScript -Theme fire -Mode Line)
    Assert-True ($tgtifyOut.Count -eq 2 -and (Strip-Ansi $tgtifyOut[1]) -eq 'line two') 'TGTify .ps1 failed'

    $sbOut = @(tgt -ScriptBlock { Write-Output 'sb1'; Write-Output 'sb2' } -Theme neon)
    Assert-True ($sbOut.Count -eq 2 -and (Strip-Ansi $sbOut[0]) -eq 'sb1') 'TGTify ScriptBlock failed'

    $pyDemo = Join-Path $tmpDir 'infect_demo.py'
    [System.IO.File]::WriteAllText($pyDemo, 'print(tgt_placeholder("Hello", "neon"))' + "`n", [System.Text.Encoding]::UTF8)
    $null = tgt -Infect $pyDemo -Theme neon -Backup
    Assert-True (Test-Path -LiteralPath "$pyDemo.bak") 'Infect backup missing'
    $infectedRaw = [System.IO.File]::ReadAllText($pyDemo, [System.Text.Encoding]::UTF8)
    Assert-True ($infectedRaw -match '\\x1b\[38;5;226m') 'Infect replacement missing'

    $null = tgt -Disinfect $pyDemo
    $cleanedRaw = [System.IO.File]::ReadAllText($pyDemo, [System.Text.Encoding]::UTF8)
    Assert-True ($cleanedRaw -eq 'print("Hello")' + "`n") ("Disinfect mismatch: $cleanedRaw")
} finally {
    $env:TGT_CONFIG_PATH = $prevCfgEnv
    if (Test-Path -LiteralPath $tmpDir) {
        Remove-Item -LiteralPath $tmpDir -Recurse -Force
    }
}

Write-Output 'ALL POWERSHELL TESTS PASSED.'
