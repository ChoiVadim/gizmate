import AppKit
import Foundation

extension GizmateApp {
    @objc func toggleInvisibilityMode() {
        let now = !invisibilityModeEnabled
        invisibilityModeEnabled = now
        statusItem?.isVisible = !now
        InvisibilityState.applyToAllOpenWindows()
        if now && !UserDefaults.standard.bool(forKey: InvisibilityState.firstRunShownKey) {
            showInvisibilityFirstRunDialog()
            UserDefaults.standard.set(true, forKey: InvisibilityState.firstRunShownKey)
        }
    }

    private func showInvisibilityFirstRunDialog() {
        let chord = shortcut(for: .toggleInvisibility).displayString
        NSApp.activate(ignoringOtherApps: true)
        Task {
            _ = await GizmateAlertController(
                title: "Invisibility mode is on",
                message: "Gizmate is now hidden from screenshots and screen sharing, and the menu-bar icon is gone. Press \(chord) anywhere to bring it back.",
                primaryButtonTitle: "Got it"
            ).present()
        }
    }

    /// Flips the writing (draft) language with the configured alternate, swapping
    /// the two so the pair {writing language, alternate} is preserved each toggle.
    @objc func toggleWritingLanguageAction() {
        let previous = draftTargetLanguage
        let next = writingToggleAlternate
        draftTargetLanguage = next
        writingToggleAlternate = previous
        mainWindowController?.bridge.refreshFromHost()
        ToastHUD.shared.show(text: "Writing in \(next.displayName)")
    }

    /// On the speech model picked in Settings › Dictation (`SpeechSource`): only OpenAI's needs the key.
    @MainActor
    func toggleDictation() {
        dictationController.toggle(apiKey: SpeechSource.current == .openAI ? KeychainStore.apiKey(for: .openAI) : nil)
    }

    /// The same mic, collected into a string instead of typed into the front
    /// app: a `.dictation` gizmo's one input. nil when nothing was said, or when
    /// a model or the mic permission is missing — the controller's own alerts
    /// have already explained which.
    @MainActor
    func dictateToolInput() async -> String? {
        await dictationController.dictate(apiKey: SpeechSource.current == .openAI ? KeychainStore.apiKey(for: .openAI) : nil)
    }

    /// Only before macOS 26, which has models of its own, or in a language those lack.
    @MainActor
    func offerSpeechModel() async {
        let answer = await GizmateAlertController(
            title: "Dictate needs a speech model",
            message: "Download a free one that runs on this Mac, or use an OpenAI key. You choose it once.",
            primaryButtonTitle: "Choose Model…", secondaryButtonTitle: "Not Now"
        ).present()
        if answer == .alertFirstButtonReturn { presentMainWindow(section: .dictation) }
    }

    /// Live runs on OpenAI's voice models: with no key the key window opens right there, saying
    /// so, and the feature goes on once one is saved.
    @MainActor
    func askOpenAIKey(for feature: String) async -> String? {
        if let key = KeychainStore.apiKey(for: .openAI), !key.isEmpty { return key }
        isCloudSignInActive = true
        let outcome = await CloudAPIKeyAlert.present(provider: .openAI, reason: "\(feature) runs on OpenAI's voice models, paid per use. ")
        isCloudSignInActive = false
        if case .cancelled = outcome { return nil }
        bootstrap.refresh()
        connected(.openAI, first: true)
        mainWindowController?.bridge.refreshFromHost()
        return KeychainStore.apiKey(for: .openAI)
    }

    @MainActor
    func presentMicrophonePermissionAlert() {
        NSApp.activate(ignoringOtherApps: true)
        Task {
            let response = await GizmateAlertController(
                title: "Microphone access needed",
                message: "Dictate and Live listen to your microphone. Allow access under System Settings → Privacy & Security → Microphone, then start again.",
                primaryButtonTitle: "Open Settings",
                secondaryButtonTitle: "Cancel"
            ).present()
            guard response == .alertFirstButtonReturn else { return }
            let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!
            NSWorkspace.shared.open(url)
        }
    }
}
