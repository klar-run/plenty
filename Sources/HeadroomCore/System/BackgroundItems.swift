import Darwin
import Foundation

/// A launchd job definition (launch agent or daemon).
public struct LaunchItem: Identifiable, Sendable, Hashable {
    public enum Scope: String, Sendable {
        case userAgent, globalAgent, daemon
    }

    public var id: String { url.path }
    public let url: URL
    public let label: String
    public let program: String?
    public let scope: Scope
    /// The plist can be read, but the program it starts no longer exists.
    public let isBroken: Bool
    /// The plist itself can't be parsed.
    public let isUnreadable: Bool

    public var needsAttention: Bool { isBroken || isUnreadable }
}

public enum BackgroundItems {
    public static func directories(home: URL) -> [(URL, LaunchItem.Scope)] {
        [
            (home.appendingPathComponent("Library/LaunchAgents"), .userAgent),
            (URL(fileURLWithPath: "/Library/LaunchAgents"), .globalAgent),
            (URL(fileURLWithPath: "/Library/LaunchDaemons"), .daemon),
        ]
    }

    public static func scan(home: URL = URL(fileURLWithPath: NSHomeDirectory())) -> [LaunchItem] {
        directories(home: home).flatMap { dir, scope -> [LaunchItem] in
            let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
            return files.filter { $0.pathExtension == "plist" }.compactMap { parse($0, scope: scope) }
        }
    }

    public static func parse(_ url: URL, scope: LaunchItem.Scope) -> LaunchItem? {
        guard let data = try? Data(contentsOf: url) else { return nil } // can't read: not our call
        let fallbackLabel = url.deletingPathExtension().lastPathComponent
        guard let dict = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any] else {
            return LaunchItem(url: url, label: fallbackLabel, program: nil, scope: scope, isBroken: false, isUnreadable: true)
        }
        let label = dict["Label"] as? String ?? fallbackLabel
        let program = dict["Program"] as? String ?? (dict["ProgramArguments"] as? [String])?.first
        let broken = program.map(isMissing(program:)) ?? false
        return LaunchItem(url: url, label: label, program: program, scope: scope, isBroken: broken, isUnreadable: false)
    }

    /// Only an absolute path that stat(2) reports as nonexistent counts as missing.
    /// Paths on external volumes and paths we lack permission to check are given the
    /// benefit of the doubt.
    static func isMissing(program: String) -> Bool {
        guard program.hasPrefix("/"), !program.hasPrefix("/Volumes/") else { return false }
        var info = stat()
        if stat(program, &info) == 0 { return false }
        return errno == ENOENT || errno == ENOTDIR
    }
}
