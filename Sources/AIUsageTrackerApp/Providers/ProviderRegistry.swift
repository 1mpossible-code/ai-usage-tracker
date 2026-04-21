import Foundation

/// Registry of supported providers.
///
/// Cursor and GitHub Copilot remain intentionally mocked until dedicated live
/// integrations are implemented. Keep the default registration explicit so
/// Codex changes do not silently swap these providers for live variants, and
/// preserve Codex's zero-argument default initializer so store/previews keep
/// building without custom dependency wiring.
struct ProviderRegistry: Sendable {
    private(set) var providers: [any UsageProvider]

    var codexProvider: (any UsageProvider)? {
        provider(for: .codex)
    }

    init(providers: [any UsageProvider] = [
        CodexProvider(),
        CursorProvider(),
        CopilotProvider(),
    ]) {
        self.providers = providers
    }

    var allProviders: [any UsageProvider] {
        providers
    }

    var enabledProviders: [any UsageProvider] {
        providers.filter(\.isEnabled)
    }

    func provider(for id: ProviderID) -> (any UsageProvider)? {
        providers.first { $0.id == id }
    }

    func providers(for ids: [ProviderID]) -> [any UsageProvider] {
        ids.compactMap(provider(for:))
    }
}
