import SwiftUI

/// Where a model comes from, shown on Ready-section rows so same-named models
/// from different providers (e.g. GPT-5.5 via ChatGPT vs OpenAI) are tellable
/// apart.
private func modelSourceLabel(_ model: LLMModel) -> String {
    switch model.backend {
    case .ollama(let requiresAccount):
        return requiresAccount ? "Ollama Cloud" : "Ollama"
    case .cloud(let provider):
        return provider.displayName
    }
}

enum ModelAvailability {
    case ready       // keyed / signed in / installed — usable right now
    case needsSetup  // provider not keyed, or local model not installed
    case paidPlan    // Ollama cloud model that needs a paid Ollama plan

    @MainActor
    static func of(_ model: LLMModel, bridge: GizmateSettingsBridge) -> ModelAvailability {
        // Paid wins over sign-in: it holds even once signed in (a free account
        // won't run these), so it's the more important signal.
        if model.requiresPaidOllamaPlan { return .paidPlan }
        return bridge.isUsable(model) ? .ready : .needsSetup
    }

    var tag: String? {
        switch self {
        case .ready: return nil
        case .needsSetup: return "Needs setup"
        case .paidPlan: return "Paid plan"
        }
    }
}

/// Two-pane model picker. Left column lists providers with their available-model
/// counts; clicking one reveals that provider's models on the right. Selecting a
/// model only stages it — the Switch button commits the change (so nothing applies
/// on a stray click). Rendered at the window root (see `MainWindowRootView`), so it dims the sidebar too.
struct ModelPickerOverlay: View {
    @EnvironmentObject var bridge: GizmateSettingsBridge
    let scope: ModelUseScope
    let onDismiss: () -> Void
    let onChoose: (String) -> Void

    @State private var search = ""
    @State private var selectedTitle: String?
    @State private var pendingID: String?

    private var currentID: String { bridge.settings.modelID(for: scope) }
    private var isAutomatic: Bool { (pendingID ?? currentID) == ModelPlan.automatic }
    /// Automatic's own pane: chosen, no provider opened, nothing typed.
    private var showsAutomatic: Bool { isAutomatic && selectedTitle == nil && search.trimmingCharacters(in: .whitespaces).isEmpty }

    /// Every provider, including empties — the left column shows "0 models" for
    /// providers with nothing in this scope rather than hiding them.
    private var entries: [ModelGrouping.Group] {
        ModelGrouping.catalog.map { group in
            ModelGrouping.Group(title: group.title, models: group.models.filter(matches))
        }
    }

    /// Provider that holds the current model — tagged CURRENT in the left column.
    private var currentTitle: String? {
        ModelGrouping.catalog.first { $0.models.contains { $0.id == currentID } }?.title
    }

    /// Models shown on the right. Falls back to the first matching provider while
    /// filtering so a search never leaves the right pane stuck on an empty group.
    private var shownEntry: ModelGrouping.Group? {
        let list = entries
        let selected = list.first { $0.title == selectedTitle }
        if let selected, !selected.models.isEmpty { return selected }
        if !search.trimmingCharacters(in: .whitespaces).isEmpty {
            return list.first { !$0.models.isEmpty } ?? selected
        }
        return selected ?? list.first
    }

    private func matches(_ model: LLMModel) -> Bool {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return true }
        return model.displayName.lowercased().contains(q) || model.shortName.lowercased().contains(q)
    }

    var body: some View {
        PanelOverlay(title: "Choose a Model",
                     subtitle: currentID == ModelPlan.automatic ? "Now: Automatic"
                        : LLMModel.known(id: currentID).map { "Now: \($0.shortName) · \(modelSourceLabel($0))" } ?? "Now: \(currentID)",
                     width: 620, onClose: onDismiss) {
            SearchField(text: $search, takesFocus: true)
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
            Divider()
            HStack(spacing: 0) {
                providerColumn
                Divider()
                modelColumn
            }
            .frame(height: 380)
        } footer: {
            Spacer()
            SecondaryButton(title: "Cancel", action: onDismiss)
            Button("Use Model") { if let pendingID { onChoose(pendingID) } }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(pendingID == nil)
        }
        .onAppear {
            if selectedTitle == nil, currentID != ModelPlan.automatic {
                selectedTitle = currentTitle
                    ?? entries.first { !$0.models.isEmpty }?.title
                    ?? entries.first?.title
            }
        }
    }

    private var providerColumn: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 1) {
                sourceRow("Automatic", detail: "Newest ready model", selected: showsAutomatic) {
                    pendingID = ModelPlan.automatic
                    selectedTitle = nil
                    search = ""
                }
                ForEach(entries, id: \.title) { entry in
                    sourceRow(entry.title, detail: "\(entry.models.count) model\(entry.models.count == 1 ? "" : "s")",
                              selected: entry.title == selectedTitle && !showsAutomatic, dimmed: entry.models.isEmpty) { selectedTitle = entry.title }
                }
            }
            .padding(8)
        }
        .frame(width: 200)
    }

    /// A sidebar's row: the open one is filled with the accent, as the window's own sidebar does it.
    private func sourceRow(_ title: String, detail: String, selected: Bool, dimmed: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13)).lineLimit(1)
                    .foregroundStyle(selected ? Color.white : dimmed ? FlowTheme.inkSecondary : FlowTheme.ink)
                Text(detail).font(.system(size: 11)).foregroundStyle(selected ? Color.white.opacity(0.8) : FlowTheme.inkSecondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(selected ? FlowTheme.selected : Color.clear))
            .contentShape(Rectangle())
        }
        .plainButton()
    }

    private var modelColumn: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 1) {
                if showsAutomatic {
                    Text("The newest model that is ready right now, from your backups in their order.")
                        .font(.system(size: 13))
                        .foregroundStyle(FlowTheme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(12)
                } else if let entry = shownEntry, !entry.models.isEmpty {
                    ForEach(entry.models, id: \.id) { modelRow($0) }
                } else {
                    Text(emptyMessage)
                        .font(.system(size: 13))
                        .foregroundStyle(FlowTheme.inkSecondary)
                        .padding(12)
                }
            }
            .padding(8)
        }
        .frame(maxWidth: .infinity)
    }

    private var emptyMessage: String {
        search.trimmingCharacters(in: .whitespaces).isEmpty
            ? "No models from this provider yet. Connect it under Providers."
            : "No models match “\(search)”."
    }

    private func modelRow(_ model: LLMModel) -> some View {
        let isPending = model.id == pendingID
        let isCurrent = model.id == currentID
        let availability = ModelAvailability.of(model, bridge: bridge)
        return Button { pendingID = model.id } label: {
            HStack(spacing: 8) {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(FlowTheme.accent)
                    .opacity(isPending || (pendingID == nil && isCurrent) ? 1 : 0)
                    .frame(width: 14)
                Text(model.displayName)
                    .font(.system(size: 13))
                    .foregroundStyle(FlowTheme.ink)
                    .lineLimit(1)
                Spacer(minLength: 8)
                if let note = isCurrent ? "In use" : availability.tag ?? (scope == .standard && !model.supportsImages ? "Text only" : nil) {
                    Text(note).font(.system(size: 11)).foregroundStyle(FlowTheme.inkSecondary)
                }
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(isPending ? FlowTheme.raised : Color.clear))
            .contentShape(Rectangle())
        }
        .plainButton()
    }
}
