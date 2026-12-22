import AppKit
import SwiftUI
import XCTest
@testable import Gizmate

/// The panel beside the sidebar is as wide as the window leaves it, whatever is in it: a filter on Tools
/// changed its cards, and the panel with them.
@MainActor
final class DetailCardTests: XCTestCase {
    func testAWidePageDoesNotPushThePanelOut() {
        var width: CGFloat = 0
        let view = DetailCard { Color.clear.frame(width: 2000, height: 2000) }
            .background(GeometryReader { geometry in Color.clear.onAppear { width = geometry.size.width } })
        let hosting = NSHostingView(rootView: HStack(spacing: 0) { Color.clear.frame(width: 212); view })
        hosting.sizingOptions = []
        hosting.frame = NSRect(x: 0, y: 0, width: 1000, height: 720)
        let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        XCTAssertEqual(width, 788)
    }
}
