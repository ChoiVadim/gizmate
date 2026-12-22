@testable import Gizmate
import IOKit.pwr_mgt
import XCTest

/// A save reloads a resident into the same instance: what the old page held must end with it.
@MainActor
final class WebGizmoReloadTests: XCTestCase {
    func testAReloadReleasesTheOldPagesKeepAwake() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "reload-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(#"{"name": "Awake", "icon": "cup.and.saucer", "place": "left"}"#.utf8).write(to: folder.appending(path: "gizmo.json"))
        try Data("<p>awake</p>".utf8).write(to: folder.appending(path: "index.html"))
        let instance = WebGizmoInstance(gizmo: try WebGizmo.load(id: "awake", folder: folder), mode: .live, storage: [:])

        var id = IOPMAssertionID(0)
        XCTAssertEqual(IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                                                   IOPMAssertionLevel(kIOPMAssertionLevelOn), "Gizmate reload test" as CFString, &id), kIOReturnSuccess)
        instance.assertions.insert(id)
        let recording = NSObject()
        instance.recorder = recording
        instance.load()

        XCTAssertTrue(instance.assertions.isEmpty)
        XCTAssertNil(IOPMAssertionCopyProperties(id)?.takeRetainedValue(), "the old page's assertion is still held")
        XCTAssertTrue(instance.recorder === recording, "a save must not end a running recording")
    }

    /// The page of a tool's own window stays in it while it is hidden: taken out by a save, the next card came up empty.
    func testASaveLeavesThePageInItsOwnHiddenWindow() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "card-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(#"{"name": "Card", "icon": "doc", "place": "background"}"#.utf8).write(to: folder.appending(path: "gizmo.json"))
        try Data("<p>card</p>".utf8).write(to: folder.appending(path: "index.html"))
        let instance = WebGizmoInstance(gizmo: try WebGizmo.load(id: "card", folder: folder), mode: .live, storage: [:])
        instance.showFloating(["frame": ["x": -9000, "y": -9000, "width": 200, "height": 100]])
        let window = try XCTUnwrap(instance.webView.window)
        instance.hidePanel()
        instance.park()
        XCTAssertTrue(instance.webView.window === window)
        instance.close()
    }

    /// A press accepted while the page was gone reaches the page that comes, also when that is another instance.
    func testAPressWaitsForThePageAndSurvivesAReloadAndAReplacement() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "waits-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(#"{"name": "Waits", "icon": "doc", "place": "background"}"#.utf8).write(to: folder.appending(path: "gizmo.json"))
        try Data("<p>waits</p>".utf8).write(to: folder.appending(path: "index.html"))
        let gizmo = try WebGizmo.load(id: "waits", folder: folder)
        let old = WebGizmoInstance(gizmo: gizmo, mode: .live, storage: [:]), new = WebGizmoInstance(gizmo: gizmo, mode: .live, storage: [:])
        old.emit("press", ["selection": "important"])
        old.emit("clipboard", [:])
        XCTAssertEqual(old.waiting.map(\.event), ["press"], "only what comes from outside waits")
        old.load()
        XCTAssertEqual(old.waiting.count, 1)

        new.inherit(from: old)
        XCTAssertEqual(new.waiting.first?.data["selection"] as? String, "important")
        XCTAssertTrue(old.waiting.isEmpty)
        new.events.insert("press")
        new.heard("press")
        XCTAssertTrue(new.waiting.isEmpty, "told once the page listens")
        old.close()
        new.close()
    }

    /// A preview whose page is gone by the time it loads ends at once: nothing else would end it.
    func testAPreviewWithNoPageLeftEnds() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "gone-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(#"{"name": "Gone", "icon": "doc", "place": "ring"}"#.utf8).write(to: folder.appending(path: "gizmo.json"))
        try Data("<p>gone</p>".utf8).write(to: folder.appending(path: "index.html"))
        let preview = WebGizmoInstance(gizmo: try WebGizmo.load(id: "gone", folder: folder), mode: .preview, storage: [:])
        var ended = false
        preview.onClose = { ended = true }
        try FileManager.default.removeItem(at: folder.appending(path: "index.html"))
        preview.load()
        XCTAssertTrue(ended)
    }

    /// Launch trusts a preview.png only when a preview drew it after the last change to the gizmo.
    func testOnlyAPreviewsOwnPictureStandsInAtLaunch() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "previewed-\(UUID().uuidString)")
        let state = folder.appending(path: ".gizmate")
        try FileManager.default.createDirectory(at: state, withIntermediateDirectories: true)
        try Data(#"{"name": "Ring", "icon": "doc", "place": "ring"}"#.utf8).write(to: folder.appending(path: "gizmo.json"))
        try Data("<p>ring</p>".utf8).write(to: folder.appending(path: "index.html"))
        let gizmo = try WebGizmo.load(id: "ring", folder: folder)
        let past = Date().addingTimeInterval(-60)
        for file in ["gizmo.json", "index.html"] {
            try FileManager.default.setAttributes([.modificationDate: past], ofItemAtPath: folder.appending(path: file).path)
        }

        try Data("png".utf8).write(to: state.appending(path: "preview.png"))
        XCTAssertFalse(WebGizmos.previewIsCurrent(gizmo), "a picture a real run wrote is not a preview")
        try Data().write(to: state.appending(path: "preview-rendered"))
        XCTAssertTrue(WebGizmos.previewIsCurrent(gizmo))
        try Data("<p>changed</p>".utf8).write(to: folder.appending(path: "index.html"))
        XCTAssertFalse(WebGizmos.previewIsCurrent(gizmo), "an edit since the preview needs a new one")
    }

    /// A page nobody opened may not put the key window up: two did, on everyone's first launch.
    @MainActor
    func testAPageCountsAsOpenedOnlyOnceItIsShownOrPressed() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "opened-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try #"{"name": "Edge", "place": "left"}"#.write(to: folder.appending(path: "gizmo.json"), atomically: true, encoding: .utf8)
        try "<p>".write(to: folder.appending(path: "index.html"), atomically: true, encoding: .utf8)
        let gizmo = try WebGizmo.load(id: "edge", folder: folder)
        let edge = WebGizmoInstance(gizmo: gizmo, mode: .live, storage: [:])
        XCTAssertFalse(edge.opened)
        edge.emit("notes", [:])
        XCTAssertFalse(edge.opened)
        edge.emit("show", [:])
        XCTAssertTrue(edge.opened)
        XCTAssertTrue(WebGizmoInstance(gizmo: gizmo, mode: .run, storage: [:]).opened)
        XCTAssertFalse(WebGizmoInstance(gizmo: gizmo, mode: .preview, storage: [:]).opened)
    }
}
