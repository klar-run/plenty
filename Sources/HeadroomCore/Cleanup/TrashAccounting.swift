import Foundation

/// Wording for a measured change in free space.
public enum MeasuredChange {
    /// Changes this small are other apps writing to disk while Headroom worked, not the cleanup.
    /// Showing "−66 KB" next to "Removed" reads as if cleaning used space.
    public static let noiseThreshold: Int64 = 10_000_000

    public static func text(_ delta: Int64) -> String {
        abs(delta) < noiseThreshold ? "no change" : Bytes.signed(delta)
    }
}

extension CleanSession {
    /// Items whose copy in the Trash is gone (the Trash was emptied, in Finder or by Headroom)
    /// can't be restored any more. Marks them purged and returns how many changed.
    @discardableResult
    public mutating func markMissingAsPurged(now: Date = Date(),
                                             exists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }) -> Int {
        var changed = 0
        for i in items.indices where items[i].isRestorable {
            if let path = items[i].trashedPath, !exists(path) {
                items[i].purgedAt = now
                changed += 1
            }
        }
        return changed
    }
}
