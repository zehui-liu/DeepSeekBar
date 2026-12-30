// SPDX-License-Identifier: MIT
import Foundation

public enum UsageFormat {
    public static func currencySymbol(_ code: String) -> String {
        switch code.uppercased() {
        case "CNY", "RMB": return "¥"
        case "USD": return "$"
        case "EUR": return "€"
        case "GBP": return "£"
        default: return code.uppercased() + " "
        }
    }

    /// "¥42.10", "$1.20"
    public static func money(_ value: Decimal, currency: String = "CNY") -> String {
        currencySymbol(currency) + fixed(value, digits: 2)
    }

    /// Fixed number of fraction digits, no grouping, POSIX decimal point.
    public static func fixed(_ value: Decimal, digits: Int) -> String {
        let number = NSDecimalNumber(decimal: value)
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = digits
        formatter.maximumFractionDigits = digits
        return formatter.string(from: number) ?? String(format: "%.\(digits)f", number.doubleValue)
    }

    /// "24.24B", "1.24M", "820K", "512"
    public static func tokens(_ value: Int64) -> String {
        let v = Double(max(0, value))
        let units: [(unit: String, scale: Double)] = [
            ("T", 1_000_000_000_000),
            ("B", 1_000_000_000),
            ("M", 1_000_000),
        ]

        func trimmed(_ number: Double) -> String {
            var s = String(format: "%.2f", number)
            while s.hasSuffix("0") { s.removeLast() }
            if s.hasSuffix(".") { s.removeLast() }
            return s
        }

        for (index, entry) in units.enumerated() where v >= entry.scale {
            let scaled = v / entry.scale
            if scaled < 999.995 {
                return trimmed(scaled) + entry.unit
            }
            // Values that round up to 1000 of a unit promote to the next larger unit;
            // the top unit just formats in place (never recurses, so no stack overflow).
            let targetIndex = max(index - 1, 0)
            return trimmed(v / units[targetIndex].scale) + units[targetIndex].unit
        }
        if v >= 1_000 {
            let k = (v / 1_000).rounded()
            if k >= 1_000 { return tokens(Int64(k) * 1_000) } // e.g. 999_600 → "1M"; bounded, next call hits the M unit.
            return String(format: "%.0fK", k)
        }
        return String(Int64(v))
    }

    public static func tokens(_ value: Decimal) -> String {
        tokens(NSDecimalNumber(decimal: value).int64Value)
    }

    /// "1,284"
    public static func integer(_ value: Int64) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = ","
        formatter.usesGroupingSeparator = true
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    /// "66%"
    public static func percent(_ fraction: Double) -> String {
        String(format: "%.0f%%", (fraction * 100).rounded())
    }

    /// zh: "刚刚", "3 分钟前", "2 小时前", "1 天前"
    /// en: "just now", "3m ago", "2h ago", "1d ago"
    public static func relativeTime(since date: Date, now: Date = Date(), language: AppLanguage = .zh) -> String {
        let seconds = max(0, now.timeIntervalSince(date))
        switch language {
        case .zh:
            if seconds < 60 { return "刚刚" }
            let minutes = Int(seconds / 60)
            if minutes < 60 { return "\(minutes) 分钟前" }
            let hours = minutes / 60
            if hours < 24 { return "\(hours) 小时前" }
            return "\(hours / 24) 天前"
        case .en:
            if seconds < 60 { return "just now" }
            let minutes = Int(seconds / 60)
            if minutes < 60 { return "\(minutes)m ago" }
            let hours = minutes / 60
            if hours < 24 { return "\(hours)h ago" }
            let days = hours / 24
            return "\(days)d ago"
        }
    }

    /// Average cost per request, e.g. "¥0.015"; nil when there were no requests.
    public static func averageCost(cost: Decimal, requests: Int64, currency: String = "CNY") -> String? {
        guard requests > 0 else { return nil }
        let average = cost / Decimal(requests)
        return currencySymbol(currency) + fixed(average, digits: 3)
    }
}

public extension Decimal {
    var doubleValue: Double {
        NSDecimalNumber(decimal: self).doubleValue
    }
}
