param(
    [ValidateSet('Both', 'PS7', 'PS5')]
    [string]$Target = 'Both',

    [switch]$EnablePrompt,

    [switch]$DisablePrompt,

    [string]$DefaultTheme = 'tairy greene',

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

$psd1Path = Join-Path $modSrc 'TairyGreeneText.psd1'
Import-Module $psd1Path -Force

if ($Uninstall) {
    Uninstall-TairyGreeneText -Target $Target
} else {
    $params = @{ Target = $Target }
    if ($EnablePrompt) {
        $params['EnablePrompt'] = $true
        if ($PSBoundParameters.ContainsKey('DefaultTheme')) {
            $params['DefaultTheme'] = $DefaultTheme
        }
    } elseif ($DisablePrompt) {
        $params['DisablePrompt'] = $true
    }
    Install-TairyGreeneText @params
}
