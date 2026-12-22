import AppKit
import Foundation

/// Putting text or a picture where the person's selection was: `gizmate.paste`.
extension GizmateApp {

    /// A picture in place of the selection, the same way: on the pasteboard
    /// as the items given, ⌘V into the source app, the person's clipboard back.
    @MainActor
    func replaceCurrentSelection(with items: [(Data, NSPasteboard.PasteboardType)]) {
        replaceCurrentSelection(paste: { PasteboardTextInserter.replaceCurrentSelection(withItems: items) })
    }

    @MainActor
    private func replaceCurrentSelection(paste: @escaping @MainActor () -> Void) {
        let sourcePID = lastReplacementSourcePID
        lastReplacementSourcePID = nil

        let performPaste = paste

        if let pid = sourcePID, let runningApp = NSRunningApplication(processIdentifier: pid) {
            // Always reactivate source — even if frontmost == source — because
            // some apps (notably Electron-based ones) drop their text view's
            // selection when their window briefly resigned key while the panel
            // was up.
            runningApp.activate()
            // An edge panel never activates Gizmate, so the app in front stays active and that call changes
            // nothing: the panel pressed keeps the keyboard, and ⌘V lands in it (macOS 27).
            (NSApp.keyWindow as? EdgeDockPanel)?.giveKeyboardBack()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                MainActor.assumeIsolated { performPaste() }
            }
        } else {
            performPaste()
        }
    }

}
