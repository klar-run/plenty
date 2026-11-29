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
                List {
                    ForEach(model.sessions.reversed()) { session in
                        Section {
                            ForEach(session.items) { item in
                                HistoryRow(item: item, session: session)
                            }
                        } header: {
                            SessionHeader(session: session, onPurge: { sessionToPurge = session })
                        }
                    }
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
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

private struct SessionHeader: View {
    @Environment(AppModel.self) private var model
    let session: CleanSession
    let onPurge: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(session.date.formatted(date: .abbreviated, time: .shortened))
                    .font(.headline)
                    .foregroundStyle(.primary)
                Text(summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if session.bytesInTrash > 0 {
                Button("Restore All") { model.restoreAll(in: session) }
                    .controlSize(.small)
                Button("Free Space…", action: onPurge)
                    .controlSize(.small)
                    .help("Delete these items from the Trash permanently")
            }
        }
        .padding(.vertical, 6)
        .textCase(nil)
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
            Button("Restore") { model.restore(item, in: session) }
                .controlSize(.small)
        }
    }
}
