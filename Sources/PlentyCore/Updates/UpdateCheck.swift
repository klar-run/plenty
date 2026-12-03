import Foundation

/// A release version such as "0.3.0" or "v1.2". Compared part by part, numerically, so
/// 0.10.0 is newer than 0.9.0. Anything after a "-" or "+" (0.3.0-beta) is ignored.
public struct AppVersion: Comparable, CustomStringConvertible, Sendable {
    public let parts: [Int]

    public init?(_ string: String) {
        var text = string.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.first == "v" || text.first == "V" { text.removeFirst() }
        if let cut = text.firstIndex(where: { $0 == "-" || $0 == "+" }) { text = String(text[..<cut]) }
        let parts = text.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard !parts.isEmpty, parts.allSatisfy({ $0 != nil }) else { return nil }
        self.parts = parts.compactMap { $0 }
    }

    public var description: String { parts.map(String.init).joined(separator: ".") }

    public static func < (a: AppVersion, b: AppVersion) -> Bool {
        for i in 0..<max(a.parts.count, b.parts.count) {
            let x = i < a.parts.count ? a.parts[i] : 0
            let y = i < b.parts.count ? b.parts[i] : 0
            if x != y { return x < y }
        }
        return false
    }

    public static func == (a: AppVersion, b: AppVersion) -> Bool { !(a < b) && !(b < a) }
}

/// The newest published release.
public struct Release: Equatable, Sendable {
    public let version: String
    public let title: String
    /// The release notes, in Markdown.
    public let notes: String
    public let published: Date?
    /// The disk image itself, so Download starts the download at once.
    public let downloadURL: URL
    /// The release's page on GitHub.
    public let pageURL: URL

    public init(version: String, title: String, notes: String, published: Date?, downloadURL: URL, pageURL: URL) {
        self.version = version
        self.title = title
        self.notes = notes
        self.published = published
        self.downloadURL = downloadURL
        self.pageURL = pageURL
    }
}

public enum UpdateCheckError: Error, LocalizedError, Equatable {
    case offline
    case server(Int)
    case unreadable

    public var errorDescription: String? {
        switch self {
        case .offline: "Plenty couldn't reach GitHub. Check your internet connection and try again."
        case .server(let code): "GitHub answered with an error (\(code)). Try again later."
        case .unreadable: "GitHub's answer couldn't be read. Try again later."
        }
    }
}

/// Asks GitHub for the newest release of Plenty.
///
/// The request carries no information about the person or the Mac: no identifier, no cookies,
/// no analytics. GitHub sees an IP address and "Plenty/<version>", as with any download.
public enum UpdateCheck {
    public static let repository = "klar-run/plenty"
    public static let feedURL = URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!
    public static let latestDownloadURL = URL(string: "https://github.com/\(repository)/releases/latest/download/Plenty.dmg")!
    public static let releasesURL = URL(string: "https://github.com/\(repository)/releases")!

    public static func fetchLatest(currentVersion: String, session: URLSession? = nil) async throws -> Release {
        var request = URLRequest(url: feedURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Plenty/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        let session = session ?? URLSession(configuration: .ephemeral)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw UpdateCheckError.offline
        }
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw UpdateCheckError.server(http.statusCode)
        }
        return try parse(data)
    }

    /// Reads GitHub's "latest release" answer.
    public static func parse(_ data: Data) throws -> Release {
        struct Asset: Decodable {
            let name: String
            let browser_download_url: URL
        }
        struct Payload: Decodable {
            let tag_name: String
            let name: String?
            let body: String?
            let html_url: URL
            let published_at: String?
            let draft: Bool?
            let prerelease: Bool?
            let assets: [Asset]?
        }
        guard let payload = try? JSONDecoder().decode(Payload.self, from: data),
              payload.draft != true, payload.prerelease != true,
              let version = AppVersion(payload.tag_name) else {
            throw UpdateCheckError.unreadable
        }
        let dmg = payload.assets?.first { $0.name == "Plenty.dmg" }
            ?? payload.assets?.first { $0.name.hasSuffix(".dmg") }
        let title = payload.name.flatMap { $0.isEmpty ? nil : $0 } ?? "Plenty \(version)"
        return Release(version: version.description,
                       title: title,
                       notes: payload.body ?? "",
                       published: payload.published_at.flatMap { ISO8601DateFormatter().date(from: $0) },
                       downloadURL: dmg?.browser_download_url ?? latestDownloadURL,
                       pageURL: payload.html_url)
    }

    /// Whether `release` is newer than the running version. A development build ("dev") never
    /// asks to be updated.
    public static func isNewer(_ release: Release, than current: String) -> Bool {
        guard let new = AppVersion(release.version), let old = AppVersion(current) else { return false }
        return new > old
    }
}

/// How often Plenty looks for a new version on its own.
public enum UpdateFrequency: String, CaseIterable, Sendable {
    case daily, weekly, never

    public var interval: TimeInterval? {
        switch self {
        case .daily: 24 * 60 * 60
        case .weekly: 7 * 24 * 60 * 60
        case .never: nil
        }
    }

    public var label: String {
        switch self {
        case .daily: "Every day"
        case .weekly: "Every week"
        case .never: "Never"
        }
    }

    /// Whether an automatic check is due. A clock set backwards counts as due, so a wrong
    /// date can't stop checks for good.
    public func isDue(lastCheck: Date?, now: Date = Date()) -> Bool {
        guard let interval else { return false }
        guard let lastCheck else { return true }
        let elapsed = now.timeIntervalSince(lastCheck)
        return elapsed >= interval || elapsed < 0
    }
}
