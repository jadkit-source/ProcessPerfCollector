[CmdletBinding(SupportsShouldProcess=$true)]
param(
    [string]$InstallPath = 'C:\ProgramData\ProcessPerfCollector',
    [string]$TaskName = 'Process Performance Collector',
    [int]$IntervalMinutes = 2
)

$ErrorActionPreference = 'Stop'
$repoRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$buildScript = Join-Path $PSScriptRoot 'Build-NativeHelper.ps1'
$dllSource = Join-Path $repoRoot 'bin\ProcessMetricsNative.dll'
$collectorSource = Join-Path $PSScriptRoot 'Collect-ProcessPerf.ps1'

& $buildScript

if ($PSCmdlet.ShouldProcess($InstallPath, 'Install ProcessPerfCollector')) {
    New-Item -ItemType Directory -Path $InstallPath -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $InstallPath 'data') -Force | Out-Null

    Copy-Item $dllSource (Join-Path $InstallPath 'ProcessMetricsNative.dll') -Force
    Copy-Item $collectorSource (Join-Path $InstallPath 'Collect-ProcessPerf.ps1') -Force

    $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ('-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "{0}"' -f (Join-Path $InstallPath 'Collect-ProcessPerf.ps1'))
    $trigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes $IntervalMinutes) -RepetitionDuration (New-TimeSpan -Days 3650)
    $settings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit (New-TimeSpan -Minutes 1) -MultipleInstances IgnoreNew -StartWhenAvailable
    $principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest

    Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Settings $settings -Principal $principal -Force | Out-Null
    Write-Host "Installed scheduled task: $TaskName"
    Write-Host "Data folder: $(Join-Path $InstallPath 'data')"
}
