param(
    [ValidateSet('Both', 'PS7', 'PS5')]
    [string]$Target = 'Both',

    [switch]$NoPrompt,

    [switch]$EnablePrompt,

    [switch]$DisablePrompt,

    [string]$DefaultTheme = 'tairy greene',

    [switch]$Force,

    [switch]$Uninstall,

    [string]$Ref = 'main',

    [string]$InstallRoot = '',

    [switch]$Quiet
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:Esc = [char]27
$script:Reset = "$script:Esc[0m"
$script:TgPalette = @(226, 190, 154, 118, 82, 46)
$script:MarkerStart = '# >>> TairyGreeneText theme >>>'
$script:MarkerEnd = '# <<< TairyGreeneText theme <<<'

function Enable-InstallerVt {
    if ($env:OS -ne 'Windows_NT') { return }
    if (-not ('TgtInstaller.VtConsole' -as [type])) {
        $code = @"
using System;
using System.Runtime.InteropServices;
namespace TgtInstaller {
    public static class VtConsole {
        [DllImport("kernel32.dll", SetLastError = true)]
        public static extern IntPtr GetStdHandle(int nStdHandle);
        [DllImport("kernel32.dll", SetLastError = true)]
        public static extern bool GetConsoleMode(IntPtr hConsoleHandle, out uint lpMode);
        [DllImport("kernel32.dll", SetLastError = true)]
        public static extern bool SetConsoleMode(IntPtr hConsoleHandle, uint dwMode);
        public static void Enable() {
            const uint VT = 0x0004;
            foreach (int id in new int[] { -11, -12 }) {
                IntPtr h = GetStdHandle(id);
                if (h != IntPtr.Zero && h != new IntPtr(-1)) {
                    uint m;
                    if (GetConsoleMode(h, out m)) { SetConsoleMode(h, m | VT); }
                }
            }
        }
    }
}
"@
        try { Add-Type -TypeDefinition $code -Language CSharp -ErrorAction Stop | Out-Null } catch { return }
    }
    try { [TgtInstaller.VtConsole]::Enable() } catch { }
}

function Format-TgGradient {
    param([string]$Text)
    if ([string]::IsNullOrEmpty($Text)) { return '' }
    $sb = [System.Text.StringBuilder]::new($Text.Length * 12)
    for ($i = 0; $i -lt $Text.Length; $i++) {
        $code = $script:TgPalette[$i % $script:TgPalette.Count]
        [void]$sb.Append("$script:Esc[38;5;$code`m")
        [void]$sb.Append($Text[$i])
    }
    [void]$sb.Append($script:Reset)
    return $sb.ToString()
}

function Write-TgtBanner {
    if ($Quiet) { return }
    $art = @(
        ' * * * * }===============================================}',
        '  * * *  }  TAIRY GREENE TEXT  //  FALCON TECHNIX        }',
        ' * * * * }  THE TAIRY GREENE MACHINE - MAXIMUM YELLING!  }',
        '=========================================================}',
        'OOOOOOOO }  "It''s Tairy.. and it''s Yellowish-Greene!"    }'
    )
    [Console]::WriteLine('')
    foreach ($line in $art) {
        [Console]::WriteLine((Format-TgGradient $line))
    }
    [Console]::WriteLine('')
}

function Write-TgtProgress {
    param(
        [int]$Percent,
        [string]$Step,
        [string]$Detail
    )
    if ($Quiet) { return }
    $width = 24
    $filled = [int][Math]::Floor(($Percent / 100.0) * $width)
    if ($filled -gt $width) { $filled = $width }
    $empty = $width - $filled
    $bar = ('#' * $filled) + ('.' * $empty)
    $coloredBar = Format-TgGradient ("[{0}]" -f $bar)
    $msg = ("{0} {1,3}%  {2}: {3}" -f $coloredBar, $Percent, $Step, $Detail)
    if (-not [Console]::IsOutputRedirected) {
        [Console]::Write("`r$msg   ")
        if ($Percent -ge 100) {
            [Console]::WriteLine('')
        }
    } else {
        [Console]::WriteLine($msg)
    }
}

function Get-FileSha256Hex {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return '' }
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [System.IO.File]::ReadAllBytes($Path)
        $hash = $sha.ComputeHash($bytes)
        return ([System.BitConverter]::ToString($hash)).Replace('-', '').ToLowerInvariant()
    } finally {
        $sha.Dispose()
    }
}

function Get-Psd1Version {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return '' }
    $txt = [System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8)
    $m = [System.Text.RegularExpressions.Regex]::Match($txt, "ModuleVersion\s*=\s*'([^']+)'")
    if ($m.Success) { return $m.Groups[1].Value }
    return ''
}

function Set-ProfilePromptBlock {
    param(
        [string]$ProfilePath,
        [bool]$Enable
    )
    $block = @(
        $script:MarkerStart,
        'Import-Module TairyGreeneText -ErrorAction SilentlyContinue',
        'if (Get-Command Set-TairyGreeneTheme -ErrorAction SilentlyContinue) { Set-TairyGreeneTheme -Quiet }',
        $script:MarkerEnd
    ) -join "`r`n"

    $existing = ''
    if (Test-Path -LiteralPath $ProfilePath -PathType Leaf) {
        $existing = [System.IO.File]::ReadAllText($ProfilePath, [System.Text.Encoding]::UTF8)
    }

    $escStart = [System.Text.RegularExpressions.Regex]::Escape($script:MarkerStart)
    $escEnd = [System.Text.RegularExpressions.Regex]::Escape($script:MarkerEnd)
    $pattern = "(?s)(?:\r?\n)*$escStart.*?$escEnd(?:\r?\n)*"
    $cleaned = [System.Text.RegularExpressions.Regex]::Replace($existing, $pattern, "`r`n").TrimEnd("`r", "`n")

    if ($Enable) {
        $dir = Split-Path -Parent $ProfilePath
        if (-not [string]::IsNullOrWhiteSpace($dir) -and -not (Test-Path -LiteralPath $dir)) {
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
        }
        $next = if ([string]::IsNullOrWhiteSpace($cleaned)) {
            $block + "`r`n"
        } else {
            $cleaned + "`r`n`r`n" + $block + "`r`n"
        }
        $changed = ($next -ne $existing)
        if ($changed) {
            [System.IO.File]::WriteAllText($ProfilePath, $next, [System.Text.Encoding]::UTF8)
        }
        return $changed
    } else {
        if (Test-Path -LiteralPath $ProfilePath -PathType Leaf) {
            $next = if ([string]::IsNullOrWhiteSpace($cleaned)) { '' } else { $cleaned + "`r`n" }
            if ($next -ne $existing) {
                [System.IO.File]::WriteAllText($ProfilePath, $next, [System.Text.Encoding]::UTF8)
                return $true
            }
        }
        return $false
    }
}

Enable-InstallerVt
Write-TgtBanner

$docsRoot = if (-not [string]::IsNullOrWhiteSpace($InstallRoot)) {
    $InstallRoot
} else {
    [Environment]::GetFolderPath('MyDocuments')
}

$targets = @()
if ($Target -eq 'Both' -or $Target -eq 'PS7') {
    $ps7Base = Join-Path $docsRoot 'PowerShell'
    $targets += [PSCustomObject]@{
        Name      = 'PowerShell 7'
        ModuleDir = Join-Path (Join-Path $ps7Base 'Modules') 'TairyGreeneText'
        Profile   = Join-Path $ps7Base 'Microsoft.PowerShell_profile.ps1'
    }
}
if ($Target -eq 'Both' -or $Target -eq 'PS5') {
    $ps5Base = Join-Path $docsRoot 'WindowsPowerShell'
    $targets += [PSCustomObject]@{
        Name      = 'Windows PowerShell 5.1'
        ModuleDir = Join-Path (Join-Path $ps5Base 'Modules') 'TairyGreeneText'
        Profile   = Join-Path $ps5Base 'Microsoft.PowerShell_profile.ps1'
    }
}

$files = @('TairyGreeneText.psd1', 'TairyGreeneText.psm1', 'themes.json')

if ($Uninstall) {
    Write-TgtProgress -Percent 25 -Step 'Detect' -Detail 'Checking installed TairyGreeneText modules'
    $removedList = @()
    foreach ($t in $targets) {
        $null = Set-ProfilePromptBlock -ProfilePath $t.Profile -Enable $false
        if (Test-Path -LiteralPath $t.ModuleDir) {
            Remove-Item -LiteralPath $t.ModuleDir -Recurse -Force
            $removedList += ("Removed {0}: {1}" -f $t.Name, $t.ModuleDir)
        } else {
            $removedList += ("Not installed ({0})" -f $t.Name)
        }
    }
    Write-TgtProgress -Percent 100 -Step 'Done' -Detail 'Uninstall complete'
    foreach ($line in $removedList) { Write-Output $line }
    return
}

Write-TgtProgress -Percent 15 -Step 'Detect' -Detail 'Inspecting existing PowerShell installations'

$installedInfo = @{}
foreach ($t in $targets) {
    $psd = Join-Path $t.ModuleDir 'TairyGreeneText.psd1'
    $ver = Get-Psd1Version -Path $psd
    $hashes = @{}
    foreach ($f in $files) {
        $hashes[$f] = Get-FileSha256Hex -Path (Join-Path $t.ModuleDir $f)
    }
    $installedInfo[$t.Name] = [PSCustomObject]@{
        Version = $ver
        Hashes  = $hashes
    }
}

Write-TgtProgress -Percent 40 -Step 'Source' -Detail 'Resolving latest module files'

$stageDir = $null
$sourceDir = $null
$createdStage = $false

try {
    $scriptDir = if (-not [string]::IsNullOrWhiteSpace($PSScriptRoot)) { $PSScriptRoot } else { '' }
    $localModDir = if (-not [string]::IsNullOrWhiteSpace($scriptDir)) {
        Join-Path (Join-Path $scriptDir 'powershell') 'TairyGreeneText'
    } else { '' }

    if (-not [string]::IsNullOrWhiteSpace($env:TGT_INSTALL_SOURCE_DIR) -and (Test-Path -LiteralPath $env:TGT_INSTALL_SOURCE_DIR -PathType Container)) {
        $sourceDir = $env:TGT_INSTALL_SOURCE_DIR
    } elseif (-not [string]::IsNullOrWhiteSpace($localModDir) -and (Test-Path -LiteralPath (Join-Path $localModDir 'TairyGreeneText.psd1') -PathType Leaf)) {
        $rootThemes = Join-Path (Join-Path $scriptDir 'themes') 'themes.json'
        $modThemes = Join-Path $localModDir 'themes.json'
        if (Test-Path -LiteralPath $rootThemes -PathType Leaf) {
            $srcBytes = [System.IO.File]::ReadAllBytes($rootThemes)
            $dstBytes = if (Test-Path -LiteralPath $modThemes -PathType Leaf) { [System.IO.File]::ReadAllBytes($modThemes) } else { @() }
            if ($srcBytes.Length -ne $dstBytes.Length -or (Get-FileSha256Hex $rootThemes) -ne (Get-FileSha256Hex $modThemes)) {
                [System.IO.File]::WriteAllBytes($modThemes, $srcBytes)
            }
        }
        $sourceDir = $localModDir
    } else {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $stageDir = Join-Path ([System.IO.Path]::GetTempPath()) ("tgt_stage_" + [System.Guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $stageDir -Force | Out-Null
        $createdStage = $true
        $baseUrl = "https://raw.githubusercontent.com/sworrl/TairyGreeneText/$Ref/powershell/TairyGreeneText"
        foreach ($f in $files) {
            $url = "$baseUrl/$f"
            $outPath = Join-Path $stageDir $f
            Invoke-WebRequest -Uri $url -OutFile $outPath -UseBasicParsing
        }
        $sourceDir = $stageDir
    }

    foreach ($f in $files) {
        $p = Join-Path $sourceDir $f
        if (-not (Test-Path -LiteralPath $p -PathType Leaf) -or (Get-Item -LiteralPath $p).Length -eq 0) {
            throw "Staging validation failed: missing or empty '$f'."
        }
    }
    $srcVersion = Get-Psd1Version -Path (Join-Path $sourceDir 'TairyGreeneText.psd1')
    if ([string]::IsNullOrWhiteSpace($srcVersion)) {
        throw 'Staging validation failed: could not read ModuleVersion from TairyGreeneText.psd1.'
    }
    $themesRaw = [System.IO.File]::ReadAllText((Join-Path $sourceDir 'themes.json'), [System.Text.Encoding]::UTF8)
    $themesDoc = $themesRaw | ConvertFrom-Json
    if ($null -eq $themesDoc.themes -or $themesDoc.themes.Count -lt 100) {
        throw 'Staging validation failed: themes.json is invalid or incomplete.'
    }

    $srcHashes = @{}
    foreach ($f in $files) {
        $srcHashes[$f] = Get-FileSha256Hex -Path (Join-Path $sourceDir $f)
    }

    Write-TgtProgress -Percent 65 -Step 'Compare' -Detail ("Checking installed state against v{0}" -f $srcVersion)

    $wirePrompt = (-not $NoPrompt) -and (-not $DisablePrompt)
    $results = @()
    $didCopy = $false

    foreach ($t in $targets) {
        $info = $installedInfo[$t.Name]
        $allMatch = ($info.Version -eq $srcVersion)
        if ($allMatch) {
            foreach ($f in $files) {
                if ($info.Hashes[$f] -ne $srcHashes[$f]) {
                    $allMatch = $false
                    break
                }
            }
        }

        if ([string]::IsNullOrWhiteSpace($info.Version)) {
            $status = ("INSTALL  v{0}" -f $srcVersion)
            $needCopy = $true
        } elseif (-not $allMatch -or $Force) {
            if ($info.Version -ne $srcVersion) {
                $status = ("UPDATE   v{0} -> v{1}" -f $info.Version, $srcVersion)
            } else {
                $status = ("UPDATE   v{0} (files refreshed)" -f $srcVersion)
            }
            $needCopy = $true
        } else {
            $status = ("UP TO DATE v{0}" -f $srcVersion)
            $needCopy = $false
        }

        if ($needCopy) {
            if (-not (Test-Path -LiteralPath $t.ModuleDir)) {
                New-Item -ItemType Directory -Path $t.ModuleDir -Force | Out-Null
            }
            foreach ($f in $files) {
                Copy-Item -LiteralPath (Join-Path $sourceDir $f) -Destination (Join-Path $t.ModuleDir $f) -Force
            }
            $didCopy = $true
        }

        $profChanged = $false
        if ($wirePrompt) {
            $profChanged = Set-ProfilePromptBlock -ProfilePath $t.Profile -Enable $true
        } elseif ($DisablePrompt) {
            $profChanged = Set-ProfilePromptBlock -ProfilePath $t.Profile -Enable $false
        }

        $results += [PSCustomObject]@{
            Name           = $t.Name
            Status         = $status
            ModuleDir      = $t.ModuleDir
            ProfileUpdated = $profChanged
        }
    }

    Write-TgtProgress -Percent 85 -Step 'Profile' -Detail ($(if ($wirePrompt) { 'Wiring PowerShell TUI profile hooks' } else { 'Skipping profile prompt hook' }))

    if ($wirePrompt) {
        $cfgPath = if (-not [string]::IsNullOrWhiteSpace($env:TGT_CONFIG_PATH)) {
            $env:TGT_CONFIG_PATH
        } elseif (-not [string]::IsNullOrWhiteSpace($InstallRoot)) {
            Join-Path $InstallRoot 'prompt.json'
        } elseif (-not [string]::IsNullOrWhiteSpace($env:APPDATA)) {
            Join-Path (Join-Path $env:APPDATA 'TairyGreeneText') 'prompt.json'
        } else {
            Join-Path (Join-Path (Join-Path $HOME '.config') 'tgt') 'prompt.json'
        }

        if ($PSBoundParameters.ContainsKey('DefaultTheme') -or -not (Test-Path -LiteralPath $cfgPath -PathType Leaf)) {
            $cfgDir = Split-Path -Parent $cfgPath
            if (-not [string]::IsNullOrWhiteSpace($cfgDir) -and -not (Test-Path -LiteralPath $cfgDir)) {
                New-Item -ItemType Directory -Path $cfgDir -Force | Out-Null
            }
            $defaultColors = $null
            if ($DefaultTheme -ne 'random') {
                $matchTheme = $themesDoc.themes | Where-Object { $_.name -ieq $DefaultTheme } | Select-Object -First 1
                if ($null -ne $matchTheme) {
                    $defaultColors = [int[]]$matchTheme.colors
                }
            }
            $cfgObj = [ordered]@{
                theme          = $DefaultTheme
                mode           = 'Char'
                promptStyle    = 'TwoLine'
                psReadLine     = $true
                psStyle        = $true
                terminalColors = $true
                liveValidation = $true
                predictions    = $true
            }
            if ($null -ne $defaultColors -and $defaultColors.Count -gt 0) {
                $cfgObj['colors'] = $defaultColors
            }
            [System.IO.File]::WriteAllText($cfgPath, (($cfgObj | ConvertTo-Json -Depth 2) + "`n"), [System.Text.Encoding]::UTF8)
        }
    }

    Write-TgtProgress -Percent 100 -Step 'Ready' -Detail ("Tairy Greene Text v{0} ({1} themes)" -f $srcVersion, $themesDoc.themes.Count)

    if (-not $Quiet) {
        [Console]::WriteLine('')
        foreach ($r in $results) {
            $profNote = if ($r.ProfileUpdated) { ' [profile updated]' } else { '' }
            [Console]::WriteLine(("  {0,-24} {1}{2}" -f $r.Name, (Format-TgGradient $r.Status), $profNote))
        }
        [Console]::WriteLine('')
        [Console]::WriteLine('Try now:')
        [Console]::WriteLine('  tgt -Browse                     # Interactive TUI theme picker')
        [Console]::WriteLine('  tgt -Prompt "hatsune miku"      # Switch prompt, PSReadLine, PSStyle & OSC colors')
        [Console]::WriteLine('  tgt -All -Category Project      # Preview all 164 imported project themes')
    }

    if ([string]::IsNullOrWhiteSpace($InstallRoot)) {
        $activeMod = if ($PSVersionTable.PSVersion.Major -ge 7) {
            ($targets | Where-Object { $_.Name -eq 'PowerShell 7' } | Select-Object -First 1).ModuleDir
        } else {
            ($targets | Where-Object { $_.Name -eq 'Windows PowerShell 5.1' } | Select-Object -First 1).ModuleDir
        }
        if ($null -ne $activeMod -and (Test-Path -LiteralPath (Join-Path $activeMod 'TairyGreeneText.psd1'))) {
            Import-Module (Join-Path $activeMod 'TairyGreeneText.psd1') -Force
            if ($wirePrompt) {
                Set-TairyGreeneTheme -Quiet
            }
        }
    }
} finally {
    if ($createdStage -and $null -ne $stageDir -and (Test-Path -LiteralPath $stageDir)) {
        Remove-Item -LiteralPath $stageDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
