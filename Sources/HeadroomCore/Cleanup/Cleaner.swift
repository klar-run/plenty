import Foundation

/// Removes, restores and purges items. Every item is re-checked right before it's
/// touched, because the file system may have changed since the scan.
public final class Cleaner: @unchecked Sendable {
    public enum CleanerError: LocalizedError {
        case notRestorable
        case missingFromTrash
        case destinationExists
        case blocked(PathGuard.Violation)
        case notInTrash

        public var errorDescription: String? {
            switch self {
            case .notRestorable: "This item was deleted permanently, so it can't be restored."
            case .missingFromTrash: "The item is no longer in the Trash. It may have been emptied."
            case .destinationExists: "The app has already recreated this item. The old copy is still in the Trash."
            case .blocked(let violation): "Blocked by safety rules (\(violation))."
            case .notInTrash: "Only items in the Trash can be deleted from History."
            }
        }
    }

    public let home: URL
    private let pathGuard: PathGuard
    private let largeFileGuard: LargeFileGuard
    private let fm = FileManager.default

    public init(rules: Rules = .builtIn, home: URL = URL(fileURLWithPath: NSHomeDirectory())) {
        self.home = home
        self.pathGuard = PathGuard(rules: rules, home: home.path)
        self.largeFileGuard = LargeFileGuard(home: home.path)
    }

    /// Bundle IDs match when they're equal or one is a dot-boundary prefix of the other:
    /// "com.microsoft.VSCode.ShipIt" belongs to "com.microsoft.VSCode", and the alias
    /// "com.jetbrains" covers every JetBrains IDE.
    public static func owner(_ owner: String, matchesRunning running: String) -> Bool {
        let o = owner.lowercased(), r = running.lowercased()
        return o == r || o.hasPrefix(r + ".") || r.hasPrefix(o + ".")
    }

    /// - Parameter openApps: bundle IDs of apps that are running. Their files are skipped.
    public func clean(_ items: [CleanupItem], mode: DeletionMode, openApps: Set<String>) -> CleanOutcome {
        let before = DiskInfo.snapshot(for: home)?.available
        var removed: [RemovedItem] = []
        var skipped: [SkippedItem] = []

        for item in items {
            if let reason = preflight(item, openApps: openApps) {
                skipped.append(SkippedItem(name: item.name, path: item.url.path, reason: reason))
                continue
            }
            do {
                if mode == .deletePermanently || item.category.info.isPermanent {
                    try fm.removeItem(at: item.url)
                    removed.append(record(item, trashedPath: nil))
                } else {
                    var resulting: NSURL?
                    try fm.trashItem(at: item.url, resultingItemURL: &resulting)
                    removed.append(record(item, trashedPath: (resulting as URL?)?.path))
                }
            } catch {
                skipped.append(SkippedItem(name: item.name, path: item.url.path, reason: error.localizedDescription))
            }
        }

        // Give APFS a moment to update its free-space accounting before measuring.
        Thread.sleep(forTimeInterval: 0.6)
        let after = DiskInfo.snapshot(for: home)?.available

        let session = CleanSession(id: UUID(), date: Date(), mode: mode, items: removed,
                                   availableBefore: before, availableAfter: after, skippedCount: skipped.count)
        return CleanOutcome(session: session, skipped: skipped)
    }

    /// Delete-time checks (PRD §7.3). Returns a reason to skip, or nil to proceed.
    func preflight(_ item: CleanupItem, openApps: Set<String>) -> String? {
        if item.category == .largeFiles {
            if let violation = largeFileGuard.validate(item.url) {
                return "Blocked by safety rules (\(violation))."
            }
        } else if let violation = pathGuard.validate(item.url, allowedRoot: Scanner.root(for: item.category, home: home)) {
            return "Blocked by safety rules (\(violation))."
        }
        // attributesOfItem uses lstat, so a symlink is checked as itself.
        guard let attributes = try? fm.attributesOfItem(atPath: item.url.path) else {
            return "No longer there."
        }
        if item.category != .trash,
           let scanned = item.modified,
           let current = attributes[.modificationDate] as? Date,
           abs(current.timeIntervalSince(scanned)) > 1 {
            return "Changed since the scan. Scan again to include it."
        }
        if let owner = item.ownerBundleID, openApps.contains(where: { Cleaner.owner(owner, matchesRunning: $0) }) {
            return "\(item.name) is open."
        }
        return nil
    }

    private func record(_ item: CleanupItem, trashedPath: String?) -> RemovedItem {
        RemovedItem(id: UUID(), name: item.name, category: item.category, originalPath: item.url.path,
                    trashedPath: trashedPath, size: item.size)
    }

    // MARK: - Undo

    /// Moves an item from the Trash back where it was. Only into the category's own
    /// folder, so an edited history file can't be used to place files elsewhere.
    public func restore(_ item: RemovedItem) throws {
        guard item.isRestorable, let trashedPath = item.trashedPath else { throw CleanerError.notRestorable }
        let source = URL(fileURLWithPath: trashedPath)
        let destination = URL(fileURLWithPath: item.originalPath)

        if item.category == .largeFiles {
            if largeFileGuard.validate(destination, mustExist: false) != nil {
                throw CleanerError.blocked(.denied)
            }
        } else if let violation = pathGuard.validate(destination, allowedRoot: Scanner.root(for: item.category, home: home)) {
            throw CleanerError.blocked(violation)
        }
        guard (try? fm.attributesOfItem(atPath: source.path)) != nil else { throw CleanerError.missingFromTrash }
        guard (try? fm.attributesOfItem(atPath: destination.path)) == nil else { throw CleanerError.destinationExists }
        try fm.moveItem(at: source, to: destination)
    }

    /// Permanently deletes an item that Headroom moved to the Trash.
    public func purge(_ item: RemovedItem) throws {
        guard item.isRestorable, let trashedPath = item.trashedPath else { throw CleanerError.notRestorable }
        guard isInsideTrash(trashedPath) else { throw CleanerError.notInTrash }
        guard (try? fm.attributesOfItem(atPath: trashedPath)) != nil else { throw CleanerError.missingFromTrash }
        try fm.removeItem(atPath: trashedPath)
    }

    func isInsideTrash(_ path: String) -> Bool {
        let trash = PathGuard.canonical(Scanner.root(for: .trash, home: home).path).lowercased()
        let p = PathGuard.canonical((path as NSString).deletingLastPathComponent).lowercased()
        return p == trash || p.hasPrefix(trash + "/") || p.contains("/.trashes/")
    }
}
