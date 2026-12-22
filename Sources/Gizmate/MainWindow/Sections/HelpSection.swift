import SwiftUI

struct HelpSection: View {
    @EnvironmentObject var bridge: GizmateSettingsBridge

    var body: some View {
        SettingsForm(title: "Help", subtitle: "Support, updates and starting over.") {
            Section {
                row("Contact support", "Found a bug or want something? Write to Vadim.", "Email…") { bridge.perform(.contactSupport) }
                if bridge.isAppBundle {
                    row("Updates", "This is version \(bridge.appVersion).", "Check for Updates…") { bridge.perform(.checkForUpdates) }
                }
            }
            Section {
                row("Reset settings", "Your dictionary, snippets and tools stay.", "Reset…", destructive: true) { bridge.perform(.resetSettings) }
                row("Quit Gizmate", "The ring and the edges close too.", "Quit") { bridge.perform(.quit) }
            }
        }
    }

    private func row(_ title: String, _ detail: String, _ button: String, destructive: Bool = false, action: @escaping () -> Void) -> some View {
        LabeledContent {
            SecondaryButton(title: button, destructive: destructive, action: action)
        } label: {
            Text(title)
            Text(detail)
        }
    }
}
