import Darwin
import Foundation

public struct MemorySnapshot: Sendable, Equatable {
    public enum Pressure: Int, Sendable {
        case unknown = 0, normal = 1, warning = 2, critical = 4
    }

    public let physical: UInt64
    /// App memory + wired + compressed. Matches Activity Monitor's "Memory Used".
    public let used: UInt64
    public let compressed: UInt64
    public let swapUsed: UInt64
    public let swapTotal: UInt64
    public let pressure: Pressure

    public init(physical: UInt64, used: UInt64, compressed: UInt64, swapUsed: UInt64, swapTotal: UInt64, pressure: Pressure) {
        self.physical = physical
        self.used = used
        self.compressed = compressed
        self.swapUsed = swapUsed
        self.swapTotal = swapTotal
        self.pressure = pressure
    }
}

public enum MemoryInfo {
    public static func snapshot() -> MemorySnapshot {
        let physical = ProcessInfo.processInfo.physicalMemory

        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size
        )
        let kr = withUnsafeMutablePointer(to: &stats) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }

        var used: UInt64 = 0
        var compressed: UInt64 = 0
        if kr == KERN_SUCCESS {
            let page = UInt64(vm_kernel_page_size)
            let internalPages = UInt64(stats.internal_page_count)
            let purgeable = UInt64(stats.purgeable_count)
            let app = (internalPages > purgeable ? internalPages - purgeable : 0) * page
            let wired = UInt64(stats.wire_count) * page
            compressed = UInt64(stats.compressor_page_count) * page
            used = app + wired + compressed
        }

        var swap = xsw_usage()
        var swapSize = MemoryLayout<xsw_usage>.size
        let swapOK = sysctlbyname("vm.swapusage", &swap, &swapSize, nil, 0) == 0

        var level: Int32 = 0
        var levelSize = MemoryLayout<Int32>.size
        let pressure: MemorySnapshot.Pressure
        if sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &levelSize, nil, 0) == 0 {
            pressure = MemorySnapshot.Pressure(rawValue: Int(level)) ?? .unknown
        } else {
            pressure = .unknown
        }

        return MemorySnapshot(
            physical: physical,
            used: min(used, physical),
            compressed: compressed,
            swapUsed: swapOK ? swap.xsu_used : 0,
            swapTotal: swapOK ? swap.xsu_total : 0,
            pressure: pressure
        )
    }
}
