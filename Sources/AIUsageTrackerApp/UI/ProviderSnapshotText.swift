import Foundation

@MainActor
struct ProviderSnapshotText {
    enum DiagnosticVisibility {
        case actionableOnly
        case detailed
    }

    static func summary(
        for snapshot: UsageSnapshot,
        settings: SettingsStore? = nil,
        displayOptions: UsageSnapshotDisplayOptions? = nil
    ) -> String {
        UsageSnapshotPresentation(snapshot: snapshot, settings: settings, displayOptions: displayOptions).summaryText()
    }

    static func diagnostic(
        for snapshot: UsageSnapshot,
        visibility: DiagnosticVisibility,
        settings: SettingsStore? = nil,
        displayOptions: UsageSnapshotDisplayOptions? = nil
    ) -> String? {
        let presentation = UsageSnapshotPresentation(
            snapshot: snapshot,
            settings: settings,
            displayOptions: displayOptions
        )
        switch visibility {
        case .detailed:
            return presentation.diagnosticText(visibility: .detailed)
        case .actionableOnly:
            return presentation.diagnosticText(visibility: .actionableOnly)
        }
    }
}
