import Foundation
import HeadroomCore
import Testing

@Suite struct TrashTests {
    @Test func smallChangesReadAsNoChange() {
        #expect(MeasuredChange.text(-66_000) == "no change")
        #expect(MeasuredChange.text(9_900_000) == "no change")
        #expect(MeasuredChange.text(1_200_000_000).hasPrefix("+"))
        #expect(MeasuredChange.text(-50_000_000).hasPrefix("−"))
    }

    @Test func itemsGoneFromTheTrashAreMarkedPurged() {
        let gone = RemovedItem(name: "a", category: .userCaches, originalPath: "/x/a", trashedPath: "/trash/a", size: 1)
        let present = RemovedItem(name: "b", category: .userCaches, originalPath: "/x/b", trashedPath: "/trash/b", size: 1)
        let restored = RemovedItem(name: "c", category: .userCaches, originalPath: "/x/c", trashedPath: "/trash/c",
                                   size: 1, restoredAt: Date())
        let deleted = RemovedItem(name: "d", category: .userCaches, originalPath: "/x/d", trashedPath: nil, size: 1)
        var session = CleanSession(date: Date(), mode: .moveToTrash, items: [gone, present, restored, deleted],
                                   availableBefore: nil, availableAfter: nil, skippedCount: 0)

        let changed = session.markMissingAsPurged { $0 == "/trash/b" }

        #expect(changed == 1)
        #expect(session.items[0].purgedAt != nil)
        #expect(session.items[0].isRestorable == false)
        #expect(session.items[1].isRestorable)
        #expect(session.items[2].purgedAt == nil)     // restored stays restored
        #expect(session.items[3].purgedAt == nil)     // never was in the Trash
        #expect(session.bytesInTrash == 1)
    }

    /// Emptying the Trash goes through the scanner and cleaner: it removes what's in the Trash
    /// permanently and touches nothing outside it.
    @Test func emptyingTheTrashRemovesOnlyTrashContents() async throws {
        let home = try FakeHome()
        let oldZip = try home.write(".Trash/old.zip")
        let folder = try home.write(".Trash/Old Folder/inner.txt")
        let cache = try home.write("Library/Caches/com.example.editor/data.bin")

        let scan = await Scanner(home: home.url).scan([.trash])
        #expect(scan.items.count == 2)
        let outcome = Cleaner(home: home.url).clean(scan.items, mode: .deletePermanently, openApps: [])

        #expect(outcome.skipped.isEmpty)
        #expect(outcome.session.items.count == 2)
        #expect(outcome.session.items.allSatisfy { $0.trashedPath == nil })
        #expect(!FileManager.default.fileExists(atPath: oldZip.path))
        #expect(!FileManager.default.fileExists(atPath: folder.deletingLastPathComponent().path))
        #expect(FileManager.default.fileExists(atPath: cache.path))
    }
}
