import AppKit
import Foundation

extension GizmateApp {
    @MainActor
    func presentCredentialPrompt(for provider: CloudProvider, onSave: @escaping (Bool) -> Void) {
        let had = provider.hasCredentials
        switch provider {
        case .openAICodex:
            Task { @MainActor in
                // Codex on this Mac is signed in already: that is the login, with nothing to type.
                CodexCLI.declined = false
                if !had, await CodexCLI.borrow() != nil {
                    CLIStatus.shared.set(.openAICodex, .signedIn)
                    self.connected(.openAICodex, first: true)
                    self.bootstrap.refresh()
                    self.mainWindowController?.bridge.refreshFromHost()
                    return onSave(true)
                }
                self.isCloudSignInActive = true
                let outcome = await CodexLoginAlert.present()
                self.isCloudSignInActive = false
                switch outcome {
                case .success:
                    self.bootstrap.refresh()
                    self.connected(.openAICodex, first: !had)
                    onSave(true)
                case .cancelled:
                    onSave(false)
                case .failed(let message):
                    self.presentErrorAlert(message, title: "ChatGPT sign-in failed")
                    onSave(false)
                }
            }
        case .anthropicClaudeCode, .antigravity, .openCode:
            // Kept, so the row's Cancel can stop a sign-in the browser never finished.
            CLIStatus.shared.signIns[provider]?.cancel()
            CLIStatus.shared.signIns[provider] = Task { @MainActor in onSave(await self.connectCLI(provider)) }
        default:
            presentAPIKeySheet(for: provider, first: !had, onSave: onSave)
        }
    }

    /// "Sign out" / "Remove key" on a provider card. Confirms and wipes the
    /// credentials; each job's order then passes over that provider's models.
    @MainActor
    func disconnectCloudProvider(_ provider: CloudProvider) {
        NSApp.activate(ignoringOtherApps: true)
        let isOAuth = provider.usesOAuth
        Task {
            let response = await GizmateAlertController(
                title: isOAuth ? "Sign out of \(provider.displayName)?" : "Remove \(provider.displayName) API key?",
                message: provider.runsThroughCLI
                    ? "This signs out the \(provider.cliName) command on this Mac, in the terminal too. Its models stop working here until you sign in again."
                    : isOAuth
                    ? "Gizmate will forget this account. Models from \(provider.displayName) stop working until you sign in again."
                    : "The key is deleted from this Mac. Models from \(provider.displayName) stop working until you add a key again.",
                primaryButtonTitle: isOAuth ? "Sign out" : "Remove key",
                secondaryButtonTitle: "Cancel"
            ).present()
            guard response == .alertFirstButtonReturn else { return }

            switch provider {
            case .openAICodex:
                KeychainStore.setCodexCredentials(nil)
                CodexCLI.declined = true
            case .anthropicClaudeCode: await ClaudeCLI.signOut()
            case .antigravity: await AntigravityCLI.signOut()
            default: KeychainStore.setAPIKey(nil, for: provider)
            }
            if provider.runsThroughCLI { CLIStatus.shared.set(provider, .signedOut) }
            // What a call found wrong with the old login or key goes with it.
            ModelHealth.shared.loginChanged(provider)
            bootstrap.refresh()
            mainWindowController?.bridge.refreshFromHost()
        }
    }

    /// Providers' Test: a one-word call to one of the provider's models, said in
    /// Models' own words ("Key rejected", "Limit reached") and remembered the same
    /// way, so both pages agree on what is wrong.
    @MainActor
    func runCloudTest(for provider: CloudProvider) async -> CloudTestResult {
        let models = provider == .openAICodex ? LLMModel.codexModels : LLMModel.cloudModels(for: provider)
        // OpenRouter: a `:free` model, so a key on an account with no credit still reads as working.
        let chosen = provider == .openRouter
            ? (models.first { $0.id.hasSuffix(":free") } ?? models.first)
            : ModelLadder.pick(models, for: .fast) ?? models.first
        guard let model = chosen else { return .failure("No models yet") }
        if let reason = providerUnavailable(provider) { return .failure(reason) }
        let clock = Date()
        // The key can change while the test waits; an answer to the old one says nothing of the new.
        let login = ModelHealth.shared.logins[provider]
        var isStale: Bool { ModelHealth.shared.logins[provider] != login }
        let stale = CloudTestResult.info("Changed during the test · Test again")
        do {
            let answer = try await LLMBackendFactory.backend(for: model).complete(
                systemPrompt: "Reply with the single word OK.", userPrompt: "Say OK.", images: [],
                thinkingLevel: .low, onPartial: { _ in })
            guard !isStale else { return stale }
            guard !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw TranslationError.emptyResponse }
            ModelHealth.shared.worked(model)
            return .answered(model: model.shortName, seconds: Date().timeIntervalSince(clock))
        } catch _ where isStale {
            return stale
        } catch let error as TranslationError where error.provesCredentialsValid {
            // 402 / 429: recorded as a call records it, so Models agrees. A key that
            // authenticated is still a working key; a subscription has no key to vouch for.
            ModelHealth.shared.failed(model, .limit, message: error.localizedDescription)
            guard !provider.usesOAuth else { return .failure("Limit reached") }
            if case .outOfCredits = error { return .info("Key works · Out of credits") }
            return .info("Key works · Rate limited right now")
        } catch {
            guard case .next(let reason?) = ModelFailure.verdict(error) else {
                // The first sentence, so "gpt-5.5" and a host name survive.
                let first = error.localizedDescription.components(separatedBy: ". ").first ?? ""
                return .failure(String(first.prefix(90)))
            }
            ModelHealth.shared.failed(model, reason, message: error.localizedDescription)
            switch reason {
            case .signIn: return .failure(provider.usesOAuth ? "Signed out" : "Key rejected")
            case .limit: return .failure("Limit reached")
            case .down: return .failure("Not answering")
            case .gone: return .failure("\(model.shortName) is no longer offered")
            }
        }
    }

    @MainActor
    func applyModelSelection(_ modelID: String, for scope: ModelUseScope) {
        setModelID(modelID, for: scope)
        analyticsClient.track(.modelChanged, properties: [
            "model_id": modelID,
            "model_scope": scope.rawValue,
            "source": "user"
        ])
        onModelSelectionChanged(for: scope)
        mainWindowController?.bridge.refreshFromHost()
    }

    @MainActor
    private func presentAPIKeySheet(for provider: CloudProvider, first: Bool, onSave: @escaping (Bool) -> Void) {
        Task { @MainActor in
            // Suppress the selection auto-readers while the panel is up and the
            // user is on the provider's site copying their key (same beep fix as
            // the sign-in flows).
            self.isCloudSignInActive = true
            let outcome = await CloudAPIKeyAlert.present(provider: provider)
            self.isCloudSignInActive = false
            switch outcome {
            case .saved:
                self.bootstrap.refresh()
                self.connected(provider, first: first)
                onSave(true)
            case .savedUnverified(let detail):
                self.bootstrap.refresh()
                self.connected(provider, first: first)
                self.presentErrorAlert(
                    "Couldn't reach \(provider.displayName) to verify the key (\(detail)). Saved it locally.",
                    title: "Key saved without verification"
                )
                onSave(true)
            case .cancelled:
                onSave(false)
            }
        }
    }

}

extension GizmateApp {
    private static var freeOffer: Task<Bool, Never>?

    /// A tool was pressed and nothing on this Mac can answer it: OpenCode's free models, one button away, and the
    /// tool goes on. Asked and never done unseen: it installs a program, and what the person selects leaves the Mac.
    @MainActor
    func offerFreeModel() async -> Bool {
        if let asked = Self.freeOffer { return await asked.value }
        let offer = Task { @MainActor in
            let installed = OpenCodeCLI.executable != nil
            NSApp.activate(ignoringOtherApps: true)
            let answer = await GizmateAlertController(
                title: "Start with a free model?",
                message: "No AI on this Mac is ready: Codex and Claude Code are not installed, or not signed in. OpenCode's free models need no account."
                    + (installed ? "" : " It is one download.") + " What you select goes to OpenCode's servers.",
                primaryButtonTitle: "Start Free",
                secondaryButtonTitle: "Not Now"
            ).present()
            guard answer == .alertFirstButtonReturn else { return false }
            if !installed { ToastHUD.shared.show(text: "Getting OpenCode ready…") }
            guard await connectCLI(.openCode) else { return false }
            ModelBackups.turnOn(.openCode)
            return modelSteps(for: .fast).contains(where: \.ready)
        }
        Self.freeOffer = offer
        defer { Self.freeOffer = nil }
        return await offer.value
    }
}

extension CloudProvider {
    /// Claude and Antigravity run through the person's own CLI, which holds the login.
    var runsThroughCLI: Bool { [.anthropicClaudeCode, .antigravity, .openCode].contains(self) }
    var cliName: String {
        switch self {
        case .antigravity: "agy"
        case .openCode: "opencode"
        default: "claude"
        }
    }
}

extension GizmateApp {
    /// Install the CLI if it is missing, then sign in through it. The
    /// Providers row shows `CLIStatus.working` meanwhile.
    /// The person connected a provider here (a key, a sign-in, an install): its
    /// models are tried again at once, and the first time it becomes a backup.
    /// A key changed or a login renewed leaves the person's switch as it was.
    @MainActor
    func connected(_ provider: CloudProvider, first: Bool) {
        ModelHealth.shared.loginChanged(provider)
        if first { ModelBackups.turnOn(provider) }
    }

    private static func cliStatus(_ provider: CloudProvider) async -> CLIStatus.State {
        switch provider {
        case .antigravity: await AntigravityCLI.status()
        case .openCode: await OpenCodeCLI.status()
        default: await ClaudeCLI.status()
        }
    }

    @MainActor
    func connectCLI(_ provider: CloudProvider) async -> Bool {
        let status = CLIStatus.shared
        let had = provider.hasCredentials
        // A call this login failed says more than `auth status`, which can still read
        // "logged in" for a login past its time limit: then only a new login helps.
        let failed = ModelHealth.shared.marks[provider.rawValue]?.reason == .signIn
        let run = UUID()
        status.runs[provider] = run
        // Only this run's own status: a cancelled one ending late leaves a newer one's Cancel in place.
        defer { if status.runs[provider] == run { status.working[provider] = nil } }
        do {
            if status.state(provider) == .notInstalled || CLITools.path(provider.cliName) == nil {
                status.working[provider] = "Installing \(provider.displayName)…"
                let command = switch provider {
                case .antigravity: AntigravityCLI.installCommand
                case .openCode: OpenCodeCLI.installCommand
                default: ClaudeCLI.installCommand
                }
                let (code, _) = await CLIProcess.run(URL(fileURLWithPath: "/bin/sh"), ["-c", command], timeout: 600)
                guard code == 0, CLITools.path(provider.cliName) != nil else {
                    throw CLIError("Installing \(provider.displayName) failed. Run this in Terminal: \(command)")
                }
                // Cancelled while it installed: installed, but not connected.
                try Task.checkCancellation()
            }
            // OpenCode's free models need no account: installed is connected.
            let signedIn = await Self.cliStatus(provider) == .signedIn
            if provider != .openCode, failed || !signedIn {
                status.working[provider] = "Finish in your browser…"
                if provider == .antigravity { try await AntigravityCLI.signIn() } else { try await ClaudeCLI.signIn() }
                try Task.checkCancellation()
            }
            status.set(provider, await Self.cliStatus(provider))
            if provider.hasCredentials { connected(provider, first: !had) }
            await CloudModelDiscovery.refreshCLIModels()
            bootstrap.refresh()
            mainWindowController?.bridge.refreshFromHost()
            return provider.hasCredentials
        } catch {
            if !Task.isCancelled { presentErrorAlert(error.localizedDescription, title: "\(provider.displayName) sign-in failed") }
            status.set(provider, await Self.cliStatus(provider))
            return false
        }
    }
}
