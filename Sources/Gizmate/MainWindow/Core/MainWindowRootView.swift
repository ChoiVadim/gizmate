import AppKit
import SwiftUI

// MARK: - Root view

struct MainWindowRootView: View {
    @EnvironmentObject var bridge: GizmateSettingsBridge

    var body: some View {
        HStack(spacing: 0) {
            // Narrower than it was, and it does not collapse. Six short labels
            // never filled 256pt, and a sidebar this small buys the content
            // more by simply being smaller than a toggle could buy it by going
            // away — a control to hide six rows costs a decision every time you
            // look at it, to reclaim less width than trimming did for free.
            SidebarView()
                .frame(width: 212)
                .frame(maxHeight: .infinity)
            DetailRouter(section: bridge.section)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay {
            if let scope = bridge.modelPickerScope {
                ModelPickerOverlay(
                    scope: scope,
                    onDismiss: { MainWindow.closePanel { bridge.modelPickerScope = nil } },
                    onChoose: { id in
                        MainWindow.closePanel { bridge.modelPickerScope = nil }
                        bridge.perform(.chooseModel(id, scope))
                    }
                )
            }
        }
    }
}
