# Deployment

## Requirements

- Windows Server with Windows PowerShell 5.1 or later
- Local Administrator rights for installation
- Task Scheduler service running

The collector itself runs as `SYSTEM` by default.

## Install

Open Windows PowerShell as Administrator:

```powershell
Set-ExecutionPolicy -Scope Process Bypass
cd C:\Path\To\ProcessPerfCollector\scripts
.\Install-ProcessPerfCollector.ps1
```

The installer:

1. Compiles the C# helper DLL.
2. Creates `C:\ProgramData\ProcessPerfCollector`.
3. Copies the DLL and collector script.
4. Creates a Scheduled Task running every 2 minutes.
5. Runs the task as Local System.

## Validate

Check the scheduled task:

```powershell
Get-ScheduledTask -TaskName 'Process Performance Collector'
```

Run it once manually:

```powershell
Start-ScheduledTask -TaskName 'Process Performance Collector'
```

The first run creates `state.json`. The second run should create the daily CSV.

Check:

```text
C:\ProgramData\ProcessPerfCollector\state.json
C:\ProgramData\ProcessPerfCollector\data\YYYY-MM-DD.csv
C:\ProgramData\ProcessPerfCollector\collector.log
```

## Pilot recommendation

Before broad deployment, test on a few representative servers and confirm:

- collector completes well below the 2-minute interval
- no meaningful application impact
- CSV size is acceptable
- CPU and I/O values look reasonable during a known load test

## Uninstall

Keep historical data:

```powershell
.\Uninstall-ProcessPerfCollector.ps1
```

Remove everything:

```powershell
.\Uninstall-ProcessPerfCollector.ps1 -RemoveData
```
