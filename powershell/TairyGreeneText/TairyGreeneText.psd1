@{
    RootModule        = 'TairyGreeneText.psm1'
    ModuleVersion     = '3.1.0'
    GUID              = '7f4e9c2b-5a18-4d6e-9b31-8c2f1a4e7d90'
    Author            = 'Justin (Falcon Technix)'
    CompanyName       = 'Falcon Technix'
    Copyright         = '(c) 2025-2026 Justin (Falcon Technix). Licensed under GNU GPL v3.0.'
    Description       = 'Tairy Greene Text (TGT) - PowerShell 5.1 and 7 TUI theming system and text colorizer with 267 themes.'
    PowerShellVersion = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')
    FunctionsToExport = @(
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
    )
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @('tgt', 'Set-TairyGreenePrompt', 'Reset-TairyGreenePrompt')
    PrivateData       = @{
        PSData = @{
            Tags       = @('ANSI', 'Color', 'Terminal', 'TUI', 'Prompt', 'PSReadLine', 'TairyGreene', 'CLI')
            LicenseUri = 'https://www.gnu.org/licenses/gpl-3.0.html'
            ProjectUri = 'https://github.com/sworrl/TairyGreeneText'
        }
    }
}
