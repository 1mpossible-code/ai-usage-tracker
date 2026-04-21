import SwiftUI

struct SettingsView: View {
    @ObservedObject var appState: AppState

    var body: some View {
        TabView {
            GeneralSettingsView(appState: appState)
                .tabItem {
                    Label("General", systemImage: "gearshape")
                }

            MenuBarSettingsView(appState: appState)
                .tabItem {
                    Label("Menu Bar", systemImage: "menubar.rectangle")
                }

            ProviderSettingsView(appState: appState)
                .tabItem {
                    Label("Providers", systemImage: "person.crop.circle.badge.checkmark")
                }

            AdvancedSettingsView(appState: appState)
                .tabItem {
                    Label("Advanced", systemImage: "wrench.and.screwdriver")
                }
        }
        .frame(minWidth: 560, minHeight: 420)
    }
}
