import AppKit
import HeadroomCore
import SwiftUI

/// "Free up memory", done honestly: the only thing that reliably frees memory is quitting
/// what's using it. No purge button. See the footnote for why.
struct MemoryView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmQuit: ProcessGroupUsage?

    var body: some View {
        Group {
            if let memory = model.memory {
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        header(memory)
                        appList
                        footnote
                    }
                    .padding(32)
                    .frame(maxWidth: 940, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
            } else {
                ScanningRing(theme: .memory, title: "Measuring memory", detail: "Pressure, swap and the apps using the most")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .topScrollFade()
        .navigationTitle("Memory")
        .pageStatus(model.lastMeasured.map { "Measured " + $0.formatted(date: .omitted, time: .shortened) } ?? "")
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
                .disabled(model.isDiagnosing)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let notice = model.memoryNotice {
                NoticeBar(icon: "memory-stick", message: notice) {
                    Button {
                        model.memoryNotice = nil
                    } label: {
                        Icon("x", size: 14, weight: 2.4)
                    }
                    .buttonStyle(.borderless)
                }
            }
        }
        .animation(.snappy(duration: 0.2), value: model.memoryNotice)
        .confirmationDialog(
            "Quit \(confirmQuit?.name ?? "app")?",
            isPresented: Binding(get: { confirmQuit != nil }, set: { if !$0 { confirmQuit = nil } }),
            presenting: confirmQuit
        ) { group in
            Button("Quit \(group.name)") { Task { await model.quit(group) } }
        } message: { group in
            Text("This is the same as pressing ⌘Q. \(group.name) can ask you to save your work, but some apps don't reopen their tabs or windows.")
        }
    }

    // MARK: - Sections

    private func header(_ memory: MemorySnapshot) -> some View {
        VStack(alignment: .leading, spacing: 26) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    StatusLamp(color: memory.pressure.color)
                    Text("Pressure: \(memory.pressure.label)")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(memory.pressure.color)
                }
                Text(title(memory.pressure))
                    .font(.system(size: 30, weight: .bold))
                Text(explanation(memory.pressure))
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: 640, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            MemoryMeterPanel(memory: memory, colors: meterColors(memory.pressure))
        }
    }

    private func meterColors(_ pressure: MemorySnapshot.Pressure) -> [Color] {
        switch pressure {
        case .critical: [Palette.orange, Palette.red]
        case .warning: [Palette.yellow, Palette.orange]
        default: [PageTheme.memory.primary, PageTheme.memory.secondary]
        }
    }

    private var appList: some View {
        let rows = Array(model.processes.sorted { $0.memoryBytes > $1.memoryBytes }.prefix(12))

        return Card {
            VStack(alignment: .leading, spacing: 4) {
                Text("Using the most memory").font(.headline)
                Text("Quitting an app you're not using is the only reliable way to free memory.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 8)

                ForEach(rows) { row in
                    MemoryRow(row: row, canQuit: !model.quittableApps(row).isEmpty,
                              isQuitting: model.quittingApps.contains(row.id)) {
                        confirmQuit = row
                    }
                    if row.id != rows.last?.id { Divider().padding(.leading, 36) }
                }
            }
        }
    }

    private var footnote: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Why there's no “Free RAM” button").font(.callout.weight(.semibold))
            Text("Tools that “purge” memory only empty the file cache. macOS refills it within seconds, and apps are slower while it does. Full memory isn't a problem, because macOS keeps unused memory busy on purpose. Pressure is what matters: when it's green, your Mac has enough.")
                .font(.callout)
        }
        .foregroundStyle(.secondary)
    }

    private func title(_ pressure: MemorySnapshot.Pressure) -> String {
        switch pressure {
        case .normal: "Your Mac has enough memory"
        case .warning: "Memory is getting tight"
        case .critical: "Your Mac is short on memory"
        case .unknown: "Memory"
        }
    }

    private func explanation(_ pressure: MemorySnapshot.Pressure) -> String {
        switch pressure {
        case .normal: "Pressure is normal, so there's nothing to free. Apps are using memory efficiently."
        case .warning: "macOS is compressing memory to make room. Quitting one large app you're not using will help."
        case .critical: "macOS is moving memory to disk, which slows everything down. Quit an app you're not using."
        case .unknown: "Memory pressure couldn't be read."
        }
    }
}

private struct MemoryRow: View {
    let row: ProcessGroupUsage
    let canQuit: Bool
    let isQuitting: Bool
    let onQuit: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            AppIconView(path: row.appPath, fallback: "square-terminal", size: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(row.name).lineLimit(1)
                Text(row.processCount > 1 ? "\(row.processCount) processes" : canQuit ? "App" : "Background process")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            Text(Bytes.format(row.memoryBytes))
                .monospacedDigit()
                .foregroundStyle(.secondary)
            Group {
                if isQuitting {
                    ProgressView().controlSize(.small)
                } else if canQuit {
                    TintedButton(title: "Quit", icon: "x", color: PageTheme.memory.primary, action: onQuit)
                } else {
                    Color.clear
                }
            }
            .frame(width: 76, alignment: .trailing)
        }
        .padding(.vertical, 6)
    }
}

/// Memory as a level meter: apps and system, then compressed, then what's still free.
private struct MemoryMeterPanel: View {
    let memory: MemorySnapshot
    let colors: [Color]

    var body: some View {
        let physical = Double(max(memory.physical, 1))
        let compressed = min(memory.compressed, memory.used)
        let apps = memory.used - compressed
        let available = memory.physical > memory.used ? memory.physical - memory.used : 0
        let first = colors.first ?? PageTheme.memory.primary
        let last = colors.last ?? PageTheme.memory.secondary

        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Memory in use")
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(Bytes.format(Int64(memory.used)))
                            .font(.readout(40, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                        Text("of \(Bytes.format(Int64(memory.physical)))")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                Spacer()
            }

            SegmentedMeter(layers: [
                MeterLayer(value: Double(apps) / physical, colors: [first, Backdrop.blend(first, last, 0.6)]),
                MeterLayer(value: Double(compressed) / physical, colors: [last.opacity(0.55), last.opacity(0.55)]),
            ], segments: 72, spacing: 3, corner: 2.5)
            .frame(height: 34)

            FlowLayout(spacing: 22, lineSpacing: 8) {
                legend(color: first, title: "Apps and system", value: Int64(apps))
                legend(color: last.opacity(0.55), title: "Compressed", value: Int64(compressed))
                legend(color: .primary.opacity(0.12), title: "Available", value: Int64(available))
                HStack(spacing: 6) {
                    Icon("arrow-left-right", size: 13, weight: 2.2)
                    Text(memory.swapUsed > 0 ? "\(Bytes.format(Int64(memory.swapUsed))) swapped to disk" : "No swap")
                        .monospacedDigit()
                }
                .font(.callout)
                .foregroundStyle(.secondary)
            }
        }
        .padding(24)
        .glassSurface(cornerRadius: 20)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Memory in use")
        .accessibilityValue("\(Bytes.format(Int64(memory.used))) of \(Bytes.format(Int64(memory.physical))): \(Bytes.format(Int64(apps))) apps and system, \(Bytes.format(Int64(compressed))) compressed, \(Bytes.format(Int64(available))) available. " + (memory.swapUsed > 0 ? "\(Bytes.format(Int64(memory.swapUsed))) swapped to disk." : "No swap."))
    }

    private func legend(color: Color, title: String, value: Int64) -> some View {
        HStack(spacing: 7) {
            RoundedRectangle(cornerRadius: 2, style: .continuous).fill(color).frame(width: 10, height: 10)
            Text(title).foregroundStyle(.secondary)
            Text(Bytes.format(value)).monospacedDigit()
        }
        .font(.callout)
        .fixedSize()
    }
}
