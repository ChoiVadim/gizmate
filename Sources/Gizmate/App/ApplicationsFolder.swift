import AppKit

/// Gizmate opened straight from Downloads or the disk image. macOS then runs a read-only copy at a random
/// path (App Translocation), which cannot update itself and cannot open at login, so on launch it offers to
/// move to Applications and starts again from there.
enum ApplicationsFolder {
    static func isMisplaced(_ app: URL, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Bool {
        let path = app.path
        return app.pathExtension == "app"
            && (path.contains("/AppTranslocation/") || path.hasPrefix("/Volumes/")
                || path.hasPrefix(home.appending(path: "Downloads").path + "/"))
    }

    /// Asks, moves and reopens. True when this copy is on its way out and should start nothing.
    @MainActor
    static func offerMove() -> Bool {
        let app = Bundle.main.bundleURL
        guard isMisplaced(app) else { return false }
        let alert = NSAlert()
        alert.messageText = "Move Gizmate to Applications?"
        alert.informativeText = "From here it cannot update itself or open when you log in. It moves and opens again by itself."
        alert.addButton(withTitle: "Move to Applications")
        alert.addButton(withTitle: "Not Now")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return false }
        do {
            try reopen(from: install(app, in: folder()))
            NSApp.terminate(nil)
            return true
        } catch {
            let failed = NSAlert()
            failed.messageText = "Gizmate could not be moved"
            failed.informativeText = "Drag Gizmate to the Applications folder in Finder, then open it from there. (\(error.localizedDescription))"
            failed.runModal()
            return false
        }
    }

    /// /Applications, or the person's own when theirs is not an administrator's account.
    private static func folder() throws -> URL {
        let shared = URL(fileURLWithPath: "/Applications")
        if FileManager.default.isWritableFile(atPath: shared.path) { return shared }
        let own = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Applications")
        try FileManager.default.createDirectory(at: own, withIntermediateDirectories: true)
        return own
    }

    /// Copies `app` into `folder`. A Gizmate already there that is as new is kept; an older one goes to the Trash.
    static func install(_ app: URL, in folder: URL) throws -> URL {
        let manager = FileManager.default, target = folder.appending(path: app.lastPathComponent)
        let new = folder.appending(path: ".\(UUID().uuidString).app")
        if manager.fileExists(atPath: target.path), build(target).compare(build(app), options: .numeric) != .orderedAscending { return target }
        do { try manager.copyItem(at: app, to: new) } catch { try? manager.removeItem(at: new); throw error }
        // The person already said Open to this copy; with the mark still on it macOS would hide it away again.
        let clean = Process()
        clean.executableURL = URL(fileURLWithPath: "/usr/bin/xattr")
        clean.arguments = ["-dr", "com.apple.quarantine", new.path]
        clean.standardError = FileHandle.nullDevice
        try clean.run()
        clean.waitUntilExit()
        if manager.fileExists(atPath: target.path) { try manager.trashItem(at: target, resultingItemURL: nil) }
        try manager.moveItem(at: new, to: target)
        return target
    }

    private static func build(_ app: URL) -> String {
        NSDictionary(contentsOf: app.appending(path: "Contents/Info.plist"))?["CFBundleVersion"] as? String ?? "0"
    }

    /// Opens the moved copy once this one has quit; two at once would both own the menu bar.
    private static func reopen(from app: URL) throws {
        let wait = Process()
        wait.executableURL = URL(fileURLWithPath: "/bin/sh")
        wait.arguments = ["-c", "while kill -0 \(ProcessInfo.processInfo.processIdentifier) 2>/dev/null; do sleep 0.1; done; open \"$0\"", app.path]
        try wait.run()
    }
}
