import AppKit
import Foundation

/// Finds cleanup candidates. Allow-list only: it looks at a fixed set of folders, offers
/// only their direct children, and never descends anywhere else to pick items.
public final class Scanner: @unchecked Sendable {
    public let rules: Rules
    public let home: URL
    private let pathGuard: PathGuard
    private let fm = FileManager.default
    private let ownBundleID = Bundle.main.bundleIdentifier ?? "ee.qtech.headroom"

    public init(rules: Rules = .builtIn, home: URL = URL(fileURLWithPath: NSHomeDirectory())) {
        self.rules = rules
        self.home = home
        self.pathGuard = PathGuard(rules: rules, home: home.path)
    }

    public static func root(for category: CategoryID, home: URL) -> URL {
        switch category {
        case .userCaches: home.appendingPathComponent("Library/Caches", isDirectory: true)
        case .userLogs: home.appendingPathComponent("Library/Logs", isDirectory: true)
        case .crashReports: home.appendingPathComponent("Library/Logs/DiagnosticReports", isDirectory: true)
        case .incompleteDownloads: home.appendingPathComponent("Downloads", isDirectory: true)
        case .brokenPreferences: home.appendingPathComponent("Library/Preferences", isDirectory: true)
        case .brokenLaunchAgents: home.appendingPathComponent("Library/LaunchAgents", isDirectory: true)
        case .trash: home.appendingPathComponent(".Trash", isDirectory: true)
        case .largeFiles: home
        }
    }

    public func scan(_ categories: [CategoryID] = CategoryID.cleanupCategories) async -> ScanResult {
        let start = Date()
        var candidates: [Candidate] = []
        var inaccessible: [InaccessibleArea] = []

        for category in categories {
            switch listCandidates(category) {
            case .success(let found): candidates += found
            case .failure(let area): inaccessible.append(area.area)
            }
        }

        let items = await size(candidates)
            .filter { $0.size > 0 || $0.category == .brokenPreferences || $0.category == .brokenLaunchAgents }

        return ScanResult(items: items, inaccessible: inaccessible, duration: Date().timeIntervalSince(start), date: Date())
    }

    // MARK: - Candidates

    struct Candidate: Sendable {
        let url: URL
        let category: CategoryID
        let name: String
        let detail: String?
        let owner: String?
        let ownerAppPath: String?
        let modified: Date?
        let cost: String
    }

    struct AreaError: Error { let area: InaccessibleArea }

    private func listCandidates(_ category: CategoryID) -> Result<[Candidate], AreaError> {
        guard category != .largeFiles else { return .success([]) } // see LargeFileScanner
        let root = Scanner.root(for: category, home: home)
        guard fm.fileExists(atPath: root.path) else { return .success([]) }

        let children: [URL]
        do {
            children = try fm.contentsOfDirectory(
                at: root, includingPropertiesForKeys: [.contentModificationDateKey, .isDirectoryKey], options: [])
        } catch {
            let fda = category == .trash
            return .failure(AreaError(area: InaccessibleArea(
                category: category,
                path: root.path,
                reason: fda ? "Needs Full Disk Access" : "macOS denied access",
                needsFullDiskAccess: fda)))
        }

        let now = Date()
        var result: [Candidate] = []

        for url in children {
            let name = url.lastPathComponent
            guard pathGuard.validate(url, allowedRoot: root) == nil else { continue }
            let modified = modificationDate(url)

            switch category {
            case .userCaches:
                guard !isExcluded(name, by: rules.cacheExclusions), name != ownBundleID else { continue }
                result.append(candidate(url, category, name: name, modified: modified))

            case .userLogs:
                guard !isExcluded(name, by: rules.logExclusions), name != ownBundleID else { continue }
                result.append(candidate(url, category, name: name, modified: modified))

            case .crashReports:
                guard !isDirectory(url), let modified,
                      now.timeIntervalSince(modified) > Double(rules.crashReportMaxAgeDays) * 86_400 else { continue }
                result.append(Candidate(url: url, category: category, name: name,
                                        detail: modified.formatted(date: .abbreviated, time: .omitted),
                                        owner: nil, ownerAppPath: nil, modified: modified, cost: category.info.cost))

            case .incompleteDownloads:
                let ext = url.pathExtension.lowercased()
                guard rules.incompleteDownloadExtensions.contains(ext), let modified,
                      now.timeIntervalSince(modified) > Double(rules.incompleteDownloadMinAgeHours) * 3_600 else { continue }
                result.append(Candidate(url: url, category: category, name: name,
                                        detail: "Stopped " + modified.formatted(.relative(presentation: .named)),
                                        owner: nil, ownerAppPath: nil, modified: modified, cost: category.info.cost))

            case .brokenPreferences:
                guard name.hasSuffix(".plist"), !name.hasPrefix("com.apple."), !isDirectory(url), let modified,
                      now.timeIntervalSince(modified) > Double(rules.preferencesMinAgeMinutes) * 60,
                      let data = try? Data(contentsOf: url) else { continue } // unreadable ≠ damaged
                // Preferences are always a dictionary. Anything else (truncated XML, garbage that
                // happens to parse as an old-style string plist) is damaged.
                let parsed = try? PropertyListSerialization.propertyList(from: data, format: nil)
                guard !(parsed is [String: Any]) else { continue }
                let bundleID = String(name.dropLast(".plist".count))
                let owner = resolveOwner(bundleID)
                result.append(Candidate(url: url, category: category, name: owner.displayName ?? bundleID,
                                        detail: data.isEmpty ? "Empty file" : "Can't be read",
                                        owner: owner.id, ownerAppPath: owner.appPath, modified: modified,
                                        cost: category.info.cost))

            case .brokenLaunchAgents:
                guard name.hasSuffix(".plist"),
                      let item = BackgroundItems.parse(url, scope: .userAgent), item.needsAttention else { continue }
                let detail = item.isUnreadable ? "File can't be read" : "Starts \(item.program ?? "a program"), which no longer exists"
                result.append(Candidate(url: url, category: category, name: item.label, detail: detail,
                                        owner: nil, ownerAppPath: nil, modified: modified, cost: category.info.cost))

            case .largeFiles:
                continue

            case .trash:
                guard name != ".DS_Store", name != ".localized" else { continue }
                result.append(Candidate(url: url, category: category, name: name, detail: nil,
                                        owner: nil, ownerAppPath: nil, modified: modified, cost: category.info.cost))
            }
        }
        return .success(result)
    }

    private func candidate(_ url: URL, _ category: CategoryID, name: String, modified: Date?) -> Candidate {
        let owner = resolveOwner(name)
        let cost = owner.id.flatMap(costFor) ?? category.info.cost
        let display = owner.displayName ?? name
        return Candidate(url: url, category: category, name: display,
                         detail: display == name ? nil : name,
                         owner: owner.id, ownerAppPath: owner.appPath, modified: modified, cost: cost)
    }

    private func costFor(_ bundleID: String) -> String? {
        if let exact = rules.appCosts[bundleID] { return exact }
        return rules.appCosts.first { Cleaner.owner(bundleID, matchesRunning: $0.key) }?.value
    }

    // MARK: - Owners

    struct Owner { let id: String?; let appPath: String?; let displayName: String? }

    private var ownerCache: [String: Owner] = [:]
    private let ownerLock = NSLock()

    /// Works out which app a folder belongs to: alias table, then bundle-ID-shaped names
    /// (trimming suffixes like ".ShipIt"), then an app with the same name in /Applications.
    func resolveOwner(_ name: String) -> Owner {
        ownerLock.lock()
        if let cached = ownerCache[name] { ownerLock.unlock(); return cached }
        ownerLock.unlock()

        var id = rules.appAliases[name]
        var appPath: String?

        if id == nil, looksLikeBundleID(name) { id = name }
        if id == nil {
            for dir in ["/Applications", home.appendingPathComponent("Applications").path] {
                let candidate = "\(dir)/\(name).app"
                if fm.fileExists(atPath: candidate) {
                    appPath = candidate
                    id = Bundle(path: candidate)?.bundleIdentifier
                    break
                }
            }
        }
        if let base = id, appPath == nil {
            var parts = base.split(separator: ".").map(String.init)
            while parts.count >= 2, appPath == nil {
                appPath = NSWorkspace.shared.urlForApplication(withBundleIdentifier: parts.joined(separator: "."))?.path
                parts.removeLast()
            }
        }

        let displayName = appPath.map { URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent }
        let owner = Owner(id: id, appPath: appPath, displayName: displayName)
        ownerLock.lock(); ownerCache[name] = owner; ownerLock.unlock()
        return owner
    }

    private func looksLikeBundleID(_ name: String) -> Bool {
        guard !name.contains(" ") else { return false }
        let parts = name.split(separator: ".")
        return parts.count >= 2 && parts.allSatisfy { !$0.isEmpty }
    }

    // MARK: - Helpers

    private func isExcluded(_ name: String, by patterns: [String]) -> Bool {
        patterns.contains { fnmatch($0, name, FNM_CASEFOLD) == 0 }
    }

    private func modificationDate(_ url: URL) -> Date? {
        (try? fm.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }

    private func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
    }

    /// Sizes candidates in parallel, one task per item, at most one per CPU core.
    private func size(_ candidates: [Candidate]) async -> [CleanupItem] {
        await withTaskGroup(of: CleanupItem.self) { group in
            var iterator = candidates.makeIterator()
            let width = max(2, ProcessInfo.processInfo.activeProcessorCount)
            for _ in 0..<width {
                guard let next = iterator.next() else { break }
                group.addTask { Scanner.makeItem(next) }
            }
            var items: [CleanupItem] = []
            items.reserveCapacity(candidates.count)
            while let item = await group.next() {
                items.append(item)
                if let next = iterator.next() { group.addTask { Scanner.makeItem(next) } }
            }
            return items
        }
    }

    private static func makeItem(_ c: Candidate) -> CleanupItem {
        CleanupItem(url: c.url, category: c.category, name: c.name, detail: c.detail,
                    ownerBundleID: c.owner, ownerAppPath: c.ownerAppPath,
                    size: SizeCalculator.allocatedSize(of: c.url), modified: c.modified, cost: c.cost)
    }
}
