import Foundation

struct CursorProvider: UsageProvider {
    static let defaultDashboardURL = URL(string: "https://cursor.com/dashboard")

    let id: ProviderID = .cursor
    let displayName = "Cursor"
    let isEnabled: Bool
    let dashboardURL = Self.defaultDashboardURL
    let latestSnapshot: UsageSnapshot?

    var authStatus: ProviderStatus {
        latestSnapshot?.status ?? .requiresAuthentication
    }

    private let commandRunner: any CursorCommandRunning
    private let dateProvider: @Sendable () -> Date

    init(
        isEnabled: Bool = true,
        latestSnapshot: UsageSnapshot? = nil,
        commandRunner: any CursorCommandRunning = CursorScriptRunner(),
        dateProvider: @escaping @Sendable () -> Date = Date.init
    ) {
        self.isEnabled = isEnabled
        self.latestSnapshot = latestSnapshot
        self.commandRunner = commandRunner
        self.dateProvider = dateProvider
    }

    func refresh() async throws -> UsageSnapshot {
        let now = dateProvider()

        do {
            let raw = try await commandRunner.runQuotaScript()
            let payload = try JSONDecoder().decode(CursorScriptPayload.self, from: Data(raw.utf8))
            let status = mapStatus(payload.status)
            let metrics = Self.prioritizePrimaryMetric(in: payload.metrics.map { $0.toUsageMetric() })
            let dashboard = payload.dashboardURL ?? Self.defaultDashboardURL

            let finalStatus: ProviderStatus
            if status == .available, metrics.isEmpty {
                finalStatus = .unavailable
            } else {
                finalStatus = status
            }

            return UsageSnapshot(
                provider: .cursor,
                status: finalStatus,
                metrics: metrics,
                lastUpdated: now,
                accountLabel: payload.accountLabel,
                dashboardURL: dashboard,
                diagnosticMessage: payload.message
            )
        } catch {
            return UsageSnapshot(
                provider: .cursor,
                status: .error,
                metrics: latestSnapshot?.metrics ?? [],
                lastUpdated: now,
                accountLabel: latestSnapshot?.accountLabel,
                dashboardURL: Self.defaultDashboardURL,
                diagnosticMessage: "Cursor script failed: \(error.localizedDescription)"
            )
        }
    }

    private func mapStatus(_ value: String?) -> ProviderStatus {
        switch value?.lowercased() {
        case "available":
            return .available
        case "requires_auth", "requires_authentication":
            return .requiresAuthentication
        case "unavailable":
            return .unavailable
        case "error":
            return .error
        default:
            return .unavailable
        }
    }

    private static func prioritizePrimaryMetric(in metrics: [UsageMetric]) -> [UsageMetric] {
        metrics.sorted { lhs, rhs in
            let lhsPriority = lhs.summaryPriority ?? Int.max
            let rhsPriority = rhs.summaryPriority ?? Int.max

            if lhsPriority != rhsPriority {
                return lhsPriority < rhsPriority
            }

            return false
        }
    }
}

protocol CursorCommandRunning: Sendable {
    func runQuotaScript() async throws -> String
}

struct CursorScriptRunner: CursorCommandRunning {
    func runQuotaScript() async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    let process = Process()
                    process.executableURL = URL(fileURLWithPath: "/bin/bash")
                    process.arguments = [try resolveScriptPath()]

                    let stdoutPipe = Pipe()
                    let stderrPipe = Pipe()
                    process.standardOutput = stdoutPipe
                    process.standardError = stderrPipe

                    try process.run()
                    process.waitUntilExit()

                    let stdout = String(data: stdoutPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                    let stderr = String(data: stderrPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""

                    guard process.terminationStatus == 0 else {
                        throw CursorScriptError.executionFailed(stderr.isEmpty ? stdout : stderr)
                    }

                    let trimmed = stdout.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else {
                        throw CursorScriptError.executionFailed("Cursor script returned empty output.")
                    }

                    continuation.resume(returning: trimmed)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func resolveScriptPath() throws -> String {
        let fileManager = FileManager.default

        if let explicit = ProcessInfo.processInfo.environment["CURSOR_QUOTA_SCRIPT"],
           fileManager.isExecutableFile(atPath: explicit) {
            return explicit
        }

        let cwdCandidate = URL(fileURLWithPath: fileManager.currentDirectoryPath)
            .appendingPathComponent("cursor_quota.sh")
            .path
        if fileManager.isExecutableFile(atPath: cwdCandidate) {
            return cwdCandidate
        }

        let sourceRootCandidate = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // Providers
            .deletingLastPathComponent() // AIUsageTrackerApp
            .deletingLastPathComponent() // Sources
            .appendingPathComponent("cursor_quota.sh")
            .path
        if fileManager.isExecutableFile(atPath: sourceRootCandidate) {
            return sourceRootCandidate
        }

        throw CursorScriptError.scriptNotFound(
            "Unable to find executable cursor_quota.sh. Set CURSOR_QUOTA_SCRIPT or run from the project root."
        )
    }
}

enum CursorScriptError: LocalizedError {
    case scriptNotFound(String)
    case executionFailed(String)

    var errorDescription: String? {
        switch self {
        case let .scriptNotFound(message):
            return message
        case let .executionFailed(message):
            return message.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
}

private struct CursorScriptPayload: Decodable {
    let status: String?
    let message: String?
    let accountLabel: String?
    let dashboardURL: URL?
    let metrics: [CursorScriptMetric]

    private enum CodingKeys: String, CodingKey {
        case status
        case message
        case accountLabel
        case dashboardURL
        case metrics
    }
}

private struct CursorScriptMetric: Decodable {
    let id: String
    let title: String
    let remainingPercent: Double?
    let usedPercent: Double?
    let detailText: String?
    let resetAt: String?

    func toUsageMetric() -> UsageMetric {
        UsageMetric(
            id: id,
            title: title,
            usedPercent: usedPercent,
            remainingPercent: remainingPercent,
            detailText: detailText,
            resetAt: parseDate(resetAt),
            summaryPriority: summaryPriority
        )
    }

    private var summaryPriority: Int? {
        let normalizedID = id.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        switch normalizedID {
        case "cursor-total":
            return 0
        case "cursor-auto":
            return 1
        case "cursor-api", "api-usage":
            return 2
        case "monthly-spend":
            return 0
        default:
            break
        }

        let normalizedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let normalizedDetail = detailText?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""

        if normalizedID.contains("included")
            || normalizedID.contains("spend")
            || normalizedTitle.contains("included usage budget")
            || normalizedTitle.contains("included usage")
            || normalizedTitle.contains("total usage")
            || normalizedDetail.contains("included usage") {
            return 3
        }

        return nil
    }

    private func parseDate(_ raw: String?) -> Date? {
        guard let raw, !raw.isEmpty else { return nil }

        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = isoFormatter.date(from: raw) {
            return date
        }

        let fallback = ISO8601DateFormatter()
        return fallback.date(from: raw)
    }
}
