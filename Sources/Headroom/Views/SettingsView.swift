import HeadroomCore
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("playIntro") private var playIntro = true
    @AppStorage("introSound") private var introSound = true

    var body: some View {
        @Bindable var model = model

        Form {
            Section {
                Toggle("Play intro when Headroom opens", isOn: $playIntro)
                if IntroSound.url != nil {
                    Toggle("Play sound with the intro", isOn: $introSound)
                        .disabled(!playIntro)
                }
            } header: {
                Text("General")
            } footer: {
                Text("A five-second animation. Click or press any key to skip it. It never plays when Reduce Motion is on.")
            }

            Section("Cleanup") {
                Stepper(value: $model.crashReportDays, in: 7...365, step: 7) {
                    LabeledContent("Offer crash reports older than", value: "\(model.crashReportDays) days")
                }
            }

            Section {
                LabeledContent("Full Disk Access") {
                    HStack(spacing: 8) {
                        StatusDot(color: model.hasFullDiskAccess ? .green : .secondary)
                        Text(model.hasFullDiskAccess ? "On" : "Off")
                        if !model.hasFullDiskAccess {
                            Button("Open Settings…") { model.openFullDiskAccessSettings() }
                        }
                    }
                }
            } header: {
                Text("Permissions")
            } footer: {
                Text("Optional. Headroom needs it only to measure and empty the Trash. It never reads your documents, mail or messages.")
            }

            Section {
                LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev")
                LabeledContent("Safety rules", value: "v\(Rules.builtIn.version)")
            } footer: {
                Text("\(Brand.name): \(Brand.tagline)")
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .onAppear { model.refreshPermissions() }
    }
}
