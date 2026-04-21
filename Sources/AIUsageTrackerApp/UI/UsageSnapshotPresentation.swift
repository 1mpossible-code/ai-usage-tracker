import SwiftUI

struct UsageSnapshotPresentation {
    enum DiagnosticVisibility {
        case hidden
        case actionableOnly
        case detailed
    }

    let snapshot: UsageSnapshot

    func summaryText() -> String {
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

    func diagnosticText(visibility: DiagnosticVisibility) -> String? {
        let diagnostic = snapshot.diagnosticMessage?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let diagnostic, !diagnostic.isEmpty else { return nil }

        let summary = summaryText().trimmingCharacters(in: .whitespacesAndNewlines)
        guard diagnostic != summary else { return nil }

        switch visibility {
        case .hidden:
            return nil
        case .actionableOnly:
            switch snapshot.status {
            case .idle, .available:
                return nil
            case .refreshing, .unavailable, .requiresAuthentication, .error:
                return diagnostic
            }
        case .detailed:
            switch snapshot.status {
            case .refreshing, .unavailable, .requiresAuthentication, .error:
                return nil
            case .idle, .available:
                return diagnostic
            }
        }
    }

    func statusLabel() -> String {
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

    func statusColor() -> Color {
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
}
