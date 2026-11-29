import AppKit
import HeadroomCore
import SwiftUI

extension Severity {
    var color: Color {
        switch self {
        case .critical: Palette.red
        case .warning: Palette.orange
        case .info: .secondary
        case .ok: Palette.green
        }
    }
}

extension MemorySnapshot.Pressure {
    var label: String {
        switch self {
        case .normal: "Normal"
        case .warning: "Elevated"
        case .critical: "High"
        case .unknown: "Unknown"
        }
    }

    var color: Color {
        switch self {
        case .normal: Palette.green
        case .warning: Palette.orange
        case .critical: Palette.red
        case .unknown: .secondary
        }
    }
}

/// App icon from disk, cached. Falls back to an SF Symbol.
struct AppIconView: View {
    let path: String?
    let fallback: String
    var size: CGFloat = 18

    @MainActor private static var cache: [String: NSImage] = [:]

    var body: some View {
        if let image = icon {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
        } else {
            Icon(fallback, size: size * 0.78, weight: 2)
                .foregroundStyle(.secondary)
                .frame(width: size, height: size)
        }
    }

    private var icon: NSImage? {
        guard let path else { return nil }
        if let cached = Self.cache[path] { return cached }
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        let image = NSWorkspace.shared.icon(forFile: path)
        Self.cache[path] = image
        return image
    }
}

/// A quiet card: native control background with a hairline border.
struct Card<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .glassSurface(cornerRadius: 14)
    }
}

struct MetricTile<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder var content: Content

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Icon(icon, size: 14, weight: 2.2)
                    Text(title)
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                content
            }
            .frame(minHeight: 96, alignment: .topLeading)
        }
    }
}

struct StatusDot: View {
    let color: Color
    var body: some View {
        Circle().fill(color).frame(width: 8, height: 8)
    }
}

// MARK: - Categories

extension CategoryID {
    var color: Color {
        switch self {
        case .userCaches: Palette.green
        case .userLogs: Palette.blue
        case .crashReports: Palette.orange
        case .incompleteDownloads: Palette.indigo
        case .brokenPreferences: Palette.slate
        case .brokenLaunchAgents: Palette.violet
        case .trash: Palette.magenta
        case .largeFiles: Palette.amber
        }
    }
}

/// A rounded, filled symbol tile, like the icons in System Settings.
struct CategoryIcon: View {
    let category: CategoryID
    var size: CGFloat = 30

    var body: some View {
        Icon(Icon.named(forSymbol: category.info.symbol), size: size * 0.55, weight: 2.25)
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(
                LinearGradient(colors: [Color(nsColor: NSColor(category.color).blended(withFraction: 0.2, of: .white) ?? NSColor(category.color)), category.color],
                               startPoint: .top, endPoint: .bottom),
                in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).strokeBorder(.white.opacity(0.25), lineWidth: 0.5))
    }
}

/// A checkbox for a set of items: on, off, or mixed when only some are selected.
struct SelectionCheckbox: View {
    @Environment(AppModel.self) private var model
    let ids: [String]

    var body: some View {
        let bindings = ids.map { id in
            Binding<Bool>(
                get: { model.selection.contains(id) },
                set: { if $0 { model.selection.insert(id) } else { model.selection.remove(id) } })
        }
        Toggle(sources: bindings, isOn: \.self) { EmptyView() }
            .toggleStyle(.checkbox)
            .labelsHidden()
    }
}

/// A bottom bar for transient results ("Moved to the Trash · Undo").
struct NoticeBar<Actions: View>: View {
    let icon: String
    let message: String
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 12) {
                Icon(icon, size: 16, weight: 2.2).foregroundStyle(.secondary)
                Text(message).lineLimit(2)
                Spacer(minLength: 12)
                actions
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
        }
        .pageBar()
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

// MARK: - Flow layout

/// Lays children out left to right, wrapping onto new lines.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        Self.size(of: subviews.map { $0.sizeThatFits(.unspecified) }, width: proposal.width,
                  spacing: spacing, lineSpacing: lineSpacing)
    }

    /// The size of `items` laid out left to right, wrapping at `width`. Pure, so it's testable.
    ///
    /// SwiftUI probes the minimum width with a zero proposal. That answers with the widest single
    /// item (on one line, so the window's minimum height isn't inflated either). Answering with
    /// the full one-line width would stop the page from ever narrowing.
    static func size(of items: [CGSize], width: CGFloat?, spacing: CGFloat, lineSpacing: CGFloat) -> CGSize {
        if width == 0 {
            return CGSize(width: items.map(\.width).max() ?? 0, height: items.map(\.height).max() ?? 0)
        }
        let limit = width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, lineHeight: CGFloat = 0, widest: CGFloat = 0
        for size in items {
            if x > 0, x + size.width > limit {
                y += lineHeight + lineSpacing
                x = 0
                lineHeight = 0
            }
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: limit.isFinite ? limit : widest, height: y + lineHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, lineHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                y += lineHeight + lineSpacing
                x = bounds.minX
                lineHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}

struct AppChip: View {
    let icon: NSImage?
    let name: String

    var body: some View {
        HStack(spacing: 6) {
            if let icon {
                Image(nsImage: icon).resizable().frame(width: 16, height: 16)
            }
            Text(name).font(.callout).lineLimit(1)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(.quaternary.opacity(0.7), in: Capsule())
        .fixedSize()
    }
}
