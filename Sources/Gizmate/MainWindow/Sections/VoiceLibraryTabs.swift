import SwiftUI

// MARK: - Voice: Dictionary & Snippets tabs

/// The words Gizmate reuses: names it must keep verbatim, and shorthand it
/// expands. Both are the same list over a different `SnippetKind`. `isAddingNew`
/// is owned by the page (`DictionaryPage` / `SnippetsPage`) because the button that sets it lives in the page header.
struct SnippetsList: View {
    @ObservedObject var store: SnippetsStore
    let kind: SnippetKind
    @Binding var isAddingNew: Bool

    @State private var editingID: UUID?

    /// Newest first, so a just-saved entry lands where the add editor was.
    private var items: [Snippet] {
        store.snippets
            .filter { $0.kind == kind }
            .sorted { $0.createdAt > $1.createdAt }
    }

    var body: some View {
        Section {
            if items.isEmpty && !isAddingNew {
                Text(kind == .snippet ? "No snippets yet. Add one like “omw” for “on my way”."
                     : "No words yet. Add a name or a term to keep as it is.")
                    .foregroundStyle(FlowTheme.inkSecondary)
            }
            if isAddingNew {
                SnippetEditorRow(kind: kind, initialTrigger: "", initialValue: "", onSave: { trigger, value in
                    let created = store.add(kind: kind)
                    store.update(created.id, trigger: trigger, value: value)
                    isAddingNew = false
                }, onCancel: { isAddingNew = false })
                .id("snippet-editor-new")
            }
            ForEach(items) { item in
                if editingID == item.id {
                    SnippetEditorRow(kind: kind, initialTrigger: item.trigger, initialValue: item.value, onSave: { trigger, value in
                        store.update(item.id, trigger: trigger, value: value)
                        editingID = nil
                    }, onCancel: { editingID = nil })
                    .id("snippet-editor-\(item.id)")
                } else {
                    SnippetDisplayRow(snippet: item, onEdit: {
                        isAddingNew = false
                        editingID = item.id
                    }, onDelete: { store.delete(item.id) })
                }
            }
        }
        // The header's Add button can't reach `editingID`; close any open row
        // editor when it opens the new-entry editor.
        .onChange(of: isAddingNew) { _, adding in
            if adding { editingID = nil }
        }
    }
}

/// A saved entry. Its Edit and Delete show when the row is pointed at; a double-click edits too.
private struct SnippetDisplayRow: View {
    let snippet: Snippet
    let onEdit: () -> Void
    let onDelete: () -> Void

    @State private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            Text(snippet.trigger.isEmpty ? "—" : snippet.trigger)
                .font(.system(size: 13))
                .foregroundStyle(FlowTheme.ink)
                .lineLimit(1)
            if snippet.kind == .snippet {
                Image(systemName: "arrow.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(FlowTheme.inkTertiary)
                Text(snippet.value)
                    .font(.system(size: 13))
                    .foregroundStyle(FlowTheme.inkSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 12)
            HStack(spacing: 4) {
                RowIconButton(symbol: "pencil", help: "Edit", action: onEdit)
                RowIconButton(symbol: "trash", help: "Delete", action: onDelete)
            }
            .opacity(hovering ? 1 : 0)
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture(count: 2) { onEdit() }
    }
}

/// Draft-based inline editor: nothing touches the store until Save / Return.
/// Esc cancels.
private struct SnippetEditorRow: View {
    let kind: SnippetKind
    let onSave: (String, String) -> Void
    let onCancel: () -> Void

    @State private var trigger: String
    @State private var value: String
    @FocusState private var focusedField: Field?

    private enum Field { case trigger, value }

    init(
        kind: SnippetKind,
        initialTrigger: String,
        initialValue: String,
        onSave: @escaping (String, String) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.kind = kind
        self.onSave = onSave
        self.onCancel = onCancel
        _trigger = State(initialValue: initialTrigger)
        _value = State(initialValue: initialValue)
    }

    private var canSave: Bool {
        !trigger.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        HStack(spacing: 10) {
            editorField(
                kind == .snippet ? "Shortcut" : "Word or name",
                text: $trigger
            )
            .frame(maxWidth: kind == .snippet ? 170 : .infinity)
            .focused($focusedField, equals: .trigger)
            .onSubmit {
                if kind == .snippet {
                    focusedField = .value
                } else {
                    commit()
                }
            }

            if kind == .snippet {
                Image(systemName: "arrow.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(FlowTheme.inkTertiary)
                editorField("Expands to…", text: $value)
                    .frame(maxWidth: .infinity)
                    .focused($focusedField, equals: .value)
                    .onSubmit { commit() }
            }

            SecondaryButton(title: "Cancel", action: onCancel)
            SecondaryButton(title: "Save", action: commit)
                .disabled(!canSave)
        }
        .onAppear { focusedField = .trigger }
        .onExitCommand { onCancel() }
    }

    private func commit() {
        guard canSave else { return }
        onSave(
            trigger.trimmingCharacters(in: .whitespacesAndNewlines),
            value.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    private func editorField(_ placeholder: String, text: Binding<String>) -> some View {
        TextField(placeholder, text: text)
            .textFieldStyle(.roundedBorder)
            .labelsHidden()
            .font(.system(size: 13))
    }
}
