import AppKit
import SwiftUI

/// Plenty's own glyphs for the sections and the big actions. Built from the same parts as the
/// logo: level-meter segments in two tones. Lit parts are what's measured or used; dim parts are
/// the room to spare. Small everyday affordances (trash, close, undo) stay as Lucide icons, because
/// people recognise those instantly.
///
/// Uses the current foreground style for both tones, like `Icon`:
///
///     BrandGlyph(.cleanup, size: 20).foregroundStyle(.white)
struct BrandGlyph: View {
    enum Kind: CaseIterable {
        case overview, memory, cleanup, largeFiles, history, scan
    }

    let kind: Kind
    var size: CGFloat = 16
    /// Opacity of the dim parts (room to spare).
    var dim: Double = 0.4

    init(_ kind: Kind, size: CGFloat = 16, dim: Double = 0.4) {
        self.kind = kind
        self.size = size
        self.dim = dim
    }

    var body: some View {
        ZStack {
            GlyphShape(kind: kind, part: .dim).fill(.foreground).opacity(dim)
            GlyphShape(kind: kind, part: .lit).fill(.foreground)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// One tone of a glyph, drawn on a 24-point grid (y down) and scaled to fit.
struct GlyphShape: Shape {
    enum Part { case lit, dim }
    let kind: BrandGlyph.Kind
    let part: Part

    func path(in rect: CGRect) -> Path {
        let k = min(rect.width, rect.height) / 24
        var g = Grid(origin: CGPoint(x: rect.midX - 12 * k, y: rect.midY - 12 * k), k: k)
        switch (kind, part) {

        // Mixer: three channel meters at different levels.
        case (.overview, _):
            for (x, level) in [(3.0, 12.5), (10.0, 7.0), (17.0, 14.5)] {
                if part == .lit {
                    g.box(x, level, 4, 21 - level, r: 1.3)
                } else {
                    g.box(x, 3, 4, level - 4.6, r: 1.3)
                }
            }

        // Module: a memory card with lit chips and pins.
        case (.memory, .dim):
            g.box(2, 4, 20, 12.5, r: 2.6)
        case (.memory, .lit):
            for x in [5.0, 10.5, 16.0] { g.box(x, 7, 3, 6.5, r: 1) }
            for x in [4.0, 7.75, 11.5, 15.25, 19.0] { g.box(x, 18.3, 1.8, 2.9, r: 0.8) }

        // Clear: stacked meter bars; the top one breaks up and drifts away.
        case (.cleanup, .lit):
            g.box(3, 17.2, 18, 3.6, r: 1.4)
            g.box(3, 12, 18, 3.6, r: 1.4)
            g.box(15.2, 7.4, 3, 3, r: 0.9)
            g.box(19.2, 4.2, 2.4, 2.4, r: 0.8)
        case (.cleanup, .dim):
            g.box(3, 6.8, 9.5, 3.6, r: 1.4)
            g.box(15.4, 1.8, 1.8, 1.8, r: 0.6)

        // The big one: a large file beside small ones.
        case (.largeFiles, .lit):
            g.polygon([(2, 5.2), (10, 3), (13.6, 6.6), (13.6, 21), (2, 21)], r: 1.6, k: k)
        case (.largeFiles, .dim):
            g.box(16.4, 15, 5.6, 6, r: 1.4)
            g.box(16.4, 8.4, 5.6, 5, r: 1.4)

        // Dial: a segmented ring, mostly lit, with clock hands.
        case (.history, .lit):
            g.ring(center: (12, 12), radius: 8.8, width: 2.6, count: 12, from: 0, to: 8)
            g.box(10.9, 6.6, 2.2, 6.5, r: 1.1)
            g.box(10.9, 10.9, 5.6, 2.2, r: 1.1)
        case (.history, .dim):
            g.ring(center: (12, 12), radius: 8.8, width: 2.6, count: 12, from: 8, to: 12)

        // Radar: a segmented ring with a lit sweep.
        case (.scan, .lit):
            g.wedge(center: (12, 12), radius: 6.6, fromDegrees: -90, toDegrees: -15)
            g.circle(center: (12, 12), radius: 1.5)
            g.circle(center: (7.4, 15.2), radius: 1.3)
        case (.scan, .dim):
            g.ring(center: (12, 12), radius: 9.4, width: 2.4, count: 16, from: 0, to: 16)
        }
        return g.path
    }
}

/// Drawing helpers on the 24-point grid.
private struct Grid {
    let origin: CGPoint
    let k: CGFloat
    var path = Path()

    init(origin: CGPoint, k: CGFloat) {
        self.origin = origin
        self.k = k
    }

    func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: origin.x + x * k, y: origin.y + y * k) }

    mutating func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double, r: Double) {
        guard w > 0, h > 0 else { return }
        path.addRoundedRect(in: CGRect(origin: p(x, y), size: CGSize(width: w * k, height: h * k)),
                            cornerSize: CGSize(width: r * k, height: r * k), style: .continuous)
    }

    mutating func circle(center: (Double, Double), radius: Double) {
        let c = p(center.0, center.1), r = radius * k
        path.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
    }

    /// Segments `from..<to` of a ring split into `count` segments, starting at 12 o'clock.
    mutating func ring(center: (Double, Double), radius: Double, width: Double, count: Int, from: Int, to: Int) {
        let c = p(center.0, center.1)
        let step = 360.0 / Double(count)
        let gap = 8.0 // degrees between segments: square ends, like LED segments
        for i in from..<to {
            var arc = Path()
            arc.addArc(center: c, radius: radius * k,
                       startAngle: .degrees(-90 + Double(i) * step + gap / 2),
                       endAngle: .degrees(-90 + Double(i + 1) * step - gap / 2), clockwise: false)
            path.addPath(arc.strokedPath(StrokeStyle(lineWidth: width * k, lineCap: .butt)))
        }
    }

    mutating func wedge(center: (Double, Double), radius: Double, fromDegrees: Double, toDegrees: Double) {
        let c = p(center.0, center.1)
        path.move(to: c)
        path.addArc(center: c, radius: radius * k, startAngle: .degrees(fromDegrees), endAngle: .degrees(toDegrees), clockwise: false)
        path.closeSubpath()
    }

    /// A polygon with softly rounded corners.
    mutating func polygon(_ points: [(Double, Double)], r: Double, k: CGFloat) {
        let pts = points.map { p($0.0, $0.1) }
        guard pts.count > 2 else { return }
        let start = CGPoint(x: (pts[0].x + pts[pts.count - 1].x) / 2, y: (pts[0].y + pts[pts.count - 1].y) / 2)
        path.move(to: start)
        for i in pts.indices {
            path.addArc(tangent1End: pts[i], tangent2End: pts[(i + 1) % pts.count], radius: r * k)
        }
        path.closeSubpath()
    }
}

#if DEBUG
/// PLENTY_EXPORT_GLYPHS=<file.png> renders every glyph at several sizes and quits.
enum GlyphSheetExporter {
    @MainActor
    static func runIfRequested() {
        guard let file = ProcessInfo.processInfo.environment["PLENTY_EXPORT_GLYPHS"] else { return }
        let sheet = VStack(alignment: .leading, spacing: 28) {
            ForEach([96.0, 48.0, 24.0, 16.0], id: \.self) { size in
                HStack(spacing: size * 0.6) {
                    ForEach(BrandGlyph.Kind.allCases, id: \.self) { kind in
                        BrandGlyph(kind, size: size).foregroundStyle(.white)
                    }
                }
            }
            HStack(spacing: 18) {
                ForEach(BrandGlyph.Kind.allCases, id: \.self) { kind in
                    BrandGlyph(kind, size: 18).foregroundStyle(.white)
                        .frame(width: 30, height: 30)
                        .background(LinearGradient(colors: [Palette.violet, Palette.magenta], startPoint: .topLeading, endPoint: .bottomTrailing),
                                    in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
        }
        .padding(40)
        .background(Color(red: 0.043, green: 0.031, blue: 0.078))
        let renderer = ImageRenderer(content: sheet)
        renderer.scale = 2
        if let image = renderer.cgImage, let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: file))
        }
        exit(0)
    }
}
#endif
