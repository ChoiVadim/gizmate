import Foundation

/// `~/Library/Application Support/Gizmate/`: keys, sign-ins, note pictures and the caches Gizmate
/// keeps for itself. The person's tools are not here, they are in `~/Gizmos` (`WebGizmos.root`).
enum GizmatePaths {
    /// The app's support directory, created on first access. The one place it is
    /// named: `KeychainStore.storageDirectory` reads back through here so API
    /// keys cannot end up in a different folder than the gizmos.
    static let root: URL = {
        let appSupport = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first!
        if let configured = developmentSetting(environmentKey: "GIZMATE_DATA_ROOT", infoKey: "GizmateDevelopmentDataRoot") {
            do {
                let dir = try developmentRoot(configured)
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                return dir
            } catch {
                // An invalid isolated launch must never fall through to the
                // real user's data directory and mutate it during a test.
                fatalError("GIZMATE_DATA_ROOT must be an absolute, writable directory other than the filesystem root.")
            }
        }
        let dir = appSupport.appending(path: "Gizmate", directoryHint: .isDirectory)
        if !FileManager.default.fileExists(atPath: dir.path) {
            seed(dir, from: appSupport.appending(path: "Nugumi", directoryHint: .isDirectory))
        }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    /// Explicit developer isolation, also used by packaged acceptance runs.
    /// Does not expand variables, seed legacy data or change user defaults.
    static func developmentRoot(_ path: String) throws -> URL {
        guard path.hasPrefix("/"), !path.contains("\0") else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        var components: [Substring] = []
        for component in path.split(separator: "/") {
            if component == ".." { if !components.isEmpty { components.removeLast() } }
            else if component != "." { components.append(component) }
        }
        guard !components.isEmpty else { throw CocoaError(.fileWriteInvalidFileName) }
        let url = URL(fileURLWithPath: "/" + components.joined(separator: "/"), isDirectory: true).standardizedFileURL
        guard url.path != "/" else { throw CocoaError(.fileWriteInvalidFileName) }
        return url
    }

    /// Preview bundles keep their isolation when Finder launches them without
    /// an environment. Production builds only honor the explicit environment.
    static func developmentSetting(
        environmentKey: String,
        infoKey: String,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        infoDictionary: [String: Any] = Bundle.main.infoDictionary ?? [:]
    ) -> String? {
        if let value = environment[environmentKey] { return value }
        #if DEBUG
        guard let value = infoDictionary[infoKey] else { return nil }
        guard let path = value as? String else {
            fatalError("Development directory settings must be absolute path strings.")
        }
        return path
        #else
        return nil
        #endif
    }

    static var isIsolated: Bool {
        developmentSetting(environmentKey: "GIZMATE_DATA_ROOT", infoKey: "GizmateDevelopmentDataRoot") != nil
    }

    /// Regenerable on demand, and large: uv's pinned binary, its managed
    /// interpreters, its package cache, and two run-scratch directories. Together
    /// they are most of the folder's bytes and none of its value.
    static let regenerable: Set<String> = [
        "bin", "python", "cache", "ToolWorkerGate",
        // Left behind by the Node sidecar and its chat, both removed on
        // 2026-09-16. An older install still has them; nothing reads them.
        "ToolAgentRuns", "AgentCore",
    ]

    /// Gizmate installs *beside* an existing Nugumi rather than over it, which
    /// means a different bundle ID and therefore its own support directory. A
    /// beta user should not have to re-enter API keys or rebuild gizmos to get
    /// that, so the first launch copies across what is not regenerable. A copy,
    /// not a move: the Nugumi still on their Mac has to keep working.
    static func seed(_ dir: URL, from legacy: URL) {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(
            at: legacy, includingPropertiesForKeys: nil
        ) else { return }
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        for entry in entries where !regenerable.contains(entry.lastPathComponent) {
            try? fm.copyItem(at: entry, to: dir.appending(path: entry.lastPathComponent))
        }
    }

    /// Pictures attached to notes, one JPEG (plus its thumbnail) per attachment.
    /// Files rather than bytes in the notes plist: that plist is rewritten whole
    /// on every keystroke.
    static var noteImages: URL {
        ensure(root.appending(path: "note-images", directoryHint: .isDirectory))
    }

    private static func ensure(_ url: URL) -> URL {
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
