import AppKit
import PlentyCore
import SwiftUI
import UniformTypeIdentifiers

/// Settings, in the app's own style: a tab bar, then cards of rows.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    /// Stored so Plenty → About Plenty can open this window on the About tab.
    @AppStorage("settingsTab") private var tab = Tab.general

    #if DEBUG
    init() {
        // PLENTY_SETTINGS=<tab> opens Settings on that tab.
        if let name = ProcessInfo.processInfo.environment["PLENTY_SETTINGS"],
           let tab = Tab.allCases.first(where: { $0.rawValue.lowercased() == name.lowercased() }) {
            UserDefaults.standard.set(tab.rawValue, forKey: "settingsTab")
        }
    }
    #endif

    enum Tab: String, CaseIterable {
        case general = "General", cleanup = "Cleanup", privacy = "Privacy", about = "About"
    }

    var body: some View {
        VStack(spacing: 0) {
            tabBar
                .padding(.top, 14)
                .padding(.bottom, 18)
            Group {
                switch tab {
                case .general: GeneralSettings()
                case .cleanup: CleanupSettings()
                case .privacy: PrivacySettings()
                case .about: AboutSettings()
                }
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .frame(width: 580)
        .fixedSize(horizontal: false, vertical: true)
        .background { AmbientBackground(theme: .memory) }
        // No grey title bar band: the backdrop runs under it, and the tab bar names the page.
        .toolbarBackground(.hidden, for: .windowToolbar)
        .modifier(HiddenWindowTitle())
        .animation(.snappy(duration: 0.2), value: tab)
        .onAppear { model.refreshPermissions() }
    }

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(Tab.allCases, id: \.self) { item in
                Button {
                    tab = item
                } label: {
                    VStack(spacing: 5) {
                        tabIcon(item)
                            .frame(width: 22, height: 22)
                        Text(item.rawValue)
                            .font(.caption.weight(.medium))
                    }
                    .foregroundStyle(tab == item ? AnyShapeStyle(PageTheme.memory.gradient) : AnyShapeStyle(.secondary))
                    .frame(width: 86, height: 56)
                    .background(tab == item ? PageTheme.memory.primary.opacity(0.14) : .clear,
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private func tabIcon(_ item: Tab) -> some View {
        switch item {
        case .general: Icon("settings", size: 20, weight: 2)
        case .cleanup: BrandGlyph(.cleanup, size: 20)
        case .privacy: Icon("shield-check", size: 20, weight: 2)
        case .about: PlentyMark(size: 20)
        }
    }
}

// MARK: - Building blocks

/// A card of setting rows.
private struct SettingsCard<Content: View>: View {
    var footer: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(spacing: 0) { content }
                .padding(.horizontal, 16)
                .glassSurface(cornerRadius: 14)
            if let footer {
                Text(footer)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct SettingRow<Accessory: View>: View {
    let title: String
    var detail: String? = nil
    @ViewBuilder var accessory: Accessory

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            accessory
        }
        .padding(.vertical, 12)
    }
}

private struct RowDivider: View {
    var body: some View { Divider().opacity(0.6) }
}

// MARK: - Tabs

private struct GeneralSettings: View {
    @Environment(AppModel.self) private var model
    @AppStorage("playIntro") private var playIntro = true
    @AppStorage("introSound") private var introSound = true

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            introCard
            UpdateSettings()
        }
    }

    private var introCard: some View {
        SettingsCard(footer: "Click or press any key to skip the intro. It never plays when Reduce Motion is on.") {
            SettingRow(title: "Play intro when Plenty opens", detail: "A short animation of the logo.") {
                Toggle("", isOn: $playIntro).toggleStyle(.switch).labelsHidden()
            }
            if IntroSound.url != nil {
                RowDivider()
                SettingRow(title: "Play sound with the intro") {
                    Toggle("", isOn: $introSound).toggleStyle(.switch).labelsHidden()
                }
                .disabled(!playIntro)
            }
            RowDivider()
            SettingRow(title: "Watch the intro again") {
                TintedButton(title: "Replay", icon: "refresh-cw", color: PageTheme.memory.primary) {
                    model.replayIntro()
                }
            }
        }
    }
}

private struct UpdateSettings: View {
    @Environment(Updater.self) private var updater

    var body: some View {
        @Bindable var updater = updater

        SettingsCard(footer: "To check, Plenty asks GitHub for the newest release. It sends nothing about you or this Mac.") {
            SettingRow(title: "Check for updates", detail: lastChecked) {
                Picker("", selection: $updater.frequency) {
                    ForEach(UpdateFrequency.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
            }
            RowDivider()
            SettingRow(title: status.title, detail: status.detail) {
                if updater.available != nil {
                    TintedButton(title: "Download", icon: "circle-arrow-down", color: PageTheme.memory.primary) {
                        updater.download()
                    }
                } else if updater.isChecking {
                    ProgressView().controlSize(.small)
                } else {
                    TintedButton(title: "Check Now", icon: "refresh-cw", color: PageTheme.memory.primary) {
                        updater.checkNow()
                    }
                }
            }
        }
    }

    private var lastChecked: String {
        guard let date = updater.lastChecked else { return "Not checked yet." }
        return "Last checked " + date.formatted(.relative(presentation: .named)) + "."
    }

    private var status: (title: String, detail: String?) {
        if let release = updater.available {
            return ("Plenty \(release.version) is available", "You have \(updater.currentVersion).")
        }
        return ("Plenty \(updater.currentVersion)", updater.isChecking ? "Checking…" : nil)
    }
}

private struct CleanupSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        VStack(alignment: .leading, spacing: 20) {
            SettingsCard {
                SettingRow(title: "Offer crash reports older than",
                           detail: "Newer reports can help an app's developer fix a crash.") {
                    Stepper(value: $model.crashReportDays, in: 7...365, step: 7) {
                        Text("\(model.crashReportDays) days").monospacedDigit()
                    }
                    .fixedSize()
                }
            }

            SettingsCard(footer: "Plenty skips these apps' caches, logs and other files in every scan.") {
                HStack {
                    Text("Never clean these apps")
                        .font(.headline)
                    Spacer()
                    TintedButton(title: "Add app…", icon: "plus", color: PageTheme.memory.primary) { chooseApp() }
                }
                .padding(.vertical, 12)

                if model.excludedApps.isEmpty {
                    RowDivider()
                    Text("No apps yet. Add one to keep its files out of Cleanup.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 12)
                }
                ForEach(model.excludedApps) { app in
                    RowDivider()
                    HStack(spacing: 12) {
                        AppIconView(path: app.path, fallback: "app-window", size: 26)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(app.name)
                            Text(app.bundleID)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            model.excludedApps.removeAll { $0.id == app.id }
                        } label: {
                            Icon("x", size: 13, weight: 2.4)
                                .foregroundStyle(.secondary)
                                .frame(width: 26, height: 26)
                                .background(Color.primary.opacity(0.06), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .help("Clean \(app.name) again")
                    }
                    .padding(.vertical, 8)
                }
            }
        }
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.title = "Choose apps Plenty should never clean"
        panel.prompt = "Add"
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK else { return }
        panel.urls.forEach { model.excludeApp(at: $0) }
    }
}

private struct PrivacySettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            SettingsCard(footer: "Optional. Plenty needs it only to measure and empty the Trash. It never reads your documents, mail or messages.") {
                SettingRow(title: "Full Disk Access") {
                    HStack(spacing: 10) {
                        StatusLamp(color: model.hasFullDiskAccess ? Palette.green : Palette.slate)
                        Text(model.hasFullDiskAccess ? "On" : "Off")
                            .foregroundStyle(.secondary)
                        if !model.hasFullDiskAccess {
                            TintedButton(title: "Open Settings…", icon: "lock-open", color: Palette.amber) {
                                model.openFullDiskAccessSettings()
                            }
                        }
                    }
                }
            }

            SettingsCard {
                HStack(alignment: .top, spacing: 14) {
                    TintedIcon(icon: "shield-check", color: Palette.green, size: 34)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Your data stays on this Mac")
                            .font(.headline)
                        Text("Plenty has no accounts, no analytics and no tracking. Everything it measures and every cleanup stays on this Mac. The only time it goes online is to ask GitHub whether a new version is out, which you can turn off in General.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.vertical, 14)
            }
        }
    }
}

private struct AboutSettings: View {
    var body: some View {
        VStack(spacing: 14) {
            PlentyMark(size: 72, ghost: Palette.hex(0xA98BFF).opacity(0.3))
                .shadow(color: Palette.violet.opacity(0.6), radius: 18)
                .padding(.top, 6)
            Text(Brand.name)
                .font(.readout(28, weight: .bold))
            Text(Brand.tagline)
                .foregroundStyle(.secondary)
            HStack(spacing: 18) {
                label("Version", Brand.version)
                Rectangle().fill(.primary.opacity(0.12)).frame(width: 1, height: 28)
                label("Safety rules", "v\(Rules.builtIn.version)")
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
            .glassSurface(cornerRadius: 14)
            .padding(.top, 4)
            Text("Measures with real numbers, never a score. Moves files to the Trash so every cleanup can be undone.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
            HStack(spacing: 10) {
                TintedButton(title: "plenty.klar.run", icon: "globe", color: PageTheme.memory.primary) {
                    NSWorkspace.shared.open(Brand.website)
                }
                TintedButton(title: "Source code", icon: "code", color: PageTheme.memory.primary) {
                    NSWorkspace.shared.open(Brand.source)
                }
            }
            .padding(.top, 4)
            HStack(spacing: 4) {
                Text("Free and open source under the MIT licence. Made by")
                Link(Brand.maker, destination: Brand.makerURL)
                    .foregroundStyle(PageTheme.memory.primary)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 6)
    }

    private func label(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.callout.weight(.semibold)).monospacedDigit()
        }
    }
}
