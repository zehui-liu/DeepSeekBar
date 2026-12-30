// SPDX-License-Identifier: MIT
import Foundation

/// Query parameters for the platform usage endpoints.
///
/// The web app requests day buckets with `tz` = whole-hour offset (seconds) and
/// shifts `start`/`end` by the fractional-hour remainder so bucket boundaries
/// land on local midnight. Bucket `time` values are "wall-clock epoch": adding
/// `tzSec` yields a UTC timestamp whose calendar date is the local day.
public struct UsageQueryRange: Sendable, Equatable {
    public let startSec: Int
    public let endSec: Int
    public let tzSec: Int
    /// Optional explicit local wall-day bounds ("yyyy-MM-dd", end exclusive). Required
    /// when a range crosses a DST offset change, where seconds + tzSec alone can't
    /// recover the correct calendar days at both ends.
    public let startDay: String?
    public let endDayExclusive: String?

    public init(startSec: Int, endSec: Int, tzSec: Int, startDay: String? = nil, endDayExclusive: String? = nil) {
        self.startSec = startSec
        self.endSec = endSec
        self.tzSec = tzSec
        self.startDay = startDay
        self.endDayExclusive = endDayExclusive
    }

    public var queryItems: [URLQueryItem] {
        [
            URLQueryItem(name: "start", value: String(startSec)),
            URLQueryItem(name: "end", value: String(endSec)),
            URLQueryItem(name: "tz", value: String(tzSec)),
        ]
    }
}

/// Calendar day keys used to bucket usage locally.
public struct DayKeys: Sendable, Equatable {
    /// Today in the local timezone, "yyyy-MM-dd".
    public let today: String
    /// Current month prefix, "yyyy-MM".
    public let monthPrefix: String
    /// Every day from the query start through today (inclusive, ascending).
    public let rangeDays: [String]
    /// Last 7 day keys (ascending, ending with today).
    public let last7: [String]
    /// Last 30 day keys (ascending, ending with today).
    public let last30: [String]

    public init(today: String, monthPrefix: String, rangeDays: [String], last7: [String], last30: [String]) {
        self.today = today
        self.monthPrefix = monthPrefix
        self.rangeDays = rangeDays
        self.last7 = last7
        self.last30 = last30
    }
}

public enum UsageTime {
    /// Earliest day the platform's usage picker allows (also our all-time start).
    public static let earliestUsageDay = "2024-04-26"

    static func gregorian(_ timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }

    /// Query range covering both the current month and the last 30 days, ending at local midnight tomorrow.
    public static func range(now: Date = Date(), timeZone: TimeZone = .current) -> UsageQueryRange {
        let calendar = gregorian(timeZone)
        let startOfToday = calendar.startOfDay(for: now)
        let monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? startOfToday
        let thirtyDaysAgo = calendar.date(byAdding: .day, value: -29, to: startOfToday) ?? startOfToday
        let startLocal = min(monthStart, thirtyDaysAgo)
        let endLocal = calendar.date(byAdding: .day, value: 1, to: startOfToday) ?? startOfToday

        let rawOffset = timeZone.secondsFromGMT(for: now)
        let tzSec = Int(floor(Double(rawOffset) / 3600.0)) * 3600

        // Boundary epochs come from the wall-clock calendar day in the request timezone
        // (`UTC midnight of that local date - tzSec`), not from `now`'s UTC offset applied
        // to a boundary that may sit in the other DST offset (which shifted it by an hour).
        var startSec = wallMidnight(for: startLocal, timeZone: timeZone) - tzSec
        let endSec = wallMidnight(for: endLocal, timeZone: timeZone) - tzSec
        // A calendar month that contains a DST fall-back can exceed 31 days; clamp
        // to keep the request within the platform's limit.
        let maxSpan = 31 * 86_400
        if endSec - startSec > maxSpan {
            startSec = endSec - maxSpan
        }
        return UsageQueryRange(
            startSec: startSec,
            endSec: endSec,
            tzSec: tzSec,
            startDay: dayKey(startLocal, timeZone: timeZone),
            endDayExclusive: dayKey(endLocal, timeZone: timeZone)
        )
    }

    /// Wide range from the earliest supported day through tomorrow (exclusive end),
    /// used as a one-shot probe for all-time usage. Callers must verify the response
    /// actually covers it (the server may clamp large ranges).
    public static func lifetimeRange(now: Date = Date(), timeZone: TimeZone = .current) -> UsageQueryRange {
        let calendar = gregorian(timeZone)
        let startLocal = localDate(for: earliestUsageDay, timeZone: timeZone)
            ?? calendar.date(from: DateComponents(year: 2024, month: 4, day: 26))
            ?? now
        let startOfToday = calendar.startOfDay(for: now)
        let endLocal = calendar.date(byAdding: .day, value: 1, to: startOfToday) ?? startOfToday

        let rawOffset = timeZone.secondsFromGMT(for: now)
        let tzSec = Int(floor(Double(rawOffset) / 3600.0)) * 3600

        let startSec = wallMidnight(for: startLocal, timeZone: timeZone) - tzSec
        let endSec = wallMidnight(for: endLocal, timeZone: timeZone) - tzSec
        return UsageQueryRange(
            startSec: startSec,
            endSec: endSec,
            tzSec: tzSec,
            startDay: earliestUsageDay,
            endDayExclusive: dayKey(endLocal, timeZone: timeZone)
        )
    }

    /// Day-key bounds for lifetime data: (earliest day, tomorrow = exclusive end).
    public static func lifetimeDayKeys(now: Date = Date(), timeZone: TimeZone = .current) -> (start: String, endExclusive: String) {
        let calendar = gregorian(timeZone)
        let startOfToday = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: startOfToday) ?? startOfToday
        return (earliestUsageDay, dayKey(tomorrow, timeZone: timeZone))
    }

    /// Splits [startDay, endDayExclusive) into consecutive windows of at most 31 days,
    /// the maximum range the platform's usage query accepts.
    public static func dayRangeWindows(
        startDay: String,
        endDayExclusive: String,
        now: Date = Date(),
        timeZone: TimeZone = .current
    ) -> [UsageQueryRange] {
        guard let startDate = localDate(for: startDay, timeZone: timeZone),
              let endDate = localDate(for: endDayExclusive, timeZone: timeZone),
              startDate < endDate
        else { return [] }

        let calendar = gregorian(timeZone)
        // Local midnight boundaries for every day in the range.
        var days: [Date] = [startDate]
        var cursor = startDate
        while let next = calendar.date(byAdding: .day, value: 1, to: cursor), next < endDate {
            days.append(next)
            cursor = next
        }
        days.append(endDate)

        let maxSpan: TimeInterval = 31 * 86_400
        let segmentCount = days.count - 1
        var windows: [UsageQueryRange] = []
        var index = 0
        while index < segmentCount {
            // Each window uses the UTC offset in effect at its first day's midnight,
            // and stops before an offset change (DST) or when it would exceed 31 days.
            let offset = timeZone.secondsFromGMT(for: days[index])
            let tzSec = Int(floor(Double(offset) / 3600.0)) * 3600
            let remainder = offset - tzSec
            var endIndex = index + 1
            while endIndex < segmentCount {
                let nextOffset = timeZone.secondsFromGMT(for: days[endIndex])
                let elapsed = days[endIndex + 1].timeIntervalSince(days[index])
                if nextOffset != offset || elapsed > maxSpan { break }
                endIndex += 1
            }
            let startSec = Int(days[index].timeIntervalSince1970.rounded()) + remainder
            let endSec = Int(days[endIndex].timeIntervalSince1970.rounded()) + remainder
            windows.append(UsageQueryRange(
                startSec: startSec,
                endSec: endSec,
                tzSec: tzSec,
                startDay: dayKey(days[index], timeZone: timeZone),
                endDayExclusive: dayKey(days[endIndex], timeZone: timeZone)
            ))
            index = endIndex
        }
        return windows
    }

    /// UTC epoch of 00:00 on the local calendar date containing `localDate`. Subtracting
    /// the request `tzSec` gives the API boundary epoch for that wall-clock day.
    private static func wallMidnight(for localDate: Date, timeZone: TimeZone) -> Int {
        let c = gregorian(timeZone).dateComponents([.year, .month, .day], from: localDate)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        let wallDate = utc.date(from: DateComponents(year: c.year, month: c.month, day: c.day)) ?? localDate
        return Int(wallDate.timeIntervalSince1970.rounded())
    }

    /// Local midnight for a "yyyy-MM-dd" day key.
    private static func localDate(for dayKey: String, timeZone: TimeZone) -> Date? {
        guard let c = components(of: dayKey) else { return nil }
        return gregorian(timeZone).date(from: DateComponents(year: c.year, month: c.month, day: c.day))
    }

    /// Day keys derived from the same window as `range(now:timeZone:)`.
    public static func dayKeys(now: Date = Date(), timeZone: TimeZone = .current) -> DayKeys {
        let calendar = gregorian(timeZone)
        let startOfToday = calendar.startOfDay(for: now)
        let monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? startOfToday
        let thirtyDaysAgo = calendar.date(byAdding: .day, value: -29, to: startOfToday) ?? startOfToday
        let startLocal = min(monthStart, thirtyDaysAgo)

        var days: [String] = []
        var cursor = startLocal
        var guardCount = 0
        while cursor <= startOfToday && guardCount < 400 {
            days.append(dayKey(cursor, timeZone: timeZone))
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
            guardCount += 1
        }
        let today = dayKey(startOfToday, timeZone: timeZone)
        let monthPrefix = String(today.prefix(7))
        return DayKeys(
            today: today,
            monthPrefix: monthPrefix,
            rangeDays: days,
            last7: Array(days.suffix(7)),
            last30: Array(days.suffix(30))
        )
    }

    /// Local calendar day key for an instant.
    public static func dayKey(_ date: Date, timeZone: TimeZone = .current) -> String {
        let calendar = gregorian(timeZone)
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Calendar day key for a bucket timestamp returned by the usage endpoints.
    public static func bucketDayKey(time: FlexDecimal, tzSec: Int) -> String {
        var seconds = time.doubleValue
        if seconds > 1_000_000_000_000 { seconds /= 1000 } // tolerate millisecond timestamps
        let wallClock = Int(seconds.rounded()) + tzSec
        return utcDayKey(epochSeconds: wallClock)
    }

    public static func bucketDayKey(time: Int, tzSec: Int) -> String {
        utcDayKey(epochSeconds: time + tzSec)
    }

    private static func utcDayKey(epochSeconds: Int) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        let c = calendar.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: TimeInterval(epochSeconds)))
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Parses "yyyy-MM-dd" into components using a fixed UTC calendar (no timezone drift).
    public static func components(of dayKey: String) -> (year: Int, month: Int, day: Int)? {
        let parts = dayKey.split(separator: "-")
        guard parts.count == 3, let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]) else { return nil }
        return (y, m, d)
    }

    private static func utcDate(for dayKey: String) -> Date? {
        guard let c = components(of: dayKey) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        return calendar.date(from: DateComponents(year: c.year, month: c.month, day: c.day))
    }

    /// zh: "日", "一" … "六" — en: "Sun", "Mon" … "Sat"
    public static func weekdayName(of dayKey: String, language: AppLanguage = .zh) -> String {
        guard let date = utcDate(for: dayKey) else { return "" }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        let weekday = calendar.component(.weekday, from: date) // 1 = Sunday
        let index = (weekday - 1 + 7) % 7
        switch language {
        case .zh:
            return ["日", "一", "二", "三", "四", "五", "六"][index]
        case .en:
            return ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][index]
        }
    }

    /// zh: "12月" — en: "Dec"
    private static func monthShort(_ month: Int) -> String {
        let names = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        guard (1...12).contains(month) else { return "" }
        return names[month - 1]
    }

    /// "12/28"
    public static func shortDate(of dayKey: String) -> String {
        guard let c = components(of: dayKey) else { return dayKey }
        return String(format: "%d/%02d", c.month, c.day)
    }

    /// zh: "12月28日 周一" — en: "Mon, Dec 28"
    public static func displayDate(of dayKey: String, language: AppLanguage = .zh) -> String {
        guard let c = components(of: dayKey) else { return dayKey }
        switch language {
        case .zh:
            return "\(c.month)月\(c.day)日 周\(weekdayName(of: dayKey, language: .zh))"
        case .en:
            return "\(weekdayName(of: dayKey, language: .en)), \(monthShort(c.month)) \(c.day)"
        }
    }

    /// zh: "11月" — en: "Nov"
    public static func monthLabel(of dayKey: String, language: AppLanguage = .zh) -> String {
        guard let c = components(of: dayKey) else { return "" }
        return language == .zh ? "\(c.month)月" : monthShort(c.month)
    }

    /// zh: "12月1日 – 12月28日" — en: "Dec 1 – Dec 28"
    public static func monthRangeLabel(endingAt dayKey: String, language: AppLanguage = .zh) -> String {
        guard let c = components(of: dayKey) else { return "" }
        switch language {
        case .zh:
            return "\(c.month)月1日 – \(c.month)月\(c.day)日"
        case .en:
            let month = monthShort(c.month)
            return "\(month) 1 – \(month) \(c.day)"
        }
    }
}
