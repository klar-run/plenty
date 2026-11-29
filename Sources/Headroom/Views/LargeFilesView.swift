import AppKit
import HeadroomCore
import QuickLookUI
import SwiftUI

struct LargeFilesView: View {
    @Environment(AppModel.self) private var model
    @State private var selection = Set<LargeFile.ID>()
    @State private var sortOrder = [KeyPathComparator(\LargeFile.size, order: .reverse)]
    @State private var search = ""
    @State private var pendingICloud: [LargeFile] = []

    private static let thresholds: [(label: String, bytes: Int64)] = [
        ("Over 100 MB", 100_000_000), ("Over 500 MB", 500_000_000), ("Over 1 GB", 1_000_000_000), ("Over 5 GB", 5_000_000_000),
    ]

    var body: some View {
        @Bindable var model = model

        Group {
            if model.isScanningLargeFiles {
                ScanningRing(theme: .largeFiles, title: "Looking for large files",
                             detail: "Searching your home folder, skipping apps and app data")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if !model.largeFilesScanned {
                ActionLanding(
                    theme: .largeFiles,
                    title: "Large Files",
                    message: "Find big videos, disk images, archives and old downloads you may have forgotten.",
                    buttonTitle: "Find",
                    buttonIcon: "file-search",
                    points: [
                        ("user-round", "Only your own files"),
                        ("hand", "Nothing selected for you"),
                        ("undo-2", "Undo every removal"),
                    ]
                ) {
                    Task { await model.scanLargeFiles() }
                }
            } else if rows.isEmpty {
                if search.isEmpty {
                    EmptyState(icon: "circle-check", theme: .largeFiles, title: "No files \(thresholdLabel.lowercased())",
                               message: "Try a smaller size in the toolbar.")
                } else {
                    ContentUnavailableView.search(text: search)
                }
            } else {
                table
            }
        }
        .topScrollFade()
        .navigationTitle("Large Files")
        .pageStatus(subtitle)
        .searchable(text: $search, placement: .toolbar, prompt: "Filter")
        .toolbar {
            ToolbarItem {
                Picker("Size", selection: $model.largeFileMinimum) {
                    ForEach(Self.thresholds, id: \.bytes) { Text($0.label).tag($0.bytes) }
                }
                .pickerStyle(.menu)
                .help("Only show files larger than this")
                .onChange(of: model.largeFileMinimum) {
                    if model.largeFilesScanned { Task { await model.scanLargeFiles() } }
                }
            }
            ToolbarItem {
                Button {
                    Task { await model.scanLargeFiles() }
                } label: {
                    Label { Text("Scan Again") } icon: { Icon("refresh-cw", size: 15, weight: 2.2) }
                }
                .disabled(model.isScanningLargeFiles)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
        .animation(.snappy(duration: 0.2), value: model.largeFileNotice?.id)
        .confirmationDialog(
            "Delete from iCloud Drive?",
            isPresented: Binding(get: { !pendingICloud.isEmpty }, set: { if !$0 { pendingICloud = [] } })
        ) {
            Button("Move to Trash", role: .destructive) {
                let files = pendingICloud
                pendingICloud = []
                Task { await model.trash(files) }
            }
        } message: {
            Text("Some of these files are stored in iCloud Drive. Moving them to the Trash removes them from all your devices.")
        }
    }

    // MARK: - Table

    private var table: some View {
        Table(rows, selection: $selection, sortOrder: $sortOrder) {
            TableColumn("Name", value: \.name) { file in
                HStack(spacing: 8) {
                    FileIcon(path: file.url.path)
                    Text(file.name).lineLimit(1).truncationMode(.middle)
                    if file.isInICloud {
                        Icon("cloud", size: 14, weight: 2.2)
                            .foregroundStyle(.secondary)
                            .help("Stored in iCloud Drive")
                    }
                }
            }
            .width(min: 220, ideal: 320)

            TableColumn("Size", value: \.size) { file in
                Text(Bytes.format(file.size)).monospacedDigit()
            }
            .width(min: 70, ideal: 80)

            TableColumn("Last Opened", value: \.lastUsedSortKey) { file in
                Text(lastUsed(file)).foregroundStyle(.secondary)
            }
            .width(min: 90, ideal: 110)

            TableColumn("Where", value: \.url.path) { file in
                Text(location(file))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.head)
                    .help(file.url.deletingLastPathComponent().path)
            }
            .width(min: 100, ideal: 180)

            TableColumn("Kind", value: \.kind) { file in
                Text(file.kind).foregroundStyle(.secondary).lineLimit(1)
            }
            .width(min: 70, ideal: 110)

            TableColumn("") { file in
                HStack(spacing: 2) {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([file.url])
                    } label: {
                        Icon("search", size: 14, weight: 2.2)
                    }
                    .help("Show in Finder")
                    Button {
                        request([file])
                    } label: {
                        Icon("trash-2", size: 14, weight: 2.2).foregroundStyle(Palette.coral)
                    }
                    .help("Move to Trash")
                }
                .buttonStyle(.borderless)
            }
            .width(52)
        }
        .scrollContentBackground(.hidden)
        .contextMenu(forSelectionType: LargeFile.ID.self) { ids in
            let files = model.largeFiles.filter { ids.contains($0.id) }
            Button("Open") { files.forEach { NSWorkspace.shared.open($0.url) } }
            Button("Quick Look") { QuickLook.show(files.map(\.url)) }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(files.map(\.url)) }
            Divider()
            Button(files.count == 1 ? "Move to Trash" : "Move \(files.count) Files to Trash") { request(files) }
        } primaryAction: { ids in
            QuickLook.show(model.largeFiles.filter { ids.contains($0.id) }.map(\.url))
        }
    }

    // MARK: - Bottom bar

    @ViewBuilder
    private var bottomBar: some View {
        if let notice = model.largeFileNotice {
            NoticeBar(icon: "trash-2", message: notice.message + " Empty the Trash to free the space.") {
                Button("Undo") { model.undoLargeFileNotice() }
                Button {
                    model.largeFileNotice = nil
                } label: {
                    Icon("x", size: 14, weight: 2.4)
                }
                .buttonStyle(.borderless)
                .help("Dismiss")
            }
        } else if !selectedFiles.isEmpty {
            NoticeBar(icon: "circle-check",
                      message: "\(selectedFiles.count) selected · \(Bytes.format(selectedFiles.reduce(0) { $0 + $1.size }))") {
                Button("Move to Trash") { request(selectedFiles) }
                    .buttonStyle(.borderedProminent)
            }
        } else if !model.largeFileDeniedFolders.isEmpty {
            NoticeBar(icon: "lock", message: "macOS didn't allow access to \(model.largeFileDeniedFolders.count) folder(s), so they weren't searched.") {
                Button("Allow Access…") { model.openFullDiskAccessSettings() }
            }
        }
    }

    // MARK: - Helpers

    private var rows: [LargeFile] {
        let filtered = search.isEmpty ? model.largeFiles : model.largeFiles.filter {
            $0.name.localizedCaseInsensitiveContains(search) || $0.url.path.localizedCaseInsensitiveContains(search)
        }
        return filtered.sorted(using: sortOrder)
    }

    private var selectedFiles: [LargeFile] {
        model.largeFiles.filter { selection.contains($0.id) }
    }

    private var thresholdLabel: String {
        Self.thresholds.first { $0.bytes == model.largeFileMinimum }?.label ?? "Over \(Bytes.format(model.largeFileMinimum))"
    }

    private var subtitle: String {
        guard model.largeFilesScanned, !model.isScanningLargeFiles else { return "" }
        let total = model.largeFiles.reduce(Int64(0)) { $0 + $1.size }
        return "\(model.largeFiles.count) files · \(Bytes.format(total))"
    }

    private func request(_ files: [LargeFile]) {
        selection.subtract(files.map(\.id))
        if files.contains(where: \.isInICloud) {
            pendingICloud = files
        } else {
            Task { await model.trash(files) }
        }
    }

    private func lastUsed(_ file: LargeFile) -> String {
        if let opened = file.lastOpened { return opened.formatted(.relative(presentation: .named)) }
        if let modified = file.modified { return "Never · added " + modified.formatted(.dateTime.month(.abbreviated).year()) }
        return "Unknown"
    }

    private func location(_ file: LargeFile) -> String {
        let folder = file.url.deletingLastPathComponent().path
        let home = NSHomeDirectory()
        return folder.hasPrefix(home) ? "~" + folder.dropFirst(home.count) : folder
    }
}

private struct FileIcon: View {
    let path: String
    @MainActor private static var cache: [String: NSImage] = [:]

    var body: some View {
        Image(nsImage: icon)
            .resizable()
            .frame(width: 18, height: 18)
    }

    private var icon: NSImage {
        let ext = (path as NSString).pathExtension.lowercased()
        if let cached = Self.cache[ext] { return cached }
        let image = NSWorkspace.shared.icon(forFile: path)
        Self.cache[ext] = image
        return image
    }
}

/// Minimal Quick Look panel driver.
@MainActor
final class QuickLook: NSObject, QLPreviewPanelDataSource {
    static let shared = QuickLook()
    private var urls: [URL] = []

    static func show(_ urls: [URL]) {
        guard !urls.isEmpty, let panel = QLPreviewPanel.shared() else { return }
        shared.urls = urls
        panel.dataSource = shared
        panel.reloadData()
        panel.makeKeyAndOrderFront(nil)
    }

    nonisolated func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        MainActor.assumeIsolated { urls.count }
    }

    nonisolated func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        MainActor.assumeIsolated { urls[index] as NSURL }
    }
}
