import SwiftUI

struct GeneralSettingsView: View {
    @ObservedObject var appState: AppState

    var body: some View {
        Form {
            Section {
                Toggle("Launch at login", isOn: binding(
                    get: { appState.settings.launchAtLogin },
                    set: { appState.settings.launchAtLogin = $0 }
                ))

                Toggle("Notifications", isOn: binding(
                    get: { appState.settings.notificationsEnabled },
                    set: { appState.settings.notificationsEnabled = $0 }
                ))
            } header: {
                Text("App Behavior")
            } footer: {
                Text("These shell preferences are persisted in UserDefaults through the shared settings store.")
            }

            Section("Refresh Interval") {
                Picker("Refresh cadence", selection: binding(
                    get: { appState.settings.refreshInterval },
                    set: { appState.settings.refreshInterval = $0 }
                )) {
                    Text("5 minutes").tag(TimeInterval(300))
                    Text("15 minutes").tag(TimeInterval(900))
                    Text("30 minutes").tag(TimeInterval(1_800))
                    Text("1 hour").tag(TimeInterval(3_600))
                }
                .pickerStyle(.radioGroup)
            }
        }
        .formStyle(.grouped)
    }

    private func binding<Value>(
        get: @escaping @MainActor @Sendable () -> Value,
        set: @escaping @MainActor @Sendable (Value) -> Void
    ) -> Binding<Value> {
        Binding(get: get, set: set)
    }
}
