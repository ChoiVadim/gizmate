import Foundation

// MARK: - Where a backup model comes from

/// A provider a job can fall back to, in the order the person sets on
/// Settings › Models. OpenRouter and Antigravity are picked by hand only: one
/// has hundreds of models and no "small" or "large" to choose by, the other
/// takes about a minute an answer.
enum ModelSource: String, CaseIterable {
    case codex, claudeCode, ollama, openCode, ollamaCloud, openAI, anthropic, gemini

    init?(_ model: LLMModel) {
        switch model.backend {
        case .ollama(let account): self = account ? .ollamaCloud : .ollama
        case .cloud(let provider):
            switch provider {
            case .openAICodex: self = .codex
            case .anthropicClaudeCode: self = .claudeCode
            case .openCode: self = .openCode
            case .openAI: self = .openAI
            case .anthropic: self = .anthropic
            case .gemini: self = .gemini
            case .openRouter, .antigravity: return nil
            }
        }
    }

    var title: String {
        switch self {
        case .codex: "Codex"
        case .claudeCode: "Claude Code"
        case .ollama: "Ollama on this Mac"
        case .openCode: "OpenCode free models"
        case .ollamaCloud: "Ollama Cloud"
        case .openAI: "OpenAI key"
        case .anthropic: "Anthropic key"
        case .gemini: "Google key"
        }
    }

    /// What using it costs, or where the text goes.
    var note: String {
        switch self {
        case .codex, .claudeCode: "Your subscription"
        case .ollama: "Stays on this Mac"
        case .openCode: "Free. The text goes to OpenCode's servers"
        case .ollamaCloud: "Your Ollama account"
        case .openAI, .anthropic, .gemini: "Paid per use"
        }
    }

    /// The person's accounts (subscriptions, Ollama's) and this Mac back each
    /// other up from the start; Ollama Cloud also stands in for 0.4.1's default
    /// model. What bills per use, or sends the text to a free host, waits for the person.
    var onByDefault: Bool { [.codex, .claudeCode, .ollama, .ollamaCloud].contains(self) }

    var provider: CloudProvider? {
        switch self {
        case .codex: .openAICodex
        case .claudeCode: .anthropicClaudeCode
        case .openCode: .openCode
        case .openAI: .openAI
        case .anthropic: .anthropic
        case .gemini: .gemini
        case .ollama, .ollamaCloud: nil
        }
    }

    var models: [LLMModel] {
        switch self {
        case .codex: LLMModel.codexModels
        case .claudeCode: LLMModel.cloudModels(for: .anthropicClaudeCode)
        case .ollama: LLMModel.localOllamaModels
        case .openCode: LLMModel.cloudModels(for: .openCode)
        // A free Ollama account runs only the free-tier models; a paid one is picked by hand.
        case .ollamaCloud: LLMModel.ollamaCloudModels.filter { !$0.requiresPaidOllamaPlan }
        case .openAI: LLMModel.cloudModels(for: .openAI)
        case .anthropic: LLMModel.cloudModels(for: .anthropic)
        case .gemini: LLMModel.cloudModels(for: .gemini)
        }
    }
}

/// The backup order and its switches, in UserDefaults (one string, so a page
/// can watch it with @AppStorage) and in settings.json.
enum ModelBackups {
    static let orderKey = "modelBackups"
    static let enabledKey = "modelBackupsEnabled"

    typealias Entry = (source: ModelSource, on: Bool)

    static var list: [Entry] {
        get { decode(UserDefaults.standard.string(forKey: orderKey) ?? "") }
        set { UserDefaults.standard.set(encode(newValue), forKey: orderKey) }
    }

    /// "Use a backup when a model can't answer". On unless the person turned it off.
    static var enabled: Bool {
        get { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    /// A provider the person connected here (a key, a sign-in, an install) is
    /// one they mean to use, so it becomes a backup. One already on this Mac
    /// before is not, since nobody chose it for Gizmate.
    static func turnOn(_ provider: CloudProvider) {
        list = list.map { $0.source.provider == provider ? ($0.source, true) : $0 }
    }

    /// "codex,ollama,!openAI": names in order, "!" for off, the first of a
    /// repeated name kept. A source the list has never seen goes last, as it ships.
    static func decode(_ saved: String) -> [Entry] {
        var entries: [Entry] = []
        for name in saved.split(separator: ",") {
            let off = name.hasPrefix("!")
            guard let source = ModelSource(rawValue: String(off ? name.dropFirst() : name)),
                  !entries.contains(where: { $0.source == source }) else { continue }
            entries.append((source, !off))
        }
        for source in ModelSource.allCases where !entries.contains(where: { $0.source == source }) {
            entries.append((source, source.onByDefault))
        }
        return entries
    }

    static func encode(_ entries: [Entry]) -> String {
        entries.map { $0.on ? $0.source.rawValue : "!\($0.source.rawValue)" }.joined(separator: ",")
    }
}

// MARK: - A model of the right size

/// Picks one model from a provider for a job: the
/// newest model whose name carries the job's size, then the newest whose name
/// gives no size (gpt-5.5), then the other size.
enum ModelLadder {
    static let small = ["luna", "haiku", "flash", "mini", "nano"]
    static let large = ["terra", "sonnet", "pro", "sol", "opus"]
    /// Words in names that are not a general model to talk to.
    static let skipped: Set<String> = ["healthcare", "reserve", "realtime", "audio", "tts", "transcribe", "image", "embedding", "search", "codex"]

    static func pick(_ models: [LLMModel], for scope: ModelUseScope) -> LLMModel? {
        let usable = models.filter { !words($0).contains(where: skipped.contains) }
        let (want, other) = scope == .fast ? (small, large) : (large, small)
        let groups = want.map { size in usable.filter { words($0).contains(size) } }
            + [usable.filter { !words($0).contains(where: (small + large).contains) }]
            + other.map { size in usable.filter { words($0).contains(size) } }
        return groups.lazy.compactMap { $0.max { version($0).lexicographicallyPrecedes(version($1)) } }.first
    }

    static func words(_ model: LLMModel) -> [String] {
        model.apiModelID.lowercased().split(whereSeparator: { "-/_.: ".contains($0) }).map(String.init)
    }

    /// The numbers in a name, a release date left out: gpt-6-luna is newer than gpt-5.6-luna.
    static func version(_ model: LLMModel) -> [Int] {
        model.apiModelID
            .replacingOccurrences(of: #"-?\d{4}-?\d{2}-?\d{2}$"#, with: "", options: .regularExpression)
            .split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
    }
}

// MARK: - What a failure says

enum ModelFailure {
    enum Reason: String { case signIn, limit, down, gone }
    enum Verdict: Equatable {
        /// The person stopped it: the call ends.
        case stop
        /// Ask the next model, and rest this provider or model for the reason, if one is known.
        case next(Reason?)
    }

    static func verdict(_ error: Error) -> Verdict {
        if error is CancellationError { return .stop }
        if let error = error as? URLError { return error.code == .cancelled ? .stop : .next(.down) }
        if let error = error as? TranslationError {
            switch error {
            case .invalidAPIKey, .signInRequired: return .next(.signIn)
            case .rateLimited, .outOfCredits: return .next(.limit)
            case .serverUnavailable: return .next(.down)
            // A local model still downloading, or not pulled yet: no rest, the next call checks again.
            case .modelMissing, .modelDownloading: return .next(nil)
            case .emptyResponse: return .next(nil)
            case .ollama(let text), .cloudError(_, let text): return .next(reason(text))
            }
        }
        return .next(reason(error.localizedDescription))
    }

    /// The CLIs say what went wrong only in words.
    static func reason(_ message: String) -> Reason? {
        let text = message.lowercased()
        func says(_ pattern: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }
        if says(#"not logged in|not signed in|failed to authenticate|unauthorized|rejected the api key|invalid[_ -](api[_ -])?(key|token)|(token|session|login).{0,40}(expired|time limit)|(sign|log) in again|signed out"#) { return .signIn }
        if says(#"usage limit|rate.?limit|quota|out of (usage|credits)|insufficient (credits|balance)|too many requests|\b429\b|limit (is |was )?reached|(hit|reached) your .{0,30}limit"#) { return .limit }
        if says(#"model.{0,80}(not available|isn't available|unavailable|not found|does not exist|not supported)|(unknown|unsupported|invalid) model"#) { return .gone }
        if says(#"at capacity|overloaded|\b5\d\d\b|server had a problem|timed out|did not answer|stopped \(exit|isn't running|network connection was lost|offline|not connected to the internet|could not connect|connection refused|no internet|was dropped"#) { return .down }
        return nil
    }

    /// How long a failure keeps its provider or model aside. A login rests ten
    /// minutes although a new login lifts it at once, for one fixed in Terminal.
    static func rest(_ reason: Reason, message: String) -> TimeInterval {
        switch reason {
        case .signIn: 600
        case .limit: retryAfter(message) ?? 600
        case .down: 60
        case .gone: 3600
        }
    }

    /// "try again in 20 minutes", "retry in 30s", "resets in 2 hours", at most a day.
    static func retryAfter(_ message: String) -> TimeInterval? {
        let text = message.lowercased()
        guard let match = try? NSRegularExpression(pattern: #"\bin (\d+) ?(hours?|hrs?|h|minutes?|mins?|m|seconds?|secs?|s)\b"#)
                .firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let count = Range(match.range(at: 1), in: text).flatMap({ Double(text[$0]) }),
              let unit = Range(match.range(at: 2), in: text).map({ text[$0] })
        else { return nil }
        return min(count * (unit.hasPrefix("h") ? 3600 : unit.hasPrefix("m") ? 60 : 1), 86_400)
    }

    /// Whether a failure closes one model rather than its whole provider. OpenRouter's `:free`
    /// models have a daily limit of their own, and the paid ones still answer.
    static func isTheModelsOwn(_ reason: Reason, message: String, modelID: String) -> Bool {
        reason == .gone || (reason == .limit && (namesAModel(message) || modelID.hasSuffix(":free")))
    }

    /// "You've reached your weekly Opus limit" is one model's limit, not the plan's.
    static func namesAModel(_ message: String) -> Bool {
        message.lowercased().range(of: #"\b(fable|opus|sonnet|haiku)\b"#, options: .regularExpression) != nil
    }
}

/// What failed calls taught, kept while the app runs: a provider or a model to
/// leave alone for a while. A call that works lifts it.
@MainActor
final class ModelHealth: ObservableObject {
    static let shared = ModelHealth()

    struct Mark: Equatable {
        let reason: ModelFailure.Reason
        let until: Date

        var label: String {
            switch reason {
            case .signIn: "Signed out"
            case .limit: "Limit reached, back at \(until.formatted(date: .omitted, time: .shortened))"
            case .down: "Not answering"
            case .gone: "No longer offered"
            }
        }
    }

    @Published private(set) var marks: [String: Mark] = [:]
    private var told: Set<String> = []
    /// Counts each provider's sign-ins and key changes, so an answer to the old key can be told from one to the new.
    private(set) var logins: [CloudProvider: Int] = [:]

    /// A login, a limit and an outage belong to the provider; a missing model to the model.
    static func provider(_ model: LLMModel) -> String {
        switch model.backend {
        case .cloud(let provider): provider.rawValue
        case .ollama(let account): account ? "ollamaCloud" : "ollama"
        }
    }

    func mark(for model: LLMModel, now: Date = Date()) -> Mark? {
        [model.id, Self.provider(model)].lazy.compactMap { self.marks[$0] }.first { $0.until > now }
    }

    func failed(_ model: LLMModel, _ reason: ModelFailure.Reason, message: String, now: Date = Date()) {
        let own = ModelFailure.isTheModelsOwn(reason, message: message, modelID: model.id)
        let rest = ModelFailure.rest(reason, message: message)
        marks[own ? model.id : Self.provider(model)] = Mark(reason: reason, until: now + rest)
        changed()
        // The page and settings.json say "back at 18:40" until then, and "ready" after.
        DispatchQueue.main.asyncAfter(deadline: .now() + rest + 1) { [weak self] in self?.changed() }
    }

    func worked(_ model: LLMModel) {
        told = told.filter { !$0.hasPrefix(model.id + "|") }
        let keys = [model.id, Self.provider(model)].filter { marks[$0] != nil }
        guard !keys.isEmpty else { return }
        keys.forEach { marks[$0] = nil }
        changed()
    }

    /// The person signed in or saved a key here: that provider is tried again at once.
    func loginChanged(_ provider: CloudProvider) {
        logins[provider, default: 0] += 1
        guard marks.removeValue(forKey: provider.rawValue) != nil else { return }
        changed()
    }

    private func changed() {
        objectWillChange.send()
        SettingsFile.shared.scheduleWrite()
    }

    /// True the first time a fallback is told for this reason, so the toast is no nag.
    func tell(_ key: String) -> Bool { told.insert(key).inserted }
}

// MARK: - The order a job tries

struct ModelStep: Identifiable, Equatable {
    let model: LLMModel
    /// The person chose this one; the rest are backups.
    let picked: Bool
    /// Why a call would skip it now ("Signed out", "Limit reached, back at 18:40"); nil when it is ready.
    let blocker: String?
    /// Where it comes from, as its row says it.
    let from: String

    var id: String { model.id }
    var ready: Bool { blocker == nil }
}

/// Nothing on this Mac can answer yet: no plan, no key, no local model.
struct NoModelError: LocalizedError {
    var errorDescription: String? { "Connect an AI model first, in Settings › Providers." }
}

/// A call none of the job's models answered; it reads as the first failure, and
/// carries the whole trace for Settings' Try and the gizmo's log.
struct ModelChainError: LocalizedError {
    let attempts: [ModelAttempt]
    let first: Error
    var errorDescription: String? { first.localizedDescription }
}

struct ModelAttempt: Equatable {
    let model: LLMModel
    /// "Answered in 1.4 s", "Signed out", the error.
    let outcome: String
    /// Asked and answered, asked and failed, or passed over for its blocker.
    enum Kind { case answered, failed, skipped }
    let kind: Kind
}

enum ModelPlan {
    static let automatic = "auto"
    /// A saved pick no provider offers any more.
    static let gone = "No longer offered"

    /// A job's models in order: the person's pick, then one model from each
    /// backup they turned on. The page, settings.json and the call all read this.
    static func steps(pick: String, scope: ModelUseScope, images: Bool, backups: [ModelBackups.Entry],
                      models: (ModelSource) -> [LLMModel], blocker: (LLMModel) -> String?) -> [ModelStep] {
        var steps: [ModelStep] = []
        func add(_ model: LLMModel, picked: Bool) {
            guard !steps.contains(where: { $0.id == model.id }) else { return }
            steps.append(ModelStep(model: model, picked: picked, blocker: blocker(model),
                                   from: ModelSource(model)?.title ?? model.cloudProvider?.displayName ?? "Ollama"))
        }
        func candidate(_ source: ModelSource) -> LLMModel? {
            let fits = models(source).filter { !images || $0.supportsImages }
            let ready = fits.filter { blocker($0) == nil }
            return ModelLadder.pick(ready.isEmpty ? fits : ready, for: scope)
        }
        // A model on this Mac was chosen to keep the text here, so its backups
        // stay here too; so do a gone pick's, since where it ran is unknown.
        var local = false
        if pick != automatic {
            if let model = LLMModel.known(id: pick) {
                add(model, picked: true)
                local = model.isOllama && !model.isCloud
            } else {
                let gone = LLMModel(id: pick, shortName: pick, displayName: pick, backend: .ollama(requiresAccount: true), supportsImages: false)
                steps.append(ModelStep(model: gone, picked: true, blocker: Self.gone, from: "Gone from its provider"))
                local = true
            }
        }
        // Only sources the person turned on: nothing goes to a switched-off one, however stuck the rest are.
        for (source, on) in backups where on && (!local || source == .ollama) {
            if let model = candidate(source) { add(model, picked: false) }
        }
        return steps
    }
}

// MARK: - Calling it

extension GizmateApp {
    /// With Backups off, a job is its pick alone, or Automatic's first ready model.
    @MainActor
    func modelSteps(for scope: ModelUseScope, images: Bool = false) -> [ModelStep] {
        let steps = ModelPlan.steps(pick: modelID(for: scope), scope: scope, images: images, backups: ModelBackups.list,
                                    models: \.models, blocker: { self.modelBlocker($0, images: images) })
        guard !ModelBackups.enabled, let only = steps.first(where: \.picked) ?? steps.first(where: \.ready) ?? steps.first
        else { return steps }
        return [only]
    }

    /// Why a model cannot answer right now, in the words its row shows, or nil.
    @MainActor
    func modelBlocker(_ model: LLMModel, images: Bool) -> String? {
        if let reason = modelUnavailable(model, images: images) { return reason }
        guard let mark = ModelHealth.shared.mark(for: model) else { return nil }
        return mark.reason == .signIn && model.cloudProvider?.usesOAuth == false ? "Key rejected" : mark.label
    }

    /// What keeps a model from answering apart from a recent failure. Only a
    /// real "no" counts: a CLI or an Ollama check still running is not one.
    @MainActor
    func modelUnavailable(_ model: LLMModel, images: Bool) -> String? {
        if images, !model.supportsImages { return "Can't see pictures" }
        if let provider = model.cloudProvider { return providerUnavailable(provider) }
        let state = bootstrap.state
        if state.ollamaInstalled.saysNo { return "Ollama not installed" }
        if state.serverRunning.saysNo { return "Ollama not running" }
        if model.isCloud, state.ollamaSignedIn.saysNo { return "Ollama not signed in" }
        let status = lastObservedModelReadyState[model.id] ?? state.modelReady(for: model.id)
        let canonical = LLMModel.canonicalOllamaID(model.id)
        // A model pulled after launch is in /api/tags before the bootstrap ever checks it.
        let pulled = status.isTerminalOK || OllamaModelCache.discovered.contains { LLMModel.canonicalOllamaID($0) == canonical }
        return pulled ? nil : "Not downloaded"
    }

    @MainActor
    func providerUnavailable(_ provider: CloudProvider) -> String? {
        guard !provider.hasCredentials else { return nil }
        if provider == .openAICodex, CodexCLI.isChecking { return nil }
        guard provider.runsThroughCLI else { return provider.usesOAuth ? "Signed out" : "No key" }
        switch CLIStatus.shared.state(provider) {
        case .notInstalled: return "Not installed"
        case .signedOut: return "Signed out"
        case .unknown, .signedIn: return nil
        }
    }

    /// One model call for a job: its models in order until one answers, at most
    /// three asked. The model changes only before the first words reach the
    /// page, since a second answer after them would be pasted or spoken twice.
    /// `pretendFirstFails` is Settings' "Try a backup".
    @MainActor
    func completeWithBackups(_ scope: ModelUseScope, system: String, prompt: String, images: [ImageInput] = [],
                             thinking: ThinkingLevel? = nil, picturesOptional: Bool = false, pretendFirstFails: Bool = false,
                             onPartial: @escaping (String) -> Void = { _ in }) async throws -> (text: String, attempts: [ModelAttempt]) {
        let pictures = !images.isEmpty
        let steps = modelSteps(for: scope, images: pictures)
        // Ask sends the screen with every question, "hi" too: a model that only reads text answers without it, and says so.
        if pictures, picturesOptional, !steps.contains(where: \.ready), let blind = modelSteps(for: scope).first(where: \.ready)?.model {
            if ModelHealth.shared.tell("\(blind.id)|no pictures") { ToastHUD.shared.show(text: "\(blind.shortName) can't see pictures. It answered without your screen.") }
            return try await completeWithBackups(scope, system: system + "\n\nNo screenshot reached you: you cannot see pictures. If the question is about the screen, say that in one sentence and that Settings › Models has models that can.",
                                                 prompt: prompt, thinking: thinking, onPartial: onPartial)
        }
        // Nothing ready: a model held back only by a recent failure is asked anyway,
        // since its rest can outlast a login fixed in Terminal.
        let forced = steps.contains(where: \.ready) ? nil
            : steps.first { modelUnavailable($0.model, images: pictures) == nil }?.id
        var attempts: [ModelAttempt] = []
        var firstError: Error?
        for step in steps {
            // Stopped (Ask's Stop): no next model either.
            try Task.checkCancellation()
            // A gone pick keeps its own word: it is a stand-in, and the checks below would describe Ollama.
            if step.blocker == ModelPlan.gone {
                attempts.append(ModelAttempt(model: step.model, outcome: ModelPlan.gone, kind: .skipped))
                continue
            }
            // Backups turned off since the call began: no model after the first one asked.
            if !ModelBackups.enabled, attempts.contains(where: { $0.kind == .failed }) { break }
            // Asked again now, not when the order was made: a failure on the way can
            // have closed this one too, or the person switched its source off meanwhile.
            if step.id != forced, let blocker = modelBlocker(step.model, images: pictures) ?? switchedOff(step) {
                attempts.append(ModelAttempt(model: step.model, outcome: blocker, kind: .skipped))
                continue
            }
            guard attempts.filter({ $0.kind != .skipped }).count < 3 else { break }
            if pretendFirstFails, !attempts.contains(where: { $0.kind != .skipped }) {
                attempts.append(ModelAttempt(model: step.model, outcome: "Failed on purpose", kind: .failed))
                continue
            }
            let started = Locked(false)
            let clock = Date()
            do {
                let text = try await LLMBackendFactory.backend(for: step.model).complete(
                    systemPrompt: system, userPrompt: prompt, images: images,
                    thinkingLevel: thinking ?? thinkingLevel(for: scope),
                    onPartial: { text in
                        if !text.isEmpty { started.mutate { $0 = true } }
                        onPartial(text)
                    })
                guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw TranslationError.emptyResponse }
                ModelHealth.shared.worked(step.model)
                attempts.append(ModelAttempt(model: step.model, outcome: String(format: "Answered in %.1f s", Date().timeIntervalSince(clock)), kind: .answered))
                if !pretendFirstFails { tellBackup(attempts, pickSkipped: steps.first.map { $0.picked && attempts.first?.kind == .skipped } ?? false) }
                return (text, attempts)
            } catch {
                // A stopped call can surface as the CLI's own exit, which would read as an outage.
                if Task.isCancelled { throw CancellationError() }
                let verdict = ModelFailure.verdict(error)
                var outcome = error.localizedDescription
                if case .next(let reason?) = verdict {
                    ModelHealth.shared.failed(step.model, reason, message: outcome)
                    outcome = modelBlocker(step.model, images: pictures) ?? outcome
                }
                attempts.append(ModelAttempt(model: step.model, outcome: outcome, kind: .failed))
                firstError = firstError ?? error
                if verdict == .stop { throw error }
                if started.value { throw ModelChainError(attempts: attempts, first: error) }
            }
        }
        // Nothing set up at all (a new install): say that, not which of the default models is signed out.
        // A login past its time limit is the same: `claude auth status` still says signed in, and only the call finds out.
        if steps.first?.picked != true, steps.allSatisfy({
            modelUnavailable($0.model, images: false) != nil || ModelHealth.shared.mark(for: $0.model)?.reason == .signIn
        }) {
            throw ModelChainError(attempts: attempts, first: NoModelError())
        }
        let none = steps.first?.blocker.map { "\(steps[0].model.shortName): \($0)." } ?? "No model is ready."
        let blind = pictures && steps.first?.model.supportsImages == false && steps.first.map { modelUnavailable($0.model, images: false) == nil } == true
        throw ModelChainError(attempts: attempts, first: firstError ?? CLIError(blind
            ? "\(steps[0].model.shortName) can't see pictures. Choose one that can in Settings › Models, or connect one in Settings › Providers."
            : "\(none) Connect one on Settings › Providers."))
    }

    /// A backup whose source the person turned off since the call began.
    @MainActor
    private func switchedOff(_ step: ModelStep) -> String? {
        guard !step.picked else { return nil }
        let on = ModelBackups.list.contains { $0.on && $0.source == ModelSource(step.model) }
        return on ? nil : "Switched off"
    }

    @MainActor
    func tryModels(_ scope: ModelUseScope, pretendFirstFails: Bool) async -> (attempts: [ModelAttempt], error: String?) {
        do {
            let result = try await completeWithBackups(scope, system: "Reply with the single word OK.", prompt: "Say OK.",
                                                      thinking: .low, pretendFirstFails: pretendFirstFails)
            return (result.attempts, nil)
        } catch let error as ModelChainError {
            return (error.attempts, error.localizedDescription)
        } catch {
            return ([], error.localizedDescription)
        }
    }

    /// Says once why another model answered: one failed on the way, or the
    /// person's own pick was passed over.
    @MainActor
    private func tellBackup(_ attempts: [ModelAttempt], pickSkipped: Bool) {
        guard let answered = attempts.last,
              let why = attempts.first(where: { $0.kind == .failed }) ?? (pickSkipped ? attempts.first : nil),
              ModelHealth.shared.tell("\(why.model.id)|\(why.outcome.prefix { $0 != "," })")
        else { return }
        let outcome = why.outcome.prefix(1).lowercased() + why.outcome.dropFirst()
        ToastHUD.shared.show(text: "\(why.model.shortName): \(outcome). \(answered.model.shortName) answered.")
    }
}
