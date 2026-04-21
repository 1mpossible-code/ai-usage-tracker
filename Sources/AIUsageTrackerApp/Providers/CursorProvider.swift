import Foundation

/// Mock Cursor provider.
///
/// This provider is intentionally backed by mock snapshot data only. Do not
/// replace it with a live integration as part of Codex-related changes.
struct CursorProvider: UsageProvider {
    let id: ProviderID = .cursor
    let displayName = "Cursor"
    let isEnabled: Bool
    let authStatus: ProviderStatus
    let dashboardURL = MockData.dashboardURL(for: .cursor)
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
        MockData.cursorSnapshot(refreshedAt: .now).copy(
            diagnosticMessage: .some("Mock provider snapshot. Cursor live integration is not implemented yet.")
        )
    }
}
