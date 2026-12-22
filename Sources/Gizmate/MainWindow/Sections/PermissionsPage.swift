import SwiftUI

/// Every macOS permission Gizmate can use, its state, and one button to get it.
/// Statuses refresh while the page is open, so a grant made in System Settings
/// shows up without a reload.
struct PermissionsPage: View {
    @State private var statuses: [MacPermission: MacPermission.Status] = [:]
    private let poll = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    var body: some View {
        SettingsForm(title: "Permissions", subtitle: "What Gizmate and your tools can reach. Nothing is asked for until a tool needs it.") {
            Section {
                ForEach(MacPermission.allCases) { row($0) }
            }
        }
        .task { await refresh() }
        .onReceive(poll) { _ in Task { await refresh() } }
    }

    /// Allowed needs nothing more, so it is a word and its "…"; anything else has the one button that gets it.
    private func row(_ permission: MacPermission) -> some View {
        let status = statuses[permission] ?? .unknown
        return HStack(spacing: 10) {
            Image(systemName: permission.symbol)
                .font(.system(size: 15))
                .foregroundStyle(FlowTheme.accent)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(permission.title)
                Text(permission.detail).font(.system(size: 11)).foregroundStyle(FlowTheme.inkSecondary)
            }
            Spacer(minLength: 12)
            if status == .granted {
                Text("Allowed").foregroundStyle(FlowTheme.inkSecondary)
                MoreMenu(title: permission.title) {
                    Button("Open System Settings…") { permission.openSettings() }
                }
            } else {
                SecondaryButton(title: buttonTitle(permission, status)) {
                    Task {
                        if status == .notRequested || permission == .automation && status == .unknown {
                            await permission.request()
                        } else {
                            permission.openSettings()
                        }
                        await refresh()
                    }
                }
            }
        }
    }

    private func buttonTitle(_ permission: MacPermission, _ status: MacPermission.Status) -> String {
        switch status {
        case .notRequested: return "Allow…"
        case .unknown where permission == .automation: return "Allow…"
        default: return permission.guide == nil ? "Open System Settings…" : "Allow…"
        }
    }

    private func refresh() async {
        var next: [MacPermission: MacPermission.Status] = [:]
        for permission in MacPermission.allCases { next[permission] = await permission.status() }
        if next != statuses { statuses = next }
    }
}
