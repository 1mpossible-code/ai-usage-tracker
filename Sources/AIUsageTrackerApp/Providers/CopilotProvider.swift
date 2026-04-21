import Foundation

/// Mock GitHub Copilot provider.
///
/// This provider is intentionally backed by mock snapshot data only. Do not
/// replace it with a live integration as part of Codex-related changes.
struct CopilotProvider: UsageProvider {
    let id: ProviderID = .copilot
    let displayName = "GitHub Copilot"
    let isEnabled: Bool
    let authStatus: ProviderStatus
    let dashboardURL = MockData.dashboardURL(for: .copilot)
    let latestSnapshot: UsageSnapshot?

    init(
        isEnabled: Bool = true,
        authStatus: ProviderStatus = .available,
        latestSnapshot: UsageSnapshot? = nil
    ) {
        self.isEnabled = isEnabled
        self.authStatus = authStatus
        self.latestSnapshot = latestSnapshot
    }

    func refresh() async throws -> UsageSnapshot {
        MockData.copilotSnapshot(refreshedAt: .now).copy(
            diagnosticMessage: .some("Mock provider snapshot. GitHub Copilot live integration is not implemented yet.")
        )
    }
}
