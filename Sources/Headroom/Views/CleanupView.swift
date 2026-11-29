import AppKit
import HeadroomCore
import SwiftUI

struct CleanupView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        Group {
            if model.isScanning {
                ScanningRing(theme: .cleanup, title: "Scanning", detail: model.scanPhase.isEmpty ? "Getting ready…" : model.scanPhase)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.opacity)
            } else if model.isCleaning {
                ScanningRing(theme: .cleanup, title: "Cleaning", detail: "Moving items safely, one at a time")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.opacity)
            } else if let result = model.scanResult {
                if result.items.isEmpty && result.inaccessible.isEmpty {
                    VStack(spacing: 18) {
                        SuccessMark(theme: .cleanup)
                        Text("Nothing to clean").font(.title2.weight(.semibold))
                        Text("Headroom didn't find any caches, logs or leftovers worth removing.")
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ResultsView(result: result)
                        .transition(.opacity.combined(with: .scale(scale: 0.98)))
                }
            } else {
                ActionLanding(
                    theme: .cleanup,
                    title: "Cleanup",
                    message: "Find caches, logs and leftovers that apps can safely recreate.",
                    buttonTitle: "Scan",
                    buttonGlyph: .scan,
                    points: [
                        ("shield-check", "Only files apps can recreate"),
                        ("eye", "You review everything first"),
                        ("undo-2", "Undo anytime from History"),
                    ]
                ) {
                    Task { await model.scan() }
                }
            }
        }
        .animation(.snappy(duration: 0.35), value: model.isScanning)
        .topScrollFade()
        .navigationTitle("Cleanup")
        .pageStatus(subtitle)
        .toolbar {
            ToolbarItem {
                Button {
                    Task { await model.scan() }
                } label: {
                    Label { Text("Scan Again") } icon: { Icon("refresh-cw", size: 15, weight: 2.2) }
                }
                .help("Scan again (⇧⌘S)")
                .disabled(model.isScanning || model.isCleaning)
            }
        }
        .sheet(isPresented: $model.isConfirmingClean) {
            CleanConfirmSheet()
        }
        .sheet(item: $model.lastOutcome) { outcome in
            CleanResultSheet(outcome: outcome)
        }
    }

    private var subtitle: String {
        guard let result = model.scanResult, !model.isScanning else { return "" }
        return "Scanned in \(String(format: "%.1f", result.duration)) s"
    }
}

// MARK: - Grouping

/// One row in the list: an app's items merged (Firefox's "Firefox" and "Mozilla" folders
/// become one row), or one crash-report family ("Google Chrome Helper", 4 reports).
struct ItemGroup: Identifiable {
    let id: String
    let name: String
    let appPath: String?
    let items: [CleanupItem]
    let size: Int64
    let lastModified: Date?
    /// Only set when it differs from the category's general cost.
    let specificCost: String?
}

enum ItemGrouping {
    static let smallLimit: Int64 = 1_000_000

    static func groups(_ items: [CleanupItem], category: CategoryID) -> [ItemGroup] {
        var buckets: [String: [CleanupItem]] = [:]
        var order: [String] = []
        for item in items {
            let key = key(for: item)
            if buckets[key] == nil { order.append(key) }
            buckets[key, default: []].append(item)
        }
        return order.map { key in
            let members = buckets[key]!
            let first = members[0]
            return ItemGroup(
                id: category.rawValue + ":" + key,
                name: category == .crashReports ? crashFamily(first.name) : first.name,
                appPath: first.ownerAppPath,
                items: members,
                size: members.reduce(0) { $0 + $1.size },
                lastModified: members.compactMap(\.modified).max(),
                specificCost: first.cost == category.info.cost ? nil : first.cost)
        }
        .sorted { $0.size > $1.size }
    }

    private static func key(for item: CleanupItem) -> String {
        if item.category == .crashReports { return crashFamily(item.name) }
        return item.ownerAppPath ?? item.ownerBundleID ?? item.id
    }

    /// "Google Chrome Helper-2025-10-01-120000.ips" → "Google Chrome Helper"
    static func crashFamily(_ name: String) -> String {
        let trimmed = name.replacingOccurrences(of: #"[-_ ]\d{4}-\d{2}-\d{2}.*$"#, with: "", options: .regularExpression)
        return trimmed.isEmpty ? name : trimmed
    }
}

// MARK: - Results

private struct ResultsView: View {
    @Environment(AppModel.self) private var model
    let result: ScanResult

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                CleanupSummary(result: result)
                    .padding(.bottom, 8)
                ForEach(result.inaccessible) { area in
                    InaccessibleNotice(area: area)
                }
                ForEach(model.groups, id: \.category) { group in
                    CategoryCard(category: group.category, items: group.items)
                }
            }
            .padding(28)
            .padding(.bottom, 72) // room to scroll past the floating Clean bar
            .frame(maxWidth: 880, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ActionBar()
        }
    }
}

private struct CleanupSummary: View {
    @Environment(AppModel.self) private var model
    let result: ScanResult

    var body: some View {
        let segments = model.groups.map { (category: $0.category, size: $0.items.reduce(Int64(0)) { $0 + $1.size }) }

        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                CountUpBytes(value: result.totalBytes)
                    .font(.readout(40, weight: .bold))
                    .foregroundStyle(PageTheme.cleanup.gradient)
                Text("can be removed safely")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }

            CategoryBar(segments: segments)

            FlowLayout(spacing: 16, lineSpacing: 6) {
                ForEach(segments, id: \.category) { segment in
                    HStack(spacing: 7) {
                        RoundedRectangle(cornerRadius: 2, style: .continuous).fill(segment.category.color).frame(width: 10, height: 10)
                        Text(segment.category.info.title)
                        Text(Bytes.format(segment.size)).foregroundStyle(.secondary).monospacedDigit()
                    }
                    .font(.callout)
                }
            }

            if let disk = model.disk {
                IconLabel(
                    model.diskIsTight
                        ? "Your disk is nearly full (\(Bytes.format(disk.available)) available), so freeing space here helps."
                        : "Your disk has \(Bytes.format(disk.available)) available. Cleaning frees space but won't make this Mac faster.",
                    icon: model.diskIsTight ? "circle-alert" : "info")
                    .font(.callout)
                    .foregroundStyle(model.diskIsTight ? Color.orange : Color.secondary)
                    .padding(.top, 2)
            }
        }
    }
}

/// What can be removed, by category, as one meter. Each category lights its share of the total.
private struct CategoryBar: View {
    let segments: [(category: CategoryID, size: Int64)]

    var body: some View {
        let total = Double(max(1, segments.reduce(Int64(0)) { $0 + $1.size }))
        SegmentedMeter(layers: segments.map {
            MeterLayer(value: Double($0.size) / total, colors: [$0.category.color, $0.category.color.opacity(0.8)])
        }, segments: 64, spacing: 3, corner: 2, glow: false)
        .frame(height: 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Removable space by category")
        .accessibilityValue(segments.map { "\($0.category.info.title) \(Bytes.format($0.size))" }.joined(separator: ", "))
    }
}

private struct InaccessibleNotice: View {
    @Environment(AppModel.self) private var model
    let area: InaccessibleArea

    var body: some View {
        HStack(spacing: 12) {
            TintedIcon(icon: "lock", color: Palette.amber)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(area.category.info.title) wasn't scanned").font(.headline)
                Text(area.needsFullDiskAccess ? "macOS needs you to allow Full Disk Access first." : area.reason)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if area.needsFullDiskAccess {
                TintedButton(title: "Allow access…", icon: "lock-open", color: Palette.amber) { model.openFullDiskAccessSettings() }
            }
        }
        .padding(14)
        .glassSurface()
    }
}

// MARK: - Category card

private struct CategoryCard: View {
    @Environment(AppModel.self) private var model
    let category: CategoryID
    let items: [CleanupItem]
    @State private var showSmall = false

    private var isExpanded: Bool { model.expanded.contains(category) }

    var body: some View {
        VStack(spacing: 0) {
            header
            if isExpanded {
                Divider().padding(.horizontal, 14)
                content
                    .padding(.horizontal, 8)
                    .padding(.vertical, 8)
            }
        }
        .glassSurface()
    }

    private var header: some View {
        let info = category.info
        let total = items.reduce(Int64(0)) { $0 + $1.size }
        let selected = items.filter { model.selection.contains($0.id) }.count

        return HStack(spacing: 12) {
            SelectionCheckbox(ids: items.map(\.id))
            Button {
                withAnimation(.snappy(duration: 0.22)) {
                    if isExpanded { model.expanded.remove(category) } else { model.expanded.insert(category) }
                }
            } label: {
                HStack(spacing: 12) {
                    CategoryIcon(category: category)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(info.title).font(.headline)
                            if info.isPermanent {
                                Text("Permanent")
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1)
                                    .background(.orange.opacity(0.15), in: Capsule())
                                    .foregroundStyle(.orange)
                            }
                        }
                        Text(category.summary(crashReportDays: model.crashReportDays))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 12)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(Bytes.format(total))
                            .font(.headline)
                            .monospacedDigit()
                        Text(selected == items.count ? "All selected" : selected == 0 ? "None selected" : "\(selected) of \(items.count) selected")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    Icon("chevron-right", size: 14, weight: 2.6)
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .frame(width: 16)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(14)
    }

    @ViewBuilder
    private var content: some View {
        let groups = ItemGrouping.groups(items, category: category)
        let sizeMatters = category != .brokenPreferences && category != .brokenLaunchAgents
        let small = sizeMatters ? groups.filter { $0.size < ItemGrouping.smallLimit } : []
        let foldSmall = small.count >= 3
        let visible = foldSmall ? groups.filter { $0.size >= ItemGrouping.smallLimit } : groups

        VStack(alignment: .leading, spacing: 0) {
            IconLabel(category.info.cost, icon: "info")
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.top, 4)
                .padding(.bottom, 8)

            ForEach(visible) { group in
                GroupRow(group: group, category: category)
            }

            if foldSmall {
                SmallItemsRow(groups: small, isExpanded: $showSmall)
                if showSmall {
                    ForEach(small) { group in
                        GroupRow(group: group, category: category)
                            .padding(.leading, 20)
                    }
                }
            }
        }
    }
}

private struct GroupRow: View {
    @Environment(AppModel.self) private var model
    let group: ItemGroup
    let category: CategoryID
    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 12) {
            SelectionCheckbox(ids: group.items.map(\.id))
            AppIconView(path: group.appPath, fallback: Icon.named(forSymbol: category.info.symbol), size: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(group.name).lineLimit(1)
                if !detail.isEmpty {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            Spacer(minLength: 16)
            Text(Bytes.format(group.size))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(isHovering ? Color.primary.opacity(0.05) : .clear, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .onHover { isHovering = $0 }
        .help(group.items.map(\.url.path).joined(separator: "\n"))
        .contextMenu {
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(group.items.map(\.url)) }
            Button("Copy Path") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(group.items.map(\.url.path).joined(separator: "\n"), forType: .string)
            }
        }
    }

    private var detail: String {
        var parts: [String] = []
        if group.items.count > 1 {
            parts.append(category == .crashReports ? "\(group.items.count) reports" : "\(group.items.count) folders")
        }
        // Scanner details are meaningful outside caches/logs ("Stopped 3 days ago",
        // "Starts /Applications/Gone.app…"). For caches they'd just repeat the folder name.
        if group.items.count == 1, category != .userCaches, category != .userLogs, let detail = group.items[0].detail {
            parts.append(detail)
        } else if let cost = group.specificCost {
            parts.append(cost)
        } else if let date = group.lastModified, category == .userCaches || category == .userLogs {
            parts.append("Changed " + date.formatted(.relative(presentation: .named)))
        }
        return parts.joined(separator: " · ")
    }
}

private struct SmallItemsRow: View {
    let groups: [ItemGroup]
    @Binding var isExpanded: Bool

    var body: some View {
        let ids = groups.flatMap { $0.items.map(\.id) }
        let size = groups.reduce(Int64(0)) { $0 + $1.size }

        HStack(spacing: 12) {
            SelectionCheckbox(ids: ids)
            Icon("layers", size: 18, weight: 2)
                .foregroundStyle(.secondary)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(groups.count) small items")
                Text("Each under 1 MB").font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 16)
            Button(isExpanded ? "Hide" : "Show") {
                withAnimation(.snappy(duration: 0.2)) { isExpanded.toggle() }
            }
            .buttonStyle(.link)
            Text(Bytes.format(size))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }
}

// MARK: - Action bar

private struct ActionBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let count = model.selectedItems.count

        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(count == 0 ? "Nothing selected" : count == 1 ? "1 item selected" : "\(count) items selected")
                    .font(.headline)
                Text(count == 0 ? "Choose what to remove." : "You'll confirm before anything is removed.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            GradientPillButton(
                title: count == 0 ? "Clean" : "Clean \(Bytes.format(model.selectedBytes))",
                icon: "sparkles",
                theme: .cleanup,
                isEnabled: count > 0
            ) {
                model.isConfirmingClean = true
            }
            .keyboardShortcut(.defaultAction)
        }
        .padding(.leading, 20)
        .padding(.trailing, 12)
        .padding(.vertical, 10)
        .glassSurface(cornerRadius: 22)
        .padding(.horizontal, 24)
        .padding(.bottom, 16)
    }
}

/// Animates a byte count up from zero when it first appears.
struct CountUpBytes: View {
    let value: Int64
    @State private var shown: Double = 0

    var body: some View {
        AnimatedBytesText(value: shown)
            .onAppear {
                withAnimation(.easeOut(duration: 0.9)) { shown = Double(value) }
            }
            .onChange(of: value) { _, new in
                withAnimation(.easeOut(duration: 0.5)) { shown = Double(new) }
            }
    }
}

/// SwiftUI interpolates `animatableData`, so the number visibly counts up.
private struct AnimatedBytesText: View, Animatable {
    var value: Double
    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text(Bytes.format(Int64(value))).monospacedDigit()
    }
}
