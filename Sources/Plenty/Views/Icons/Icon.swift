import SwiftUI

/// A Lucide icon drawn as a vector shape, so it's crisp at every size and can take a
/// gradient with `.foregroundStyle(...)`.
///
///     Icon("sparkles", size: 20).foregroundStyle(PageTheme.cleanup.gradient)
struct Icon: View {
    let name: String
    var size: CGFloat = 16
    /// Stroke width on Lucide's 24-point grid. 2 is Lucide's default. Use 2.25 for
    /// small sizes or 1.75 for large hero icons.
    var weight: CGFloat = 2

    init(_ name: String, size: CGFloat = 16, weight: CGFloat = 2) {
        self.name = name
        self.size = size
        self.weight = weight
    }

    var body: some View {
        LucideShape(commands: LucideData.icons[name] ?? LucideData.icons["circle-alert"] ?? "")
            .stroke(style: StrokeStyle(lineWidth: weight * size / 24, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }

    /// Core reports SF Symbol names (it has no UI). This maps them to Lucide.
    static func named(forSymbol symbol: String) -> String {
        switch symbol {
        case "internaldrive": "hard-drive"
        case "memorychip": "memory-stick"
        case "cpu": "cpu"
        case "bolt.slash": "unplug"
        case "checkmark.circle": "circle-check"
        case "shippingbox": "package"
        case "doc.text": "scroll-text"
        case "exclamationmark.triangle": "triangle-alert"
        case "arrow.down.circle": "circle-arrow-down"
        case "gearshape": "file-cog"
        case "trash": "trash-2"
        case "doc": "file"
        default: "circle-alert"
        }
    }
}

/// Parses the generated absolute M/L/C/Z commands and scales them from 24×24 into `rect`.
struct LucideShape: Shape {
    let commands: String

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 24
        let origin = CGPoint(x: rect.midX - 12 * scale, y: rect.midY - 12 * scale)
        func point(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: origin.x + x * scale, y: origin.y + y * scale)
        }

        var path = Path()
        let tokens = commands.split(separator: " ")
        var index = 0
        func next() -> Double {
            defer { index += 1 }
            return Double(tokens[index]) ?? 0
        }
        while index < tokens.count {
            let command = tokens[index]
            index += 1
            switch command {
            case "M": path.move(to: point(next(), next()))
            case "L": path.addLine(to: point(next(), next()))
            case "C":
                let c1 = point(next(), next()), c2 = point(next(), next()), end = point(next(), next())
                path.addCurve(to: end, control1: c1, control2: c2)
            case "Z": path.closeSubpath()
            default: break
            }
        }
        return path
    }
}
