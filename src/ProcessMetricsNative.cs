using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Runtime.InteropServices;

namespace ProcessPerfCollector
{
    public sealed class ProcessMetric
    {
        public int Pid { get; set; }
        public string Name { get; set; }
        public long StartUtcTicks { get; set; }
        public long CpuTicks { get; set; }
        public long WorkingSetBytes { get; set; }
        public long PrivateBytes { get; set; }
        public ulong ReadBytes { get; set; }
        public ulong WriteBytes { get; set; }
        public int ThreadCount { get; set; }
    }

    public sealed class SystemMetric
    {
        public long TimestampUtcTicks { get; set; }
        public ulong IdleTicks { get; set; }
        public ulong KernelTicks { get; set; }
        public ulong UserTicks { get; set; }
        public ulong TotalPhysicalBytes { get; set; }
        public ulong AvailablePhysicalBytes { get; set; }
        public int LogicalProcessors { get; set; }
    }

    public static class NativeMetrics
    {
        [StructLayout(LayoutKind.Sequential)]
        private struct FILETIME
        {
            public uint dwLowDateTime;
            public uint dwHighDateTime;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct IO_COUNTERS
        {
            public ulong ReadOperationCount;
            public ulong WriteOperationCount;
            public ulong OtherOperationCount;
            public ulong ReadTransferCount;
            public ulong WriteTransferCount;
            public ulong OtherTransferCount;
        }

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Auto)]
        private class MEMORYSTATUSEX
        {
            public uint dwLength = (uint)Marshal.SizeOf(typeof(MEMORYSTATUSEX));
            public uint dwMemoryLoad;
            public ulong ullTotalPhys;
            public ulong ullAvailPhys;
            public ulong ullTotalPageFile;
            public ulong ullAvailPageFile;
            public ulong ullTotalVirtual;
            public ulong ullAvailVirtual;
            public ulong ullAvailExtendedVirtual;
        }

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern bool GetSystemTimes(out FILETIME idleTime, out FILETIME kernelTime, out FILETIME userTime);

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern bool GetProcessIoCounters(IntPtr hProcess, out IO_COUNTERS ioCounters);

        [DllImport("kernel32.dll", CharSet = CharSet.Auto, SetLastError = true)]
        private static extern bool GlobalMemoryStatusEx([In, Out] MEMORYSTATUSEX lpBuffer);

        private static ulong FileTimeToUInt64(FILETIME ft)
        {
            return ((ulong)ft.dwHighDateTime << 32) | ft.dwLowDateTime;
        }

        public static SystemMetric CaptureSystem()
        {
            FILETIME idle, kernel, user;
            if (!GetSystemTimes(out idle, out kernel, out user))
            {
                throw new InvalidOperationException("GetSystemTimes failed. Win32Error=" + Marshal.GetLastWin32Error());
            }

            var mem = new MEMORYSTATUSEX();
            if (!GlobalMemoryStatusEx(mem))
            {
                throw new InvalidOperationException("GlobalMemoryStatusEx failed. Win32Error=" + Marshal.GetLastWin32Error());
            }

            return new SystemMetric
            {
                TimestampUtcTicks = DateTime.UtcNow.Ticks,
                IdleTicks = FileTimeToUInt64(idle),
                KernelTicks = FileTimeToUInt64(kernel),
                UserTicks = FileTimeToUInt64(user),
                TotalPhysicalBytes = mem.ullTotalPhys,
                AvailablePhysicalBytes = mem.ullAvailPhys,
                LogicalProcessors = Environment.ProcessorCount
            };
        }

        public static ProcessMetric[] CaptureProcesses()
        {
            var results = new List<ProcessMetric>();

            foreach (Process process in Process.GetProcesses())
            {
                try
                {
                    IO_COUNTERS io;
                    ulong readBytes = 0;
                    ulong writeBytes = 0;

                    if (GetProcessIoCounters(process.Handle, out io))
                    {
                        readBytes = io.ReadTransferCount;
                        writeBytes = io.WriteTransferCount;
                    }

                    DateTime startUtc = process.StartTime.ToUniversalTime();

                    results.Add(new ProcessMetric
                    {
                        Pid = process.Id,
                        Name = process.ProcessName,
                        StartUtcTicks = startUtc.Ticks,
                        CpuTicks = process.TotalProcessorTime.Ticks,
                        WorkingSetBytes = process.WorkingSet64,
                        PrivateBytes = process.PrivateMemorySize64,
                        ReadBytes = readBytes,
                        WriteBytes = writeBytes,
                        ThreadCount = process.Threads.Count
                    });
                }
                catch
                {
                    // Processes may exit or deny access while we enumerate them.
                    // Skip those processes rather than failing the whole collection.
                }
                finally
                {
                    process.Dispose();
                }
            }

            return results.ToArray();
        }
    }
}
