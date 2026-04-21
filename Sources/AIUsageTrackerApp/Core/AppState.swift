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
        if let summary = menuBarSummaryText {
            return summary
        }
        if let lastRefreshDescription,
           settings.menuBarDisplayMode == .selectedProviderOnly {
            return lastRefreshDescription
        }
        return "AI Usage Tracker"
    }

    var menuBarSummaryText: String? {
        let snapshots = snapshotsForMenuBarSummary()
        guard !snapshots.isEmpty else { return nil }

        switch settings.menuBarDisplayMode {
        case .iconOnly, .detailsOnClick:
            return nil
        case .iconAndSummary:
            return summaryText(from: snapshots)
        case .selectedProviderOnly:
            guard let provider = selectedProvider ?? settings.selectedSummaryProvider,
                  let snapshot = snapshotForMenuBarProvider(provider) else {
                return summaryText(from: snapshots)
            }
            return summaryText(for: snapshot, includeProviderName: false)
        }
    }

    var shouldShowMenuBarLabel: Bool {
        refreshCoordinator.isRefreshing
            || usageStore.lastRefreshError != nil
            || settings.menuBarDisplayMode.showsMenuBarSummary
    }

    /// SF Symbol for `MenuBarExtra` — aggregate chart when summarizing multiple providers; otherwise the focused provider.
    var menuBarStatusItemSymbolName: String {
        guard shouldUseFocusedProviderMenuBarIcon else {
            return "chart.bar.xaxis"
        }
        let provider = selectedProvider
            ?? settings.selectedSummaryProvider
            ?? settings.orderedEnabledProviders().first
        return provider?.menuBarSystemImageName ?? "chart.bar.xaxis"
    }

    /// Vary this when anything that affects the status item *structure* changes. `MenuBarExtra` labels can otherwise stay stale on macOS; omit volatile summary text so the item is not torn down every refresh tick.
    var menuBarStatusItemIdentity: String {
        [
            settings.menuBarDisplayMode.rawValue,
            settings.summaryFormat.rawValue,
            shouldShowMenuBarLabel ? "1" : "0",
            menuBarStatusItemSymbolName,
            selectedProvider?.rawValue ?? "",
            settings.selectedSummaryProvider?.rawValue ?? "",
            refreshCoordinator.isRefreshing ? "1" : "0",
        ].joined(separator: "|")
    }

    private var shouldUseFocusedProviderMenuBarIcon: Bool {
        switch settings.menuBarDisplayMode {
        case .selectedProviderOnly, .iconOnly, .detailsOnClick:
            return true
        case .iconAndSummary:
            return settings.summaryFormat == .selectedProvider
        }
    }

    var statusMessage: String {
        if refreshCoordinator.isRefreshing {
            return "Refreshing…"
        }
        if let error = usageStore.lastRefreshError {
            return error
        }
        if let lastRefreshDescription {
            return lastRefreshDescription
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

    private var lastRefreshDescription: String? {
        guard !refreshCoordinator.isRefreshing else { return nil }
        guard usageStore.lastRefreshError == nil else { return nil }
        guard settings.menuBarDisplayMode == .detailsOnClick else { return nil }
        guard let date = usageStore.lastRefreshDate else { return nil }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return "Updated \(formatter.localizedString(for: date, relativeTo: Date()))"
    }

    private func snapshotsForMenuBarSummary() -> [UsageSnapshot] {
        settings.orderedSummaryProviders().compactMap { snapshotForMenuBarProvider($0) }
    }

    private func snapshotForMenuBarProvider(_ provider: ProviderID) -> UsageSnapshot? {
        usageStore.snapshot(for: provider) ?? usageStore.placeholderSnapshot(for: provider)
    }

    private func summaryText(from snapshots: [UsageSnapshot]) -> String? {
        switch settings.summaryFormat {
        case .lowestRemaining:
            let ranked = snapshots.compactMap { snapshot -> (UsageSnapshot, Double)? in
                guard let presentation = UsageSnapshotSummaryFormatter.summaryPresentation(for: snapshot, style: .menuBar),
                      let remaining = presentation.remainingPercent else {
                    return nil
                }
                return (snapshot, remaining)
            }
            guard let lowest = ranked.min(by: { $0.1 < $1.1 })?.0 else { return nil }
            return summaryText(for: lowest, includeProviderName: snapshots.count > 1)

        case .compactProviders:
            let summary = settings.orderedSummaryProviders().compactMap { provider -> String? in
                guard let snapshot = snapshotForMenuBarProvider(provider) else {
                    return nil
                }
                return compactSummaryText(for: snapshot)
            }
            return summary.isEmpty ? nil : summary.joined(separator: " · ")

        case .selectedProvider:
            guard let provider = selectedProvider ?? settings.selectedSummaryProvider,
                  let snapshot = snapshotForMenuBarProvider(provider) else {
                return nil
            }
            return summaryText(for: snapshot, includeProviderName: true)
        }
    }

    private func summaryText(for snapshot: UsageSnapshot, includeProviderName: Bool) -> String? {
        UsageSnapshotSummaryFormatter.menuBarText(for: snapshot, includeProviderName: includeProviderName)
    }

    private func compactSummaryText(for snapshot: UsageSnapshot) -> String? {
        UsageSnapshotSummaryFormatter.compactMenuBarText(for: snapshot)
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
