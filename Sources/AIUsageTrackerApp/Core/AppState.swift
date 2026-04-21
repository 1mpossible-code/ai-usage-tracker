import AppKit
import Combine
import Foundation
import SwiftUI

@MainActor
final class AppState: ObservableObject {
    let settings: SettingsStore
    let usageStore: UsageStore
    let refreshCoordinator: RefreshCoordinator

    @Published var isPopoverPresented = false
    @Published private(set) var selectedProvider: ProviderID?

    private var cancellables = Set<AnyCancellable>()

    init(
        settings: SettingsStore = SettingsStore(),
        usageStore: UsageStore = UsageStore(),
        refreshCoordinator: RefreshCoordinator = RefreshCoordinator(),
    ) {
        self.settings = settings
        self.usageStore = usageStore
        self.refreshCoordinator = refreshCoordinator
        self.selectedProvider = settings.selectedSummaryProvider.flatMap { provider in
            settings.orderedEnabledProviders().contains(provider) ? provider : nil
        } ?? settings.orderedEnabledProviders().first

        // Nested ObservableObjects do not propagate to this type automatically. Without forwarding,
        // SwiftUI views that observe only AppState (e.g. MenuBarExtra label) never refresh when
        // settings or usage data change.
        settings.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        usageStore.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        refreshCoordinator.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
    }

    func start() {
        settings.refreshInterval = 300
        refreshCoordinator.startPeriodicRefresh(appState: self)
        syncSelectedProviderWithSettings()

        Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard let self else { return }
            await self.refresh(trigger: .appLaunch)
        }
    }

    func stop() {
        refreshCoordinator.stopPeriodicRefresh()
    }

    func refresh(trigger: RefreshCoordinator.RefreshTrigger = .manual) async {
        syncSelectedProviderWithSettings()
        await refreshCoordinator.performRefresh(
            trigger: trigger,
            settings: settings,
            usageStore: usageStore
        ) { [weak self] providers in
            guard let self else { return }
            await self.usageStore.refreshProviders(withIDs: providers)
            self.syncSelectedProviderWithSettings()
        }
    }

    func selectProvider(_ provider: ProviderID) {
        guard settings.orderedEnabledProviders().contains(provider) else { return }
        selectedProvider = provider
        settings.selectedSummaryProvider = provider
    }

    @discardableResult
    func openSelectedDashboard() -> Bool {
        guard let url = selectedDashboardURL else { return false }
        return NSWorkspace.shared.open(url)
    }

    var hasLiveProviders: Bool {
        settings.orderedEnabledProviders().contains(.codex)
    }

    var usesMockData: Bool {
        settings.orderedEnabledProviders().contains { provider in
            switch provider {
            case .codex:
                false
            case .copilot, .cursor:
                true
            }
        }
    }

    var dataSourceDescription: String {
        switch (hasLiveProviders, usesMockData) {
        case (true, true):
            return "Mixed: live Codex + mock Cursor/Copilot"
        case (true, false):
            return "Live provider integrations"
        case (false, true):
            return "Mock provider snapshots"
        case (false, false):
            return "No providers enabled"
        }
    }

    var menuBarLabelText: String {
        if refreshCoordinator.isRefreshing {
            return "Refreshing…"
        }
        if let error = usageStore.lastRefreshError {
            return error
        }
        return menuBarSummaryText ?? "AI Usage Tracker"
    }

    var menuBarSummaryText: String? {
        let providers = settings.orderedEnabledProviders()
        guard !providers.isEmpty else { return nil }

        let summary = providers.map { provider -> String in
            let snapshot = snapshotForMenuBarProvider(provider)
            return menuBarText(for: snapshot)
        }

        return summary.joined(separator: " · ")
    }

    var shouldShowMenuBarLabel: Bool {
        true
    }

    var menuBarStatusItemSymbolName: String {
        "chart.bar.xaxis"
    }

    var menuBarStatusItemIdentity: String {
        [
            menuBarStatusItemSymbolName,
            settings.orderedEnabledProviders().map(\.rawValue).joined(separator: ","),
            refreshCoordinator.isRefreshing ? "1" : "0",
            menuBarLabelText,
        ].joined(separator: "|")
    }

    var statusMessage: String {
        if refreshCoordinator.isRefreshing {
            return "Refreshing…"
        }
        if let error = usageStore.lastRefreshError {
            return error
        }
        return menuBarSummaryText ?? "AI Usage Tracker"
    }

    var providerSnapshots: [UsageSnapshot] {
        settings.orderedEnabledProviders().compactMap { provider in
            if let snapshot = usageStore.snapshot(for: provider) {
                return snapshot
            }
            return usageStore.placeholderSnapshot(for: provider)
        }
    }

    var selectedDashboardURL: URL? {
        guard let provider = selectedProvider else { return nil }
        return usageStore.snapshot(for: provider)?.dashboardURL ?? UsageStore.dashboardURL(for: provider)
    }

    var canOpenSelectedDashboard: Bool {
        selectedDashboardURL != nil
    }

    func menuBarTitle() -> String? {
        menuBarSummaryText
    }

    private func snapshotsForMenuBarSummary() -> [UsageSnapshot] {
        settings.orderedEnabledProviders().map { snapshotForMenuBarProvider($0) }
    }

    private func snapshotForMenuBarProvider(_ provider: ProviderID) -> UsageSnapshot {
        usageStore.snapshot(for: provider) ?? usageStore.placeholderSnapshot(for: provider)
    }

    private func menuBarText(for snapshot: UsageSnapshot) -> String {
        let displayOptions = UsageSnapshotDisplayOptions(snapshot: snapshot, settings: settings)

        switch settings.menuBarTextStyle {
        case .minimal:
            return UsageSnapshotSummaryFormatter.minimalMenuBarText(
                for: snapshot,
                selection: displayOptions.summarySelection
            ) ?? "--"
        case .short:
            return UsageSnapshotSummaryFormatter.compactMenuBarText(
                for: snapshot,
                selection: displayOptions.summarySelection
            ) ?? "\(snapshot.provider.compactLabel) --"
        case .full:
            return UsageSnapshotSummaryFormatter.fullMenuBarText(
                for: snapshot,
                selection: displayOptions.summarySelection
            ) ?? "\(snapshot.provider.displayName) --"
        }
    }

    private func syncSelectedProviderWithSettings() {
        let enabledProviders = settings.orderedEnabledProviders()

        if let selectedProvider, enabledProviders.contains(selectedProvider) {
            settings.selectedSummaryProvider = selectedProvider
            return
        }

        let fallbackProvider = settings.selectedSummaryProvider.flatMap { provider in
            enabledProviders.contains(provider) ? provider : nil
        } ?? enabledProviders.first

        selectedProvider = fallbackProvider
        settings.selectedSummaryProvider = fallbackProvider
    }
}
