import Foundation

/// An app the user never wants Headroom to clean.
public struct ExcludedApp: Codable, Hashable, Sendable, Identifiable {
    public var id: String { bundleID }
    public let bundleID: String
    public let name: String
    public let path: String

    public init(bundleID: String, name: String, path: String) {
        self.bundleID = bundleID
        self.name = name
        self.path = path
    }
}

public enum AppExclusions {
    /// True when the item belongs to one of the excluded apps: by its resolved owner, or by a
    /// folder named after the app's bundle ID. Matching is dot-boundary aware, so excluding
    /// "com.google.Chrome" also covers "com.google.Chrome.helper" but not "com.google.ChromeX".
    public static func excludes(_ item: CleanupItem, bundleIDs: Set<String>) -> Bool {
        guard !bundleIDs.isEmpty else { return false }
        let names = [item.ownerBundleID, item.url.lastPathComponent].compactMap { $0 }
        return bundleIDs.contains { id in names.contains { Cleaner.owner($0, matchesRunning: id) } }
    }
}
