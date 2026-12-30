import Foundation
import Darwin

final class SystemMonitorService {
    private var previousCPUTicks: (user: UInt64, system: UInt64, idle: UInt64, nice: UInt64)?

    func sample() -> SystemMetricsSnapshot {
        let disk = DiskInfoService.currentSnapshot()
        let cpu = readCPUUsagePercent()
        let mem = readMemoryUsage()

        return SystemMetricsSnapshot(
            cpuUsagePercent: cpu,
            memoryUsedBytes: mem.used,
            memoryTotalBytes: mem.total,
            diskFreeBytes: disk.freeBytes,
            diskTotalBytes: disk.totalBytes
        )
    }

    private func readCPUUsagePercent() -> Double {
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
        var cpuInfo = host_cpu_load_info_data_t()

        let result = withUnsafeMutablePointer(to: &cpuInfo) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, intPtr, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }

        let user = UInt64(cpuInfo.cpu_ticks.0)
        let system = UInt64(cpuInfo.cpu_ticks.1)
        let idle = UInt64(cpuInfo.cpu_ticks.2)
        let nice = UInt64(cpuInfo.cpu_ticks.3)

        defer {
            previousCPUTicks = (user, system, idle, nice)
        }

        guard let prev = previousCPUTicks else {
            let total = user + system + idle + nice
            guard total > 0 else { return 0 }
            return Double(user + system + nice) / Double(total) * 100.0
        }

        let dUser = user &- prev.user
        let dSystem = system &- prev.system
        let dIdle = idle &- prev.idle
        let dNice = nice &- prev.nice
        let total = dUser + dSystem + dIdle + dNice
        guard total > 0 else { return 0 }
        return min(100.0, max(0.0, Double(dUser + dSystem + dNice) / Double(total) * 100.0))
    }

    private func readMemoryUsage() -> (used: Int64, total: Int64) {
        let total = Int64(ProcessInfo.processInfo.physicalMemory)
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        var vmStats = vm_statistics64_data_t()

        let result = withUnsafeMutablePointer(to: &vmStats) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, intPtr, &count)
            }
        }
        guard result == KERN_SUCCESS else {
            return (0, total)
        }

        var pageSize: vm_size_t = 0
        host_page_size(mach_host_self(), &pageSize)
        let ps = Int64(pageSize)

        let active = Int64(vmStats.active_count) * ps
        let wired = Int64(vmStats.wire_count) * ps
        let compressed = Int64(vmStats.compressor_page_count) * ps
        let used = min(total, max(0, active + wired + compressed))
        return (used, total)
    }
}
