import AppKit
import SwiftUI
import XCTest
@testable import Gizmate

/// Draws every page of the main window into PNGs, with sample settings and no window on screen:
/// `mkdir /tmp/gizmate-pages` on the Mac that runs the tests turns it on.
@MainActor
final class MainWindowPagesTests: XCTestCase {
    private let folder = URL(fileURLWithPath: "/tmp/gizmate-pages")

    func testDrawEveryPage() async throws {
        guard FileManager.default.fileExists(atPath: folder.path) else { throw XCTSkip("no /tmp/gizmate-pages") }
        WebGizmos.shared.readOnly()
        let host = SampleHost()
        let bridge = GizmateSettingsBridge(host: host)
        for section in MainWindowSection.allCases {
            bridge.section = section
            try await draw(MainWindowRootView().environmentObject(bridge), section.rawValue)
        }
        bridge.section = .tools
        for kind in ToolsPage.Kind.allCases {
            let page = HStack(spacing: 0) { SidebarView().frame(width: 212); ToolsPage(kind: kind) }
            try await draw(page.environmentObject(bridge), "tools-\(kind.rawValue)")
        }
        bridge.section = .models
        try await draw(MainWindowRootView().environmentObject(bridge), "models-whole", height: 1440)
        bridge.modelPickerScope = .fast
        try await draw(MainWindowRootView().environmentObject(bridge), "model-picker")
        let ring = WebGizmos.shared.gizmos.values.filter(\.onRing).sorted { $0.name < $1.name }
        try await draw(RingPickerPanel(current: .empty, gizmos: ring, onRing: [], onClose: {}, onPick: { _ in }), "ring-picker")
        try await draw(RingFolderPanel(name: "Capture", icon: "camera", items: Array(ring.prefix(3).map(\.id)) + ["*"], gizmos: ring,
                                       onRemove: {}, onClose: {}, onSave: { _ in }), "ring-folder")
        try await draw(ToolSheet(id: "clipboard", close: {}).environmentObject(bridge), "tool-sheet")
    }

    private func draw(_ view: some View, _ name: String, height: CGFloat = 720) async throws {
        let size = NSSize(width: 1000, height: height)
        let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -9000, y: -9000), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        // The window's sidebar material over a dark desktop, near enough.
        let hosting = NSHostingView(rootView: view.frame(width: size.width, height: size.height).background(Color(white: 0.2)))
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(500))
        let rep = try XCTUnwrap(hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds))
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: folder.appending(path: "\(name).png"))
    }
}

@MainActor
private final class SampleHost: SettingsHost {
    let snippets: SnippetsStore, notes: NotesStore
    init() {
        let defaults = UserDefaults(suiteName: "gizmate-pages")!
        defaults.removePersistentDomain(forName: "gizmate-pages")
        snippets = SnippetsStore(defaults: defaults)
        notes = NotesStore(defaults: defaults)
        for (kind, trigger, value) in [(SnippetKind.snippet, "omw", "On my way, ten minutes"), (.snippet, "addr", "12 Maple Street"),
                                       (.dictionaryTerm, "Gizmate", ""), (.dictionaryTerm, "Seongsu", "")] {
            snippets.update(snippets.add(kind: kind).id, trigger: trigger, value: value)
        }
    }

    func makeSettingsSnapshot() -> SettingsSnapshot {
        SettingsSnapshot(
            targetLanguage: .all[1], draftTargetLanguage: .all[2], writingToggleAlternate: .all[1], selectionDisplayMode: .floatingBar,
            invisibilityEnabled: false, launchAtLogin: true, writingStyles: [:], textModelID: ModelPlan.automatic,
            askGizmateModelID: ModelPlan.automatic, textThinkingLevel: .low, askGizmateThinkingLevel: .high, shortcuts: [:],
            gizmoShortcuts: ["clipboard": GlobalShortcutAction.saveNote.defaultShortcut],
            appsByCategory: [.personalMessages: [AppRef(bundleID: "com.apple.MobileSMS", name: "Messages", isBuiltIn: true),
                                                 AppRef(bundleID: "com.apple.FaceTime", name: "FaceTime", isBuiltIn: true)],
                             .email: [AppRef(bundleID: "com.apple.mail", name: "Mail", isBuiltIn: true)]],
            aboutYou: "I design posters and write about trains.")
    }
    func performSettingsIntent(_ intent: SettingsIntent) {}
    func presentMainWindow(section: MainWindowSection?) {}
    func cloudProviderHasCredentials(_ provider: CloudProvider) -> Bool { [.openAICodex, .openAI].contains(provider) }
    func runCloudTest(for provider: CloudProvider) async -> CloudTestResult { .info("Sample") }
    func modelSteps(for scope: ModelUseScope, images: Bool) -> [ModelStep] {
        let models = LLMModel.all
        return zip(models.prefix(4), [nil, nil, "Signed out", "Not installed"] as [String?]).enumerated().map {
            ModelStep(model: $1.0, picked: false, blocker: $1.1, from: $0 == 0 ? "ChatGPT subscription" : "Backup")
        }
    }
    func modelBlocker(_ model: LLMModel, images: Bool) -> String? { nil }
    func modelUnavailable(_ model: LLMModel, images: Bool) -> String? { nil }
    func providerUnavailable(_ provider: CloudProvider) -> String? { cloudProviderHasCredentials(provider) ? nil : provider.usesOAuth ? "Not signed in" : "No key" }
    func tryModels(_ scope: ModelUseScope, pretendFirstFails: Bool) async -> (attempts: [ModelAttempt], error: String?) { ([], nil) }
    var bootstrapState: BootstrapState { BootstrapState(ollamaInstalled: .ok, serverRunning: .ok, ollamaSignedIn: .needsAction("")) }
    func refreshBootstrap() {}
    let ollamaModels: [OllamaModelOption] = []
    let appVersionString = "0.4.4", isAppBundle = true
    let availableUpdateVersion: String? = nil
    func installAvailableUpdate() {}
}
