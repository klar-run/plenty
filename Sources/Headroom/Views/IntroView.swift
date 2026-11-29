import AppKit
import AVFoundation
import SwiftUI

/// The opening sting. A level line slashes open, the lit half of the H drops from it, the
/// headroom shoots up above it, and the wordmark rises into place. See IntroFrame.
///
/// Timed to 120 BPM: the main impact lands at 0.5 s (IntroFrame.hitTime) for music to hit with.
/// Click or press any key to skip. Every frame is a pure function of time.
struct IntroView: View {
    let onFinish: () -> Void

    /// When the hold ends and the intro fades into the app.
    static let holdEnd = 2.7
    static let fadeDuration = 0.45

    @AppStorage("introSound") private var playSound = true
    @State private var start = Date()
    @State private var leaving = false
    @State private var sound = IntroSound()
    @FocusState private var focused: Bool

    var body: some View {
        TimelineView(.animation(paused: leaving)) { timeline in
            let t = Self.frozenTime ?? timeline.date.timeIntervalSince(start)
            Canvas { context, size in
                IntroFrame.draw(in: &context, size: size, t: t)
            }
        }
        .background(Color(IntroFrame.base))
        .ignoresSafeArea()
        .opacity(leaving ? 0 : 1)
        .scaleEffect(leaving ? 1.025 : 1)
        .contentShape(Rectangle())
        .onTapGesture { leave() }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress { _ in
            leave()
            return .handled
        }
        .task {
            focused = true
            guard Self.frozenTime == nil else { return }
            start = Date()
            if playSound { sound.play() }
            try? await Task.sleep(for: .seconds(Self.holdEnd))
            leave()
        }
        .accessibilityElement()
        .accessibilityLabel("Headroom. Space and speed, measured.")
        .accessibilityHint("Click to skip")
    }

    private func leave() {
        guard !leaving else { return }
        sound.fadeOut(Self.fadeDuration + 0.2)
        withAnimation(.easeInOut(duration: Self.fadeDuration)) { leaving = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.fadeDuration) { onFinish() }
    }

    /// Debug only: HEADROOM_INTRO_T=<seconds> freezes the intro on one frame, for checking stills.
    private static var frozenTime: Double? {
        #if DEBUG
        ProcessInfo.processInfo.environment["HEADROOM_INTRO_T"].flatMap(Double.init)
        #else
        nil
        #endif
    }
}

// MARK: - Sound

/// Optional music for the intro: Resources/Sounds/intro.m4a (3.2 s, main hit at 0.5 s).
/// brag-output/add-music.sh makes it from a Suno track. Nothing plays if the file is missing.
@MainActor
final class IntroSound {
    private var player: AVAudioPlayer?

    static var url: URL? {
        var candidates: [URL] = []
        if let resources = Bundle.main.resourceURL { candidates.append(resources.appendingPathComponent("Sounds/intro.m4a")) }
        #if DEBUG
        candidates.append(URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Resources/Sounds/intro.m4a"))
        #endif
        return candidates.first { FileManager.default.fileExists(atPath: $0.path) }
    }

    func play() {
        guard let url = Self.url, let player = try? AVAudioPlayer(contentsOf: url) else { return }
        player.volume = 0.8
        player.play()
        self.player = player
    }

    func fadeOut(_ duration: Double) {
        player?.setVolume(0, fadeDuration: duration)
    }
}

// MARK: - Frame

/// Draws one frame. Design space is 1920×1080; the middle 1500×840 is fitted to the view.
///
/// Choreography (seconds):
///   0.00–0.22  level line slashes open from the centre, flares at its ends
///   0.15       lit half drops from the line on a spring, white-hot, cooling to pink/violet
///   0.50       impact: shockwave ring and glow pulse (the music's main hit)
///   0.42–0.80  headroom blocks shoot up in an LED cascade, then their segments fuse
///   0.00–0.90  camera eases in from slightly closer
///   0.72–1.12  light sweep across the lit half
///   1.00       mark springs left; wordmark letters rise out of a slot, 35 ms apart
///   1.45       tagline settles while its tracking tightens
enum IntroFrame {
    static let base = NSColor(srgbRed: 0x0B / 255, green: 0x08 / 255, blue: 0x14 / 255, alpha: 1)
    static let pink = Palette.hex(0xFF7AD9)
    static let violet = Palette.hex(0x8B5CFF)
    static let lavender = Palette.hex(0xA98BFF)
    static let ink = Palette.hex(0xF6F2FC)

    static let word = "Headroom"
    static let tagline = Brand.tagline
    static let wordSize: CGFloat = 132, wordKern: CGFloat = -1.5
    static let startMark: CGFloat = 300, finalMark: CGFloat = 196, gap: CGFloat = 54
    /// Main impact, for syncing music.
    static let hitTime = 0.5

    static func draw(in context: inout GraphicsContext, size: CGSize, t: Double) {
        let scale = min(size.width / 1500, size.height / 840)
        let origin = CGPoint(x: (size.width - 1920 * scale) / 2, y: (size.height - 1080 * scale) / 2)
        let cx: CGFloat = 960, cy: CGFloat = 516

        let wordFont = Font.readout(wordSize, weight: .bold)
        let wordWidth = context.resolve(Text(word).font(wordFont).kerning(wordKern)).measure(in: CGSize(width: 4000, height: 400)).width
        let lockupLeft = (1920 - (finalMark + gap + wordWidth)) / 2

        let move = spring(t, 1.0, response: 0.55, damping: 0.86)
        let push = lerp(1.14, 1.0, spring(t, 0, response: 0.85, damping: 0.92))
        let markSize = lerp(startMark, finalMark, move) * push
        let markCenter = CGPoint(x: lerp(cx, lockupLeft + finalMark / 2, move), y: cy)

        // Background: night, a glow that comes up with the light and pulses on impact.
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(base)))
        let pulse = t >= hitTime ? exp(-(t - hitTime) * 4) : 0
        let glow = 0.07 + 0.22 * expoOut(progress(t, 0.12, 0.6)) + 0.14 * pulse
        let glowCenter = CGPoint(x: lerp(markCenter.x, cx, move), y: cy)
        let center = CGPoint(x: origin.x + glowCenter.x * scale, y: origin.y + glowCenter.y * scale)
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
            Gradient(colors: [violet.opacity(glow), violet.opacity(0)]),
            center: center, startRadius: 0, endRadius: 820 * scale))

        var stage = context
        stage.translateBy(x: origin.x, y: origin.y)
        stage.scaleBy(x: scale, y: scale)

        drawShockwave(in: &stage, center: markCenter, size: markSize, t: t)
        drawMark(in: &stage, center: markCenter, size: markSize, t: t)
        drawWordmark(in: &stage, font: wordFont, left: markCenter.x + markSize / 2 + gap, baseline: cy + 46, t: t)
    }

    // MARK: Mark

    private static func drawMark(in context: inout GraphicsContext, center: CGPoint, size s: CGFloat, t: Double) {
        let o = CGPoint(x: center.x - s / 2, y: center.y - s / 2)
        func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
            CGRect(x: o.x + x * s, y: o.y + y * s, width: w * s, height: max(0, h) * s)
        }
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: o.x + x * s, y: o.y + y * s) }
        let big = 0.06 * s, small = 0.025 * s
        let level: CGFloat = 0.50

        // Headroom: two blocks shooting up from the line, LED segments that then fuse.
        for (side, x) in [CGFloat(0.12), 0.64].enumerated() {
            let rise = spring(t, 0.42 + Double(side) * 0.05, response: 0.36, damping: 0.6)
            guard rise > 0 else { continue }
            let top = 0.45 - 0.37 * rise
            var ghost = context
            ghost.clip(to: Path(rect(x - 0.02, top, 0.28, 0.45 - top)))
            let fuse = expoOut(progress(t, 0.66 + Double(side) * 0.05, 0.86 + Double(side) * 0.05))
            let gapUnit = 0.03 * (1 - fuse)
            let h = (0.37 - gapUnit * 2) / 3
            let sparkle = 0.18 * (1 - progress(t, 0.5, 1.0))
            var segments = Path()
            for k in 0..<3 {
                let r = rect(x, 0.08 + CGFloat(k) * (h + gapUnit), 0.24, h)
                let top = k == 0 ? lerp(small, big, fuse) : small * (1 - fuse)
                let bottom = k == 2 ? small : small * (1 - fuse)
                segments.addPath(rounded(r, tl: top, tr: top, br: bottom, bl: bottom))
            }
            ghost.fill(segments, with: .color(lavender.opacity(0.27 + sparkle)))
        }

        // The level line, slashing open from the centre.
        let open = expoOut(progress(t, 0, 0.22))
        let half = 0.38 * open
        let drop = spring(t, 0.15, response: 0.42, damping: 0.55)
        let barHeight = lerp(0.018, 0.12, min(1, drop * 1.5))

        var lit = Path()
        if open > 0 {
            lit.addPath(rounded(rect(0.5 - half, level, half * 2, barHeight), tl: small * min(1, drop * 2), tr: small * min(1, drop * 2), br: 0, bl: 0))
        }
        if drop > 0 {
            let h = 0.42 * drop
            for x in [CGFloat(0.12), 0.64] {
                lit.addPath(rounded(rect(x, level, 0.24, h), tl: 0, tr: 0, br: min(big, h * s / 2), bl: min(big, h * s / 2)))
            }
        }
        guard !lit.isEmpty else { return }

        let heat = pow(1 - progress(t, 0.05, 0.6), 2)
        let pulse = t >= hitTime ? exp(-(t - hitTime) * 5) : 0
        context.drawLayer { layer in
            layer.addFilter(.shadow(color: violet.opacity(0.7 + 0.3 * max(heat, pulse)), radius: s * (0.05 + 0.1 * max(heat, pulse))))
            layer.fill(lit, with: .linearGradient(Gradient(colors: [pink, violet]),
                                                  startPoint: point(0, level), endPoint: point(0, 0.92)))
            if heat > 0.001 {
                layer.fill(lit, with: .color(.white.opacity(0.85 * heat)))
            }
        }

        // Flares riding the ends of the line while it opens.
        let flare = (1 - open) * min(1, t / 0.04)
        if flare > 0.01 {
            for x in [0.5 - half, 0.5 + half] {
                let c = point(x, level + 0.009)
                let r = 0.16 * s
                context.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                             with: .radialGradient(Gradient(colors: [.white.opacity(0.9 * flare), pink.opacity(0.5 * flare), .clear]),
                                                   center: c, startRadius: 0, endRadius: r))
            }
        }

        // A glint of light sweeping across the lit half.
        let sweep = progress(t, 0.72, 1.12)
        if sweep > 0, sweep < 1 {
            var glint = context
            glint.clip(to: lit)
            let u = lerp(-0.4, 1.4, inOutCubic(sweep))
            glint.fill(Path(rect(0, 0.4, 1, 0.6)), with: .linearGradient(
                Gradient(stops: [.init(color: .clear, location: 0), .init(color: .white.opacity(0.42), location: 0.5), .init(color: .clear, location: 1)]),
                startPoint: point(u - 0.22, 0.45), endPoint: point(u + 0.1, 0.95)))
        }
    }

    /// On impact, a soft ripple of light runs outward and fades. No hard outline.
    private static func drawShockwave(in context: inout GraphicsContext, center: CGPoint, size s: CGFloat, t: Double) {
        let p = progress(t, hitTime, hitTime + 0.6)
        guard p > 0, p < 1 else { return }
        let r = s * (0.3 + 0.95 * expoOut(p))
        let band = s * (0.10 + 0.08 * p)
        let outer = r + band
        let c = CGPoint(x: center.x, y: center.y + 0.21 * s)
        context.fill(Path(ellipseIn: CGRect(x: c.x - outer, y: c.y - outer, width: outer * 2, height: outer * 2)),
                     with: .radialGradient(Gradient(stops: [
                         .init(color: .clear, location: max(0, (r - band) / outer)),
                         .init(color: violet.opacity(0.2 * pow(1 - p, 1.5)), location: r / outer),
                         .init(color: .clear, location: 1),
                     ]), center: c, startRadius: 0, endRadius: outer))
    }

    // MARK: Wordmark

    private static func drawWordmark(in context: inout GraphicsContext, font: Font, left: CGFloat, baseline: CGFloat, t: Double) {
        guard t > 1.0 else { return }
        let cap = (NSFont(name: BrandFont.name(for: .bold), size: wordSize)?.capHeight) ?? wordSize * 0.72

        // Letters rise out of a slot at the baseline, one after another.
        var slot = context
        slot.clip(to: Path(CGRect(x: left - 20, y: baseline - cap - 60, width: 1400, height: cap + 60 + 34)))
        let characters = Array(word)
        for i in characters.indices {
            let p = expoOut(progress(t, 1.06 + Double(i) * 0.035, 1.06 + Double(i) * 0.035 + 0.5))
            guard p > 0 else { continue }
            let prefix = String(characters[..<i])
            let x = prefix.isEmpty ? 0 : slot.resolve(Text(prefix).font(font).kerning(wordKern)).measure(in: CGSize(width: 4000, height: 400)).width
            var letter = slot
            letter.opacity = min(1, p * 1.6)
            let text = letter.resolve(Text(String(characters[i])).font(font).foregroundColor(ink))
            draw(text, in: &letter, left: left + x, baseline: baseline + (1 - p) * (cap + 40))
        }

        // Tagline: settles as its letter spacing tightens.
        let p = expoOut(progress(t, 1.45, 2.0))
        if p > 0 {
            var line = context
            line.opacity = p
            let text = line.resolve(Text(tagline).font(.readout(42, weight: .medium)).kerning(6 * (1 - p))
                .foregroundColor(Palette.hex(0xDCD2F2).opacity(0.82)))
            draw(text, in: &line, left: left + 4, baseline: baseline + 84 + (1 - p) * 10)
        }
    }

    private static func draw(_ text: GraphicsContext.ResolvedText, in context: inout GraphicsContext, left: CGFloat, baseline: CGFloat) {
        let size = text.measure(in: CGSize(width: 4000, height: 400))
        let ascent = text.firstBaseline(in: size)
        context.draw(text, in: CGRect(x: left, y: baseline - ascent, width: size.width, height: size.height))
    }

    private static func rounded(_ r: CGRect, tl: CGFloat, tr: CGFloat, br: CGFloat, bl: CGFloat) -> Path {
        let m = min(r.width, r.height) / 2
        return UnevenRoundedRectangle(topLeadingRadius: min(tl, m), bottomLeadingRadius: min(bl, m),
                                      bottomTrailingRadius: min(br, m), topTrailingRadius: min(tr, m),
                                      style: .continuous).path(in: r)
    }

    // MARK: Motion

    /// A damped spring's step response: 0 → 1 with natural overshoot.
    static func spring(_ t: Double, _ start: Double, response: Double, damping: Double) -> Double {
        let x = t - start
        guard x > 0 else { return 0 }
        let w0 = 2 * .pi / response
        if damping >= 1 { return 1 - (1 + w0 * x) * exp(-w0 * x) }
        let wd = w0 * sqrt(1 - damping * damping)
        return 1 - exp(-damping * w0 * x) * (cos(wd * x) + damping * w0 / wd * sin(wd * x))
    }

    private static func progress(_ t: Double, _ a: Double, _ b: Double) -> Double { min(1, max(0, (t - a) / (b - a))) }
    private static func expoOut(_ x: Double) -> Double { x >= 1 ? 1 : 1 - pow(2, -10 * x) }
    private static func inOutCubic(_ x: Double) -> Double { x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2 }
    private static func lerp(_ a: CGFloat, _ b: CGFloat, _ x: Double) -> CGFloat { a + (b - a) * CGFloat(x) }
}

// MARK: - Export (debug)

#if DEBUG
/// HEADROOM_EXPORT_INTRO=<folder> renders the intro to PNG frames (1920×1080, 60 fps) from the
/// same drawing code the app uses, then quits. brag-output renders its video from these.
enum IntroExporter {
    static let duration = 3.2

    @MainActor
    static func runIfRequested() {
        guard let folder = ProcessInfo.processInfo.environment["HEADROOM_EXPORT_INTRO"] else { return }
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let frames = Int(duration * 60)
        for i in 0..<frames {
            let t = Double(i) / 60
            let view = Canvas { context, size in IntroFrame.draw(in: &context, size: size, t: t) }
                .frame(width: 1920, height: 1080)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 1
            guard let image = renderer.cgImage,
                  let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { continue }
            try? png.write(to: URL(fileURLWithPath: folder).appendingPathComponent(String(format: "frame_%04d.png", i)))
        }
        exit(0)
    }
}
#endif
