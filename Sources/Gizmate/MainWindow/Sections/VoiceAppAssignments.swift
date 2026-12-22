import AppKit
import SwiftUI

/// Horizontal strip of circular app icons for a Style category, with a trailing
/// "+" to assign any installed app. Every icon can be removed (built-ins are
/// suppressed, user-added ones deleted) via its ✕ overlay.
struct AppIconStrip: View {
    @EnvironmentObject var bridge: GizmateSettingsBridge
    let category: AppCategory
    let apps: [AppRef]

    private let diameter: CGFloat = 52   // container circle
    private let iconSize: CGFloat = 34   // app logo centered inside it
    private let overlap: CGFloat = 15    // how far each circle laps the next

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: -overlap) {
                ForEach(Array(apps.enumerated()), id: \.element.bundleID) { index, app in
                    AppIconBubble(app: app, diameter: diameter, iconSize: iconSize) {
                        bridge.perform(.removeApp(app.bundleID))
                    }
                    // Leading icons sit on top so each laps over the one to its
                    // right — and every ✕ stays clickable above its neighbour.
                    .zIndex(Double(apps.count - index))
                }
                Button {
                    bridge.perform(.addAppToCategory(category))
                } label: {
                    ZStack {
                        CircleDisc()
                        Image(systemName: "plus")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(FlowTheme.inkSecondary)
                    }
                    .frame(width: diameter, height: diameter)
                }
                .plainButton()
                .help("Add an app to \(category.displayName)")
            }
            .padding(.vertical, 4)
            .padding(.trailing, 2)
        }
    }
}

private struct AppIconBubble: View {
    let app: AppRef
    let diameter: CGFloat
    let iconSize: CGFloat
    let onRemove: () -> Void
    @State private var hovering = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            ZStack {
                CircleDisc()
                appIcon
                    .frame(width: iconSize, height: iconSize)
            }
            .frame(width: diameter, height: diameter)

            if hovering {
                Button(action: onRemove) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.white, Color.black.opacity(0.6))
                }
                .plainButton()
                .offset(x: 4, y: -4)
            }
        }
        .frame(width: diameter, height: diameter)
        .onHover { hovering = $0 }
        .help(app.name)
    }

    @ViewBuilder
    private var appIcon: some View {
        if let icon = AppIconProvider.icon(for: app.bundleID) {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: iconSize * 0.23, style: .continuous)
                    .fill(FlowTheme.accentSoft)
                Text(String(app.name.prefix(1)).uppercased())
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(FlowTheme.ink)
            }
        }
    }
}

/// The round container behind each app icon. It carries its own `.menu`
/// vibrancy (the raw material, without the card's black-0.26 darkening), so it
/// renders a touch lighter than the card — reading as a raised disc — and, being
/// opaque to in-window content, fully occludes the ring of any circle it laps
/// over instead of letting it bleed through. Tracks the wallpaper like the card.
private struct CircleDisc: View {
    var body: some View {
        VisualEffectBackground(material: .menu)
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(FlowTheme.hairline, lineWidth: 1))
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
