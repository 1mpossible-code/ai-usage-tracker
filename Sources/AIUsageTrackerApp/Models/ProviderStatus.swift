import Foundation

enum ProviderStatus: String, Codable, Sendable, CaseIterable {
    case idle
    case refreshing
    case available
    case unavailable
    case requiresAuthentication
    case error
}
