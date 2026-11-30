import AppKit
import AVFoundation
import SwiftUI

/// The opening sting. A line slashes open and swells into a lit bar, a second bar stacks on it,
/// a dim bar slides out, the sparkle bursts in on the beat, and the wordmark rises into place.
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
        .accessibilityLabel("Plenty. Space and speed, measured.")
        .accessibilityHint("Click to skip")
    }

    private func leave() {
        guard !leaving else { return }
        sound.fadeOut(Self.fadeDuration + 0.2)
        withAnimation(.easeInOut(duration: Self.fadeDuration)) { leaving = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.fadeDuration) { onFinish() }
    }

    /// Debug only: PLENTY_INTRO_T=<seconds> freezes the intro on one frame, for checking stills.
    private static var frozenTime: Double? {
        #if DEBUG
        ProcessInfo.processInfo.environment["PLENTY_INTRO_T"].flatMap(Double.init)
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
///   0.00–0.22  a line slashes open from the centre, flares at its ends
///   0.15       it swells into the lower bar on a spring, white-hot, cooling to pink/violet
///   0.24–0.60  the upper bar stacks on top; the dim bar slides out
///   0.50       the sparkle bursts into the cleared space (the music's main hit), with a ripple
///   0.00–0.90  camera eases in from slightly closer
///   0.72–1.12  light sweep across the lit parts
///   1.00       mark springs left; wordmark letters rise out of a slot, 35 ms apart
///   1.45       tagline settles while its tracking tightens
enum IntroFrame {
    static let base = NSColor(srgbRed: 0x0B / 255, green: 0x08 / 255, blue: 0x14 / 255, alpha: 1)
    static let pink = Palette.hex(0xFF7AD9)
    static let violet = Palette.hex(0x8B5CFF)
    static let lavender = Palette.hex(0xA98BFF)
    static let ink = Palette.hex(0xF6F2FC)

    static let word = "Plenty"
    static let tagline = Brand.tagline
    static let wordSize: CGFloat = 132, wordKern: CGFloat = -1.5
    static let startMark: CGFloat = 320, finalMark: CGFloat = 220, gap: CGFloat = 22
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

        drawShockwave(in: &stage, center: CGPoint(x: markCenter.x + (PlentyMarkGeometry.sparkle.x - 0.5) * markSize,
                                                  y: markCenter.y + (PlentyMarkGeometry.sparkle.y - 0.5) * markSize),
                      size: markSize, t: t)
        drawMark(in: &stage, center: markCenter, size: markSize, t: t)
        drawWordmark(in: &stage, font: wordFont, left: markCenter.x + markSize / 2 + gap, baseline: cy + 46, t: t)
    }

    // MARK: Mark

    private static func drawMark(in context: inout GraphicsContext, center: CGPoint, size s: CGFloat, t: Double) {
        typealias G = PlentyMarkGeometry
        let place = CGAffineTransform(translationX: center.x - s / 2, y: center.y - s / 2).scaledBy(x: s, y: s)
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y).applying(place) }
        let midX = G.barX + G.barWidth / 2

        // The lower bar: a line slashes open from the centre, then swells into the bar.
        let open = expoOut(progress(t, 0, 0.22))
        let swell = spring(t, 0.15, response: 0.42, damping: 0.55)
        let half = G.barWidth / 2 * open
        let lowerHeight = lerp(0.018, G.barHeight, swell)
        var lit = Path()
        if open > 0 {
            let y = G.lowerBarY + G.barHeight / 2 - lowerHeight / 2
            lit.addPath(G.bar(y: y, width: max(0.004, half * 2), height: max(0.004, lowerHeight), x: midX - half).applying(place))
        }

        // The upper bar stacks on top with a spring; the dim bar slides out after it.
        let stack = spring(t, 0.24, response: 0.36, damping: 0.6)
        if stack > 0 {
            let y = lerp(G.lowerBarY, G.upperBarY, stack)
            lit.addPath(G.bar(y: y).applying(place))
        }
        let slide = spring(t, 0.34, response: 0.36, damping: 0.7)
        if slide > 0 {
            let tint = lavender.opacity(0.3 + 0.18 * (1 - progress(t, 0.5, 1.0)))
            context.fill(G.bar(y: G.dimBarY, width: max(0.004, G.dimBarWidth * CGFloat(slide))).applying(place), with: .color(tint))
        }

        // On the hit, the sparkle bursts into the cleared space.
        var spark = Path()
        let burst = spring(t, hitTime - 0.04, response: 0.4, damping: 0.5)
        if burst > 0 {
            spark = G.sparklePath(radius: max(0.001, G.sparkleRadius * CGFloat(burst))).applying(place)
            lit.addPath(spark)
        }
        guard !lit.isEmpty else { return }

        let heat = pow(1 - progress(t, 0.05, 0.6), 2)
        let pulse = t >= hitTime ? exp(-(t - hitTime) * 5) : 0
        context.drawLayer { layer in
            layer.addFilter(.shadow(color: violet.opacity(0.7 + 0.3 * max(heat, pulse)), radius: s * (0.05 + 0.1 * max(heat, pulse))))
            layer.fill(lit, with: .linearGradient(Gradient(colors: [pink, violet]),
                                                  startPoint: point(0, 0.1), endPoint: point(0, 0.9)))
            if heat > 0.001 { layer.fill(lit, with: .color(.white.opacity(0.85 * heat))) }
            if pulse > 0.001 { layer.fill(spark, with: .color(.white.opacity(0.85 * pulse))) }
        }

        // Flares riding the ends of the line while it opens.
        let flare = (1 - open) * min(1, t / 0.04)
        if flare > 0.01 {
            for x in [midX - half, midX + half] {
                let c = point(x, G.lowerBarY + G.barHeight / 2)
                let r = 0.16 * s
                context.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                             with: .radialGradient(Gradient(colors: [.white.opacity(0.9 * flare), pink.opacity(0.5 * flare), .clear]),
                                                   center: c, startRadius: 0, endRadius: r))
            }
        }

        // A glint of light sweeping across the lit parts.
        let sweep = progress(t, 0.72, 1.12)
        if sweep > 0, sweep < 1 {
            var glint = context
            glint.clip(to: lit)
            let u = lerp(-0.4, 1.4, inOutCubic(sweep))
            glint.fill(Path(CGRect(x: 0, y: 0, width: 1, height: 1).applying(place)), with: .linearGradient(
                Gradient(stops: [.init(color: .clear, location: 0), .init(color: .white.opacity(0.42), location: 0.5), .init(color: .clear, location: 1)]),
                startPoint: point(u - 0.22, 0.1), endPoint: point(u + 0.1, 0.95)))
        }
    }

    /// On impact, a soft ripple of light runs outward and fades. No hard outline.
    private static func drawShockwave(in context: inout GraphicsContext, center: CGPoint, size s: CGFloat, t: Double) {
        let p = progress(t, hitTime, hitTime + 0.6)
        guard p > 0, p < 1 else { return }
        let r = s * (0.3 + 0.95 * expoOut(p))
        let band = s * (0.10 + 0.08 * p)
        let outer = r + band
        let c = center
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
/// PLENTY_EXPORT_INTRO=<folder> renders the intro to PNG frames (1920×1080, 60 fps) from the
/// same drawing code the app uses, then quits. brag-output renders its video from these.
enum IntroExporter {
    static let duration = 3.2

    @MainActor
    static func runIfRequested() {
        guard let folder = ProcessInfo.processInfo.environment["PLENTY_EXPORT_INTRO"] else { return }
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
