import Foundation

public enum SizeCalculator {
    static let keys: [URLResourceKey] = [
        .isDirectoryKey, .isSymbolicLinkKey,
        .totalFileAllocatedSizeKey, .fileAllocatedSizeKey,
        .linkCountKey, .fileResourceIdentifierKey,
    ]

    /// Bytes actually allocated on disk. Symlinks count as zero (we never follow them),
    /// and a hard-linked file is counted once.
    ///
    /// This is still an upper bound on what deleting frees: APFS clones and local
    /// snapshots can share blocks. That's why results report the measured change in
    /// available space, not this number.
    public static func allocatedSize(of url: URL) -> Int64 {
        let keySet = Set(keys)
        guard let values = try? url.resourceValues(forKeys: keySet) else { return 0 }
        if values.isSymbolicLink == true { return 0 }
        if values.isDirectory != true {
            return Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0)
        }

        guard let enumerator = FileManager.default.enumerator(
            at: url, includingPropertiesForKeys: keys, options: [], errorHandler: { _, _ in true }
        ) else { return 0 }

        var total: Int64 = 0
        var seenHardLinks = Set<AnyHashable>()
        for case let file as URL in enumerator {
            guard let v = try? file.resourceValues(forKeys: keySet) else { continue }
            if v.isSymbolicLink == true || v.isDirectory == true { continue }
            if let links = v.linkCount, links > 1, let identity = v.fileResourceIdentifier as? NSObject {
                guard seenHardLinks.insert(AnyHashable(identity)).inserted else { continue }
            }
            total += Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
        }
        return total
    }
}
