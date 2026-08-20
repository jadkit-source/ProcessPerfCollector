# Architecture

## Goal

Keep enough historical process-level evidence to investigate application slowness after the event, with minimal impact on production servers.

## Selected design

Native C# helper + PowerShell orchestration + local CSV storage.

```text
Task Scheduler (every 2 min)
        ↓
PowerShell
        ↓
Native helper DLL
        ↓
Windows native APIs
        ↓
Current cumulative counters
        +
Previous state.json
        ↓
Delta + ranking
        ↓
Daily CSV
```

## Why

Compared with a full monitoring agent:

- less infrastructure
- no extra database
- no network dependency
- very small data footprint

Compared with PowerShell/WMI-only collection:

- native metric collection is more direct
- PowerShell mainly handles orchestration, ranking, state, and CSV output

## Main tradeoff

A 2-minute interval may miss very short spikes. It is selected as a balance between troubleshooting value and collection overhead.

## Failure isolation

The collector is not part of the application path. If the collector fails, the application continues normally. A mutex and Scheduled Task settings prevent overlapping collector instances.
