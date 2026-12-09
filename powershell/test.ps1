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

# 1. Verify themes.json sync and counts
$rootBytes = [System.IO.File]::ReadAllBytes($rootThemesPath)
$modBytes = [System.IO.File]::ReadAllBytes($modThemesPath)
Assert-True ($rootBytes.Length -eq $modBytes.Length) 'themes.json byte length mismatch between root and module'
for ($i = 0; $i -lt $rootBytes.Length; $i++) {
    if ($rootBytes[$i] -ne $modBytes[$i]) {
        throw "themes.json content mismatch at byte $i"
    }
}

Import-Module $psd1Path -Force

# 2. Theme counts and Unicode slogans
$allThemes = @(Get-TairyGreeneTheme)
Assert-True ($allThemes.Count -eq 103) ("Expected 103 themes, got {0}" -f $allThemes.Count)
Assert-True ((@($allThemes | Where-Object { $_.Category -eq 'core' })).Count -eq 53) 'Expected 53 core themes'
Assert-True ((@($allThemes | Where-Object { $_.Category -eq 'state' })).Count -eq 50) 'Expected 50 state themes'
Assert-True ((@($allThemes | Where-Object { $_.Dark })).Count -eq 6) 'Expected 6 dark themes'

$hi = Get-TairyGreeneTheme -Name 'Hawaii'
Assert-True ($hi.Sentence -match 'Pono') 'Hawaii slogan missing'
$mn = Get-TairyGreeneTheme -Name 'Minnesota'
Assert-True ($mn.Sentence -match 'Nord') 'Minnesota slogan missing'

# 3. Case/separator-insensitive lookup
Assert-True ((Get-TairyGreeneTheme -Name 'Tairy Greene').Name -eq 'tairy greene') 'Title case lookup failed'
Assert-True ((Get-TairyGreeneTheme -Name 'tairy-greene').Name -eq 'tairy greene') 'Hyphen lookup failed'
Assert-True ((Get-TairyGreeneTheme -Name 'texas').Name -eq 'Texas') 'Lowercase state lookup failed'
Assert-True ((Get-TairyGreeneTheme -Name 'New_York').Name -eq 'New York') 'Underscore state lookup failed'

# 4. Modes, pipeline, indentation preservation
$charOut = Format-TairyGreeneText -InputObject '  hello world' -Theme fire -Mode Char
Assert-True ($charOut.StartsWith("$esc[38;5;196m ")) 'Char mode did not preserve/color leading space'
Assert-True ((Strip-Ansi $charOut) -eq '  hello world') 'Char mode roundtrip failed'

$wordOut = Format-TairyGreeneText -InputObject '  hello world' -Theme fire -Mode Word
Assert-True ($wordOut.StartsWith("  $esc[38;5;196mhello$esc[0m $esc[38;5;202mworld$esc[0m")) ("Word mode unexpected: $wordOut")

$lineOut = @('one', 'two') | tgt -Theme fire -Mode Line
Assert-True ($lineOut.Count -eq 2) 'Pipeline line count failed'
Assert-True ($lineOut[0] -eq "$esc[38;5;196mone$esc[0m") 'Line mode line 0 failed'
Assert-True ($lineOut[1] -eq "$esc[38;5;202mtwo$esc[0m") 'Line mode line 1 failed'

# 5. Version, Help, All, List, GuiColors, legacy THEME_COLORS_GUI
$ver = tgt -Version
Assert-True ($ver -match '3\.0\.0' -and $ver -match 'Maximum Yelling!') 'Version output mismatch'

$list = @(tgt -List)
Assert-True ($list.Count -eq 103) 'tgt -List count mismatch'

$allOut = @(tgt -All)
Assert-True ($allOut.Count -gt 103) 'tgt -All output too short'

$helpOut = tgt -Help
Assert-True ($helpOut -match 'GNU General Public License v3\.0') 'Help GPL notice missing'

$gui1 = @(tgt -GuiColors -Theme fire)
$gui2 = @(tgt fire THEME_COLORS_GUI)
Assert-True ($gui1.Count -eq 4 -and $gui2.Count -eq 4) 'GuiColors count mismatch'
Assert-True ($gui1[0] -eq $gui2[0] -and $gui1[3] -eq $gui2[3]) 'GuiColors legacy vs flag mismatch'

# 6. File input, TGTify (.ps1 & ScriptBlock), Infect/Disinfect
$tmpDir = Join-Path ([System.IO.Path]::GetTempPath()) ("tgt_ps_test_" + [System.Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null
try {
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
    if (Test-Path -LiteralPath $tmpDir) {
        Remove-Item -LiteralPath $tmpDir -Recurse -Force
    }
}

Write-Output 'ALL POWERSHELL TESTS PASSED.'
