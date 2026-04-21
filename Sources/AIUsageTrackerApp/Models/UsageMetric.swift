import Foundation

struct UsageMetric: Codable, Identifiable, Sendable {
    let id: String
    let title: String
    let usedPercent: Double?
    let remainingPercent: Double?
    let detailText: String?
    let resetAt: Date?
}
