// Renders the Plenty app icon, and optionally the brand assets.
// Usage: swift scripts/make-icon.swift <icon-1024.png> [brand-dir]
//
// The mark is a cleared meter: two lit bars (what you use), a dim bar and open space above
// (the room to spare), and a sparkle in the cleared space.
// Geometry matches PlentyMarkGeometry in Sources/Plenty/Views/Meters.swift.
import AppKit

let args = CommandLine.arguments
let iconOutput = args.count > 1 ? args[1] : "icon-1024.png"
let brandDir = args.count > 2 ? args[2] : nil

// MARK: - Palette

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

let litTop: UInt32 = 0xFF7AD9, litBottom: UInt32 = 0x8B5CFF
let ink: UInt32 = 0x0B1220          // wordmark on light
let night: UInt32 = 0x0B0814        // icon base
let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

func gradient(_ colors: [CGColor]) -> CGGradient {
    CGGradient(colorsSpace: sRGB, colors: colors as CFArray, locations: nil)!
}

// MARK: - Geometry (unit square, y down, like SwiftUI)

let barX = 0.12, barWidth = 0.72, barHeight = 0.13, barRadius = 0.05
let lowerBarY = 0.765, upperBarY = 0.585, dimBarY = 0.405, dimBarWidth = 0.38
let sparkle = CGPoint(x: 0.68, y: 0.305), sparkleRadius = 0.2, sparklePinch = 0.16
let markLeft = 0.12, markRight = 0.88, markTop = 0.105, markBottom = 0.895

func bar(y: Double, width: Double = barWidth) -> CGPath {
    CGPath(roundedRect: CGRect(x: barX, y: y, width: width, height: barHeight), cornerWidth: barRadius, cornerHeight: barRadius, transform: nil)
}

func sparklePath() -> CGPath {
    let c = sparkle, r = sparkleRadius, k = r * sparklePinch
    let p = CGMutablePath()
    p.move(to: CGPoint(x: c.x, y: c.y - r))
    p.addQuadCurve(to: CGPoint(x: c.x + r, y: c.y), control: CGPoint(x: c.x + k, y: c.y - k))
    p.addQuadCurve(to: CGPoint(x: c.x, y: c.y + r), control: CGPoint(x: c.x + k, y: c.y + k))
    p.addQuadCurve(to: CGPoint(x: c.x - r, y: c.y), control: CGPoint(x: c.x - k, y: c.y + k))
    p.addQuadCurve(to: CGPoint(x: c.x, y: c.y - r), control: CGPoint(x: c.x - k, y: c.y - k))
    p.closeSubpath()
    return p
}

let litUnit: CGPath = {
    let p = CGMutablePath()
    p.addPath(bar(y: lowerBarY))
    p.addPath(bar(y: upperBarY))
    p.addPath(sparklePath())
    return p
}()
let ghostUnit: CGPath = bar(y: dimBarY, width: dimBarWidth)

/// A unit (y down) path placed in `frame` (CG coords, y up).
func place(_ unit: CGPath, in frame: CGRect) -> CGPath {
    var t = CGAffineTransform(translationX: frame.minX, y: frame.maxY).scaledBy(x: frame.width, y: -frame.width)
    return unit.copy(using: &t)!
}

/// Draws the mark into `frame`. `ghost` is the colour of the dim segments.
func drawMark(_ ctx: CGContext, in frame: CGRect, ghost: CGColor, glow: CGFloat) {
    ctx.addPath(place(ghostUnit, in: frame))
    ctx.setFillColor(ghost)
    ctx.fillPath()

    let lit = place(litUnit, in: frame)
    if glow > 0 {
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: frame.width * glow, color: rgb(litBottom, 0.75))
        ctx.addPath(lit)
        ctx.setFillColor(rgb(litBottom))
        ctx.fillPath()
        ctx.restoreGState()
    }

    ctx.saveGState()
    ctx.addPath(lit)
    ctx.clip()
    ctx.drawLinearGradient(gradient([rgb(litTop), rgb(litBottom)]),
                           start: CGPoint(x: frame.midX, y: frame.maxY - markTop * frame.width),
                           end: CGPoint(x: frame.midX, y: frame.maxY - markBottom * frame.width), options: [])
    ctx.restoreGState()
}

// MARK: - Rendering

func render(width: Int, height: Int, to file: String, draw: (CGContext) -> Void) {
    guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                              space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { fatalError("no context") }
    ctx.setShouldAntialias(true)
    draw(ctx)
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: file))
    print("Wrote \(file)")
}

func drawIcon(_ ctx: CGContext, size: CGFloat) {
    let k = size / 1024
    // macOS icon grid: an 824 body centred on 1024.
    let body = CGRect(x: 100 * k, y: 100 * k, width: 824 * k, height: 824 * k)
    let shape = CGPath(roundedRect: body, cornerWidth: 185 * k, cornerHeight: 185 * k, transform: nil)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10 * k), blur: 24 * k, color: rgb(0x000000, 0.35))
    ctx.addPath(shape)
    ctx.setFillColor(rgb(night))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(shape)
    ctx.clip()
    // Deep night base, lifted slightly at the top.
    ctx.drawLinearGradient(gradient([rgb(0x241A3D), rgb(night)]),
                           start: CGPoint(x: body.midX, y: body.maxY), end: CGPoint(x: body.midX, y: body.minY), options: [])
    // The lit half casts a soft violet light upwards.
    ctx.drawRadialGradient(gradient([rgb(litBottom, 0.42), rgb(litBottom, 0)]),
                           startCenter: CGPoint(x: body.midX, y: body.minY + 250 * k), startRadius: 0,
                           endCenter: CGPoint(x: body.midX, y: body.minY + 250 * k), endRadius: 470 * k, options: [])
    let markSize = 600 * k
    drawMark(ctx, in: CGRect(x: body.midX - markSize / 2, y: body.midY - markSize / 2, width: markSize, height: markSize),
             ghost: rgb(0xA98BFF, 0.3), glow: 0.07)
    ctx.restoreGState()

    // A hairline edge, brighter at the top, so the icon holds its shape on dark docks.
    ctx.saveGState()
    ctx.addPath(CGPath(roundedRect: body.insetBy(dx: 1.5 * k, dy: 1.5 * k), cornerWidth: 184 * k, cornerHeight: 184 * k, transform: nil))
    ctx.setLineWidth(3 * k)
    ctx.replacePathWithStrokedPath()
    ctx.clip()
    ctx.drawLinearGradient(gradient([rgb(0xFFFFFF, 0.22), rgb(0xFFFFFF, 0.04)]),
                           start: CGPoint(x: body.midX, y: body.maxY), end: CGPoint(x: body.midX, y: body.minY), options: [])
    ctx.restoreGState()
}

render(width: 1024, height: 1024, to: iconOutput) { drawIcon($0, size: 1024) }

// MARK: - Brand assets

guard let brandDir else { exit(0) }

// The wordmark is set in Hubot Sans Expanded Bold (OFL), bundled in Resources/Fonts.
let fontFile = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .appendingPathComponent("../Resources/Fonts/HubotSansExpanded-Bold.ttf").standardized
CTFontManagerRegisterFontURLs([fontFile] as CFArray, .process, true, nil)
try FileManager.default.createDirectory(atPath: brandDir, withIntermediateDirectories: true)

/// SVG path data for a unit path, scaled to a 100-unit viewBox.
func svgPath(_ unit: CGPath) -> String {
    func f(_ v: CGFloat) -> String {
        var t = String(format: "%.2f", Double(v) * 100)
        while t.hasSuffix("0") { t.removeLast() }
        if t.hasSuffix(".") { t.removeLast() }
        return t
    }
    func p(_ pt: CGPoint) -> String { "\(f(pt.x)) \(f(pt.y))" }
    var d = ""
    unit.applyWithBlock { element in
        let e = element.pointee, pts = e.points
        switch e.type {
        case .moveToPoint: d += "M\(p(pts[0]))"
        case .addLineToPoint: d += "L\(p(pts[0]))"
        case .addQuadCurveToPoint: d += "Q\(p(pts[0])) \(p(pts[1]))"
        case .addCurveToPoint: d += "C\(p(pts[0])) \(p(pts[1])) \(p(pts[2]))"
        case .closeSubpath: d += "Z"
        @unknown default: break
        }
    }
    return d
}

let svg = """
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" width="100" height="100">
  <title>Plenty</title>
  <defs>
    <linearGradient id="lit" x1="0" y1="10.5" x2="0" y2="89.5" gradientUnits="userSpaceOnUse">
      <stop offset="0" stop-color="#FF7AD9"/><stop offset="1" stop-color="#8B5CFF"/>
    </linearGradient>
  </defs>
  <path fill="currentColor" fill-opacity="0.3" d="\(svgPath(ghostUnit))"/>
  <path fill="url(#lit)" d="\(svgPath(litUnit))"/>
</svg>

"""
try svg.write(toFile: brandDir + "/mark.svg", atomically: true, encoding: .utf8)
print("Wrote \(brandDir)/mark.svg")

/// Mark and wordmark side by side, on a transparent background.
func drawLockup(_ ctx: CGContext, width: CGFloat, height: CGFloat, dark: Bool) {
    let markSize = height * 0.66
    // The mark is narrower than its square: line its visible left edge up with the margin.
    let markFrame = CGRect(x: height * 0.19 - markLeft * markSize, y: (height - markSize) / 2, width: markSize, height: markSize)
    let markEdge = markFrame.minX + markRight * markSize
    drawMark(ctx, in: markFrame, ghost: dark ? rgb(0xA98BFF, 0.26) : rgb(0x7C4DFF, 0.2), glow: 0)

    let font = NSFont(name: "HubotSansExpanded-Bold", size: height * 0.36)
        ?? NSFont.systemFont(ofSize: height * 0.36, weight: .bold, width: .expanded)
    let text = NSAttributedString(string: "Plenty", attributes: [
        .font: font, .kern: -height * 0.005,
        .foregroundColor: NSColor(cgColor: dark ? rgb(0xF4F7FB) : rgb(ink))!,
    ])
    let line = CTLineCreateWithAttributedString(text)
    let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
    ctx.textPosition = CGPoint(x: markEdge + height * 0.14, y: (height - bounds.height) / 2 - bounds.minY)
    CTLineDraw(line, ctx)
}

render(width: 1600, height: 400, to: brandDir + "/logo-on-dark.png") { drawLockup($0, width: 1600, height: 400, dark: true) }
render(width: 1600, height: 400, to: brandDir + "/logo-on-light.png") { drawLockup($0, width: 1600, height: 400, dark: false) }
render(width: 1024, height: 1024, to: brandDir + "/app-icon.png") { drawIcon($0, size: 1024) }

// A one-page sheet to review the mark at every size.
render(width: 2400, height: 1500, to: brandDir + "/brand-sheet.png") { ctx in
    ctx.setFillColor(rgb(0x0B0814))
    ctx.fill(CGRect(x: 0, y: 750, width: 2400, height: 750))
    ctx.setFillColor(rgb(0xF7F8FB))
    ctx.fill(CGRect(x: 0, y: 0, width: 2400, height: 750))

    // Top: icon large, then the dark lockup.
    ctx.saveGState(); ctx.translateBy(x: 80, y: 830); ctx.scaleBy(x: 0.6, y: 0.6); drawIcon(ctx, size: 1024); ctx.restoreGState()
    ctx.saveGState(); ctx.translateBy(x: 760, y: 1010); drawLockup(ctx, width: 1600, height: 260, dark: true); ctx.restoreGState()
    // Icon at small sizes, to check it holds up.
    var x: CGFloat = 800
    for size in [128.0, 64.0, 32.0, 16.0] as [CGFloat] {
        ctx.saveGState(); ctx.translateBy(x: x, y: 860); ctx.scaleBy(x: size / 1024, y: size / 1024); drawIcon(ctx, size: 1024); ctx.restoreGState()
        x += size + 60
    }
    // Bottom: light lockup and the bare mark.
    ctx.saveGState(); ctx.translateBy(x: 80, y: 260); drawLockup(ctx, width: 1600, height: 260, dark: false); ctx.restoreGState()
    drawMark(ctx, in: CGRect(x: 1900, y: 220, width: 320, height: 320), ghost: rgb(0x7C4DFF, 0.2), glow: 0)
}
