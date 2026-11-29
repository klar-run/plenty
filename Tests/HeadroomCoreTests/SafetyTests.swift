import Foundation
import Testing
@testable import HeadroomCore

/// A throwaway home folder with the layout the scanner expects.
final class FakeHome {
    let url: URL
    let fm = FileManager.default

    init() throws {
        url = fm.temporaryDirectory.appendingPathComponent("headroom-tests-\(UUID().uuidString)", isDirectory: true)
        for dir in ["Library/Caches", "Library/Logs/DiagnosticReports", "Library/Preferences",
                    "Library/LaunchAgents", "Downloads", "Documents", ".Trash"] {
            try fm.createDirectory(at: url.appendingPathComponent(dir), withIntermediateDirectories: true)
        }
    }

    deinit { try? fm.removeItem(at: url) }

    @discardableResult
    func write(_ relativePath: String, bytes: Int = 4096, modified: Date? = nil) throws -> URL {
        let file = url.appendingPathComponent(relativePath)
        try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 0x41, count: bytes).write(to: file)
        if let modified { try fm.setAttributes([.modificationDate: modified], ofItemAtPath: file.path) }
        return file
    }

    func path(_ relativePath: String) -> URL { url.appendingPathComponent(relativePath) }
}

@Suite struct PathGuardTests {
    @Test func allowsDirectChildOfRoot() throws {
        let home = try FakeHome()
        let item = try home.write("Library/Caches/com.example.app/blob")
        let guardian = PathGuard(denyPathPrefixes: ["~/Documents"], home: home.url.path)
        #expect(guardian.validate(item.deletingLastPathComponent(), allowedRoot: home.path("Library/Caches")) == nil)
    }

    @Test func rejectsNestedPaths() throws {
        let home = try FakeHome()
        let nested = try home.write("Library/Caches/com.example.app/blob")
        let guardian = PathGuard(denyPathPrefixes: [], home: home.url.path)
        #expect(guardian.validate(nested, allowedRoot: home.path("Library/Caches")) == .notDirectChild)
    }

    @Test func rejectsDotDotEscape() throws {
        let home = try FakeHome()
        let guardian = PathGuard(denyPathPrefixes: [], home: home.url.path)
        let escape = URL(fileURLWithPath: home.path("Library/Caches").path + "/../Preferences")
        #expect(guardian.validate(escape, allowedRoot: home.path("Library/Caches")) != nil)
    }

    @Test func rejectsSymlinkIntoDeniedLocation() throws {
        let home = try FakeHome()
        try home.write("Documents/thesis.pages")
        let link = home.path("Library/Caches/sneaky")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: home.path("Documents"))
        let guardian = PathGuard(denyPathPrefixes: ["~/Documents"], home: home.url.path)
        #expect(guardian.validate(link, allowedRoot: home.path("Library/Caches")) == .denied)
    }

    @Test func deniedPrefixIsCaseInsensitiveAndBoundaryAware() throws {
        let home = try FakeHome()
        let guardian = PathGuard(denyPathPrefixes: ["~/Documents"], home: home.url.path)
        #expect(guardian.isDenied(home.url.path + "/documents/a.txt"))
        #expect(!guardian.isDenied(home.url.path + "/DocumentsArchive"))
    }

    @Test func builtInRulesDenySystemAndUserData() {
        let guardian = PathGuard(rules: .builtIn)
        #expect(guardian.isDenied("/System/Library/CoreServices"))
        #expect(guardian.isDenied(NSHomeDirectory() + "/Desktop/x"))
        #expect(guardian.isDenied(NSHomeDirectory() + "/Library/Mail"))
        #expect(!guardian.isDenied(NSHomeDirectory() + "/Library/Caches/com.example"))
    }
}

@Suite struct ScannerTests {
    @Test func findsSafeCategoriesAndRespectsExclusions() async throws {
        let home = try FakeHome()
        try home.write("Library/Caches/com.example.editor/data.bin", bytes: 100_000)
        try home.write("Library/Caches/com.apple.Safari/data.bin")       // excluded: Apple
        try home.write("Library/Caches/com.spotify.client/offline.bin")  // excluded: real data
        try home.write("Library/Logs/ExampleApp/app.log")
        let old = Date().addingTimeInterval(-60 * 86_400)
        try home.write("Library/Logs/DiagnosticReports/Old.ips", modified: old)
        try home.write("Library/Logs/DiagnosticReports/Recent.ips")
        try home.write("Downloads/movie.mp4.crdownload", modified: old)
        try home.write("Downloads/active.crdownload")                    // still downloading
        try home.write("Downloads/report.pdf", modified: old)             // a normal file
        try home.write("Library/Preferences/com.example.broken.plist", bytes: 10, modified: old)

        let result = await Scanner(home: home.url).scan(CategoryID.allCases.filter { $0 != .trash })
        let paths = Set(result.items.map { $0.url.lastPathComponent })

        #expect(paths.contains("com.example.editor"))
        #expect(!paths.contains("com.apple.Safari"))
        #expect(!paths.contains("com.spotify.client"))
        #expect(paths.contains("ExampleApp"))
        #expect(paths.contains("Old.ips"))
        #expect(!paths.contains("Recent.ips"))
        #expect(paths.contains("movie.mp4.crdownload"))
        #expect(!paths.contains("active.crdownload"))
        #expect(!paths.contains("report.pdf"))
        #expect(paths.contains("com.example.broken.plist"))
        #expect(!paths.contains("DiagnosticReports"))
    }

    @Test func detectsBrokenLaunchAgent() async throws {
        let home = try FakeHome()
        let plist: [String: Any] = ["Label": "com.gone.helper", "ProgramArguments": ["/Applications/Gone.app/Contents/MacOS/helper"]]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: home.path("Library/LaunchAgents/com.gone.helper.plist"))
        let ok: [String: Any] = ["Label": "com.ok", "ProgramArguments": ["/bin/ls"]]
        try PropertyListSerialization.data(fromPropertyList: ok, format: .xml, options: 0)
            .write(to: home.path("Library/LaunchAgents/com.ok.plist"))

        let result = await Scanner(home: home.url).scan([.brokenLaunchAgents])
        #expect(result.items.map(\.name) == ["com.gone.helper"])
    }

    @Test func countsHardLinksOnce() throws {
        let home = try FakeHome()
        let file = try home.write("Library/Caches/linked/a.bin", bytes: 1_000_000)
        try FileManager.default.linkItem(at: file, to: home.path("Library/Caches/linked/b.bin"))
        let size = SizeCalculator.allocatedSize(of: home.path("Library/Caches/linked"))
        #expect(size >= 1_000_000 && size < 1_500_000)
    }
}

@Suite struct CleanerTests {
    @Test func movesToTrashAndRestores() async throws {
        let home = try FakeHome()
        try home.write("Library/Caches/com.example.editor/data.bin")
        let item = try #require(await Scanner(home: home.url).scan([.userCaches]).items.first)

        let cleaner = Cleaner(home: home.url)
        let outcome = cleaner.clean([item], mode: .moveToTrash, openApps: [])
        #expect(outcome.skipped.isEmpty)
        let removed = try #require(outcome.session.items.first)
        #expect(!FileManager.default.fileExists(atPath: item.url.path))
        #expect(removed.trashedPath != nil)

        try cleaner.restore(removed)
        #expect(FileManager.default.fileExists(atPath: item.url.path))
    }

    @Test func skipsItemsOfOpenApps() async throws {
        let home = try FakeHome()
        try home.write("Library/Caches/com.example.editor.ShipIt/data.bin")
        let item = try #require(await Scanner(home: home.url).scan([.userCaches]).items.first)
        let outcome = Cleaner(home: home.url).clean([item], mode: .deletePermanently, openApps: ["com.example.editor"])
        #expect(outcome.session.items.isEmpty)
        #expect(outcome.skipped.count == 1)
        #expect(FileManager.default.fileExists(atPath: item.url.path))
    }

    @Test func skipsItemsChangedSinceScan() async throws {
        let home = try FakeHome()
        let file = try home.write("Library/Logs/app.log", modified: Date().addingTimeInterval(-3_600))
        let item = try #require(await Scanner(home: home.url).scan([.userLogs]).items.first)
        try FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path)
        let outcome = Cleaner(home: home.url).clean([item], mode: .deletePermanently, openApps: [])
        #expect(outcome.skipped.first?.reason.contains("Changed") == true)
        #expect(FileManager.default.fileExists(atPath: file.path))
    }

    @Test func refusesTamperedItemOutsideRoot() throws {
        let home = try FakeHome()
        let precious = try home.write("Documents/thesis.pages")
        let forged = CleanupItem(url: precious, category: .userCaches, name: "forged", detail: nil,
                                 ownerBundleID: nil, ownerAppPath: nil, size: 1, modified: nil, cost: "")
        let outcome = Cleaner(home: home.url).clean([forged], mode: .deletePermanently, openApps: [])
        #expect(outcome.session.items.isEmpty)
        #expect(FileManager.default.fileExists(atPath: precious.path))
    }

    @Test func restoreRefusesDestinationOutsideCategoryRoot() throws {
        let home = try FakeHome()
        let trashed = try home.write(".Trash/payload")
        let forged = RemovedItem(id: UUID(), name: "x", category: .userCaches,
                                 originalPath: home.path("Documents/payload").path,
                                 trashedPath: trashed.path, size: 1)
        #expect(throws: Cleaner.CleanerError.self) { try Cleaner(home: home.url).restore(forged) }
        #expect(!FileManager.default.fileExists(atPath: home.path("Documents/payload").path))
    }

    @Test func ownerMatchingIsDotBoundaryAware() {
        #expect(Cleaner.owner("com.microsoft.VSCode.ShipIt", matchesRunning: "com.microsoft.VSCode"))
        #expect(Cleaner.owner("com.jetbrains", matchesRunning: "com.jetbrains.intellij"))
        #expect(!Cleaner.owner("com.microsoft.VSCodeInsiders", matchesRunning: "com.microsoft.VSCode"))
    }
}

@Suite struct DiagnoserTests {
    let t = Rules.builtIn.thresholds
    let gb: Int64 = 1_000_000_000

    @Test func nearlyFullDiskIsCritical() {
        let disk = DiskSnapshot(total: 256 * gb, available: 8 * gb, strictlyFree: 6 * gb)
        let findings = Diagnoser.diagnose(DiagnosisInput(disk: disk, memory: nil, processes: [], launchItems: [], reclaimableBytes: nil), thresholds: t)
        #expect(findings.first?.id == "disk")
        #expect(findings.first?.severity == .critical)
    }

    @Test func healthyMacSaysSoAndDoesNotPromiseSpeed() {
        let disk = DiskSnapshot(total: 1_000 * gb, available: 400 * gb, strictlyFree: 380 * gb)
        let memory = MemorySnapshot(physical: 16 * UInt64(gb), used: 8 * UInt64(gb), compressed: 0, swapUsed: 0, swapTotal: 0, pressure: .normal)
        let findings = Diagnoser.diagnose(DiagnosisInput(disk: disk, memory: memory, processes: [], launchItems: [], reclaimableBytes: 5 * gb), thresholds: t)
        #expect(findings.first?.id == "ok")
        let reclaim = findings.first { $0.id == "reclaim" }
        #expect(reclaim?.evidence.contains("won't make your Mac faster") == true)
    }

    @Test func largeDiskUsesAbsoluteThreshold() {
        // 10% of 2 TB is 200 GB. 150 GB free is plenty, so it must not be flagged.
        let disk = DiskSnapshot(total: 2_000 * gb, available: 150 * gb, strictlyFree: 150 * gb)
        let findings = Diagnoser.diagnose(DiagnosisInput(disk: disk, memory: nil, processes: [], launchItems: [], reclaimableBytes: nil), thresholds: t)
        #expect(!findings.contains { $0.id == "disk" })
    }
}

@Suite struct ProcessNamingTests {
    @Test func groupsHelpersUnderTheirApp() {
        let (name, app) = ProcessSampler.groupKey(path: "/Applications/Google Chrome.app/Contents/Frameworks/X.framework/Helpers/Google Chrome Helper (Renderer).app/Contents/MacOS/Google Chrome Helper (Renderer)", pid: 1)
        #expect(name == "Google Chrome")
        #expect(app == "/Applications/Google Chrome.app")
    }

    @Test func skipsVersionFolders() {
        #expect(ProcessSampler.groupKey(path: "/Users/x/.local/share/claude/versions/2.1.332", pid: 1).0 == "claude")
        #expect(ProcessSampler.groupKey(path: "/opt/homebrew/Cellar/node/22.1.0/bin/node", pid: 1).0 == "node")
    }
}

@Suite struct LargeFileTests {
    @Test func findsOwnBigFilesOnly() throws {
        let home = try FakeHome()
        try home.write("Movies/holiday.mov", bytes: 3_000_000)
        try home.write("Documents/small.txt", bytes: 1_000)
        try home.write("Library/Caches/huge.bin", bytes: 3_000_000)          // app data
        try home.write(".cache/huge.bin", bytes: 3_000_000)                  // hidden
        try home.write("Applications/Tool.app/Contents/big.bin", bytes: 3_000_000) // package
        try home.write("code/node_modules/dep/big.bin", bytes: 3_000_000)    // dependencies

        let result = LargeFileScanner(minimumSize: 2_000_000, home: home.url).scan()
        #expect(result.files.map(\.name) == ["holiday.mov"])
    }

    @Test func guardRejectsLibraryHiddenAndPackages() throws {
        let home = try FakeHome()
        let guardian = LargeFileGuard(home: home.url.path)
        let ok = try home.write("Downloads/installer.dmg")
        #expect(guardian.validate(ok) == nil)
        #expect(guardian.validate(try home.write("Library/Mail/db")) == .protectedLocation)
        #expect(guardian.validate(try home.write(".ssh/id")) == .hiddenFolder)
        #expect(guardian.validate(try home.write("Pictures/X.app/Contents/a")) == .insidePackage)
        #expect(guardian.validate(URL(fileURLWithPath: "/etc/hosts")) == .outsideHome)
    }

    @Test func trashAndRestoreLargeFile() throws {
        let home = try FakeHome()
        let file = try home.write("Movies/clip.mov", bytes: 10_000)
        let modified = try FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date
        let item = CleanupItem(url: file, category: .largeFiles, name: "clip.mov", detail: nil, ownerBundleID: nil,
                               ownerAppPath: nil, size: 10_000, modified: modified, cost: "")
        let cleaner = Cleaner(home: home.url)
        let outcome = cleaner.clean([item], mode: .moveToTrash, openApps: [])
        let removed = try #require(outcome.session.items.first)
        #expect(!FileManager.default.fileExists(atPath: file.path))
        try cleaner.restore(removed)
        #expect(FileManager.default.fileExists(atPath: file.path))
    }
}
