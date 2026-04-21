import SwiftUI

struct AdvancedSettingsView: View {
    @ObservedObject var appState: AppState

    var body: some View {
        Form {
            Section("Diagnostics") {
                Toggle("Enable debug logging", isOn: binding(
                    get: { appState.settings.debugLoggingEnabled },
                    set: { appState.settings.debugLoggingEnabled = $0 }
                ))

                LabeledContent("Data source") {
                    Text(appState.dataSourceDescription)
                }

                if appState.hasLiveProviders && appState.usesMockData {
                    Text("Codex refreshes from the local Codex CLI and auth state. Cursor and Copilot still use mock snapshots until their live integrations are implemented.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                LabeledContent("Status") {
                    Text(appState.statusMessage)
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                ForEach(appState.providerSnapshots) { snapshot in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(snapshot.provider.displayName)
                                .font(.subheadline.weight(.semibold))

                            Spacer(minLength: 12)

                            Text(statusText(for: snapshot))
                                .font(.caption.weight(.medium))
                                .foregroundStyle(statusColor(for: snapshot))
                        }

                        Text(ProviderSnapshotText.summary(for: snapshot, settings: appState.settings))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)

                        if let diagnostic = ProviderSnapshotText.diagnostic(for: snapshot, visibility: .detailed, settings: appState.settings) {
                            VStack(alignment: .leading, spacing: 4) {
                                if snapshot.status == .available, snapshot.provider == .codex {
                                    Text("Detailed diagnostics")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(.tertiary)
                                }

                                Text(diagnostic)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                Text("Provider Diagnostics")
            } footer: {
                Text("Provider-specific diagnostics come from each usage snapshot, so live Codex auth/CLI issues show without being replaced by a global refresh error.")
            }

            Section("Actions") {
                Button(appState.refreshCoordinator.isRefreshing ? "Refreshing…" : "Force Refresh") {
                    Task { await appState.refresh() }
                }
                .disabled(appState.refreshCoordinator.isRefreshing)

                if let dashboardURL = appState.selectedDashboardURL {
                    LabeledContent("Selected dashboard") {
                        Text(dashboardURL.absoluteString)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }


    private func statusText(for snapshot: UsageSnapshot) -> String {
        switch snapshot.status {
        case .idle:
            return "Idle"
        case .refreshing:
            return "Syncing"
        case .available:
            return snapshot.metrics.first?.remainingPercent.map { "\(Int($0.rounded()))%" } ?? "Ready"
        case .unavailable:
            return "Unavailable"
        case .requiresAuthentication:
            return "Sign In"
        case .error:
            return "Error"
        }
    }

    private func statusColor(for snapshot: UsageSnapshot) -> Color {
        switch snapshot.status {
        case .idle:
            return .secondary
        case .refreshing:
            return .blue
        case .available:
            guard let remaining = snapshot.metrics.first?.remainingPercent else { return .green }
            switch remaining {
            case ..<25:
                return .red
            case ..<50:
                return .orange
            default:
                return .green
            }
        case .unavailable, .requiresAuthentication, .error:
            return .red
        }
    }

    private func binding<Value>(
        get: @escaping @MainActor @Sendable () -> Value,
        set: @escaping @MainActor @Sendable (Value) -> Void
    ) -> Binding<Value> {
        Binding(get: get, set: set)
    }
}
