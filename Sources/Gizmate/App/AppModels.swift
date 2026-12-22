import AppKit
import Foundation
import ServiceManagement

enum InvisibilityState {
    static let defaultsKey = "invisibilityModeEnabled"
    static let firstRunShownKey = "invisibilityModeFirstRunShown"

    static var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: defaultsKey)
    }

    static var currentSharingType: NSWindow.SharingType {
        isEnabled ? .none : .readOnly
    }

    static func apply(to window: NSWindow) {
        window.sharingType = currentSharingType
    }

    @MainActor
    static func applyToAllOpenWindows() {
        let type = currentSharingType
        for window in NSApp.windows {
            window.sharingType = type
        }
    }
}

/// The old `pet` case is gone; a stored `"pet"` no longer parses and falls back
/// to `.floatingBar` in `GizmateApp.selectionDisplayMode` — no migration needed.
enum SelectionDisplayMode: String, CaseIterable {
    case floatingBar
    case off
}

struct TranslationLanguage: Equatable {
    let id: String
    let displayName: String
    let promptName: String

    static let all: [TranslationLanguage] = [
        .init(id: "ru", displayName: "Russian", promptName: "Russian"),
        .init(id: "en", displayName: "English (US)", promptName: "English"),
        .init(id: "ko", displayName: "Korean", promptName: "Korean"),
        .init(id: "ja", displayName: "Japanese", promptName: "Japanese"),
        .init(id: "zh-Hans", displayName: "Chinese Simplified", promptName: "Simplified Chinese"),
        .init(id: "es", displayName: "Spanish", promptName: "Spanish"),
        .init(id: "fr", displayName: "French", promptName: "French"),
        .init(id: "de", displayName: "German", promptName: "German")
    ]

    static let defaultLanguage = all.first { $0.id == "en" } ?? all[0]
    static let defaultDraftLanguage = all.first { $0.id == "en" } ?? defaultLanguage

    static func language(id: String) -> TranslationLanguage {
        all.first { $0.id == id } ?? defaultLanguage
    }
}

/// Launch-at-login via the native ServiceManagement API (macOS 13+). The app
/// bundle registers *itself* as the login item — no separate helper target.
/// Callers MUST gate on `isRunningFromAppBundle`: `SMAppService` is meaningless
/// under `swift run` (no bundle) and the registration would point at the
/// transient `.build` binary.
enum LaunchAtLogin {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ enabled: Bool) {
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled { try SMAppService.mainApp.register() }
            } else {
                if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            }
        } catch {
            NSLog("[Gizmate] Launch-at-login \(enabled ? "register" : "unregister") failed: \(error.localizedDescription)")
        }
    }
}
