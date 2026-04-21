import Foundation

protocol UsageProvider: Sendable {
    var id: ProviderID { get }
    var displayName: String { get }
    var isEnabled: Bool { get }
    var authStatus: ProviderStatus { get }
    var dashboardURL: URL? { get }
    var latestSnapshot: UsageSnapshot? { get }

    func refresh() async throws -> UsageSnapshot
}

extension UsageProvider {
    var diagnosticsSummary: String? {
        latestSnapshot?.diagnosticMessage
    }
}
