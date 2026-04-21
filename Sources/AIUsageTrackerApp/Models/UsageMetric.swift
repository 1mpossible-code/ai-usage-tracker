import Foundation

struct UsageMetric: Codable, Identifiable, Sendable {
    enum SummarySelection: String, Codable, Sendable {
        case automatic
        case codexFiveHour
        case codexWeekly
        case copilotFraction
        case copilotPercent
        case cursorTotal
        case cursorAuto
        case cursorAPI
    }

    let id: String
    let title: String
    let usedPercent: Double?
    let remainingPercent: Double?
    let detailText: String?
    let resetAt: Date?
    let summaryPriority: Int?

    init(
        id: String,
        title: String,
        usedPercent: Double?,
        remainingPercent: Double?,
        detailText: String?,
        resetAt: Date?,
        summaryPriority: Int? = nil
    ) {
        self.id = id
        self.title = title
        self.usedPercent = usedPercent
        self.remainingPercent = remainingPercent
        self.detailText = detailText
        self.resetAt = resetAt
        self.summaryPriority = summaryPriority
    }
}
