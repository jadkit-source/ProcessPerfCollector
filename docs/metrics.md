# Metrics

## CPU

Windows process CPU time is cumulative. The collector stores the previous cumulative CPU value in `state.json`, then calculates the change across the sample interval.

```text
CPU % = process CPU seconds used during interval
        ---------------------------------------- × 100
        interval seconds × logical CPU count
```

This produces CPU usage relative to the whole server, from 0 to 100%.

## Memory

Memory is a point-in-time value, so no delta is required.

- `WorkingSetMB`: physical memory currently resident for the process
- `PrivateMB`: memory committed privately to the process

Top memory ranking uses `PrivateMB`.

## Process I/O

Read and write byte counters are cumulative. The collector calculates the delta since the previous sample and converts it to MB/s.

```text
Read MB/s  = change in ReadBytes / interval seconds
Write MB/s = change in WriteBytes / interval seconds
```

`TotalIOMBps` is read + write throughput.

## Process identity

PID alone is not enough because Windows can reuse PIDs. The collector matches process instances using:

```text
PID + process start time
```

## Server metrics

Each sample also contains one `SERVER` row with:

- overall CPU %
- available memory GB
- total memory GB
- used memory %
- actual sample interval
