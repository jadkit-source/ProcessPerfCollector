# Lightweight Process Performance Collector

A lightweight Windows tool for keeping historical **per-process CPU, memory, and disk I/O usage**.

The main goal is to help troubleshoot application slowness after the issue has already happened.

## Problem

Server monitoring may show high CPU, memory, or disk usage, but not always which process caused it at that time.

## Solution

The collector runs every **2 minutes** and records:

- Top 10 CPU processes
- Top 10 memory processes
- Top 10 disk I/O processes
- Basic server CPU, memory, and disk data

Data is stored in daily CSV files with **30-day retention**.

## Architecture

```text
Task Scheduler
      ↓
PowerShell
      ↓
Native C# Helper
      ↓
Windows Native APIs
      ↓
Compare with previous state
      ↓
Top 10 CPU / Memory / I/O
      ↓
Daily CSV
```

## Why This Design

- Low overhead
- No external database
- No network dependency
- Simple deployment
- Easy to remove
- Useful for historical troubleshooting

## Project Structure

```text
ProcessPerfCollector/
├── src/
├── scripts/
├── docs/
├── examples/
├── README.md
├── CHANGELOG.md
└── .gitignore
```

## Data Location

```text
C:\ProgramData\ProcessPerfCollector\Data\
```

Example:

```text
2026-08-19.csv
2026-08-20.csv
```

The collector also keeps a small `state.json` file to calculate CPU and I/O usage between samples.

## Key Safeguards

- 2-minute collection interval
- PID + process start time to handle PID reuse
- Global mutex to prevent overlapping runs
- Daily CSV rotation
- Automatic 30-day cleanup

## Quick Start

Build the native helper:

```powershell
.\Build-NativeHelper.ps1
```

Install the collector:

```powershell
.\Install-ProcessPerfCollector.ps1
```

Remove it while keeping collected data:

```powershell
.\Uninstall-ProcessPerfCollector.ps1
```

Remove everything:

```powershell
.\Uninstall-ProcessPerfCollector.ps1 -RemoveData
```

## Tradeoff

A 2-minute interval provides a good balance between visibility and overhead.

Very short spikes that happen completely between samples may be missed.

## Future Improvements

- Central collection
- Dashboard
- Remote query tool
- Alert integration
- Integration with existing monitoring platforms

## Important Note

This is a generic Windows performance monitoring project created for learning, experimentation, and architecture demonstration.

It contains no production data or environment-specific configuration.

Test it on a small number of systems before wider production deployment.

See `docs/architecture.md`, `docs/metrics.md`, and `docs/deployment.md` for more detail.
