import Foundation

public enum CategoryID: String, Codable, CaseIterable, Sendable, Identifiable {
    case userCaches
    case userLogs
    case crashReports
    case incompleteDownloads
    case brokenPreferences
    case brokenLaunchAgents
    case trash
    /// Your own big files. Never part of an automatic cleanup; chosen one by one.
    case largeFiles

    public var id: String { rawValue }

    /// The categories an automatic cleanup scan covers.
    public static let cleanupCategories: [CategoryID] = allCases.filter { $0 != .largeFiles }
}

public struct CategoryInfo: Sendable {
    public let title: String
    public let summary: String
    public let symbol: String
    /// What the user loses by removing items in this category, in plain words.
    public let cost: String
    /// Removal can't go through the Trash (emptying the Trash itself).
    public let isPermanent: Bool
    public let preselected: Bool
}

extension CategoryID {
    public var info: CategoryInfo {
        switch self {
        case .userCaches:
            CategoryInfo(
                title: "App caches",
                summary: "Temporary data apps keep so they load faster. Apps rebuild it when needed.",
                symbol: "shippingbox",
                cost: "The app may be a little slower the first time it needs this data again.",
                isPermanent: false, preselected: true)
        case .userLogs:
            CategoryInfo(
                title: "App logs",
                summary: "Diagnostic text files written by apps.",
                symbol: "doc.text",
                cost: "None. Apps start new logs.",
                isPermanent: false, preselected: true)
        case .crashReports:
            CategoryInfo(
                title: "Old crash reports",
                summary: "Reports from past app crashes.",
                symbol: "exclamationmark.triangle",
                cost: "None, unless you're still debugging that crash.",
                isPermanent: false, preselected: true)
        case .incompleteDownloads:
            CategoryInfo(
                title: "Incomplete downloads",
                summary: "Downloads in your Downloads folder that stopped more than a day ago.",
                symbol: "arrow.down.circle",
                cost: "You'd need to start the download again.",
                isPermanent: false, preselected: true)
        case .brokenPreferences:
            CategoryInfo(
                title: "Damaged settings files",
                summary: "Preference files that can't be read. The app recreates them with defaults.",
                symbol: "gearshape",
                cost: "That app's settings return to defaults. They were already unreadable.",
                isPermanent: false, preselected: true)
        case .brokenLaunchAgents:
            CategoryInfo(
                title: "Broken background items",
                summary: "Launch agents that start programs which no longer exist.",
                symbol: "bolt.slash",
                cost: "None. They can't run anyway.",
                isPermanent: false, preselected: true)
        case .trash:
            CategoryInfo(
                title: "Trash",
                summary: "Files you've already deleted.",
                symbol: "trash",
                cost: "Permanent. Emptying the Trash can't be undone.",
                isPermanent: true, preselected: false)
        case .largeFiles:
            CategoryInfo(
                title: "Large files",
                summary: "Your own big files, chosen one by one.",
                symbol: "doc",
                cost: "The file itself. Check before you remove it.",
                isPermanent: false, preselected: false)
        }
    }

    public func summary(crashReportDays: Int) -> String {
        self == .crashReports ? "Reports from app crashes more than \(crashReportDays) days ago." : info.summary
    }
}

public struct CleanupItem: Identifiable, Hashable, Sendable {
    public var id: String { url.path }
    public let url: URL
    public let category: CategoryID
    public let name: String
    public let detail: String?
    public let ownerBundleID: String?
    public let ownerAppPath: String?
    /// Allocated size on disk (hard links counted once).
    public let size: Int64
    /// Modification date at scan time, used to detect changes before deleting.
    public let modified: Date?
    public let cost: String

    public init(url: URL, category: CategoryID, name: String, detail: String?, ownerBundleID: String?,
                ownerAppPath: String?, size: Int64, modified: Date?, cost: String) {
        self.url = url
        self.category = category
        self.name = name
        self.detail = detail
        self.ownerBundleID = ownerBundleID
        self.ownerAppPath = ownerAppPath
        self.size = size
        self.modified = modified
        self.cost = cost
    }
}

public struct InaccessibleArea: Identifiable, Sendable, Hashable {
    public var id: String { path }
    public let category: CategoryID
    public let path: String
    public let reason: String
    public let needsFullDiskAccess: Bool
}

public struct ScanResult: Sendable {
    public var items: [CleanupItem]
    public let inaccessible: [InaccessibleArea]
    public let duration: TimeInterval
    public let date: Date

    public init(items: [CleanupItem], inaccessible: [InaccessibleArea], duration: TimeInterval, date: Date) {
        self.items = items
        self.inaccessible = inaccessible
        self.duration = duration
        self.date = date
    }

    public var totalBytes: Int64 { items.reduce(0) { $0 + $1.size } }

    public func items(in category: CategoryID) -> [CleanupItem] {
        items.filter { $0.category == category }.sorted { $0.size > $1.size }
    }
}

// MARK: - Cleaning and history

public enum DeletionMode: String, Codable, Sendable {
    case moveToTrash
    case deletePermanently
}

public struct RemovedItem: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public let name: String
    public let category: CategoryID
    public let originalPath: String
    /// Where the item ended up in the Trash. Nil when it was deleted permanently.
    public let trashedPath: String?
    public let size: Int64
    public var restoredAt: Date?
    public var purgedAt: Date?

    public var isRestorable: Bool { trashedPath != nil && restoredAt == nil && purgedAt == nil }

    public init(id: UUID = UUID(), name: String, category: CategoryID, originalPath: String, trashedPath: String?,
                size: Int64, restoredAt: Date? = nil, purgedAt: Date? = nil) {
        self.id = id
        self.name = name
        self.category = category
        self.originalPath = originalPath
        self.trashedPath = trashedPath
        self.size = size
        self.restoredAt = restoredAt
        self.purgedAt = purgedAt
    }
}

public struct SkippedItem: Hashable, Sendable, Identifiable {
    public var id: String { path }
    public let name: String
    public let path: String
    public let reason: String

    public init(name: String, path: String, reason: String) {
        self.name = name
        self.path = path
        self.reason = reason
    }
}

public struct CleanSession: Codable, Identifiable, Sendable, Hashable {
    public let id: UUID
    public let date: Date
    public let mode: DeletionMode
    public var items: [RemovedItem]
    public let availableBefore: Int64?
    public let availableAfter: Int64?
    public let skippedCount: Int

    public var removedBytes: Int64 { items.reduce(0) { $0 + $1.size } }
    public var bytesInTrash: Int64 { items.filter(\.isRestorable).reduce(0) { $0 + $1.size } }

    /// Change in the volume's available space, measured. Not the sum of file sizes.
    public var measuredFreed: Int64? {
        guard let availableBefore, let availableAfter else { return nil }
        return availableAfter - availableBefore
    }

    public init(id: UUID = UUID(), date: Date, mode: DeletionMode, items: [RemovedItem],
                availableBefore: Int64?, availableAfter: Int64?, skippedCount: Int) {
        self.id = id
        self.date = date
        self.mode = mode
        self.items = items
        self.availableBefore = availableBefore
        self.availableAfter = availableAfter
        self.skippedCount = skippedCount
    }
}

public struct CleanOutcome: Sendable, Identifiable {
    public var id: UUID { session.id }
    public let session: CleanSession
    public let skipped: [SkippedItem]

    public init(session: CleanSession, skipped: [SkippedItem]) {
        self.session = session
        self.skipped = skipped
    }
}
