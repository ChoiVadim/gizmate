import AppKit
import Foundation

extension GizmateApp {

    /// Returns at once; the card waits for its OK on its own.
    @MainActor
    func presentErrorAlert(_ message: String, title: String) {
        NSApp.activate(ignoringOtherApps: true)
        Task {
            _ = await GizmateAlertController(
                title: title,
                message: message,
                primaryButtonTitle: "OK"
            ).present()
        }
    }

    /// Takes the screen area a `.screenshot` or `.screenshotText` tool runs on.
    ///
    /// Same drag as screen reading. When it reads text it also hides Gizmate's
    /// own windows, whose labels would end up in what Vision reads. Vision runs only
    /// when the tool actually asked for text — a tool that wants the PNG should
    /// not pay for recognition it will never look at.
    @MainActor
    func captureToolScreenshot(readingText: Bool) async throws -> ToolScreenshot {
        // Only a capture read for text hides Gizmate: a picture taken for the
        // person shows what was on their screen, Gizmate included. Hiding it
        // there too made the Screenshot gizmo leave Gizmate out of every shot
        // with Invisible off; Invisible already keeps it out of any capture.
        if readingText { Self.hideAppWindowsFromScreenCapture() }
        let imageURL: URL
        do {
            imageURL = try await ScreenshotCapture.captureInteractiveArea()
        } catch {
            if readingText { Self.restoreAppWindowSharing() }
            throw error
        }
        if readingText { Self.restoreAppWindowSharing() }

        guard readingText else {
            return ToolScreenshot(imageURL: imageURL, text: "")
        }
        do {
            let text = try await ImageTextRecognizer.recognizeText(in: imageURL)
            return ToolScreenshot(
                imageURL: imageURL,
                text: text.trimmingCharacters(in: .whitespacesAndNewlines)
            )
        } catch {
            try? FileManager.default.removeItem(at: imageURL)
            throw error
        }
    }

    /// Gizmate's own windows stay out of the person's captures: their labels
    /// would end up in the picture and in whatever is read out of it.
    ///
    /// Counted, because captures overlap: a second one used to snapshot the
    /// windows the first had already hidden and then "restore" them to hidden,
    /// so every Gizmate window stayed out of every screenshot (the person's
    /// own included) until the app quit, as if Invisible were on. The first
    /// capture takes the snapshot and the last one to finish puts it back.
    @MainActor
    static func hideAppWindowsFromScreenCapture() {
        CaptureHiding.begin()
    }

    @MainActor
    static func restoreAppWindowSharing() {
        CaptureHiding.end()
    }
}

@MainActor
enum CaptureHiding {
    private static var depth = 0
    private static var saved: [(window: NSWindow, sharingType: NSWindow.SharingType)] = []

    static func begin(windows: [NSWindow]? = nil) {
        depth += 1
        guard depth == 1 else { return }
        let windows = windows ?? NSApp.windows
        saved = windows.map { ($0, $0.sharingType) }
        windows.forEach { $0.sharingType = .none }
    }

    static func end() {
        guard depth > 0 else { return }
        depth -= 1
        guard depth == 0 else { return }
        saved.forEach { $0.window.sharingType = $0.sharingType }
        saved = []
    }
}
