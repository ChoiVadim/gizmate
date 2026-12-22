import Foundation

enum BackendKind: Equatable {
    case ollama(requiresAccount: Bool)
    case cloud(CloudProvider)
}

struct LLMModel: Equatable {
    let id: String
    let apiModelID: String
    let shortName: String
    let displayName: String
    let backend: BackendKind
    let supportsImages: Bool

    init(
        id: String,
        apiModelID: String? = nil,
        shortName: String,
        displayName: String,
        backend: BackendKind,
        supportsImages: Bool
    ) {
        self.id = id
        self.apiModelID = apiModelID ?? id
        self.shortName = shortName
        self.displayName = displayName
        self.backend = backend
        self.supportsImages = supportsImages
    }

    var isCloud: Bool {
        if case .ollama(let requiresAccount) = backend { return requiresAccount }
        return false
    }

    var isOllama: Bool {
        if case .ollama = backend { return true }
        return false
    }

    var cloudProvider: CloudProvider? {
        if case .cloud(let provider) = backend { return provider }
        return nil
    }

    // Models are grouped by provider in the picker, so display names omit the
    // provider (it's the section header) and keep only the speed/tier hint.
    static let all: [LLMModel] = [
        // Ollama — curated defaults shown under their real model names, matching
        // whatever `/api/tags` discovers (see makeOllamaModel).
        .init(id: "gpt-oss:120b-cloud", shortName: "gpt-oss:120b", displayName: "gpt-oss:120b", backend: .ollama(requiresAccount: true),  supportsImages: false),
        .init(id: "gpt-oss:20b",        shortName: "gpt-oss:20b",  displayName: "gpt-oss:20b",  backend: .ollama(requiresAccount: false), supportsImages: false),
        // The one curated local vision model, so Ask Gizmate works on a
        // pure-Ollama setup (gpt-oss has no vision). Bare tag on purpose:
        // `ollama pull gemma4` registers as "gemma4:latest", and the two
        // spellings are unified via canonicalOllamaID.
        .init(id: "gemma4",             shortName: "Gemma 4",      displayName: "Gemma 4 (vision)", backend: .ollama(requiresAccount: false), supportsImages: true),
        // Cloud API-key providers (OpenAI, Anthropic, Gemini, OpenRouter) carry
        // NO hardcoded models — their catalogs come entirely from each provider's
        // /models call (see cloudModels(for:) / CloudModelCache). Until a key is
        // added and discovery runs, these picker sections are simply empty.
        // Subscription engines with no /models endpoint keep curated entries:
        // Claude Code below, and ChatGPT via CodexModelCache.fallbackSlugs.
        // Claude Code (Pro/Max) through the person's own `claude` CLI. Its
        // aliases follow each release; the CLI's `initialize` replaces these
        // with the subscription's own list (`ClaudeCLI.models`).
        .init(id: "claude-code/haiku", apiModelID: "haiku", shortName: "Claude Haiku", displayName: "Claude Haiku (fast)", backend: .cloud(.anthropicClaudeCode), supportsImages: true),
        .init(id: "claude-code/sonnet", apiModelID: "sonnet", shortName: "Claude Sonnet", displayName: "Claude Sonnet", backend: .cloud(.anthropicClaudeCode), supportsImages: true),
        .init(id: "claude-code/opus", apiModelID: "opus", shortName: "Claude Opus", displayName: "Claude Opus (top)", backend: .cloud(.anthropicClaudeCode), supportsImages: true),
    ]

    /// Curated Ollama defaults (gpt-oss cloud + local). Always shown, even
    /// before the server reports anything, so users know the baseline.
    static let curatedOllamaModels = all.filter(\.isOllama)
    static let apiKeyModels = all.filter { $0.cloudProvider != nil }

    /// Models for one cloud provider, in `all` order. The picker headers use
    /// `CloudProvider.displayName`, so the section names match Cloud access.
    static func models(for provider: CloudProvider) -> [LLMModel] {
        apiKeyModels.filter { $0.cloudProvider == provider }
    }

    /// Picker list for one cloud provider: once /models discovery has run,
    /// exactly the models it returned (deduped, in response order). Before the
    /// first successful fetch, the curated floor from LLMModel.all.
    static func cloudModels(for provider: CloudProvider) -> [LLMModel] {
        mergedCloudModels(
            provider: provider,
            curated: models(for: provider),
            discovered: CloudModelCache.discovered(for: provider)
        )
    }

    /// Pure resolver (testable without UserDefaults). When discovery has run,
    /// returns ONLY the discovered models — no curated merge — in response
    /// order, deduped by canonical id (a dated + undated alias collapse to
    /// one). Claude Code shares model ids with the .anthropic provider, so its
    /// ids get a `claude-code/` prefix while apiModelID stays the bare id sent
    /// to /v1/messages. Defaults to supportsImages (the backend rejects images
    /// for text-only models; hiding usable models is worse). `discovered == nil`
    /// (never fetched) → curated floor unchanged.
    static func mergedCloudModels(
        provider: CloudProvider,
        curated: [LLMModel],
        discovered: [CloudModelDiscovery.DiscoveredModel]?
    ) -> [LLMModel] {
        guard let discovered, !discovered.isEmpty else { return curated }
        // A cached OpenCode model whose provider now trains on the text is not offered.
        let allowed = discovered.filter { provider != .openCode || OpenCodeCLI.untrained.contains($0.id) }
        var seen = Set<String>()
        var out: [LLMModel] = []
        for model in allowed {
            guard seen.insert(CloudModelDiscovery.canonicalID(model.id)).inserted else { continue }
            let name = model.displayName
                ?? CloudModelDiscovery.prettyName(provider: provider, id: model.id)
            let id = switch provider {
            case .anthropicClaudeCode: "claude-code/\(model.id)"
            case .antigravity: "agy/\(model.id)"
            case .openCode: "opencode/\(model.id)"
            default: model.id
            }
            out.append(LLMModel(
                id: id,
                apiModelID: model.id,
                shortName: name,
                displayName: name,
                backend: .cloud(provider),
                // agy is given text only (`AntigravityClient`).
                supportsImages: provider != .antigravity
            ))
        }
        return out
    }

    /// All Ollama models to offer: the curated Online/Offline defaults, then
    /// whatever the running server reported via `/api/tags` (see
    /// OllamaModelCache). When signed in, the server already lists the cloud
    /// catalog, so there's no hand-maintained cloud list to drift or collide
    /// with the curated entries. Deduped by id, curated entries win.
    static var ollamaModels: [LLMModel] {
        var seen = Set<String>()
        var out: [LLMModel] = []
        func add(_ model: LLMModel) {
            if seen.insert(canonicalOllamaID(model.id)).inserted { out.append(model) }
        }
        curatedOllamaModels.forEach(add)
        OllamaModelCache.discovered.map(makeOllamaModel).forEach(add)
        return out
    }

    static var localOllamaModels: [LLMModel] {
        ollamaModels.filter { !$0.isCloud }
    }

    static var ollamaCloudModels: [LLMModel] {
        ollamaModels.filter(\.isCloud)
    }

    /// Ollama cloud models served on the free tier (with usage limits), keyed by
    /// `shortName` so it matches both the curated entry and a discovered
    /// `-cloud`/`:cloud` tag (the suffix is stripped from shortName). Every other
    /// Ollama cloud model needs a paid Ollama plan.
    /// ponytail: hardcoded allowlist of one; widen if Ollama frees more models.
    static let freeOllamaCloudShortNames: Set<String> = ["gpt-oss:120b"]

    /// True for an Ollama cloud model that needs a *paid* Ollama plan — a free
    /// account isn't enough. Local models and free-tier cloud models are false.
    var requiresPaidOllamaPlan: Bool {
        guard isOllama, isCloud else { return false }
        return !LLMModel.freeOllamaCloudShortNames.contains(shortName)
    }

    /// Ollama treats a bare tag and ":latest" as the same model — "gemma4"
    /// pulls and lists as "gemma4:latest". Compare ids in this canonical form
    /// so curated entries match what `/api/tags` reports.
    static func canonicalOllamaID(_ id: String) -> String {
        id.hasSuffix(":latest") ? String(id.dropLast(":latest".count)) : id
    }

    /// Build an LLMModel for a raw Ollama model name (as it appears in
    /// `ollama list` / `/api/tags`). Cloud models carry either a `-cloud` or a
    /// `:cloud` suffix (e.g. `gpt-oss:120b-cloud`, `glm-5.1:cloud`).
    private static func makeOllamaModel(name: String) -> LLMModel {
        let isCloud = name.hasSuffix("-cloud") || name.hasSuffix(":cloud")
        let short = name
            .replacingOccurrences(of: "-cloud", with: "")
            .replacingOccurrences(of: ":cloud", with: "")
            .replacingOccurrences(of: ":latest", with: "")
        return LLMModel(
            id: name,
            apiModelID: name,
            shortName: short,
            // Local vs cloud is conveyed by the picker subsection header, so the
            // row is just the bare model name.
            displayName: short,
            backend: .ollama(requiresAccount: isCloud),
            // Vision support comes from the server's reported capabilities
            // (`/api/show`); only vision models surface in Ask Gizmate.
            supportsImages: OllamaModelCache.visionCapable.contains(name)
        )
    }

    /// Models served by the Codex (ChatGPT subscription) backend. The slugs
    /// come from CodexModelCache (live discovery → UserDefaults → fallback),
    /// so this list reflects whatever the user's account currently sees.
    static var codexModels: [LLMModel] {
        CodexModelCache.slugs.map { makeCodexModel(slug: $0) }
    }

    private static func makeCodexModel(slug: String) -> LLMModel {
        let pretty = slug
            .replacingOccurrences(of: "gpt-", with: "GPT-")
            .replacingOccurrences(of: "-mini", with: " mini")
            .replacingOccurrences(of: "-codex", with: " codex")
            .replacingOccurrences(of: "-spark", with: " spark")
            .replacingOccurrences(of: "-max", with: " max")
        return LLMModel(
            id: "codex/\(slug)",
            apiModelID: slug,
            shortName: pretty,
            // Grouped under the "ChatGPT" header, so no provider suffix here.
            displayName: pretty,
            backend: .cloud(.openAICodex),
            // Vision support varies by model — backend rejects images for
            // text-only slugs. Optimistic default avoids hiding usable models.
            supportsImages: true
        )
    }

    static let defaultModel = all[0]

    static func option(id: String) -> LLMModel {
        known(id: id) ?? defaultModel
    }

    /// The model this id names, or nil when no provider offers it any more.
    static func known(id: String) -> LLMModel? {
        if id.hasPrefix("codex/") {
            let slug = String(id.dropFirst("codex/".count))
            return codexModels.first { $0.id == id } ?? makeCodexModel(slug: slug)
        }
        if let curated = all.first(where: { $0.id == id }) { return curated }
        // Discovered cloud models live outside `all`; resolve them so backend
        // dispatch and the menu label can find them (mirrors Ollama below).
        for provider in [CloudProvider.openAI, .anthropic, .gemini, .openRouter, .anthropicClaudeCode, .antigravity, .openCode] {
            if let cloud = cloudModels(for: provider).first(where: { $0.id == id }) {
                return cloud
            }
        }
        // A CLI model before (or without) discovery: the CLI takes the name as is.
        // OpenCode's only while its provider does not train on the text (`OpenCodeCLI.untrained`).
        for (prefix, provider) in [("claude-code/", CloudProvider.anthropicClaudeCode), ("agy/", .antigravity), ("opencode/", .openCode)] where id.hasPrefix(prefix) {
            let name = String(id.dropFirst(prefix.count))
            if provider == .openCode, !OpenCodeCLI.untrained.contains(name) { return nil }
            return LLMModel(id: id, apiModelID: name, shortName: name, displayName: name,
                            backend: .cloud(provider), supportsImages: provider != .antigravity)
        }
        if let ollama = ollamaModels.first(where: { $0.id == id }) { return ollama }
        // A stored ":latest" id must keep resolving after dedup collapses it
        // into the bare-tag curated entry (and vice versa).
        let canonical = canonicalOllamaID(id)
        return ollamaModels.first { canonicalOllamaID($0.id) == canonical }
    }
}

/// Which model does a job, chosen by how heavy the job is. Two, because
/// Gizmate has two kinds of work: `fast` runs on every selection and wants to be
/// cheap ("Quick answers"), `standard` is Ask, Live and screen questions
/// ("Bigger questions"). A gizmo's `model: 'deep'` is `standard` thinking hard.
/// Each job has an order of models to try (`ModelPlan`), not one model.
enum ModelUseScope: String, CaseIterable {
    // Raw values keep their pre-rename spelling for the same reason the
    // defaults keys below do, one system over: `scope.rawValue` is reported to
    // analytics as `model_scope`, and renaming it would break the series rather
    // than rename it.
    case fast = "textActions"
    case standard = "askGizmate"

    /// Persisted UserDefaults keys keep their pre-rename spelling: renaming them
    /// would silently reset every existing user's model choice.
    var defaultsKey: String {
        switch self {
        case .fast: "textModelID"
        case .standard: "askGizmateModelID"
        }
    }

    /// The job's name on Settings › Models and what it covers.
    var title: String {
        switch self {
        case .fast: "Quick answers"
        case .standard: "Bigger questions"
        }
    }

    var subtitle: String {
        switch self {
        case .fast: "Explain, Reply, Rewrite and the other quick tools."
        case .standard: "Ask, Live and tools that read your screen."
        }
    }
}

typealias OllamaModelOption = LLMModel

enum ThinkingLevel: String, CaseIterable {
    case low
    case medium
    case high

    var menuTitle: String {
        switch self {
        case .low: return "Low"
        case .medium: return "Medium"
        case .high: return "High"
        }
    }
}

extension ModelUseScope {
    var thinkingDefaultsKey: String {
        switch self {
        case .fast:
            return "textThinkingLevel"
        case .standard:
            // Pre-rename spelling on purpose — see `defaultsKey`.
            return "askGizmateThinkingLevel"
        }
    }

    func defaultThinkingLevel(legacyThinkingRawValue: String?) -> ThinkingLevel {
        switch self {
        case .fast:
            return legacyThinkingRawValue
                .flatMap(ThinkingLevel.init(rawValue:))
                ?? .low
        case .standard:
            return .high
        }
    }
}

/// Every model on offer, grouped by where it comes from.
enum ModelGrouping {
    struct Group: Equatable { let title: String; let models: [LLMModel] }

    /// Every source a model can come from, in the order the pickers list
    /// them: the curated + discovered Ollama sets, each API-key provider's
    /// /models result, then the two subscription engines. Both Settings ›
    /// Models and the chat's model popover read this one list, so a model
    /// cannot be visible on one screen and missing from the other — which is
    /// exactly what happened while the popover drew from the curated
    /// `LLMModel.all` floor and never saw a discovered model.
    static var catalog: [Group] {
        [
            Group(title: "Ollama (local)", models: LLMModel.localOllamaModels),
            Group(title: "Ollama (cloud)", models: LLMModel.ollamaCloudModels),
            Group(title: CloudProvider.openAI.displayName, models: LLMModel.cloudModels(for: .openAI)),
            Group(title: CloudProvider.anthropic.displayName, models: LLMModel.cloudModels(for: .anthropic)),
            Group(title: CloudProvider.gemini.displayName, models: LLMModel.cloudModels(for: .gemini)),
            Group(title: CloudProvider.openRouter.displayName, models: LLMModel.cloudModels(for: .openRouter)),
            Group(title: CloudProvider.anthropicClaudeCode.displayName, models: LLMModel.cloudModels(for: .anthropicClaudeCode)),
            Group(title: CloudProvider.antigravity.displayName, models: LLMModel.cloudModels(for: .antigravity)),
            Group(title: CloudProvider.openCode.displayName, models: LLMModel.cloudModels(for: .openCode)),
            Group(title: CloudProvider.openAICodex.displayName, models: LLMModel.codexModels)
        ]
    }

    /// The catalog with providers that have nothing dropped: the shape a flat
    /// popover wants (Settings keeps the empties so its left column can say
    /// "0 models"). Both jobs offer every model: a picture is a request's
    /// need, and a call with one passes over a model that cannot see it.
    static var offered: [Group] {
        catalog.filter { !$0.models.isEmpty }
    }
}
