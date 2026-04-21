import Foundation

struct UsageSnapshot: Codable, Identifiable, Sendable {
    enum SummaryMetricKind: Sendable {
        case codexFiveHour
        case codexWeekly
        case copilotFraction
        case copilotPercent
        case cursorTotal
        case cursorAuto
        case cursorAPI
        case generic
    }

    var id: ProviderID { provider }

    let provider: ProviderID
    let status: ProviderStatus
    let metrics: [UsageMetric]
    let lastUpdated: Date?
    let accountLabel: String?
    let dashboardURL: URL?
    let diagnosticMessage: String?

    func copy(
        status: ProviderStatus? = nil,
        metrics: [UsageMetric]? = nil,
        lastUpdated: Date?? = nil,
        accountLabel: String?? = nil,
        dashboardURL: URL?? = nil,
        diagnosticMessage: String?? = nil
    ) -> UsageSnapshot {
        UsageSnapshot(
            provider: provider,
            status: status ?? self.status,
            metrics: metrics ?? self.metrics,
            lastUpdated: lastUpdated ?? self.lastUpdated,
            accountLabel: accountLabel ?? self.accountLabel,
            dashboardURL: dashboardURL ?? self.dashboardURL,
            diagnosticMessage: diagnosticMessage ?? self.diagnosticMessage
        )
    }

    init(
        provider: ProviderID,
        status: ProviderStatus,
        metrics: [UsageMetric],
        lastUpdated: Date?,
        accountLabel: String?,
        dashboardURL: URL?,
        diagnosticMessage: String? = nil
    ) {
        self.provider = provider
        self.status = status
        self.metrics = metrics
        self.lastUpdated = lastUpdated
        self.accountLabel = accountLabel
        self.dashboardURL = dashboardURL
        self.diagnosticMessage = diagnosticMessage
    }
}
