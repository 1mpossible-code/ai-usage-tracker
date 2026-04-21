import Foundation

@MainActor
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

    static func primaryMetric(
        for snapshot: UsageSnapshot,
        selection: UsageMetric.SummarySelection = .automatic
    ) -> UsageMetric? {
        summaryPresentation(for: snapshot, style: .providerSummary, selection: selection)?.metric
    }

    static func summaryPresentation(
        for snapshot: UsageSnapshot,
        style: Style,
        selection: UsageMetric.SummarySelection = .automatic
    ) -> SummaryPresentation? {
        guard let metric = summaryMetric(for: snapshot, selection: selection) else { return nil }

        let kind = summaryMetricKind(for: snapshot, metric: metric, selection: selection)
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

    static func menuBarText(
        for snapshot: UsageSnapshot,
        includeProviderName: Bool,
        selection: UsageMetric.SummarySelection = .automatic
    ) -> String? {
        guard let presentation = summaryPresentation(for: snapshot, style: .menuBar, selection: selection) else { return nil }
        return includeProviderName ? "\(snapshot.provider.displayName) \(presentation.text)" : presentation.text
    }

    static func minimalMenuBarText(
        for snapshot: UsageSnapshot,
        selection: UsageMetric.SummarySelection = .automatic
    ) -> String? {
        summaryPresentation(for: snapshot, style: .compactMenuBar, selection: selection)?.text
    }

    static func compactMenuBarText(
        for snapshot: UsageSnapshot,
        selection: UsageMetric.SummarySelection = .automatic
    ) -> String? {
        guard let presentation = summaryPresentation(for: snapshot, style: .compactMenuBar, selection: selection) else { return nil }
        return "\(snapshot.provider.compactLabel) \(presentation.text)"
    }

    static func fullMenuBarText(
        for snapshot: UsageSnapshot,
        selection: UsageMetric.SummarySelection = .automatic
    ) -> String? {
        menuBarText(for: snapshot, includeProviderName: true, selection: selection)
    }

    static func providerSummaryText(
        for snapshot: UsageSnapshot,
        selection: UsageMetric.SummarySelection = .automatic
    ) -> String? {
        summaryPresentation(for: snapshot, style: .providerSummary, selection: selection)?.text
    }

    static func metricRowPresentation(
        for snapshot: UsageSnapshot,
        metric: UsageMetric,
        selection: UsageMetric.SummarySelection = .automatic
    ) -> MetricRowPresentation {
        let kind = summaryMetricKind(for: snapshot, metric: metric, selection: selection)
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

    static func statusPercentText(
        for snapshot: UsageSnapshot,
        selection: UsageMetric.SummarySelection = .automatic
    ) -> String? {
        guard let remaining = statusRemainingPercent(for: snapshot, selection: selection) else { return nil }
        return "\(Int(remaining.rounded()))%"
    }

    static func statusRemainingPercent(
        for snapshot: UsageSnapshot,
        selection: UsageMetric.SummarySelection = .automatic
    ) -> Double? {
        summaryPresentation(for: snapshot, style: .providerSummary, selection: selection)?.remainingPercent
    }

    static func summarySelection(for snapshot: UsageSnapshot, settings: SettingsStore) -> UsageMetric.SummarySelection {
        switch snapshot.provider {
        case .codex:
            switch settings.codexSummaryMetric {
            case .fiveHour:
                return .codexFiveHour
            case .weekly:
                return .codexWeekly
            }
        case .copilot:
            switch settings.copilotDisplayFormat {
            case .fraction:
                return .copilotFraction
            case .percentage:
                return .copilotPercent
            }
        case .cursor:
            switch settings.cursorSummaryMetric {
            case .total:
                return .cursorTotal
            case .auto:
                return .cursorAuto
            case .api:
                return .cursorAPI
            }
        }
    }

    private static func summaryMetric(
        for snapshot: UsageSnapshot,
        selection: UsageMetric.SummarySelection
    ) -> UsageMetric? {
        preferredMetric(for: snapshot, selection: selection) ?? snapshot.metrics.min(by: summaryMetricSort)
    }

    private static func preferredMetric(
        for snapshot: UsageSnapshot,
        selection: UsageMetric.SummarySelection
    ) -> UsageMetric? {
        switch selection {
        case .automatic:
            return nil
        case .codexFiveHour:
            guard snapshot.provider == .codex else { return nil }
            return codexFiveHourMetric(in: snapshot.metrics)
        case .codexWeekly:
            guard snapshot.provider == .codex else { return nil }
            return codexWeeklyMetric(in: snapshot.metrics)
        case .copilotFraction, .copilotPercent:
            guard snapshot.provider == .copilot else { return nil }
            return copilotPrimaryMetric(in: snapshot.metrics)
        case .cursorTotal:
            guard snapshot.provider == .cursor else { return nil }
            return cursorTotalMetric(in: snapshot.metrics)
        case .cursorAuto:
            guard snapshot.provider == .cursor else { return nil }
            return cursorAutoMetric(in: snapshot.metrics)
        case .cursorAPI:
            guard snapshot.provider == .cursor else { return nil }
            return cursorAPIMetric(in: snapshot.metrics)
        }
    }

    private static func valueText(
        for snapshot: UsageSnapshot,
        metric: UsageMetric,
        kind: UsageSnapshot.SummaryMetricKind,
        style: Style
    ) -> String? {
        switch kind {
        case .codexFiveHour, .codexWeekly, .generic:
            return percentValueText(metric: metric, style: style)
        case .copilotFraction:
            return copilotFractionValueText(metric: metric, style: style)
        case .copilotPercent:
            return percentValueText(metric: metric, style: style)
        case .cursorTotal, .cursorAuto, .cursorAPI:
            return percentValueText(metric: metric, style: style)
        }
    }

    private static func summaryMetricKind(
        for snapshot: UsageSnapshot,
        metric: UsageMetric,
        selection: UsageMetric.SummarySelection
    ) -> UsageSnapshot.SummaryMetricKind {
        switch snapshot.provider {
        case .codex:
            if codexWeeklyMetric(in: [metric]) != nil {
                return .codexWeekly
            }
            if codexFiveHourMetric(in: [metric]) != nil {
                return .codexFiveHour
            }
            return .generic
        case .copilot:
            switch selection {
            case .copilotPercent:
                return .copilotPercent
            case .copilotFraction:
                return .copilotFraction
            default:
                return compactFraction(from: metric.detailText) != nil ? .copilotFraction : .copilotPercent
            }
        case .cursor:
            if cursorAutoMetric(in: [metric]) != nil {
                return .cursorAuto
            }
            if cursorAPIMetric(in: [metric]) != nil {
                return .cursorAPI
            }
            if cursorTotalMetric(in: [metric]) != nil {
                return .cursorTotal
            }
            return .generic
        }
    }

    private static func percentValueText(metric: UsageMetric, style: Style) -> String? {
        guard let remaining = metric.remainingPercent else { return nil }
        let rounded = Int(remaining.rounded())
        switch style {
        case .compactMenuBar:
            return "\(rounded)"
        case .menuBar, .providerSummary, .metricRow:
            return "\(rounded)%"
        }
    }

    private static func copilotFractionValueText(metric: UsageMetric, style: Style) -> String? {
        guard let fraction = compactFraction(from: metric.detailText) else {
            return percentValueText(metric: metric, style: style)
        }

        switch style {
        case .metricRow:
            return nil
        case .compactMenuBar, .menuBar, .providerSummary:
            return fraction
        }
    }

    private static func codexFiveHourMetric(in metrics: [UsageMetric]) -> UsageMetric? {
        bestMetric(in: metrics) { metric in
            var score = 0
            score = max(score, exactIDScore(metric, ids: ["five-hour-window", "5-hour-quota"]))
            score = max(score, containsScore(metric.id, fragments: ["five-hour", "5-hour"]))
            score = max(score, containsScore(metric.title, fragments: ["5-hour", "5 hour"]))
            return score
        }
    }

    private static func codexWeeklyMetric(in metrics: [UsageMetric]) -> UsageMetric? {
        bestMetric(in: metrics) { metric in
            var score = 0
            score = max(score, exactIDScore(metric, ids: ["weekly-quota"]))
            score = max(score, containsScore(metric.id, fragments: ["weekly", "7-day", "7day"]))
            score = max(score, containsScore(metric.title, fragments: ["weekly", "7-day", "7 day"]))
            return score
        }
    }

    private static func copilotPrimaryMetric(in metrics: [UsageMetric]) -> UsageMetric? {
        bestMetric(in: metrics) { metric in
            var score = 0
            score = max(score, exactIDScore(metric, ids: ["premium-interactions"]))
            score = max(score, containsScore(metric.id, fragments: ["premium-request", "premium_interaction", "premium-interaction"]))
            score = max(score, containsScore(metric.title, fragments: ["premium requests", "premium request", "premium interactions", "premium interaction"]))
            if compactFraction(from: metric.detailText) != nil {
                score = max(score, 40)
            }
            return score
        } ?? metrics.min(by: summaryMetricSort)
    }

    private static func cursorTotalMetric(in metrics: [UsageMetric]) -> UsageMetric? {
        bestMetric(in: metrics) { metric in
            var score = 0
            score = max(score, exactIDScore(metric, ids: ["cursor-total", "monthly-spend"]))
            score = max(score, containsScore(metric.id, fragments: ["cursor-total", "monthly-spend", "included", "spend"]))
            score = max(score, containsScore(metric.title, fragments: ["total usage", "included usage budget", "included usage", "monthly spend", "total"]))
            score = max(score, containsScore(metric.detailText, fragments: ["total usage", "included usage"]))
            return score
        }
    }

    private static func cursorAutoMetric(in metrics: [UsageMetric]) -> UsageMetric? {
        bestMetric(in: metrics) { metric in
            var score = 0
            score = max(score, exactIDScore(metric, ids: ["cursor-auto"]))
            score = max(score, containsScore(metric.id, fragments: ["cursor-auto", "auto"]))
            score = max(score, containsScore(metric.title, fragments: ["auto"]))
            return score
        }
    }

    private static func cursorAPIMetric(in metrics: [UsageMetric]) -> UsageMetric? {
        bestMetric(in: metrics) { metric in
            var score = 0
            score = max(score, exactIDScore(metric, ids: ["cursor-api", "api-usage"]))
            score = max(score, containsScore(metric.id, fragments: ["cursor-api", "api-usage", "api"]))
            score = max(score, containsScore(metric.title, fragments: ["api usage", "api"]))
            return score
        }
    }

    private static func bestMetric(
        in metrics: [UsageMetric],
        score: (UsageMetric) -> Int
    ) -> UsageMetric? {
        metrics
            .map { ($0, score($0)) }
            .filter { $0.1 > 0 }
            .max { lhs, rhs in
                if lhs.1 != rhs.1 {
                    return lhs.1 < rhs.1
                }
                return summaryMetricSort(rhs.0, lhs.0)
            }?
            .0
    }

    private static func exactIDScore(_ metric: UsageMetric, ids: [String]) -> Int {
        let normalizedID = normalized(metric.id)
        return ids.map(normalized).contains(normalizedID) ? 100 : 0
    }

    private static func containsScore(_ text: String?, fragments: [String]) -> Int {
        guard let text else { return 0 }
        let normalizedText = normalized(text)
        return fragments.map(normalized).contains { normalizedText.contains($0) } ? 60 : 0
    }

    private static func normalized(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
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
}
