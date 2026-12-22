import XCTest
@testable import Gizmate

final class ModelChainTests: XCTestCase {
    private func codex(_ slug: String) -> LLMModel {
        LLMModel(id: "codex/\(slug)", apiModelID: slug, shortName: slug, displayName: slug, backend: .cloud(.openAICodex), supportsImages: true)
    }
    private func claude(_ name: String) -> LLMModel {
        LLMModel(id: "claude-code/\(name)", apiModelID: name, shortName: name, displayName: name, backend: .cloud(.anthropicClaudeCode), supportsImages: true)
    }
    private let gptOSS = LLMModel(id: "gpt-oss:20b", shortName: "gpt-oss:20b", displayName: "gpt-oss:20b", backend: .ollama(requiresAccount: false), supportsImages: false)
    private let gemma = LLMModel(id: "gemma4", shortName: "Gemma 4", displayName: "Gemma 4", backend: .ollama(requiresAccount: false), supportsImages: true)

    // MARK: The ladder

    /// This Mac's Codex list on 2026-12-21: the newest small and large models, never the reserve.
    func testTheLadderTakesTheNewestModelOfTheJobsSize() {
        let models = ["gpt-reserve", "gpt-6-luna", "gpt-5.6-terra", "gpt-5.6-luna"].map(codex)
        XCTAssertEqual(ModelLadder.pick(models, for: .fast)?.id, "codex/gpt-6-luna")
        XCTAssertEqual(ModelLadder.pick(models, for: .standard)?.id, "codex/gpt-5.6-terra")
        XCTAssertEqual(ModelLadder.pick(["haiku", "sonnet", "opus"].map(claude), for: .standard)?.id, "claude-code/sonnet")
    }

    func testTheLadderWalksToTheOtherSizeThenToWhateverIsThere() {
        XCTAssertEqual(ModelLadder.pick([codex("gpt-5.6-terra")], for: .fast)?.id, "codex/gpt-5.6-terra")
        XCTAssertEqual(ModelLadder.pick([gptOSS, gemma], for: .fast)?.id, "gpt-oss:20b")
        XCTAssertNil(ModelLadder.pick([codex("gpt-reserve")], for: .fast))
    }

    /// A name with no size (gpt-5.5) is a full model: Bigger questions takes it over a mini.
    func testANameWithoutASizeComesBeforeTheOtherSize() {
        XCTAssertEqual(ModelLadder.pick(["gpt-5.4-mini", "gpt-5.5"].map(codex), for: .standard)?.id, "codex/gpt-5.5")
        XCTAssertEqual(ModelLadder.pick(["gpt-5.4-mini", "gpt-5.5"].map(codex), for: .fast)?.id, "codex/gpt-5.4-mini")
    }

    func testAReleaseDateIsNotAVersion() {
        let dated = LLMModel(id: "claude-haiku-4-5-20251001", shortName: "", displayName: "", backend: .cloud(.anthropic), supportsImages: true)
        let newer = LLMModel(id: "claude-haiku-5-5", shortName: "", displayName: "", backend: .cloud(.anthropic), supportsImages: true)
        XCTAssertEqual(ModelLadder.pick([dated, newer], for: .fast)?.id, "claude-haiku-5-5")
    }

    // MARK: What a failure says

    func testRealFailuresReadAsTheirReason() {
        let cases: [(String, ModelFailure.Reason?)] = [
            // Ask on 2026-12-21, 04:39: the failure this work started from.
            ("Claude: Failed to authenticate: this login reached its time limit and cannot be renewed. Run `claude auth login` to sign in again", .signIn),
            ("Codex rejected the API key. Open settings to update it.", .signIn),
            ("Claude Code is not installed. Install it on the Providers page.", nil),
            ("The network connection was lost.", .down),
            ("You've reached your weekly Opus limit. Resets Monday.", .limit),
            ("Codex: No internet connection.", .down),
            ("Codex: The request was dropped. Try again.", .down),
            ("OpenAI rate limit reached. Try again in a minute, or switch model.", .limit),
            ("You've hit your usage limit. Try again in 20 minutes.", .limit),
            ("Antigravity refused, or the plan's limit is reached.", .limit),
            ("OpenAI: That model isn't available right now. Pick another in settings.", .gone),
            ("Anthropic: Their server had a problem. Try again in a moment.", .down),
            ("OpenCode did not answer session/prompt in 300 seconds.", .down),
            ("Couldn't process that request. Try shorter text or another model.", nil),
        ]
        for (message, reason) in cases {
            XCTAssertEqual(ModelFailure.reason(message), reason, message)
        }
        XCTAssertEqual(ModelFailure.verdict(CancellationError()), .stop)
        XCTAssertEqual(ModelFailure.verdict(URLError(.cancelled)), .stop)
        XCTAssertEqual(ModelFailure.verdict(URLError(.timedOut)), .next(.down))
        XCTAssertEqual(ModelFailure.verdict(TranslationError.outOfCredits(.openAI)), .next(.limit))
        XCTAssertEqual(ModelFailure.verdict(TranslationError.modelDownloading("Downloading… 40%")), .next(nil), "a download is not an hour's rest")
        XCTAssertTrue(ModelFailure.namesAModel("You've reached your weekly Opus limit."))
        XCTAssertFalse(ModelFailure.namesAModel("You've hit your usage limit."))
    }

    func testALimitRestsUntilTheTimeItNames() {
        XCTAssertEqual(ModelFailure.rest(.limit, message: "Try again in 20 minutes."), 1200)
        XCTAssertEqual(ModelFailure.rest(.limit, message: "retry in 30s"), 30)
        XCTAssertEqual(ModelFailure.rest(.limit, message: "resets in 2 hours"), 7200)
        XCTAssertEqual(ModelFailure.rest(.limit, message: "Rate limit reached."), 600)
        XCTAssertEqual(ModelFailure.rest(.down, message: ""), 60)
        XCTAssertEqual(ModelFailure.rest(.limit, message: "retry in 500ms"), 600, "milliseconds are not minutes")
        XCTAssertEqual(ModelFailure.rest(.limit, message: "try again in 90 hours"), 86_400)
    }

    func testAFreeModelsLimitLeavesThePaidOnesOpen() {
        XCTAssertTrue(ModelFailure.isTheModelsOwn(.limit, message: "Rate limit reached.", modelID: "deepseek/deepseek-r1:free"))
        XCTAssertFalse(ModelFailure.isTheModelsOwn(.limit, message: "Rate limit reached.", modelID: "deepseek/deepseek-r1"))
        XCTAssertFalse(ModelFailure.isTheModelsOwn(.signIn, message: "", modelID: "deepseek/deepseek-r1:free"), "a rejected key is the provider's")
    }

    // MARK: The order

    private func steps(pick: String, scope: ModelUseScope = .standard, images: Bool = false,
                       backups: [ModelBackups.Entry] = ModelBackups.decode(""),
                       blocked: [String: String] = [:]) -> [ModelStep] {
        let catalog: [ModelSource: [LLMModel]] = [
            .codex: ["gpt-6-luna", "gpt-5.6-terra"].map(codex),
            .claudeCode: ["haiku", "sonnet", "opus"].map(claude),
            .ollama: [gptOSS, gemma],
        ]
        return ModelPlan.steps(pick: pick, scope: scope, images: images, backups: backups,
                               models: { catalog[$0] ?? [] },
                               blocker: { model in blocked[model.id] ?? (images && !model.supportsImages ? "Can't see pictures" : nil) })
    }

    /// Today's Standard: Claude Opus picked, Claude Code signed out. The pick stays
    /// first and says why; Codex answers; Claude's own backup is skipped too.
    func testASignedOutPickStaysFirstAndTheNextReadyOneAnswers() {
        let signedOut = ["claude-code/opus": "Signed out", "claude-code/sonnet": "Signed out", "claude-code/haiku": "Signed out"]
        let order = steps(pick: "claude-code/opus", blocked: signedOut)
        XCTAssertEqual(order.map(\.id), ["claude-code/opus", "codex/gpt-5.6-terra", "claude-code/sonnet", "gpt-oss:20b"])
        XCTAssertEqual(order.first?.picked, true)
        XCTAssertEqual(order.first?.blocker, "Signed out")
        XCTAssertEqual(order.first(where: \.ready)?.id, "codex/gpt-5.6-terra")
    }

    func testAutomaticIsTheBackupOrderAndEachSourceGivesOneModel() {
        let order = steps(pick: ModelPlan.automatic, scope: .fast)
        XCTAssertEqual(order.map(\.id), ["codex/gpt-6-luna", "claude-code/haiku", "gpt-oss:20b"])
        XCTAssertFalse(order.contains(where: \.picked))
    }

    /// Pictures go only to models that see them; a source picks one that does.
    func testAQuestionWithAPictureSkipsModelsThatCannotSeeOne() {
        let order = steps(pick: "gpt-oss:20b", scope: .fast, images: true)
        XCTAssertEqual(order.first?.blocker, "Can't see pictures")
        XCTAssertTrue(order.dropFirst().allSatisfy(\.model.supportsImages))
    }

    /// A model on this Mac was picked to keep the text here.
    func testALocalPickKeepsItsBackupsLocal() {
        let order = steps(pick: "gemma4")
        XCTAssertTrue(order.allSatisfy { $0.model.isOllama && !$0.model.isCloud }, "\(order.map(\.id))")
    }

    /// A source switched off is never used, even when every one switched on is stuck.
    func testSourcesTurnedOffAreNeverUsed() {
        let codexOnly = ModelBackups.decode("!claudeCode,!ollama,codex")
        XCTAssertEqual(steps(pick: ModelPlan.automatic, scope: .fast, backups: codexOnly).map(\.id), ["codex/gpt-6-luna"])
        let stuck = steps(pick: ModelPlan.automatic, scope: .fast, backups: codexOnly,
                          blocked: ["codex/gpt-6-luna": "Signed out", "codex/gpt-5.6-terra": "Signed out"])
        XCTAssertEqual(stuck.map(\.id), ["codex/gpt-6-luna"])
        XCTAssertFalse(stuck.contains(where: \.ready))
    }

    /// Where a gone pick ran is unknown, so its backups stay on this Mac.
    func testAnIDNoProviderOffersSaysSoAndKeepsTheTextHere() {
        let order = steps(pick: "gpt-2-retired")
        XCTAssertEqual(order.first?.blocker, "No longer offered")
        XCTAssertTrue(order.dropFirst().allSatisfy { $0.model.isOllama && !$0.model.isCloud }, "\(order.map(\.id))")
    }

    // MARK: Settings

    func testTheBackupOrderKeepsItsOrderAndAddsNewSourcesLast() {
        let entries = ModelBackups.decode("ollama,!codex,ollama,nonsense")
        XCTAssertEqual(entries.prefix(2).map(\.source), [.ollama, .codex])
        XCTAssertEqual(entries[1].on, false)
        XCTAssertEqual(entries.count, ModelSource.allCases.count)
        XCTAssertEqual(entries.first { $0.source == .openAI }?.on, false, "a paid key is off until turned on")
        XCTAssertEqual(entries.first { $0.source == .claudeCode }?.on, true)
        XCTAssertEqual(entries.first { $0.source == .ollamaCloud }?.on, true, "an account, and 0.4.1's default model")
        XCTAssertEqual(entries.first { $0.source == .openCode }?.on, false, "the text would go to a free host")
        XCTAssertEqual(ModelBackups.decode(ModelBackups.encode(entries)).map(\.source), entries.map(\.source))
        XCTAssertEqual(Set(entries.map(\.source)).count, entries.count, "a repeated name is one row")
    }

    /// `opencode models --verbose`: only free, active models whose providers don't train on the text.
    func testOpenCodeOffersOnlyFreeModelsThatDoNotTrain() {
        let output = """
        opencode/big-pickle
        {"id": "big-pickle", "providerID": "opencode", "name": "Big Pickle", "status": "active", "cost": {"input": 0, "output": 0}}
        opencode/hy4-flash-free
        {"id": "hy4-flash-free", "providerID": "opencode", "name": "Hy4 Flash Free", "status": "active",
         "cost": {"input": 0, "output": 0}}
        opencode/mimo-v2.6-flash-free
        {"id": "mimo-v2.6-flash-free", "providerID": "opencode", "name": "MiMo", "status": "deprecated", "cost": {"input": 0, "output": 0}}
        opencode/gpt-6-luna
        {"id": "gpt-6-luna", "providerID": "opencode", "name": "GPT", "status": "active", "cost": {"input": 1.2, "output": 4}}
        """
        XCTAssertEqual(OpenCodeCLI.parse(output).map(\.id), ["hy4-flash-free"])
    }
}
