param(
    [ValidateSet('Both', 'PS7', 'PS5')]
    [string]$Target = 'Both',

    [switch]$EnablePrompt,

    [switch]$DisablePrompt,

    [switch]$NoPrompt,

    [string]$DefaultTheme = 'tairy greene',

    [switch]$Force,

    [switch]$Uninstall,

    [string]$InstallRoot = '',

    [switch]$Quiet
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$rootInstaller = Join-Path $repoRoot 'install.ps1'

$forward = @{}
foreach ($entry in $PSBoundParameters.GetEnumerator()) {
    $forward[$entry.Key] = $entry.Value
}

& $rootInstaller @forward
