import XCTest
@testable import Gizmate

/// Codex already signed in on this Mac is the login Gizmate uses (Vadim, 2026-12-22): a new install said
/// "Connect an AI model" to someone whose Codex worked.
final class CodexCLITests: XCTestCase {
    func testOnlyAChatGPTLoginIsBorrowed() {
        XCTAssertEqual(CodexCLI.token(in: ["result": ["authMethod": "chatgpt", "authToken": "t"]]), "t")
        XCTAssertNil(CodexCLI.token(in: ["result": ["authMethod": "apikey", "authToken": "sk"]]), "a key bills per use")
        XCTAssertNil(CodexCLI.token(in: ["result": ["authMethod": NSNull(), "authToken": NSNull()]]))
        XCTAssertNil(CodexCLI.token(in: ["error": ["message": "unknown method"]]), "an older Codex")
    }

    func testATokenSaysWhenItEndsAndWhoseItIs() throws {
        let claims = try JSONSerialization.data(withJSONObject: ["exp": 4_000_000_000, "https://api.openai.com/auth": ["chatgpt_account_id": "acc"]])
        let body = claims.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        let lent = try XCTUnwrap(CodexCLI.credentials(from: "h.\(body).s"))
        XCTAssertEqual(lent.accountId, "acc")
        XCTAssertFalse(lent.isExpiring(within: 120))
        XCTAssertEqual(lent.refreshToken, "", "Codex renews it, Gizmate never does")
        XCTAssertNil(CodexCLI.credentials(from: "not a token"))
    }

    /// Tools know this error by its words (`ui.unset`), and show a button instead of a red line.
    func testNothingToAnswerNamesTheProvidersPage() {
        XCTAssertTrue(NoModelError().localizedDescription.contains("Settings › Providers"))
    }

    /// The real `codex` on this Mac, and one word from its plan. GIZMATE_LIVE_CLI=1
    func testLiveCodexLendsItsLogin() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GIZMATE_LIVE_CLI"] == "1", "set GIZMATE_LIVE_CLI=1")
        try XCTSkipIf(CodexCLI.executable == nil, "no codex here")
        let start = Date()
        let lent = await CodexCLI.borrow()
        try XCTSkipIf(lent == nil, "codex is not signed in to ChatGPT here")
        print("LENT in", Date().timeIntervalSince(start))
        let model = try XCTUnwrap(ModelLadder.pick(LLMModel.codexModels, for: .fast))
        let answer = try await LLMBackendFactory.backend(for: model).complete(
            systemPrompt: "Reply with the single word OK.", userPrompt: "Say OK.", images: [], thinkingLevel: .low, onPartial: { _ in })
        XCTAssertTrue(answer.uppercased().contains("OK"), answer)
    }
}
