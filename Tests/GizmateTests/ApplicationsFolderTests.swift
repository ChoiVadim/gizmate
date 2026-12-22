import XCTest
@testable import Gizmate

final class ApplicationsFolderTests: XCTestCase {
    func testOnlyACopyThatCannotStayIsMisplaced() {
        let home = URL(fileURLWithPath: "/Users/sam")
        func misplaced(_ path: String) -> Bool { ApplicationsFolder.isMisplaced(URL(fileURLWithPath: path), home: home) }
        XCTAssertTrue(misplaced("/private/var/folders/x/T/AppTranslocation/1/d/Gizmate.app"))
        XCTAssertTrue(misplaced("/Volumes/Gizmate/Gizmate.app"))
        XCTAssertTrue(misplaced("/Users/sam/Downloads/Gizmate.app"))
        XCTAssertFalse(misplaced("/Applications/Gizmate.app"))
        XCTAssertFalse(misplaced("/Users/sam/Applications/Gizmate.app"))
        XCTAssertFalse(misplaced("/Users/sam/code/gizmate/dist/Gizmate.app"))
        XCTAssertFalse(misplaced("/Users/sam/Downloads/gizmate/.build/debug"))
    }

    func testANewInstallIsCopiedAndANewerOneIsKept() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "move-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        func app(_ folder: String, build: String) throws -> URL {
            let contents = root.appending(path: "\(folder)/Gizmate.app/Contents")
            try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
            try PropertyListSerialization.data(fromPropertyList: ["CFBundleVersion": build], format: .xml, options: 0)
                .write(to: contents.appending(path: "Info.plist"))
            return root.appending(path: "\(folder)/Gizmate.app")
        }
        func build(_ app: URL) -> String? { NSDictionary(contentsOf: app.appending(path: "Contents/Info.plist"))?["CFBundleVersion"] as? String }
        let apps = root.appending(path: "Applications")
        try FileManager.default.createDirectory(at: apps, withIntermediateDirectories: true)
        let moved = try ApplicationsFolder.install(app("Downloads", build: "10"), in: apps)
        XCTAssertEqual(moved.path, apps.appending(path: "Gizmate.app").path)
        XCTAssertEqual(build(moved), "10")
        _ = try ApplicationsFolder.install(app("Old", build: "9"), in: apps)
        XCTAssertEqual(build(moved), "10", "an older download does not replace a newer install")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: apps.path), ["Gizmate.app"])
    }
}
