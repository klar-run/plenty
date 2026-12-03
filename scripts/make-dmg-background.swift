// Draws the disk image window's background: the icons sit on a violet stage with a lit,
// segmented arrow between them, and "Drag Plenty to Applications" below.
// Usage: swift scripts/make-dmg-background.swift <output-dir>
//   → <output-dir>/background.png (660×400) and background@2x.png (1320×800)
//
// Layout must match scripts/release.sh: window 660×400, 128 pt icons, Plenty centred at
// (170, 180), Applications at (490, 180), measured from the top left.
//
// Finder writes icon names in white in Dark Mode and in black in Light Mode, and can't be told
// otherwise. So the names sit on a stage of middle brightness (relative luminance ≈ 0.18),
// where both have a contrast of about 4.5:1.
import AppKit
import CoreText

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "build"
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
for name in ["HubotSansExpanded-Bold", "HubotSansExpanded-SemiBold", "HubotSansExpanded-Medium"] {
    let url = root.appendingPathComponent("Resources/Fonts/\(name).ttf")
    CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
}

let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}
func gradient(_ colors: [CGColor], _ locations: [CGFloat]? = nil) -> CGGradient {
    CGGradient(colorsSpace: sRGB, colors: colors as CFArray, locations: locations)!
}

let width: CGFloat = 660, height: CGFloat = 400
let appCenter = CGPoint(x: 170, y: 180), applicationsCenter = CGPoint(x: 490, y: 180)

func render(scale: CGFloat) -> Data {
    let ctx = CGContext(data: nil, width: Int(width * scale), height: Int(height * scale), bitsPerComponent: 8,
                        bytesPerRow: 0, space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    // Draw in points with the origin at the top left, like Finder's icon positions.
    ctx.translateBy(x: 0, y: height * scale)
    ctx.scaleBy(x: scale, y: -scale)

    // Night, with the brand glow behind the stage.
    ctx.setFillColor(rgb(0x0B0814))
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    ctx.drawRadialGradient(gradient([rgb(0x8B5CFF, 0.38), rgb(0x8B5CFF, 0)]),
                           startCenter: CGPoint(x: 330, y: 170), startRadius: 0,
                           endCenter: CGPoint(x: 330, y: 170), endRadius: 360, options: [])
    ctx.drawRadialGradient(gradient([rgb(0xFF3DB8, 0.22), rgb(0xFF3DB8, 0)]),
                           startCenter: CGPoint(x: 120, y: 60), startRadius: 0,
                           endCenter: CGPoint(x: 120, y: 60), endRadius: 260, options: [])

    // The stage: magenta-violet to violet, both near luminance 0.18.
    let stage = CGRect(x: 40, y: 64, width: 580, height: 236)
    let stagePath = CGPath(roundedRect: stage, cornerWidth: 26, cornerHeight: 26, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: 10), blur: 40, color: rgb(0x000000, 0.55))
    ctx.addPath(stagePath)
    ctx.setFillColor(rgb(0x7E5ACB))
    ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(stagePath)
    ctx.clip()
    ctx.drawLinearGradient(gradient([rgb(0xA8509F), rgb(0x7A5AC8), rgb(0x5E62D2)], [0, 0.5, 1]),
                           start: CGPoint(x: stage.minX, y: stage.minY),
                           end: CGPoint(x: stage.maxX, y: stage.maxY), options: [])
    // A soft sheen along the top edge.
    ctx.drawLinearGradient(gradient([rgb(0xFFFFFF, 0.14), rgb(0xFFFFFF, 0)]),
                           start: CGPoint(x: 0, y: stage.minY), end: CGPoint(x: 0, y: stage.minY + 70), options: [])
    ctx.restoreGState()
    ctx.addPath(CGPath(roundedRect: stage.insetBy(dx: 0.5, dy: 0.5), cornerWidth: 25.5, cornerHeight: 25.5, transform: nil))
    ctx.setStrokeColor(rgb(0xFFFFFF, 0.22))
    ctx.setLineWidth(1)
    ctx.strokePath()

    // The arrow: a segmented level meter that lights up toward Applications, then a chevron.
    let y = appCenter.y
    let segments = 9, segW: CGFloat = 9, gap: CGFloat = 5
    let chevronTip: CGFloat = applicationsCenter.x - 92
    let meterEnd = chevronTip - 26
    let meterStart = meterEnd - CGFloat(segments) * segW - CGFloat(segments - 1) * gap
    for i in 0..<segments {
        let x = meterStart + CGFloat(i) * (segW + gap)
        let t = CGFloat(i) / CGFloat(segments - 1)
        let rect = CGRect(x: x, y: y - 7, width: segW, height: 14)
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 2.5, cornerHeight: 2.5, transform: nil))
        ctx.setFillColor(rgb(0xFFFFFF, 0.22 + 0.78 * t * t))
        ctx.fillPath()
    }
    let chevron = CGMutablePath()
    chevron.move(to: CGPoint(x: chevronTip - 16, y: y - 17))
    chevron.addLine(to: CGPoint(x: chevronTip, y: y))
    chevron.addLine(to: CGPoint(x: chevronTip - 16, y: y + 17))
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 10, color: rgb(0xFF7AD9, 0.9))
    ctx.addPath(chevron)
    ctx.setStrokeColor(rgb(0xFFFFFF))
    ctx.setLineWidth(5.5)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.strokePath()
    ctx.restoreGState()

    // The words, on night below the stage.
    func draw(_ text: String, font: String, size: CGFloat, color: CGColor, centerY: CGFloat, tracking: CGFloat = 0) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: CTFontCreateWithName(font as CFString, size, nil),
            .foregroundColor: color,
            .kern: tracking,
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
        let bounds = CTLineGetBoundsWithOptions(line, .useOpticalBounds)
        ctx.saveGState()
        // Core Text draws upright in a y-up space: flip just around the text.
        ctx.translateBy(x: (width - bounds.width) / 2 - bounds.minX, y: centerY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.textPosition = CGPoint(x: 0, y: -(bounds.minY + bounds.height / 2))
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }
    draw("Drag Plenty to Applications", font: "HubotSansExpanded-SemiBold", size: 17,
         color: rgb(0xFFFFFF, 0.95), centerY: 338, tracking: 0.2)
    draw("Then open it from your Applications folder.", font: ".AppleSystemUIFont", size: 12.5,
         color: rgb(0xFFFFFF, 0.55), centerY: 364)

    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    rep.size = NSSize(width: width, height: height)    // 72 dpi at 1x, 144 dpi at 2x
    return rep.representation(using: .png, properties: [:])!
}

try FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
try render(scale: 1).write(to: URL(fileURLWithPath: "\(outDir)/background.png"))
try render(scale: 2).write(to: URL(fileURLWithPath: "\(outDir)/background@2x.png"))
print("Wrote \(outDir)/background.png and background@2x.png")
