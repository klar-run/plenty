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
        let byCategory = CategoryID.cleanupCategories.compactMap { category -> (CategoryID, Int64, Int)? in
            let members = items.filter { $0.category == category }
            return members.isEmpty ? nil : (category, members.reduce(0) { $0 + $1.size }, members.count)
        }
        let theme: PageTheme = permanently ? .danger : .cleanup

        VStack(alignment: .leading, spacing: 22) {
            // What's about to happen, in numbers.
            VStack(alignment: .leading, spacing: 6) {
                Text("Ready to clean")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(Bytes.format(model.selectedBytes))
                        .font(.readout(36, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(theme.gradient)
                    Text(items.count == 1 ? "in 1 item" : "in \(items.count) items")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
            }

            VStack(spacing: 0) {
                ForEach(Array(byCategory.enumerated()), id: \.element.0) { index, entry in
                    if index > 0 { Divider().padding(.leading, 46) }
                    HStack(spacing: 12) {
                        CategoryIcon(category: entry.0, size: 26)
                        Text(entry.0.info.title)
                        Text(entry.2 == 1 ? "1 item" : "\(entry.2) items")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(Bytes.format(entry.1)).monospacedDigit()
                    }
                    .padding(.vertical, 8)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
            .glassSurface(cornerRadius: 14)

            // How: a choice people should see, not a small toggle.
            HStack(spacing: 12) {
                ChoiceCard(icon: "undo-2", title: "Move to the Trash", badge: "Recommended",
                           detail: "Undo anytime from History. The space is freed when the Trash is emptied.",
                           color: PageTheme.cleanup.primary, isOn: !permanently) { permanently = false }
                ChoiceCard(icon: "triangle-alert", title: "Delete permanently", badge: nil,
                           detail: "Frees the space now. This can't be undone.",
                           color: Palette.red, isOn: permanently) { permanently = true }
            }
            .fixedSize(horizontal: false, vertical: true)

            if includesTrash {
                IconLabel("Emptying the Trash is always permanent, whichever you choose.", icon: "triangle-alert")
                    .font(.callout)
                    .foregroundStyle(Palette.orange)
            }

            if !openApps.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(openApps.count == 1 ? "1 app is open" : "\(openApps.count) apps are open")
                            .font(.headline)
                        Spacer()
                        Text("\(Bytes.format(openBytes)) of the selection")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    FlowLayout(spacing: 6, lineSpacing: 6) {
                        ForEach(openApps) { app in
                            AppChip(icon: app.icon, name: app.name)
                        }
                    }
                    Text("Their caches can only be removed safely while they're closed.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    HStack(spacing: 12) {
                        ChoiceCard(icon: "shield-check", title: "Skip their files", badge: nil,
                                   detail: "Clean everything else. Nothing gets quit.",
                                   color: PageTheme.cleanup.primary, isOn: !quitOpenApps) { quitOpenApps = false }
                        ChoiceCard(icon: "refresh-cw", title: "Quit, clean, reopen", badge: nil,
                                   detail: "Like pressing ⌘Q. Some apps won't restore open tabs or windows.",
                                   color: Palette.amber, isOn: quitOpenApps) { quitOpenApps = true }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .glassSurface(cornerRadius: 14)
            }

            HStack(spacing: 10) {
                Spacer()
                TintedButton(title: "Cancel", color: .secondary) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                GradientPillButton(
                    title: permanently ? "Delete \(Bytes.format(model.selectedBytes)) permanently" : "Move \(Bytes.format(model.selectedBytes)) to Trash",
                    icon: permanently ? "trash" : "trash-2",
                    theme: theme
                ) {
                    let permanent = permanently, quit = quitOpenApps
                    dismiss()
                    Task { await model.clean(permanently: permanent, quitOpenApps: quit) }
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(28)
        .frame(width: 560)
        .background { AmbientBackground(theme: theme) }
        .animation(.easeOut(duration: 0.2), value: permanently)
        .animation(.easeOut(duration: 0.2), value: quitOpenApps)
    }
}

/// One option of a two-way choice, as a selectable card.
struct ChoiceCard: View {
    let icon: String
    let title: String
    let badge: String?
    let detail: String
    let color: Color
    let isOn: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    TintedIcon(icon: icon, color: color, size: 28)
                    Spacer(minLength: 4)
                    ZStack {
                        Circle().strokeBorder(isOn ? color : Color.primary.opacity(0.25), lineWidth: 1.5)
                        if isOn { Circle().fill(color).padding(4) }
                    }
                    .frame(width: 18, height: 18)
                }
                HStack(spacing: 6) {
                    Text(title).font(.headline)
                    if let badge {
                        Text(badge)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(color)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(color.opacity(0.15), in: Capsule())
                    }
                }
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(isOn ? color.opacity(0.1) : hovering ? Color.primary.opacity(0.05) : Color.primary.opacity(0.03), in: shape)
            .overlay(shape.strokeBorder(isOn ? color.opacity(0.7) : Color.primary.opacity(0.1), lineWidth: isOn ? 1.5 : 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(isOn ? .isSelected : [])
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
                .font(.readout(22, weight: .bold))

            HStack(alignment: .top, spacing: 0) {
                readout(label: inTrash >= session.removedBytes && inTrash > 0 ? "Moved to the Trash" : "Removed",
                        value: Bytes.format(session.removedBytes), detail: nil)
                if let before = session.availableBefore, let after = session.availableAfter {
                    let now = freedHere ? (model.disk?.available ?? after) : after
                    divider
                    readout(label: "Disk available before", value: Bytes.format(before), detail: nil)
                    divider
                    readout(label: freedHere ? "Disk available now" : "Disk available after", value: Bytes.format(now),
                            detail: CleanResultSheetText.change(now - before) + ", measured")
                }
            }
            .padding(.vertical, 16)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity)
            .glassSurface(cornerRadius: 14)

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
                DisclosureGroup {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(outcome.skipped) { item in
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.name).font(.callout)
                                    Text(item.reason).font(.caption).foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .padding(.top, 8)
                    }
                    .frame(maxHeight: 140)
                } label: {
                    IconLabel(outcome.skipped.count == 1 ? "1 item was skipped" : "\(outcome.skipped.count) items were skipped",
                              icon: "circle-alert")
                        .font(.callout.weight(.medium))
                }
                .padding(14)
                .glassSurface(cornerRadius: 12)
            }

            HStack(spacing: 10) {
                if inTrash > 0 {
                    TintedButton(title: "Show History", icon: "history", color: PageTheme.history.primary) {
                        dismiss()
                        model.route = .history
                    }
                }
                Spacer()
                GradientPillButton(title: "Done", theme: .cleanup) { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(28)
        .frame(width: 560)
        .background { AmbientBackground(theme: .cleanup) }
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

    private var divider: some View {
        Rectangle().fill(.primary.opacity(0.1)).frame(width: 1, height: 52)
    }

    private func readout(label: String, value: String, detail: String?) -> some View {
        VStack(spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.readout(19, weight: .bold))
                .monospacedDigit()
                .fixedSize()
            // Every column keeps a detail line, so labels and numbers line up across all three.
            Text(detail ?? " ")
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .lineLimit(1)
                .opacity(detail == nil ? 0 : 1)
        }
        .frame(minWidth: 0, maxWidth: .infinity)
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
