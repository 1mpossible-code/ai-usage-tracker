import Foundation

struct CodexProvider: UsageProvider {
    static let defaultDashboardURL = URL(string: "https://chatgpt.com/usage")
    static let integrationDescription = "Live provider integration via local Codex auth discovery, Codex app-server RPC, and `codex login status` fallback."

    let id: ProviderID = .codex
    let displayName = "OpenAI Codex"
    let isEnabled: Bool
    let dashboardURL = Self.defaultDashboardURL
    let latestSnapshot: UsageSnapshot?

    var authStatus: ProviderStatus {
        if latestSnapshot?.status == .available {
            return .available
        }
        return authDiscovery.inspectEnvironment().authStatus
    }

    private let authDiscovery: CodexAuthDiscovering
    private let commandRunner: CodexCommandRunning
    private let dateProvider: @Sendable () -> Date

    init(
        isEnabled: Bool = true,
        latestSnapshot: UsageSnapshot? = nil,
        authDiscovery: any CodexAuthDiscovering = CodexAuthDiscovery(),
        commandRunner: any CodexCommandRunning = CodexStatusCommandRunner(),
        dateProvider: @escaping @Sendable () -> Date = Date.init
    ) {
        self.isEnabled = isEnabled
        self.latestSnapshot = latestSnapshot
        self.authDiscovery = authDiscovery
        self.commandRunner = commandRunner
        self.dateProvider = dateProvider
    }

    func refresh() async throws -> UsageSnapshot {
        let environment = authDiscovery.inspectEnvironment()
        let now = dateProvider()
        let environmentDiagnostic = Self.environmentDiagnostic(for: environment)
        let rpcContext = Self.rpcContextDescription(for: environment)

        guard environment.cliURL != nil else {
            return UsageSnapshot(
                provider: id,
                status: .unavailable,
                metrics: [],
                lastUpdated: now,
                accountLabel: environment.accountLabel,
                dashboardURL: dashboardURL,
                diagnosticMessage: environmentDiagnostic
            )
        }

        guard environment.authFileExists else {
            return UsageSnapshot(
                provider: id,
                status: .requiresAuthentication,
                metrics: [],
                lastUpdated: now,
                accountLabel: environment.accountLabel,
                dashboardURL: dashboardURL,
                diagnosticMessage: environmentDiagnostic
            )
        }

        do {
            let quotaOutput = try await commandRunner.runQuotaSnapshot(using: environment)
            if let parsed = CodexStatusParser.parseQuota(
                accountOutput: quotaOutput.accountJSON,
                rateLimitsOutput: quotaOutput.rateLimitsJSON
            ) {
                return UsageSnapshot(
                    provider: id,
                    status: parsed.status,
                    metrics: Self.prioritizePrimaryMetric(in: parsed.metrics),
                    lastUpdated: now,
                    accountLabel: parsed.accountLabel ?? environment.accountLabel,
                    dashboardURL: dashboardURL,
                    diagnosticMessage: Self.composeDiagnostic(
                        parsedDiagnostic: parsed.diagnosticMessage,
                        stderr: quotaOutput.stderr,
                        fallback: environmentDiagnostic
                    )
                )
            }

            return UsageSnapshot(
                provider: id,
                status: .available,
                metrics: [],
                lastUpdated: now,
                accountLabel: environment.accountLabel,
                dashboardURL: dashboardURL,
                diagnosticMessage: "RPC succeeded but parser returned nil. account=\(quotaOutput.accountJSON.prefix(100))... rateLimits=\(quotaOutput.rateLimitsJSON.prefix(200))..."
            )
        } catch {
            let errorDetail = "RPC error: \(error.localizedDescription)"
            return try await fallbackSnapshot(
                using: environment,
                now: now,
                environmentDiagnostic: environmentDiagnostic,
                rpcFailure: errorDetail
            )
        }
    }

    private func fallbackSnapshot(
        using environment: CodexEnvironmentSnapshot,
        now: Date,
        environmentDiagnostic: String?,
        rpcFailure: String
    ) async throws -> UsageSnapshot {
        do {
            let statusOutput = try await commandRunner.runStatus(using: environment)
            let parsed = CodexStatusParser.parse(statusOutput.stdout)
            let fallbackDiagnostic = Self.fallbackStatusDiagnostic(
                parserDiagnostic: parsed.diagnosticMessage
            )

            return UsageSnapshot(
                provider: id,
                status: parsed.status,
                metrics: parsed.metrics,
                lastUpdated: now,
                accountLabel: parsed.accountLabel ?? environment.accountLabel,
                dashboardURL: dashboardURL,
                diagnosticMessage: Self.composeDiagnostic(
                    parsedDiagnostic: Self.composeDiagnostic(
                        parsedDiagnostic: rpcFailure,
                        stderr: "",
                        fallback: fallbackDiagnostic
                    ),
                    stderr: statusOutput.stderr,
                    fallback: environmentDiagnostic
                )
            )
        } catch {
            return UsageSnapshot(
                provider: id,
                status: environment.authStatus,
                metrics: [],
                lastUpdated: now,
                accountLabel: environment.accountLabel,
                dashboardURL: dashboardURL,
                diagnosticMessage: Self.composeDiagnostic(
                    parsedDiagnostic: Self.composeDiagnostic(
                        parsedDiagnostic: rpcFailure,
                        stderr: "",
                        fallback: "`codex login status` fallback failed: \(error.localizedDescription)"
                    ),
                    stderr: "",
                    fallback: environmentDiagnostic
                )
            )
        }
    }

    private static func prioritizePrimaryMetric(in metrics: [UsageMetric]) -> [UsageMetric] {
        guard metrics.count > 1 else {
            return metrics
        }

        // `metrics.first` drives the menu bar summary, popover headline, and status color.
        // For Codex RPC snapshots, make the shorter rolling quota window primary so the most
        // immediately constraining budget (for example the 5-hour quota) is what users see first.
        return metrics.sorted(by: Self.preferredMetricOrder)
    }

    private static func preferredMetricOrder(_ lhs: UsageMetric, _ rhs: UsageMetric) -> Bool {
        let lhsRank = primaryMetricRank(for: lhs)
        let rhsRank = primaryMetricRank(for: rhs)
        if lhsRank != rhsRank {
            return lhsRank < rhsRank
        }

        let lhsRemaining = lhs.remainingPercent ?? 101
        let rhsRemaining = rhs.remainingPercent ?? 101
        if lhsRemaining != rhsRemaining {
            return lhsRemaining < rhsRemaining
        }

        return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
    }

    private static func primaryMetricRank(for metric: UsageMetric) -> Int {
        let normalizedTitle = metric.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        if normalizedTitle.contains("5-hour") || normalizedTitle.contains("5 hour") {
            return 0
        }

        if normalizedTitle.contains("daily") || normalizedTitle.contains("24-hour") || normalizedTitle.contains("24 hour") {
            return 1
        }

        if normalizedTitle.contains("weekly") || normalizedTitle.contains("7-day") || normalizedTitle.contains("7 day") {
            return 2
        }

        if normalizedTitle.contains("monthly") || normalizedTitle.contains("30-day") || normalizedTitle.contains("30 day") {
            return 3
        }

        return 10
    }

    private static func environmentDiagnostic(for environment: CodexEnvironmentSnapshot) -> String? {
        composeDiagnostic(
            parsedDiagnostic: Self.integrationDescription,
            stderr: "",
            fallback: environment.diagnosticMessage
        )
    }

    private static func rpcContextDescription(for environment: CodexEnvironmentSnapshot) -> String {
        var components: [String] = []

        if let authMode = environment.authMode, !authMode.isEmpty {
            components.append("auth mode \(authMode)")
        }

        if let accountLabel = environment.accountLabel, !accountLabel.isEmpty {
            components.append("account \(accountLabel)")
        }

        guard !components.isEmpty else {
            return "using discovered environment"
        }

        return "using " + components.joined(separator: ", ")
    }

    private static func rpcSuccessDiagnostic(
        context: String,
        parserDiagnostic: String?
    ) -> String {
        let source = "Usage data loaded from Codex app-server RPC \(context)."
        guard let parserDiagnostic else {
            return source
        }

        let trimmed = parserDiagnostic.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return source
        }

        return "\(source)\n\(trimmed)"
    }

    private static func fallbackStatusDiagnostic(parserDiagnostic: String?) -> String {
        let source = "Usage data loaded from `codex login status` fallback after app-server RPC did not yield a usable quota snapshot."
        guard let parserDiagnostic else {
            return source
        }

        let trimmed = parserDiagnostic.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return source
        }

        return "\(source)\n\(trimmed)"
    }

    private static func composeDiagnostic(
        parsedDiagnostic: String?,
        stderr: String,
        fallback: String?
    ) -> String? {
        let stderrText = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
        var parts: [String] = []

        if let parsedDiagnostic {
            let trimmed = parsedDiagnostic.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                parts.append(trimmed)
            }
        }

        if !stderrText.isEmpty, !parts.contains(stderrText) {
            parts.append(stderrText)
        }

        if let fallback {
            let trimmed = fallback.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty, !parts.contains(trimmed) {
                parts.append(trimmed)
            }
        }

        return parts.isEmpty ? nil : parts.joined(separator: "\n")
    }
}
