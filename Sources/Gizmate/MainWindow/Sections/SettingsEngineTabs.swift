import SwiftUI

// MARK: - Settings: Models & Providers tabs

/// Which models do the thinking: each job's order, then the backups it draws on.
struct ModelsTab: View {
    var body: some View {
        Group {
            ForEach(ModelUseScope.allCases, id: \.self) { JobCard(scope: $0) }
            BackupsCard()
        }
    }
}

/// Where those models come from, every one in sight: what the person pays for,
/// what costs nothing, what bills per use. Then the services tools use, which
/// are not models.
struct ProvidersTab: View {
    var body: some View {
        Group {
            ProviderCard(title: "Subscriptions", subtitle: "A plan you already pay for.") {
                rows([.openAICodex, .anthropicClaudeCode, .antigravity])
            }
            ProviderCard(title: "Free", subtitle: "Nothing to pay.") {
                OllamaLocalRow()
                Divider().background(FlowTheme.hairline)
                OllamaCloudRow()
                Divider().background(FlowTheme.hairline)
                ProviderRow(provider: .openCode)
            }
            ProviderCard(title: "API keys", subtitle: "Paid per use.") {
                rows([.openAI, .anthropic, .gemini, .openRouter])
            }
            ConnectionsCard()
        }
    }

    @ViewBuilder
    private func rows(_ providers: [CloudProvider]) -> some View {
        ForEach(providers, id: \.self) { provider in
            if provider != providers.first { Divider().background(FlowTheme.hairline) }
            ProviderRow(provider: provider)
        }
    }
}

private struct ProviderCard<Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        SubCard {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(FlowTheme.ink)
                    Text(subtitle).font(.system(size: 12)).foregroundStyle(FlowTheme.inkSecondary)
                }
                content()
            }
        }
    }
}

/// The services gizmos and agents call through `gizmate.mcp`, each with the
/// person's own key. Others an agent added to settings.json are listed to remove.
private struct ConnectionsCard: View {
    @State private var connections = MCPConnection.all()
    @State private var kept = Dictionary(uniqueKeysWithValues: MCPPreset.all.map { ($0.name, MCPApprovals.count($0.name)) })

    private var others: [String] {
        connections.keys.filter { name in !MCPPreset.all.contains { $0.name == name } }.sorted()
    }

    var body: some View {
        ProviderCard(title: "Connections", subtitle: "Services your tools and agents use with your own account. Not models.") {
            ForEach(MCPPreset.all, id: \.name) { preset in
                if preset.name != MCPPreset.all.first?.name { Divider().background(FlowTheme.hairline) }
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
                        SecondaryButton(title: "Sign in", minWidth: 96) { connect(preset) }
                    }
                }
            }
            ForEach(others, id: \.self) { name in
                Divider().background(FlowTheme.hairline)
                SourceRow(state: .ready, title: name, status: connections[name]?.url ?? "") {
                    MoreMenu(title: name) { Button("Remove", role: .destructive) { remove(name) } }
                }
            }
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
private struct JobCard: View {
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
        SubCard {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(scope.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(FlowTheme.ink)
                        Text(scope.subtitle).font(.system(size: 12)).foregroundStyle(FlowTheme.inkSecondary)
                    }
                    Spacer()
                    SecondaryButton(title: trying ? "Trying…" : "Try", minWidth: 64) { run(pretend: false) }
                    if steps.filter(\.ready).count > 1 {
                        SecondaryButton(title: "Try a Backup", minWidth: 96) { run(pretend: true) }
                    }
                }
                SettingRow("Model") {
                    Button { bridge.modelPickerScope = scope } label: { ModelTriggerLabel(text: label(steps)) }
                        .plainButton()
                }
                SettingRow("Thinking") {
                    PillPicker(options: ThinkingLevel.allCases, selection: bridge.thinkingBinding(scope), label: { $0.menuTitle })
                }
                Divider().background(FlowTheme.hairline)
                VStack(alignment: .leading, spacing: 10) {
                    Text(steps.isEmpty ? "No model can answer yet. Connect one on Providers." : "Tries in this order")
                        .font(.system(size: 12)).foregroundStyle(FlowTheme.inkTertiary)
                    ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                        row(index: index, step: step, answersNow: step.id == answering)
                    }
                    if let trial {
                        Text(trial).font(.system(size: 11)).foregroundStyle(FlowTheme.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private func label(_ steps: [ModelStep]) -> String {
        guard automatic else { return steps.first?.model.shortName ?? bridge.settings.modelID(for: scope) }
        return steps.first(where: \.ready).map { "Automatic (\($0.model.shortName))" } ?? "Automatic"
    }

    private func row(index: Int, step: ModelStep, answersNow: Bool) -> some View {
        HStack(spacing: 10) {
            Text("\(index + 1)").font(.system(size: 12, weight: .medium).monospacedDigit())
                .foregroundStyle(FlowTheme.inkTertiary).frame(width: 14, alignment: .trailing)
            VStack(alignment: .leading, spacing: 1) {
                Text(step.model.shortName).font(.system(size: 13, weight: answersNow ? .medium : .regular))
                    .foregroundStyle(FlowTheme.ink).lineLimit(1)
                Text(step.picked ? "\(step.from) · your pick" : step.from)
                    .font(.system(size: 11)).foregroundStyle(FlowTheme.inkTertiary).lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(step.blocker ?? (answersNow ? "Answers now" : "Ready")).font(.system(size: 12)).lineLimit(1)
                .foregroundStyle(step.ready ? (answersNow ? FlowTheme.accent : FlowTheme.inkSecondary) : FlowTheme.inkTertiary)
            if let provider = step.model.cloudProvider, let blocker = step.blocker,
               ["Signed out", "Not installed", "No key", "Key rejected"].contains(blocker) {
                SecondaryButton(title: blocker == "Not installed" ? "Install" : provider.usesOAuth ? "Sign in" : "Add key", minWidth: 76) {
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
private struct BackupsCard: View {
    @EnvironmentObject var bridge: GizmateSettingsBridge
    @ObservedObject private var health = ModelHealth.shared
    @ObservedObject private var cli = CLIStatus.shared
    @AppStorage(ModelBackups.orderKey) private var saved = ""
    @AppStorage(ModelBackups.enabledKey) private var enabled = true
    @State private var dragging: ModelSource?

    var body: some View {
        let entries = ModelBackups.decode(saved)
        SubCard {
            VStack(alignment: .leading, spacing: 14) {
                SettingRow("Backups", subtitle: enabled
                           ? "When a model can't answer (signed out, out of limit, down), the next one in the job's order does. Drag to change the order."
                           : "Off: a model that can't answer is an error. Automatic still picks the first ready model in this order.") {
                    Toggle("", isOn: $enabled).toggleStyle(.switch).labelsHidden().tint(FlowTheme.accent)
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
    }

    private func row(_ entry: ModelBackups.Entry) -> some View {
        let blocker = bridge.sourceBlocker(entry.source)
        return HStack(spacing: 10) {
            Image(systemName: "line.3.horizontal").font(.system(size: 11, weight: .medium))
                .foregroundStyle(FlowTheme.inkTertiary).frame(width: 14)
            Toggle("", isOn: Binding(get: { entry.on }, set: { on in
                ModelBackups.list = ModelBackups.list.map { $0.source == entry.source ? ($0.source, on) : $0 }
            }))
            .toggleStyle(.checkbox).labelsHidden()
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.source.title).font(.system(size: 13)).foregroundStyle(FlowTheme.ink)
                Text(entry.source.note).font(.system(size: 11)).foregroundStyle(FlowTheme.inkTertiary)
            }
            Spacer(minLength: 8)
            Text(blocker ?? "Ready").font(.system(size: 12))
                .foregroundStyle(blocker == nil ? FlowTheme.inkSecondary : FlowTheme.inkTertiary)
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 6)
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
