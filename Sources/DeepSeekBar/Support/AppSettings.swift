// SPDX-License-Identifier: MIT
import Foundation
import Observation
import DeepSeekBarCore

@MainActor
@Observable
final class AppSettings {
    enum MenuBarStyle: String, CaseIterable, Identifiable {
        case todayBalance
        case balance
        case today
        case month

        var id: String { rawValue }
    }

    enum RefreshInterval: Int, CaseIterable, Identifiable {
        case one = 1
        case five = 5
        case fifteen = 15
        case thirty = 30

        var id: Int { rawValue }
        @MainActor var title: String { L10n.shared.str.refreshIntervalTitle(rawValue) }
        var seconds: TimeInterval { TimeInterval(rawValue * 60) }
    }

    enum Keys {
        static let menuBarStyle = "settings.menuBarStyle"
        static let refreshInterval = "settings.refreshInterval"
        static let refreshOnOpen = "settings.refreshOnOpen"
        static let lowBalanceEnabled = "settings.lowBalanceEnabled"
        static let lowBalanceThreshold = "settings.lowBalanceThreshold"
        static let dailySpendEnabled = "settings.dailySpendEnabled"
        static let dailySpendThreshold = "settings.dailySpendThreshold"
        static let launchAtLogin = "settings.launchAtLogin"
    }

    private let defaults: UserDefaults

    var menuBarStyle: MenuBarStyle {
        didSet { defaults.set(menuBarStyle.rawValue, forKey: Keys.menuBarStyle) }
    }

    var refreshInterval: RefreshInterval {
        didSet { defaults.set(refreshInterval.rawValue, forKey: Keys.refreshInterval) }
    }

    var refreshOnOpen: Bool {
        didSet { defaults.set(refreshOnOpen, forKey: Keys.refreshOnOpen) }
    }

    var lowBalanceEnabled: Bool {
        didSet { defaults.set(lowBalanceEnabled, forKey: Keys.lowBalanceEnabled) }
    }

    var lowBalanceThreshold: Double {
        didSet { defaults.set(lowBalanceThreshold, forKey: Keys.lowBalanceThreshold) }
    }

    var dailySpendEnabled: Bool {
        didSet { defaults.set(dailySpendEnabled, forKey: Keys.dailySpendEnabled) }
    }

    var dailySpendThreshold: Double {
        didSet { defaults.set(dailySpendThreshold, forKey: Keys.dailySpendThreshold) }
    }

    var launchAtLogin: Bool {
        didSet { defaults.set(launchAtLogin, forKey: Keys.launchAtLogin) }
    }

    /// UI language (persisted and observed by `L10n.shared`).
    var language: AppLanguage {
        get { L10n.shared.language }
        set { L10n.shared.language = newValue }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let styleRaw = defaults.string(forKey: Keys.menuBarStyle) ?? ""
        self.menuBarStyle = MenuBarStyle(rawValue: styleRaw) ?? .todayBalance
        let intervalRaw = defaults.object(forKey: Keys.refreshInterval) as? Int ?? 5
        self.refreshInterval = RefreshInterval(rawValue: intervalRaw) ?? .five
        self.refreshOnOpen = defaults.object(forKey: Keys.refreshOnOpen) as? Bool ?? true
        self.lowBalanceEnabled = defaults.object(forKey: Keys.lowBalanceEnabled) as? Bool ?? true
        self.lowBalanceThreshold = defaults.object(forKey: Keys.lowBalanceThreshold) as? Double ?? 10
        self.dailySpendEnabled = defaults.object(forKey: Keys.dailySpendEnabled) as? Bool ?? false
        self.dailySpendThreshold = defaults.object(forKey: Keys.dailySpendThreshold) as? Double ?? 20
        self.launchAtLogin = defaults.object(forKey: Keys.launchAtLogin) as? Bool ?? false
    }
}
