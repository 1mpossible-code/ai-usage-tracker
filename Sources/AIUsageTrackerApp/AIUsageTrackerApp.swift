import SwiftUI

@main
struct AIUsageTrackerApp: App {
    @StateObject private var appState = AppState()

    init() {
        let appState = AppState()
        _appState = StateObject(wrappedValue: appState)
        appState.start()
    }

    var body: some Scene {
        MenuBarExtra(isInserted: .constant(true)) {
            MenuBarContentView(
                appState: appState,
                openSettings: {
                    NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
                },
                quitApplication: {
                    NSApplication.shared.terminate(nil)
                }
            )
        } label: {
            menuBarLabel
        }
        .menuBarExtraStyle(.window)

        SettingsScene(appState: appState)

    }

    @ViewBuilder
    private var menuBarLabel: some View {
        if let title = appState.menuBarTitle(), appState.shouldShowMenuBarLabel {
            Label(title, systemImage: "chart.bar.xaxis")
        } else if appState.shouldShowMenuBarLabel {
            Label(appState.statusMessage, systemImage: "chart.bar.xaxis")
        } else {
            Image(systemName: "chart.bar.xaxis")
        }
    }
}
