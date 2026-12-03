import AppKit
import PlentyCore
import SwiftUI

/// At the foot of the sidebar when a new version is out.
struct UpdateHint: View {
    @Environment(Updater.self) private var updater
    let release: Release
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Label {
                    Text("Plenty \(release.version) is out")
                } icon: {
                    Icon("sparkles", size: 13, weight: 2.4).foregroundStyle(PageTheme.memory.gradient)
                }
                .font(.callout.weight(.medium))
                Spacer(minLength: 4)
                Button(action: updater.later) {
                    Icon("x", size: 10, weight: 2.6)
                        .foregroundStyle(.secondary)
                        .frame(width: 18, height: 18)
                        .background(Color.primary.opacity(hovering ? 0.1 : 0.05), in: Circle())
                }
                .buttonStyle(.plain)
                .onHover { hovering = $0 }
                .help("Remind me later")
                .accessibilityLabel("Remind me later")
            }
            Text("You have \(updater.currentVersion).")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 6) {
                TintedButton(title: "Download", icon: "circle-arrow-down", color: PageTheme.memory.primary) {
                    updater.download()
                }
                Button("What's new") { updater.isShowingSheet = true }
                    .buttonStyle(.link)
                    .font(.caption)
            }
            .padding(.top, 2)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(cornerRadius: 12)
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(PageTheme.memory.primary.opacity(0.3), lineWidth: 1))
        .padding(10)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

/// The new version's release notes and what to do about it. Also answers Check for Updates…
/// when there's nothing new, or the check failed.
struct UpdateSheet: View {
    @Environment(Updater.self) private var updater

    var body: some View {
        Group {
            if let result = updater.manualResult {
                answer(result)
            } else if let release = updater.available {
                offer(release)
            } else {
                answer(.upToDate)
            }
        }
        .padding(28)
        .frame(width: 520)
        .background { AmbientBackground(theme: .memory) }
    }

    // MARK: A new version

    private func offer(_ release: Release) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 14) {
                PlentyMark(size: 44, ghost: Palette.hex(0xA98BFF).opacity(0.3))
                    .shadow(color: Palette.violet.opacity(0.5), radius: 12)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Plenty \(release.version) is available")
                        .font(.readout(22, weight: .bold))
                    Text(subtitle(release))
                        .foregroundStyle(.secondary)
                }
            }

            ScrollView {
                ReleaseNotes(markdown: release.notes)
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 280)
            .fixedSize(horizontal: false, vertical: true)
            .glassSurface(cornerRadius: 14)

            if updater.installedWithHomebrew {
                HStack(spacing: 10) {
                    Icon("square-terminal", size: 15, weight: 2.2).foregroundStyle(.secondary)
                    Text("Installed with Homebrew? Update with \(Text("brew upgrade --cask plenty").font(.callout.monospaced()))")
                    Spacer(minLength: 0)
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString("brew upgrade --cask plenty", forType: .string)
                    } label: {
                        Icon("copy", size: 13, weight: 2.2)
                    }
                    .buttonStyle(.borderless)
                    .help("Copy the command")
                }
                .font(.callout)
                .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                Button("Skip This Version", action: updater.skip)
                    .buttonStyle(.link)
                    .foregroundStyle(.secondary)
                Spacer()
                TintedButton(title: "Later", color: .secondary, action: updater.later)
                    .keyboardShortcut(.cancelAction)
                GradientPillButton(title: "Download", icon: "circle-arrow-down", theme: .memory, action: updater.download)
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    private func subtitle(_ release: Release) -> String {
        var text = "You have \(updater.currentVersion)"
        if let date = release.published {
            text += " · released " + date.formatted(date: .abbreviated, time: .omitted)
        }
        return text
    }

    // MARK: Nothing new, or the check failed

    private func answer(_ result: Updater.ManualResult) -> some View {
        VStack(spacing: 14) {
            switch result {
            case .upToDate:
                TintedIcon(icon: "circle-check", color: Palette.green, size: 48)
                Text("Plenty is up to date")
                    .font(.readout(20, weight: .bold))
                Text("You have \(updater.currentVersion), the newest version.")
                    .foregroundStyle(.secondary)
            case .failed(let message):
                TintedIcon(icon: "cloud", color: Palette.amber, size: 48)
                Text("Couldn't check for updates")
                    .font(.readout(20, weight: .bold))
                Text(message)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                if case .failed = result {
                    TintedButton(title: "Try Again", icon: "refresh-cw", color: PageTheme.memory.primary) {
                        updater.checkNow()
                    }
                    .disabled(updater.isChecking)
                }
                GradientPillButton(title: "OK", theme: .memory, action: updater.dismissSheet)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity)
    }
}

/// GitHub release notes, line by line: headings, bullets and paragraphs, with inline
/// Markdown (bold, code, links) inside each.
struct ReleaseNotes: View {
    let markdown: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            let blocks = Self.blocks(markdown)
            if blocks.isEmpty {
                Text("No release notes.").foregroundStyle(.secondary)
            }
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                switch block {
                case .heading(let text):
                    Text(Self.inline(text))
                        .font(.headline)
                        .padding(.top, 4)
                case .bullet(let text):
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Circle().fill(PageTheme.memory.primary).frame(width: 5, height: 5)
                            .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
                        Text(Self.inline(text))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                case .paragraph(let text):
                    Text(Self.inline(text))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .font(.callout)
        .tint(PageTheme.memory.primary)
        .textSelection(.enabled)
    }

    enum Block: Equatable {
        case heading(String), bullet(String), paragraph(String)
    }

    /// Splits release notes into blocks. Lines of one paragraph are joined; the checksum line
    /// at the end of each release is left out, since it's for people verifying the download.
    static func blocks(_ markdown: String) -> [Block] {
        var blocks: [Block] = []
        var paragraph: [String] = []
        func flush() {
            if !paragraph.isEmpty { blocks.append(.paragraph(paragraph.joined(separator: " "))) }
            paragraph = []
        }
        for raw in markdown.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { flush(); continue }
            if line.hasPrefix("SHA-256") { flush(); continue }
            if line.hasPrefix("#") {
                flush()
                blocks.append(.heading(line.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces)))
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
                flush()
                blocks.append(.bullet(String(line.dropFirst(2))))
            } else if case .bullet(let text) = blocks.last, paragraph.isEmpty, raw.hasPrefix(" ") {
                blocks[blocks.count - 1] = .bullet(text + " " + line)    // a wrapped bullet
            } else {
                paragraph.append(line)
            }
        }
        flush()
        return blocks
    }

    static func inline(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }
}
