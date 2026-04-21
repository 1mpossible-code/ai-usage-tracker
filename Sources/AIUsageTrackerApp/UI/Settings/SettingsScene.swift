import SwiftUI

struct SettingsScene: Scene {
    @ObservedObject var appState: AppState

    var body: some Scene {
        Settings {
            SettingsView(appState: appState)
        }
    }
}
