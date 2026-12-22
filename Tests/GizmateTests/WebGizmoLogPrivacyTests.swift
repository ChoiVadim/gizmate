import XCTest
@testable import Gizmate

/// `.gizmate/log.txt` is plain text that agents read: a text message or a sign-in code never reaches it.
@MainActor
final class WebGizmoLogPrivacyTests: XCTestCase {
    func testMessagesAndCodesAreLoggedByShape() {
        let chats: [[String: Any]] = [["name": "Bank", "last": ["text": "Your code is 482913"]]]
        XCTAssertEqual(WebGizmoBridge.loggedResult("imessage.chats", chats), "[1 item]")
        XCTAssertEqual(WebGizmoBridge.loggedResult("imessage.history", chats), "[1 item]")
        for method in ["clipboard.write", "imessage.send"] {
            let line = WebGizmoBridge.loggedArguments(method, ["text": "482913"])
            XCTAssertEqual(line, "{text: <6 characters>}")
        }
        let output: [String: Any] = ["code": 0, "stdout": "Your code is 482913"]
        XCTAssertFalse(WebGizmoBridge.loggedResult("exec", output, private: true).contains("482913"))
        XCTAssertTrue(WebGizmoBridge.loggedResult("exec", output).contains("482913"))
        XCTAssertEqual(WebGizmoBridge.loggedArguments("toast", "Copied"), "\"Copied\"")
    }
}
