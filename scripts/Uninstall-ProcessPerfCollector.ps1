[CmdletBinding(SupportsShouldProcess=$true)]
param(
    [string]$InstallPath = 'C:\ProgramData\ProcessPerfCollector',
    [string]$TaskName = 'Process Performance Collector',
    [switch]$RemoveData
)

$ErrorActionPreference = 'Stop'

if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) {
    if ($PSCmdlet.ShouldProcess($TaskName, 'Remove scheduled task')) {
        Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false
    }
}

if ($RemoveData -and (Test-Path $InstallPath)) {
    if ($PSCmdlet.ShouldProcess($InstallPath, 'Remove collector files and data')) {
        Remove-Item $InstallPath -Recurse -Force
    }
}

Write-Host 'Uninstall complete.'
