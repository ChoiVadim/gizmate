import XCTest
@testable import Gizmate

final class ModelRoutingTests: XCTestCase {
    /// `scope.rawValue` is the analytics `model_scope`, and the defaults keys
    /// hold every existing choice: renaming either would reset or split them.
    func testScopeRawValuesSurviveTheTierRename() {
        XCTAssertEqual(ModelUseScope.fast.rawValue, "textActions")
        XCTAssertEqual(ModelUseScope.standard.rawValue, "askGizmate")
        XCTAssertEqual(ModelUseScope.fast.defaultsKey, "textModelID")
        XCTAssertEqual(ModelUseScope.standard.defaultsKey, "askGizmateModelID")
        XCTAssertEqual(ModelUseScope.fast.thinkingDefaultsKey, "textThinkingLevel")
        XCTAssertEqual(ModelUseScope.standard.thinkingDefaultsKey, "askGizmateThinkingLevel")
    }

    func testEverydayThinkingDefaultsToLegacyThinkingLevel() {
        XCTAssertEqual(ModelUseScope.fast.defaultThinkingLevel(legacyThinkingRawValue: ThinkingLevel.medium.rawValue), .medium)
    }

    func testEverydayThinkingDefaultsLowWithoutLegacySelection() {
        XCTAssertEqual(ModelUseScope.fast.defaultThinkingLevel(legacyThinkingRawValue: nil), .low)
    }

    func testAskGizmateThinkingDefaultsHigh() {
        XCTAssertEqual(ModelUseScope.standard.defaultThinkingLevel(legacyThinkingRawValue: ThinkingLevel.low.rawValue), .high)
    }

    func testLatestTagResolvesToBareTagCuratedModel() {
        // `ollama pull gemma4` lists as "gemma4:latest"; a selection stored
        // under that id must keep resolving to the curated bare-tag entry.
        XCTAssertEqual(LLMModel.option(id: "gemma4:latest").id, "gemma4")
        XCTAssertEqual(LLMModel.canonicalOllamaID("gemma4:latest"), "gemma4")
        XCTAssertEqual(LLMModel.canonicalOllamaID("gpt-oss:20b"), "gpt-oss:20b")
    }

    /// An id no provider offers any more is not quietly some other model.
    func testAnUnknownIDIsNotAKnownModel() {
        XCTAssertNil(LLMModel.known(id: "gpt-2-retired"))
        XCTAssertEqual(LLMModel.known(id: "opencode/hy4-flash-free")?.cloudProvider, .openCode)
        XCTAssertNil(LLMModel.known(id: "opencode/big-pickle"), "a free model that trains on the text is never called")
    }
}
