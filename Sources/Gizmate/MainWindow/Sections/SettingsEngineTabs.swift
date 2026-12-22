import SwiftUI

/// Which models do the thinking: each job's order, then the backups it draws on.
struct ModelsPage: View {
    var body: some View {
        SettingsForm(title: "Models", subtitle: "Which models answer, in what order, and how hard they think.") {
            ForEach(ModelUseScope.allCases, id: \.self) { JobSection(scope: $0) }
            BackupsSection()
        }
    }
}

/// Who writes down what is said, one of a short list. Downloads happen here, and a downloaded model is used at once.
/// A page of its own: under the jobs and backups on Models nobody would find it.
struct DictationPage: View {
    @EnvironmentObject var bridge: GizmateSettingsBridge
    @ObservedObject private var models = SpeechModels.shared
    // Watched so an agent's settings.json edit shows at once.
    @AppStorage(SpeechSource.pickKey) private var pick = ""

    var body: some View {
        let current = SpeechSource.current
        let here = SpeechSource.all.filter { $0 != .openAI && ($0 != .mac || $0.isReady) }
        SettingsForm(title: "Dictation", subtitle: "Which model turns your voice into text.") {
            Section { ForEach(here, id: \.id) { row($0, inUse: $0 == current) } } header: {
                SectionTitle("On this Mac", "Free. What you say never leaves it.")
            }
            Section { row(.openAI, inUse: current == .openAI) } header: { SectionTitle("API key", "Paid per use.") }
        }
    }

    @ViewBuilder private func row(_ source: SpeechSource, inUse: Bool) -> some View {
        switch source {
        case .mac:
            SourceRow(state: inUse ? .ready : .off, title: "Built into macOS", status: "The language of your keyboard · Nothing to download") {
                choice(source, inUse: inUse)
            }
        case .openAI:
            SourceRow(state: inUse ? .ready : .off, title: "OpenAI", status: "Any language, typed as you speak") {
                if source.isReady { choice(source, inUse: inUse) }
                else { SecondaryButton(title: "Add Key…") { bridge.perform(.signInCloud(.openAI)) } }
            }
        case .model(let model):
            let part = models.progress[model.id]
            let size = model.bytes.formatted(.byteCount(style: .file))
            SourceRow(state: part != nil ? .busy : models.problems[model.id] != nil ? .problem : inUse ? .ready : .off, title: model.name,
                      status: part.map { "Downloading \(Int($0 * 100))% of \(size)" } ?? models.problems[model.id] ?? "\(model.about) · \(size)") {
                if part != nil {
                    SecondaryButton(title: "Cancel") { models.cancel(model) }
                } else if source.isReady {
                    choice(source, inUse: inUse)
                    MoreMenu(title: model.name) {
                        Link("About This Model", destination: model.page)
                        Divider()
                        Button("Delete Download", role: .destructive) { models.delete(model) }
                    }
                } else {
                    SecondaryButton(title: "Download") { models.use(source) }
                }
            }
        }
    }

    @ViewBuilder private func choice(_ source: SpeechSource, inUse: Bool) -> some View {
        if inUse { Text("In use").font(.system(size: 13)).foregroundStyle(FlowTheme.inkSecondary) }
        else { SecondaryButton(title: "Use") { models.use(source) } }
    }
}

/// Where those models come from, every one in sight: what the person pays for,
/// what costs nothing, what bills per use. Then the services tools use, which
/// are not models. Every programmatic "set up a provider" jump lands here.
struct ProvidersPage: View {
    var body: some View {
        SettingsForm(title: "Providers", subtitle: "Where your models come from. Keys and logins stay on this Mac.") {
            Section { rows([.openAICodex, .anthropicClaudeCode, .antigravity]) } header: { SectionTitle("Subscriptions", "A plan you already pay for.") }
            Section {
                OllamaLocalRow()
                OllamaCloudRow()
                ProviderRow(provider: .openCode)
            } header: { SectionTitle("Free", "Nothing to pay.") }
            Section { rows([.openAI, .anthropic, .gemini, .openRouter]) } header: { SectionTitle("API keys", "Paid per use.") }
            ConnectionsSection()
        }
    }

    private func rows(_ providers: [CloudProvider]) -> some View {
        ForEach(providers, id: \.self) { ProviderRow(provider: $0) }
    }
}

/// The services gizmos and agents call through `gizmate.mcp`, each with the
/// person's own key. Others an agent added to settings.json are listed to remove.
private struct ConnectionsSection: View {
    @State private var connections = MCPConnection.all()
    @State private var kept = Dictionary(uniqueKeysWithValues: MCPPreset.all.map { ($0.name, MCPApprovals.count($0.name)) })

    private var others: [String] {
        connections.keys.filter { name in !MCPPreset.all.contains { $0.name == name } }.sorted()
    }

    var body: some View {
        Section {
            ForEach(MCPPreset.all, id: \.name) { preset in
                let connected = connections[preset.name]?.auth != nil
                // The same row as a model source: one button to connect, the rest in its "…" menu.
                SourceRow(state: connected ? .ready : .off, title: preset.title,
                          status: "\(!connected ? "Not signed in" : connections[preset.name]?.login != nil ? "Signed in" : "Key saved") · \(preset.about)") {
                    if connected {
                        MoreMenu(title: preset.title) {
                            Button(connections[preset.name]?.login != nil ? "Sign In Again…" : "Change Key…") { connect(preset) }
                            // Answers kept with "Don't ask again" (Composio's "Allow ...?"), taken back here.
                            if kept[preset.name, default: 0] > 0 {
                                Button("Ask Again Before Actions") {
                                    MCPApprovals.forget(preset.name)
                                    kept[preset.name] = 0
                                }
                            }
                            Divider()
                            Button(connections[preset.name]?.login != nil ? "Sign Out" : "Remove Key", role: .destructive) { remove(preset.name) }
                        }
                    } else {
                        SecondaryButton(title: "Sign In…") { connect(preset) }
                    }
                }
            }
            ForEach(others, id: \.self) { name in
                SourceRow(state: .ready, title: name, status: connections[name]?.url ?? "") {
                    MoreMenu(title: name) { Button("Remove", role: .destructive) { remove(name) } }
                }
            }
        } header: {
            SectionTitle("Connections", "Services your tools and agents use with your own account. Not models.")
        }
        .onAppear {
            connections = MCPConnection.all()
            kept = Dictionary(uniqueKeysWithValues: MCPPreset.all.map { ($0.name, MCPApprovals.count($0.name)) })
        }
    }

    private func remove(_ name: String) {
        MCPConnection.set(name, nil)
        reload()
    }

    /// Both read again: removing a key also forgets its kept answers.
    private func reload() {
        connections = MCPConnection.all()
        kept = Dictionary(uniqueKeysWithValues: MCPPreset.all.map { ($0.name, MCPApprovals.count($0.name)) })
    }

    private func connect(_ preset: MCPPreset) {
        Task { @MainActor in
            // Someone who chose a key changes it as a key.
            _ = MCPPreset.key(in: connections[preset.name]).isEmpty ? await preset.connect() : await preset.askForKey()
            reload()
        }
    }
}

/// One job: its model (Automatic or the person's pick), thinking, and the
/// order a call tries, each model with why it would be passed over now. Try
/// runs a real one-word call; Try a Backup does it as if the first failed.
/// Its result is a line under the order, never over a model's live status.
private struct JobSection: View {
    @EnvironmentObject var bridge: GizmateSettingsBridge
    @ObservedObject private var health = ModelHealth.shared
    @ObservedObject private var cli = CLIStatus.shared
    // Watched only so the order redraws when Backups change, here or in settings.json.
    @AppStorage(ModelBackups.orderKey) private var backups = ""
    @AppStorage(ModelBackups.enabledKey) private var backupsOn = true
    let scope: ModelUseScope
    @State private var trying = false
    @State private var trial: String?

    private var automatic: Bool { bridge.settings.modelID(for: scope) == ModelPlan.automatic }

    var body: some View {
        let steps = bridge.modelSteps(scope)
        let answering = steps.first(where: \.ready)?.id
        Section {
            HStack {
                Text("Model")
                Spacer(minLength: 12)
                Button { bridge.modelPickerScope = scope } label: {
                    HStack(spacing: 6) {
                        Text(label(steps)).lineLimit(1)
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .semibold)).foregroundStyle(FlowTheme.inkSecondary)
                    }
                }
                .buttonStyle(.bordered)
                .plainTint()
                .cursor(.pointingHand)
            }
            LabeledContent("Thinking") {
                PillPicker(options: ThinkingLevel.allCases, selection: bridge.thinkingBinding(scope), label: { $0.menuTitle })
            }
            if steps.isEmpty {
                LabeledContent("No model can answer yet") {
                    SecondaryButton(title: "Open Providers") { bridge.section = .providers }
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Asked in this order").font(.system(size: 11)).foregroundStyle(FlowTheme.inkSecondary)
                    ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                        row(index: index, step: step, answersNow: step.id == answering)
                    }
                }
                .padding(.vertical, 2)
                LabeledContent {
                    if steps.filter(\.ready).count > 1 {
                        SecondaryButton(title: "Try a Backup") { run(pretend: true) }
                    }
                    SecondaryButton(title: trying ? "Trying…" : "Try", minWidth: 60) { run(pretend: false) }
                } label: {
                    Text("Try it")
                    Text(trial ?? "One real, one-word question.")
                }
            }
        } header: {
            SectionTitle(scope.title, scope.subtitle)
        }
    }

    private func label(_ steps: [ModelStep]) -> String {
        guard automatic else { return steps.first?.model.shortName ?? bridge.settings.modelID(for: scope) }
        return steps.first(where: \.ready).map { "Automatic (\($0.model.shortName))" } ?? "Automatic"
    }

    private func row(index: Int, step: ModelStep, answersNow: Bool) -> some View {
        HStack(spacing: 10) {
            Text("\(index + 1)").font(.system(size: 11).monospacedDigit())
                .foregroundStyle(FlowTheme.inkSecondary).frame(width: 14, alignment: .trailing)
            VStack(alignment: .leading, spacing: 1) {
                Text(step.model.shortName).font(.system(size: 13))
                    .foregroundStyle(step.ready ? FlowTheme.ink : FlowTheme.inkSecondary).lineLimit(1)
                Text(step.picked ? "\(step.from) · your pick" : step.from)
                    .font(.system(size: 11)).foregroundStyle(FlowTheme.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            // "Answers now" is a shape, a checkmark, not only a colour.
            if answersNow { Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(FlowTheme.accent) }
            Text(step.blocker ?? (answersNow ? "Answers now" : "Ready")).font(.system(size: 13)).lineLimit(1)
                .foregroundStyle(answersNow ? FlowTheme.ink : FlowTheme.inkSecondary)
            if let provider = step.model.cloudProvider, let blocker = step.blocker,
               ["Signed out", "Not installed", "No key", "Key rejected"].contains(blocker) {
                SecondaryButton(title: blocker == "Not installed" ? "Install…" : provider.usesOAuth ? "Sign In…" : "Add Key…") {
                    bridge.perform(.signInCloud(provider))
                }
            }
        }
    }

    private func run(pretend: Bool) {
        guard !trying else { return }
        trying = true
        trial = nil
        Task { @MainActor in
            let result = await bridge.tryModels(scope, pretendFirstFails: pretend)
            // "Last try: Claude Opus signed out, then GPT-5.6 Terra answered in 1.1 s."
            let steps = result.attempts.map { attempt in
                "\(attempt.model.shortName) \(attempt.outcome.prefix(1).lowercased() + attempt.outcome.dropFirst())"
            }
            trial = steps.isEmpty ? result.error.map { "Last try: \($0)" }
                : "Last try: " + steps.joined(separator: ", then ") + "."
                    + (result.error.map { result.attempts.contains { $0.kind == .answered } ? "" : " \($0)" } ?? "")
            trying = false
        }
    }
}

/// The providers a job falls back to, in order, each on or off, under one
/// switch. Read live from UserDefaults, so an agent's settings.json edit shows
/// at once and a click never writes back an older list.
private struct BackupsSection: View {
    @EnvironmentObject var bridge: GizmateSettingsBridge
    @ObservedObject private var health = ModelHealth.shared
    @ObservedObject private var cli = CLIStatus.shared
    @AppStorage(ModelBackups.orderKey) private var saved = ""
    @AppStorage(ModelBackups.enabledKey) private var enabled = true
    @State private var dragging: ModelSource?

    var body: some View {
        let entries = ModelBackups.decode(saved)
        Section("Backups") {
            Toggle(isOn: $enabled) {
                Text("Ask the next model when one can't answer")
                Text(enabled ? "Signed out, out of its limit or down. Drag to change the order."
                     : "A model that can't answer is an error. Automatic still picks the first ready one in this order.")
            }
            // Shown either way: Automatic draws from this order with Backups off too.
            VStack(spacing: 2) {
                ForEach(entries, id: \.source) { entry in
                    row(entry)
                        .onDrag {
                            dragging = entry.source
                            return NSItemProvider(object: entry.source.rawValue as NSString)
                        }
                        .onDrop(of: [.text], delegate: BackupDrop(target: entry.source, dragging: $dragging))
                }
            }
        }
    }

    private func row(_ entry: ModelBackups.Entry) -> some View {
        let blocker = bridge.sourceBlocker(entry.source)
        return HStack(spacing: 10) {
            Toggle("", isOn: Binding(get: { entry.on }, set: { on in
                ModelBackups.list = ModelBackups.list.map { $0.source == entry.source ? ($0.source, on) : $0 }
            }))
            .toggleStyle(.checkbox).labelsHidden()
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.source.title).font(.system(size: 13)).foregroundStyle(FlowTheme.ink)
                Text(entry.source.note).font(.system(size: 11)).foregroundStyle(FlowTheme.inkSecondary)
            }
            Spacer(minLength: 8)
            Text(blocker ?? "Ready").font(.system(size: 13)).foregroundStyle(FlowTheme.inkSecondary)
            Image(systemName: "line.3.horizontal").font(.system(size: 13)).foregroundStyle(FlowTheme.inkTertiary)
        }
        .padding(.vertical, 5)
        .contentShape(Rectangle())
        .cursor(.openHand)
    }
}

/// Moves the dragged source to the row under the pointer as it passes, the
/// way a Finder sidebar reorders, saving each move: a drag let go anywhere
/// leaves the order the list shows.
private struct BackupDrop: DropDelegate {
    let target: ModelSource
    @Binding var dragging: ModelSource?

    func dropEntered(info: DropInfo) {
        var entries = ModelBackups.list
        guard let dragging, dragging != target,
              let from = entries.firstIndex(where: { $0.source == dragging }),
              let to = entries.firstIndex(where: { $0.source == target }) else { return }
        withAnimation(.easeOut(duration: 0.15)) {
            entries.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
            ModelBackups.list = entries
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        return true
    }
}
