import Foundation

enum ProviderID: String, CaseIterable, Codable, Identifiable, Sendable {
    case codex
    case copilot
    case cursor

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .codex:
            "Codex"
        case .copilot:
            "Copilot"
        case .cursor:
            "Cursor"
        }
    }

    var shortName: String {
        switch self {
        case .codex:
            "Cdx"
        case .copilot:
            "GHC"
        case .cursor:
            "Cur"
        }
    }

    var compactLabel: String {
        switch self {
        case .codex:
            "Cdx"
        case .copilot:
            "Cop"
        case .cursor:
            "Cur"
        }
    }
}
