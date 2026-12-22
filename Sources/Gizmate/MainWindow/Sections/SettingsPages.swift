import SwiftUI

// One settings page per sidebar row, each a `SettingsForm`: macOS's grouped form under a title.

/// How Gizmate shows up while you work.
struct GeneralPage: View {
    @EnvironmentObject var bridge: GizmateSettingsBridge

    var body: some View {
        SettingsForm(title: "General", subtitle: "How Gizmate shows up while you work.") {
            Section {
                Toggle(isOn: bridge.binding(\.launchAtLogin) { .setLaunchAtLogin($0) }) { Text("Launch at login") }
                Toggle(isOn: Binding(
                    get: { bridge.settings.selectionDisplayMode == .floatingBar },
                    set: { bridge.perform(.setSelectionDisplayMode($0 ? .floatingBar : .off)) }
                )) {
                    Text("Show a button on selected text")
                    Text("When off, the ring opens from its shortcut only.")
                }
            }
            Section("Privacy") {
                Toggle(isOn: Binding(get: { bridge.settings.invisibilityEnabled }, set: { _ in bridge.perform(.toggleInvisibility) })) {
                    Text("Hide from screen recording")
                    Text("Gizmate's windows stay out of recordings and screenshots.")
                }
                Toggle(isOn: bridge.binding(\.notesAccessEnabled) { .setNotesAccess($0) }) {
                    Text("Let tools read my notes")
                    Text("A tool that asks for notes gets all of them, and so does Ask.")
                }
            }
            Section("Reading aloud") {
                Toggle(isOn: bridge.binding(\.speechUsesOpenAI) { .setSpeechUsesOpenAI($0) }) {
                    Text("Use OpenAI's voice")
                    Text("Needs an OpenAI key. When off, a macOS voice reads in the text's own language.")
                }
            }
        }
    }
}

/// Every key that works from any app: Gizmate's own, then the tools that have one.
struct ShortcutsPage: View {
    @EnvironmentObject var bridge: GizmateSettingsBridge
    @ObservedObject private var library = WebGizmos.shared

    private var appActions: [GlobalShortcutAction] { GlobalShortcutAction.allCases.filter { $0.group == .app } }

    var body: some View {
        let _ = library.revision
        let tools = library.gizmos.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        let hasKey = { (tool: WebGizmo) in GlobalShortcutAction.forGizmo(tool.id) != nil || bridge.settings.gizmoShortcuts[tool.id] != nil }
        SettingsForm(title: "Shortcuts", subtitle: "Keys that work from any app.") {
            SecondaryButton(title: "Restore Defaults") { bridge.perform(.resetShortcuts) }
        } content: {
            Section("Gizmate") {
                ForEach(appActions, id: \.self) { action in row(action, title: action.menuTitle) }
            }
            Section("Tools") {
                ForEach(tools.filter(hasKey)) { tool in
                    if let action = GlobalShortcutAction.forGizmo(tool.id) {
                        row(action, title: tool.name)
                    } else {
                        LabeledContent(tool.name) {
                            ShortcutButton(key: bridge.settings.gizmoShortcuts[tool.id]?.displayString,
                                           record: { bridge.perform(.recordGizmoShortcut(tool.id)) },
                                           clear: { bridge.perform(.clearGizmoShortcut(tool.id)) })
                        }
                    }
                }
                // The other fifty are a menu, not fifty rows of "None".
                LabeledContent("Another tool") {
                    Menu("Add Shortcut") {
                        ForEach(tools.filter { !hasKey($0) }) { tool in
                            Button(tool.name) { bridge.perform(.recordGizmoShortcut(tool.id)) }
                        }
                    }
                    .fixedSize()
                    .plainTint()
                }
            }
        }
    }

    private func row(_ action: GlobalShortcutAction, title: String) -> some View {
        LabeledContent {
            ShortcutButton(key: bridge.settings.shortcut(for: action).label) { bridge.perform(.recordShortcut(action)) }
        } label: {
            Text(title)
            if action == .quickMenu, bridge.settings.shortcut(for: action) != GlobalShortcutAction.ringAlias { Text("⌃⌥O always opens it too.") }
        }
    }
}
