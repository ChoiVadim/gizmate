import AppKit
import Foundation

enum CloudTestResult {
    /// It answered: which model, and how fast.
    case answered(model: String, seconds: Double)
    /// An API key authenticated but the request couldn't run (out of credits,
    /// rate limited): a working key, not a broken one.
    case info(String)
    case failure(String)
}

enum BootstrapStepStatus: Equatable {
    case unknown
    case checking
    case ok
    case needsAction(String)
    case failed(String)

    var isTerminalOK: Bool {
        if case .ok = self { return true }
        return false
    }

    /// A real "no": a check still running, or not run yet, is not one.
    var saysNo: Bool {
        switch self {
        case .needsAction, .failed: true
        case .unknown, .checking, .ok: false
        }
    }
}

/// Remembers each model's last real answer across bootstrap polls, through the `.checking` blip.
enum ModelReadyTransition {
    /// Fold `current` into `previous`, ignoring transient `.checking` so a poll
    /// never erases the prior terminal memory of an installed model.
    static func merge(
        into previous: [String: BootstrapStepStatus],
        current: [String: BootstrapStepStatus]
    ) -> [String: BootstrapStepStatus] {
        var out = previous
        for (id, status) in current {
            if case .checking = status { continue }
            out[id] = status
        }
        return out
    }
}

struct BootstrapState: Equatable {
    var ollamaInstalled: BootstrapStepStatus = .unknown
    var serverRunning: BootstrapStepStatus = .unknown
    var ollamaSignedIn: BootstrapStepStatus = .unknown
    var modelReady: [String: BootstrapStepStatus] = [:]

    func modelReady(for modelID: String) -> BootstrapStepStatus {
        modelReady[modelID] ?? .unknown
    }
}

@MainActor
final class OllamaBootstrap {
    let baseURL: URL
    let models: [OllamaModelOption]

    private var hasOllamaCloudModels: Bool {
        models.contains(where: { $0.isCloud })
    }

    private(set) var state = BootstrapState()
    var onChange: ((BootstrapState) -> Void)?

    private let downloadPageURL = URL(string: "https://ollama.com/download/mac")!
    private let knownBundleIDs = [
        "com.electron.ollama",
        "com.ollama.ollama",
        "ai.ollama.app",
        "ai.ollama.Ollama"
    ]

    private var refreshTask: Task<Void, Never>?

    init(baseURL: URL, models: [OllamaModelOption]) {
        self.baseURL = baseURL
        self.models = models
    }

    // MARK: - Public actions

    func refresh() {
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            await self?.runRefresh()
        }
    }

    /// Returns once no refresh is running, however many start meanwhile.
    func settled() async {
        while let task = refreshTask {
            await task.value
            if refreshTask == task { return }
        }
    }

    func openInstallPage() {
        NSWorkspace.shared.open(downloadPageURL)
    }

    func launchOllamaApp() {
        guard let url = ollamaAppURL() else {
            NSWorkspace.shared.open(downloadPageURL)
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        NSWorkspace.shared.openApplication(at: url, configuration: configuration) { [weak self] _, _ in
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                self?.refresh()
            }
        }
    }

    func openOllamaForSignIn() {
        launchOllamaApp()
    }

    // MARK: - Detection

    /// A refresh a newer one cancelled writes nothing after the cancel. Its
    /// requests fail as "cancelled", and it used to record that as every model
    /// failed (or the server down) in the middle of the newer refresh; the
    /// preset then took a working choice's slot as broken the moment another
    /// model reported ready. Opening Settings starts two refreshes back to
    /// back, and an agent's settings_apply of fastModel was reverted within
    /// eight seconds (tester1 round 5 N1). Every await below is followed by
    /// that check.
    private func runRefresh() async {
        // `.checking` only where nothing is known yet: a re-check (every time the
        // window comes forward) keeps the last answer on screen until the new one,
        // so Providers' Ollama rows don't flash "Checking…" and jump.
        for keyPath in [\BootstrapState.ollamaInstalled, \.serverRunning, \.ollamaSignedIn] where state[keyPath: keyPath] == .unknown {
            update(keyPath, .checking)
        }
        for model in models where state.modelReady(for: model.id) == .unknown {
            setModelReady(model.id, .checking)
        }

        let appPresent = ollamaAppURL() != nil
        let serverAlive = await pingServer()
        guard !Task.isCancelled else { return }

        // A live server on localhost:11434 is sufficient evidence that Ollama
        // is installed — covers Homebrew and other non-.app installs.
        if appPresent || serverAlive {
            update(\.ollamaInstalled, .ok)
        } else {
            update(\.ollamaInstalled, .needsAction("Ollama isn't installed yet."))
            update(\.serverRunning, .needsAction("Install Ollama first."))
            update(\.ollamaSignedIn, .needsAction("Install Ollama first."))
            for model in models {
                setModelReady(model.id, .needsAction("Install Ollama first."))
            }
            return
        }

        if serverAlive {
            update(\.serverRunning, .ok)
        } else {
            update(\.serverRunning, .needsAction("Ollama isn't running. Open it to start."))
            update(\.ollamaSignedIn, .needsAction("Start Ollama first."))
            for model in models {
                setModelReady(model.id, .needsAction("Start Ollama first."))
            }
            return
        }

        let presentIDs: Set<String>
        do {
            presentIDs = try await modelsPresent()
        } catch {
            guard !Task.isCancelled else { return }
            for model in models {
                setModelReady(model.id, .failed(error.localizedDescription))
            }
            return
        }
        guard !Task.isCancelled else { return }

        let signIn = await probeSignIn()
        guard !Task.isCancelled else { return }
        switch signIn {
        case .signedIn:
            update(\.ollamaSignedIn, .ok)
        case .signedOut:
            update(\.ollamaSignedIn, hasOllamaCloudModels
                ? .needsAction("Open Ollama and sign in (free).")
                : .ok)
        case .unsupported:
            // Older server without /api/me — fall back to the tags heuristic
            // (a cloud model listed implies the account worked at some point).
            let anyCloudPresent = models.contains { $0.isCloud && presentIDs.contains($0.id) }
            update(\.ollamaSignedIn, anyCloudPresent || !hasOllamaCloudModels
                ? .ok
                : .needsAction("Open Ollama and sign in (free)."))
        }

        for model in models {
            if presentIDs.contains(model.id) {
                setModelReady(model.id, .ok)
            } else {
                setModelReady(model.id, .needsAction(model.isCloud
                    ? "Free and instant. Needs internet to translate."
                    : "Free and private. Several GB download, then works without internet."))
            }
        }
    }

    private enum SignInProbe {
        case signedIn
        case signedOut
        case unsupported
    }

    /// Asks the local server who is signed in. `POST /api/me` returns the
    /// account (200) when signed in and an auth error when not — unlike
    /// `/api/tags`, which keeps listing cloud models even after sign-out.
    private func probeSignIn() async -> SignInProbe {
        let url = baseURL.appending(path: "api/me")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 3
        guard let (_, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse
        else { return .unsupported }
        switch http.statusCode {
        case 200..<300: return .signedIn
        case 401, 403: return .signedOut
        default: return .unsupported  // 404/405: server predates /api/me
        }
    }

    private func pingServer() async -> Bool {
        var request = URLRequest(url: baseURL)
        request.httpMethod = "GET"
        request.timeoutInterval = 2
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse {
                return (200..<500).contains(http.statusCode)
            }
            return true
        } catch {
            return false
        }
    }

    private func modelsPresent() async throws -> Set<String> {
        let url = baseURL.appending(path: "api/tags")
        var request = URLRequest(url: url)
        request.timeoutInterval = 5
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }

        let payload = try JSONDecoder().decode(TagsResponse.self, from: data)
        var found: Set<String> = []
        var allNames: [String] = []
        for entry in payload.models {
            let candidates = [entry.name, entry.model].compactMap { $0 }
            if let name = candidates.first { allNames.append(name) }
            // "gemma4" is listed as "gemma4:latest" — match canonically so
            // bare-tag curated entries register as installed.
            let canonicalCandidates = Set(candidates.map(LLMModel.canonicalOllamaID))
            for model in models where canonicalCandidates.contains(LLMModel.canonicalOllamaID(model.id)) {
                found.insert(model.id)
            }
        }
        // Surface every installed model in the picker, not just the curated
        // set, and record which are vision-capable so Ask Gizmate can offer them.
        let vision = await visionCapableModels(among: allNames)
        // A cancelled probe answered "not vision" for every model it skipped.
        try Task.checkCancellation()
        OllamaModelCache.update(names: allNames, vision: vision)
        return found
    }

    /// Query `/api/show` concurrently for each model and collect the ones whose
    /// capabilities include "vision". Best-effort: a model that errors or times
    /// out is treated as text-only.
    private nonisolated func visionCapableModels(among names: [String]) async -> Set<String> {
        await withTaskGroup(of: (String, Bool).self) { group in
            for name in names {
                group.addTask { (name, await self.modelSupportsVision(name)) }
            }
            var result: Set<String> = []
            for await (name, isVision) in group where isVision { result.insert(name) }
            return result
        }
    }

    private nonisolated func modelSupportsVision(_ name: String) async -> Bool {
        let url = baseURL.appending(path: "api/show")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 5
        request.httpBody = try? JSONEncoder().encode(ShowRequest(model: name))
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let payload = try? JSONDecoder().decode(ShowResponse.self, from: data)
        else { return false }
        return payload.capabilities?.contains("vision") ?? false
    }

    private struct ShowRequest: Encodable { let model: String }
    private struct ShowResponse: Decodable { let capabilities: [String]? }

    private func ollamaAppURL() -> URL? {
        let candidates = [
            "/Applications/Ollama.app",
            (NSHomeDirectory() as NSString).appendingPathComponent("Applications/Ollama.app")
        ]
        for path in candidates {
            if FileManager.default.fileExists(atPath: path) {
                return URL(fileURLWithPath: path)
            }
        }
        for bundleID in knownBundleIDs {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
                return url
            }
        }
        return nil
    }

    // MARK: - State plumbing

    private func update<V>(_ keyPath: WritableKeyPath<BootstrapState, V>, _ value: V) where V: Equatable {
        if state[keyPath: keyPath] == value { return }
        state[keyPath: keyPath] = value
        onChange?(state)
    }

    private func setModelReady(_ modelID: String, _ value: BootstrapStepStatus) {
        if state.modelReady[modelID] == value { return }
        state.modelReady[modelID] = value
        onChange?(state)
    }
}

private struct TagsResponse: Decodable {
    let models: [Entry]

    struct Entry: Decodable {
        let name: String?
        let model: String?
    }
}
