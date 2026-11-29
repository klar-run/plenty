import AppKit
import HeadroomCore
import SwiftUI

struct OverviewView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if model.findings.isEmpty {
                ScanningRing(theme: .overview, title: "Measuring your Mac", detail: "Disk, memory, CPU and background items")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        Hero()
                        QuickStats()
                        if model.findings.count > 1 {
                            OtherFindings(findings: Array(model.findings.dropFirst()))
                        }
                        ProcessesSection()
                        footnote
                    }
                    .padding(32)
                    .frame(maxWidth: 940, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .topScrollFade()
        .navigationTitle("Overview")
        .pageStatus(subtitle)
        .toolbar {
            ToolbarItem {
                Button {
                    Task { await model.diagnose() }
                } label: {
                    if model.isDiagnosing {
                        ProgressView().controlSize(.small)
                    } else {
                        Label { Text("Measure Again") } icon: { Icon("refresh-cw", size: 15, weight: 2.2) }
                    }
                }
                .help("Measure again (⌘R)")
                .disabled(model.isDiagnosing)
            }
        }
    }

    private var subtitle: String {
        guard let date = model.lastMeasured else { return "" }
        return "Measured " + date.formatted(date: .omitted, time: .shortened)
    }

    private var footnote: some View {
        Text("Headroom doesn't give your Mac a score. Every number here comes from macOS, and you can check it in Finder or Activity Monitor. Processes are the ones in your account, sampled over 2 seconds.")
            .font(.footnote)
            .foregroundStyle(.tertiary)
    }
}

// MARK: - Hero

private struct Hero: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            if let headline = model.findings.first {
                let tint = headline.severity == .info ? Palette.slate : headline.severity.color
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        StatusLamp(color: tint)
                        Text(severityLabel(headline.severity))
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(tint)
                    }
                    Text(headline.title)
                        .font(.system(size: 30, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(headline.evidence)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: 640, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    if let action = headline.action {
                        FindingActionButton(action: action, prominent: true)
                            .padding(.top, 6)
                    }
                }
            }
            if let disk = model.disk {
                DiskHeadroomPanel(disk: disk,
                                  warningLimit: Diagnoser.warningLimit(disk, model.rules.thresholds),
                                  colors: diskColors)
            }
        }
    }

    private var diskColors: [Color] {
        guard let disk = model.disk else { return [PageTheme.overview.primary] }
        let t = model.rules.thresholds
        if disk.available < Diagnoser.criticalLimit(disk, t) { return [Palette.orange, Palette.red] }
        if disk.available < Diagnoser.warningLimit(disk, t) { return [Palette.yellow, Palette.orange] }
        return [PageTheme.overview.primary, PageTheme.overview.secondary]
    }

    private func severityLabel(_ severity: Severity) -> String {
        switch severity {
        case .ok: "All good"
        case .info: "Note"
        case .warning: "Worth a look"
        case .critical: "Needs attention"
        }
    }
}

/// The signature view: the disk as a level meter. Lit segments are used space, dark
/// segments are the headroom, and a marker shows where the disk starts to get tight.
private struct DiskHeadroomPanel: View {
    let disk: DiskSnapshot
    let warningLimit: Int64
    let colors: [Color]

    private let meterHeight: CGFloat = 34

    var body: some View {
        let used = max(0, disk.total - disk.available)
        let usedFraction = min(1, max(0, disk.usedFraction))
        let tightAt = disk.total > 0 ? 1 - Double(warningLimit) / Double(disk.total) : 1

        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Disk headroom")
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(Bytes.format(disk.available))
                            .font(.readout(40, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                        Text("available")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 16)
                VStack(alignment: .trailing, spacing: 3) {
                    Text("\(Bytes.format(used)) used").monospacedDigit()
                    Text("of \(Bytes.format(disk.total))").monospacedDigit().foregroundStyle(.tertiary)
                }
                .font(.callout)
                .foregroundStyle(.secondary)
            }

            GeometryReader { geometry in
                let width = geometry.size.width
                ZStack(alignment: .topLeading) {
                    // "Tight" marker above the meter.
                    if tightAt > 0, tightAt < 1 {
                        let x = width * tightAt
                        VStack(alignment: .trailing, spacing: 3) {
                            Text("Tight below \(Bytes.format(warningLimit))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize()
                            Rectangle()
                                .fill(Palette.amber)
                                .frame(width: 2, height: meterHeight + 10)
                                .clipShape(Capsule())
                        }
                        .frame(width: 220, alignment: .trailing)
                        .offset(x: x - 219, y: 0)
                    }

                    SegmentedMeter(layers: [MeterLayer(value: usedFraction, colors: colors)],
                                   segments: 72, spacing: 3, corner: 2.5)
                        .frame(height: meterHeight)
                        .offset(y: 22)

                    // Bracket under the dark segments: this is the headroom.
                    let start = width * usedFraction
                    if width - start > 60 {
                        VStack(spacing: 5) {
                            Bracket()
                                .stroke(.primary.opacity(0.35), style: StrokeStyle(lineWidth: 1.25, lineCap: .round, lineJoin: .round))
                                .frame(height: 7)
                            Text("Headroom")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                        }
                        .frame(width: width - start - 4)
                        .offset(x: start + 2, y: 22 + meterHeight + 8)
                    }
                }
            }
            .frame(height: 22 + meterHeight + 8 + 26)
        }
        .padding(24)
        .glassSurface(cornerRadius: 20)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Disk headroom")
        .accessibilityValue("\(Bytes.format(disk.available)) available of \(Bytes.format(disk.total)). It gets tight below \(Bytes.format(warningLimit)).")
    }
}

/// A square bracket opening upwards: ⎣___⎦
private struct Bracket: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        return path
    }
}

// MARK: - Quick stats

private struct QuickStats: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 4), spacing: 16) {
            if let memory = model.memory {
                StatCard(
                    title: "Memory",
                    value: memory.pressure.label,
                    caption: "\(Bytes.format(memory.used)) used",
                    fraction: Double(memory.used) / Double(max(memory.physical, 1)),
                    colors: pressureColors(memory.pressure)
                ) { model.route = .memory }

                StatCard(
                    title: "Swap",
                    value: memory.swapUsed > 0 ? Bytes.format(memory.swapUsed) : "None",
                    caption: "On disk",
                    fraction: memory.swapTotal > 0 ? Double(memory.swapUsed) / Double(memory.swapTotal) : 0,
                    colors: [PageTheme.memory.secondary, PageTheme.memory.primary]
                ) { model.route = .memory }
            }

            let busiest = model.processes.filter { $0.appPath != Bundle.main.bundleURL.path }.max { $0.cpuPercent < $1.cpuPercent }
            StatCard(
                title: "Busiest app",
                value: busiest.map { "\(Int($0.cpuPercent.rounded()))% CPU" } ?? "–",
                caption: busiest?.name ?? "No data",
                fraction: min(1, (busiest?.cpuPercent ?? 0) / 100),
                colors: (busiest?.cpuPercent ?? 0) >= model.rules.thresholds.hotCPUPercent
                    ? [.orange, .red] : [PageTheme.overview.secondary, PageTheme.overview.primary]
            )

            let broken = model.launchItems.filter(\.needsAttention).count
            StatCard(
                title: "Background",
                value: "\(model.launchItems.count)",
                caption: broken == 0 ? "All healthy" : "\(broken) broken",
                fraction: model.launchItems.isEmpty ? 0 : Double(model.launchItems.count - broken) / Double(model.launchItems.count),
                colors: broken == 0 ? [PageTheme.cleanup.primary, PageTheme.cleanup.secondary] : [.orange, .red]
            ) { if broken > 0 { model.route = .cleanup } }
        }
    }

    private func pressureColors(_ pressure: MemorySnapshot.Pressure) -> [Color] {
        switch pressure {
        case .critical: [Palette.orange, Palette.red]
        case .warning: [Palette.yellow, Palette.orange]
        default: [PageTheme.memory.primary, PageTheme.memory.secondary]
        }
    }
}

private struct StatCard: View {
    let title: String
    let value: String
    let caption: String
    let fraction: Double
    let colors: [Color]
    var action: (() -> Void)? = nil
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.callout)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.readout(19, weight: .bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            SegmentedMeter(layers: [MeterLayer(value: min(1, max(0, fraction)), colors: colors)],
                           segments: 22, spacing: 2, corner: 1.5)
                .frame(height: 7)
            Text(caption)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(cornerRadius: 16)
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder((colors.first ?? .clear).opacity(hovering && action != nil ? 0.55 : 0), lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onHover { over in withAnimation(.easeOut(duration: 0.15)) { hovering = over } }
        .onTapGesture { action?() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(value), \(caption)")
        .accessibilityAddTraits(action != nil ? .isButton : [])
        .accessibilityAction { action?() }
    }
}

// MARK: - Findings

private struct OtherFindings: View {
    let findings: [Finding]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(findings.enumerated()), id: \.element.id) { index, finding in
                let tint = finding.severity == .info ? Color.secondary : finding.severity.color
                if index > 0 { Divider().padding(.leading, 46) }
                HStack(alignment: .center, spacing: 14) {
                    TintedIcon(icon: Icon.named(forSymbol: finding.symbol), color: tint)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(finding.title).font(.headline)
                        Text(finding.evidence)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 12)
                    if let action = finding.action {
                        FindingActionButton(action: action, prominent: false)
                    }
                }
                .padding(.vertical, 12)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .glassSurface()
    }
}

private struct FindingActionButton: View {
    @Environment(AppModel.self) private var model
    let action: FindingAction
    let prominent: Bool

    var body: some View {
        switch action {
        case .reviewCleanup:
            button("Review Cleanup", icon: "sparkles", theme: .cleanup) {
                model.route = .cleanup
                if model.scanResult == nil { Task { await model.scan() } }
            }
        case .freeMemory:
            button("Free Up Memory", icon: "memory-stick", theme: .memory) { model.route = .memory }
        case .grantFullDiskAccess:
            button("Open Settings…", icon: "lock-open", theme: .overview) { model.openFullDiskAccessSettings() }
        }
    }

    @ViewBuilder
    private func button(_ title: String, icon: String, theme: PageTheme, perform: @escaping () -> Void) -> some View {
        if prominent {
            GradientPillButton(title: title, icon: icon, theme: theme, action: perform)
        } else {
            TintedButton(title: title, icon: icon, color: theme.primary, action: perform)
        }
    }
}

// MARK: - Processes

private struct ProcessesSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let cpuRows = Array(model.processes.sorted { $0.cpuPercent > $1.cpuPercent }.prefix(6).filter { $0.cpuPercent >= 0.5 })
        let memoryRows = Array(model.processes.sorted { $0.memoryBytes > $1.memoryBytes }.prefix(6))
        let topCPU = max(cpuRows.first?.cpuPercent ?? 1, 1)
        let topMemory = Double(max(memoryRows.first?.memoryBytes ?? 1, 1))

        HStack(alignment: .top, spacing: 16) {
            ProcessList(title: "CPU", icon: "cpu", rows: cpuRows,
                        value: { "\(Int($0.cpuPercent.rounded()))%" },
                        fraction: { $0.cpuPercent / topCPU },
                        empty: "Nothing is using noticeable CPU.")
            ProcessList(title: "Memory", icon: "memory-stick", rows: memoryRows,
                        value: { Bytes.format($0.memoryBytes) },
                        fraction: { Double($0.memoryBytes) / topMemory },
                        empty: "No data.")
        }
    }
}

private struct ProcessList: View {
    let title: String
    let icon: String
    let rows: [ProcessGroupUsage]
    let value: (ProcessGroupUsage) -> String
    let fraction: (ProcessGroupUsage) -> Double
    let empty: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                TintedIcon(icon: icon, color: PageTheme.overview.primary, size: 26)
                Text(title).font(.headline)
            }
            if rows.isEmpty {
                Text(empty).font(.callout).foregroundStyle(.secondary)
            }
            ForEach(rows) { row in
                VStack(spacing: 5) {
                    HStack(spacing: 10) {
                        AppIconView(path: row.appPath, fallback: "square-terminal", size: 20)
                        Text(row.name).lineLimit(1)
                        Spacer()
                        Text(value(row))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    // Relative level: how this app compares with the top one in the list.
                    SegmentedMeter(layers: [MeterLayer(value: max(0.02, min(1, fraction(row))),
                                                       colors: [PageTheme.overview.primary, PageTheme.overview.secondary])],
                                   segments: 40, spacing: 1.5, corner: 1, glow: false)
                        .frame(height: 4)
                        .padding(.leading, 30)
                }
                .contextMenu {
                    if let app = runningApp(row) {
                        Button("Quit \(row.name)") { app.terminate() }
                    }
                    if let path = row.appPath {
                        Button("Show in Finder") {
                            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
                        }
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .glassSurface()
    }

    private func runningApp(_ row: ProcessGroupUsage) -> NSRunningApplication? {
        guard let path = row.appPath else { return nil }
        return NSWorkspace.shared.runningApplications.first { $0.bundleURL?.path == path }
    }
}
