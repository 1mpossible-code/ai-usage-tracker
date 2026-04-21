import SwiftUI

struct ProviderSettingsView: View {
    @ObservedObject var appState: AppState

    var body: some View {
        Form {
            Section("Enabled Providers") {
                ForEach(ProviderID.allCases) { provider in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Toggle(provider.displayName, isOn: bindingForEnabledProvider(provider))

                            Spacer()

                            if appState.selectedProvider == provider {
                                Text("Selected")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.tint)
                            }
                        }

                        providerStatusDetails(for: provider)
                    }
                    .padding(.vertical, 2)
                }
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

            Section {
                Text(appState.settings.providerOrder.map(\.displayName).joined(separator: " → "))
                    .foregroundStyle(.secondary)
            } header: {
                Text("Provider Order")
            } footer: {
                Text("Ordering is persisted now and can be made drag-reorderable later without changing the store model.")
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder
    private func providerStatusDetails(for provider: ProviderID) -> some View {
        let snapshot = appState.usageStore.snapshot(for: provider) ?? appState.usageStore.placeholderSnapshot(for: provider)
        VStack(alignment: .leading, spacing: 4) {
            Text(ProviderSnapshotText.summary(for: snapshot))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if let diagnostic = ProviderSnapshotText.diagnostic(for: snapshot, visibility: .detailed) {
                Text(diagnostic)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func bindingForEnabledProvider(_ provider: ProviderID) -> Binding<Bool> {
        Binding(
            get: { appState.settings.isProviderEnabled(provider) },
            set: { appState.settings.setProvider(provider, enabled: $0) }
        )
    }
}
