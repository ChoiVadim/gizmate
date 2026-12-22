import AppKit
import XCTest
@testable import Gizmate

/// The main queue does not re-enter from a nested run loop, so a
/// consent card run with `runModal` from a task on the main actor stopped every
/// other task and the MCP socket until someone answered it.
@MainActor
final class GizmateAlertPresentationTests: XCTestCase {
    func testAnAwaitedCardLeavesTheMainActorRunning() async throws {
        let card = GizmateAlertController(title: "Allow Test?", message: "A card nobody sees.",
                                          primaryButtonTitle: "Allow", secondaryButtonTitle: "Cancel")
        card.window?.alphaValue = 0
        let answer = Task { await card.present() }
        var served = false
        DispatchQueue.main.async { served = true }
        for _ in 0..<100 where !served { try await Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertTrue(served, "a main-queue block ran while the card was up")
        XCTAssertEqual(card.window?.isVisible, true, "and the card is still waiting")

        card.close()
        let response = await answer.value
        XCTAssertEqual(response, .cancel, "closing the card answers Cancel")
    }
}

@MainActor
final class GizmateAlertVisibilityTests: XCTestCase {
    /// A tool is pressed over another app, so the card must show while Gizmate is not the front one.
    func testACardShowsOverAnotherApp() throws {
        let card = GizmateAlertController(title: "T", message: "M", primaryButtonTitle: "OK", secondaryButtonTitle: nil)
        XCTAssertFalse(try XCTUnwrap(card.window).hidesOnDeactivate)
    }
}

@MainActor
final class GizmateAlertPressTests: XCTestCase {
    /// The middle of a button is the button, not the glass around it.
    func testAPressLandsOnTheButton() throws {
        let card = GizmateAlertController(title: "Title", message: "A message that says what is asked, on more than one line of the card.",
                                          primaryButtonTitle: "Go", secondaryButtonTitle: "Not Now")
        let root = try XCTUnwrap(card.window?.contentView)
        root.layoutSubtreeIfNeeded()
        func buttons(_ v: NSView) -> [NSButton] { v.subviews.flatMap { [$0 as? NSButton].compactMap { $0 } + buttons($0) } }
        let all = buttons(root)
        XCTAssertEqual(all.count, 2)
        for button in all {
            let middle = button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: root.superview)
            let hit = root.hitTest(middle)
            XCTAssertTrue(hit === button || hit?.isDescendant(of: button) == true, "\(button.title): \(String(describing: hit))")
            XCTAssertTrue(button.acceptsFirstMouse(for: nil))
        }
    }
}
