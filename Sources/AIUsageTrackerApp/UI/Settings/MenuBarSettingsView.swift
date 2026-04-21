import SwiftUI

struct MenuBarSettingsView: View {
    @ObservedObject var appState: AppState

    var body: some View {
        Form {
            Section {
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
            } header: {
                Text("Display")
            } footer: {
                Text("Menu bar mode decides when text appears. Summary format decides how visible summary text is composed.")
            }

            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text(summaryScopeDescription)
                        .foregroundStyle(.secondary)

                    if !appState.settings.orderedEnabledProviders().isEmpty {
                        Text(enabledVsSummaryDescription)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Summary Scope")
            } footer: {
                Text("Provider access and summary participation are configured together in the Providers tab so you can compare both choices side by side.")
            }

            Section("Preview") {
                LabeledContent("Current label") {
                    Text(appState.menuBarLabelText)
                        .foregroundStyle(.secondary)
                }

                if appState.settings.summaryFormat == .compactProviders {
                    Text("Compact Providers keeps labels short with provider abbreviations and primary values, for example: Cdx 95 · Cur 72 or Cdx 95 · GHC 12/50.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var summaryScopeDescription: String {
        let summaryProviders = appState.settings.orderedSummaryProviders()

        guard !summaryProviders.isEmpty else {
            return "No providers are currently included in shared menu bar summaries. Add them in the Providers tab."
        }

        let names = summaryProviders.map(\.displayName).joined(separator: ", ")
        return "Shared menu bar summaries currently include: \(names)."
    }

    private var enabledVsSummaryDescription: String {
        let enabledNames = appState.settings.orderedEnabledProviders().map(\.displayName)
        let summaryNames = Set(appState.settings.orderedSummaryProviders())
        let appOnlyNames = appState.settings.orderedEnabledProviders()
            .filter { !summaryNames.contains($0) }
            .map(\.displayName)

        if appOnlyNames.isEmpty {
            return "All enabled providers are also eligible for shared menu bar summaries."
        }

        return "Enabled in app: \(enabledNames.joined(separator: ", ")). Summary-only scope excludes: \(appOnlyNames.joined(separator: ", "))."
    }

    private func binding<Value>(
        get: @escaping @MainActor @Sendable () -> Value,
        set: @escaping @MainActor @Sendable (Value) -> Void
    ) -> Binding<Value> {
        Binding(get: get, set: set)
    }
}
