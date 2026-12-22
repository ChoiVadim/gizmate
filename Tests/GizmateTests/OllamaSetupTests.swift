import XCTest
@testable import Gizmate

final class OllamaSetupTests: XCTestCase {
    func testLocalOllamaCatalogExcludesAccountRequiredCloudModels() {
        XCTAssertFalse(LLMModel.localOllamaModels.isEmpty)
        XCTAssertTrue(LLMModel.localOllamaModels.allSatisfy { !$0.isCloud })
        XCTAssertTrue(LLMModel.ollamaCloudModels.allSatisfy(\.isCloud))
        XCTAssertTrue(LLMModel.ollamaCloudModels.contains { $0.id == "gpt-oss:120b-cloud" })
    }

    func testFreeTierCloudModelIsNotMarkedPaid() {
        // gpt-oss:120b is the only Ollama cloud model on the free tier.
        XCTAssertFalse(LLMModel.option(id: "gpt-oss:120b-cloud").requiresPaidOllamaPlan)
        // Local models never require a paid plan.
        XCTAssertFalse(LLMModel.option(id: "gpt-oss:20b").requiresPaidOllamaPlan)
        // Non-Ollama cloud providers are out of scope for this flag.
        XCTAssertFalse(LLMModel.option(id: "gpt-5.4-mini").requiresPaidOllamaPlan)
    }

    func testPaidCloudModelIsFlagged() {
        // A discovered Ollama cloud model that isn't on the free allowlist.
        let paid = LLMModel(
            id: "deepseek-v3.1:671b-cloud",
            shortName: "deepseek-v3.1:671b",
            displayName: "deepseek-v3.1:671b",
            backend: .ollama(requiresAccount: true),
            supportsImages: false
        )
        XCTAssertTrue(paid.requiresPaidOllamaPlan)
    }
}
