import AppKit
import HeadroomCore
import SwiftUI

struct HistoryView: View {
    @Environment(AppModel.self) private var model
    @State private var sessionToPurge: CleanSession?

    var body: some View {
        Group {
            if model.sessions.isEmpty {
                EmptyState(icon: "history", theme: .history, title: "No cleanups yet",
                           message: "Everything Headroom removes is listed here. Items moved to the Trash can be put back.")
            } else {
                // One card per cleanup, scrolling as a unit. (A List pins its section headers on
                // a grey band and slides rows under them.)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        ForEach(model.sessions.reversed()) { session in
                            SessionCard(session: session, onPurge: { sessionToPurge = session })
                        }
                    }
                    .padding(32)
                    .frame(maxWidth: 940, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .topScrollFade()
        .navigationTitle("History")
        .confirmationDialog(
            "Delete these items from the Trash permanently?",
            isPresented: Binding(get: { sessionToPurge != nil }, set: { if !$0 { sessionToPurge = nil } }),
            presenting: sessionToPurge
        ) { session in
            Button("Delete \(Bytes.format(session.bytesInTrash)) Permanently", role: .destructive) {
                model.purge(session)
            }
        } message: { _ in
            Text("This frees the space now. The items can't be restored afterwards.")
        }
    }
}

private struct SessionCard: View {
    let session: CleanSession
    let onPurge: () -> Void
    @State private var showAll = false

    /// Long cleanups show this many items until expanded.
    private static let preview = 8

    var body: some View {
        let items = showAll ? session.items : Array(session.items.prefix(Self.preview))

        VStack(alignment: .leading, spacing: 0) {
            SessionHeader(session: session, onPurge: onPurge)
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 12)
            ForEach(items) { item in
                Divider().padding(.leading, 56)
                HistoryRow(item: item, session: session)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
            }
            if session.items.count > Self.preview {
                Divider()
                Button {
                    withAnimation(.snappy(duration: 0.25)) { showAll.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Text(showAll ? "Show fewer" : "Show all \(session.items.count) items")
                        Icon("chevron-right", size: 13, weight: 2.4)
                            .rotationEffect(.degrees(showAll ? -90 : 90))
                    }
                    .font(.callout.weight(.medium))
                    .foregroundStyle(PageTheme.history.primary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .glassSurface(cornerRadius: 16)
    }
}

private struct SessionHeader: View {
    @Environment(AppModel.self) private var model
    let session: CleanSession
    let onPurge: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(session.date.formatted(date: .abbreviated, time: .shortened))
                    .font(.readout(15, weight: .bold))
                    .foregroundStyle(.primary)
                Text(summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if session.bytesInTrash > 0 {
                TintedButton(title: "Restore all", icon: "undo-2", color: PageTheme.history.primary) {
                    model.restoreAll(in: session)
                }
                TintedButton(title: "Free space…", icon: "trash-2", color: Palette.coral, action: onPurge)
                    .help("Delete these items from the Trash permanently")
            }
        }

    }

    private var summary: String {
        let count = session.items.count
        var parts = ["\(count) \(count == 1 ? "item" : "items")", Bytes.format(session.removedBytes)]
        parts.append(session.mode == .moveToTrash ? "moved to Trash" : "deleted permanently")
        if let measured = session.measuredFreed {
            parts.append("disk available \(CleanResultSheetText.change(measured)) (measured)")
        }
        return parts.joined(separator: " · ")
    }
}

private struct HistoryRow: View {
    @Environment(AppModel.self) private var model
    let item: RemovedItem
    let session: CleanSession

    var body: some View {
        HStack(spacing: 10) {
            CategoryIcon(category: item.category, size: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.name).lineLimit(1)
                Text(item.originalPath)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 16)
            Text(Bytes.format(item.size))
                .monospacedDigit()
                .foregroundStyle(.secondary)
            status.frame(width: 120, alignment: .trailing)
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private var status: some View {
        if item.restoredAt != nil {
            IconLabel("Restored", icon: "undo-2").foregroundStyle(Palette.green).font(.caption.weight(.semibold))
        } else if item.purgedAt != nil || item.trashedPath == nil {
            Text("Deleted").foregroundStyle(.secondary).font(.caption)
        } else {
            TintedButton(title: "Restore", icon: "undo-2", color: PageTheme.history.primary) {
                model.restore(item, in: session)
            }
        }
    }
}
