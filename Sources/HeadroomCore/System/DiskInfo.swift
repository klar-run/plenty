import Foundation

public struct DiskSnapshot: Sendable, Equatable {
    public let total: Int64
    /// What Finder calls "available": free space plus purgeable space macOS can reclaim.
    public let available: Int64
    /// Strictly free blocks, excluding purgeable space.
    public let strictlyFree: Int64

    public init(total: Int64, available: Int64, strictlyFree: Int64) {
        self.total = total
        self.available = available
        self.strictlyFree = strictlyFree
    }

    public var usedFraction: Double {
        total > 0 ? min(1, max(0, 1 - Double(available) / Double(total))) : 0
    }
}

public enum DiskInfo {
    public static func snapshot(for url: URL = URL(fileURLWithPath: NSHomeDirectory())) -> DiskSnapshot? {
        var fresh = url
        fresh.removeAllCachedResourceValues()
        let keys: Set<URLResourceKey> = [
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeAvailableCapacityKey,
        ]
        guard let values = try? fresh.resourceValues(forKeys: keys),
              let total = values.volumeTotalCapacity else { return nil }
        let strict = Int64(values.volumeAvailableCapacity ?? 0)
        return DiskSnapshot(
            total: Int64(total),
            available: values.volumeAvailableCapacityForImportantUsage ?? strict,
            strictlyFree: strict
        )
    }
}

public enum Bytes {
    /// Decimal units, same as Finder ("12.4 GB").
    public static func format(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    public static func format(_ bytes: UInt64) -> String {
        format(Int64(clamping: bytes))
    }

    /// "+3.1 GB" / "−200 MB"
    public static func signed(_ bytes: Int64) -> String {
        bytes >= 0 ? "+" + format(bytes) : "−" + format(-bytes)
    }
}
