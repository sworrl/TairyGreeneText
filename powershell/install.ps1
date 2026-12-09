param(
    [ValidateSet('Both', 'PS7', 'PS5')]
    [string]$Target = 'Both',

    [switch]$Uninstall
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$srcThemes = Join-Path (Join-Path $repoRoot 'themes') 'themes.json'
$modSrc = Join-Path $PSScriptRoot 'TairyGreeneText'
$modThemes = Join-Path $modSrc 'themes.json'

if (Test-Path -LiteralPath $srcThemes -PathType Leaf) {
    $srcBytes = [System.IO.File]::ReadAllBytes($srcThemes)
    [System.IO.File]::WriteAllBytes($modThemes, $srcBytes)
}

$docs = [Environment]::GetFolderPath('MyDocuments')
$targets = @()
if ($Target -eq 'Both' -or $Target -eq 'PS7') {
    $targets += [PSCustomObject]@{
        Name = 'PowerShell 7'
        Path = Join-Path (Join-Path (Join-Path $docs 'PowerShell') 'Modules') 'TairyGreeneText'
    }
}
if ($Target -eq 'Both' -or $Target -eq 'PS5') {
    $targets += [PSCustomObject]@{
        Name = 'Windows PowerShell 5.1'
        Path = Join-Path (Join-Path (Join-Path $docs 'WindowsPowerShell') 'Modules') 'TairyGreeneText'
    }
}

foreach ($t in $targets) {
    if ($Uninstall) {
        if (Test-Path -LiteralPath $t.Path) {
            Remove-Item -LiteralPath $t.Path -Recurse -Force
            Write-Output ("Removed {0} module from {1}" -f $t.Name, $t.Path)
        } else {
            Write-Output ("{0} module not installed at {1}" -f $t.Name, $t.Path)
        }
    } else {
        if (-not (Test-Path -LiteralPath $t.Path)) {
            New-Item -ItemType Directory -Path $t.Path -Force | Out-Null
        }
        foreach ($file in @('TairyGreeneText.psd1', 'TairyGreeneText.psm1', 'themes.json')) {
            Copy-Item -LiteralPath (Join-Path $modSrc $file) -Destination (Join-Path $t.Path $file) -Force
        }
        Write-Output ("Installed {0} module to {1}" -f $t.Name, $t.Path)
    }
}
