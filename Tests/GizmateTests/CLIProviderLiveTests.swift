@testable import Gizmate
import XCTest

/// The CLI subscriptions against the real `claude` and `agy` on this Mac.
/// Network and a signed-in CLI, so skipped unless GIZMATE_LIVE_CLI=1.
final class CLIProviderLiveTests: XCTestCase {
    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GIZMATE_LIVE_CLI"] == "1", "set GIZMATE_LIVE_CLI=1")
        CLITools.readShellPATH()
    }

    func testClaudeAnswersThroughItsOwnCLI() async throws {
        let status = await ClaudeCLI.status()
        try XCTSkipUnless(status == .signedIn, "claude is \(status)")
        let models = await ClaudeCLI.models()
        XCTAssertTrue(models.contains { $0.id == "haiku" }, "\(models.map(\.id))")
        var partials = 0
        let started = Date()
        let answer = try await ClaudeCLIClient(model: "haiku").complete(
            systemPrompt: "Reply with exactly the word APPLE and nothing else.", userPrompt: "Go",
            images: [], thinkingLevel: .low, onPartial: { _ in partials += 1 })
        XCTAssertEqual(answer.trimmingCharacters(in: .whitespacesAndNewlines), "APPLE", "the system prompt must be the gizmo's")
        XCTAssertGreaterThan(partials, 0)
        print("claude haiku answered in \(String(format: "%.2f", Date().timeIntervalSince(started)))s")
    }

    /// OpenCode's free models need no account: an installed `opencode` answers.
    func testOpenCodeListsItsFreeModelsAndAnswers() async throws {
        let status = await OpenCodeCLI.status()
        try XCTSkipUnless(status == .signedIn, "opencode is not installed")
        let listed = await OpenCodeCLI.models()
        let models = try XCTUnwrap(listed, "opencode models failed")
        XCTAssertFalse(models.isEmpty)
        XCTAssertTrue(models.allSatisfy { OpenCodeCLI.untrained.contains($0.id) }, "\(models.map(\.id))")
        let model = try XCTUnwrap(models.first?.id)
        var partials = 0
        let started = Date()
        let answer: String
        do {
            answer = try await OpenCodeClient(model: "opencode/\(model)").complete(
                systemPrompt: "Reply with exactly the word APPLE and nothing else.", userPrompt: "Go",
                images: [], thinkingLevel: .low, onPartial: { _ in partials += 1 })
        } catch where ModelFailure.reason(error.localizedDescription) == .limit {
            // Zen's free quota is per network. Refused, it must fail in seconds, not hang.
            XCTAssertLessThan(Date().timeIntervalSince(started), 30)
            throw XCTSkip("OpenCode's free quota is used up here: \(error.localizedDescription)")
        }
        XCTAssertEqual(answer.trimmingCharacters(in: .whitespacesAndNewlines), "APPLE", "the system prompt must be the gizmo's")
        XCTAssertGreaterThan(partials, 0)
        print("opencode \(model) answered in \(String(format: "%.2f", Date().timeIntervalSince(started)))s")
    }

    func testAntigravityListsItsModels() async throws {
        let status = await AntigravityCLI.status()
        try XCTSkipUnless(status == .signedIn, "agy is \(status)")
        let models = await AntigravityCLI.models()
        XCTAssertFalse(models.isEmpty)
    }

    /// About a minute on Google's side, so it has its own switch: GIZMATE_LIVE_AGY=1.
    func testAntigravityAnswers() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GIZMATE_LIVE_AGY"] == "1", "set GIZMATE_LIVE_AGY=1")
        let status = await AntigravityCLI.status()
        try XCTSkipUnless(status == .signedIn, "agy is \(status)")
        let models = await AntigravityCLI.models()
        let model = try XCTUnwrap(models.first?.id)
        let answer = try await AntigravityClient(model: model).complete(
            systemPrompt: "Reply with exactly the word APPLE and nothing else.", userPrompt: "Go",
            images: [], thinkingLevel: .low, onPartial: { _ in })
        XCTAssertTrue(answer.contains("APPLE"), answer)
    }
}
