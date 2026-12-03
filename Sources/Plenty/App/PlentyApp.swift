import AppKit
import PlentyCore
import SwiftUI

@main
struct PlentyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel()
    @State private var updater = Updater()

    init() {
        BrandFont.register()
        #if DEBUG
        IntroExporter.runIfRequested()
        GlyphSheetExporter.runIfRequested()
        #endif
    }

    var body: some Scene {
        Window(Brand.name, id: "main") {
            ContentView()
                .environment(model)
                .environment(updater)
                .frame(minWidth: 860, minHeight: 580)
                .tint(Brand.tint)
        }
        .defaultSize(width: 980, height: 680)
        .windowToolbarStyle(.unified)
        .commands {
            AboutCommand()
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") { updater.checkNow() }
                    .disabled(updater.isChecking)
            }
            CommandGroup(replacing: .newItem) {}
            CommandGroup(replacing: .help) {
                Link("\(Brand.name) Website", destination: Brand.website)
                Link("Source Code on GitHub", destination: Brand.source)
                Link("Report a Problem…", destination: Brand.source.appendingPathComponent("issues/new"))
            }
            CommandGroup(replacing: .sidebar) {
                Button(model.columns == .detailOnly ? "Show Sidebar" : "Hide Sidebar") { model.toggleSidebar() }
                    .keyboardShortcut("s", modifiers: [.control, .command])
            }
            CommandMenu("Mac") {
                Button("Measure Again") { Task { await model.diagnose() } }
                    .keyboardShortcut("r")
                    .disabled(model.isDiagnosing)
                Button("Scan for Cleanup") {
                    model.route = .cleanup
                    Task { await model.scan() }
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])
                .disabled(model.isScanning || model.isCleaning)
            }
        }

        Settings {
            SettingsView()
                .environment(model)
                .environment(updater)
                .tint(Brand.tint)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

enum Brand {
    static let name = "Plenty"
    static let tagline = "Space and speed, measured."
    static let website = URL(string: "https://plenty.klar.run")!
    static let source = URL(string: "https://github.com/klar-run/plenty")!
    static let maker = "Qtech.ee"
    static let makerURL = URL(string: "https://qtech.ee")!
    /// "0.1.0", from Info.plist. Debug runs outside the app bundle say "dev".
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }
    /// Plenty Teal. Used sparingly: tint, primary actions, the app icon.
    static let tint = Palette.teal
}

/// Plenty → About Plenty opens Settings on its About tab instead of the stock panel.
struct AboutCommand: Commands {
    @Environment(\.openSettings) private var openSettings

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About \(Brand.name)") {
                UserDefaults.standard.set(SettingsView.Tab.about.rawValue, forKey: "settingsTab")
                openSettings()
            }
        }
    }
}
