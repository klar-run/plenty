import AppKit
import HeadroomCore
import SwiftUI

// MARK: - Palette

/// Bright, saturated hues: vivid on dark, still legible on light.
enum Palette {
    static func hex(_ value: UInt32) -> Color {
        Color(.sRGB,
              red: Double((value >> 16) & 0xFF) / 255,
              green: Double((value >> 8) & 0xFF) / 255,
              blue: Double(value & 0xFF) / 255)
    }

    static let cyan = hex(0x00D2FF)
    static let blue = hex(0x2F7BFF)
    static let violet = hex(0x8B5CFF)
    static let magenta = hex(0xFF3DB8)
    static let green = hex(0x22E07A)
    static let teal = hex(0x00C2A8)
    static let amber = hex(0xFFB020)
    static let coral = hex(0xFF4D5E)
    static let indigo = hex(0x5B6CFF)
    static let sky = hex(0x1EB8FF)
    static let orange = hex(0xFF7A1A)
    static let slate = hex(0x8A94A6)
    static let red = hex(0xFF3B4E)
    static let yellow = hex(0xFFD23F)
}

// MARK: - Page themes

/// Each section has its own colour pair, like CleanMyMac's modules, so you always know
/// where you are. Used for the ambient background, hero controls and sidebar tiles.
struct PageTheme: Equatable {
    let primary: Color
    let secondary: Color

    var gradient: LinearGradient {
        LinearGradient(colors: [primary, secondary], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static let overview = PageTheme(primary: Palette.cyan, secondary: Palette.blue)
    static let memory = PageTheme(primary: Palette.violet, secondary: Palette.magenta)
    static let cleanup = PageTheme(primary: Palette.green, secondary: Palette.teal)
    static let largeFiles = PageTheme(primary: Palette.amber, secondary: Palette.coral)
    static let history = PageTheme(primary: Palette.sky, secondary: Palette.indigo)
    static let danger = PageTheme(primary: Palette.orange, secondary: Palette.red)
    static let caution = PageTheme(primary: Palette.yellow, secondary: Palette.orange)
}

extension Route {
    var theme: PageTheme {
        switch self {
        case .overview: .overview
        case .memory: .memory
        case .cleanup: .cleanup
        case .largeFiles: .largeFiles
        case .history: .history
        }
    }

    var glyph: BrandGlyph.Kind {
        switch self {
        case .overview: .overview
        case .memory: .memory
        case .cleanup: .cleanup
        case .largeFiles: .largeFiles
        case .history: .history
        }
    }

    var title: String {
        switch self {
        case .overview: "Overview"
        case .memory: "Memory"
        case .cleanup: "Cleanup"
        case .largeFiles: "Large Files"
        case .history: "History"
        }
    }
}

// MARK: - Backgrounds and surfaces

/// The canvas everything sits on. Colour is only ever laid over a clean base: deep blue-black
/// in dark mode, near-white in light. Never over the system's mid-grey window colour, which
/// turns any translucent hue dusty.
enum Backdrop {
    static let darkBase = Palette.hex(0x0B0D13)
    static let lightBase = Palette.hex(0xF7F8FB)

    /// Mixes `tint` into `base` in sRGB. Unlike opacity over grey, this keeps the hue clean.
    static func blend(_ base: Color, _ tint: Color, _ amount: Double) -> Color {
        guard let b = NSColor(base).usingColorSpace(.sRGB),
              let t = NSColor(tint).usingColorSpace(.sRGB),
              let mixed = b.blended(withFraction: amount, of: t) else { return base }
        return Color(nsColor: mixed)
    }

    /// The page base, faintly tinted with the page's colour.
    static func page(_ theme: PageTheme, _ scheme: ColorScheme) -> Color {
        scheme == .dark ? blend(darkBase, theme.primary, 0.09) : blend(lightBase, theme.primary, 0.035)
    }

    /// The sidebar: a step darker (or lighter) than the page so the split reads without a grey slab.
    static func sidebar(_ theme: PageTheme, _ scheme: ColorScheme) -> Color {
        scheme == .dark ? blend(Palette.hex(0x08090E), theme.primary, 0.06) : blend(Palette.hex(0xEEF0F5), theme.primary, 0.03)
    }
}

/// The current page's theme, so shared surfaces (sidebar, action bars) can match it.
private struct PageThemeKey: EnvironmentKey {
    static let defaultValue = PageTheme.overview
}

extension EnvironmentValues {
    var pageTheme: PageTheme {
        get { self[PageThemeKey.self] }
        set { self[PageThemeKey.self] = newValue }
    }
}

/// A clean colour glow behind each page, from the top corners.
struct AmbientBackground: View {
    let theme: PageTheme
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        ZStack {
            Backdrop.page(theme, scheme)
            RadialGradient(colors: [theme.primary.opacity(dark ? 0.30 : 0.20), .clear],
                           center: UnitPoint(x: 0.08, y: -0.1), startRadius: 0, endRadius: 600)
            RadialGradient(colors: [theme.secondary.opacity(dark ? 0.22 : 0.14), .clear],
                           center: UnitPoint(x: 1.0, y: -0.05), startRadius: 0, endRadius: 520)
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.4), value: theme)
    }
}

/// The sidebar's base, matching the current page.
struct SidebarBackground: View {
    @Environment(\.pageTheme) private var theme
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Backdrop.sidebar(theme, scheme)
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.4), value: theme)
    }
}

/// A card: a clean lift off the canvas with a crisp 1 px edge. No material, because blur
/// samples the colour behind it and greys it out.
private struct SurfaceModifier: ViewModifier {
    let cornerRadius: CGFloat
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let dark = scheme == .dark
        content
            .background(dark ? Color.white.opacity(0.05) : Color.white.opacity(0.82), in: shape)
            .overlay(
                shape.strokeBorder(
                    dark
                        ? LinearGradient(colors: [.white.opacity(0.14), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom)
                        : LinearGradient(colors: [.black.opacity(0.05), .black.opacity(0.08)], startPoint: .top, endPoint: .bottom),
                    lineWidth: 1))
            .shadow(color: .black.opacity(dark ? 0.28 : 0.06), radius: dark ? 10 : 8, y: dark ? 4 : 2)
    }
}

/// An opaque bar pinned to an edge of a page, in the page's own colour.
private struct PageBarModifier: ViewModifier {
    @Environment(\.pageTheme) private var theme
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content.background {
            ZStack {
                Backdrop.page(theme, scheme)
                scheme == .dark ? Color.white.opacity(0.04) : Color.white.opacity(0.6)
            }
            .ignoresSafeArea()
        }
    }
}

/// Every page draws its own header, so the window title is hidden (macOS 26+, matching
/// PageStatus). Earlier systems keep the native title and subtitle.
struct HiddenWindowTitle: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.toolbar(removing: .title)
        } else {
            content
        }
    }
}

/// The page's status line ("Measured 21:56"), quiet, at the leading edge of the toolbar.
/// The page's own actions follow it, so "Measured 21:56 ⟳" reads as one unit.
private struct PageStatus: ViewModifier {
    let text: String

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.toolbar {
                if !text.isEmpty {
                    ToolbarItem(placement: .navigation) {
                        Text(text)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .fixedSize()
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
            }
        } else {
            content.navigationSubtitle(text)
        }
    }
}

/// Scrolling content fades out under the clear toolbar instead of colliding with it.
private struct TopScrollFade: ViewModifier {
    func body(content: Content) -> some View {
        content.mask {
            GeometryReader { geometry in
                VStack(spacing: 0) {
                    Color.clear.frame(height: max(0, geometry.safeAreaInsets.top - 4))
                    LinearGradient(colors: [.black.opacity(0), .black], startPoint: .top, endPoint: .bottom)
                        .frame(height: 28)
                    Color.black
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .ignoresSafeArea()
        }
    }
}

extension View {
    func pageStatus(_ text: String) -> some View {
        modifier(PageStatus(text: text))
    }

    func topScrollFade() -> some View {
        modifier(TopScrollFade())
    }

    func ambientBackground(_ theme: PageTheme) -> some View {
        background { AmbientBackground(theme: theme) }
    }

    /// Card surface with a crisp 1 px edge and a tight shadow. Sharp, not hazy.
    func glassSurface(cornerRadius: CGFloat = 14) -> some View {
        modifier(SurfaceModifier(cornerRadius: cornerRadius))
    }

    /// Background for bars pinned to a page edge (replaces the grey `.bar` material).
    func pageBar() -> some View {
        modifier(PageBarModifier())
    }
}

// MARK: - Icon tiles

/// A small gradient tile with a white Lucide icon, like System Settings but brighter.
struct IconTile: View {
    let glyph: BrandGlyph.Kind
    let theme: PageTheme
    var size: CGFloat = 22

    var body: some View {
        BrandGlyph(glyph, size: size * 0.66, dim: 0.45)
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(theme.gradient, in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                    .strokeBorder(.white.opacity(0.25), lineWidth: 0.5))
    }
}

/// An icon in a softly tinted rounded square, used inline in cards.
struct TintedIcon: View {
    let icon: String
    let color: Color
    var size: CGFloat = 32

    var body: some View {
        Icon(icon, size: size * 0.5, weight: 2.25)
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.16), in: RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
    }
}

// MARK: - Ring gauge

/// A circular gauge that animates to a measured fraction. Never used for scores.
struct RingGauge<Center: View>: View {
    let fraction: Double
    var colors: [Color]
    var lineWidth: CGFloat = 14
    @ViewBuilder var center: Center

    @State private var shown: Double = 0

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.primary.opacity(0.09), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, shown))
                .stroke(
                    AngularGradient(colors: colors, center: .center,
                                    startAngle: .degrees(0), endAngle: .degrees(360 * max(shown, 0.01))),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: (colors.last ?? .clear).opacity(0.55), radius: lineWidth * 0.35)
            center
        }
        .padding(lineWidth / 2)
        .onAppear {
            withAnimation(.spring(duration: 1.1, bounce: 0.15)) { shown = min(1, max(0, fraction)) }
        }
        .onChange(of: fraction) { _, value in
            withAnimation(.spring(duration: 0.8, bounce: 0.1)) { shown = min(1, max(0, value)) }
        }
    }
}

// MARK: - Hero button

/// The big round call to action (Scan, Find): a lit disc inside a meter scale.
struct HeroButton: View {
    let title: String
    let glyph: BrandGlyph.Kind
    let theme: PageTheme
    var diameter: CGFloat = 176
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            ZStack {
                TickRing(colors: [theme.primary, theme.secondary], count: 84, tickLength: 9, tickWidth: 2.5,
                         level: hovering ? 1 : 0.45)
                Circle()
                    .fill(theme.gradient)
                    .overlay(
                        Circle()
                            .fill(LinearGradient(colors: [.white.opacity(0.35), .clear], startPoint: .top, endPoint: .center))
                            .padding(3))
                    .overlay(Circle().strokeBorder(.white.opacity(0.45), lineWidth: 1))
                    .shadow(color: theme.primary.opacity(hovering ? 0.7 : 0.45), radius: hovering ? 26 : 16, y: 6)
                    .padding(26)
                VStack(spacing: 6) {
                    BrandGlyph(glyph, size: diameter * 0.2, dim: 0.5)
                    Text(title)
                        .font(.readout(diameter * 0.085, weight: .bold))
                }
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
            }
            .frame(width: diameter, height: diameter)
            .contentShape(Circle())
        }
        .buttonStyle(PressableStyle())
        .onHover { over in withAnimation(.easeOut(duration: 0.25)) { hovering = over } }
    }
}

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

/// Wide glowing pill for the main action of a page ("Clean 6.5 GB").
struct GradientPillButton: View {
    let title: String
    var icon: String? = nil
    let theme: PageTheme
    var isEnabled = true
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon { Icon(icon, size: 15, weight: 2.4) }
                Text(title).monospacedDigit()
            }
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 22)
            .frame(height: 38)
            .background(Capsule().fill(isEnabled ? AnyShapeStyle(theme.gradient) : AnyShapeStyle(Color.gray.opacity(0.4))))
            .overlay(Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 1))
            .shadow(color: isEnabled ? theme.primary.opacity(hovering ? 0.65 : 0.45) : .clear, radius: hovering ? 12 : 8, y: 4)
            .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .disabled(!isEnabled)
        .onHover { over in withAnimation(.snappy(duration: 0.2)) { hovering = over } }
    }
}

/// Compact secondary button: tinted capsule, coloured label.
struct TintedButton: View {
    let title: String
    var icon: String? = nil
    var color: Color
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { Icon(icon, size: 13, weight: 2.4) }
                Text(title)
            }
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(color.opacity(hovering ? 0.26 : 0.16), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .onHover { over in withAnimation(.snappy(duration: 0.15)) { hovering = over } }
    }
}

// MARK: - Scanning animation

/// A meter scale with a lit sweep running around it, and the current step underneath.
struct ScanningRing: View {
    let theme: PageTheme
    let title: String
    let detail: String
    var diameter: CGFloat = 196

    var body: some View {
        VStack(spacing: 30) {
            ZStack {
                TickRing(colors: [theme.primary, theme.secondary], count: 96, tickLength: 14, tickWidth: 3, sweeping: true)
                Circle()
                    .fill(theme.primary.opacity(0.08))
                    .overlay(Circle().strokeBorder(theme.primary.opacity(0.18), lineWidth: 1))
                    .padding(34)
                BrandGlyph(.scan, size: diameter * 0.24, dim: 0.35)
                    .foregroundStyle(theme.gradient)
            }
            .frame(width: diameter, height: diameter)

            VStack(spacing: 8) {
                Text(title).font(.readout(20, weight: .bold))
                Text(detail)
                    .foregroundStyle(.secondary)
                    .contentTransition(.opacity)
                    .animation(.easeInOut(duration: 0.25), value: detail)
            }
        }
    }
}

// MARK: - Page hero (idle state)

/// The landing state of an action page: title, promise, hero button, three reassurances.
struct ActionLanding: View {
    let theme: PageTheme
    let title: String
    let message: String
    let buttonTitle: String
    let buttonGlyph: BrandGlyph.Kind
    let points: [(icon: String, text: String)]
    let action: () -> Void

    var body: some View {
        VStack(spacing: 30) {
            VStack(spacing: 10) {
                Text(title)
                    .font(.readout(30, weight: .bold))
                Text(message)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
            }
            HeroButton(title: buttonTitle, glyph: buttonGlyph, theme: theme, action: action)
                .padding(.vertical, 6)
            HStack(spacing: 0) {
                ForEach(Array(points.enumerated()), id: \.offset) { index, point in
                    if index > 0 {
                        Rectangle().fill(.primary.opacity(0.1)).frame(width: 1, height: 28)
                    }
                    HStack(spacing: 8) {
                        Icon(point.icon, size: 15, weight: 2.2)
                            .foregroundStyle(theme.primary)
                        Text(point.text)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 18)
                }
            }
            .padding(.vertical, 12)
            .glassSurface(cornerRadius: 14)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Success mark

struct SuccessMark: View {
    let theme: PageTheme
    var isWarning = false
    @State private var appeared = false

    var body: some View {
        let style = isWarning ? PageTheme.caution : theme
        ZStack {
            Circle()
                .fill(style.gradient)
                .overlay(Circle().strokeBorder(.white.opacity(0.4), lineWidth: 1))
                .frame(width: 72, height: 72)
                .shadow(color: style.primary.opacity(0.55), radius: 12, y: 5)
                .scaleEffect(appeared ? 1 : 0.6)
            Icon(isWarning ? "circle-alert" : "check", size: 34, weight: 3)
                .foregroundStyle(.white)
                .scaleEffect(appeared ? 1 : 0.3)
                .opacity(appeared ? 1 : 0)
        }
        .onAppear {
            withAnimation(.spring(duration: 0.6, bounce: 0.45)) { appeared = true }
        }
    }
}

// MARK: - Small helpers

/// `Label` with a Lucide icon.
struct IconLabel: View {
    let text: String
    let icon: String

    init(_ text: String, icon: String) {
        self.text = text
        self.icon = icon
    }

    var body: some View {
        Label { Text(text) } icon: { Icon(icon, size: 15, weight: 2.2) }
    }
}

/// A friendly empty state with a gradient icon, used instead of ContentUnavailableView.
struct EmptyState: View {
    let icon: String
    let theme: PageTheme
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 14) {
            Icon(icon, size: 30, weight: 2)
                .foregroundStyle(.white)
                .frame(width: 64, height: 64)
                .background(theme.gradient, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .shadow(color: theme.primary.opacity(0.45), radius: 10, y: 4)
            Text(title).font(.title2.weight(.bold))
            Text(message)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
