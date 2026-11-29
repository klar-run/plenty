import AppKit
import HeadroomCore
import SwiftUI

struct CleanConfirmSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var permanently = false
    /// Skipping is the default: quitting a browser mid-work can lose tabs.
    @State private var quitOpenApps = false

    var body: some View {
        let items = model.selectedItems
        let openApps = model.openApps(for: items)
        let openBytes = model.bytes(ownedBy: openApps, in: items)
        let includesTrash = items.contains { $0.category == .trash }
        let categories = Set(items.map(\.category))
        let categoryNames = CategoryID.cleanupCategories.filter(categories.contains).map(\.info.title)

        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .top, spacing: 14) {
                Icon(permanently ? "trash" : "trash-2", size: 22, weight: 2.2)
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(permanently ? PageTheme.danger.gradient : PageTheme.cleanup.gradient,
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .shadow(color: (permanently ? Palette.red : PageTheme.cleanup.primary).opacity(0.45), radius: 6, y: 3)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Clean \(Bytes.format(model.selectedBytes))?")
                        .font(.title3.weight(.semibold))
                    Text("\(items.count == 1 ? "1 item" : "\(items.count) items") from \(ListFormatter.localizedString(byJoining: categoryNames)).")
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(permanently ? "Deleted permanently" : "Moved to the Trash")
                        Text(permanently
                             ? "Frees the space now. This can't be undone."
                             : "Restore anything from History. The space is freed when the Trash is emptied.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Icon(permanently ? "triangle-alert" : "undo-2", size: 18, weight: 2.2)
                        .foregroundStyle(permanently ? Palette.red : Palette.green)
                }

                Toggle("Delete permanently instead", isOn: $permanently)
                    .padding(.leading, 28)

                if includesTrash {
                    IconLabel("Emptying the Trash is always permanent.", icon: "triangle-alert")
                        .font(.callout)
                        .foregroundStyle(Palette.orange)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            if !openApps.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text(openApps.count == 1 ? "1 app is open" : "\(openApps.count) apps are open")
                        .font(.headline)
                    Text("\(Bytes.format(openBytes)) of the selection belongs to these apps. Their caches can only be removed safely while they're closed.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    FlowLayout(spacing: 6, lineSpacing: 6) {
                        ForEach(openApps) { app in
                            AppChip(icon: app.icon, name: app.name)
                        }
                    }
                    Picker("", selection: $quitOpenApps) {
                        Text("Skip their files").tag(false)
                        Text("Quit them, clean, then reopen them").tag(true)
                    }
                    .pickerStyle(.radioGroup)
                    .labelsHidden()
                    if quitOpenApps {
                        Text("Like pressing ⌘Q. Apps may ask you to save, and some won't restore open tabs or windows.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.leading, 20)
                    }
                }
            }

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(permanently ? "Delete Permanently" : "Move to Trash") {
                    let permanent = permanently, quit = quitOpenApps
                    dismiss()
                    Task { await model.clean(permanently: permanent, quitOpenApps: quit) }
                }
                .buttonStyle(.borderedProminent)
                .tint(permanently ? Palette.red : Brand.tint)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 500)
    }
}

struct CleanResultSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let outcome: CleanOutcome
    @State private var isConfirmingEmpty = false
    /// Set once the user frees the space from this sheet, so we show the new measurement.
    @State private var freedHere = false

    var body: some View {
        // Read the live session: emptying the Trash from here updates it.
        let session = model.sessions.first { $0.id == outcome.session.id } ?? outcome.session
        let inTrash = session.bytesInTrash

        VStack(spacing: 20) {
            SuccessMark(theme: .cleanup, isWarning: session.items.isEmpty)
                .padding(.top, 4)

            Text(title(session: session, inTrash: inTrash))
                .font(.title2.weight(.semibold))

            Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 8) {
                GridRow {
                    Text(inTrash >= session.removedBytes && inTrash > 0 ? "Size moved to the Trash" : "Size of removed items")
                        .foregroundStyle(.secondary)
                    Text(Bytes.format(session.removedBytes)).monospacedDigit()
                }
                if let before = session.availableBefore, let after = session.availableAfter {
                    GridRow {
                        Text("Disk available before").foregroundStyle(.secondary)
                        Text(Bytes.format(before)).monospacedDigit()
                    }
                    GridRow {
                        Text("Disk available after").foregroundStyle(.secondary)
                        HStack(spacing: 6) {
                            Text(Bytes.format(after)).monospacedDigit()
                            Text("(\(CleanResultSheetText.change(after - before)), measured)")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                    if freedHere, let now = model.disk?.available {
                        GridRow {
                            Text("Disk available now").foregroundStyle(.secondary)
                            HStack(spacing: 6) {
                                Text(Bytes.format(now)).monospacedDigit().fontWeight(.semibold)
                                Text("(\(CleanResultSheetText.change(now - before)), measured)")
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                        }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity)
            .glassSurface(cornerRadius: 12)

            if inTrash > 0 {
                trashCard(inTrash: inTrash)
            }

            if let note = explanation(session: session, inTrash: inTrash) {
                Text(note)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            if !outcome.skipped.isEmpty {
                DisclosureGroup("\(outcome.skipped.count) skipped") {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(outcome.skipped) { item in
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.name).font(.callout)
                                    Text(item.reason).font(.caption).foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .padding(.top, 6)
                    }
                    .frame(maxHeight: 140)
                }
            }

            HStack {
                if inTrash > 0 {
                    Button("Show History") {
                        dismiss()
                        model.route = .history
                    }
                }
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 460)
        .task { await model.measureTrash() }
        .confirmationDialog("Empty the Trash?", isPresented: $isConfirmingEmpty, titleVisibility: .visible) {
            if let total = model.trashBytes, total > inTrashNow {
                Button("Empty Entire Trash (\(Bytes.format(total)))", role: .destructive) {
                    Task {
                        await model.emptyTrash()
                        freedHere = true
                    }
                }
                Button("Delete Only This Cleanup (\(Bytes.format(inTrashNow)))", role: .destructive) {
                    purgeThisCleanup()
                }
            } else {
                Button("Empty Trash (\(Bytes.format(model.trashBytes ?? inTrashNow)))", role: .destructive) {
                    if model.trashBytes != nil {
                        Task {
                            await model.emptyTrash()
                            freedHere = true
                        }
                    } else {
                        purgeThisCleanup()
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Items are deleted permanently. You can't restore them from History afterwards.")
        }
    }

    private var liveSession: CleanSession {
        model.sessions.first { $0.id == outcome.session.id } ?? outcome.session
    }

    private var inTrashNow: Int64 { liveSession.bytesInTrash }

    private func purgeThisCleanup() {
        model.purge(liveSession)
        freedHere = true
    }

    /// What's sitting in the Trash, and the one action that turns it into free space.
    private func trashCard(inTrash: Int64) -> some View {
        HStack(spacing: 12) {
            TintedIcon(icon: "trash-2", color: Palette.coral, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text("In the Trash")
                    .font(.callout.weight(.semibold))
                Group {
                    if let total = model.trashBytes, total > inTrash {
                        Text("\(Bytes.format(inTrash)) from this cleanup · \(Bytes.format(total)) in total")
                    } else if let total = model.trashBytes {
                        Text("\(Bytes.format(max(total, inTrash))), all from this cleanup")
                    } else {
                        Text("\(Bytes.format(inTrash)) from this cleanup")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            }
            Spacer(minLength: 8)
            if model.isEmptyingTrash {
                ProgressView().controlSize(.small)
            } else {
                TintedButton(title: "Empty Trash…", icon: "trash-2", color: Palette.coral) {
                    isConfirmingEmpty = true
                }
            }
        }
        .padding(14)
        .glassSurface(cornerRadius: 12)
    }

    private func title(session: CleanSession, inTrash: Int64) -> String {
        let count = session.items.count
        if count == 0 { return "Nothing was removed" }
        let noun = count == 1 ? "item" : "items"
        if inTrash > 0, inTrash >= session.removedBytes {
            return "Moved \(count) \(noun) to the Trash"
        }
        return "Removed \(count) \(noun)"
    }

    /// Explains the gap between the files' size and the measured change in free space.
    private func explanation(session: CleanSession, inTrash: Int64) -> String? {
        if inTrash > 0 {
            return "The space isn't free until the Trash is emptied. Until then you can restore anything from History."
        }
        if let measured = session.measuredFreed, session.removedBytes > 0,
           Double(measured) < Double(session.removedBytes) * 0.8 {
            return "macOS freed less than the files' size. Some of the data may be shared with other files (APFS clones), or held by a local Time Machine snapshot until macOS needs the space. Other apps also write to disk while you clean."
        }
        return nil
    }
}

/// Wording for a measured change in free space.
enum CleanResultSheetText {
    /// Changes this small are other apps writing to disk while we cleaned, not the cleanup.
    /// Showing "−66 KB" next to "Removed" reads as if cleaning used space.
    static let noiseThreshold: Int64 = 10 * 1_000_000

    static func change(_ delta: Int64) -> String {
        abs(delta) < noiseThreshold ? "no change" : Bytes.signed(delta)
    }
}
