import SwiftUI

struct MenuBarSettingsView: View {
    @ObservedObject var appState: AppState

    var body: some View {
        Form {
            Section("Display") {
                Picker("Menu bar mode", selection: binding(
                    get: { appState.settings.menuBarDisplayMode },
                    set: { appState.settings.menuBarDisplayMode = $0 }
                )) {
                    Text("Icon Only").tag(SettingsStore.MenuBarDisplayMode.iconOnly)
                    Text("Icon + Summary").tag(SettingsStore.MenuBarDisplayMode.iconAndSummary)
                    Text("Selected Provider").tag(SettingsStore.MenuBarDisplayMode.selectedProviderOnly)
                    Text("Details on Click").tag(SettingsStore.MenuBarDisplayMode.detailsOnClick)
                }

                Picker("Summary format", selection: binding(
                    get: { appState.settings.summaryFormat },
                    set: { appState.settings.summaryFormat = $0 }
                )) {
                    Text("Lowest Remaining").tag(SettingsStore.SummaryFormat.lowestRemaining)
                    Text("Compact Providers").tag(SettingsStore.SummaryFormat.compactProviders)
                    Text("Selected Provider").tag(SettingsStore.SummaryFormat.selectedProvider)
                }
            }

            Section {
                ForEach(ProviderID.allCases) { provider in
                    Toggle(provider.displayName, isOn: bindingForSummaryProvider(provider))
                        .disabled(!appState.settings.isProviderEnabled(provider))
                }
            } header: {
                Text("Providers in Summary")
            } footer: {
                Text("Only enabled providers can appear in compact summary text.")
            }

            Section("Preview") {
                LabeledContent("Current label") {
                    Text(appState.menuBarLabelText)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }

    private func bindingForSummaryProvider(_ provider: ProviderID) -> Binding<Bool> {
        Binding(
            get: { appState.settings.isProviderShownInSummary(provider) },
            set: { appState.settings.setProvider(provider, shownInSummary: $0) }
        )
    }

    private func binding<Value>(
        get: @escaping @MainActor @Sendable () -> Value,
        set: @escaping @MainActor @Sendable (Value) -> Void
    ) -> Binding<Value> {
        Binding(get: get, set: set)
    }
}
