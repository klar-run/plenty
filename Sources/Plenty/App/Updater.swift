import AppKit
import Observation
import PlentyCore
import SwiftUI

/// Looks for a new version of Plenty on a schedule (daily by default, set in Settings → General)
/// and when asked from Plenty → Check for Updates…. A found update shows in the sidebar and in
/// the update sheet; Download fetches the new disk image in the browser.
@MainActor
@Observable
final class Updater {
    /// A newer release, once found and not skipped or put off.
    var available: Release?
    /// The sheet with the release notes. Also used to answer a manual check.
    var isShowingSheet = false
    var isChecking = false
    /// Set by a manual check that found nothing new, or failed, to say so in the sheet.
    var manualResult: ManualResult?

    enum ManualResult: Equatable {
        case upToDate
        case failed(String)
    }

    var frequency: UpdateFrequency = UpdateFrequency(rawValue: UserDefaults.standard.string(forKey: Keys.frequency) ?? "") ?? .daily {
        didSet {
            UserDefaults.standard.set(frequency.rawValue, forKey: Keys.frequency)
            Task { await checkIfDue() }
        }
    }

    private(set) var lastChecked: Date? = UserDefaults.standard.object(forKey: Keys.lastChecked) as? Date {
        didSet { UserDefaults.standard.set(lastChecked, forKey: Keys.lastChecked) }
    }

    /// "Skip This Version": that version is never offered again on its own; a newer one is.
    private var skippedVersion: String? = UserDefaults.standard.string(forKey: Keys.skipped) {
        didSet { UserDefaults.standard.set(skippedVersion, forKey: Keys.skipped) }
    }

    private enum Keys {
        static let frequency = "updateFrequency"
        static let lastChecked = "updateLastChecked"
        static let skipped = "updateSkippedVersion"
    }

    @ObservationIgnored private var started = false
    let currentVersion = Brand.version

    /// Installed with `brew install --cask`: then Homebrew should do the update, so it knows
    /// the new version.
    let installedWithHomebrew: Bool = ["/opt/homebrew/Caskroom/plenty", "/usr/local/Caskroom/plenty"]
        .contains { FileManager.default.fileExists(atPath: $0) }

    /// Checks at launch if a check is due, then every hour looks again whether one is due, so a
    /// Mac that keeps Plenty open for days still hears about updates.
    func start() {
        guard !started else { return }
        started = true
        #if DEBUG
        // PLENTY_UPDATE=<version> pretends that version was just released, to see the UI.
        if let fake = ProcessInfo.processInfo.environment["PLENTY_UPDATE"] {
            available = Release(version: fake, title: "Plenty \(fake)",
                                notes: "## What's new\n\n- **Update notices.** Plenty tells you when a new version is out.\n- A **sample** release, for screenshots.",
                                published: Date(), downloadURL: UpdateCheck.latestDownloadURL,
                                pageURL: UpdateCheck.releasesURL)
            if ProcessInfo.processInfo.environment["PLENTY_UPDATE_SHEET"] != nil { isShowingSheet = true }
            return
        }
        // Development builds have no version to compare.
        if currentVersion == "dev" { return }
        #endif
        Task {
            // Let the launch finish (intro, first measurement) before going online.
            try? await Task.sleep(for: .seconds(8))
            await checkIfDue()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60 * 60))
                await checkIfDue()
            }
        }
    }

    func checkIfDue() async {
        guard frequency.isDue(lastCheck: lastChecked), !isChecking else { return }
        await check(manual: false)
    }

    /// Plenty → Check for Updates…, or Check Now in Settings. Always answers, and shows a
    /// skipped version again.
    func checkNow() {
        Task { await check(manual: true) }
    }

    private func check(manual: Bool) async {
        guard !isChecking else { return }
        isChecking = true
        defer { isChecking = false }
        if manual { manualResult = nil }

        do {
            let release = try await UpdateCheck.fetchLatest(currentVersion: currentVersion)
            lastChecked = Date()
            if UpdateCheck.isNewer(release, than: currentVersion) {
                if manual || release.version != skippedVersion {
                    available = release
                    if manual { isShowingSheet = true }
                }
            } else {
                available = nil
                if manual { show(.upToDate) }
            }
        } catch {
            // An automatic check fails quietly and tries again at the next hourly look.
            if manual { show(.failed(error.localizedDescription)) }
        }
    }

    private func show(_ result: ManualResult) {
        manualResult = result
        isShowingSheet = true
    }

    // MARK: - Actions

    func download() {
        guard let release = available else { return }
        NSWorkspace.shared.open(release.downloadURL)
        isShowingSheet = false
    }

    func openReleasePage() {
        NSWorkspace.shared.open(available?.pageURL ?? UpdateCheck.releasesURL)
    }

    /// Hides the notice until the next scheduled check.
    func later() {
        available = nil
        isShowingSheet = false
    }

    func skip() {
        skippedVersion = available?.version
        available = nil
        isShowingSheet = false
    }

    func dismissSheet() {
        isShowingSheet = false
        manualResult = nil
    }
}
