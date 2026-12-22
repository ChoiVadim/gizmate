import SwiftUI

// How Gizmate sounds: register, background about you, and the words it reuses. One page per sidebar row.

struct StylePage: View {
    @EnvironmentObject var bridge: GizmateSettingsBridge

    var body: some View {
        SettingsForm(title: "Style", subtitle: "How Gizmate sounds when it writes for you.") {
            ForEach(AppCategory.allCases, id: \.self) { category in
                StyleSection(category: category, selection: bridge.writingStyleBinding(category))
            }
        }
    }
}

/// Free-text background about the person, added to every prompt so answers
/// pick the meaning most relevant to them ("RLS" is Row-Level Security to a
/// developer).
struct AboutYouPage: View {
    @EnvironmentObject var bridge: GizmateSettingsBridge

    var body: some View {
        let count = bridge.settings.aboutYou.count
        SettingsForm(title: "About You", subtitle: "A few lines about you that every answer is written with.") {
            Section {
                PlainTextEditor(text: bridge.aboutYouBinding)
                    .frame(height: 180)
                    .padding(.vertical, 4)
                    .overlay(alignment: .topLeading) {
                        if count == 0 {
                            Text("I'm a software developer at a fintech startup.\nI work with PostgreSQL, Swift and TypeScript.\nOutside work I follow F1 and read about space.")
                                .font(.system(size: 13))
                                .foregroundStyle(FlowTheme.inkTertiary)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.vertical, 4)
                                .allowsHitTesting(false)
                        }
                    }
            } footer: {
                HStack(alignment: .firstTextBaseline) {
                    Text("What you do, the tools and topics you live in, anything that shapes what you read and write.")
                    Spacer(minLength: 12)
                    Text("\(count) of \(UserAboutContext.maxLength)")
                        .monospacedDigit()
                        .foregroundStyle(count > UserAboutContext.maxLength ? FlowTheme.danger : FlowTheme.inkSecondary)
                }
                .font(.system(size: 11))
                .foregroundStyle(FlowTheme.inkSecondary)
            }
        }
    }
}

/// Words and names kept exactly as written. `isAddingNew` is owned by the page
/// because the button that sets it lives in the page header, not in the
/// list. Leaving the page abandons a half-written entry.
struct DictionaryPage: View {
    @EnvironmentObject var bridge: GizmateSettingsBridge
    @State private var isAddingNew = false

    var body: some View {
        SettingsForm(title: "Dictionary", subtitle: "Words and names Gizmate keeps exactly as written.") {
            SecondaryButton(title: "Add Word") { isAddingNew = true }
        } content: {
            SnippetsList(store: bridge.snippets, kind: .dictionaryTerm, isAddingNew: $isAddingNew)
        }
    }
}

/// Short phrases written out before a rewrite: `DictionaryPage` over the other `SnippetKind`.
struct SnippetsPage: View {
    @EnvironmentObject var bridge: GizmateSettingsBridge
    @State private var isAddingNew = false

    var body: some View {
        SettingsForm(title: "Snippets", subtitle: "Short phrases Gizmate writes out in full before rewriting.") {
            SecondaryButton(title: "Add Snippet") { isAddingNew = true }
        } content: {
            SnippetsList(store: bridge.snippets, kind: .snippet, isAddingNew: $isAddingNew)
        }
    }
}
