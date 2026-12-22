import SwiftUI

/// A row's shortcut: a press records a new one, and a recorded one can be cleared.
struct ShortcutButton: View {
    /// nil: none yet.
    let key: String?
    let record: () -> Void
    var clear: (() -> Void)?

    var body: some View {
        HStack(spacing: 6) {
            if key != nil, let clear {
                RowIconButton(symbol: "xmark.circle.fill", help: "Clear shortcut", action: clear)
            }
            SecondaryButton(title: key ?? "Add…", minWidth: 72, action: record)
                .help(key == nil ? "Record a shortcut" : "Record a new shortcut")
        }
    }
}

extension View {
    /// A form is tinted with the accent for its switches, and a bordered button takes the same tint: in the front
    /// window every "Change" turned blue. The accent is for the one primary button (DESIGN.md §2).
    func plainTint() -> some View { tint(Color?.none) }
}

/// A macOS push button. Destructive is the system's red, never the primary.
struct SecondaryButton: View {
    let title: String
    var destructive: Bool = false
    /// Set to align a column of buttons (e.g. Help rows) to one width.
    var minWidth: CGFloat?
    let action: () -> Void
    var body: some View {
        Button(role: destructive ? .destructive : nil, action: action) {
            Text(title).frame(minWidth: minWidth.map { max(0, $0 - 20) })
        }
        .buttonStyle(.bordered)
        .controlSize(.regular)
        .plainTint()
        .cursor(.pointingHand)
    }
}

/// An icon that acts on its row, bare until it is pointed at.
struct RowIconButton: View {
    let symbol: String
    /// Its tooltip, and its name for VoiceOver: an icon alone says neither.
    let help: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(hovering ? FlowTheme.ink : FlowTheme.inkSecondary)
                .frame(width: 24, height: 24)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(hovering ? FlowTheme.raised : Color.clear))
                .contentShape(Rectangle())
        }
        .plainButton()
        .onHover { hovering = $0 }
        .help(help)
        .accessibilityLabel(help)
    }
}
