import Foundation

struct ProviderSnapshotText {
    enum DiagnosticVisibility {
        case actionableOnly
        case detailed
    }

    static func summary(for snapshot: UsageSnapshot) -> String {
        switch snapshot.status {
        case .idle:
            return "Ready to refresh usage data."
        case .refreshing:
            return snapshot.diagnosticMessage ?? "Refreshing latest quota usage…"
        case .available:
            let primaryMetric = snapshot.metrics.first
            let remaining = primaryMetric?.remainingPercent.map { "\(Int($0.rounded()))% remaining" }
            let summary = [snapshot.accountLabel, remaining, primaryMetric?.detailText]
                .compactMap { $0 }
                .joined(separator: " · ")
            return summary.isEmpty ? "Usage data loaded." : summary
        case .unavailable:
            return snapshot.diagnosticMessage ?? "Usage data is currently unavailable."
        case .requiresAuthentication:
            return snapshot.diagnosticMessage ?? "Authentication is required to load provider data."
        case .error:
            return snapshot.diagnosticMessage ?? "Refresh failed. Try again."
        }
    }

    static func diagnostic(for snapshot: UsageSnapshot, visibility: DiagnosticVisibility) -> String? {
        let diagnostic = snapshot.diagnosticMessage?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let diagnostic, !diagnostic.isEmpty else { return nil }

        let summary = summary(for: snapshot).trimmingCharacters(in: .whitespacesAndNewlines)
        guard diagnostic != summary else { return nil }

        switch visibility {
        case .detailed:
            return diagnostic
        case .actionableOnly:
            switch snapshot.status {
            case .requiresAuthentication, .error:
                return diagnostic
            case .idle, .refreshing, .available, .unavailable:
                return nil
            }
        }
    }
}
