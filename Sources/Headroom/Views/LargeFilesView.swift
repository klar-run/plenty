import AppKit
import HeadroomCore
import QuickLookUI
import SwiftUI

struct LargeFilesView: View {
    @Environment(AppModel.self) private var model
    @State private var selection = Set<LargeFile.ID>()
    @State private var sort = SortOrder.size
    @State private var category: FileCategory?
    @State private var search = ""
    @State private var pendingICloud: [LargeFile] = []

    enum SortOrder: String, CaseIterable {
        case size = "Size", lastUsed = "Least recently used", name = "Name"
    }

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
                    buttonGlyph: .largeFiles,
                    points: [
                        ("user-round", "Only your own files"),
                        ("hand", "Nothing selected for you"),
                        ("undo-2", "Undo every removal"),
                    ]
                ) {
                    Task { await model.scanLargeFiles() }
                }
            } else if model.largeFiles.isEmpty {
                EmptyState(icon: "circle-check", theme: .largeFiles, title: "No files \(thresholdLabel.lowercased())",
                           message: "Try a smaller size in the toolbar.")
            } else {
                results
            }
        }
        .topScrollFade()
        .navigationTitle("Large Files")
        .searchable(text: $search, placement: .toolbar, prompt: "Filter by name or folder")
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
        .background {
            // Finder's shortcuts for the selected files: ⌘Y Quick Look, ⌘⌫ Move to Trash.
            Group {
                Button("Quick Look") { QuickLook.show(selectedFiles.map(\.url)) }
                    .keyboardShortcut("y", modifiers: .command)
                Button("Move to Trash") { request(selectedFiles) }
                    .keyboardShortcut(.delete, modifiers: .command)
            }
            .disabled(selectedFiles.isEmpty)
            .opacity(0)
            .accessibilityHidden(true)
        }
        .animation(.snappy(duration: 0.2), value: model.largeFileNotice?.id)
        .animation(.snappy(duration: 0.2), value: selection.isEmpty)
        .onChange(of: model.largeFiles.map(\.id)) { _, ids in
            selection.formIntersection(ids)
        }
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

    // MARK: - Results

    private var results: some View {
        let files = rows
        let largest = model.largeFiles.map(\.size).max() ?? 1

        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                LargeFilesSummary(files: model.largeFiles, category: $category)

                VStack(spacing: 0) {
                    listHeader(count: files.count)
                    Divider()
                    if files.isEmpty {
                        Text(search.isEmpty ? "No \(category?.title.lowercased() ?? "files") here." : "No files match “\(search)”.")
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 28)
                    } else {
                        LazyVStack(spacing: 2) {
                            ForEach(files) { file in
                                LargeFileRow(
                                    file: file,
                                    largest: largest,
                                    isSelected: selection.contains(file.id),
                                    onToggle: { toggle(file) },
                                    onTrash: { request([file]) })
                                .contextMenu { contextMenu(for: file) }
                            }
                        }
                        .padding(6)
                    }
                }
                .glassSurface(cornerRadius: 16)
            }
            .padding(28)
            .padding(.bottom, 72)
            .frame(maxWidth: 940, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    private func listHeader(count: Int) -> some View {
        let visibleIDs = Set(rows.map(\.id))
        let allSelected = !visibleIDs.isEmpty && visibleIDs.isSubset(of: selection)

        return HStack(spacing: 12) {
            Text(count == 1 ? "1 file" : "\(count) files")
                .font(.headline)
            Spacer()
            if count > 0 {
                Button(allSelected ? "Select none" : "Select all") {
                    if allSelected { selection.subtract(visibleIDs) } else { selection.formUnion(visibleIDs) }
                }
                .buttonStyle(.link)
            }
            Picker("Sort", selection: $sort) {
                ForEach(SortOrder.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.menu)
            .fixedSize()
            .labelsHidden()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private func contextMenu(for file: LargeFile) -> some View {
        let files = selection.contains(file.id) ? selectedFiles : [file]
        Button("Open") { files.forEach { NSWorkspace.shared.open($0.url) } }
        Button("Quick Look") { QuickLook.show(files.map(\.url)) }
        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(files.map(\.url)) }
        Divider()
        Button(files.count == 1 ? "Move to Trash" : "Move \(files.count) Files to Trash") { request(files) }
    }

    // MARK: - Bottom bar

    @ViewBuilder
    private var bottomBar: some View {
        if let notice = model.largeFileNotice {
            NoticeBar(icon: "trash-2", message: notice.message + " Empty the Trash to free the space.") {
                TintedButton(title: "Undo", icon: "undo-2", color: PageTheme.largeFiles.primary) { model.undoLargeFileNotice() }
                Button {
                    model.largeFileNotice = nil
                } label: {
                    Icon("x", size: 14, weight: 2.4)
                }
                .buttonStyle(.borderless)
                .help("Dismiss")
            }
        } else if !selectedFiles.isEmpty {
            let bytes = selectedFiles.reduce(Int64(0)) { $0 + $1.size }
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(selectedFiles.count == 1 ? "1 file selected" : "\(selectedFiles.count) files selected")
                        .font(.headline)
                    Text("They go to the Trash, so you can undo.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                TintedButton(title: "Deselect", color: .secondary) { selection.removeAll() }
                GradientPillButton(title: "Move \(Bytes.format(bytes)) to Trash", icon: "trash-2", theme: .largeFiles) {
                    request(selectedFiles)
                }
            }
            .padding(.leading, 20)
            .padding(.trailing, 12)
            .padding(.vertical, 10)
            .glassSurface(cornerRadius: 22)
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if !model.largeFileDeniedFolders.isEmpty {
            NoticeBar(icon: "lock", message: "macOS didn't allow access to \(model.largeFileDeniedFolders.count) folder(s), so they weren't searched.") {
                TintedButton(title: "Allow access…", icon: "lock-open", color: PageTheme.largeFiles.primary) { model.openFullDiskAccessSettings() }
            }
        }
    }

    // MARK: - Helpers

    private var rows: [LargeFile] {
        var files = model.largeFiles
        if let category { files = files.filter { $0.category == category } }
        if !search.isEmpty {
            files = files.filter { $0.name.localizedCaseInsensitiveContains(search) || $0.url.path.localizedCaseInsensitiveContains(search) }
        }
        switch sort {
        case .size: return files.sorted { $0.size > $1.size }
        case .lastUsed: return files.sorted { $0.lastUsedSortKey < $1.lastUsedSortKey }
        case .name: return files.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
    }

    private var selectedFiles: [LargeFile] {
        model.largeFiles.filter { selection.contains($0.id) }
    }

    private func toggle(_ file: LargeFile) {
        if selection.contains(file.id) { selection.remove(file.id) } else { selection.insert(file.id) }
    }

    private var thresholdLabel: String {
        Self.thresholds.first { $0.bytes == model.largeFileMinimum }?.label ?? "Over \(Bytes.format(model.largeFileMinimum))"
    }

    private func request(_ files: [LargeFile]) {
        selection.subtract(files.map(\.id))
        if files.contains(where: \.isInICloud) {
            pendingICloud = files
        } else {
            Task { await model.trash(files) }
        }
    }
}

// MARK: - Summary

extension FileCategory {
    var color: Color {
        switch self {
        case .diskImages: Palette.sky
        case .installers: Palette.amber
        case .archives: Palette.coral
        case .videos: Palette.magenta
        case .audio: Palette.violet
        case .images: Palette.green
        case .documents: Palette.blue
        case .other: Palette.slate
        }
    }
}

/// Total found, a meter broken down by type, and type chips that filter the list.
private struct LargeFilesSummary: View {
    let files: [LargeFile]
    @Binding var category: FileCategory?

    var body: some View {
        let total = files.reduce(Int64(0)) { $0 + $1.size }
        let groups = FileCategory.allCases.compactMap { c -> (category: FileCategory, size: Int64, count: Int)? in
            let members = files.filter { $0.category == c }
            return members.isEmpty ? nil : (c, members.reduce(0) { $0 + $1.size }, members.count)
        }.sorted { $0.size > $1.size }

        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                CountUpBytes(value: total)
                    .font(.readout(40, weight: .bold))
                    .foregroundStyle(PageTheme.largeFiles.gradient)
                Text(files.count == 1 ? "in 1 large file" : "in \(files.count) large files")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }

            SegmentedMeter(layers: groups.map {
                MeterLayer(value: Double($0.size) / Double(max(total, 1)), colors: [$0.category.color, $0.category.color.opacity(0.8)])
            }, segments: 64, spacing: 3, corner: 2, glow: false)
            .frame(height: 10)

            FlowLayout(spacing: 8, lineSpacing: 8) {
                chip(title: "All", color: nil, size: total, isOn: category == nil) { category = nil }
                ForEach(groups, id: \.category) { group in
                    chip(title: group.category.title, color: group.category.color, size: group.size, isOn: category == group.category) {
                        category = category == group.category ? nil : group.category
                    }
                }
            }
        }
    }

    private func chip(title: String, color: Color?, size: Int64, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let color {
                    RoundedRectangle(cornerRadius: 2, style: .continuous).fill(color).frame(width: 10, height: 10)
                }
                Text(title)
                Text(Bytes.format(size)).foregroundStyle(.secondary).monospacedDigit()
            }
            .font(.callout)
            .padding(.horizontal, 11)
            .frame(height: 28)
            .background(isOn ? (color ?? PageTheme.largeFiles.primary).opacity(0.2) : Color.primary.opacity(0.05), in: Capsule())
            .overlay(Capsule().strokeBorder(isOn ? (color ?? PageTheme.largeFiles.primary).opacity(0.6) : .clear, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .animation(.easeOut(duration: 0.15), value: isOn)
    }
}

// MARK: - Row

private struct LargeFileRow: View {
    let file: LargeFile
    let largest: Int64
    let isSelected: Bool
    let onToggle: () -> Void
    let onTrash: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 12) {
            Toggle("", isOn: Binding(get: { isSelected }, set: { _ in onToggle() }))
                .toggleStyle(.checkbox)
                .labelsHidden()
            FileIcon(path: file.url.path, size: 30)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(file.name)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if file.isInICloud {
                        Icon("cloud", size: 13, weight: 2.2)
                            .foregroundStyle(.secondary)
                            .help("Stored in iCloud Drive")
                    }
                }
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 12)
            if hovering {
                HStack(spacing: 2) {
                    iconButton("eye", help: "Quick Look") { QuickLook.show([file.url]) }
                    iconButton("folder-open", help: "Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file.url]) }
                    iconButton("trash-2", help: "Move to Trash", tint: Palette.coral, action: onTrash)
                }
                .transition(.opacity)
            }
            VStack(alignment: .trailing, spacing: 5) {
                Text(Bytes.format(file.size))
                    .monospacedDigit()
                SegmentedMeter(layers: [MeterLayer(value: max(0.04, Double(file.size) / Double(max(largest, 1))),
                                                   colors: [PageTheme.largeFiles.primary, PageTheme.largeFiles.secondary])],
                               segments: 14, spacing: 1.5, corner: 1, glow: false, animated: false)
                    .frame(width: 84, height: 4)
            }
            .frame(width: 96, alignment: .trailing)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            isSelected ? PageTheme.largeFiles.primary.opacity(0.12) : hovering ? Color.primary.opacity(0.05) : .clear,
            in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { QuickLook.show([file.url]) }
        .onTapGesture(perform: onToggle)
        .onHover { over in withAnimation(.easeOut(duration: 0.12)) { hovering = over } }
        .help(file.url.path)
        // VoiceOver: one element per file, with the hover buttons as named actions.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(file.name)
        .accessibilityValue("\(Bytes.format(file.size)), \(detail)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityHint("Selects the file")
        .accessibilityAction { onToggle() }
        .accessibilityAction(named: "Quick Look") { QuickLook.show([file.url]) }
        .accessibilityAction(named: "Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file.url]) }
        .accessibilityAction(named: "Move to Trash", onTrash)
    }

    private var detail: String {
        let folder = file.url.deletingLastPathComponent().path
        let home = NSHomeDirectory()
        let location = folder.hasPrefix(home) ? "~" + folder.dropFirst(home.count) : folder
        let used: String
        if let opened = file.lastOpened {
            used = "Opened " + opened.formatted(.relative(presentation: .named))
        } else if let modified = file.modified {
            used = "Never opened, added " + modified.formatted(.dateTime.month(.abbreviated).year())
        } else {
            used = file.kind
        }
        return "\(location) · \(used)"
    }

    private func iconButton(_ icon: String, help: String, tint: Color = .secondary, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Icon(icon, size: 15, weight: 2.2)
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

private struct FileIcon: View {
    let path: String
    var size: CGFloat = 18
    @MainActor private static var cache: [String: NSImage] = [:]

    var body: some View {
        Image(nsImage: icon)
            .resizable()
            .frame(width: size, height: size)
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
