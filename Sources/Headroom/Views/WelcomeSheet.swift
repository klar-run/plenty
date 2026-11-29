import SwiftUI

/// Shown once, after the first intro: what Headroom is, in three promises, and the one
/// optional permission.
struct WelcomeSheet: View {
    @Environment(AppModel.self) private var model
    let onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(spacing: 14) {
                HeadroomMark(size: 44, ghost: Palette.hex(0xA98BFF).opacity(0.3))
                    .shadow(color: Palette.violet.opacity(0.5), radius: 12)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Welcome to \(Brand.name)")
                        .font(.readout(24, weight: .bold))
                    Text(Brand.tagline)
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 18) {
                point(glyph: .overview, color: PageTheme.overview.primary,
                      title: "Measures, never scores",
                      detail: "Every number comes from macOS, and you can check it in Finder or Activity Monitor. When nothing is wrong, Headroom says so.")
                point(glyph: .cleanup, color: PageTheme.cleanup.primary,
                      title: "You review everything",
                      detail: "Nothing is removed until you confirm, and files go to the Trash, so you can restore them from History.")
                point(glyph: nil, color: Palette.amber,
                      title: "Full Disk Access is optional",
                      detail: "Headroom needs it only to measure and empty the Trash. It never reads your documents, mail or messages.")
            }
            .padding(20)
            .glassSurface(cornerRadius: 16)

            HStack(spacing: 10) {
                if !model.hasFullDiskAccess {
                    TintedButton(title: "Allow Full Disk Access…", icon: "lock-open", color: Palette.amber) {
                        model.openFullDiskAccessSettings()
                    }
                }
                Spacer()
                GradientPillButton(title: "Get started", theme: .memory, action: onDone)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(28)
        .frame(width: 540)
        .background { AmbientBackground(theme: .memory) }
    }

    private func point(glyph: BrandGlyph.Kind?, color: Color, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Group {
                if let glyph { BrandGlyph(glyph, size: 18, dim: 0.45) } else { Icon("lock", size: 17, weight: 2.2) }
            }
                .foregroundStyle(color)
                .frame(width: 36, height: 36)
                .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
