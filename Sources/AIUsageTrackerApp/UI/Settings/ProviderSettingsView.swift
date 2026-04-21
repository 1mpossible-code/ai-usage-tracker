import SwiftUI

struct ProviderSettingsView: View {
    @ObservedObject var appState: AppState

    var body: some View {
        Form {
            Section {
                ForEach(ProviderID.allCases) { provider in
                    Button {
                        let enabled = appState.settings.isProviderEnabled(provider)
                        appState.settings.setProvider(provider, enabled: !enabled)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: appState.settings.isProviderEnabled(provider) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(appState.settings.isProviderEnabled(provider) ? Color.accentColor : Color.secondary)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(provider.displayName)
                                    .foregroundStyle(.primary)

                                providerStatusLine(for: provider)
                            }

                            Spacer()

                            if appState.selectedProvider == provider,
                               appState.settings.isProviderEnabled(provider) {
                                Text("Selected")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.vertical, 3)
                }
            } header: {
                Text("Providers")
            } footer: {
                Text("Click a provider to enable or disable it.")
            }

            Section {
                Picker("Summary provider", selection: Binding(
                    get: { appState.selectedProvider ?? appState.settings.orderedEnabledProviders().first ?? .codex },
                    set: { appState.selectProvider($0) }
                )) {
                    ForEach(appState.settings.orderedEnabledProviders(), id: \.self) { provider in
                        Text(provider.displayName).tag(provider)
                    }
                }
                .disabled(appState.settings.orderedEnabledProviders().isEmpty)
            } header: {
                Text("Selected Provider")
            } footer: {
                Text("Used when the selected-provider menu bar mode is active.")
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder
    private func providerStatusLine(for provider: ProviderID) -> some View {
        let snapshot = appState.usageStore.snapshot(for: provider) ?? appState.usageStore.placeholderSnapshot(for: provider)

        if appState.settings.isProviderEnabled(provider) {
            Text(ProviderSnapshotText.summary(for: snapshot))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Text("Disabled")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
