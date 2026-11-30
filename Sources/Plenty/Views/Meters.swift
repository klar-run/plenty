import AppKit
import SwiftUI

// Plenty's visual language is the audio level meter. Measurements are drawn as segmented
// meters: lit segments are what's used, dark segments are the room to spare.

// MARK: - Type

/// Hubot Sans Expanded (OFL), bundled in Resources/Fonts. Falls back to SF Pro Expanded
/// when the font files aren't there.
enum BrandFont {
    /// Registers the bundled fonts for this process. Call once at launch.
    static func register() {
        var folders: [URL] = []
        if let resources = Bundle.main.resourceURL { folders.append(resources.appendingPathComponent("Fonts")) }
        #if DEBUG
        // `swift run` has no app bundle: use the fonts in the source tree.
        folders.append(URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Resources/Fonts"))
        #endif
        for folder in folders {
            let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
            let fonts = files.filter { $0.pathExtension == "ttf" }
            guard !fonts.isEmpty else { continue }
            CTFontManagerRegisterFontURLs(fonts as CFArray, .process, true, nil)
            return
        }
    }

    static func name(for weight: Font.Weight) -> String {
        switch weight {
        case .bold, .heavy, .black: "HubotSansExpanded-Bold"
        case .medium, .regular, .light, .thin, .ultraLight: "HubotSansExpanded-Medium"
        default: "HubotSansExpanded-SemiBold"
        }
    }

    static let isAvailable = NSFont(name: "HubotSansExpanded-Bold", size: 12) != nil
}

extension Font {
    /// Measured numbers, titles and the wordmark, in Hubot Sans Expanded: wide and a little
    /// mechanical, like the legend on a hardware meter.
    static func readout(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        BrandFont.isAvailable
            ? .custom(BrandFont.name(for: weight), fixedSize: size)
            : .system(size: size, weight: weight).width(.expanded)
    }
}

// MARK: - Segmented meter

/// One run of lit segments. Layers sit end to end, left to right.
struct MeterLayer: Equatable {
    /// This layer's share of the full scale, 0...1.
    var value: Double
    var colors: [Color]
}

/// A horizontal LED-style meter. Segments light up from the left when it appears.
struct SegmentedMeter: View {
    var layers: [MeterLayer]
    var segments: Int = 48
    var spacing: CGFloat = 3
    var corner: CGFloat = 2
    var glow = true
    /// Light up on appear. Off for rows in long lists, where it would be noise.
    var animated = true

    @State private var reveal: Double = 0
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        MeterCanvas(layers: layers, segments: segments, spacing: spacing, corner: corner,
                    glow: glow && scheme == .dark, reveal: animated ? reveal : 1,
                    off: scheme == .dark ? Color.white.opacity(0.075) : Color.black.opacity(0.07))
            .onAppear {
                guard animated else { return }
                withAnimation(.easeOut(duration: 0.9)) { reveal = 1 }
            }
            .accessibilityElement()
            .accessibilityValue("\(Int((layers.reduce(0) { $0 + $1.value } * 100).rounded())) percent")
    }
}

private struct MeterCanvas: View, Animatable {
    let layers: [MeterLayer]
    let segments: Int
    let spacing: CGFloat
    let corner: CGFloat
    let glow: Bool
    var reveal: Double
    let off: Color

    var animatableData: Double {
        get { reveal }
        set { reveal = newValue }
    }

    var body: some View {
        ZStack {
            Canvas { context, size in
                for i in 0..<segments where layerIndex(for: i) == nil {
                    context.fill(segmentPath(i, size), with: .color(off))
                }
            }
            Canvas { context, size in
                var start = 0.0
                for (index, layer) in layers.enumerated() {
                    let end = start + layer.value
                    var path = Path()
                    for i in 0..<segments where layerIndex(for: i) == index {
                        path.addPath(segmentPath(i, size))
                    }
                    let x0 = size.width * start, x1 = max(x0 + 1, size.width * end)
                    context.fill(path, with: .linearGradient(
                        Gradient(colors: layer.colors),
                        startPoint: CGPoint(x: x0, y: 0), endPoint: CGPoint(x: x1, y: 0)))
                    start = end
                }
            }
            .shadow(color: glow ? (layers.first?.colors.last ?? .clear).opacity(0.55) : .clear, radius: 6)
        }
    }

    /// Which layer lights segment `i`, or nil when it's dark (room to spare).
    private func layerIndex(for i: Int) -> Int? {
        let t = (Double(i) + 0.5) / Double(segments)
        var edge = 0.0
        for (index, layer) in layers.enumerated() {
            edge += layer.value
            if t < edge * reveal { return index }
            if t < edge { return nil }
        }
        return nil
    }

    private func segmentPath(_ i: Int, _ size: CGSize) -> Path {
        let width = (size.width - spacing * CGFloat(segments - 1)) / CGFloat(segments)
        let rect = CGRect(x: CGFloat(i) * (width + spacing), y: 0, width: max(1, width), height: size.height)
        return Path(roundedRect: rect, cornerRadius: min(corner, width / 2), style: .continuous)
    }
}

// MARK: - Tick ring

/// A ring of short ticks, like the scale around a rotary meter. Static, or with a lit
/// sweep travelling around it while work is in progress.
struct TickRing: View {
    var colors: [Color]
    var count = 72
    var tickLength: CGFloat = 10
    var tickWidth: CGFloat = 3
    var sweeping = false
    /// Brightness of the ticks when not sweeping.
    var level: Double = 1

    var body: some View {
        if sweeping {
            TimelineView(.animation) { timeline in
                let head = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.4) / 1.4
                ring(head: head)
            }
        } else {
            ring(head: nil)
        }
    }

    private func ring(head: Double?) -> some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let outer = min(size.width, size.height) / 2 - tickWidth / 2
            let inner = outer - tickLength
            let shading = GraphicsContext.Shading.conicGradient(
                Gradient(colors: colors + [colors.first ?? .white]), center: center, angle: .degrees(-90))
            for i in 0..<count {
                let t = Double(i) / Double(count)
                let angle = t * 2 * .pi - .pi / 2
                var tick = Path()
                tick.move(to: CGPoint(x: center.x + cos(angle) * inner, y: center.y + sin(angle) * inner))
                tick.addLine(to: CGPoint(x: center.x + cos(angle) * outer, y: center.y + sin(angle) * outer))
                var layer = context
                if let head {
                    // A comet: brightest at the head, fading over most of a turn behind it.
                    let behind = (head - t + 1).truncatingRemainder(dividingBy: 1)
                    layer.opacity = max(0.1, 1 - behind / 0.8)
                } else {
                    layer.opacity = level
                }
                layer.stroke(tick, with: shading, style: StrokeStyle(lineWidth: tickWidth, lineCap: .round))
            }
        }
    }
}

// MARK: - Logo mark

/// The Plenty mark: a cleared meter. Two lit bars are what you use, a dim bar and the open
/// space above are the room to spare, and a sparkle says it's clean.
struct PlentyMark: View {
    var size: CGFloat = 28
    var ghost: Color = Palette.hex(0xA98BFF).opacity(0.3)

    static let lit: [Color] = [Palette.hex(0xFF7AD9), Palette.hex(0x8B5CFF)]

    var body: some View {
        ZStack {
            PlentyMarkShape(part: .ghost).fill(ghost)
            PlentyMarkShape(part: .lit)
                .fill(LinearGradient(colors: Self.lit, startPoint: .top, endPoint: .bottom))
        }
        .frame(width: size, height: size)
        .accessibilityLabel("Plenty")
    }
}

/// The mark's geometry on a unit square, y down. Used by the mark and the intro, and mirrored
/// in scripts/make-icon.swift, which also writes Resources/Brand/mark.svg.
enum PlentyMarkGeometry {
    static let barX: CGFloat = 0.12, barWidth: CGFloat = 0.72, barHeight: CGFloat = 0.13, barRadius: CGFloat = 0.05
    /// Bars from the bottom: two lit, then a shorter dim one.
    static let lowerBarY: CGFloat = 0.765, upperBarY: CGFloat = 0.585, dimBarY: CGFloat = 0.405
    static let dimBarWidth: CGFloat = 0.38
    /// The sparkle in the cleared space.
    static let sparkle = CGPoint(x: 0.68, y: 0.305), sparkleRadius: CGFloat = 0.2, sparklePinch: CGFloat = 0.16
    /// Visible extent, for lining the mark up with text.
    static let left: CGFloat = 0.12, right: CGFloat = 0.88

    static func bar(y: CGFloat, width: CGFloat = barWidth, height: CGFloat = barHeight, x: CGFloat = barX) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: width, height: height),
             cornerRadius: min(barRadius, height / 2, width / 2), style: .continuous)
    }

    /// A four-point sparkle with gently pinched sides.
    static func sparklePath(center c: CGPoint = sparkle, radius r: CGFloat = sparkleRadius) -> Path {
        let k = r * sparklePinch
        var p = Path()
        p.move(to: CGPoint(x: c.x, y: c.y - r))
        p.addQuadCurve(to: CGPoint(x: c.x + r, y: c.y), control: CGPoint(x: c.x + k, y: c.y - k))
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y + r), control: CGPoint(x: c.x + k, y: c.y + k))
        p.addQuadCurve(to: CGPoint(x: c.x - r, y: c.y), control: CGPoint(x: c.x - k, y: c.y + k))
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y - r), control: CGPoint(x: c.x - k, y: c.y - k))
        p.closeSubpath()
        return p
    }

    static var lit: Path {
        var p = bar(y: lowerBarY)
        p.addPath(bar(y: upperBarY))
        p.addPath(sparklePath())
        return p
    }

    static var ghost: Path { bar(y: dimBarY, width: dimBarWidth) }
}

struct PlentyMarkShape: Shape {
    enum Part { case lit, ghost }
    let part: Part

    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height)
        let unit = part == .lit ? PlentyMarkGeometry.lit : PlentyMarkGeometry.ghost
        return unit.applying(CGAffineTransform(translationX: rect.midX - s / 2, y: rect.midY - s / 2).scaledBy(x: s, y: s))
    }
}

/// Mark plus wordmark, for the top of the sidebar.
struct PlentyLogo: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 6) {
            PlentyMark(size: 26, ghost: scheme == .dark ? Palette.hex(0xA98BFF).opacity(0.3) : Palette.hex(0x7C4DFF).opacity(0.2))
            Text(Brand.name)
                .font(.readout(15, weight: .bold))
                .tracking(-0.2)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Status lamp

/// A small glowing dot, like a status LED.
struct StatusLamp: View {
    let color: Color
    var size: CGFloat = 8

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .shadow(color: color.opacity(0.8), radius: size * 0.6)
            .overlay(Circle().fill(.white.opacity(0.35)).frame(width: size * 0.35).offset(x: -size * 0.12, y: -size * 0.12))
    }
}
