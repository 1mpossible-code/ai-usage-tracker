import Foundation

enum MockData {
    // Centralized mock snapshots/URLs for previews and the intentionally mocked
    // Cursor/Copilot providers. Codex may be live, but these helpers must stay
    // stable so default app wiring and preview data remain unchanged.
    static let referenceDate = Date(timeIntervalSince1970: 1_776_693_600) // 2026-04-20 10:00:00 UTC

    static func snapshot(for provider: ProviderID, refreshedAt: Date = referenceDate) -> UsageSnapshot {
        switch provider {
        case .codex:
            return codexSnapshot(refreshedAt: refreshedAt)
        case .copilot:
            return copilotSnapshot(refreshedAt: refreshedAt)
        case .cursor:
            return cursorSnapshot(refreshedAt: refreshedAt)
        }
    }

    static func allSnapshots(refreshedAt: Date = referenceDate) -> [UsageSnapshot] {
        ProviderID.allCases.map { snapshot(for: $0, refreshedAt: refreshedAt) }
    }

    static func dashboardURL(for provider: ProviderID) -> URL? {
        switch provider {
        case .codex:
            return CodexProvider.defaultDashboardURL
        case .copilot:
            return URL(string: "https://github.com/settings/copilot")
        case .cursor:
            return URL(string: "https://www.cursor.com/settings")
        }
    }

    static func codexSnapshot(refreshedAt: Date = referenceDate) -> UsageSnapshot {
        let calendar = Calendar(identifier: .gregorian)
        let fiveHourReset = calendar.date(byAdding: .hour, value: 2, to: refreshedAt)
        let weeklyReset = calendar.date(byAdding: .day, value: 3, to: refreshedAt)

        return UsageSnapshot(
            provider: .codex,
            status: .available,
            metrics: [
                UsageMetric(
                    id: "five-hour-window",
                    title: "5-hour window",
                    usedPercent: 58,
                    remainingPercent: 42,
                    detailText: "42% remaining in the current 5-hour quota window",
                    resetAt: fiveHourReset,
                    summaryPriority: 0
                ),
                UsageMetric(
                    id: "weekly-quota",
                    title: "Weekly quota",
                    usedPercent: 21,
                    remainingPercent: 79,
                    detailText: "On pace for this week's Codex usage allowance",
                    resetAt: weeklyReset
                )
            ],
            lastUpdated: refreshedAt.addingTimeInterval(-45),
            accountLabel: "ChatGPT Plus · maksym",
            dashboardURL: CodexProvider.defaultDashboardURL
        )
    }

    static func copilotSnapshot(refreshedAt: Date = referenceDate) -> UsageSnapshot {
        let calendar = Calendar(identifier: .gregorian)
        let startOfNextMonth = calendar.date(
            from: calendar.dateComponents([.year, .month], from: refreshedAt)
        ).flatMap {
            calendar.date(byAdding: DateComponents(month: 1), to: $0)
        }

        return UsageSnapshot(
            provider: .copilot,
            status: .available,
            metrics: [
                UsageMetric(
                    id: "premium-interactions",
                    title: "Premium Requests",
                    usedPercent: 64,
                    remainingPercent: 36,
                    detailText: "180 of 500 monthly requests left",
                    resetAt: startOfNextMonth,
                    summaryPriority: 0
                ),
                UsageMetric(
                    id: "chat-interactions",
                    title: "Chat Messages",
                    usedPercent: 48,
                    remainingPercent: 52,
                    detailText: "Healthy usage pace for current billing month",
                    resetAt: startOfNextMonth
                )
            ],
            lastUpdated: refreshedAt.addingTimeInterval(-90),
            accountLabel: "GitHub Personal · maksym",
            dashboardURL: dashboardURL(for: .copilot)
        )
    }

    static func cursorSnapshot(refreshedAt: Date = referenceDate) -> UsageSnapshot {
        let calendar = Calendar(identifier: .gregorian)
        let cycleReset = calendar.date(byAdding: .day, value: 11, to: refreshedAt)

        return UsageSnapshot(
            provider: .cursor,
            status: .available,
            metrics: [
                UsageMetric(
                    id: "cursor-total",
                    title: "Total",
                    usedPercent: 26,
                    remainingPercent: 74,
                    detailText: "26% used",
                    resetAt: cycleReset,
                    summaryPriority: 0
                ),
                UsageMetric(
                    id: "cursor-auto",
                    title: "Auto",
                    usedPercent: 12,
                    remainingPercent: 88,
                    detailText: "12% used",
                    resetAt: cycleReset,
                    summaryPriority: 1
                ),
                UsageMetric(
                    id: "cursor-api",
                    title: "API",
                    usedPercent: 52,
                    remainingPercent: 48,
                    detailText: "52% used",
                    resetAt: cycleReset,
                    summaryPriority: 2
                )
            ],
            lastUpdated: refreshedAt.addingTimeInterval(-30),
            accountLabel: "Cursor Pro · Studio workspace",
            dashboardURL: dashboardURL(for: .cursor)
        )
    }
}
