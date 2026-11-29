import Foundation
import HeadroomCore
import Testing

@Suite struct FileCategoryTests {
    @Test func classifiesCommonLargeFiles() {
        #expect(FileCategory(fileExtension: "dmg") == .diskImages)
        #expect(FileCategory(fileExtension: "ISO") == .diskImages)
        #expect(FileCategory(fileExtension: "pkg") == .installers)
        #expect(FileCategory(fileExtension: "exe") == .installers)
        #expect(FileCategory(fileExtension: "zip") == .archives)
        #expect(FileCategory(fileExtension: "mov") == .videos)
        #expect(FileCategory(fileExtension: "wav") == .audio)
        #expect(FileCategory(fileExtension: "heic") == .images)
        #expect(FileCategory(fileExtension: "pdf") == .documents)
    }

    @Test func unknownOrMissingExtensionIsOther() {
        #expect(FileCategory(fileExtension: "") == .other)
        #expect(FileCategory(fileExtension: "sqlite") == .other)
    }

    @Test func largeFileUsesItsExtension() {
        let file = LargeFile(url: URL(fileURLWithPath: "/Users/someone/Downloads/Installer.DMG"), size: 1,
                             modified: nil, lastOpened: nil, kind: "Disk Image", isInICloud: false)
        #expect(file.category == .diskImages)
    }
}
