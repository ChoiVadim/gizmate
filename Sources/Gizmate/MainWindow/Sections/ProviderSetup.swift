import SwiftUI

// MARK: - Providers page rows
//
// Every model source, and every Connection, is one row: a glyph, its name, one line of what it is now
// and what it gives ("Signed in · 6 models · Backup"), and a button only when
// something needs doing (Sign in, Install, Add key, Cancel). A connected one
// keeps the rest (Test, Sign Out, Change Key) in its "…" menu. The backup
// switches and their order stay on Models; a row only says which it is.

enum SourceState { case ready, off, busy, problem }

/// Status mark at the start of a row, the same one the Connections card draws.
struct SourceGlyph: View {
    let state: SourceState

    var body: some View {
        Group {
            switch state {
            case .ready:
                Image(systemName: "checkmark.circle.fill").font(.system(size: 15)).foregroundStyle(FlowTheme.accent)
            case .busy:
                ProgressView().controlSize(.small).frame(width: 16, height: 16)
            case .problem:
                Image(systemName: "exclamationmark.circle.fill").font(.system(size: 15)).foregroundStyle(FlowTheme.danger)
            case .off:
                Circle().strokeBorder(FlowTheme.inkTertiary, lineWidth: 1.5).frame(width: 13, height: 13)
            }
        }
        .frame(width: 16)
    }
}

struct SourceRow<Trailing: View, Below: View>: View {
    let state: SourceState
    let title: String
    let status: String
    @ViewBuilder var trailing: () -> Trailing
    @ViewBuilder var below: () -> Below

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                SourceGlyph(state: state)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 14, weight: .medium)).foregroundStyle(FlowTheme.ink)
                    Text(status).font(.system(size: 12))
                        .foregroundStyle(state == .problem ? FlowTheme.danger : FlowTheme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                trailing()
            }
            below()
        }
    }
}

extension SourceRow where Below == EmptyView {
    init(state: SourceState, title: String, status: String, @ViewBuilder trailing: @escaping () -> Trailing) {
        self.init(state: state, title: title, status: status, trailing: trailing, below: { EmptyView() })
    }
}

/// The "…" at the end of a connected row, named for its row so VoiceOver
/// can tell a dozen of them apart.
struct MoreMenu<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        Menu(content: content) {
            Image(systemName: "ellipsis.circle").font(.system(size: 16)).foregroundStyle(FlowTheme.inkSecondary)
                .frame(width: 28, height: 22).contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .cursor(.pointingHand)
        .help("More for \(title)")
        .accessibilityLabel("\(title), more")
    }
}

/// "Backup", "Not a backup" or "Picked by hand", read live so a change on Models shows here at once.
@MainActor
private func backupRole(_ source: ModelSource?) -> String {
    guard let source else { return "Picked by hand" }
    let on = ModelBackups.enabled && ModelBackups.list.contains { $0.source == source && $0.on }
    return on ? "Backup" : "Not a backup"
}

private func line(_ parts: String?...) -> String { parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ") }

private func models(_ count: Int) -> String? { count == 0 ? nil : count == 1 ? "1 model" : "\(count) models" }

// MARK: - A subscription, a free CLI or an API key

struct ProviderRow: View {
    @EnvironmentObject var bridge: GizmateSettingsBridge
    @ObservedObject private var cli = CLIStatus.shared
    @ObservedObject private var health = ModelHealth.shared
    // Watched only so the backup word redraws when Models changes it.
    @AppStorage(ModelBackups.orderKey) private var backups = ""
    @AppStorage(ModelBackups.enabledKey) private var backupsOn = true
    let provider: CloudProvider
    @State private var testing = false
    @State private var trial: (text: String, failed: Bool)?

    private var source: ModelSource? { ModelSource.allCases.first { $0.provider == provider } }

    /// One fact the name does not give, said once.
    private var fact: String? {
        switch provider {
        case .openAICodex: "ChatGPT Plus or Pro"
        case .anthropicClaudeCode: "Claude Pro or Max, the same login as Home"
        case .antigravity: "Text only, about a minute an answer"
        case .openCode: "The text goes to OpenCode's servers"
        case .openAI: "Also runs Live and dictation"
        case .anthropic, .gemini, .openRouter: nil
        }
    }

    var body: some View {
        let connected = bridge.hasCredentials(provider)
        SourceRow(state: state(connected), title: provider.displayName, status: status(connected)) {
            if cli.working[provider] != nil {
                // A sign-in waits on the browser; a closed tab would otherwise leave it waiting for good.
                SecondaryButton(title: "Cancel", minWidth: 76) { cli.cancel(provider) }
            } else if let fix = fix(connected) {
                SecondaryButton(title: fix, minWidth: 96) { trial = nil; bridge.perform(.signInCloud(provider)) }
            }
            if connected, cli.working[provider] == nil { menu }
        }
        .onChange(of: connected) { _, _ in trial = nil }
        // A failure a Test saw ends with the mark it left: a new key or login lifts both.
        .onChange(of: mark) { _, now in if now == nil, trial?.failed == true { trial = nil } }
    }

    /// A CLI not answered yet: no claim either way, and no button to press.
    private var checking: Bool { provider.runsThroughCLI && cli.state(provider) == .unknown }

    private func state(_ connected: Bool) -> SourceState {
        if testing || cli.working[provider] != nil || (!connected && checking) { return .busy }
        guard connected else { return .off }
        return trial?.failed == true || mark != nil ? .problem : .ready
    }

    private var mark: ModelHealth.Mark? {
        guard let mark = health.marks[provider.rawValue], mark.until > Date() else { return nil }
        return mark
    }

    private func status(_ connected: Bool) -> String {
        if let working = cli.working[provider] { return working }
        if testing { return "Testing…" }
        if !connected, checking { return "Checking…" }
        if connected, let trial { return trial.text }
        guard connected else {
            let missing = bridge.host?.providerUnavailable(provider) ?? (provider.usesOAuth ? "Not signed in" : "No key")
            return line(missing == "Signed out" ? "Not signed in" : missing, fact)
        }
        if let mark {
            return line(mark.reason == .signIn && !provider.usesOAuth ? "Key rejected" : mark.label, backupRole(source))
        }
        let state = provider == .openCode ? "Installed" : provider.usesOAuth ? "Signed in" : "Key saved"
        // The caveat that decides whether to use it stays; otherwise a count says what it gives.
        let gives = [.antigravity, .openCode].contains(provider) ? fact : models(count)
        return line(state, gives, backupRole(source))
    }

    private var count: Int {
        (provider == .openAICodex ? LLMModel.codexModels : LLMModel.cloudModels(for: provider)).filter(bridge.isUsable).count
    }

    /// The one button a row shows: to connect, or to repair a login a call found broken.
    private func fix(_ connected: Bool) -> String? {
        if !connected, checking { return nil }
        // OpenCode's free models have no account: installing is all there is.
        if !connected, provider == .openCode { return "Install" }
        if !connected {
            if provider.runsThroughCLI { return cli.state(provider) == .notInstalled ? "Install" : "Sign in" }
            return provider.usesOAuth ? "Sign in" : "Add key"
        }
        guard mark?.reason == .signIn else { return nil }
        return provider.usesOAuth ? "Sign in" : "Change key"
    }

    private var menu: some View {
        MoreMenu(title: provider.displayName) {
            Button("Test") { runTest() }
            if source != nil { Button("Manage Backups…") { bridge.section = .models } }
            if provider != .openCode {
                Divider()
                if provider.usesOAuth {
                    Button("Sign Out…", role: .destructive) { bridge.perform(.signOutCloud(provider)) }
                } else {
                    Button("Change Key…") { trial = nil; bridge.perform(.signInCloud(provider)) }
                    Button("Remove Key…", role: .destructive) { bridge.perform(.signOutCloud(provider)) }
                }
            }
        }
    }

    /// A one-word call; its outcome replaces the status line, a success for a few seconds, a failure until the next try.
    private func runTest() {
        guard !testing else { return }
        testing = true
        trial = nil
        Task { @MainActor in
            let result = await bridge.testCloud(provider)
            testing = false
            switch result {
            case .answered(let model, let seconds):
                let text = "\(model) answered in \(String(format: "%.1f", seconds)) s"
                trial = (text, false)
                try? await Task.sleep(for: .seconds(4))
                if trial?.text == text { trial = nil }
            case .info(let message): trial = (message, false)
            // A failure that left a mark is said by the mark line, in Models' words with its time.
            case .failure(let message): trial = mark == nil ? (message, true) : nil
            }
        }
    }
}

// MARK: - Ollama

/// Ollama on this Mac: while it is not set up, its three steps show under it
/// with one button for the step it is on; once a model is there, one line.
struct OllamaLocalRow: View {
    @EnvironmentObject var bridge: GizmateSettingsBridge
    @AppStorage(ModelBackups.orderKey) private var backups = ""
    @AppStorage(ModelBackups.enabledKey) private var backupsOn = true

    @ObservedObject private var health = ModelHealth.shared

    var body: some View {
        let state = bridge.bootstrap
        let count = LLMModel.localOllamaModels.filter(bridge.isUsable).count
        let installed = !state.ollamaInstalled.saysNo, running = !state.serverRunning.saysNo
        // Nothing answered yet (only the first check after launch): wait rather than claim step 1 or 3.
        let checking = !(state.ollamaInstalled.isTerminalOK && state.serverRunning.isTerminalOK)
        let step = !installed ? 1 : !running ? 2 : count == 0 ? 3 : 0
        if installed, running, checking, count == 0 {
            SourceRow(state: .busy, title: "Ollama on this Mac", status: "Checking…") { EmptyView() }
        } else if step == 0 {
            let mark = health.marks["ollama"].flatMap { $0.until > Date() ? $0 : nil }
            SourceRow(state: mark == nil ? .ready : .problem, title: "Ollama on this Mac",
                      status: line(mark?.label ?? "Running", models(count), backupRole(.ollama))) {
                MoreMenu(title: "Ollama on this Mac") {
                    Button("Open Ollama") { bridge.perform(.launchOllama) }
                    Button("Manage Backups…") { bridge.section = .models }
                }
            }
        } else {
            let (status, button, action): (String, String, SettingsIntent) = switch step {
            case 1: ("Not installed · Stays on this Mac, about 12 GB", "Get Ollama", .openOllamaInstall)
            case 2: ("Installed, not running", "Open Ollama", .launchOllama)
            default: ("Running, no model yet", "Open Ollama", .launchOllama)
            }
            SourceRow(state: .off, title: "Ollama on this Mac", status: "Step \(step) of 3 · \(status)") {
                SecondaryButton(title: button, minWidth: 96) { bridge.perform(action) }
            } below: {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(["Install Ollama", "Start Ollama", "Download a model in the Ollama app"].enumerated()), id: \.offset) { index, name in
                        HStack(spacing: 8) {
                            Image(systemName: index + 1 < step ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 11))
                                .foregroundStyle(index + 1 < step ? FlowTheme.accent : FlowTheme.inkTertiary)
                            Text(name).font(.system(size: 12))
                                .foregroundStyle(index + 1 == step ? FlowTheme.ink : FlowTheme.inkTertiary)
                        }
                    }
                }
                .padding(.leading, 28)
            }
        }
    }
}

/// Ollama's cloud models: a free Ollama account, signed in through the Ollama app on this Mac.
struct OllamaCloudRow: View {
    @EnvironmentObject var bridge: GizmateSettingsBridge
    @ObservedObject private var health = ModelHealth.shared
    @AppStorage(ModelBackups.orderKey) private var backups = ""
    @AppStorage(ModelBackups.enabledKey) private var backupsOn = true

    var body: some View {
        let state = bridge.bootstrap
        // The free-tier ones: "Free. Nothing to pay." above must stay true.
        let count = ModelSource.ollamaCloud.models.filter(bridge.isUsable).count
        let mark = health.marks["ollamaCloud"].flatMap { $0.until > Date() ? $0 : nil }
        switch (state.serverRunning, state.ollamaSignedIn) {
        case (.ok, .ok):
            SourceRow(state: mark == nil ? .ready : .problem, title: "Ollama Cloud",
                      status: line(mark?.label ?? "Signed in", count == 1 ? "1 free model" : models(count).map { "\($0), free" }, backupRole(.ollamaCloud))) {
                MoreMenu(title: "Ollama Cloud") { Button("Manage Backups…") { bridge.section = .models } }
            }
        case (.ok, .needsAction), (.ok, .failed):
            SourceRow(state: .off, title: "Ollama Cloud", status: "Not signed in · Free Ollama account") {
                SecondaryButton(title: "Sign in", minWidth: 96) { bridge.perform(.openOllamaSignIn) }
            }
        case (.ok, _), (.unknown, _), (.checking, _):
            SourceRow(state: .busy, title: "Ollama Cloud", status: "Checking…") { EmptyView() }
        default:
            SourceRow(state: .off, title: "Ollama Cloud", status: "Needs Ollama on this Mac") { EmptyView() }
        }
    }
}
