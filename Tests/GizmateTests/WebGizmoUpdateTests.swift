import XCTest
@testable import Gizmate

/// A shipped tool takes the app's changes to files the person never touched, keeps
/// the files they changed, and waits for them when both sides changed the same one.
final class WebGizmoUpdateTests: XCTestCase {
    private var scratch: URL!
    private var bundled: URL { scratch.appending(path: "bundle") }
    private var root: URL { scratch.appending(path: "Gizmos") }
    private var tool: URL { root.appending(path: "x") }

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory.appending(path: "update-\(UUID().uuidString)")
        ship(["gizmo.json": "{1}", "index.html": "v1"])
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: bundled.appending(path: "x"), to: tool)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: scratch) }

    func testUntouchedFilesTakeTheNewVersionAndEditedOnesStay() {
        update()
        XCTAssertEqual(read(WebGizmoLibrary.shipped + "/index.html"), "v1", "a fresh copy keeps what it came from")
        write("index.html", "mine")
        ship(["gizmo.json": "{2}", "index.html": "v1"])
        update()
        XCTAssertEqual(read("gizmo.json"), "{2}")
        XCTAssertEqual(read("index.html"), "mine")
        XCTAssertFalse(WebGizmoLibrary.hasUpdate(tool))
    }

    func testBothChangedWaitsAndUpdateKeepsTheirsAside() {
        update()
        write("index.html", "mine")
        ship(["gizmo.json": "{1}", "index.html": "v2"])
        update()
        XCTAssertEqual(read("index.html"), "mine")
        XCTAssertTrue(WebGizmoLibrary.hasUpdate(tool))

        WebGizmoLibrary.takeUpdate(tool)
        XCTAssertEqual(read("index.html"), "v2")
        let kept = (try? FileManager.default.contentsOfDirectory(atPath: tool.appending(path: ".gizmate").path))?.first { $0.hasPrefix("mine-") }
        XCTAssertEqual(kept.map { read(".gizmate/\($0)/index.html") }, "mine")
        update()
        XCTAssertFalse(WebGizmoLibrary.hasUpdate(tool), "settled: the same version is not offered again")
    }

    func testKeepMineIsNotAskedAgainUntilTheNextChange() {
        update()
        write("index.html", "mine")
        ship(["gizmo.json": "{1}", "index.html": "v2"])
        update()
        WebGizmoLibrary.keepMine(tool)
        update()
        XCTAssertEqual(read("index.html"), "mine")
        XCTAssertFalse(WebGizmoLibrary.hasUpdate(tool))
        ship(["gizmo.json": "{1}", "index.html": "v3"])
        update()
        XCTAssertTrue(WebGizmoLibrary.hasUpdate(tool))
    }

    /// Seeded before `.gizmate/shipped` was kept: a file is the app's when git ever had it.
    func testToolsSeededBeforeTheBaseUseTheShippedHistory() {
        let v1 = Set(["{1}", "v1"].map { WebGizmoLibrary.gitID(Data($0.utf8)) })
        ship(["gizmo.json": "{2}", "index.html": "v2"])
        update(known: v1)
        XCTAssertEqual(read("index.html"), "v2")

        try? FileManager.default.removeItem(at: tool.appending(path: ".gizmate"))
        write("index.html", "mine")
        ship(["gizmo.json": "{3}", "index.html": "v3"])
        update(known: v1.union([WebGizmoLibrary.gitID(Data("{2}".utf8))]))
        XCTAssertEqual(read("index.html"), "mine")
        XCTAssertTrue(WebGizmoLibrary.hasUpdate(tool))

        // Nothing the app ever shipped: the person's own tool under that name is left alone.
        try? FileManager.default.removeItem(at: tool.appending(path: ".gizmate"))
        write("gizmo.json", "{own}")
        update(known: [])
        XCTAssertEqual(read("gizmo.json"), "{own}")
        XCTAssertFalse(FileManager.default.fileExists(atPath: tool.appending(path: WebGizmoLibrary.shipped).path))
    }

    func testGitIDIsGitsBlobID() {
        XCTAssertEqual(WebGizmoLibrary.gitID(Data("hello\n".utf8)), "ce013625030ba8dba906f756967f9e9ca394464a")
    }

    private func update(known: Set<String> = []) { WebGizmoLibrary.update("x", from: bundled, in: root, known: known) }

    private func ship(_ files: [String: String]) {
        for (name, text) in files {
            let url = bundled.appending(path: "x/\(name)")
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? Data(text.utf8).write(to: url)
        }
    }

    private func write(_ path: String, _ text: String) { try? Data(text.utf8).write(to: tool.appending(path: path)) }
    private func read(_ path: String) -> String? { (try? Data(contentsOf: tool.appending(path: path))).map { String(decoding: $0, as: UTF8.self) } }
}
