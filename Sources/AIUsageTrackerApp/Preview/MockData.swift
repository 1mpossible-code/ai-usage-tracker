import Foundation

enum MockData {
    // Centralized mock snapshots/URLs for previews and the intentionally mocked
    // Cursor/Copilot providers. Codex may be live, but these helpers must stay
    // stable so default app wiring and preview data remain unchanged.
    static let referenceDate = Date(timeIntervalSince1970: 1_776_693_600) // 2026-04-20 10:00:00 UTC

    static func snapshot(for provider: ProviderID, refreshedAt: Date = referenceDate) -> UsageSnapshot {
        switch provider {
        case .codex:
            return UsageSnapshot(
                provider: .codex,
                status: .idle,
                metrics: [],
                lastUpdated: refreshedAt,
                accountLabel: nil,
                dashboardURL: CodexProvider.defaultDashboardURL
            )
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
                    id: "monthly-premium-requests",
                    title: "Premium Requests Remaining",
                    usedPercent: 64,
                    remainingPercent: 36,
                    detailText: "180 of 500 monthly requests left",
                    resetAt: startOfNextMonth
                ),
                UsageMetric(
                    id: "copilot-chat-usage",
                    title: "Chat Allowance",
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

        return UsageSnapshot(
            provider: .cursor,
            status: .available,
            metrics: [
                UsageMetric(
                    id: "monthly-fast-requests",
                    title: "Fast Requests Remaining",
                    usedPercent: 27,
                    remainingPercent: 73,
                    detailText: "548 of 750 fast requests left this cycle",
                    resetAt: calendar.date(byAdding: .day, value: 11, to: refreshedAt)
                ),
                UsageMetric(
                    id: "monthly-spend",
                    title: "Included Usage Budget",
                    usedPercent: 32,
                    remainingPercent: 68,
                    detailText: "$13.40 of $42.00 included usage consumed",
                    resetAt: calendar.date(byAdding: .day, value: 11, to: refreshedAt)
                )
            ],
            lastUpdated: refreshedAt.addingTimeInterval(-30),
            accountLabel: "Cursor Pro · Studio workspace",
            dashboardURL: dashboardURL(for: .cursor)
        )
    }
}
