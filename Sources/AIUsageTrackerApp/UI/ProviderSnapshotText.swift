import Foundation

struct ProviderSnapshotText {
    enum DiagnosticVisibility {
        case actionableOnly
        case detailed
    }

    static func summary(for snapshot: UsageSnapshot) -> String {
        UsageSnapshotPresentation(snapshot: snapshot).summaryText()
    }

    static func diagnostic(for snapshot: UsageSnapshot, visibility: DiagnosticVisibility) -> String? {
        let presentation = UsageSnapshotPresentation(snapshot: snapshot)
        switch visibility {
        case .detailed:
            return presentation.diagnosticText(visibility: .detailed)
        case .actionableOnly:
            return presentation.diagnosticText(visibility: .actionableOnly)
        }
    }
}
