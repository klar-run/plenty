import Foundation

public enum Severity: Int, Comparable, Sendable {
    case ok = 0, info = 1, warning = 2, critical = 3
    public static func < (a: Severity, b: Severity) -> Bool { a.rawValue < b.rawValue }
}

public enum FindingAction: Sendable, Equatable {
    case reviewCleanup
    case freeMemory
    case grantFullDiskAccess
}

/// One conclusion plus the measurement it rests on. There is no score. Each finding
/// cites numbers the user can check in Finder or Activity Monitor.
public struct Finding: Identifiable, Sendable, Equatable {
    public let id: String
    public let severity: Severity
    public let symbol: String
    public let title: String
    public let evidence: String
    public let action: FindingAction?
}

public struct DiagnosisInput: Sendable {
    public var disk: DiskSnapshot?
    public var memory: MemorySnapshot?
    public var processes: [ProcessGroupUsage]
    public var launchItems: [LaunchItem]
    public var reclaimableBytes: Int64?

    public init(disk: DiskSnapshot?, memory: MemorySnapshot?, processes: [ProcessGroupUsage],
                launchItems: [LaunchItem], reclaimableBytes: Int64?) {
        self.disk = disk
        self.memory = memory
        self.processes = processes
        self.launchItems = launchItems
        self.reclaimableBytes = reclaimableBytes
    }
}

public enum Diagnoser {
    public static func criticalLimit(_ disk: DiskSnapshot, _ t: Rules.Thresholds) -> Int64 {
        min(t.criticalFreeBytes, Int64(Double(disk.total) * t.criticalFreeFraction))
    }

    public static func warningLimit(_ disk: DiskSnapshot, _ t: Rules.Thresholds) -> Int64 {
        min(t.warningFreeBytes, Int64(Double(disk.total) * t.warningFreeFraction))
    }

    public static func diagnose(_ input: DiagnosisInput, thresholds t: Rules.Thresholds) -> [Finding] {
        var findings: [Finding] = []
        var diskIsTight = false

        // Disk
        if let disk = input.disk {
            let available = Bytes.format(disk.available)
            if disk.available < criticalLimit(disk, t) {
                diskIsTight = true
                findings.append(Finding(
                    id: "disk", severity: .critical, symbol: "internaldrive",
                    title: "Your disk is nearly full",
                    evidence: "Only \(available) available of \(Bytes.format(disk.total)). macOS needs free space for swap, updates and snapshots, so a nearly full disk does slow a Mac down.",
                    action: .reviewCleanup))
            } else if disk.available < warningLimit(disk, t) {
                diskIsTight = true
                findings.append(Finding(
                    id: "disk", severity: .warning, symbol: "internaldrive",
                    title: "Disk space is getting tight",
                    evidence: "\(available) available. That isn't slowing things down yet, but it will below about \(Bytes.format(criticalLimit(disk, t))).",
                    action: .reviewCleanup))
            }
        }

        // Memory
        if let memory = input.memory, memory.pressure == .critical || memory.pressure == .warning {
            let top = input.processes.sorted { $0.memoryBytes > $1.memoryBytes }.prefix(2)
                .map { "\($0.name) (\(Bytes.format($0.memoryBytes)))" }
                .joined(separator: " and ")
            let swap = memory.swapUsed > 0 ? " and is using \(Bytes.format(memory.swapUsed)) of swap" : ""
            let users = top.isEmpty ? "" : " The biggest users are \(top). Quitting one of them will help more than any cleanup."
            findings.append(Finding(
                id: "memory",
                severity: memory.pressure == .critical ? .critical : .warning,
                symbol: "memorychip",
                title: memory.pressure == .critical ? "Memory pressure is high" : "Memory pressure is elevated",
                evidence: "macOS is compressing memory\(swap).\(users)",
                action: .freeMemory))
        }

        // CPU
        for process in input.processes.filter({ $0.cpuPercent >= t.hotCPUPercent })
            .sorted(by: { $0.cpuPercent > $1.cpuPercent }).prefix(2) {
            findings.append(Finding(
                id: "cpu-\(process.id)", severity: .warning, symbol: "cpu",
                title: "\(process.name) is using \(Int(process.cpuPercent.rounded()))% CPU",
                evidence: "Measured over the last 2 seconds (100% is one full core). If it stays this high while you're not using it, quit it.",
                action: nil))
        }

        // Background items
        let broken = input.launchItems.filter(\.needsAttention)
        if !broken.isEmpty {
            let userLevel = broken.filter { $0.scope == .userAgent }.count
            findings.append(Finding(
                id: "launch", severity: .info, symbol: "bolt.slash",
                title: broken.count == 1 ? "1 broken background item" : "\(broken.count) broken background items",
                evidence: "They start programs that are no longer installed, so they can't run. macOS still tries to load them at login."
                    + (userLevel > 0 ? " Cleanup can remove the \(userLevel) in your account." : ""),
                action: userLevel > 0 ? .reviewCleanup : nil))
        }

        // The honest default
        if !findings.contains(where: { $0.severity >= .warning }) {
            var parts: [String] = []
            if let disk = input.disk { parts.append("the disk has \(Bytes.format(disk.available)) available") }
            if let memory = input.memory, memory.pressure == .normal { parts.append("memory pressure is normal") }
            if !input.processes.isEmpty { parts.append("no app is using unusual CPU") }
            findings.insert(Finding(
                id: "ok", severity: .ok, symbol: "checkmark.circle",
                title: "Nothing is slowing this Mac down",
                evidence: parts.isEmpty ? "No problems found." : sentence(parts),
                action: nil), at: 0)
        }

        if let reclaimable = input.reclaimableBytes, reclaimable > 0, !diskIsTight {
            findings.append(Finding(
                id: "reclaim", severity: .info, symbol: "internaldrive",
                title: "Cleanup can free \(Bytes.format(reclaimable))",
                evidence: "That's disk space only. With this much free space, it won't make your Mac faster.",
                action: .reviewCleanup))
        }

        // The verdict comes first; when nothing is wrong, that's the "ok" finding.
        let verdict = findings.filter { $0.severity == .ok }
        return verdict + findings.filter { $0.severity != .ok }.sorted { $0.severity > $1.severity }
    }

    static func sentence(_ parts: [String]) -> String {
        let joined: String
        switch parts.count {
        case 1: joined = parts[0]
        case 2: joined = "\(parts[0]) and \(parts[1])"
        default: joined = parts.dropLast().joined(separator: ", ") + ", and " + parts.last!
        }
        return joined.prefix(1).uppercased() + joined.dropFirst() + "."
    }
}
