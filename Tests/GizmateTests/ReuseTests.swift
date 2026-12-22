import AppKit
import WebKit
import XCTest
@testable import Gizmate

/// What is kept between opens (the ring, an edge's glass, a shared page process, the shipped-tools stamp) is
/// kept only while it is still right.
@MainActor
final class ReuseTests: XCTestCase {
    private func item(_ label: String, _ inside: [RingItem?] = [], run: @escaping () -> Void = {}) -> RingItem {
        RingItem(label: label, image: NSImage(), handler: run, subItems: inside)
    }

    func testARingIsReusedOnlyForTheSameButtonsInTheSamePlaces() {
        let ring = [item("Ask"), nil, item("Folder", [item("Note"), item("Color")])]
        XCTAssertTrue(RingItem.sameShape(ring, [item("Ask"), nil, item("Folder", [item("Note"), item("Color")])]))
        XCTAssertFalse(RingItem.sameShape(ring, [nil, item("Ask"), item("Folder", [item("Note"), item("Color")])]), "moved")
        XCTAssertFalse(RingItem.sameShape(ring, [item("Ask"), nil, item("Folder", [item("Color"), item("Note")])]), "another fan")
        XCTAssertFalse(RingItem.sameShape(ring, [item("Ask"), nil, item("Folder")]), "no fan")
    }

    func testAKeptRingIsTheSameOneAndARingOfAnotherShapeIsNot() {
        let first = RadialActionMenuController.ring(centeredOn: .zero, ignoring: nil, slots: [item("A"), item("B")], onDismiss: {})
        let again = RadialActionMenuController.ring(centeredOn: NSPoint(x: 9, y: 9), ignoring: nil, slots: [item("A"), item("B")], onDismiss: {})
        XCTAssertTrue(first === again)
        let other = RadialActionMenuController.ring(centeredOn: .zero, ignoring: nil, slots: [item("A"), item("C")], onDismiss: {})
        XCTAssertFalse(first === other)
    }

    /// The selected text a press would carry must not outlive the ring it was picked from.
    func testAnEmptiedButtonRunsNothingAndKeepsItsShape() {
        var ran = 0
        let button = item("Folder", [item("Note") { ran += 1 }]) { ran += 1 }
        button.hollow.handler()
        button.hollow.subItems[0]?.handler()
        XCTAssertEqual(ran, 0)
        XCTAssertTrue(RingItem.sameShape([button], [button.hollow]))
    }

    /// The strip's window has no room for the open panel kept behind it.
    func testAHiddenDockViewKeepsItsSizeWhenTheWindowChanges() {
        let root = DockContentView(frame: NSRect(x: 0, y: 0, width: 500, height: 500)), kept = NSView(), shown = NSView()
        root.addSubview(kept)
        root.addSubview(shown)
        root.shadowMargin = 10
        kept.isHidden = true
        root.setFrameSize(NSSize(width: 60, height: 300))
        XCTAssertEqual(kept.frame.size, NSSize(width: 480, height: 480))
        XCTAssertEqual(shown.frame.size, NSSize(width: 40, height: 280))
    }

    /// A tool opened before is still in its panel, unless its page was taken out by a save.
    func testAPageRestsInItsPanelUntilItIsTakenOut() {
        func box() -> (NSView, WKWebView) {
            let box = NSView(), web = WKWebView()
            box.addSubview(web)
            return (box, web)
        }
        let (a, webA) = box(), (b, _) = box()
        let slot = DockPageSlot(id: "a", page: a)
        slot.open("b", make: { b }, reused: { XCTFail("b is new") })
        XCTAssertTrue(a.isHidden)
        XCTAssertFalse(b.isHidden)

        var shown = false
        slot.open("a", make: { XCTFail("a rests here"); return NSView() }, reused: { shown = true })
        XCTAssertTrue(shown)
        XCTAssertFalse(a.isHidden)
        XCTAssertTrue(b.isHidden)

        webA.removeFromSuperview()
        let (again, _) = box()
        slot.open("a", make: { again }, reused: { XCTFail("its page is gone") })
        XCTAssertNil(a.superview)
        XCTAssertEqual(slot.subviews, [b, again])
    }

    func testAToolIsAsShippedUntilAFileOfItsChanges() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = folder.appending(path: "app"), ours = app.appending(path: "ask"), mine = folder.appending(path: "mine/ask")
        for place in [ours, mine] { try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true) }
        XCTAssertFalse(WebGizmoLibrary.isAsShipped(mine, from: app), "nothing the app shipped")
        for file in ["gizmo.json", "index.html"] {
            try Data(file.utf8).write(to: ours.appending(path: file))
            try Data(file.utf8).write(to: mine.appending(path: file))
        }
        XCTAssertTrue(WebGizmoLibrary.isAsShipped(mine, from: app))
        try Data("two".utf8).write(to: mine.appending(path: "index.html"))
        XCTAssertFalse(WebGizmoLibrary.isAsShipped(mine, from: app))
    }

    func testTheShippedStampChangesWithAnyFile() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = folder.appending(path: "app"), root = folder.appending(path: "root")
        let shipped = app.appending(path: "ask"), base = root.appending(path: "ask/\(WebGizmoLibrary.shipped)")
        for place in [shipped, base] {
            try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
            try Data("one".utf8).write(to: place.appending(path: "index.html"))
        }
        let before = WebGizmoLibrary.state(of: root, from: app)
        XCTAssertEqual(before, WebGizmoLibrary.state(of: root, from: app))
        try Data("three".utf8).write(to: shipped.appending(path: "index.html"))
        let updated = WebGizmoLibrary.state(of: root, from: app)
        XCTAssertNotEqual(before, updated)
        try Data("older".utf8).write(to: base.appending(path: "index.html"))
        XCTAssertNotEqual(updated, WebGizmoLibrary.state(of: root, from: app), "a tool brought back from a backup")
    }

    func testThePageScriptHasNoPlaceholderLeftAndKeepsStorageThatLooksLikeOne() throws {
        let folder = FileManager.default.temporaryDirectory
        let gizmo = WebGizmo(id: "x", folder: folder, name: "X", icon: .symbol("circle"), iconIsFrontApp: false, places: [.ring],
                             window: true, size: NSSize(width: 100, height: 100), options: [], apps: [])
        let script = WebGizmoAssets.bridgeScript(gizmo: gizmo, mode: .run, storage: ["k": "__CSS__"], option: nil)
        XCTAssertTrue(script.contains(#"{"k":"__CSS__"}"#))
        for name in ["__GIZMO__", "__STORAGE__", "__COMPONENTS__", "__ACCENT__", "__RADIUS__"] { XCTAssertFalse(script.contains(name), name) }
    }
}
