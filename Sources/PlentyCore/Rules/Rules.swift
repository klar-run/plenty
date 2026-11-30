import Foundation

/// The remove-or-keep rulebook. Every scan and every delete is checked against it.
/// Shipped inside the signed app bundle (see `BuiltInRules`), so it is covered by the
/// app's code signature. Remote, separately signed updates are planned for M5.
public struct Rules: Decodable, Sendable {
    public struct Thresholds: Decodable, Sendable {
        /// Disk is "nearly full" below min(criticalFreeBytes, total × criticalFreeFraction).
        public var criticalFreeBytes: Int64
        public var criticalFreeFraction: Double
        /// Disk is "getting tight" below min(warningFreeBytes, total × warningFreeFraction).
        public var warningFreeBytes: Int64
        public var warningFreeFraction: Double
        /// A process group above this CPU % (100 = one full core) is flagged.
        public var hotCPUPercent: Double
    }

    public var version: Int
    /// Paths that can never be removed, whatever a category or the user says.
    public var denyPathPrefixes: [String]
    /// fnmatch globs on top-level folder names in ~/Library/Caches that are never offered.
    public var cacheExclusions: [String]
    /// fnmatch globs on top-level names in ~/Library/Logs that are never offered.
    public var logExclusions: [String]
    /// Folder names that aren't bundle IDs, mapped to the app that owns them.
    public var appAliases: [String: String]
    /// Plain-language cost of removing a specific app's data, by bundle ID.
    public var appCosts: [String: String]
    public var crashReportMaxAgeDays: Int
    public var incompleteDownloadExtensions: [String]
    public var incompleteDownloadMinAgeHours: Int
    public var preferencesMinAgeMinutes: Int
    public var thresholds: Thresholds

    public static let builtIn: Rules = {
        do {
            return try JSONDecoder().decode(Rules.self, from: Data(BuiltInRules.json.utf8))
        } catch {
            fatalError("Built-in rules are invalid: \(error)")
        }
    }()
}
