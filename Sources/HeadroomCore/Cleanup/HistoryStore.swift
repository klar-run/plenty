import Foundation

/// Every clean session, stored locally as JSON. Nothing here ever leaves the Mac.
public final class HistoryStore: @unchecked Sendable {
    public let url: URL
    private let maxSessions = 200

    public init(directory: URL? = nil) {
        let base = directory ?? FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Headroom", isDirectory: true)
        url = base.appendingPathComponent("history.json")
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
