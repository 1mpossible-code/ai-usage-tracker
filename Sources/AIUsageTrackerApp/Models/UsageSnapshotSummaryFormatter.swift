import Foundation

struct UsageSnapshotSummaryFormatter {
    enum Style {
        case menuBar
        case compactMenuBar
        case providerSummary
        case metricRow
    }

    struct SummaryPresentation: Sendable {
        let metric: UsageMetric
        let kind: UsageSnapshot.SummaryMetricKind
        let text: String
        let compactText: String?
        let remainingPercent: Double?
    }

    struct MetricRowPresentation: Sendable {
        let valueText: String?
        let remainingPercent: Double?
        let tint: MetricTint
    }

    enum MetricTint: Sendable {
        case primary
        case green
        case yellow
        case orange
        case red
    }

    static func primaryMetric(for snapshot: UsageSnapshot) -> UsageMetric? {
        summaryPresentation(for: snapshot, style: .providerSummary)?.metric
    }

    static func summaryPresentation(for snapshot: UsageSnapshot, style: Style) -> SummaryPresentation? {
        guard let metric = snapshot.metrics.min(by: summaryMetricSort) else { return nil }

        let kind = summaryMetricKind(for: snapshot, metric: metric)
        guard let text = valueText(for: snapshot, metric: metric, kind: kind, style: style) else {
            return nil
        }

        let compactText = valueText(for: snapshot, metric: metric, kind: kind, style: .compactMenuBar)
        return SummaryPresentation(
            metric: metric,
            kind: kind,
            text: text,
            compactText: compactText,
            remainingPercent: metric.remainingPercent
        )
    }

    static func menuBarText(for snapshot: UsageSnapshot, includeProviderName: Bool) -> String? {
        guard let presentation = summaryPresentation(for: snapshot, style: .menuBar) else { return nil }
        return includeProviderName ? "\(snapshot.provider.displayName) \(presentation.text)" : presentation.text
    }

    static func compactMenuBarText(for snapshot: UsageSnapshot) -> String? {
        guard let presentation = summaryPresentation(for: snapshot, style: .compactMenuBar) else { return nil }
        return "\(snapshot.provider.compactLabel) \(presentation.text)"
    }

    static func providerSummaryText(for snapshot: UsageSnapshot) -> String? {
        summaryPresentation(for: snapshot, style: .providerSummary)?.text
    }

    static func metricRowPresentation(for snapshot: UsageSnapshot, metric: UsageMetric) -> MetricRowPresentation {
        let kind = summaryMetricKind(for: snapshot, metric: metric)
        if let valueText = valueText(for: snapshot, metric: metric, kind: kind, style: .metricRow) {
            return MetricRowPresentation(valueText: valueText, remainingPercent: metric.remainingPercent, tint: .primary)
        }

        guard let remaining = metric.remainingPercent else {
            return MetricRowPresentation(valueText: nil, remainingPercent: nil, tint: .primary)
        }

        let tint: MetricTint
        switch remaining {
        case ..<15:
            tint = .red
        case ..<30:
            tint = .orange
        case ..<50:
            tint = .yellow
        default:
            tint = .green
        }

        return MetricRowPresentation(
            valueText: "\(Int(remaining.rounded()))%",
            remainingPercent: remaining,
            tint: tint
        )
    }

    static func statusPercentText(for snapshot: UsageSnapshot) -> String? {
        guard let remaining = statusRemainingPercent(for: snapshot) else { return nil }
        return "\(Int(remaining.rounded()))%"
    }

    static func statusRemainingPercent(for snapshot: UsageSnapshot) -> Double? {
        summaryPresentation(for: snapshot, style: .providerSummary)?.remainingPercent
    }

    private static func valueText(for snapshot: UsageSnapshot, metric: UsageMetric, kind: UsageSnapshot.SummaryMetricKind, style: Style) -> String? {
        switch kind {
        case .codexQuota, .generic:
            return codexValueText(metric: metric, style: style)
        case .copilotPremiumRequests:
            return copilotValueText(metric: metric, style: style)
        case .cursorIncludedUsage:
            return cursorValueText(metric: metric, style: style)
        }
    }

    private static func summaryMetricKind(for snapshot: UsageSnapshot, metric: UsageMetric) -> UsageSnapshot.SummaryMetricKind {
        switch snapshot.provider {
        case .codex:
            return .codexQuota
        case .copilot:
            return .copilotPremiumRequests
        case .cursor:
            return .cursorIncludedUsage
        }
    }

    private static func codexValueText(metric: UsageMetric, style: Style) -> String? {
        guard let remaining = metric.remainingPercent else { return nil }
        let rounded = Int(remaining.rounded())
        switch style {
        case .compactMenuBar:
            return "\(rounded)"
        case .menuBar, .providerSummary, .metricRow:
            return "\(rounded)%"
        }
    }

    private static func copilotValueText(metric: UsageMetric, style: Style) -> String? {
        if let fraction = compactFraction(from: metric.detailText) {
            switch style {
            case .metricRow, .compactMenuBar:
                return nil
            case .menuBar, .providerSummary:
                return fraction
            }
        }

        guard let remaining = metric.remainingPercent else { return nil }
        let rounded = Int(remaining.rounded())
        switch style {
        case .compactMenuBar:
            return "\(rounded)"
        case .menuBar, .providerSummary, .metricRow:
            return "\(rounded)%"
        }
    }

    private static func cursorValueText(metric: UsageMetric, style: Style) -> String? {
        if let budget = compactCurrencyBudget(from: metric.detailText) {
            return budget
        }
        if let fraction = compactFraction(from: metric.detailText) {
            switch style {
            case .metricRow, .compactMenuBar:
                return nil
            case .menuBar, .providerSummary:
                return fraction
            }
        }

        guard let remaining = metric.remainingPercent else { return nil }
        let rounded = Int(remaining.rounded())
        switch style {
        case .compactMenuBar:
            return "\(rounded)"
        case .menuBar, .providerSummary, .metricRow:
            return "\(rounded)%"
        }
    }

    private static func summaryMetricSort(_ lhs: UsageMetric, _ rhs: UsageMetric) -> Bool {
        let lhsPriority = lhs.summaryPriority ?? Int.max
        let rhsPriority = rhs.summaryPriority ?? Int.max
        if lhsPriority != rhsPriority {
            return lhsPriority < rhsPriority
        }

        let lhsRemaining = lhs.remainingPercent ?? 101
        let rhsRemaining = rhs.remainingPercent ?? 101
        if lhsRemaining != rhsRemaining {
            return lhsRemaining < rhsRemaining
        }

        return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
    }

    static func compactFraction(from detail: String?) -> String? {
        guard let detail else { return nil }
        let pattern = #"(\d+)\s+of\s+(\d+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(detail.startIndex..., in: detail)
        guard let match = regex.firstMatch(in: detail, range: range),
              let firstRange = Range(match.range(at: 1), in: detail),
              let secondRange = Range(match.range(at: 2), in: detail) else {
            return nil
        }

        return "\(detail[firstRange])/\(detail[secondRange])"
    }

    static func compactCurrencyBudget(from detail: String?) -> String? {
        guard let detail else { return nil }
        let pattern = #"\$([0-9]+(?:\.[0-9]{1,2})?)\s+of\s+\$([0-9]+(?:\.[0-9]{1,2})?)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(detail.startIndex..., in: detail)
        guard let match = regex.firstMatch(in: detail, range: range),
              let usedRange = Range(match.range(at: 1), in: detail),
              let totalRange = Range(match.range(at: 2), in: detail) else {
            return nil
        }

        let used = String(detail[usedRange])
        let total = String(detail[totalRange])
        return "$\(used)/$\(total)"
    }
}
