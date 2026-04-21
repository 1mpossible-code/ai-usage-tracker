import AppKit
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
            MenuBarPopoverHost(appState: appState)
        } label: {
            menuBarLabel
                .id(appState.menuBarStatusItemIdentity)
        }
        .menuBarExtraStyle(.window)

        SettingsScene(appState: appState)

    }

    @ViewBuilder
    private var menuBarLabel: some View {
        if let title = appState.menuBarTitle(), appState.shouldShowMenuBarLabel {
            Label(title, systemImage: appState.menuBarStatusItemSymbolName)
        } else if appState.shouldShowMenuBarLabel {
            Label(appState.statusMessage, systemImage: appState.menuBarStatusItemSymbolName)
        } else {
            Image(systemName: appState.menuBarStatusItemSymbolName)
        }
    }
}

/// `MenuBarExtra` content does not reliably receive `showSettingsWindow:` via `sendAction`; use SwiftUI's
/// `openSettings` when available, with an AppKit fallback that activates the app first.
private struct MenuBarPopoverHost: View {
    @ObservedObject var appState: AppState

    var body: some View {
        if #available(macOS 14.0, *) {
            MenuBarPopoverHostMacOS14(appState: appState)
        } else {
            MenuBarContentView(
                appState: appState,
                openSettings: { openSettingsWindowBestEffort() },
                quitApplication: {
                    NSApplication.shared.terminate(nil)
                }
            )
        }
    }
}

@available(macOS 14.0, *)
private struct MenuBarPopoverHostMacOS14: View {
    @ObservedObject var appState: AppState
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        MenuBarContentView(
            appState: appState,
            openSettings: {
                NSApp.activate(ignoringOtherApps: true)
                openSettings()
            },
            quitApplication: {
                NSApplication.shared.terminate(nil)
            }
        )
    }
}

private func openSettingsWindowBestEffort() {
    NSApp.activate(ignoringOtherApps: true)
    DispatchQueue.main.async {
        if NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil) {
            return
        }
        _ = NSApp.sendAction(Selector(("showPreferencesWindow:")), to: nil, from: nil)
    }
}
