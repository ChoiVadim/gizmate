import AppKit
import SwiftUI

/// The apps a style is used in, as their icons, and a "+" to add any installed one.
/// Every icon can be removed (built-ins are suppressed, added ones deleted) with the ✕ it shows when pointed at.
struct AppIconStrip: View {
    @EnvironmentObject var bridge: GizmateSettingsBridge
    let category: AppCategory
    let apps: [AppRef]

    var body: some View {
        // More apps than the row holds scroll; fewer stand at its end, as every control does.
        ViewThatFits(in: .horizontal) {
            icons
            ScrollView(.horizontal, showsIndicators: false) { icons }
        }
    }

    private var icons: some View {
        HStack(spacing: 8) {
            ForEach(apps, id: \.bundleID) { app in
                AppIcon(app: app) { bridge.perform(.removeApp(app.bundleID)) }
            }
            RowIconButton(symbol: "plus", help: "Add an app to \(category.displayName)") { bridge.perform(.addAppToCategory(category)) }
        }
        .padding(.vertical, 2)
        .padding(.trailing, 2)
    }
}

private struct AppIcon: View {
    let app: AppRef
    let onRemove: () -> Void
    @State private var hovering = false

    var body: some View {
        picture
            .frame(width: 28, height: 28)
            .overlay(alignment: .topTrailing) {
                if hovering {
                    Button(action: onRemove) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(.white, Color.black.opacity(0.7))
                    }
                    .plainButton()
                    .offset(x: 4, y: -4)
                    .help("Remove \(app.name)")
                }
            }
            .onHover { hovering = $0 }
            .help(app.name)
            .accessibilityLabel(app.name)
    }

    @ViewBuilder
    private var picture: some View {
        if let icon = AppIconProvider.icon(for: app.bundleID) {
            Image(nsImage: icon).resizable().interpolation(.high).scaledToFit()
        } else {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(FlowTheme.raised)
                .overlay(Text(String(app.name.prefix(1)).uppercased()).font(.system(size: 13, weight: .semibold)).foregroundStyle(FlowTheme.ink))
        }
    }
}

/// Resolves and caches app icons by bundle identifier via NSWorkspace.
enum AppIconProvider {
    private static var cache: [String: NSImage] = [:]

    static func icon(for bundleID: String) -> NSImage? {
        if let cached = cache[bundleID] { return cached }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
        else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        cache[bundleID] = icon
        return icon
    }
}
