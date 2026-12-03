import AppKit
import PlentyCore
import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(Updater.self) private var updater
    @AppStorage("playIntro") private var playIntro = true
    @State private var showIntro = IntroGate.shouldShowAtLaunch
    @AppStorage("welcomed") private var welcomed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openSettings) private var openSettings

    /// Set by Settings → Replay, so the intro plays even when it's turned off at launch.
    @State private var replaying = false
    private var introVisible: Bool { showIntro && (playIntro || replaying) && !reduceMotion }

    var body: some View {
        @Bindable var model = model

        NavigationSplitView(columnVisibility: $model.columns) {
            SidebarRail()
                .navigationSplitViewColumnWidth(min: 200, ideal: 224, max: 280)
                .background { SidebarBackground() }
                .toolbar(removing: .sidebarToggle)
        } detail: {
            Group {
                switch model.route ?? .overview {
                case .overview: OverviewView()
                case .memory: MemoryView()
                case .cleanup: CleanupView()
                case .largeFiles: LargeFilesView()
                case .history: HistoryView()
                }
            }
            .ambientBackground((model.route ?? .overview).theme)
            .toolbarBackground(.hidden, for: .windowToolbar)
            .modifier(HiddenWindowTitle())
            .toolbar {
                ToolbarItem(placement: .navigation) {
                    Button {
                        model.toggleSidebar()
                    } label: {
                        Label("Sidebar", systemImage: "sidebar.left")
                    }
                    .help(model.columns == .detailOnly ? "Show sidebar (⌃⌘S)" : "Hide sidebar (⌃⌘S)")
                }
            }
        }
        .environment(\.pageTheme, (model.route ?? .overview).theme)
        .overlay {
            if introVisible {
                IntroView {
                    showIntro = false
                    replaying = false
                }
            }
        }
        // The toolbar sits above any overlay, so hide it while the intro plays.
        .toolbar(introVisible ? .hidden : .automatic, for: .windowToolbar)
        .sheet(isPresented: Binding(
            get: { !welcomed && !introVisible && IntroGate.showsWelcome },
            set: { if !$0 { welcomed = true } }
        )) {
            WelcomeSheet { welcomed = true }
        }
        .sheet(isPresented: Binding(
            get: { updater.isShowingSheet && !introVisible && (welcomed || !IntroGate.showsWelcome) },
            set: { if !$0 { updater.dismissSheet() } }
        )) {
            UpdateSheet()
                .environment(updater)
        }
        .onChange(of: model.introReplay) {
            replaying = true
            showIntro = true
        }
        .task {
            #if DEBUG
            // PLENTY_SETTINGS=<tab> opens Settings on that tab (general, cleanup, privacy, about).
            if ProcessInfo.processInfo.environment["PLENTY_SETTINGS"] != nil { openSettings() }
            #endif
            updater.start()
            await model.start()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refreshPermissions()
            // Coming back to the app: re-measure if the numbers are more than 2 minutes old.
            if let measured = model.lastMeasured, Date().timeIntervalSince(measured) > 120 {
                Task { await model.diagnose() }
            }
        }
        .task {
            // Keep the numbers fresh while Plenty is in use.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(300))
                if NSApp.isActive { await model.diagnose() }
            }
        }
        .alert("Something went wrong", isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}

/// The sidebar: the logo, then each section with its live reading, so you can see the
/// state of the Mac without opening anything.
private struct SidebarRail: View {
    @Environment(AppModel.self) private var model
    @Environment(Updater.self) private var updater

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The mark has 12% built-in margin; pull it left so it lines up with the icon tiles.
            PlentyLogo()
                .padding(.leading, 17)
                .padding(.trailing, 20)
                .padding(.top, 4)
                .padding(.bottom, 20)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    group("Status", [(.overview, "1"), (.memory, "2")])
                    group("Free up space", [(.cleanup, "3"), (.largeFiles, "4")])
                    group(nil, [(.history, "5")])
                }
                .padding(.horizontal, 10)
            }
            .scrollIndicators(.never)
            if let release = updater.available {
                UpdateHint(release: release)
            }
            if !model.hasFullDiskAccess { FullDiskAccessHint() }
        }
        .animation(.snappy(duration: 0.3), value: updater.available?.version)
    }

    private func group(_ title: String?, _ routes: [(Route, KeyEquivalent)]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            if let title {
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 3)
            }
            ForEach(routes, id: \.0) { route, key in
                RailItem(route: route, shortcut: key)
            }
        }
    }
}

private struct RailItem: View {
    @Environment(AppModel.self) private var model
    let route: Route
    let shortcut: KeyEquivalent
    @State private var hovering = false

    var body: some View {
        let selected = (model.route ?? .overview) == route
        let theme = route.theme
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)

        Button {
            model.route = route
        } label: {
            HStack(spacing: 11) {
                IconTile(glyph: route.glyph, theme: theme, size: 26)
                VStack(alignment: .leading, spacing: 3) {
                    Text(route.title)
                        .fontWeight(selected ? .semibold : .regular)
                        .foregroundStyle(selected ? .primary : .secondary)
                        .lineLimit(1)
                    if let reading {
                        Text(reading)
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(selected ? theme.primary : Color.secondary)
                            .lineLimit(1)
                    }
                    if let level {
                        SegmentedMeter(layers: [MeterLayer(value: level, colors: [theme.primary, theme.secondary])],
                                       segments: 26, spacing: 1.5, corner: 1, glow: false)
                            .frame(height: 3)
                            .opacity(selected ? 1 : 0.7)
                            .padding(.top, 2)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background {
                if selected {
                    shape.fill(theme.primary.opacity(0.13))
                        .overlay(shape.strokeBorder(theme.primary.opacity(0.28), lineWidth: 1))
                } else if hovering {
                    shape.fill(Color.primary.opacity(0.05))
                }
            }
            .overlay(alignment: .leading) {
                if selected {
                    Capsule()
                        .fill(theme.gradient)
                        .frame(width: 3, height: 20)
                        .shadow(color: theme.primary.opacity(0.8), radius: 4)
                        .offset(x: -6)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .keyboardShortcut(shortcut, modifiers: .command)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: selected)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(route.title)
        .accessibilityValue(reading ?? "")
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
    }

    /// The section's live measurement, shown beside its name.
    private var reading: String? {
        switch route {
        case .overview:
            return model.disk.map { Bytes.format($0.available) + " free" }
        case .memory:
            return model.memory?.pressure.label
        case .cleanup:
            guard let result = model.scanResult, !model.isScanning else { return nil }
            return result.totalBytes > 0 ? Bytes.format(result.totalBytes) : "Clean"
        case .largeFiles:
            guard model.largeFilesScanned, !model.isScanningLargeFiles else { return nil }
            return model.largeFiles.count == 1 ? "1 file" : "\(model.largeFiles.count) files"
        case .history:
            let inTrash = model.sessions.reduce(Int64(0)) { $0 + $1.bytesInTrash }
            return inTrash > 0 ? Bytes.format(inTrash) + " in Trash" : nil
        }
    }

    /// A level for sections that measure something with a full scale.
    private var level: Double? {
        switch route {
        case .overview: model.disk.map { min(1, max(0, $0.usedFraction)) }
        case .memory: model.memory.map { min(1, Double($0.used) / Double(max($0.physical, 1))) }
        default: nil
        }
    }
}

private struct FullDiskAccessHint: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label { Text("Full Disk Access is off") } icon: { Icon("lock", size: 13, weight: 2.4).foregroundStyle(PageTheme.largeFiles.gradient) }
                .font(.callout.weight(.medium))
            Text("Optional. Needed only to measure and empty the Trash.")
                .font(.caption)
                .foregroundStyle(.secondary)
            TintedButton(title: "Open Settings…", icon: "lock-open", color: Palette.amber) { model.openFullDiskAccessSettings() }
                .padding(.top, 2)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(cornerRadius: 12)
        .padding(10)
    }
}

/// Whether the opening intro plays on this launch.
enum IntroGate {
    /// The one-time welcome. Debug screenshots of a page skip it unless PLENTY_WELCOME is set.
    static var showsWelcome: Bool {
        #if DEBUG
        let env = ProcessInfo.processInfo.environment
        if env["PLENTY_WELCOME"] != nil { return true }
        if env["PLENTY_ROUTE"] != nil || env["PLENTY_INTRO_T"] != nil { return false }
        #endif
        return true
    }

    static var shouldShowAtLaunch: Bool {
        #if DEBUG
        // Screenshots of a page (PLENTY_ROUTE) skip the intro, unless a frame is requested.
        let env = ProcessInfo.processInfo.environment
        if env["PLENTY_INTRO_T"] != nil { return true }
        if env["PLENTY_ROUTE"] != nil { return false }
        #endif
        return true
    }
}
