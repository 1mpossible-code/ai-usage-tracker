import SwiftUI

struct MenuBarSettingsView: View {
    @ObservedObject var appState: AppState

    var body: some View {
        Form {
            Section {
                Text("The menu bar now always shows the enabled summary providers in a fixed order: Codex · Copilot · Cursor.")
                    .foregroundStyle(.secondary)

                Text("Use the Providers tab to decide which ones are enabled and which ones appear in the menu bar summary.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Behavior")
            }

            Section {
                LabeledContent("Current label") {
                    Text(appState.menuBarLabelText)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.trailing)
                }

                LabeledContent("Summary order") {
                    Text(summaryOrderText)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.trailing)
                }
            } header: {
                Text("Preview")
            } footer: {
                Text("Values are shown as Codex first, then Copilot, then Cursor, separated by dots.")
            }
        }
        .formStyle(.grouped)
    }

    private var summaryOrderText: String {
        let providers = appState.settings.orderedSummaryProviders()
        guard !providers.isEmpty else { return "None" }
        return providers.map(\.displayName).joined(separator: " · ")
    }
}
