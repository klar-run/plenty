import AppKit
import PlentyCore
import Observation
import SwiftUI

enum Route: Hashable {
    case overview, memory, cleanup, largeFiles, history
}

/// An app that's running, with its helper processes folded in.
struct OpenApp: Identifiable {
    let id: String          // path of the main .app bundle
    let name: String
    let icon: NSImage
    let bundleURL: URL
    let bundleIDs: Set<String>
    let processes: [NSRunningApplication]
    let mainIsRunning: Bool
}

struct LargeFileNotice: Identifiable {
    let id = UUID()
    let files: [LargeFile]
    let sessionID: UUID
    var message: String {
        let size = Bytes.format(files.reduce(0) { $0 + $1.size })
        return files.count == 1
            ? "Moved “\(files[0].name)” (\(size)) to the Trash."
            : "Moved \(files.count) files (\(size)) to the Trash."
    }
}

@MainActor
@Observable
final class AppModel {
    var route: Route? = .overview
    /// Sidebar visibility. Toggled with a SwiftUI animation (see toggleSidebar), because AppKit's
    /// own toggle snaps the page into place when the sidebar reopens.
    var columns = NavigationSplitViewVisibility.all

    // Overview + Memory
    var disk: DiskSnapshot?
    var memory: MemorySnapshot?
    var processes: [ProcessGroupUsage] = []
    var launchItems: [LaunchItem] = []
    var findings: [Finding] = []
    var isDiagnosing = false
    var lastMeasured: Date?
    var quittingApps = Set<String>()
    var memoryNotice: String?

    // Cleanup
    var scanResult: ScanResult?
    var isScanning = false
    var scanPhase = ""
    var selection = Set<String>()
    var expanded = Set<CategoryID>()
    var isConfirmingClean = false
    var isCleaning = false
    var lastOutcome: CleanOutcome?

    // Large files
    var largeFiles: [LargeFile] = []
    var largeFilesScanned = false
    var isScanningLargeFiles = false
    var largeFileDeniedFolders: [String] = []
    var largeFileNotice: LargeFileNotice?
    var largeFileMinimum: Int64 = UserDefaults.standard.object(forKey: "largeFileMinimum") as? Int64 ?? 100_000_000 {
        didSet { UserDefaults.standard.set(largeFileMinimum, forKey: "largeFileMinimum") }
    }

    // History
    var sessions: [CleanSession] = []

    // Trash
    /// Everything in the Trash, measured. Nil until measured, or when macOS blocks access
    /// (Full Disk Access is off).
    var trashBytes: Int64?
    var isEmptyingTrash = false

    var hasFullDiskAccess = Permissions.hasFullDiskAccess
    var errorMessage: String?

    /// Apps Plenty never cleans (Settings → Cleanup).
    var excludedApps: [ExcludedApp] = {
        guard let data = UserDefaults.standard.data(forKey: "excludedApps") else { return [] }
        return (try? JSONDecoder().decode([ExcludedApp].self, from: data)) ?? []
    }() {
        didSet {
            UserDefaults.standard.set(try? JSONEncoder().encode(excludedApps), forKey: "excludedApps")
            dropExcludedFromScan()
        }
    }

    func excludeApp(at url: URL) {
        guard let bundle = Bundle(url: url), let id = bundle.bundleIdentifier,
              !excludedApps.contains(where: { $0.bundleID == id }) else { return }
        let name = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? url.deletingPathExtension().lastPathComponent
        excludedApps.append(ExcludedApp(bundleID: id, name: name, path: url.path))
        excludedApps.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Removes excluded apps' items from the current scan, so a change in Settings shows at once.
    private func dropExcludedFromScan() {
        let ids = Set(excludedApps.map(\.bundleID))
        guard var result = scanResult else { return }
        let dropped = Set(result.items.filter { AppExclusions.excludes($0, bundleIDs: ids) }.map(\.id))
        guard !dropped.isEmpty else { return }
        result.items.removeAll { dropped.contains($0.id) }
        scanResult = result
        selection.subtract(dropped)
    }

    var crashReportDays: Int = UserDefaults.standard.object(forKey: "crashReportDays") as? Int ?? Rules.builtIn.crashReportMaxAgeDays {
        didSet { UserDefaults.standard.set(crashReportDays, forKey: "crashReportDays") }
    }

    @ObservationIgnored private let history = HistoryStore()
    @ObservationIgnored private var started = false

    var rules: Rules {
        var rules = Rules.builtIn
        rules.crashReportMaxAgeDays = crashReportDays
        return rules
    }

    func start() async {
        guard !started else { return }
        started = true
        sessions = history.load()
        #if DEBUG
        // Dev affordance for screenshots: PLENTY_ROUTE=<page> opens a page and scans (read-only).
        switch ProcessInfo.processInfo.environment["PLENTY_ROUTE"] {
        case "cleanup": route = .cleanup; await scan(); expanded = [.userCaches]
        case "largeFiles": route = .largeFiles
        case "cleanupIdle": route = .cleanup
        case "memory": route = .memory
        case "history": route = .history
        case "largeFilesScan": route = .largeFiles; await scanLargeFiles()
        case "cleanupConfirm":
            route = .cleanup; await scan()
            if selection.isEmpty, let result = scanResult { selection = Set(result.items.map(\.id)) }
            isConfirmingClean = true
        case "cleanupResult":
            // Sample data only: nothing is removed.
            route = .cleanup
            let items = [
                RemovedItem(name: "Google Chrome", category: .userCaches, originalPath: "/sample/Caches/com.google.Chrome",
                            trashedPath: "/sample/.Trash/com.google.Chrome", size: 912_000_000),
                RemovedItem(name: "Slack", category: .userCaches, originalPath: "/sample/Caches/com.tinyspeck.slackmacgap",
                            trashedPath: "/sample/.Trash/com.tinyspeck.slackmacgap", size: 268_000_000),
            ]
            let before = disk?.available ?? 200_000_000_000
            lastOutcome = CleanOutcome(
                session: CleanSession(date: Date(), mode: .moveToTrash, items: items,
                                      availableBefore: before, availableAfter: before - 64_000, skippedCount: 1),
                skipped: [SkippedItem(name: "Safari", path: "/sample/Caches/com.apple.Safari", reason: "Safari is open.")])
        default: break
        }
        // PLENTY_APPEARANCE=light|dark forces the appearance, to check both.
        switch ProcessInfo.processInfo.environment["PLENTY_APPEARANCE"] {
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        default: break
        }
        // PLENTY_TOGGLE_SIDEBAR=1 collapses the sidebar after 3 s and reopens it after 5 s.
        if ProcessInfo.processInfo.environment["PLENTY_TOGGLE_SIDEBAR"] != nil {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(3))
                toggleSidebar()
                try? await Task.sleep(for: .seconds(2))
                toggleSidebar()
            }
        }
        // PLENTY_WIDTH=<points> sizes the window, to check narrow layouts.
        if let width = ProcessInfo.processInfo.environment["PLENTY_WIDTH"].flatMap(Double.init) {
            NSApp.windows.first { $0.isVisible }?.setContentSize(NSSize(width: width, height: 760))
        }
        #endif
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(150))
            Self.widenSidebarIfNeeded()
        }
        await diagnose()
    }

    /// On a first launch the split view opens the sidebar at about 144 pt, ignoring its minimum,
    /// which cuts off the labels. Widen it once to the ideal width; after that macOS remembers it.
    @MainActor
    static func widenSidebarIfNeeded(minimum: CGFloat = 200, ideal: CGFloat = 224) {
        func splitView(in view: NSView) -> NSSplitView? {
            if let split = view as? NSSplitView, split.arrangedSubviews.count >= 2 { return split }
            for sub in view.subviews { if let found = splitView(in: sub) { return found } }
            return nil
        }
        for window in NSApp.windows where window.isVisible {
            guard let content = window.contentView, let split = splitView(in: content),
                  let sidebar = split.arrangedSubviews.first, !sidebar.isHidden,
                  sidebar.frame.width > 0, sidebar.frame.width < minimum else { continue }
            split.setPosition(ideal, ofDividerAt: 0)
        }
    }

    /// Bumped by Settings → Replay; ContentView plays the intro when it changes.
    var introReplay = 0

    func replayIntro() {
        introReplay += 1
        NSApp.windows.first { $0.identifier?.rawValue.contains("main") == true || $0.title == Brand.name }?.makeKeyAndOrderFront(nil)
    }

    func toggleSidebar() {
        withAnimation(.snappy(duration: 0.32)) {
            columns = columns == .detailOnly ? .all : .detailOnly
        }
    }

    func refreshPermissions() {
        hasFullDiskAccess = Permissions.hasFullDiskAccess
    }

    // MARK: - Diagnose

    func diagnose() async {
        guard !isDiagnosing else { return }
        isDiagnosing = true
        defer { isDiagnosing = false }

        async let sampled = ProcessSampler.sample(interval: 2)
        let (disk, launchItems) = await Task.detached { (DiskInfo.snapshot(), BackgroundItems.scan()) }.value
        self.disk = disk
        self.launchItems = launchItems
        // Leave Plenty out: while sampling, it's the one doing the measuring.
        let me = getpid()
        self.processes = await sampled.filter { !$0.pids.contains(me) }
        self.memory = MemoryInfo.snapshot()
        lastMeasured = Date()
        recomputeFindings()
    }

    func refreshDisk() {
        disk = DiskInfo.snapshot()
        recomputeFindings()
    }

    var diskIsTight: Bool {
        guard let disk else { return false }
        return disk.available < Diagnoser.warningLimit(disk, rules.thresholds)
    }

    private func recomputeFindings() {
        let input = DiagnosisInput(disk: disk, memory: memory, processes: processes,
                                   launchItems: launchItems, reclaimableBytes: scanResult?.totalBytes)
        findings = Diagnoser.diagnose(input, thresholds: rules.thresholds)
    }

    // MARK: - Memory

    /// The running apps behind a process group, if quitting it is something we offer.
    /// System components (Finder, Dock, menu bar…) and Plenty itself are excluded.
    func quittableApps(_ group: ProcessGroupUsage) -> [NSRunningApplication] {
        guard let path = group.appPath, !path.hasPrefix("/System/Library/") else { return [] }
        let me = Bundle.main.bundleURL.path
        guard path != me else { return [] }
        return NSWorkspace.shared.runningApplications.filter {
            !$0.isTerminated && $0.bundleURL.map { Self.outerAppPath($0.path) } == path
        }
    }

    func quit(_ group: ProcessGroupUsage) async {
        let apps = quittableApps(group)
        guard !apps.isEmpty, let path = group.appPath else { return }
        quittingApps.insert(group.id)
        defer { quittingApps.remove(group.id) }

        let before = MemoryInfo.snapshot().used
        if let main = apps.first(where: { $0.bundleURL?.path == path }) {
            main.terminate() // like ⌘Q: the app can ask to save, and its helpers quit with it
        } else {
            apps.forEach { $0.terminate() }
        }
        for _ in 0..<40 where apps.contains(where: { !$0.isTerminated }) {
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        guard !apps.contains(where: { !$0.isTerminated }) else {
            memoryNotice = "\(group.name) didn't quit. It may be waiting for you to save something."
            return
        }

        // Let macOS reclaim the pages before measuring.
        try? await Task.sleep(nanoseconds: 1_500_000_000)
        let after = MemoryInfo.snapshot()
        memory = after
        processes.removeAll { $0.id == group.id }
        let freed = Int64(before) - Int64(after.used)
        memoryNotice = freed > 50_000_000
            ? "Quitting \(group.name) freed \(Bytes.format(freed)) of memory (measured)."
            : "\(group.name) quit. Memory use didn't drop much. macOS may have reused that memory right away."
        recomputeFindings()
    }

    // MARK: - Cleanup scan

    func scan() async {
        guard !isScanning, !isCleaning else { return }
        isScanning = true
        refreshPermissions()
        let start = Date()
        let scanner = Scanner(rules: rules)
        var items: [CleanupItem] = []
        var inaccessible: [InaccessibleArea] = []

        // One category at a time, so the scanning screen can say where it is.
        for category in CategoryID.cleanupCategories {
            scanPhase = Scanner.root(for: category, home: scanner.home).path
                .replacingOccurrences(of: NSHomeDirectory(), with: "~")
            let partial = await scanner.scan([category])
            let excluded = Set(excludedApps.map(\.bundleID))
            items += partial.items.filter { !AppExclusions.excludes($0, bundleIDs: excluded) }
            inaccessible += partial.inaccessible
        }

        // Fast scans still get a short, readable animation (≤ 0.8 s extra) instead of a flash.
        let elapsed = Date().timeIntervalSince(start)
        if elapsed < 1.2 { try? await Task.sleep(nanoseconds: UInt64(min(0.8, 1.2 - elapsed) * 1_000_000_000)) }

        let result = ScanResult(items: items, inaccessible: inaccessible, duration: elapsed, date: Date())
        withAnimation(.snappy(duration: 0.35)) {
            scanResult = result
            selection = Set(result.items.filter { $0.category.info.preselected }.map(\.id))
            isScanning = false
        }
        scanPhase = ""
        recomputeFindings()
    }

    var groups: [(category: CategoryID, items: [CleanupItem])] {
        guard let scanResult else { return [] }
        return CategoryID.cleanupCategories.compactMap { category in
            let items = scanResult.items(in: category)
            return items.isEmpty ? nil : (category, items)
        }
    }

    var selectedItems: [CleanupItem] {
        scanResult?.items.filter { selection.contains($0.id) } ?? []
    }

    var selectedBytes: Int64 { selectedItems.reduce(0) { $0 + $1.size } }

    static func outerAppPath(_ path: String) -> String {
        let withSlash = path.hasSuffix("/") ? path : path + "/"
        guard let range = withSlash.range(of: ".app/") else { return path }
        return String(withSlash[..<range.lowerBound]) + ".app"
    }

    /// Running apps that own at least one of `items`, one entry per app: Chrome's helper
    /// processes are folded into Chrome.
    func openApps(for items: [CleanupItem]) -> [OpenApp] {
        let owners = Set(items.compactMap(\.ownerBundleID))
        guard !owners.isEmpty else { return [] }
        let me = Bundle.main.bundleIdentifier
        let matching = NSWorkspace.shared.runningApplications.filter { app in
            guard let id = app.bundleIdentifier, id != me, !app.isTerminated else { return false }
            return owners.contains { Cleaner.owner($0, matchesRunning: id) }
        }
        let grouped = Dictionary(grouping: matching) { Self.outerAppPath($0.bundleURL?.path ?? $0.bundleIdentifier ?? "") }
        return grouped.map { path, processes in
            let url = URL(fileURLWithPath: path)
            let bundle = Bundle(url: url)
            let name = bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
                ?? bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String
                ?? url.deletingPathExtension().lastPathComponent
            return OpenApp(id: path, name: name, icon: NSWorkspace.shared.icon(forFile: path), bundleURL: url,
                           bundleIDs: Set(processes.compactMap(\.bundleIdentifier)), processes: processes,
                           mainIsRunning: processes.contains { $0.bundleURL?.path == path })
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func bytes(ownedBy apps: [OpenApp], in items: [CleanupItem]) -> Int64 {
        let ids = apps.flatMap(\.bundleIDs)
        return items.filter { item in
            guard let owner = item.ownerBundleID else { return false }
            return ids.contains { Cleaner.owner(owner, matchesRunning: $0) }
        }
        .reduce(0) { $0 + $1.size }
    }

    // MARK: - Clean

    func clean(permanently: Bool, quitOpenApps: Bool) async {
        let items = selectedItems
        guard !items.isEmpty else { return }
        isConfirmingClean = false
        isCleaning = true
        defer { isCleaning = false }

        // Quit the apps that own selected items (only with the user's consent), so their
        // caches can be removed safely. Only apps whose main window process was running
        // are reopened afterwards.
        var toReopen: [URL] = []
        if quitOpenApps {
            let apps = openApps(for: items)
            toReopen = apps.filter(\.mainIsRunning).map(\.bundleURL)
            for app in apps {
                if let main = app.processes.first(where: { $0.bundleURL?.path == app.id }) {
                    main.terminate()
                } else {
                    app.processes.forEach { $0.terminate() }
                }
            }
            let all = apps.flatMap(\.processes)
            for _ in 0..<40 where all.contains(where: { !$0.isTerminated }) {
                try? await Task.sleep(nanoseconds: 250_000_000)
            }
        }

        let stillOpen = Set(NSWorkspace.shared.runningApplications.filter { !$0.isTerminated }.compactMap(\.bundleIdentifier))
        let mode: DeletionMode = permanently ? .deletePermanently : .moveToTrash
        let rules = self.rules
        let outcome = await Task.detached {
            Cleaner(rules: rules).clean(items, mode: mode, openApps: stillOpen)
        }.value

        for url in toReopen {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = false
            NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, _ in }
        }

        if !outcome.session.items.isEmpty {
            sessions.append(outcome.session)
            persistHistory()
        }

        let removedPaths = Set(outcome.session.items.map(\.originalPath))
        scanResult?.items.removeAll { removedPaths.contains($0.url.path) }
        selection.subtract(removedPaths)
        lastOutcome = outcome
        refreshDisk()
    }

    // MARK: - Large files

    func scanLargeFiles() async {
        guard !isScanningLargeFiles else { return }
        isScanningLargeFiles = true
        defer { isScanningLargeFiles = false }
        let minimum = largeFileMinimum
        let result = await Task.detached { LargeFileScanner(minimumSize: minimum).scan() }.value
        largeFiles = result.files
        largeFileDeniedFolders = result.deniedFolders
        largeFilesScanned = true
    }

    /// Moves the files to the Trash (never deletes outright) and offers Undo.
    func trash(_ files: [LargeFile]) async {
        guard !files.isEmpty else { return }
        let ids = Set(files.map(\.id))
        largeFiles.removeAll { ids.contains($0.id) } // optimistic; put back on failure

        let items = files.map {
            CleanupItem(url: $0.url, category: .largeFiles, name: $0.name, detail: nil, ownerBundleID: nil,
                        ownerAppPath: nil, size: $0.size, modified: $0.modified, cost: "")
        }
        let rules = self.rules
        let outcome = await Task.detached { Cleaner(rules: rules).clean(items, mode: .moveToTrash, openApps: []) }.value

        let removed = Set(outcome.session.items.map(\.originalPath))
        let failed = files.filter { !removed.contains($0.id) }
        if !failed.isEmpty {
            largeFiles = (largeFiles + failed).sorted { $0.size > $1.size }
            errorMessage = outcome.skipped.first.map { "\($0.name): \($0.reason)" }
        }
        if !outcome.session.items.isEmpty {
            sessions.append(outcome.session)
            persistHistory()
            largeFileNotice = LargeFileNotice(files: files.filter { removed.contains($0.id) }, sessionID: outcome.session.id)
        }
        refreshDisk()
    }

    func undoLargeFileNotice() {
        guard let notice = largeFileNotice,
              let session = sessions.first(where: { $0.id == notice.sessionID }) else { return }
        largeFileNotice = nil
        restoreAll(in: session)
        let restored = Set(sessions.first { $0.id == session.id }?.items.filter { $0.restoredAt != nil }.map(\.originalPath) ?? [])
        largeFiles = (largeFiles + notice.files.filter { restored.contains($0.id) }).sorted { $0.size > $1.size }
    }

    // MARK: - History

    func restore(_ item: RemovedItem, in session: CleanSession) {
        do {
            try Cleaner(rules: rules).restore(item)
            update(item, in: session) { $0.restoredAt = Date() }
            refreshDisk()
        } catch {
            errorMessage = message(for: error)
        }
    }

    func restoreAll(in session: CleanSession) {
        for item in session.items where item.isRestorable {
            restore(item, in: session)
            if errorMessage != nil { break }
        }
    }

    // MARK: - Trash

    func measureTrash() async {
        let rules = self.rules
        let result = await Task.detached { await Scanner(rules: rules).scan([.trash]) }.value
        trashBytes = result.inaccessible.isEmpty ? result.totalBytes : nil
    }

    /// Permanently deletes everything in the Trash, including what other apps put there.
    /// Goes through the same safety checks as Cleanup and is recorded in History.
    func emptyTrash() async {
        guard !isEmptyingTrash else { return }
        isEmptyingTrash = true
        defer { isEmptyingTrash = false }

        let rules = self.rules
        let result = await Task.detached { await Scanner(rules: rules).scan([.trash]) }.value
        guard result.inaccessible.isEmpty else {
            errorMessage = "macOS blocked access to the Trash. Grant Plenty Full Disk Access in System Settings, or empty the Trash in Finder."
            return
        }
        let outcome = await Task.detached {
            Cleaner(rules: rules).clean(result.items, mode: .deletePermanently, openApps: [])
        }.value
        if !outcome.session.items.isEmpty { sessions.append(outcome.session) }
        markPurgedIfGone()
        persistHistory()
        scanResult?.items.removeAll { $0.category == .trash }
        refreshDisk()
        await measureTrash()
    }

    /// Earlier cleanups whose items are no longer in the Trash can't be restored any more.
    private func markPurgedIfGone() {
        let now = Date()
        for i in sessions.indices { sessions[i].markMissingAsPurged(now: now) }
    }

    /// Permanently deletes this session's items from the Trash to free the space now.
    func purge(_ session: CleanSession) {
        let cleaner = Cleaner(rules: rules)
        for item in session.items where item.isRestorable {
            do {
                try cleaner.purge(item)
                update(item, in: session) { $0.purgedAt = Date() }
            } catch {
                errorMessage = message(for: error)
                break
            }
        }
        refreshDisk()
        Task { await measureTrash() }
    }

    private func update(_ item: RemovedItem, in session: CleanSession, _ change: (inout RemovedItem) -> Void) {
        guard let s = sessions.firstIndex(where: { $0.id == session.id }),
              let i = sessions[s].items.firstIndex(where: { $0.id == item.id }) else { return }
        change(&sessions[s].items[i])
        persistHistory()
    }

    private func persistHistory() {
        do { try history.save(sessions) } catch { errorMessage = "Couldn't save history: \(error.localizedDescription)" }
    }

    private func message(for error: Error) -> String {
        let ns = error as NSError
        if ns.domain == NSCocoaErrorDomain, [NSFileReadNoPermissionError, NSFileWriteNoPermissionError].contains(ns.code) {
            return "macOS blocked access to the Trash. Grant Plenty Full Disk Access in System Settings, or drag the item out of the Trash in Finder."
        }
        return error.localizedDescription
    }

    func openFullDiskAccessSettings() {
        NSWorkspace.shared.open(Permissions.fullDiskAccessSettingsURL)
    }
}
