// Renders the Headroom app icon, and optionally the brand assets.
// Usage: swift scripts/make-icon.swift <icon-1024.png> [brand-dir]
//
// The mark is an H built from two level meters. The lower half is lit: what you use,
// with the crossbar at the level. The upper half is unlit: the headroom you keep free.
// Geometry matches HeadroomMarkShape in Sources/Headroom/Views/Meters.swift.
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

struct Box { let x, y, w, h: Double; let tl, tr, br, bl: Double }

let big = 0.06, small = 0.025
let litParts = [
    Box(x: 0.12, y: 0.50, w: 0.76, h: 0.12, tl: small, tr: small, br: 0, bl: 0),   // crossbar
    Box(x: 0.12, y: 0.50, w: 0.24, h: 0.42, tl: small, tr: 0, br: big, bl: big),   // left stem
    Box(x: 0.64, y: 0.50, w: 0.24, h: 0.42, tl: 0, tr: small, br: big, bl: big),   // right stem
]
let ghostParts = [
    Box(x: 0.12, y: 0.08, w: 0.24, h: 0.37, tl: big, tr: big, br: small, bl: small),
    Box(x: 0.64, y: 0.08, w: 0.24, h: 0.37, tl: big, tr: big, br: small, bl: small),
]

/// A rounded rect with its own radius per corner, placed in `frame` (CG coords, y up).
func path(_ b: Box, in frame: CGRect) -> CGPath {
    let s = frame.width
    let minX = frame.minX + b.x * s, maxX = minX + b.w * s
    let maxY = frame.maxY - b.y * s, minY = maxY - b.h * s
    let p = CGMutablePath()
    p.move(to: CGPoint(x: minX + b.tl * s, y: maxY))
    p.addArc(tangent1End: CGPoint(x: maxX, y: maxY), tangent2End: CGPoint(x: maxX, y: minY), radius: b.tr * s)
    p.addArc(tangent1End: CGPoint(x: maxX, y: minY), tangent2End: CGPoint(x: minX, y: minY), radius: b.br * s)
    p.addArc(tangent1End: CGPoint(x: minX, y: minY), tangent2End: CGPoint(x: minX, y: maxY), radius: b.bl * s)
    p.addArc(tangent1End: CGPoint(x: minX, y: maxY), tangent2End: CGPoint(x: maxX, y: maxY), radius: b.tl * s)
    p.closeSubpath()
    return p
}

/// Draws the mark into `frame`. `ghost` is the colour of the unlit half.
func drawMark(_ ctx: CGContext, in frame: CGRect, ghost: CGColor, glow: CGFloat) {
    for part in ghostParts {
        ctx.addPath(path(part, in: frame))
    }
    ctx.setFillColor(ghost)
    ctx.fillPath()

    let lit = CGMutablePath()
    for part in litParts { lit.addPath(path(part, in: frame)) }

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
                           start: CGPoint(x: frame.midX, y: frame.maxY - 0.50 * frame.width),
                           end: CGPoint(x: frame.midX, y: frame.minY + 0.08 * frame.width), options: [])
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
    // The lit half casts a soft teal light upwards.
    ctx.drawRadialGradient(gradient([rgb(litBottom, 0.42), rgb(litBottom, 0)]),
                           startCenter: CGPoint(x: body.midX, y: body.minY + 250 * k), startRadius: 0,
                           endCenter: CGPoint(x: body.midX, y: body.minY + 250 * k), endRadius: 470 * k, options: [])
    let markSize = 540 * k
    drawMark(ctx, in: CGRect(x: body.midX - markSize / 2, y: body.midY - markSize / 2 - 6 * k, width: markSize, height: markSize),
             ghost: rgb(0xA98BFF, 0.2), glow: 0.07)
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

func svgPath(_ b: Box, scale s: Double) -> String {
    func f(_ v: Double) -> String { String(format: "%.2f", v * s).replacingOccurrences(of: ".00", with: "") }
    let x0 = b.x, x1 = b.x + b.w, y0 = b.y, y1 = b.y + b.h
    return "M\(f(x0 + b.tl)) \(f(y0))H\(f(x1 - b.tr))" + (b.tr > 0 ? "A\(f(b.tr)) \(f(b.tr)) 0 0 1 \(f(x1)) \(f(y0 + b.tr))" : "")
        + "V\(f(y1 - b.br))" + (b.br > 0 ? "A\(f(b.br)) \(f(b.br)) 0 0 1 \(f(x1 - b.br)) \(f(y1))" : "")
        + "H\(f(x0 + b.bl))" + (b.bl > 0 ? "A\(f(b.bl)) \(f(b.bl)) 0 0 1 \(f(x0)) \(f(y1 - b.bl))" : "")
        + "V\(f(y0 + b.tl))" + (b.tl > 0 ? "A\(f(b.tl)) \(f(b.tl)) 0 0 1 \(f(x0 + b.tl)) \(f(y0))" : "") + "Z"
}

let svg = """
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" width="100" height="100">
  <title>Headroom</title>
  <defs>
    <linearGradient id="lit" x1="0" y1="50" x2="0" y2="92" gradientUnits="userSpaceOnUse">
      <stop offset="0" stop-color="#FF7AD9"/><stop offset="1" stop-color="#8B5CFF"/>
    </linearGradient>
  </defs>
  <path fill="currentColor" fill-opacity="0.22" d="\(ghostParts.map { svgPath($0, scale: 100) }.joined())"/>
  <path fill="url(#lit)" d="\(litParts.map { svgPath($0, scale: 100) }.joined())"/>
</svg>

"""
try svg.write(toFile: brandDir + "/mark.svg", atomically: true, encoding: .utf8)
print("Wrote \(brandDir)/mark.svg")

/// Mark and wordmark side by side, on a transparent background.
func drawLockup(_ ctx: CGContext, width: CGFloat, height: CGFloat, dark: Bool) {
    let markSize = height * 0.62
    let markFrame = CGRect(x: height * 0.19, y: (height - markSize) / 2, width: markSize, height: markSize)
    drawMark(ctx, in: markFrame, ghost: dark ? rgb(0xA98BFF, 0.26) : rgb(0x7C4DFF, 0.2), glow: 0)

    let font = NSFont(name: "HubotSansExpanded-Bold", size: height * 0.36)
        ?? NSFont.systemFont(ofSize: height * 0.36, weight: .bold, width: .expanded)
    let text = NSAttributedString(string: "Headroom", attributes: [
        .font: font, .kern: -height * 0.005,
        .foregroundColor: NSColor(cgColor: dark ? rgb(0xF4F7FB) : rgb(ink))!,
    ])
    let line = CTLineCreateWithAttributedString(text)
    let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
    ctx.textPosition = CGPoint(x: markFrame.maxX + height * 0.2, y: (height - bounds.height) / 2 - bounds.minY)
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
