import XCTest
@testable import Gizmate

/// The chat's model popover and Settings › Models must read the same catalog.
/// The popover used to draw from the curated `LLMModel.all` floor, so every
/// model a provider's /models call discovered was visible in Settings and
/// absent from the chat — including the one Anthropic API-key model the user
/// wanted, while the Claude Code (OAuth) twin they were not signed into was
/// the only "Claude" on offer.
final class ModelCatalogTests: XCTestCase {
    func testEveryCloudProviderHasACatalogRow() {
        let titles = Set(ModelGrouping.catalog.map(\.title))
        for provider in CloudProvider.allCases {
            XCTAssertTrue(titles.contains(provider.displayName),
                          "\(provider) has no row in ModelGrouping.catalog")
        }
        XCTAssertTrue(titles.contains("Ollama (local)"))
        XCTAssertTrue(titles.contains("Ollama (cloud)"))
    }

    func testOfferedIncludesDiscoveredCloudModelsAndDropsEmptyProviders() {
        // Seed one API-key provider the way discovery does. Nothing curated
        // exists for `.anthropic`, so this row was empty before the fix.
        CloudModelCache.update(provider: .anthropic, models: [
            .init(id: "claude-opus-5", displayName: "Claude Opus 5")
        ])

        let offered = ModelGrouping.offered
        let anthropic = offered.first { $0.title == CloudProvider.anthropic.displayName }

        XCTAssertEqual(anthropic?.models.map(\.id), ["claude-opus-5"],
                       "a discovered API-key model reaches the chat popover")
        XCTAssertTrue(offered.allSatisfy { !$0.models.isEmpty },
                      "a provider with nothing to offer is not a heading over nothing")
        XCTAssertTrue(offered.contains { $0.models.contains { $0.id == "gpt-oss:20b" } },
                      "the curated Ollama floor is still there")
    }

    /// A picture is a request's need, not a job's: both jobs offer text-only models too.
    func testOfferedKeepsModelsThatCannotSeePictures() {
        XCTAssertTrue(ModelGrouping.offered.flatMap(\.models).contains { $0.id == "gpt-oss:20b" })
    }
}
