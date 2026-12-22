import XCTest
@testable import Gizmate

/// The wordmark fell back to the system's monospaced face unnoticed, because the lookup named a folder the bundle has not.
final class GizmateFontTests: XCTestCase {
    func testTheWordmarkIsPixelify() {
        XCTAssertEqual(GizmateFont.pixelPrompt(size: 18).familyName, "Pixelify Sans")
    }
}
