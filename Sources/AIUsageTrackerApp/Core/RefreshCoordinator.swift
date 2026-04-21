import Foundation
import SwiftUI

@MainActor
final class RefreshCoordinator: ObservableObject {
    enum RefreshTrigger: String, Sendable {
        case appLaunch
        case popoverOpened
        case manual
        case periodic
    }

    @Published private(set) var isRefreshing = false
    @Published private(set) var lastTrigger: RefreshTrigger?
    @Published private(set) var lastRefreshStartedAt: Date?

    private var periodicTask: Task<Void, Never>?

    func startPeriodicRefresh(appState: AppState) {
        periodicTask?.cancel()
        let interval = max(60, appState.settings.refreshInterval)

        periodicTask = Task { [weak appState] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(interval))
                guard !Task.isCancelled, let appState else { return }
                await appState.refresh(trigger: .periodic)
            }
        }
    }

    func stopPeriodicRefresh() {
        periodicTask?.cancel()
        periodicTask = nil
    }

    func performRefresh(
        trigger: RefreshTrigger,
        settings: SettingsStore,
        usageStore: UsageStore,
        operation: @escaping @MainActor ([ProviderID]) async -> Void
    ) async {
        guard !isRefreshing else { return }

        let providers = settings.orderedEnabledProviders()
        guard !providers.isEmpty else { return }

        isRefreshing = true
        lastTrigger = trigger
        lastRefreshStartedAt = Date()
        usageStore.setRefreshing(providers)
        defer { isRefreshing = false }

        await operation(providers)
    }
}
