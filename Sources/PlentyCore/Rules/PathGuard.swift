import Foundation

/// The last line of defence before anything is removed or restored.
///
/// An item is allowed only when it is a *direct child* of its category's root folder
/// (after resolving symlinks) and neither the root nor the item resolves into a denied
/// location. A symlink in a cache folder that points at ~/Documents is therefore refused.
public struct PathGuard: Sendable {
    public enum Violation: Error, Equatable, Sendable, CustomStringConvertible {
        case invalidName
        case rootMissing
        case notDirectChild
        case denied

        public var description: String {
            switch self {
            case .invalidName: "invalid name"
            case .rootMissing: "folder missing"
            case .notDirectChild: "outside the allowed folder"
            case .denied: "protected location"
            }
        }
    }

    public let home: String
    public let denyPrefixes: [String]

    public init(denyPathPrefixes: [String], home: String = NSHomeDirectory()) {
        let canonicalHome = PathGuard.canonical(home)
        self.home = canonicalHome
        self.denyPrefixes = denyPathPrefixes.map {
            PathGuard.canonical(PathGuard.expandTilde($0, home: canonicalHome)).lowercased()
        }
    }

    public init(rules: Rules, home: String = NSHomeDirectory()) {
        self.init(denyPathPrefixes: rules.denyPathPrefixes, home: home)
    }

    /// True when `path` (after resolving symlinks) is, or is inside, a denied location.
    /// Comparison is case-insensitive because APFS volumes usually are.
    public func isDenied(_ path: String) -> Bool {
        let p = PathGuard.canonical(path).lowercased()
        return denyPrefixes.contains { prefix in
            p == prefix || p.hasPrefix(prefix.hasSuffix("/") ? prefix : prefix + "/")
        }
    }

    public func validate(_ item: URL, allowedRoot: URL) -> Violation? {
        let name = item.lastPathComponent
        guard !name.isEmpty, name != ".", name != "..", name != "/", !name.contains("/") else {
            return .invalidName
        }
        let root = PathGuard.canonical(allowedRoot.path)
        guard FileManager.default.fileExists(atPath: root) else { return .rootMissing }

        let parent = PathGuard.canonical(item.deletingLastPathComponent().path)
        guard parent.lowercased() == root.lowercased() else { return .notDirectChild }

        // `isDenied` resolves the final component too, so a symlink into a protected
        // place is refused even though we would only trash the link itself.
        if isDenied(root) || isDenied(parent + "/" + name) { return .denied }
        return nil
    }

    static func expandTilde(_ path: String, home: String) -> String {
        if path == "~" { return home }
        if path.hasPrefix("~/") { return home + path.dropFirst(1) }
        return path
    }

    /// Resolves symlinks with realpath(3). Falls back to lexical standardisation for
    /// paths that don't exist yet.
    public static func canonical(_ path: String) -> String {
        if let resolved = realpath(path, nil) {
            defer { free(resolved) }
            return String(cString: resolved)
        }
        // For a missing leaf, resolve the parent so /var and /private/var still agree.
        let ns = path as NSString
        let parent = ns.deletingLastPathComponent
        if parent != path, !parent.isEmpty, let resolvedParent = realpath(parent, nil) {
            defer { free(resolvedParent) }
            return (String(cString: resolvedParent) as NSString)
                .appendingPathComponent(ns.lastPathComponent)
        }
        return ns.standardizingPath
    }
}
