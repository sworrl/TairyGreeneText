Set-StrictMode -Version Latest

$script:Esc = [char]27
$script:Reset = "$script:Esc[0m"
$script:Rng = [System.Random]::new()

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
        $obj = [PSCustomObject]@{
            Name     = [string]$item.name
            Category = [string]$item.category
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
    [void]$sb.AppendLine('           [-TGTify <ScriptOrCmd>] [-ScriptBlock <ScriptBlock>]')
    [void]$sb.AppendLine('           [-Infect <File> -Theme <THEME>] [-Disinfect <File>]')
    [void]$sb.AppendLine('           [-Install] [-Uninstall] [TEXT or FILE]')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('Examples:')
    [void]$sb.AppendLine('    tgt -Theme "Tairy Greene" "Hello World"')
    [void]$sb.AppendLine('    "This is piped" | tgt -Theme ocean -Mode Word')
    [void]$sb.AppendLine('    Get-Content .\notes.txt | tgt -Theme neon')
    [void]$sb.AppendLine('    tgt -TGTify .\my_script.ps1 -Theme fire')
    [void]$sb.AppendLine('    tgt -ScriptBlock { Get-Date; Get-Location } -Theme cyberpunk')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('Available themes:')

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
    [void]$sb.AppendLine((Format-TgtLine -Text '***ALL US STATES***' -ThemeObj $usa -Mode 'Char'))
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
        [ValidateSet('All', 'Core', 'State')]
        [string]$Category = 'All',

        [Parameter()]
        [switch]$Random
    )

    if ($Random) {
        $pool = switch ($Category) {
            'Core'  { @($script:Themes | Where-Object { $_.Category -eq 'core' }) }
            'State' { @($script:Themes | Where-Object { $_.Category -eq 'state' }) }
            default { @($script:Themes) }
        }
        $pick = $pool[$script:Rng.Next(0, $pool.Count)]
        return [PSCustomObject]@{
            Name     = $pick.Name
            Category = $pick.Category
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
            Dark     = $t.Dark
            Colors   = $t.Colors
            Sentence = $t.Sentence
            Preview  = Format-TgtLine -Text $t.Sentence -ThemeObj $t -Mode 'Char'
        }
    }

    $items = switch ($Category) {
        'Core'  { $script:Themes | Where-Object { $_.Category -eq 'core' } }
        'State' { $script:Themes | Where-Object { $_.Category -eq 'state' } }
        default { $script:Themes }
    }

    foreach ($t in $items) {
        [PSCustomObject]@{
            Name     = $t.Name
            Category = $t.Category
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
        [ValidateSet('All', 'Core', 'State')]
        [string]$Category = 'All'
    )

    Write-Output 'Examples of all themes:'
    Write-Output ''
    $items = switch ($Category) {
        'Core'  { $script:Themes | Where-Object { $_.Category -eq 'core' } }
        'State' { $script:Themes | Where-Object { $_.Category -eq 'state' } }
        default { $script:Themes }
    }
    foreach ($t in $items) {
        $label = if ($t.Category -eq 'core') { ConvertTo-TitleCase $t.Name } else { $t.Name }
        $coloredName = Format-TgtLine -Text $label.PadRight(16) -ThemeObj $t -Mode 'Char'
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

function script:Get-TgtInstallDirs {
    param(
        [ValidateSet('Both', 'PS7', 'PS5')]
        [string]$Target = 'Both'
    )
    $docs = [Environment]::GetFolderPath('MyDocuments')
    $dirs = @()
    if ($Target -eq 'Both' -or $Target -eq 'PS7') {
        $dirs += Join-Path (Join-Path (Join-Path $docs 'PowerShell') 'Modules') 'TairyGreeneText'
    }
    if ($Target -eq 'Both' -or $Target -eq 'PS5') {
        $dirs += Join-Path (Join-Path (Join-Path $docs 'WindowsPowerShell') 'Modules') 'TairyGreeneText'
    }
    return $dirs
}

function Install-TairyGreeneText {
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateSet('Both', 'PS7', 'PS5')]
        [string]$Target = 'Both'
    )

    $files = @('TairyGreeneText.psd1', 'TairyGreeneText.psm1', 'themes.json')
    $dirs = Get-TgtInstallDirs -Target $Target
    foreach ($dir in $dirs) {
        if (-not (Test-Path -LiteralPath $dir)) {
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
        }
        $srcNorm = [System.IO.Path]::GetFullPath($PSScriptRoot).TrimEnd('\', '/')
        $dstNorm = [System.IO.Path]::GetFullPath($dir).TrimEnd('\', '/')
        if ($srcNorm -ine $dstNorm) {
            foreach ($f in $files) {
                $src = Join-Path $PSScriptRoot $f
                $dst = Join-Path $dir $f
                Copy-Item -LiteralPath $src -Destination $dst -Force
            }
        }
        Write-Output ("Installed TairyGreeneText module to {0}" -f $dir)
    }
}

function Uninstall-TairyGreeneText {
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateSet('Both', 'PS7', 'PS5')]
        [string]$Target = 'Both'
    )

    $dirs = Get-TgtInstallDirs -Target $Target
    foreach ($dir in $dirs) {
        if (Test-Path -LiteralPath $dir) {
            Remove-Item -LiteralPath $dir -Recurse -Force
            Write-Output ("Removed {0}" -f $dir)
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
    $count = 0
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
        $colored = Format-TgtLine -Text $textVal -ThemeObj $resolved -Mode $Mode -LineIndex $count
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
        [Alias('a')]
        [switch]$All,

        [Parameter()]
        [ValidateSet('All', 'Core', 'State')]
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
        if ($All) {
            Show-TairyGreeneThemes -Category $Category
            $script:TgtHandledAction = $true
            return
        }
        if ($List) {
            $items = switch ($Category) {
                'Core'  { $script:Themes | Where-Object { $_.Category -eq 'core' } }
                'State' { $script:Themes | Where-Object { $_.Category -eq 'state' } }
                default { $script:Themes }
            }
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
            Install-TairyGreeneText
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

Register-ArgumentCompleter -CommandName @('Write-TairyGreeneText', 'tgt', 'Format-TairyGreeneText', 'Invoke-TairyGreeneScript') -ParameterName 'Theme' -ScriptBlock $script:ThemeCompleter
Register-ArgumentCompleter -CommandName 'Get-TairyGreeneTheme' -ParameterName 'Name' -ScriptBlock $script:ThemeCompleter

Export-ModuleMember -Function @(
    'Write-TairyGreeneText',
    'Format-TairyGreeneText',
    'Get-TairyGreeneTheme',
    'Show-TairyGreeneThemes',
    'Invoke-TairyGreeneScript',
    'Install-TairyGreeneText',
    'Uninstall-TairyGreeneText'
) -Alias @('tgt')
