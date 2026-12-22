import XCTest

@testable import Gizmate

final class DiskScanTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "scan-\(UUID().uuidString)").resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: folder.appending(path: "big/deep"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: folder.appending(path: "small"), withIntermediateDirectories: true)
        try Data(repeating: 1, count: 3_000_000).write(to: folder.appending(path: "big/deep/movie"))
        try Data(repeating: 1, count: 2_000_000).write(to: folder.appending(path: "photo"))
        try Data(repeating: 1, count: 10_000).write(to: folder.appending(path: "small/note"))
        // None may be counted again: a second name for the movie, a clone of the photo (a Finder copy), a link back to the top.
        try FileManager.default.linkItem(at: folder.appending(path: "big/deep/movie"), to: folder.appending(path: "big/deep/same"))
        try FileManager.default.copyItem(at: folder.appending(path: "photo"), to: folder.appending(path: "small/copy"))
        try FileManager.default.createSymbolicLink(at: folder.appending(path: "small/loop"), withDestinationURL: folder)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    func testTreeIsBiggestFirstAndCountsEverythingOnce() async throws {
        let result = await (try DiskScan(path: folder.path)).run()
        let tree = try XCTUnwrap(result)
        let items = try XCTUnwrap(tree["items"] as? [[String: Any]])
        XCTAssertEqual(items.count, 2, "the photo or its clone, whichever was read first, never both")
        XCTAssertEqual(items[0]["name"] as? String, "big")
        let size = try XCTUnwrap(tree["size"] as? Int)
        XCTAssertGreaterThan(size, 5_009_000)
        XCTAssertLessThan(size, 5_300_000, "the hard link, the clone and the loop add nothing")
        XCTAssertEqual(tree["files"] as? Int, 6)
        XCTAssertEqual(tree["denied"] as? Int, 0)
    }

    func testStopEndsWithNothing() async throws {
        let scan = try DiskScan(path: folder.path)
        scan.stop()
        let result = await scan.run()
        XCTAssertNil(result)
    }

    func testAFileIsRefused() {
        XCTAssertThrowsError(try DiskScan(path: folder.appending(path: "photo").path))
    }
}
