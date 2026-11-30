import Darwin
import Foundation

/// CPU and memory use grouped by app. Helper processes ("Google Chrome Helper (Renderer)")
/// are counted under the app bundle they live in, so the numbers answer the question
/// users actually ask: "how much is Chrome using?"
///
/// Only processes the current user can inspect are included (no root needed).
public struct ProcessGroupUsage: Identifiable, Sendable, Hashable {
    public var id: String { appPath ?? name }
    public let name: String
    public let appPath: String?
    /// 100 = one full CPU core.
    public let cpuPercent: Double
    public let memoryBytes: UInt64
    public let processCount: Int
    public let pids: [Int32]
}

public enum ProcessSampler {
    struct Raw {
        let cpuNanoseconds: Double
        let footprint: UInt64
        let path: String
    }

    public static func sample(interval: TimeInterval = 2) async -> [ProcessGroupUsage] {
        let start = Date()
        let first = readAll()
        try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
        let second = readAll()
        let elapsedNs = max(Date().timeIntervalSince(start), 0.1) * 1_000_000_000

        struct Acc { var path: String?; var cpu: Double = 0; var mem: UInt64 = 0; var pids: [Int32] = [] }
        var groups: [String: Acc] = [:]

        for (pid, now) in second {
            let cpuDelta = first[pid].map { max(0, now.cpuNanoseconds - $0.cpuNanoseconds) } ?? 0
            let (name, appPath) = groupKey(path: now.path, pid: pid)
            var acc = groups[name] ?? Acc(path: appPath)
            acc.cpu += cpuDelta / elapsedNs * 100
            acc.mem += now.footprint
            acc.pids.append(pid)
            groups[name] = acc
        }

        return groups.map { name, acc in
            ProcessGroupUsage(
                name: name, appPath: acc.path, cpuPercent: acc.cpu,
                memoryBytes: acc.mem, processCount: acc.pids.count, pids: acc.pids
            )
        }
    }

    static func groupKey(path: String, pid: Int32) -> (String, String?) {
        if let range = path.range(of: ".app/") {
            let appPath = String(path[..<range.lowerBound]) + ".app"
            let name = URL(fileURLWithPath: appPath).deletingPathExtension().lastPathComponent
            return (name, appPath)
        }
        if path.isEmpty { return ("Process \(pid)", nil) }
        // Tools installed as ".../claude/versions/2.1.332" or ".../node/bin/node":
        // skip version numbers and generic folders to find a meaningful name.
        let generic: Set<String> = ["versions", "bin", "libexec", "current", "latest"]
        let components = URL(fileURLWithPath: path).pathComponents.reversed()
        let name = components.first { component in
            !generic.contains(component.lowercased())
                && component.range(of: #"^v?[0-9][0-9.\-]*$"#, options: .regularExpression) == nil
        }
        return (name ?? URL(fileURLWithPath: path).lastPathComponent, nil)
    }

    static func readAll() -> [Int32: Raw] {
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        let ticksToNs = Double(timebase.numer) / Double(max(timebase.denom, 1))

        let estimate = proc_listallpids(nil, 0)
        guard estimate > 0 else { return [:] }
        var pids = [Int32](repeating: 0, count: Int(estimate) + 128)
        let count = pids.withUnsafeMutableBytes { buffer in
            proc_listallpids(buffer.baseAddress, Int32(buffer.count))
        }
        guard count > 0 else { return [:] }

        var result: [Int32: Raw] = [:]
        var pathBuffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))

        for pid in pids.prefix(Int(count)) where pid > 0 {
            var info = rusage_info_v4()
            let rc = withUnsafeMutablePointer(to: &info) { ptr -> Int32 in
                ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
                }
            }
            guard rc == 0 else { continue } // not ours to inspect

            let length = proc_pidpath(pid, &pathBuffer, UInt32(pathBuffer.count))
            let path = length > 0 ? String(cString: pathBuffer) : ""
            let ticks = Double(info.ri_user_time) + Double(info.ri_system_time)
            result[pid] = Raw(cpuNanoseconds: ticks * ticksToNs, footprint: info.ri_phys_footprint, path: path)
        }
        return result
    }
}
