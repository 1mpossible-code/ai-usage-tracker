import SwiftUI

struct ProviderSettingsView: View {
    @ObservedObject var appState: AppState

    var body: some View {
        Form {
            Section {
                Text("Enabled turns a provider on in the app. In Summary lets that enabled provider appear in shared menu bar summaries.")
                    .foregroundStyle(.secondary)
            } header: {
                Text("How Provider Access Works")
            }

            Section {
                ForEach(ProviderID.allCases) { provider in
                    providerCard(for: provider)
                        .padding(.vertical, 4)
                }
            } header: {
                Text("Providers")
            } footer: {
                Text("Turn on a provider to refresh it and use provider-specific views or selected-provider menu bar modes. Shared summaries only use providers whose In Summary toggle is on.")
            }

            Section {
                Picker("Selected provider", selection: Binding(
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
                Text("Used when the menu bar is set to Selected Provider. This stays separate from which providers participate in shared summaries.")
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder
    private func providerCard(for provider: ProviderID) -> some View {
        let isEnabled = appState.settings.isProviderEnabled(provider)

        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(provider.displayName)
                            .font(.headline)

                        if appState.selectedProvider == provider, isEnabled {
                            Text("Selected")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Text(providerAvailabilityText(for: provider))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 16)

                Toggle("Enabled", isOn: bindingForEnabledProvider(provider))
                    .labelsHidden()
                    .help("Enable or disable \(provider.displayName) throughout the app.")
            }

            providerStatusLine(for: provider)

            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow {
                    settingsLabel("In App")

                    Toggle(isOn: bindingForEnabledProvider(provider)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Enabled")
                            Text(useInAppDetailText(for: provider))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .toggleStyle(.switch)
                }

                GridRow {
                    settingsLabel("Menu Bar")

                    Toggle(isOn: bindingForSummaryProvider(provider)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("In Summary")
                            Text(summaryParticipationText(for: provider))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .toggleStyle(.switch)
                    .help("Include this enabled provider in shared menu bar summaries.")
                    .disabled(!isEnabled)
                }

                providerDisplayControls(for: provider)
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func providerDisplayControls(for provider: ProviderID) -> some View {
        switch provider {
        case .copilot:
            GridRow {
                settingsLabel("Display as")

                Picker("Display as", selection: bindingForCopilotDisplayFormat()) {
                    Text("Fraction").tag(SettingsStore.CopilotDisplayFormat.fraction)
                    Text("Percent").tag(SettingsStore.CopilotDisplayFormat.percentage)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .help("Choose how Copilot usage appears in summaries.")
            }
        case .codex:
            GridRow {
                settingsLabel("Summary metric")

                Picker("Summary metric", selection: bindingForCodexSummaryMetric()) {
                    Text("5h").tag(SettingsStore.CodexSummaryMetric.fiveHour)
                    Text("Week").tag(SettingsStore.CodexSummaryMetric.weekly)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .help("Choose which Codex limit to emphasize in summaries.")
            }
        case .cursor:
            GridRow {
                settingsLabel("Summary metric")

                Picker("Summary metric", selection: bindingForCursorSummaryMetric()) {
                    Text("Total").tag(SettingsStore.CursorSummaryMetric.total)
                    Text("Auto").tag(SettingsStore.CursorSummaryMetric.auto)
                    Text("API").tag(SettingsStore.CursorSummaryMetric.api)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .help("Choose which Cursor limit to emphasize in summaries.")
            }
        }
    }

    private func settingsLabel(_ title: String) -> some View {
        Text(title)
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(minWidth: 84, idealWidth: 96, maxWidth: 110, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func providerAvailabilityText(for provider: ProviderID) -> String {
        appState.settings.isProviderEnabled(provider)
            ? "Active for refreshes, provider views, and selected-provider menu bar displays."
            : "Off everywhere until enabled."
    }

    private func useInAppDetailText(for provider: ProviderID) -> String {
        appState.settings.isProviderEnabled(provider)
            ? "This provider can refresh and be used anywhere the app supports it."
            : "Turn this on to make the provider available in the app."
    }

    @ViewBuilder
    private func providerStatusLine(for provider: ProviderID) -> some View {
        let snapshot = appState.usageStore.snapshot(for: provider) ?? appState.usageStore.placeholderSnapshot(for: provider)
        let presentation = UsageSnapshotPresentation(snapshot: snapshot, settings: appState.settings)
        let summary = presentation.summaryLine()

        VStack(alignment: .leading, spacing: 2) {
            Text(summary.title)
                .font(.caption)
                .foregroundStyle(presentation.statusColor())
                .fixedSize(horizontal: false, vertical: true)

            if let subtitle = summary.subtitle,
               !subtitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func summaryParticipationText(for provider: ProviderID) -> String {
        guard appState.settings.isProviderEnabled(provider) else {
            return "Available after the provider is enabled."
        }

        return appState.settings.isProviderShownInSummary(provider)
            ? "This provider may appear in shared menu bar summaries when the chosen summary format supports multiple providers."
            : "The provider stays enabled in the app, but shared menu bar summaries leave it out."
    }

    private func bindingForEnabledProvider(_ provider: ProviderID) -> Binding<Bool> {
        Binding(
            get: { appState.settings.isProviderEnabled(provider) },
            set: { appState.settings.setProvider(provider, enabled: $0) }
        )
    }

    private func bindingForSummaryProvider(_ provider: ProviderID) -> Binding<Bool> {
        Binding(
            get: { appState.settings.isProviderShownInSummary(provider) },
            set: { appState.settings.setProvider(provider, shownInSummary: $0) }
        )
    }

    private func bindingForCopilotDisplayFormat() -> Binding<SettingsStore.CopilotDisplayFormat> {
        Binding(
            get: { appState.settings.copilotDisplayFormat },
            set: { appState.settings.copilotDisplayFormat = $0 }
        )
    }

    private func bindingForCodexSummaryMetric() -> Binding<SettingsStore.CodexSummaryMetric> {
        Binding(
            get: { appState.settings.codexSummaryMetric },
            set: { appState.settings.codexSummaryMetric = $0 }
        )
    }

    private func bindingForCursorSummaryMetric() -> Binding<SettingsStore.CursorSummaryMetric> {
        Binding(
            get: { appState.settings.cursorSummaryMetric },
            set: { appState.settings.cursorSummaryMetric = $0 }
        )
    }
}
