Set-StrictMode -Version Latest

$script:Esc = [char]27
$script:Reset = "$script:Esc[0m"
$script:Rng = [System.Random]::new()

$script:OriginalPrompt = $null
$script:OriginalPSReadLineColors = $null
$script:OriginalPSStyle = $null
$script:OriginalPSStyleExtensions = $null
$script:AppliedTerminalColors = $false
$script:ActivePromptTheme = $null
$script:ActivePromptMode = 'Char'

$script:ProfileStartMarker = '# >>> TairyGreeneText theme >>>'
$script:ProfileEndMarker = '# <<< TairyGreeneText theme <<<'

function script:Enable-TgtVirtualTerminal {
    if ($env:OS -ne 'Windows_NT') {
        return
    }
    if (-not ('TairyGreeneText.NativeConsole' -as [type])) {
        $code = @"
using System;
using System.Runtime.InteropServices;
namespace TairyGreeneText {
    public static class NativeConsole {
        [DllImport("kernel32.dll", SetLastError = true)]
        public static extern IntPtr GetStdHandle(int nStdHandle);
        [DllImport("kernel32.dll", SetLastError = true)]
        public static extern bool GetConsoleMode(IntPtr hConsoleHandle, out uint lpMode);
        [DllImport("kernel32.dll", SetLastError = true)]
        public static extern bool SetConsoleMode(IntPtr hConsoleHandle, uint dwMode);
        public static void EnableVt() {
            const uint ENABLE_VIRTUAL_TERMINAL_PROCESSING = 0x0004;
            int[] handles = new int[] { -11, -12 };
            foreach (int id in handles) {
                IntPtr h = GetStdHandle(id);
                if (h != IntPtr.Zero && h != new IntPtr(-1)) {
                    uint mode;
                    if (GetConsoleMode(h, out mode)) {
                        SetConsoleMode(h, mode | ENABLE_VIRTUAL_TERMINAL_PROCESSING);
                    }
                }
            }
        }
    }
}
"@
        try {
            Add-Type -TypeDefinition $code -Language CSharp -ErrorAction Stop | Out-Null
        } catch {
            return
        }
    }
    try {
        [TairyGreeneText.NativeConsole]::EnableVt()
    } catch {
        # Ignore when stdout is redirected
    }
}

function script:ConvertTo-NormalizedThemeName {
    param([string]$Name)
    if ([string]::IsNullOrWhiteSpace($Name)) {
        return ''
    }
    $s = $Name.Trim().ToLowerInvariant()
    $s = [System.Text.RegularExpressions.Regex]::Replace($s, '[\s\-_]+', ' ')
    return $s
}

function script:Initialize-TgtThemes {
    $jsonPath = Join-Path $PSScriptRoot 'themes.json'
    if (-not (Test-Path -LiteralPath $jsonPath -PathType Leaf)) {
        throw "themes.json not found at '$jsonPath'."
    }
    $raw = [System.IO.File]::ReadAllText($jsonPath, [System.Text.Encoding]::UTF8)
    $doc = $raw | ConvertFrom-Json

    $script:Version = [string]$doc.version
    $script:Codename = [string]$doc.codename
    $script:Themes = [System.Collections.Generic.List[psobject]]::new()
    $script:ThemeMap = @{}

    foreach ($item in $doc.themes) {
        $colors = [int[]]$item.colors
        $src = 'tgt'
        if ($null -ne $item.PSObject.Properties['source'] -and -not [string]::IsNullOrWhiteSpace([string]$item.source)) {
            $src = [string]$item.source
        }
        $obj = [PSCustomObject]@{
            Name     = [string]$item.name
            Category = [string]$item.category
            Source   = $src
            Dark     = [bool]$item.dark
            Colors   = $colors
            Sentence = [string]$item.sentence
        }
        $script:Themes.Add($obj) | Out-Null
        $norm = ConvertTo-NormalizedThemeName $obj.Name
        $script:ThemeMap[$norm] = $obj
    }
}

script:Enable-TgtVirtualTerminal
script:Initialize-TgtThemes

function script:Resolve-TgtTheme {
    param([string]$Name)
    if ([string]::IsNullOrWhiteSpace($Name)) {
        $idx = $script:Rng.Next(0, $script:Themes.Count)
        return $script:Themes[$idx]
    }
    $norm = ConvertTo-NormalizedThemeName $Name
    if ($script:ThemeMap.ContainsKey($norm)) {
        return $script:ThemeMap[$norm]
    }
    $suggestions = @()
    foreach ($t in $script:Themes) {
        $tn = ConvertTo-NormalizedThemeName $t.Name
        if ($tn.Contains($norm) -or $norm.Contains($tn)) {
            $suggestions += $t.Name
        }
    }
    if ($suggestions.Count -gt 0) {
        $hint = ($suggestions | Select-Object -First 5) -join ', '
        throw "Theme '$Name' not found. Did you mean: $hint?"
    }
    throw "Theme '$Name' not found. Run Get-TairyGreeneTheme or tgt -List to see all themes."
}

function script:Get-TgtFilteredThemes {
    param([string]$Category = 'All')
    switch ($Category) {
        'Core'    { return @($script:Themes | Where-Object { $_.Category -eq 'core' }) }
        'Project' { return @($script:Themes | Where-Object { $_.Category -eq 'project' }) }
        'State'   { return @($script:Themes | Where-Object { $_.Category -eq 'state' }) }
        default   { return @($script:Themes) }
    }
}

function script:Format-TgtLine {
    param(
        [string]$Text,
        [psobject]$ThemeObj,
        [ValidateSet('Char', 'Word', 'Line')]
        [string]$Mode = 'Char',
        [int]$LineIndex = 0
    )
    if ($null -eq $Text -or $Text.Length -eq 0) {
        return ''
    }
    $colors = $ThemeObj.Colors
    $sb = [System.Text.StringBuilder]::new($Text.Length * 12)

    switch ($Mode) {
        'Char' {
            for ($i = 0; $i -lt $Text.Length; $i++) {
                $code = $colors[$i % $colors.Count]
                [void]$sb.Append("$script:Esc[38;5;$code`m")
                [void]$sb.Append($Text[$i])
            }
            [void]$sb.Append($script:Reset)
        }
        'Word' {
            $wordIdx = 0
            $inWord = $false
            for ($i = 0; $i -lt $Text.Length; $i++) {
                $ch = $Text[$i]
                if ([char]::IsWhiteSpace($ch)) {
                    if ($inWord) {
                        [void]$sb.Append($script:Reset)
                        $inWord = $false
                    }
                    [void]$sb.Append($ch)
                } else {
                    if (-not $inWord) {
                        $code = $colors[$wordIdx % $colors.Count]
                        [void]$sb.Append("$script:Esc[38;5;$code`m")
                        $wordIdx++
                        $inWord = $true
                    }
                    [void]$sb.Append($ch)
                }
            }
            if ($inWord) {
                [void]$sb.Append($script:Reset)
            }
        }
        'Line' {
            $code = $colors[$LineIndex % $colors.Count]
            [void]$sb.Append("$script:Esc[38;5;$code`m")
            [void]$sb.Append($Text)
            [void]$sb.Append($script:Reset)
        }
    }
    return $sb.ToString()
}

function script:Remove-TgtAnsi {
    param([string]$Text)
    if ([string]::IsNullOrEmpty($Text)) {
        return $Text
    }
    $pattern = '(?:\x1b\[[0-9;]*m|\\x1b\[[0-9;]*m|\\033\[[0-9;]*m|\\u001b\[[0-9;]*m)'
    return [System.Text.RegularExpressions.Regex]::Replace($Text, $pattern, '')
}

function script:ConvertTo-TitleCase {
    param([string]$Text)
    $words = $Text -split ' '
    $out = for ($i = 0; $i -lt $words.Count; $i++) {
        $w = $words[$i]
        if ($w.Length -gt 0) {
            $w.Substring(0, 1).ToUpperInvariant() + $w.Substring(1)
        } else {
            ''
        }
    }
    return ($out -join ' ')
}

function script:Get-TgtConfigPath {
    if (-not [string]::IsNullOrWhiteSpace($env:TGT_CONFIG_PATH)) {
        return $env:TGT_CONFIG_PATH
    }
    if (-not [string]::IsNullOrWhiteSpace($env:APPDATA)) {
        return (Join-Path (Join-Path $env:APPDATA 'TairyGreeneText') 'prompt.json')
    }
    return (Join-Path (Join-Path (Join-Path $HOME '.config') 'tgt') 'prompt.json')
}

function script:Read-TgtPromptConfig {
    $cfgPath = Get-TgtConfigPath
    $defaults = [PSCustomObject]@{
        theme          = 'tairy greene'
        mode           = 'Char'
        psReadLine     = $true
        psStyle        = $true
        terminalColors = $true
    }
    if (-not (Test-Path -LiteralPath $cfgPath -PathType Leaf)) {
        return $defaults
    }
    try {
        $raw = [System.IO.File]::ReadAllText($cfgPath, [System.Text.Encoding]::UTF8)
        $parsed = $raw | ConvertFrom-Json
        if ($null -ne $parsed.PSObject.Properties['theme'] -and -not [string]::IsNullOrWhiteSpace([string]$parsed.theme)) {
            $defaults.theme = [string]$parsed.theme
        }
        if ($null -ne $parsed.PSObject.Properties['mode'] -and ([string]$parsed.mode -in @('Char', 'Word', 'Line'))) {
            $defaults.mode = [string]$parsed.mode
        }
        if ($null -ne $parsed.PSObject.Properties['psReadLine']) {
            $defaults.psReadLine = [bool]$parsed.psReadLine
        }
        if ($null -ne $parsed.PSObject.Properties['psStyle']) {
            $defaults.psStyle = [bool]$parsed.psStyle
        }
        if ($null -ne $parsed.PSObject.Properties['terminalColors']) {
            $defaults.terminalColors = [bool]$parsed.terminalColors
        }
    } catch {
        # Fallback to defaults if config JSON is unreadable
    }
    return $defaults
}

function script:Write-TgtPromptConfig {
    param(
        [string]$ThemeName,
        [string]$Mode = 'Char',
        [bool]$UsePSReadLine = $true,
        [bool]$UsePSStyle = $true,
        [bool]$UseTerminalColors = $true
    )
    $cfgPath = Get-TgtConfigPath
    $dir = Split-Path -Parent $cfgPath
    if (-not [string]::IsNullOrWhiteSpace($dir) -and -not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
    $obj = [ordered]@{
        theme          = $ThemeName
        mode           = $Mode
        psReadLine     = $UsePSReadLine
        psStyle        = $UsePSStyle
        terminalColors = $UseTerminalColors
    }
    $json = ($obj | ConvertTo-Json -Depth 2) + "`n"
    [System.IO.File]::WriteAllText($cfgPath, $json, [System.Text.Encoding]::UTF8)
}

function script:ConvertFrom-Xterm256ToRgb {
    param([int]$Code)
    $basic = @(
        @(0, 0, 0), @(128, 0, 0), @(0, 128, 0), @(128, 128, 0),
        @(0, 0, 128), @(128, 0, 128), @(0, 128, 128), @(192, 192, 192),
        @(128, 128, 128), @(255, 0, 0), @(0, 255, 0), @(255, 255, 0),
        @(0, 0, 255), @(255, 0, 255), @(0, 255, 255), @(255, 255, 255)
    )
    if ($Code -lt 16) {
        return $basic[[Math]::Max(0, $Code)]
    }
    if ($Code -lt 232) {
        $n = $Code - 16
        $levels = @(0, 95, 135, 175, 215, 255)
        $r = $levels[[int][Math]::Floor($n / 36)]
        $g = $levels[[int][Math]::Floor($n / 6) % 6]
        $b = $levels[$n % 6]
        return @($r, $g, $b)
    }
    $v = 8 + ($Code - 232) * 10
    return @($v, $v, $v)
}

function script:Get-TgtTerminalPalette {
    param([psobject]$ThemeObj)
    $c = $ThemeObj.Colors
    $c0 = ConvertFrom-Xterm256ToRgb $c[0]
    $c1Idx = if ($c.Count -gt 1) { $c[1] } else { $c[0] }
    $c1 = ConvertFrom-Xterm256ToRgb $c1Idx

    $avgR = ($c0[0] + $c1[0]) / 2.0
    $avgG = ($c0[1] + $c1[1]) / 2.0
    $avgB = ($c0[2] + $c1[2]) / 2.0

    $fgR = [Math]::Min(255, [Math]::Max(0, [int][Math]::Round(0.38 * $avgR + 0.62 * 242)))
    $fgG = [Math]::Min(255, [Math]::Max(0, [int][Math]::Round(0.38 * $avgG + 0.62 * 244)))
    $fgB = [Math]::Min(255, [Math]::Max(0, [int][Math]::Round(0.38 * $avgB + 0.62 * 248)))
    $fgHex = ('#{0:x2}{1:x2}{2:x2}' -f $fgR, $fgG, $fgB)

    $bgR = [Math]::Min(255, [Math]::Max(0, [int][Math]::Round(8 + 0.09 * $c0[0])))
    $bgG = [Math]::Min(255, [Math]::Max(0, [int][Math]::Round(8 + 0.09 * $c0[1])))
    $bgB = [Math]::Min(255, [Math]::Max(0, [int][Math]::Round(10 + 0.09 * $c0[2])))
    $bgHex = ('#{0:x2}{1:x2}{2:x2}' -f $bgR, $bgG, $bgB)

    $curHex = ('#{0:x2}{1:x2}{2:x2}' -f $c0[0], $c0[1], $c0[2])
    $st = "$script:Esc\"
    $applySeq = "$script:Esc]10;$fgHex$st$script:Esc]11;$bgHex$st$script:Esc]12;$curHex$st"
    $resetSeq = "$script:Esc]110$st$script:Esc]111$st$script:Esc]112$st"

    return [PSCustomObject]@{
        Foreground    = $fgHex
        Background    = $bgHex
        Cursor        = $curHex
        ApplySequence = $applySeq
        ResetSequence = $resetSeq
    }
}

function script:Apply-TgtTerminalColors {
    param([psobject]$ThemeObj)
    if ([Console]::IsOutputRedirected) {
        return
    }
    $pal = Get-TgtTerminalPalette -ThemeObj $ThemeObj
    [Console]::Write($pal.ApplySequence)
    $script:AppliedTerminalColors = $true
}

function script:Reset-TgtTerminalColors {
    if ([Console]::IsOutputRedirected) {
        return
    }
    if ($script:AppliedTerminalColors) {
        $st = "$script:Esc\"
        [Console]::Write("$script:Esc]110$st$script:Esc]111$st$script:Esc]112$st")
        $script:AppliedTerminalColors = $false
    }
}

function script:Apply-TgtPSReadLineColors {
    param([psobject]$ThemeObj)

    if (-not (Get-Command Set-PSReadLineOption -ErrorAction SilentlyContinue)) {
        return
    }
    $opt = $null
    try {
        $opt = Get-PSReadLineOption -ErrorAction Stop
    } catch {
        return
    }

    $keyMap = [ordered]@{
        Command            = 'CommandColor'
        Parameter          = 'ParameterColor'
        String             = 'StringColor'
        Variable           = 'VariableColor'
        Number             = 'NumberColor'
        Operator           = 'OperatorColor'
        Member             = 'MemberColor'
        Type               = 'TypeColor'
        Keyword            = 'KeywordColor'
        Default            = 'DefaultTokenColor'
        Emphasis           = 'EmphasisColor'
        Comment            = 'CommentColor'
        ContinuationPrompt = 'ContinuationPromptColor'
    }
    if ($opt.PSObject.Properties.Match('InlinePredictionColor').Count -gt 0) {
        $keyMap['InlinePrediction'] = 'InlinePredictionColor'
    }
    if ($opt.PSObject.Properties.Match('ListPredictionColor').Count -gt 0) {
        $keyMap['ListPrediction'] = 'ListPredictionColor'
    }

    if ($null -eq $script:OriginalPSReadLineColors) {
        $orig = @{}
        foreach ($entry in $keyMap.GetEnumerator()) {
            $prop = $opt.PSObject.Properties[$entry.Value]
            if ($null -ne $prop -and $null -ne $prop.Value) {
                $orig[$entry.Key] = [string]$prop.Value
            }
        }
        $script:OriginalPSReadLineColors = $orig
    }

    $c = $ThemeObj.Colors
    $colors = @{}
    $idx = 0
    foreach ($key in $keyMap.Keys) {
        $code = $c[$idx % $c.Count]
        $colors[$key] = "$script:Esc[38;5;$code`m"
        $idx++
    }

    Set-PSReadLineOption -Colors $colors -ErrorAction Stop
}

function script:Apply-TgtPSStyle {
    param([psobject]$ThemeObj)

    if ($PSVersionTable.PSVersion.Major -lt 7) {
        return
    }
    $psStyleVar = Get-Variable -Name PSStyle -ErrorAction SilentlyContinue
    if ($null -eq $psStyleVar -or $null -eq $psStyleVar.Value) {
        return
    }
    $ps = $psStyleVar.Value

    if ($null -eq $script:OriginalPSStyle) {
        $script:OriginalPSStyle = @{
            TableHeader  = $ps.Formatting.TableHeader
            FormatAccent = $ps.Formatting.FormatAccent
            Verbose      = $ps.Formatting.Verbose
            Debug        = $ps.Formatting.Debug
            Progress     = $ps.Progress.Style
            Directory    = $ps.FileInfo.Directory
            SymbolicLink = $ps.FileInfo.SymbolicLink
            Executable   = $ps.FileInfo.Executable
        }
    }
    if ($null -eq $script:OriginalPSStyleExtensions) {
        $extOrig = @{}
        foreach ($k in @($ps.FileInfo.Extension.Keys)) {
            $extOrig[$k] = $ps.FileInfo.Extension[$k]
        }
        $script:OriginalPSStyleExtensions = $extOrig
    }

    $c = $ThemeObj.Colors
    $ps.Formatting.TableHeader  = "$script:Esc[38;5;$($c[0 % $c.Count])m"
    $ps.Formatting.FormatAccent = "$script:Esc[38;5;$($c[1 % $c.Count])m"
    $ps.Formatting.Verbose      = "$script:Esc[38;5;$($c[2 % $c.Count])m"
    $ps.Formatting.Debug        = "$script:Esc[38;5;$($c[3 % $c.Count])m"
    $ps.Progress.Style          = "$script:Esc[38;5;$($c[0 % $c.Count])m"
    $ps.FileInfo.Directory      = "$script:Esc[38;5;$($c[1 % $c.Count])m"
    $ps.FileInfo.SymbolicLink   = "$script:Esc[38;5;$($c[2 % $c.Count])m"
    $ps.FileInfo.Executable     = "$script:Esc[38;5;$($c[3 % $c.Count])m"

    $extGroups = @(
        @('.ps1', '.psm1', '.psd1', '.bat', '.cmd', '.sh', '.exe', '.msi', '.com', '.vbs'),
        @('.dll', '.sys', '.ocx', '.so', '.dylib', '.lib', '.a', '.o', '.pdb', '.bin', '.wasm'),
        @('.rs', '.go', '.py', '.js', '.ts', '.tsx', '.jsx', '.c', '.cpp', '.h', '.hpp', '.cs', '.java', '.rb', '.php', '.lua', '.sql', '.css', '.html'),
        @('.json', '.yaml', '.yml', '.toml', '.xml', '.ini', '.cfg', '.conf', '.env', '.csv', '.dtd', '.reg', '.inf'),
        @('.md', '.txt', '.log', '.rst', '.pdf', '.rtf'),
        @('.zip', '.7z', '.tar', '.gz', '.tgz', '.bz2', '.xz', '.rar', '.cab', '.iso', '.nupkg', '.whl'),
        @('.png', '.jpg', '.jpeg', '.gif', '.webp', '.svg', '.ico', '.mp3', '.wav', '.flac', '.mp4', '.mkv', '.webm')
    )
    for ($g = 0; $g -lt $extGroups.Count; $g++) {
        $seq = "$script:Esc[38;5;$($c[$g % $c.Count])m"
        foreach ($ext in $extGroups[$g]) {
            $ps.FileInfo.Extension[$ext] = $seq
        }
    }
}

function Set-TairyGreeneTheme {
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [string]$Theme,

        [Parameter()]
        [ValidateSet('Char', 'Word', 'Line')]
        [string]$Mode,

        [Parameter()]
        [switch]$NoPSReadLine,

        [Parameter()]
        [switch]$NoPSStyle,

        [Parameter()]
        [switch]$NoTerminalColors,

        [Parameter()]
        [switch]$NoPersist,

        [Parameter()]
        [switch]$Quiet
    )

    $saved = Read-TgtPromptConfig

    $requested = if (-not [string]::IsNullOrWhiteSpace($Theme)) { $Theme } else { $saved.theme }
    $resolvedMode = if ($PSBoundParameters.ContainsKey('Mode')) { $Mode } else { $saved.mode }
    $usePSRL = if ($NoPSReadLine) { $false } else { $saved.psReadLine }
    $usePSStyle = if ($NoPSStyle) { $false } else { $saved.psStyle }
    $useTermColors = if ($NoTerminalColors) { $false } else { $saved.terminalColors }

    $isRandom = ((ConvertTo-NormalizedThemeName $requested) -eq 'random')
    $themeObj = if ($isRandom) { Resolve-TgtTheme '' } else { Resolve-TgtTheme $requested }
    $persistName = if ($isRandom) { 'random' } else { $themeObj.Name }

    if ($null -eq $script:OriginalPrompt) {
        $existing = Get-Command -Name prompt -ErrorAction SilentlyContinue
        if ($null -ne $existing -and $null -ne $existing.ScriptBlock) {
            $script:OriginalPrompt = $existing.ScriptBlock
        }
    }

    $script:ActivePromptTheme = $themeObj
    $script:ActivePromptMode = $resolvedMode

    function global:prompt {
        $hasLastExit = $false
        $origLastExit = 0
        $lastExitVar = Get-Variable -Name LASTEXITCODE -Scope Global -ErrorAction SilentlyContinue
        if ($null -ne $lastExitVar) {
            $hasLastExit = $true
            $origLastExit = $lastExitVar.Value
        }
        $loc = $executionContext.SessionState.Path.CurrentLocation
        $arrows = '>' * ($nestedPromptLevel + 1)
        $rawPrompt = "PS $loc$arrows"
        $mod = Get-Module -Name TairyGreeneText
        $styled = if ($null -ne $mod) {
            & $mod {
                param($txt)
                if ($null -ne $script:ActivePromptTheme) {
                    Format-TgtLine -Text $txt -ThemeObj $script:ActivePromptTheme -Mode $script:ActivePromptMode
                } else {
                    $txt
                }
            } $rawPrompt
        } else {
            $rawPrompt
        }
        if ($hasLastExit) {
            $global:LASTEXITCODE = $origLastExit
        }
        return "$styled "
    }

    if ($usePSRL) {
        Apply-TgtPSReadLineColors -ThemeObj $themeObj
    }
    if ($usePSStyle) {
        Apply-TgtPSStyle -ThemeObj $themeObj
    }
    if ($useTermColors) {
        Apply-TgtTerminalColors -ThemeObj $themeObj
    }

    if (-not $NoPersist) {
        Write-TgtPromptConfig -ThemeName $persistName -Mode $resolvedMode -UsePSReadLine $usePSRL -UsePSStyle $usePSStyle -UseTerminalColors $useTermColors
    }

    if (-not $Quiet) {
        $label = if ($isRandom) { "random -> '$($themeObj.Name)'" } else { "'$($themeObj.Name)'" }
        Write-Output (Format-TgtLine -Text ("PowerShell TUI theme set to {0} ({1} mode)." -f $label, $resolvedMode) -ThemeObj $themeObj -Mode 'Char')
    }
}

function Reset-TairyGreeneTheme {
    [CmdletBinding()]
    param(
        [Parameter()]
        [switch]$NoPersist,

        [Parameter()]
        [switch]$Quiet
    )

    if ($null -ne $script:OriginalPrompt) {
        Set-Item -Path Function:\global:prompt -Value $script:OriginalPrompt
    } else {
        function global:prompt {
            "PS $($executionContext.SessionState.Path.CurrentLocation)$('>' * ($nestedPromptLevel + 1)) "
        }
    }

    if ($null -ne $script:OriginalPSReadLineColors -and (Get-Command Set-PSReadLineOption -ErrorAction SilentlyContinue)) {
        try {
            Set-PSReadLineOption -Colors $script:OriginalPSReadLineColors -ErrorAction Stop
        } catch {
            # Ignore if host cannot apply PSReadLine colors
        }
    }

    if ($PSVersionTable.PSVersion.Major -ge 7 -and $null -ne $script:OriginalPSStyle) {
        $psStyleVar = Get-Variable -Name PSStyle -ErrorAction SilentlyContinue
        if ($null -ne $psStyleVar -and $null -ne $psStyleVar.Value) {
            $ps = $psStyleVar.Value
            $ps.Formatting.TableHeader  = $script:OriginalPSStyle.TableHeader
            $ps.Formatting.FormatAccent = $script:OriginalPSStyle.FormatAccent
            $ps.Formatting.Verbose      = $script:OriginalPSStyle.Verbose
            $ps.Formatting.Debug        = $script:OriginalPSStyle.Debug
            $ps.Progress.Style          = $script:OriginalPSStyle.Progress
            $ps.FileInfo.Directory      = $script:OriginalPSStyle.Directory
            $ps.FileInfo.SymbolicLink   = $script:OriginalPSStyle.SymbolicLink
            $ps.FileInfo.Executable     = $script:OriginalPSStyle.Executable
            if ($null -ne $script:OriginalPSStyleExtensions) {
                $ps.FileInfo.Extension.Clear()
                foreach ($entry in $script:OriginalPSStyleExtensions.GetEnumerator()) {
                    $ps.FileInfo.Extension[$entry.Key] = $entry.Value
                }
            }
        }
    }

    Reset-TgtTerminalColors
    $script:ActivePromptTheme = $null

    if (-not $NoPersist) {
        $cfgPath = Get-TgtConfigPath
        if (Test-Path -LiteralPath $cfgPath -PathType Leaf) {
            Remove-Item -LiteralPath $cfgPath -Force
        }
    }

    if (-not $Quiet) {
        Write-Output 'PowerShell TUI theme reset to default.'
    }
}

function Select-TairyGreeneTheme {
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateSet('All', 'Core', 'Project', 'State')]
        [string]$Category = 'All'
    )

    if ([Console]::IsInputRedirected -or [Console]::IsOutputRedirected) {
        throw 'Select-TairyGreeneTheme requires an interactive console.'
    }

    $categories = @('All', 'Core', 'Project', 'State')
    $catIdx = [Array]::IndexOf($categories, $Category)
    if ($catIdx -lt 0) { $catIdx = 0 }
    $query = ''
    $selected = 0
    $scroll = 0
    $pageSize = 14

    try {
        [Console]::CursorVisible = $false
        while ($true) {
            $curCat = $categories[$catIdx]
            $pool = Get-TgtFilteredThemes -Category $curCat
            $qNorm = ConvertTo-NormalizedThemeName $query
            $filtered = if ([string]::IsNullOrEmpty($qNorm)) {
                $pool
            } else {
                @($pool | Where-Object {
                    (ConvertTo-NormalizedThemeName $_.Name).Contains($qNorm) -or
                    (ConvertTo-NormalizedThemeName $_.Source).Contains($qNorm)
                })
            }

            if ($filtered.Count -eq 0) {
                $selected = 0
                $scroll = 0
            } else {
                if ($selected -ge $filtered.Count) { $selected = $filtered.Count - 1 }
                if ($selected -lt 0) { $selected = 0 }
                if ($selected -lt $scroll) { $scroll = $selected }
                if ($selected -ge ($scroll + $pageSize)) { $scroll = $selected - $pageSize + 1 }
            }

            [Console]::Clear()
            $header = "Tairy Greene Text v$script:Version - TUI Theme Picker"
            $curTheme = if ($filtered.Count -gt 0) { $filtered[$selected] } else { $script:Themes[0] }
            [Console]::WriteLine((Format-TgtLine -Text $header -ThemeObj $curTheme -Mode 'Char'))
            [Console]::WriteLine(("Category [Tab]: {0} | Search: {1}_ | Matches: {2}" -f $curCat, $query, $filtered.Count))
            [Console]::WriteLine("Keys: Up/Down Move | Tab Category | Type Filter | Enter Apply | Esc Cancel")
            [Console]::WriteLine(('-' * 76))

            $end = [Math]::Min($filtered.Count, $scroll + $pageSize)
            for ($i = $scroll; $i -lt $end; $i++) {
                $item = $filtered[$i]
                $prefix = if ($i -eq $selected) { '> ' } else { '  ' }
                $label = ("{0,-24} [{1}]" -f $item.Name, $item.Source)
                $coloredLabel = Format-TgtLine -Text $label -ThemeObj $item -Mode 'Char'
                [Console]::WriteLine(("{0}{1}" -f $prefix, $coloredLabel))
            }
            for ($pad = ($end - $scroll); $pad -lt $pageSize; $pad++) {
                [Console]::WriteLine('')
            }

            [Console]::WriteLine(('-' * 76))
            if ($filtered.Count -gt 0) {
                $p = $filtered[$selected]
                $swatchSb = [System.Text.StringBuilder]::new()
                foreach ($code in $p.Colors) {
                    [void]$swatchSb.Append("$script:Esc[48;5;$code`m   $script:Reset ")
                }
                [Console]::WriteLine(("Palette : {0}" -f $swatchSb.ToString()))
                [Console]::WriteLine(("Prompt  : {0} Get-ChildItem | tgt -Theme `"{1}`"" -f (Format-TgtLine -Text 'PS C:\Projects\TGT>' -ThemeObj $p -Mode 'Char'), $p.Name))
                [Console]::WriteLine(("Preview : {0}" -f (Format-TgtLine -Text $p.Sentence -ThemeObj $p -Mode 'Char')))
            } else {
                [Console]::WriteLine('No matching themes.')
            }

            $key = [Console]::ReadKey($true)
            switch ($key.Key) {
                'Escape' {
                    [Console]::Clear()
                    return
                }
                'Enter' {
                    if ($filtered.Count -gt 0) {
                        [Console]::Clear()
                        Set-TairyGreeneTheme -Theme $filtered[$selected].Name
                    }
                    return
                }
                'UpArrow' {
                    if ($selected -gt 0) { $selected-- }
                }
                'DownArrow' {
                    if ($selected -lt ($filtered.Count - 1)) { $selected++ }
                }
                'PageUp' {
                    $selected = [Math]::Max(0, $selected - $pageSize)
                }
                'PageDown' {
                    $selected = [Math]::Min([Math]::Max(0, $filtered.Count - 1), $selected + $pageSize)
                }
                'Tab' {
                    $catIdx = ($catIdx + 1) % $categories.Count
                    $selected = 0
                    $scroll = 0
                }
                'Backspace' {
                    if ($query.Length -gt 0) {
                        $query = $query.Substring(0, $query.Length - 1)
                        $selected = 0
                        $scroll = 0
                    }
                }
                default {
                    $ch = $key.KeyChar
                    if (-not [char]::IsControl($ch)) {
                        $query += $ch
                        $selected = 0
                        $scroll = 0
                    }
                }
            }
        }
    } finally {
        [Console]::CursorVisible = $true
    }
}

function script:Get-TgtHelpText {
    $flag = @(
        ' * * * * * * }OOOOOOOO0OOOOOOOOOOOOOOOOOOOOOOOO}',
        '  * * * * *  }=================================}',
        ' * * * * * * }OOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOO}',
        '  * * * * *  }=================================}',
        ' * * * * * * }OOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOO}',
        '  * * * * *  }=================================}',
        ' * * * * * * }OOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOO}',
        '===============================================}',
        'OOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOO0OOOOOOOO}',
        '===============================================}',
        'OOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOO0OOOOOOO}',
        '===============================================}',
        'OOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOO0OOOOOO}'
    )

    $sb = [System.Text.StringBuilder]::new()
    $flagTheme = Resolve-TgtTheme ''
    foreach ($line in $flag) {
        [void]$sb.AppendLine((Format-TgtLine -Text $line -ThemeObj $flagTheme -Mode 'Char'))
    }

    $tVer = Resolve-TgtTheme ''
    $tJustin = Resolve-TgtTheme ''
    $border = '------------------------------------------------------------'
    $verStr = ("Tairy Greene Text version {0} ({1})" -f $script:Version, $script:Codename).PadRight(56)
    $credStr = 'BROUGHT TO YOU BY: JUSTIN / FALCON TECHNIX'.PadRight(56)

    [void]$sb.AppendLine($border)
    [void]$sb.AppendLine(("| {0} |" -f (Format-TgtLine -Text $verStr -ThemeObj $tVer -Mode 'Char')))
    [void]$sb.AppendLine(("| {0} |" -f (Format-TgtLine -Text $credStr -ThemeObj $tJustin -Mode 'Char')))
    [void]$sb.AppendLine($border)
    [void]$sb.AppendLine('| Licensed under the GNU General Public License v3.0       |')
    [void]$sb.AppendLine('| (https://www.gnu.org/licenses/gpl-3.0.html)              |')
    [void]$sb.AppendLine($border)
    [void]$sb.AppendLine('')

    $exTheme = Resolve-TgtTheme ''
    $exLabel = Format-TgtLine -Text (ConvertTo-TitleCase $exTheme.Name) -ThemeObj $exTheme -Mode 'Char'
    $exBody = Format-TgtLine -Text ("This text is using the '{0}' theme." -f $exTheme.Name) -ThemeObj $exTheme -Mode 'Char'
    [void]$sb.AppendLine('Random Theme Example:')
    [void]$sb.AppendLine(("{0}: {1}" -f $exLabel, $exBody))
    [void]$sb.AppendLine('')

    [void]$sb.AppendLine('Usage: tgt [-Theme <THEME>] [-Mode Char|Word|Line] [-All] [-List]')
    [void]$sb.AppendLine('           [-Category All|Core|Project|State]')
    [void]$sb.AppendLine('           [-Prompt <THEME|random>] [-Browse] [-ResetPrompt]')
    [void]$sb.AppendLine('           [-TGTify <ScriptOrCmd>] [-ScriptBlock <ScriptBlock>]')
    [void]$sb.AppendLine('           [-Infect <File> -Theme <THEME>] [-Disinfect <File>]')
    [void]$sb.AppendLine('           [-Install] [-EnablePrompt] [-Uninstall] [TEXT or FILE]')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('Examples:')
    [void]$sb.AppendLine('    tgt -Prompt "hatsune miku"          # Theme PS prompt, PSReadLine & PS7 $PSStyle')
    [void]$sb.AppendLine('    tgt -Prompt random                  # Random TUI theme on startup/demand')
    [void]$sb.AppendLine('    tgt -Browse                         # Interactive TUI theme picker')
    [void]$sb.AppendLine('    tgt -ResetPrompt                    # Restore stock PowerShell prompt/colors')
    [void]$sb.AppendLine('    tgt -Theme "Tairy Greene" "Hello World"')
    [void]$sb.AppendLine('    "This is piped" | tgt -Theme ocean -Mode Word')
    [void]$sb.AppendLine('    tgt -List -Category Project         # List themes imported from local projects')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('Core themes:')

    $core = @($script:Themes | Where-Object { $_.Category -eq 'core' })
    for ($i = 0; $i -lt $core.Count; $i++) {
        $t = $core[$i]
        $padded = $t.Name.PadRight(16)
        [void]$sb.Append((Format-TgtLine -Text $padded -ThemeObj $t -Mode 'Char'))
        if ((($i + 1) % 5) -eq 0) {
            [void]$sb.AppendLine('')
        }
    }
    if (($core.Count % 5) -ne 0) {
        [void]$sb.AppendLine('')
    }
    $usa = Resolve-TgtTheme 'usa'
    $proj = @($script:Themes | Where-Object { $_.Category -eq 'project' })
    $miku = Resolve-TgtTheme 'hatsune miku'
    [void]$sb.Append((Format-TgtLine -Text '***ALL US STATES***' -ThemeObj $usa -Mode 'Char'))
    [void]$sb.Append(' ')
    [void]$sb.AppendLine((Format-TgtLine -Text ("+ {0} LOCAL PROJECT THEMES (tgt -List -Category Project)" -f $proj.Count) -ThemeObj $miku -Mode 'Char'))
    return $sb.ToString()
}

function Format-TairyGreeneText {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Position = 0, ValueFromPipeline = $true)]
        [AllowEmptyString()]
        [object]$InputObject,

        [Parameter(Position = 1)]
        [Alias('t')]
        [string]$Theme,

        [Parameter()]
        [Alias('m')]
        [ValidateSet('Char', 'Word', 'Line')]
        [string]$Mode = 'Char',

        [Parameter()]
        [int]$LineIndex = 0
    )

    begin {
        $script:ResolvedTheme = Resolve-TgtTheme $Theme
        $lineIdx = $LineIndex
    }

    process {
        if ($null -eq $InputObject) {
            return
        }
        $str = [string]$InputObject
        $normalized = $str.Replace("`r`n", "`n")
        $lines = $normalized -split "`n", -1
        for ($i = 0; $i -lt $lines.Count; $i++) {
            Format-TgtLine -Text $lines[$i] -ThemeObj $script:ResolvedTheme -Mode $Mode -LineIndex $lineIdx
            $lineIdx++
        }
    }
}

function Get-TairyGreeneTheme {
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [string]$Name,

        [Parameter()]
        [ValidateSet('All', 'Core', 'Project', 'State')]
        [string]$Category = 'All',

        [Parameter()]
        [switch]$Random
    )

    if ($Random) {
        $pool = Get-TgtFilteredThemes -Category $Category
        $pick = $pool[$script:Rng.Next(0, $pool.Count)]
        return [PSCustomObject]@{
            Name     = $pick.Name
            Category = $pick.Category
            Source   = $pick.Source
            Dark     = $pick.Dark
            Colors   = $pick.Colors
            Sentence = $pick.Sentence
            Preview  = Format-TgtLine -Text $pick.Sentence -ThemeObj $pick -Mode 'Char'
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($Name)) {
        $t = Resolve-TgtTheme $Name
        return [PSCustomObject]@{
            Name     = $t.Name
            Category = $t.Category
            Source   = $t.Source
            Dark     = $t.Dark
            Colors   = $t.Colors
            Sentence = $t.Sentence
            Preview  = Format-TgtLine -Text $t.Sentence -ThemeObj $t -Mode 'Char'
        }
    }

    $items = Get-TgtFilteredThemes -Category $Category
    foreach ($t in $items) {
        [PSCustomObject]@{
            Name     = $t.Name
            Category = $t.Category
            Source   = $t.Source
            Dark     = $t.Dark
            Colors   = $t.Colors
            Sentence = $t.Sentence
            Preview  = Format-TgtLine -Text $t.Sentence -ThemeObj $t -Mode 'Char'
        }
    }
}

function Show-TairyGreeneThemes {
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateSet('All', 'Core', 'Project', 'State')]
        [string]$Category = 'All'
    )

    Write-Output 'Examples of all themes:'
    Write-Output ''
    $items = Get-TgtFilteredThemes -Category $Category
    foreach ($t in $items) {
        $label = if ($t.Category -eq 'state') { $t.Name } else { ConvertTo-TitleCase $t.Name }
        $coloredName = Format-TgtLine -Text $label.PadRight(22) -ThemeObj $t -Mode 'Char'
        $coloredSentence = Format-TgtLine -Text $t.Sentence -ThemeObj $t -Mode 'Char'
        Write-Output ("{0}: {1}" -f $coloredName, $coloredSentence)
    }
}

function Invoke-TairyGreeneScript {
    [CmdletBinding(DefaultParameterSetName = 'Path')]
    param(
        [Parameter(ParameterSetName = 'Path', Mandatory = $true, Position = 0)]
        [string]$Path,

        [Parameter(ParameterSetName = 'ScriptBlock', Mandatory = $true)]
        [scriptblock]$ScriptBlock,

        [Parameter()]
        [Alias('t')]
        [string]$Theme,

        [Parameter()]
        [Alias('m')]
        [ValidateSet('Char', 'Word', 'Line')]
        [string]$Mode = 'Char',

        [Parameter()]
        [string[]]$ArgumentList
    )

    $resolved = Resolve-TgtTheme $Theme
    $lineIdx = 0

    if ($PSCmdlet.ParameterSetName -eq 'ScriptBlock') {
        $lines = & $ScriptBlock 2>&1 | Out-String -Stream
        foreach ($line in $lines) {
            Write-Output (Format-TgtLine -Text ([string]$line) -ThemeObj $resolved -Mode $Mode -LineIndex $lineIdx)
            $lineIdx++
        }
        return
    }

    $ext = [System.IO.Path]::GetExtension($Path).ToLowerInvariant()
    if ($ext -eq '.ps1') {
        if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
            throw "Script not found: $Path"
        }
        $output = if ($ArgumentList) { & $Path @ArgumentList 2>&1 } else { & $Path 2>&1 }
        foreach ($line in ($output | Out-String -Stream)) {
            Write-Output (Format-TgtLine -Text ([string]$line) -ThemeObj $resolved -Mode $Mode -LineIndex $lineIdx)
            $lineIdx++
        }
        return
    }

    if ($ext -eq '.bat' -or $ext -eq '.cmd') {
        $cmdArgs = @('/c', $Path)
        if ($ArgumentList) { $cmdArgs += $ArgumentList }
        & cmd.exe @cmdArgs 2>&1 | ForEach-Object {
            Write-Output (Format-TgtLine -Text ([string]$_) -ThemeObj $resolved -Mode $Mode -LineIndex $lineIdx)
            $lineIdx++
        }
        return
    }

    if ($ext -eq '.py') {
        $pyArgs = @($Path)
        if ($ArgumentList) { $pyArgs += $ArgumentList }
        & python @pyArgs 2>&1 | ForEach-Object {
            Write-Output (Format-TgtLine -Text ([string]$_) -ThemeObj $resolved -Mode $Mode -LineIndex $lineIdx)
            $lineIdx++
        }
        return
    }

    $execArgs = @()
    if ($ArgumentList) { $execArgs += $ArgumentList }
    & $Path @execArgs 2>&1 | ForEach-Object {
        Write-Output (Format-TgtLine -Text ([string]$_) -ThemeObj $resolved -Mode $Mode -LineIndex $lineIdx)
        $lineIdx++
    }
}

function script:Get-TgtInstallTargets {
    param(
        [ValidateSet('Both', 'PS7', 'PS5')]
        [string]$Target = 'Both'
    )
    $docs = [Environment]::GetFolderPath('MyDocuments')
    $list = @()
    if ($Target -eq 'Both' -or $Target -eq 'PS7') {
        $ps7Base = Join-Path $docs 'PowerShell'
        $list += [PSCustomObject]@{
            Name       = 'PowerShell 7'
            ModuleDir  = Join-Path (Join-Path $ps7Base 'Modules') 'TairyGreeneText'
            ProfileDir = $ps7Base
            Profile    = Join-Path $ps7Base 'Microsoft.PowerShell_profile.ps1'
        }
    }
    if ($Target -eq 'Both' -or $Target -eq 'PS5') {
        $ps5Base = Join-Path $docs 'WindowsPowerShell'
        $list += [PSCustomObject]@{
            Name       = 'Windows PowerShell 5.1'
            ModuleDir  = Join-Path (Join-Path $ps5Base 'Modules') 'TairyGreeneText'
            ProfileDir = $ps5Base
            Profile    = Join-Path $ps5Base 'Microsoft.PowerShell_profile.ps1'
        }
    }
    return $list
}

function script:Set-TgtProfileHook {
    param(
        [string]$ProfilePath,
        [bool]$Enable
    )
    $block = @(
        $script:ProfileStartMarker,
        'if (Get-Module -ListAvailable -Name TairyGreeneText) {',
        '    Import-Module TairyGreeneText -ErrorAction SilentlyContinue',
        '    Set-TairyGreeneTheme -Quiet',
        '}',
        $script:ProfileEndMarker
    ) -join "`r`n"

    $existing = ''
    if (Test-Path -LiteralPath $ProfilePath -PathType Leaf) {
        $existing = [System.IO.File]::ReadAllText($ProfilePath, [System.Text.Encoding]::UTF8)
    }

    $escapedStart = [System.Text.RegularExpressions.Regex]::Escape($script:ProfileStartMarker)
    $escapedEnd = [System.Text.RegularExpressions.Regex]::Escape($script:ProfileEndMarker)
    $pattern = "(?s)(?:\r?\n)*$escapedStart.*?$escapedEnd(?:\r?\n)*"
    $cleaned = [System.Text.RegularExpressions.Regex]::Replace($existing, $pattern, "`r`n").TrimEnd("`r", "`n")

    if ($Enable) {
        $dir = Split-Path -Parent $ProfilePath
        if (-not (Test-Path -LiteralPath $dir)) {
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
        }
        $next = if ([string]::IsNullOrWhiteSpace($cleaned)) {
            $block + "`r`n"
        } else {
            $cleaned + "`r`n`r`n" + $block + "`r`n"
        }
        [System.IO.File]::WriteAllText($ProfilePath, $next, [System.Text.Encoding]::UTF8)
    } else {
        if (Test-Path -LiteralPath $ProfilePath -PathType Leaf) {
            $next = if ([string]::IsNullOrWhiteSpace($cleaned)) { '' } else { $cleaned + "`r`n" }
            [System.IO.File]::WriteAllText($ProfilePath, $next, [System.Text.Encoding]::UTF8)
        }
    }
}

function Install-TairyGreeneText {
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateSet('Both', 'PS7', 'PS5')]
        [string]$Target = 'Both',

        [Parameter()]
        [switch]$EnablePrompt,

        [Parameter()]
        [switch]$DisablePrompt,

        [Parameter()]
        [string]$DefaultTheme = 'tairy greene'
    )

    $files = @('TairyGreeneText.psd1', 'TairyGreeneText.psm1', 'themes.json')
    $targets = Get-TgtInstallTargets -Target $Target
    foreach ($t in $targets) {
        if (-not (Test-Path -LiteralPath $t.ModuleDir)) {
            New-Item -ItemType Directory -Path $t.ModuleDir -Force | Out-Null
        }
        $srcNorm = [System.IO.Path]::GetFullPath($PSScriptRoot).TrimEnd('\', '/')
        $dstNorm = [System.IO.Path]::GetFullPath($t.ModuleDir).TrimEnd('\', '/')
        if ($srcNorm -ine $dstNorm) {
            foreach ($f in $files) {
                $src = Join-Path $PSScriptRoot $f
                $dst = Join-Path $t.ModuleDir $f
                Copy-Item -LiteralPath $src -Destination $dst -Force
            }
        }
        Write-Output ("Installed {0} module to {1}" -f $t.Name, $t.ModuleDir)

        if ($EnablePrompt) {
            Set-TgtProfileHook -ProfilePath $t.Profile -Enable $true
            Write-Output ("Enabled prompt hook in {0}" -f $t.Profile)
        } elseif ($DisablePrompt) {
            Set-TgtProfileHook -ProfilePath $t.Profile -Enable $false
            Write-Output ("Disabled prompt hook in {0}" -f $t.Profile)
        }
    }

    if ($EnablePrompt) {
        $cfgPath = Get-TgtConfigPath
        if ($PSBoundParameters.ContainsKey('DefaultTheme') -or -not (Test-Path -LiteralPath $cfgPath -PathType Leaf)) {
            $isRandom = ((ConvertTo-NormalizedThemeName $DefaultTheme) -eq 'random')
            $persistName = if ($isRandom) { 'random' } else { (Resolve-TgtTheme $DefaultTheme).Name }
            Write-TgtPromptConfig -ThemeName $persistName -Mode 'Char' -UsePSReadLine $true -UsePSStyle $true -UseTerminalColors $true
        }
    }
}

function Uninstall-TairyGreeneText {
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateSet('Both', 'PS7', 'PS5')]
        [string]$Target = 'Both'
    )

    $targets = Get-TgtInstallTargets -Target $Target
    foreach ($t in $targets) {
        Set-TgtProfileHook -ProfilePath $t.Profile -Enable $false
        if (Test-Path -LiteralPath $t.ModuleDir) {
            Remove-Item -LiteralPath $t.ModuleDir -Recurse -Force
            Write-Output ("Removed {0}" -f $t.ModuleDir)
        }
    }
}

function script:Invoke-TgtInfectFile {
    param(
        [string]$FilePath,
        [string]$ThemeName,
        [string]$Mode,
        [switch]$Backup
    )
    if (-not (Test-Path -LiteralPath $FilePath -PathType Leaf)) {
        throw "Script not found: $FilePath"
    }
    $resolved = Resolve-TgtTheme $ThemeName
    $targetNorm = ConvertTo-NormalizedThemeName $resolved.Name
    $content = [System.IO.File]::ReadAllText($FilePath, [System.Text.Encoding]::UTF8)

    $pattern = 'tgt_placeholder\(\s*(["''])((?:\\.|(?!\1).)*)\1(?:\s*,\s*(["''])((?:\\.|(?!\3).)*)\3)?\s*\)'
    $evaluator = {
        param($m)
        $textVal = $m.Groups[2].Value
        $themeGroup = $m.Groups[4]
        if ($themeGroup.Success) {
            $argNorm = ConvertTo-NormalizedThemeName $themeGroup.Value
            if ($argNorm -ne $targetNorm) {
                return $m.Value
            }
        }
        $colored = Format-TgtLine -Text $textVal -ThemeObj $resolved -Mode $Mode -LineIndex $script:InfectCount
        $escaped = $colored.Replace('\', '\\').Replace('"', '\"').Replace("$script:Esc", '\x1b')
        $script:InfectCount++
        return ('"' + $escaped + '"')
    }

    $script:InfectCount = 0
    $modified = [System.Text.RegularExpressions.Regex]::Replace($content, $pattern, $evaluator)
    if ($Backup -and $script:InfectCount -gt 0) {
        [System.IO.File]::WriteAllText("$FilePath.bak", $content, [System.Text.Encoding]::UTF8)
    }
    if ($script:InfectCount -gt 0) {
        [System.IO.File]::WriteAllText($FilePath, $modified, [System.Text.Encoding]::UTF8)
    }
    Write-Output ("Infected '{0}' ({1} replacement(s)) using '{2}'." -f $FilePath, $script:InfectCount, $resolved.Name)
}

function script:Invoke-TgtDisinfectFile {
    param(
        [string]$FilePath,
        [switch]$Backup
    )
    if (-not (Test-Path -LiteralPath $FilePath -PathType Leaf)) {
        throw "Script not found: $FilePath"
    }
    $content = [System.IO.File]::ReadAllText($FilePath, [System.Text.Encoding]::UTF8)
    $cleaned = Remove-TgtAnsi $content
    if ($cleaned -ne $content) {
        if ($Backup) {
            [System.IO.File]::WriteAllText("$FilePath.bak", $content, [System.Text.Encoding]::UTF8)
        }
        [System.IO.File]::WriteAllText($FilePath, $cleaned, [System.Text.Encoding]::UTF8)
        Write-Output ("Disinfected '{0}'." -f $FilePath)
    } else {
        Write-Output ("No TGT color codes found in '{0}'." -f $FilePath)
    }
}

function Write-TairyGreeneText {
    [CmdletBinding()]
    param(
        [Parameter(Position = 0, ValueFromPipeline = $true, ValueFromRemainingArguments = $true)]
        [AllowEmptyString()]
        [object[]]$InputObject,

        [Parameter()]
        [Alias('t')]
        [string]$Theme,

        [Parameter()]
        [Alias('m')]
        [ValidateSet('Char', 'Word', 'Line')]
        [string]$Mode = 'Char',

        [Parameter()]
        [Alias('Use')]
        [string]$Prompt,

        [Parameter()]
        [Alias('Reset')]
        [switch]$ResetPrompt,

        [Parameter()]
        [switch]$Browse,

        [Parameter()]
        [Alias('a')]
        [switch]$All,

        [Parameter()]
        [ValidateSet('All', 'Core', 'Project', 'State')]
        [string]$Category = 'All',

        [Parameter()]
        [Alias('l')]
        [switch]$List,

        [Parameter()]
        [switch]$GuiColors,

        [Parameter()]
        [string]$TGTify,

        [Parameter()]
        [scriptblock]$ScriptBlock,

        [Parameter()]
        [string]$Infect,

        [Parameter()]
        [string]$Disinfect,

        [Parameter()]
        [switch]$Backup,

        [Parameter()]
        [switch]$Install,

        [Parameter()]
        [switch]$EnablePrompt,

        [Parameter()]
        [switch]$Quiet,

        [Parameter()]
        [switch]$NoTerminalColors,

        [Parameter()]
        [switch]$Uninstall,

        [Parameter()]
        [Alias('v')]
        [switch]$Version,

        [Parameter()]
        [Alias('h')]
        [switch]$Help
    )

    begin {
        $script:TgtPipeLine = 0
        $script:TgtStreamTheme = $null
        $script:TgtHandledAction = $false

        if ($Version) {
            Write-Output ("Tairy Greene Text version {0} ({1})" -f $script:Version, $script:Codename)
            $script:TgtHandledAction = $true
            return
        }
        if ($Help) {
            Write-Output (Get-TgtHelpText)
            $script:TgtHandledAction = $true
            return
        }
        if ($Browse) {
            Select-TairyGreeneTheme -Category $Category
            $script:TgtHandledAction = $true
            return
        }
        if ($ResetPrompt) {
            Reset-TairyGreeneTheme -Quiet:$Quiet
            $script:TgtHandledAction = $true
            return
        }
        if ($PSBoundParameters.ContainsKey('Prompt')) {
            if ($PSBoundParameters.ContainsKey('Mode')) {
                Set-TairyGreeneTheme -Theme $Prompt -Mode $Mode -Quiet:$Quiet -NoTerminalColors:$NoTerminalColors
            } else {
                Set-TairyGreeneTheme -Theme $Prompt -Quiet:$Quiet -NoTerminalColors:$NoTerminalColors
            }
            $script:TgtHandledAction = $true
            return
        }
        if ($All) {
            Show-TairyGreeneThemes -Category $Category
            $script:TgtHandledAction = $true
            return
        }
        if ($List) {
            $items = Get-TgtFilteredThemes -Category $Category
            foreach ($t in $items) {
                Write-Output $t.Name
            }
            $script:TgtHandledAction = $true
            return
        }
        if ($GuiColors) {
            $t = Resolve-TgtTheme $Theme
            $c = $t.Colors
            $bg = $c[0]
            $fg = $c[$c.Count - 1]
            $mbg = if ($c.Count -gt 1) { $c[1] } else { $bg }
            $mfg = if ($c.Count -ge 2) { $c[$c.Count - 2] } else { $fg }
            Write-Output ("background={0}[38;5;{1}m" -f $script:Esc, $bg)
            Write-Output ("foreground={0}[38;5;{1}m" -f $script:Esc, $fg)
            Write-Output ("menu_bg={0}[38;5;{1}m" -f $script:Esc, $mbg)
            Write-Output ("menu_fg={0}[38;5;{1}m" -f $script:Esc, $mfg)
            $script:TgtHandledAction = $true
            return
        }
        if ($Install) {
            Install-TairyGreeneText -EnablePrompt:$EnablePrompt
            $script:TgtHandledAction = $true
            return
        }
        if ($Uninstall) {
            Uninstall-TairyGreeneText
            $script:TgtHandledAction = $true
            return
        }
        if (-not [string]::IsNullOrWhiteSpace($TGTify)) {
            Invoke-TairyGreeneScript -Path $TGTify -Theme $Theme -Mode $Mode
            $script:TgtHandledAction = $true
            return
        }
        if ($null -ne $ScriptBlock) {
            Invoke-TairyGreeneScript -ScriptBlock $ScriptBlock -Theme $Theme -Mode $Mode
            $script:TgtHandledAction = $true
            return
        }
        if (-not [string]::IsNullOrWhiteSpace($Infect)) {
            if ([string]::IsNullOrWhiteSpace($Theme)) {
                throw 'Please specify a theme with -Theme when using -Infect.'
            }
            Invoke-TgtInfectFile -FilePath $Infect -ThemeName $Theme -Mode $Mode -Backup:$Backup
            $script:TgtHandledAction = $true
            return
        }
        if (-not [string]::IsNullOrWhiteSpace($Disinfect)) {
            Invoke-TgtDisinfectFile -FilePath $Disinfect -Backup:$Backup
            $script:TgtHandledAction = $true
            return
        }

        $script:TgtStreamTheme = Resolve-TgtTheme $Theme
    }

    process {
        if ($script:TgtHandledAction) {
            return
        }
        if ($null -eq $InputObject -or $InputObject.Count -eq 0) {
            return
        }

        if (-not $MyInvocation.ExpectingInput) {
            if ($InputObject.Count -eq 2 -and [string]$InputObject[1] -eq 'THEME_COLORS_GUI') {
                $t = Resolve-TgtTheme ([string]$InputObject[0])
                $c = $t.Colors
                $bg = $c[0]
                $fg = $c[$c.Count - 1]
                $mbg = if ($c.Count -gt 1) { $c[1] } else { $bg }
                $mfg = if ($c.Count -ge 2) { $c[$c.Count - 2] } else { $fg }
                Write-Output ("background={0}[38;5;{1}m" -f $script:Esc, $bg)
                Write-Output ("foreground={0}[38;5;{1}m" -f $script:Esc, $fg)
                Write-Output ("menu_bg={0}[38;5;{1}m" -f $script:Esc, $mbg)
                Write-Output ("menu_fg={0}[38;5;{1}m" -f $script:Esc, $mfg)
                $script:TgtHandledAction = $true
                return
            }

            if ($InputObject.Count -eq 1) {
                $candidate = [string]$InputObject[0]
                if (-not [string]::IsNullOrWhiteSpace($candidate) -and (Test-Path -LiteralPath $candidate -PathType Leaf)) {
                    $fileLines = [System.IO.File]::ReadAllLines((Resolve-Path -LiteralPath $candidate).ProviderPath, [System.Text.Encoding]::UTF8)
                    foreach ($fl in $fileLines) {
                        Write-Output (Format-TgtLine -Text $fl -ThemeObj $script:TgtStreamTheme -Mode $Mode -LineIndex $script:TgtPipeLine)
                        $script:TgtPipeLine++
                    }
                    $script:TgtHandledAction = $true
                    return
                }
            }

            $joined = ($InputObject | ForEach-Object { [string]$_ }) -join ' '
            Write-Output (Format-TgtLine -Text $joined -ThemeObj $script:TgtStreamTheme -Mode $Mode -LineIndex $script:TgtPipeLine)
            $script:TgtPipeLine++
            $script:TgtHandledAction = $true
            return
        }

        foreach ($item in $InputObject) {
            $str = [string]$item
            $normalized = $str.Replace("`r`n", "`n")
            $lines = $normalized -split "`n", -1
            foreach ($line in $lines) {
                Write-Output (Format-TgtLine -Text $line -ThemeObj $script:TgtStreamTheme -Mode $Mode -LineIndex $script:TgtPipeLine)
                $script:TgtPipeLine++
            }
        }
    }

    end {
        if (-not $script:TgtHandledAction -and -not $MyInvocation.ExpectingInput -and ($null -eq $InputObject -or $InputObject.Count -eq 0)) {
            Write-Output (Get-TgtHelpText)
        }
    }
}

New-Alias -Name 'tgt' -Value 'Write-TairyGreeneText' -Force
New-Alias -Name 'Set-TairyGreenePrompt' -Value 'Set-TairyGreeneTheme' -Force
New-Alias -Name 'Reset-TairyGreenePrompt' -Value 'Reset-TairyGreeneTheme' -Force

$script:ThemeCompleter = {
    param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)
    $q = ''
    if ($null -ne $wordToComplete) {
        $q = $wordToComplete.Trim('"', "'").ToLowerInvariant()
    }
    foreach ($t in $script:Themes) {
        if ([string]::IsNullOrEmpty($q) -or $t.Name.ToLowerInvariant().StartsWith($q)) {
            $text = if ($t.Name -match '\s') { "'{0}'" -f $t.Name } else { $t.Name }
            [System.Management.Automation.CompletionResult]::new($text, $t.Name, 'ParameterValue', $t.Sentence)
        }
    }
}

$script:PromptThemeCompleter = {
    param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)
    $q = ''
    if ($null -ne $wordToComplete) {
        $q = $wordToComplete.Trim('"', "'").ToLowerInvariant()
    }
    if ([string]::IsNullOrEmpty($q) -or 'random'.StartsWith($q)) {
        [System.Management.Automation.CompletionResult]::new('random', 'random', 'ParameterValue', 'Pick a random theme on startup')
    }
    foreach ($t in $script:Themes) {
        if ([string]::IsNullOrEmpty($q) -or $t.Name.ToLowerInvariant().StartsWith($q)) {
            $text = if ($t.Name -match '\s') { "'{0}'" -f $t.Name } else { $t.Name }
            [System.Management.Automation.CompletionResult]::new($text, $t.Name, 'ParameterValue', $t.Sentence)
        }
    }
}

Register-ArgumentCompleter -CommandName @('Write-TairyGreeneText', 'tgt', 'Format-TairyGreeneText', 'Invoke-TairyGreeneScript') -ParameterName 'Theme' -ScriptBlock $script:ThemeCompleter
Register-ArgumentCompleter -CommandName 'Get-TairyGreeneTheme' -ParameterName 'Name' -ScriptBlock $script:ThemeCompleter
Register-ArgumentCompleter -CommandName @('Write-TairyGreeneText', 'tgt') -ParameterName 'Prompt' -ScriptBlock $script:PromptThemeCompleter
Register-ArgumentCompleter -CommandName @('Set-TairyGreeneTheme', 'Set-TairyGreenePrompt') -ParameterName 'Theme' -ScriptBlock $script:PromptThemeCompleter

Export-ModuleMember -Function @(
    'Write-TairyGreeneText',
    'Format-TairyGreeneText',
    'Get-TairyGreeneTheme',
    'Show-TairyGreeneThemes',
    'Invoke-TairyGreeneScript',
    'Set-TairyGreeneTheme',
    'Reset-TairyGreeneTheme',
    'Select-TairyGreeneTheme',
    'Install-TairyGreeneText',
    'Uninstall-TairyGreeneText'
) -Alias @('tgt', 'Set-TairyGreenePrompt', 'Reset-TairyGreenePrompt')
