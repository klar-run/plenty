import Foundation

/// Every clean session, stored locally as JSON. Nothing here ever leaves the Mac.
public final class HistoryStore: @unchecked Sendable {
    public let url: URL
    private let maxSessions = 200

    public init(directory: URL? = nil) {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let base = directory ?? support.appendingPathComponent("Plenty", isDirectory: true)
        url = base.appendingPathComponent("history.json")
        if directory == nil {
            Self.moveHistory(from: support.appendingPathComponent("Headroom/history.json"), to: url)
        }
    }

    /// Plenty was called Headroom before 0.2. Brings its history along, once.
    static func moveHistory(from old: URL, to new: URL) {
        let fm = FileManager.default
        guard fm.fileExists(atPath: old.path), !fm.fileExists(atPath: new.path) else { return }
        try? fm.createDirectory(at: new.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? fm.moveItem(at: old, to: new)
    }

    public func load() -> [CleanSession] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([CleanSession].self, from: data)) ?? []
    }

    public func save(_ sessions: [CleanSession]) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(Array(sessions.suffix(maxSessions))).write(to: url, options: .atomic)
    }
}
