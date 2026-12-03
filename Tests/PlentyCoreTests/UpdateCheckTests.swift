import Foundation
import PlentyCore
import Testing

@Suite struct UpdateCheckTests {
    @Test func comparesVersionsNumerically() {
        #expect(AppVersion("0.10.0")! > AppVersion("0.9.0")!)
        #expect(AppVersion("v0.3.0")! > AppVersion("0.2.0")!)
        #expect(AppVersion("1.0")! == AppVersion("1.0.0")!)
        #expect(AppVersion("0.3.0-beta")! == AppVersion("0.3.0")!)
        #expect(!(AppVersion("0.2.0")! > AppVersion("0.2.0")!))
    }

    @Test func rejectsWhatIsNotAVersion() {
        #expect(AppVersion("dev") == nil)
        #expect(AppVersion("") == nil)
        #expect(AppVersion("1..2") == nil)
    }

    private func payload(tag: String = "v0.3.0", prerelease: Bool = false, assets: String? = nil) -> Data {
        let assets = assets ?? """
        [{"name": "Plenty.dmg", "browser_download_url": "https://github.com/klar-run/plenty/releases/download/v0.3.0/Plenty.dmg"}]
        """
        return Data("""
        {"tag_name": "\(tag)", "name": "Plenty 0.3.0", "body": "## What's new\\n\\n- Updates",
         "html_url": "https://github.com/klar-run/plenty/releases/tag/v0.3.0",
         "published_at": "2026-12-03T10:00:00Z", "draft": false, "prerelease": \(prerelease),
         "assets": \(assets)}
        """.utf8)
    }

    @Test func readsGitHubsLatestRelease() throws {
        let release = try UpdateCheck.parse(payload())
        #expect(release.version == "0.3.0")
        #expect(release.title == "Plenty 0.3.0")
        #expect(release.notes.hasPrefix("## What's new"))
        #expect(release.downloadURL.absoluteString.hasSuffix("/v0.3.0/Plenty.dmg"))
        #expect(release.published != nil)
        #expect(UpdateCheck.isNewer(release, than: "0.2.0"))
        #expect(!UpdateCheck.isNewer(release, than: "0.3.0"))
        #expect(!UpdateCheck.isNewer(release, than: "0.4.0"))
        #expect(!UpdateCheck.isNewer(release, than: "dev"))
    }

    @Test func fallsBackToTheLatestDownloadLink() throws {
        let release = try UpdateCheck.parse(payload(assets: "[]"))
        #expect(release.downloadURL == UpdateCheck.latestDownloadURL)
    }

    @Test func ignoresPrereleasesAndJunk() {
        #expect(throws: UpdateCheckError.unreadable) { try UpdateCheck.parse(payload(prerelease: true)) }
        #expect(throws: UpdateCheckError.unreadable) { try UpdateCheck.parse(payload(tag: "nightly")) }
        #expect(throws: UpdateCheckError.unreadable) { try UpdateCheck.parse(Data("{}".utf8)) }
    }

    @Test func schedule() {
        let now = Date()
        let hour: TimeInterval = 3600
        #expect(UpdateFrequency.daily.isDue(lastCheck: nil, now: now))
        #expect(!UpdateFrequency.daily.isDue(lastCheck: now.addingTimeInterval(-23 * hour), now: now))
        #expect(UpdateFrequency.daily.isDue(lastCheck: now.addingTimeInterval(-24 * hour), now: now))
        #expect(!UpdateFrequency.weekly.isDue(lastCheck: now.addingTimeInterval(-6 * 24 * hour), now: now))
        #expect(UpdateFrequency.weekly.isDue(lastCheck: now.addingTimeInterval(-7 * 24 * hour), now: now))
        #expect(!UpdateFrequency.never.isDue(lastCheck: nil, now: now))
        // A clock that went backwards doesn't stop checks for good.
        #expect(UpdateFrequency.daily.isDue(lastCheck: now.addingTimeInterval(hour), now: now))
    }
}
