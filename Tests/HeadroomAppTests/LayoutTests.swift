import CoreGraphics
import Testing
@testable import Headroom

@Suite struct LayoutTests {
    private let items = [CGSize(width: 180, height: 20), CGSize(width: 140, height: 20),
                         CGSize(width: 130, height: 20), CGSize(width: 170, height: 20)]

    /// Regression: FlowLayout once answered SwiftUI's minimum-width probe (a zero proposal) with
    /// its full one-line width, so the Memory page couldn't narrow and pushed the sidebar away.
    @Test func minimumWidthIsTheWidestItem() {
        let size = FlowLayout.size(of: items, width: 0, spacing: 22, lineSpacing: 8)
        #expect(size.width == 180)
        #expect(size.height == 20)    // one line high: doesn't inflate the window's minimum height
    }

    @Test func noProposalIsOneLine() {
        let size = FlowLayout.size(of: items, width: nil, spacing: 22, lineSpacing: 8)
        let oneLine: CGFloat = 180 + 140 + 130 + 170 + 3 * 22
        #expect(size.width == oneLine, "got \(size)")
        #expect(size.height == 20)
    }

    @Test func wrapsAtTheProposedWidth() {
        let size = FlowLayout.size(of: items, width: 400, spacing: 22, lineSpacing: 8)
        #expect(size.width == 400)
        let twoLines: CGFloat = 20 * 2 + 8    // 180+140 fit; 130+170 wrap to a second line
        #expect(size.height == twoLines, "got \(size)")
    }
}
