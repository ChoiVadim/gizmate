import SwiftUI

struct LanguagesPage: View {
    @EnvironmentObject var bridge: GizmateSettingsBridge

    var body: some View {
        let settings = bridge.settings
        SettingsForm(title: "Languages", subtitle: "The languages Gizmate reads to you and writes in.") {
            Section {
                picker("Reading", "Answers about what you select or capture.", settings.targetLanguage) { .setTargetLanguage($0) }
                picker("Writing", "What your own drafts are rewritten in.", settings.draftTargetLanguage) { .setDraftTargetLanguage($0) }
            }
            Section {
                picker("Second writing language",
                       "\(settings.shortcut(for: .toggleWritingLanguage).displayString) switches between \(settings.draftTargetLanguage.displayName) and this one.",
                       settings.writingToggleAlternate) { .setWritingToggleAlternate($0) }
            }
        }
    }

    private func picker(_ title: String, _ detail: String, _ current: TranslationLanguage,
                        _ intent: @escaping (TranslationLanguage) -> SettingsIntent) -> some View {
        Picker(selection: Binding(get: { current.id }, set: { id in
            if let language = TranslationLanguage.all.first(where: { $0.id == id }) { bridge.perform(intent(language)) }
        })) {
            ForEach(TranslationLanguage.all, id: \.id) { Text($0.displayName).tag($0.id) }
        } label: {
            Text(title)
            Text(detail)
        }
    }
}
