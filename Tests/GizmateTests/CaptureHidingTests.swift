import AppKit
import XCTest
@testable import Gizmate

/// Two captures that overlap must leave every window as it was, whichever ends first.
@MainActor
final class CaptureHidingTests: XCTestCase {
    func testOverlappingCapturesRestoreTheWindowsAsTheyWere() throws {
        // macOS 27 reads `.none` back for good in a process without Screen Recording, though the
        // window server has the right value. A capture needs that grant, so the app is not affected.
        let probe = NSWindow()
        probe.sharingType = .none
        probe.sharingType = .readOnly
        try XCTSkipUnless(probe.sharingType == .readOnly, "needs Screen Recording on macOS 27")

        let shown = NSWindow(), secret = NSWindow()
        shown.sharingType = .readOnly
        secret.sharingType = .none
        let windows = [shown, secret]

        CaptureHiding.begin(windows: windows)
        CaptureHiding.begin(windows: windows)
        XCTAssertEqual(shown.sharingType, .none)
        CaptureHiding.end()
        XCTAssertEqual(shown.sharingType, .none, "still hidden while the second capture runs")
        CaptureHiding.end()
        XCTAssertEqual(shown.sharingType, .readOnly)
        XCTAssertEqual(secret.sharingType, .none, "a window that was private stays private")

        // An extra end is harmless.
        CaptureHiding.end()
        XCTAssertEqual(shown.sharingType, .readOnly)
    }
}
