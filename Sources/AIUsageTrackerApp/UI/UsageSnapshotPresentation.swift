import SwiftUI

@MainActor
struct UsageSnapshotDisplayOptions {
    let summarySelection: UsageMetric.SummarySelection

    static let automatic = UsageSnapshotDisplayOptions(summarySelection: .automatic)

    init(summarySelection: UsageMetric.SummarySelection = .automatic) {
        self.summarySelection = summarySelection
    }

    init(snapshot: UsageSnapshot, settings: SettingsStore) {
        self.summarySelection = settings.summarySelection(for: snapshot.provider)
    }
}

@MainActor
struct UsageSnapshotPresentation {
    enum DiagnosticVisibility {
        case hidden
        case actionableOnly
        case detailed
    }

    struct SummaryLine {
        let title: String
        let subtitle: String?
    }

    let snapshot: UsageSnapshot
    let displayOptions: UsageSnapshotDisplayOptions

    init(
        snapshot: UsageSnapshot,
        settings: SettingsStore? = nil,
        displayOptions: UsageSnapshotDisplayOptions? = nil
    ) {
        self.snapshot = snapshot
        if let displayOptions {
            self.displayOptions = displayOptions
        } else if let settings {
            self.displayOptions = UsageSnapshotDisplayOptions(snapshot: snapshot, settings: settings)
        } else {
            self.displayOptions = .automatic
        }
    }

    private var summarySelection: UsageMetric.SummarySelection {
        displayOptions.summarySelection
    }

    func summaryLine() -> SummaryLine {
        switch snapshot.status {
        case .idle:
            return SummaryLine(title: "Ready to refresh usage data.", subtitle: nil)
        case .refreshing:
            return SummaryLine(
                title: snapshot.diagnosticMessage ?? "Refreshing latest quota usage…",
                subtitle: nil
            )
        case .available:
            let title = UsageSnapshotSummaryFormatter.providerSummaryText(for: snapshot, selection: summarySelection) ?? "Usage data loaded."
            return SummaryLine(title: title, subtitle: snapshot.accountLabel)
        case .unavailable:
            return SummaryLine(
                title: snapshot.diagnosticMessage ?? "Usage data is currently unavailable.",
                subtitle: snapshot.accountLabel
            )
        case .requiresAuthentication:
            return SummaryLine(
                title: snapshot.diagnosticMessage ?? "Authentication is required to load provider data.",
                subtitle: snapshot.accountLabel
            )
        case .error:
            return SummaryLine(
                title: snapshot.diagnosticMessage ?? "Refresh failed. Try again.",
                subtitle: snapshot.accountLabel
            )
        }
    }

    func summaryText() -> String {
        let line = summaryLine()
        return [line.subtitle, line.title]
            .compactMap { value -> String? in
                guard let value else { return nil }
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed.isEmpty ? nil : trimmed
            }
            .joined(separator: " · ")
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
            return UsageSnapshotSummaryFormatter.statusPercentText(for: snapshot, selection: summarySelection) ?? "Ready"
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
            guard let remaining = UsageSnapshotSummaryFormatter.statusRemainingPercent(for: snapshot, selection: summarySelection) else { return .green }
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
