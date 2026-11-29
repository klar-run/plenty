import Foundation
import HeadroomCore
import Testing

@Suite struct AppExclusionsTests {
    private func item(_ folder: String, owner: String?) -> CleanupItem {
        CleanupItem(url: URL(fileURLWithPath: "/Users/someone/Library/Caches/\(folder)"), category: .userCaches,
                    name: folder, detail: nil, ownerBundleID: owner, ownerAppPath: nil, size: 1, modified: nil, cost: "")
    }

    @Test func excludesByOwnerAndByFolderName() {
        let excluded: Set = ["com.google.Chrome"]
        #expect(AppExclusions.excludes(item("Google", owner: "com.google.Chrome"), bundleIDs: excluded))
        #expect(AppExclusions.excludes(item("com.google.Chrome.helper", owner: nil), bundleIDs: excluded))
    }

    @Test func doesNotExcludeLookalikesOrOtherApps() {
        let excluded: Set = ["com.google.Chrome"]
        #expect(!AppExclusions.excludes(item("com.google.ChromeX", owner: nil), bundleIDs: excluded))
        #expect(!AppExclusions.excludes(item("com.apple.Safari", owner: "com.apple.Safari"), bundleIDs: excluded))
        #expect(!AppExclusions.excludes(item("com.google.Chrome", owner: nil), bundleIDs: []))
    }
}
