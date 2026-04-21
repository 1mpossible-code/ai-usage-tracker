import Foundation
import SwiftUI

extension SettingsStore.CopilotDisplayFormat {
    var summarySelection: UsageMetric.SummarySelection {
        switch self {
        case .fraction:
            return .copilotFraction
        case .percentage:
            return .copilotPercent
        }
    }
}

extension SettingsStore.CodexSummaryMetric {
    var summarySelection: UsageMetric.SummarySelection {
        switch self {
        case .fiveHour:
            return .codexFiveHour
        case .weekly:
            return .codexWeekly
        }
    }
}

extension SettingsStore.CursorSummaryMetric {
    var summarySelection: UsageMetric.SummarySelection {
        switch self {
        case .total:
            return .cursorTotal
        case .auto:
            return .cursorAuto
        case .api:
            return .cursorAPI
        }
    }
}

@MainActor
final class SettingsStore: ObservableObject {
    enum CopilotDisplayFormat: String, CaseIterable, Codable, Identifiable {
        case fraction
        case percentage

        var id: String { rawValue }
    }

    enum CodexSummaryMetric: String, CaseIterable, Codable, Identifiable {
        case fiveHour
        case weekly

        var id: String { rawValue }
    }

    enum CursorSummaryMetric: String, CaseIterable, Codable, Identifiable {
        case total
        case auto
        case api

        var id: String { rawValue }
    }

    enum MenuBarDisplayMode: String, CaseIterable, Codable, Identifiable {
        case iconOnly
        case iconAndSummary
        case selectedProviderOnly
        case detailsOnClick

        var id: String { rawValue }

        var showsMenuBarSummary: Bool {
            switch self {
            case .iconOnly, .detailsOnClick:
                return false
            case .iconAndSummary, .selectedProviderOnly:
                return true
            }
        }
    }

    enum SummaryFormat: String, CaseIterable, Codable, Identifiable {
        case lowestRemaining
        case compactProviders
        case selectedProvider

        var id: String { rawValue }
    }

    enum MenuBarTextStyle: String, CaseIterable, Codable, Identifiable {
        case minimal
        case short
        case full

        var id: String { rawValue }
    }

    private enum Keys {
        static let launchAtLogin = "settings.launchAtLogin"
        static let refreshInterval = "settings.refreshInterval"
        static let notificationsEnabled = "settings.notificationsEnabled"
        static let menuBarDisplayMode = "settings.menuBarDisplayMode"
        static let summaryFormat = "settings.summaryFormat"
        static let selectedSummaryProvider = "settings.selectedSummaryProvider"
        static let enabledProviders = "settings.enabledProviders"
        static let providersShownInSummary = "settings.providersShownInSummary"
        static let providerOrder = "settings.providerOrder"
        static let debugLoggingEnabled = "settings.debugLoggingEnabled"
        static let menuBarTextStyle = "settings.menuBarTextStyle"
        static let copilotDisplayFormat = "settings.copilotDisplayFormat"
        static let codexSummaryMetric = "settings.codexSummaryMetric"
        static let cursorSummaryMetric = "settings.cursorSummaryMetric"
    }

    private let defaults: UserDefaults

    @Published var launchAtLogin: Bool {
        didSet { defaults.set(launchAtLogin, forKey: Keys.launchAtLogin) }
    }

    @Published var refreshInterval: TimeInterval {
        didSet { defaults.set(refreshInterval, forKey: Keys.refreshInterval) }
    }

    @Published var notificationsEnabled: Bool {
        didSet { defaults.set(notificationsEnabled, forKey: Keys.notificationsEnabled) }
    }

    @Published var menuBarDisplayMode: MenuBarDisplayMode {
        didSet { defaults.set(menuBarDisplayMode.rawValue, forKey: Keys.menuBarDisplayMode) }
    }

    @Published var summaryFormat: SummaryFormat {
        didSet { defaults.set(summaryFormat.rawValue, forKey: Keys.summaryFormat) }
    }

    @Published var selectedSummaryProvider: ProviderID? {
        didSet { defaults.set(selectedSummaryProvider?.rawValue, forKey: Keys.selectedSummaryProvider) }
    }

    @Published var enabledProviders: [ProviderID] {
        didSet { defaults.set(enabledProviders.map(\.rawValue), forKey: Keys.enabledProviders) }
    }

    @Published var providersShownInSummary: [ProviderID] {
        didSet { defaults.set(providersShownInSummary.map(\.rawValue), forKey: Keys.providersShownInSummary) }
    }

    @Published var providerOrder: [ProviderID] {
        didSet { defaults.set(providerOrder.map(\.rawValue), forKey: Keys.providerOrder) }
    }

    @Published var debugLoggingEnabled: Bool {
        didSet { defaults.set(debugLoggingEnabled, forKey: Keys.debugLoggingEnabled) }
    }

    @Published var menuBarTextStyle: MenuBarTextStyle {
        didSet { defaults.set(menuBarTextStyle.rawValue, forKey: Keys.menuBarTextStyle) }
    }

    @Published var copilotDisplayFormat: CopilotDisplayFormat {
        didSet { defaults.set(copilotDisplayFormat.rawValue, forKey: Keys.copilotDisplayFormat) }
    }

    @Published var codexSummaryMetric: CodexSummaryMetric {
        didSet { defaults.set(codexSummaryMetric.rawValue, forKey: Keys.codexSummaryMetric) }
    }

    @Published var cursorSummaryMetric: CursorSummaryMetric {
        didSet { defaults.set(cursorSummaryMetric.rawValue, forKey: Keys.cursorSummaryMetric) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        launchAtLogin = defaults.object(forKey: Keys.launchAtLogin) as? Bool ?? false
        refreshInterval = defaults.object(forKey: Keys.refreshInterval) as? TimeInterval ?? 300
        notificationsEnabled = defaults.object(forKey: Keys.notificationsEnabled) as? Bool ?? false
        menuBarDisplayMode = MenuBarDisplayMode(rawValue: defaults.string(forKey: Keys.menuBarDisplayMode) ?? "") ?? .iconOnly
        summaryFormat = SummaryFormat(rawValue: defaults.string(forKey: Keys.summaryFormat) ?? "") ?? .lowestRemaining
        selectedSummaryProvider = ProviderID(rawValue: defaults.string(forKey: Keys.selectedSummaryProvider) ?? "")
        enabledProviders = Self.decodeProviderList(defaults.array(forKey: Keys.enabledProviders)) ?? ProviderID.allCases
        providersShownInSummary = Self.decodeProviderList(defaults.array(forKey: Keys.providersShownInSummary)) ?? ProviderID.allCases
        providerOrder = Self.decodeProviderList(defaults.array(forKey: Keys.providerOrder)) ?? ProviderID.allCases
        debugLoggingEnabled = defaults.object(forKey: Keys.debugLoggingEnabled) as? Bool ?? false
        menuBarTextStyle = MenuBarTextStyle(rawValue: defaults.string(forKey: Keys.menuBarTextStyle) ?? "") ?? .short
        copilotDisplayFormat = CopilotDisplayFormat(rawValue: defaults.string(forKey: Keys.copilotDisplayFormat) ?? "") ?? .fraction
        codexSummaryMetric = CodexSummaryMetric(rawValue: defaults.string(forKey: Keys.codexSummaryMetric) ?? "") ?? .fiveHour
        cursorSummaryMetric = CursorSummaryMetric(rawValue: defaults.string(forKey: Keys.cursorSummaryMetric) ?? "") ?? .total

        normalizeProviderCollections()
        normalizeProviderDisplaySettings()
    }

    func isProviderEnabled(_ provider: ProviderID) -> Bool {
        enabledProviders.contains(provider)
    }

    func setProvider(_ provider: ProviderID, enabled: Bool) {
        if enabled {
            if !enabledProviders.contains(provider) {
                enabledProviders.append(provider)
            }
        } else {
            enabledProviders.removeAll { $0 == provider }
            providersShownInSummary.removeAll { $0 == provider }
            if selectedSummaryProvider == provider {
                selectedSummaryProvider = enabledProviders.first(where: { $0 != provider })
            }
        }

        normalizeProviderCollections()
    }

    func isProviderShownInSummary(_ provider: ProviderID) -> Bool {
        providersShownInSummary.contains(provider)
    }

    func setProvider(_ provider: ProviderID, shownInSummary: Bool) {
        if shownInSummary {
            if !providersShownInSummary.contains(provider) {
                providersShownInSummary.append(provider)
            }
            if !enabledProviders.contains(provider) {
                enabledProviders.append(provider)
            }
        } else {
            providersShownInSummary.removeAll { $0 == provider }
        }

        normalizeProviderCollections()
    }

    func moveProviders(fromOffsets offsets: IndexSet, toOffset destination: Int) {
        providerOrder.move(fromOffsets: offsets, toOffset: destination)
        normalizeProviderCollections()
    }

    func orderedEnabledProviders() -> [ProviderID] {
        providerOrder.filter(enabledProviders.contains)
    }

    func orderedSummaryProviders() -> [ProviderID] {
        providerOrder.filter { providersShownInSummary.contains($0) && enabledProviders.contains($0) }
    }

    func summarySelection(for provider: ProviderID) -> UsageMetric.SummarySelection {
        switch provider {
        case .codex:
            return codexSummaryMetric.summarySelection
        case .copilot:
            return copilotDisplayFormat.summarySelection
        case .cursor:
            return cursorSummaryMetric.summarySelection
        }
    }

    private func normalizeProviderCollections() {
        enabledProviders = Self.normalized(providerOrder: enabledProviders)
        providersShownInSummary = Self.normalized(providerOrder: providersShownInSummary)

        let fullOrder = Self.normalized(providerOrder: providerOrder)
        let missingProviders = ProviderID.allCases.filter { !fullOrder.contains($0) }
        providerOrder = fullOrder + missingProviders

        providersShownInSummary = providerOrder.filter { providersShownInSummary.contains($0) && enabledProviders.contains($0) }
        enabledProviders = providerOrder.filter(enabledProviders.contains)

        if let selectedSummaryProvider, !enabledProviders.contains(selectedSummaryProvider) {
            self.selectedSummaryProvider = providersShownInSummary.first ?? enabledProviders.first
        } else if selectedSummaryProvider == nil {
            selectedSummaryProvider = providersShownInSummary.first ?? enabledProviders.first
        }
    }

    private func normalizeProviderDisplaySettings() {
        copilotDisplayFormat = Self.normalizedEnum(
            copilotDisplayFormat,
            rawValue: defaults.string(forKey: Keys.copilotDisplayFormat),
            defaultValue: .fraction
        )
        codexSummaryMetric = Self.normalizedEnum(
            codexSummaryMetric,
            rawValue: defaults.string(forKey: Keys.codexSummaryMetric),
            defaultValue: .fiveHour
        )
        cursorSummaryMetric = Self.normalizedEnum(
            cursorSummaryMetric,
            rawValue: defaults.string(forKey: Keys.cursorSummaryMetric),
            defaultValue: .total
        )
    }

    private static func decodeProviderList(_ rawValues: [Any]?) -> [ProviderID]? {
        guard let strings = rawValues as? [String] else {
            return nil
        }
        return normalized(providerOrder: strings.compactMap(ProviderID.init(rawValue:)))
    }

    private static func normalized(providerOrder: [ProviderID]) -> [ProviderID] {
        var seen = Set<ProviderID>()
        return providerOrder.filter { seen.insert($0).inserted }
    }

    private static func normalizedEnum<Value: RawRepresentable>(
        _ currentValue: Value,
        rawValue: String?,
        defaultValue: Value
    ) -> Value where Value.RawValue == String {
        guard let rawValue else {
            return currentValue
        }

        return Value(rawValue: rawValue) ?? defaultValue
    }
}
