import Foundation

struct CodexStatusParser {
    static func parseQuota(accountOutput: String, rateLimitsOutput: String) -> ParsedCodexStatus? {
        guard let accountData = accountOutput.data(using: .utf8),
              let rateLimitsData = rateLimitsOutput.data(using: .utf8) else {
            return ParsedCodexStatus(
                status: .error,
                metrics: [],
                accountLabel: nil,
                diagnosticMessage: "Failed to convert JSON strings to data. Account: \(accountOutput.prefix(200)), RateLimits: \(rateLimitsOutput.prefix(200))"
            )
        }

        let decoder = JSONDecoder()
        let accountResponse: CodexAccountPayload
        let rateLimitsResponse: CodexRateLimitsPayload
        
        do {
            accountResponse = try decoder.decode(CodexAccountPayload.self, from: accountData)
        } catch {
            return ParsedCodexStatus(
                status: .error,
                metrics: [],
                accountLabel: nil,
                diagnosticMessage: "Failed to decode account JSON: \(error). Raw: \(accountOutput.prefix(300))"
            )
        }
        
        do {
            rateLimitsResponse = try decoder.decode(CodexRateLimitsPayload.self, from: rateLimitsData)
        } catch {
            return ParsedCodexStatus(
                status: .error,
                metrics: [],
                accountLabel: nil,
                diagnosticMessage: "Failed to decode rateLimits JSON: \(error). Raw: \(rateLimitsOutput.prefix(300))"
            )
        }

        let quotaSnapshot = CodexStructuredQuotaSnapshot(account: accountResponse.account, rateLimits: rateLimitsResponse)
        let metrics = quotaSnapshot.metrics
        let accountLabel = quotaSnapshot.accountLabel
        let status: ProviderStatus

        if accountResponse.requiresOpenAIAuth, accountResponse.account == nil {
            status = .requiresAuthentication
        } else if !metrics.isEmpty || accountResponse.account != nil {
            status = .available
        } else {
            status = .requiresAuthentication
        }

        if metrics.isEmpty {
            let debugInfo = "Account parsed OK. RateLimits: rateLimits=\(rateLimitsResponse.rateLimits != nil), byLimitId=\(rateLimitsResponse.rateLimitsByLimitId?.keys.joined(separator: ",") ?? "nil")"
            let windowInfo: String
            if let rl = rateLimitsResponse.rateLimits {
                windowInfo = "primary=\(rl.primary != nil), secondary=\(rl.secondary != nil), primaryDur=\(rl.primary?.windowDurationMins ?? -1), secondaryDur=\(rl.secondary?.windowDurationMins ?? -1)"
            } else {
                windowInfo = "no root rateLimits"
            }
            return ParsedCodexStatus(
                status: status,
                metrics: [],
                accountLabel: accountLabel,
                diagnosticMessage: "No metrics extracted. \(debugInfo). \(windowInfo). Raw rateLimits: \(rateLimitsOutput.prefix(400))"
            )
        }

        let diagnostic = [
            "Live provider integration via local Codex auth discovery, app-server account/rate-limit RPC, and `codex login status` fallback.",
            quotaSnapshot.diagnosticMessage
        ]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")

        return ParsedCodexStatus(
            status: status,
            metrics: metrics,
            accountLabel: accountLabel,
            diagnosticMessage: diagnostic.isEmpty ? nil : diagnostic
        )
    }

    static func parse(_ output: String) -> ParsedCodexStatus {
        let cleanedOutput = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedOutput.isEmpty else {
            return ParsedCodexStatus(
                status: .available,
                metrics: [],
                accountLabel: nil,
                diagnosticMessage: "Codex login status returned no usage details."
            )
        }

        if let jsonStatus = parseJSON(cleanedOutput) {
            return jsonStatus
        }

        return parsePlainText(cleanedOutput)
    }

    private static func parseJSON(_ output: String) -> ParsedCodexStatus? {
        guard let data = output.data(using: .utf8) else {
            return nil
        }

        if let payload = try? JSONDecoder().decode(CodexCLIStatusPayload.self, from: data) {
            return payload.toParsedStatus(rawOutput: output)
        }

        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        return CodexCLIStatusPayload.bestEffortDecode(from: object)?.toParsedStatus(rawOutput: output)
    }

    private static func parsePlainText(_ cleanedOutput: String) -> ParsedCodexStatus {
        let lines = cleanedOutput
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let lowerOutput = cleanedOutput.lowercased()
        let accountLabel = bestAccountLabel(from: lines)
        var metrics = usageMetrics(from: lines)

        if metrics.isEmpty, lowerOutput.contains("logged in") {
            metrics.append(
                UsageMetric(
                    id: "authenticated-session",
                    title: "Authenticated Session",
                    usedPercent: 0,
                    remainingPercent: 100,
                    detailText: "Codex CLI reports an active login session",
                    resetAt: nil
                )
            )
        }

        let status = inferredStatus(from: lowerOutput, hasMetrics: !metrics.isEmpty)
        let diagnostic = metrics.isEmpty
            ? "CLI status is available, but no structured usage quota could be parsed from: \(cleanedOutput)"
            : lines.joined(separator: "\n")

        return ParsedCodexStatus(
            status: status,
            metrics: metrics,
            accountLabel: accountLabel ?? (lines.isEmpty ? nil : lines.first),
            diagnosticMessage: diagnostic
        )
    }

    private static func inferredStatus(from lowerOutput: String, hasMetrics: Bool) -> ProviderStatus {
        if lowerOutput.contains("not logged in") || lowerOutput.contains("login required") || lowerOutput.contains("reauth") {
            return .requiresAuthentication
        }
        if lowerOutput.contains("logged in") || hasMetrics {
            return .available
        }
        return .requiresAuthentication
    }

    private static func usageMetrics(from lines: [String]) -> [UsageMetric] {
        lines.compactMap { line in
            guard let percent = firstPercent(in: line) else {
                return nil
            }

            let title = metricTitle(from: line)
            return UsageMetric(
                id: slugifiedTitle(title),
                title: title,
                usedPercent: max(0, min(100, 100 - percent)),
                remainingPercent: max(0, min(100, percent)),
                detailText: line,
                resetAt: firstDate(in: line)
            )
        }
    }

    private static func metricTitle(from line: String) -> String {
        let prefix = line
            .split(separator: ":", maxSplits: 1)
            .first
            .map(String.init)?
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if let prefix, !prefix.isEmpty, firstPercent(in: prefix) == nil {
            return prefix
        }

        return "Usage Remaining"
    }

    private static func bestAccountLabel(from lines: [String]) -> String? {
        lines.first { line in
            let lower = line.lowercased()
            return lower.contains("@") || lower.contains("plan") || lower.contains("account") || lower.contains("team")
        }
    }

    private static func firstPercent(in text: String) -> Double? {
        let pattern = #"(\d{1,3}(?:\.\d+)?)\s*%"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return nil
        }

        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              let valueRange = Range(match.range(at: 1), in: text),
              let value = Double(text[valueRange]) else {
            return nil
        }

        return value
    }

    private static func firstDate(in text: String) -> Date? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) else {
            return nil
        }

        let range = NSRange(text.startIndex..., in: text)
        return detector.firstMatch(in: text, range: range)?.date
    }

    static func slugifiedTitle(_ title: String) -> String {
        let lowered = title.lowercased()
        let pattern = #"[^a-z0-9]+"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return lowered
        }

        let range = NSRange(lowered.startIndex..., in: lowered)
        let slug = regex.stringByReplacingMatches(in: lowered, range: range, withTemplate: "-")
        return slug.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    }
}

private struct CodexAccountPayload: Decodable {
    let account: CodexAccountPayloadAccount?
    let requiresOpenAIAuth: Bool

    private enum CodingKeys: String, CodingKey {
        case account
        case requiresOpenAIAuth = "requiresOpenaiAuth"
    }
}

private struct CodexAccountPayloadAccount: Decodable {
    let type: String?
    let email: String?
    let planType: String?

    var displayLabel: String? {
        [email, planType?.capitalized, type?.capitalized]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .uniqued()
            .joined(separator: " · ")
            .nilIfEmpty
    }
}

private struct CodexRateLimitsPayload: Decodable {
    let rateLimits: CodexRateLimitPayload?
    let rateLimitsByLimitId: [String: CodexRateLimitPayload]?
}

private struct CodexStructuredQuotaSnapshot {
    let account: CodexAccountPayloadAccount?
    let rateLimits: CodexRateLimitsPayload

    var metrics: [UsageMetric] {
        orderedSources
            .flatMap(\.orderedMetrics)
            .stableUnique(by: \.id)
    }

    var accountLabel: String? {
        account?.displayLabel ?? preferredRateLimit?.displayLabel
    }

    var diagnosticMessage: String? {
        orderedSources
            .compactMap(\.diagnosticMessage)
            .stableUnique()
            .joined(separator: "\n")
            .nilIfEmpty
    }

    private var preferredRateLimit: CodexRateLimitPayload? {
        orderedSources.first
    }

    private var orderedSources: [CodexRateLimitPayload] {
        var sources: [CodexRateLimitPayload] = []

        if let codex = rateLimits.rateLimitsByLimitId?["codex"] {
            sources.append(codex)
        }
        if let root = rateLimits.rateLimits {
            sources.append(root)
        }
        if let byLimit = rateLimits.rateLimitsByLimitId {
            let remaining = byLimit
                .sorted { $0.key < $1.key }
                .map(\.value)
            sources.append(contentsOf: remaining)
        }

        return sources.stableUnique(by: \.sourceIdentity)
    }
}

private struct CodexRateLimitPayload: Decodable {
    let limitId: String?
    let limitName: String?
    let planType: String?
    let primary: CodexRateLimitWindow?
    let secondary: CodexRateLimitWindow?

    var sourceIdentity: String {
        [limitId, limitName, planType]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "|")
            .nilIfEmpty ?? [
                primary?.descriptor.idSuffix,
                secondary?.descriptor.idSuffix
            ]
            .compactMap { $0 }
            .joined(separator: "|")
    }

    var displayLabel: String? {
        [limitName, planType?.capitalized]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
            .nilIfEmpty
    }

    var orderedMetrics: [UsageMetric] {
        orderedWindows
            .compactMap { metric(for: $0) }
            .sorted(by: CodexMetricOrdering.sort)
    }

    private var orderedWindows: [CodexRateLimitWindow] {
        [primary, secondary]
            .compactMap { $0 }
            .sorted(by: CodexRateLimitWindow.sortForDisplay)
    }

    var diagnosticMessage: String? {
        orderedMetrics
            .compactMap(\.detailText)
            .joined(separator: "\n")
            .nilIfEmpty
    }

    private func metric(for window: CodexRateLimitWindow?) -> UsageMetric? {
        guard let window, window.isMeaningful else {
            return nil
        }

        let descriptor = window.descriptor
        return UsageMetric(
            id: stableMetricID(for: descriptor),
            title: descriptor.title,
            usedPercent: window.normalizedUsedPercent,
            remainingPercent: window.normalizedRemainingPercent,
            detailText: window.detailText(title: descriptor.title, planType: planType, limitName: limitName),
            resetAt: window.resetDate
        )
    }

    private func stableMetricID(for descriptor: CodexQuotaDescriptor) -> String {
        let base = (limitId ?? limitName ?? "codex").trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedBase = base.isEmpty ? "codex" : CodexStatusParser.slugifiedTitle(base)
        return "\(normalizedBase)-\(descriptor.idSuffix)"
    }
}

private struct CodexRateLimitWindow: Decodable {
    let usedPercent: Double?
    let resetsAt: Int?
    let windowDurationMins: Int?

    private enum CodingKeys: String, CodingKey {
        case usedPercent
        case resetsAt
        case windowDurationMins
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let intValue = try? container.decode(Int.self, forKey: .usedPercent) {
            usedPercent = Double(intValue)
        } else {
            usedPercent = try container.decodeIfPresent(Double.self, forKey: .usedPercent)
        }
        resetsAt = try container.decodeIfPresent(Int.self, forKey: .resetsAt)
        if let intValue = try? container.decode(Int.self, forKey: .windowDurationMins) {
            windowDurationMins = intValue
        } else if let int64Value = try? container.decode(Int64.self, forKey: .windowDurationMins) {
            windowDurationMins = Int(int64Value)
        } else {
            windowDurationMins = nil
        }
    }

    var resetDate: Date? {
        guard let resetsAt else {
            return nil
        }
        return Date(timeIntervalSince1970: TimeInterval(resetsAt))
    }

    var normalizedUsedPercent: Double? {
        guard let usedPercent else {
            return nil
        }
        return max(0, min(100, usedPercent))
    }

    var normalizedRemainingPercent: Double? {
        guard let normalizedUsedPercent else {
            return nil
        }
        return max(0, min(100, 100 - normalizedUsedPercent))
    }

    var isMeaningful: Bool {
        descriptor.isNamedQuota && (normalizedUsedPercent != nil || resetDate != nil)
    }

    var descriptor: CodexQuotaDescriptor {
        CodexQuotaDescriptor(durationMinutes: windowDurationMins)
    }

    func detailText(title: String, planType: String?, limitName: String?) -> String {
        var components: [String] = []

        if let remaining = normalizedRemainingPercent, let used = normalizedUsedPercent {
            components.append("\(title): \(Self.percentString(remaining)) remaining (\(Self.percentString(used)) used)")
        } else if let remaining = normalizedRemainingPercent {
            components.append("\(title): \(Self.percentString(remaining)) remaining")
        } else if let used = normalizedUsedPercent {
            components.append("\(title): \(Self.percentString(used)) used")
        } else {
            components.append(title)
        }

        if let durationDescription = descriptor.windowDescription {
            components.append(durationDescription)
        }

        if let resetDate {
            let formatter = RelativeDateTimeFormatter()
            formatter.unitsStyle = .full
            components.append("resets \(formatter.localizedString(for: resetDate, relativeTo: Date()))")
        }

        if let planType, !planType.isEmpty {
            components.append("plan: \(planType.capitalized)")
        }

        if let limitName, !limitName.isEmpty {
            components.append("limit: \(limitName)")
        }

        return components.joined(separator: " · ")
    }

    static func sortForDisplay(_ lhs: CodexRateLimitWindow, _ rhs: CodexRateLimitWindow) -> Bool {
        let lhsPriority = lhs.descriptor.displayPriority
        let rhsPriority = rhs.descriptor.displayPriority
        if lhsPriority != rhsPriority {
            return lhsPriority < rhsPriority
        }

        let lhsReset = lhs.resetDate ?? .distantFuture
        let rhsReset = rhs.resetDate ?? .distantFuture
        if lhsReset != rhsReset {
            return lhsReset < rhsReset
        }

        let lhsUsed = lhs.normalizedUsedPercent ?? -1
        let rhsUsed = rhs.normalizedUsedPercent ?? -1
        if lhsUsed != rhsUsed {
            return lhsUsed > rhsUsed
        }

        return (lhs.windowDurationMins ?? Int.max) < (rhs.windowDurationMins ?? Int.max)
    }

    private static func percentString(_ value: Double) -> String {
        if value.rounded() == value {
            return "\(Int(value))%"
        }
        return String(format: "%.1f%%", value)
    }
}

private enum CodexMetricOrdering {
    static func sort(_ lhs: UsageMetric, _ rhs: UsageMetric) -> Bool {
        let lhsPriority = priority(for: lhs.title)
        let rhsPriority = priority(for: rhs.title)
        if lhsPriority != rhsPriority {
            return lhsPriority < rhsPriority
        }
        return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
    }

    private static func priority(for title: String) -> Int {
        switch title.lowercased() {
        case "5-hour quota":
            return 0
        case "weekly quota":
            return 1
        default:
            return 2
        }
    }
}

private struct CodexQuotaDescriptor {
    let title: String
    let idSuffix: String
    let windowDescription: String?
    let isNamedQuota: Bool
    let displayPriority: Int

    init(durationMinutes: Int?) {
        switch durationMinutes {
        case 300:
            title = "5-hour quota"
            idSuffix = "5-hour-quota"
            windowDescription = "window: 5 hours"
            isNamedQuota = true
            displayPriority = 0
        case 10_080:
            title = "Weekly quota"
            idSuffix = "weekly-quota"
            windowDescription = "window: 1 week"
            isNamedQuota = true
            displayPriority = 1
        case let minutes? where minutes > 0:
            title = "\(minutes)-minute quota"
            idSuffix = "\(minutes)-minute-quota"
            windowDescription = "window: \(minutes) min"
            isNamedQuota = false
            displayPriority = 2
        default:
            title = "Usage quota"
            idSuffix = "usage-quota"
            windowDescription = nil
            isNamedQuota = false
            displayPriority = 3
        }
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}

private extension Array where Element: Hashable {
    func stableUnique() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}

private extension Array {
    func stableUnique<Value: Hashable>(by keyPath: KeyPath<Element, Value>) -> [Element] {
        var seen = Set<Value>()
        return filter { seen.insert($0[keyPath: keyPath]).inserted }
    }
}

private extension Array where Element == String {
    func uniqued() -> [String] {
        stableUnique()
    }
}

private struct CodexCLIStatusPayload: Codable, Sendable {
    let loggedIn: Bool?
    let accountLabel: String?
    let metrics: [Metric]
    let diagnosticMessage: String?

    struct Metric: Codable, Sendable {
        let id: String?
        let title: String
        let remainingPercent: Double?
        let usedPercent: Double?
        let detailText: String?
        let resetAt: Date?
    }

    enum CodingKeys: String, CodingKey {
        case loggedIn = "logged_in"
        case accountLabel = "account_label"
        case metrics
        case diagnosticMessage = "diagnostic_message"
    }

    func toParsedStatus(rawOutput: String) -> ParsedCodexStatus {
        let normalizedMetrics = metrics.map {
            let title = $0.title.isEmpty ? "Usage Remaining" : $0.title
            return UsageMetric(
                id: $0.id ?? CodexStatusParser.slugifiedTitle(title),
                title: title,
                usedPercent: normalizedUsedPercent(used: $0.usedPercent, remaining: $0.remainingPercent),
                remainingPercent: normalizedRemainingPercent(used: $0.usedPercent, remaining: $0.remainingPercent),
                detailText: $0.detailText,
                resetAt: $0.resetAt
            )
        }

        let status: ProviderStatus
        if loggedIn == false {
            status = .requiresAuthentication
        } else if loggedIn == true || !normalizedMetrics.isEmpty {
            status = .available
        } else {
            status = .requiresAuthentication
        }

        return ParsedCodexStatus(
            status: status,
            metrics: normalizedMetrics,
            accountLabel: accountLabel,
            diagnosticMessage: diagnosticMessage ?? rawOutput
        )
    }

    static func bestEffortDecode(from object: [String: Any]) -> CodexCLIStatusPayload? {
        let metricObjects = object["metrics"] as? [[String: Any]] ?? []
        let formatter = ISO8601DateFormatter()

        return CodexCLIStatusPayload(
            loggedIn: object["logged_in"] as? Bool,
            accountLabel: object["account_label"] as? String,
            metrics: metricObjects.compactMap { metric in
                guard let title = metric["title"] as? String else {
                    return nil
                }

                let resetAt = (metric["reset_at"] as? String).flatMap(formatter.date)
                return Metric(
                    id: metric["id"] as? String,
                    title: title,
                    remainingPercent: metric["remaining_percent"] as? Double,
                    usedPercent: metric["used_percent"] as? Double,
                    detailText: metric["detail_text"] as? String,
                    resetAt: resetAt
                )
            },
            diagnosticMessage: object["diagnostic_message"] as? String
        )
    }

    private func normalizedRemainingPercent(used: Double?, remaining: Double?) -> Double? {
        if let remaining {
            return max(0, min(100, remaining))
        }
        if let used {
            return max(0, min(100, 100 - used))
        }
        return nil
    }

    private func normalizedUsedPercent(used: Double?, remaining: Double?) -> Double? {
        if let used {
            return max(0, min(100, used))
        }
        if let remaining {
            return max(0, min(100, 100 - remaining))
        }
        return nil
    }
}

struct ParsedCodexStatus: Sendable {
    let status: ProviderStatus
    let metrics: [UsageMetric]
    let accountLabel: String?
    let diagnosticMessage: String?
}
