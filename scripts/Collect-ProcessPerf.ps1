[CmdletBinding()]
param(
    [string]$BasePath = 'C:\ProgramData\ProcessPerfCollector',
    [int]$TopCount = 10,
    [int]$RetentionDays = 30
)

$ErrorActionPreference = 'Stop'

$DataPath  = Join-Path $BasePath 'data'
$StatePath = Join-Path $BasePath 'state.json'
$DllPath   = Join-Path $BasePath 'ProcessMetricsNative.dll'
$LogPath   = Join-Path $BasePath 'collector.log'

function Write-CollectorLog {
    param([string]$Message)
    try {
        $line = '{0} {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
        Add-Content -Path $LogPath -Value $line -Encoding UTF8
    } catch {}
}

function New-ProcessKey {
    param($Process)
    return '{0}:{1}' -f $Process.Pid, $Process.StartUtcTicks
}

$mutex = $null
$locked = $false

try {
    if (-not (Test-Path $BasePath)) { New-Item -ItemType Directory -Path $BasePath -Force | Out-Null }
    if (-not (Test-Path $DataPath)) { New-Item -ItemType Directory -Path $DataPath -Force | Out-Null }
    if (-not (Test-Path $DllPath)) { throw "Native helper not found: $DllPath" }

    $mutex = New-Object System.Threading.Mutex($false, 'Global\ProcessPerfCollector')
    $locked = $mutex.WaitOne(0)
    if (-not $locked) { exit 0 }

    Add-Type -Path $DllPath

    $nowLocal = Get-Date
    $systemNow = [ProcessPerfCollector.NativeMetrics]::CaptureSystem()
    $processesNow = [ProcessPerfCollector.NativeMetrics]::CaptureProcesses()

    $state = $null
    if (Test-Path $StatePath) {
        try { $state = Get-Content $StatePath -Raw | ConvertFrom-Json } catch { $state = $null }
    }

    $currentState = [ordered]@{
        System = [ordered]@{
            TimestampUtcTicks = $systemNow.TimestampUtcTicks
            IdleTicks = $systemNow.IdleTicks
            KernelTicks = $systemNow.KernelTicks
            UserTicks = $systemNow.UserTicks
            LogicalProcessors = $systemNow.LogicalProcessors
        }
        Processes = @{}
    }

    foreach ($p in $processesNow) {
        $key = New-ProcessKey $p
        $currentState.Processes[$key] = [ordered]@{
            Pid = $p.Pid
            Name = $p.Name
            StartUtcTicks = $p.StartUtcTicks
            CpuTicks = $p.CpuTicks
            ReadBytes = $p.ReadBytes
            WriteBytes = $p.WriteBytes
        }
    }

    # First run only seeds state; deltas need a previous sample.
    if ($null -eq $state) {
        $currentState | ConvertTo-Json -Depth 5 | Set-Content -Path $StatePath -Encoding UTF8
        Write-CollectorLog 'State initialized.'
        exit 0
    }

    $elapsedSeconds = ($systemNow.TimestampUtcTicks - [int64]$state.System.TimestampUtcTicks) / 10000000.0
    if ($elapsedSeconds -le 0) {
        throw "Invalid sample interval: $elapsedSeconds seconds"
    }

    # Overall CPU from native GetSystemTimes deltas.
    $idleDelta   = [double]($systemNow.IdleTicks   - [uint64]$state.System.IdleTicks)
    $kernelDelta = [double]($systemNow.KernelTicks - [uint64]$state.System.KernelTicks)
    $userDelta   = [double]($systemNow.UserTicks   - [uint64]$state.System.UserTicks)
    $totalDelta  = $kernelDelta + $userDelta
    $systemCpuPct = if ($totalDelta -gt 0) { [math]::Round((($totalDelta - $idleDelta) / $totalDelta) * 100, 2) } else { 0 }

    $totalMemGB = [math]::Round($systemNow.TotalPhysicalBytes / 1GB, 2)
    $availMemGB = [math]::Round($systemNow.AvailablePhysicalBytes / 1GB, 2)
    $usedMemPct = if ($systemNow.TotalPhysicalBytes -gt 0) {
        [math]::Round((1 - ($systemNow.AvailablePhysicalBytes / [double]$systemNow.TotalPhysicalBytes)) * 100, 2)
    } else { 0 }

    $samples = New-Object System.Collections.Generic.List[object]

    foreach ($p in $processesNow) {
        $key = New-ProcessKey $p
        $prev = $state.Processes.$key
        if ($null -eq $prev) { continue }

        $cpuDeltaTicks = [double]($p.CpuTicks - [int64]$prev.CpuTicks)
        $readDelta = [double]($p.ReadBytes - [uint64]$prev.ReadBytes)
        $writeDelta = [double]($p.WriteBytes - [uint64]$prev.WriteBytes)

        if ($cpuDeltaTicks -lt 0 -or $readDelta -lt 0 -or $writeDelta -lt 0) { continue }

        $cpuPct = (($cpuDeltaTicks / 10000000.0) / ($elapsedSeconds * $systemNow.LogicalProcessors)) * 100
        $readMBps = ($readDelta / 1MB) / $elapsedSeconds
        $writeMBps = ($writeDelta / 1MB) / $elapsedSeconds

        $samples.Add([pscustomobject]@{
            Timestamp = $nowLocal.ToString('yyyy-MM-dd HH:mm:ss')
            Server = $env:COMPUTERNAME
            Process = $p.Name
            PID = $p.Pid
            CPUPercent = [math]::Round([math]::Max(0, [math]::Min(100, $cpuPct)), 2)
            WorkingSetMB = [math]::Round($p.WorkingSetBytes / 1MB, 2)
            PrivateMB = [math]::Round($p.PrivateBytes / 1MB, 2)
            ReadMBps = [math]::Round($readMBps, 3)
            WriteMBps = [math]::Round($writeMBps, 3)
            TotalIOMBps = [math]::Round($readMBps + $writeMBps, 3)
            Threads = $p.ThreadCount
        })
    }

    $topCpu = $samples | Sort-Object CPUPercent -Descending | Select-Object -First $TopCount
    $topMem = $samples | Sort-Object PrivateMB -Descending | Select-Object -First $TopCount
    $topIo  = $samples | Sort-Object TotalIOMBps -Descending | Select-Object -First $TopCount

    $rows = New-Object System.Collections.Generic.List[object]

    $rows.Add([pscustomobject]@{
        Timestamp = $nowLocal.ToString('yyyy-MM-dd HH:mm:ss')
        Server = $env:COMPUTERNAME
        Metric = 'SERVER'
        Rank = 0
        Process = ''
        PID = ''
        CPUPercent = $systemCpuPct
        WorkingSetMB = ''
        PrivateMB = ''
        ReadMBps = ''
        WriteMBps = ''
        TotalIOMBps = ''
        Threads = ''
        AvailableMemoryGB = $availMemGB
        TotalMemoryGB = $totalMemGB
        UsedMemoryPercent = $usedMemPct
        IntervalSeconds = [math]::Round($elapsedSeconds, 1)
    })

    $rank = 0
    foreach ($item in $topCpu) {
        $rank++
        $rows.Add([pscustomobject]@{
            Timestamp = $item.Timestamp; Server = $item.Server; Metric = 'CPU'; Rank = $rank
            Process = $item.Process; PID = $item.PID; CPUPercent = $item.CPUPercent
            WorkingSetMB = $item.WorkingSetMB; PrivateMB = $item.PrivateMB
            ReadMBps = $item.ReadMBps; WriteMBps = $item.WriteMBps; TotalIOMBps = $item.TotalIOMBps
            Threads = $item.Threads; AvailableMemoryGB = ''; TotalMemoryGB = ''; UsedMemoryPercent = ''; IntervalSeconds = [math]::Round($elapsedSeconds,1)
        })
    }

    $rank = 0
    foreach ($item in $topMem) {
        $rank++
        $rows.Add([pscustomobject]@{
            Timestamp = $item.Timestamp; Server = $item.Server; Metric = 'MEMORY'; Rank = $rank
            Process = $item.Process; PID = $item.PID; CPUPercent = $item.CPUPercent
            WorkingSetMB = $item.WorkingSetMB; PrivateMB = $item.PrivateMB
            ReadMBps = $item.ReadMBps; WriteMBps = $item.WriteMBps; TotalIOMBps = $item.TotalIOMBps
            Threads = $item.Threads; AvailableMemoryGB = ''; TotalMemoryGB = ''; UsedMemoryPercent = ''; IntervalSeconds = [math]::Round($elapsedSeconds,1)
        })
    }

    $rank = 0
    foreach ($item in $topIo) {
        $rank++
        $rows.Add([pscustomobject]@{
            Timestamp = $item.Timestamp; Server = $item.Server; Metric = 'IO'; Rank = $rank
            Process = $item.Process; PID = $item.PID; CPUPercent = $item.CPUPercent
            WorkingSetMB = $item.WorkingSetMB; PrivateMB = $item.PrivateMB
            ReadMBps = $item.ReadMBps; WriteMBps = $item.WriteMBps; TotalIOMBps = $item.TotalIOMBps
            Threads = $item.Threads; AvailableMemoryGB = ''; TotalMemoryGB = ''; UsedMemoryPercent = ''; IntervalSeconds = [math]::Round($elapsedSeconds,1)
        })
    }

    $csvPath = Join-Path $DataPath ($nowLocal.ToString('yyyy-MM-dd') + '.csv')
    if (Test-Path $csvPath) {
        $rows | Export-Csv -Path $csvPath -Append -NoTypeInformation -Encoding UTF8
    } else {
        $rows | Export-Csv -Path $csvPath -NoTypeInformation -Encoding UTF8
    }

    # Write state atomically.
    $tempState = $StatePath + '.tmp'
    $currentState | ConvertTo-Json -Depth 5 | Set-Content -Path $tempState -Encoding UTF8
    Move-Item -Path $tempState -Destination $StatePath -Force

    Get-ChildItem -Path $DataPath -Filter '*.csv' -File -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-$RetentionDays) } |
        Remove-Item -Force -ErrorAction SilentlyContinue
}
catch {
    Write-CollectorLog ("ERROR: " + $_.Exception.Message)
    exit 1
}
finally {
    if ($locked -and $mutex) {
        try { $mutex.ReleaseMutex() } catch {}
    }
    if ($mutex) { $mutex.Dispose() }
}
