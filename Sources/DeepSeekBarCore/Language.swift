// SPDX-License-Identifier: MIT
import Foundation

/// UI language. Stored in UserDefaults by the app; core formatters take it as a parameter.
public enum AppLanguage: String, CaseIterable, Sendable {
    case zh
    case en
}
