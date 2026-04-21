import SwiftUI

struct MenuBarSettingsView: View {
    @ObservedObject var appState: AppState

    var body: some View {
        Form {
            Section {
                Picker("Text style", selection: binding(
                    get: { appState.settings.menuBarTextStyle },
                    set: { appState.settings.menuBarTextStyle = $0 }
                )) {
                    Text("Minimal").tag(SettingsStore.MenuBarTextStyle.minimal)
                    Text("Short").tag(SettingsStore.MenuBarTextStyle.short)
                    Text("Full").tag(SettingsStore.MenuBarTextStyle.full)
                }
                .pickerStyle(.segmented)
            } header: {
                Text("Menu Bar Text")
            } footer: {
                Text(styleDescription)
            }

            Section {
                LabeledContent("Current label") {
                    Text(appState.menuBarLabelText)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.trailing)
                }

                LabeledContent("Examples") {
                    VStack(alignment: .trailing, spacing: 4) {
                        Text("Minimal: 42 · 180/500 · 74")
                        Text("Short: Cdx 42 · Cop 180/500 · Cur 74")
                        Text("Full: Codex 42% · Copilot 180/500 · Cursor 74%")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
                }
            } header: {
                Text("Preview")
            } footer: {
                Text("The menu bar always follows enabled provider order: Codex · Copilot · Cursor.")
            }
        }
        .formStyle(.grouped)
    }

    private var styleDescription: String {
        switch appState.settings.menuBarTextStyle {
        case .minimal:
            return "Only values are shown. Best when you want the smallest possible menu bar footprint."
        case .short:
            return "Shows short provider labels plus values. This is the default and usually the best balance."
        case .full:
            return "Shows full provider names and values. Best when you want maximum clarity."
        }
    }

    private func binding<Value>(
        get: @escaping @MainActor @Sendable () -> Value,
        set: @escaping @MainActor @Sendable (Value) -> Void
    ) -> Binding<Value> {
        Binding(get: get, set: set)
    }
}
