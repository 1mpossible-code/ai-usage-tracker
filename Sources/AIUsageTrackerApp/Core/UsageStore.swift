import Foundation
import SwiftUI

@MainActor
final class UsageStore: ObservableObject {
    @Published private(set) var snapshots: [ProviderID: UsageSnapshot]
    @Published private(set) var lastRefreshDate: Date?
    @Published private(set) var lastRefreshError: String?

    private let providerRegistry: ProviderRegistry

    init(
        snapshots: [ProviderID: UsageSnapshot] = [:],
        // Keep the zero-argument default registry so app state, previews, and
        // tests do not need to know about Codex-specific dependency injection.
        providerRegistry: ProviderRegistry = ProviderRegistry()
    ) {
        self.snapshots = snapshots
        self.providerRegistry = providerRegistry
        self.lastRefreshDate = nil
        self.lastRefreshError = nil
    }

    func snapshot(for provider: ProviderID) -> UsageSnapshot? {
        snapshots[provider]
    }

    func placeholderSnapshot(for provider: ProviderID) -> UsageSnapshot {
        snapshots[provider] ?? Self.placeholderSnapshot(for: provider)
    }

    func visibleSnapshots(for settings: SettingsStore) -> [UsageSnapshot] {
        settings.orderedEnabledProviders().compactMap { snapshots[$0] }
    }

    func setSnapshot(_ snapshot: UsageSnapshot) {
        setProviderSuccess(snapshot)
    }

    func refreshProviders(withIDs providerIDs: [ProviderID]) async {
        for providerID in providerIDs {
            guard let provider = providerRegistry.provider(for: providerID) else {
                setProviderFailure(
                    providerID,
                    message: "Provider unavailable.",
                    status: .unavailable,
                    preserveMetrics: true,
                    preserveLastUpdated: true,
                    diagnosticMessage: "No provider is registered for \(providerID.displayName)."
                )
                continue
            }

            do {
                let snapshot = try await provider.refresh()
                setProviderSuccess(snapshot)
            } catch {
                setProviderFailure(
                    providerID,
                    message: error.localizedDescription,
                    status: .error,
                    preserveMetrics: true,
                    preserveLastUpdated: true,
                    diagnosticMessage: error.localizedDescription
                )
            }
        }
    }

    func setProviderRefreshing(_ provider: ProviderID, diagnosticMessage: String? = nil) {
        let existing = snapshots[provider] ?? Self.placeholderSnapshot(for: provider)
        snapshots[provider] = existing.copy(
            status: .refreshing,
            diagnosticMessage: .some(diagnosticMessage ?? existing.diagnosticMessage)
        )
    }

    func setRefreshing(_ providers: [ProviderID]) {
        let now = Date()
        for provider in providers {
            setProviderRefreshing(provider)
        }
        if !providers.isEmpty {
            lastRefreshDate = now
        }
    }

    func setProviderSuccess(_ snapshot: UsageSnapshot) {
        snapshots[snapshot.provider] = snapshot
        lastRefreshDate = snapshot.lastUpdated ?? Date()
        lastRefreshError = nil
    }

    func setProviderFailure(
        _ provider: ProviderID,
        message: String,
        status: ProviderStatus = .error,
        preserveMetrics: Bool = true,
        preserveLastUpdated: Bool = true,
        diagnosticMessage: String? = nil
    ) {
        let existing = snapshots[provider] ?? Self.placeholderSnapshot(for: provider)
        let resolvedDiagnostic = mergedDiagnosticMessage(
            existing: existing.diagnosticMessage,
            incoming: diagnosticMessage ?? message
        )

        snapshots[provider] = existing.copy(
            status: status,
            metrics: preserveMetrics ? existing.metrics : [],
            lastUpdated: preserveLastUpdated ? .some(existing.lastUpdated) : .some(nil),
            diagnosticMessage: .some(resolvedDiagnostic)
        )
        lastRefreshError = message
    }

    private func mergedDiagnosticMessage(existing: String?, incoming: String) -> String {
        let trimmedIncoming = incoming.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedIncoming.isEmpty else {
            return existing ?? incoming
        }

        let trimmedExisting = existing?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmedExisting.isEmpty else {
            return trimmedIncoming
        }

        if trimmedExisting == trimmedIncoming || trimmedExisting.contains(trimmedIncoming) {
            return trimmedExisting
        }

        if trimmedIncoming.contains(trimmedExisting) {
            return trimmedIncoming
        }

        return "\(trimmedIncoming)\n\(trimmedExisting)"
    }

    func setRefreshError(_ message: String, providers: [ProviderID]) {
        lastRefreshError = message
        for provider in providers {
            setProviderFailure(provider, message: message)
        }
    }


    static func placeholderSnapshot(for provider: ProviderID) -> UsageSnapshot {
        UsageSnapshot(
            provider: provider,
            status: .idle,
            metrics: [],
            lastUpdated: nil,
            accountLabel: nil,
            dashboardURL: dashboardURL(for: provider),
        )
    }

    static func dashboardURL(for provider: ProviderID) -> URL? {
        switch provider {
        case .codex:
            return CodexProvider.defaultDashboardURL
        case .copilot, .cursor:
            // Mock providers intentionally continue to source preview/store
            // URLs from MockData until live integrations exist.
            return MockData.dashboardURL(for: provider)
        }
    }
}
