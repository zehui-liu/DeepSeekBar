// SPDX-License-Identifier: MIT
import Foundation
import DeepSeekBarCore

private func utcEpoch(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0) -> Int {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    let date = calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: mi))!
    return Int(date.timeIntervalSince1970)
}

private func localDate(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ mi: Int, timeZone: TimeZone) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    return calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: mi))!
}

func runUsageTimeTests() {
    SelfTest.suite("UsageTime")

    let shanghai = TimeZone(identifier: "Asia/Shanghai")!

    // range
    do {
        let now = localDate(2026, 12, 28, 20, 53, timeZone: shanghai)
        let range = UsageTime.range(now: now, timeZone: shanghai)
        SelfTest.equal(range.tzSec, 28800)
        SelfTest.equal(range.startSec, utcEpoch(2026, 11, 28, 16)) // 2026-11-29 00:00 +08
        SelfTest.equal(range.endSec, utcEpoch(2026, 12, 28, 16))   // 2026-12-29 00:00 +08
        SelfTest.equal(range.queryItems.map(\.name), ["start", "end", "tz"])
        SelfTest.equal(range.queryItems.map(\.value), [String(range.startSec), String(range.endSec), "28800"])
    }

    // day keys
    do {
        let now = localDate(2026, 12, 28, 20, 53, timeZone: shanghai)
        let keys = UsageTime.dayKeys(now: now, timeZone: shanghai)
        SelfTest.equal(keys.today, "2026-12-28")
        SelfTest.equal(keys.monthPrefix, "2026-12")
        SelfTest.equal(keys.last7.first, "2026-12-22")
        SelfTest.equal(keys.last7.count, 7)
        SelfTest.equal(keys.last30.count, 30)
        SelfTest.equal(keys.last30.first, "2026-11-29")
        SelfTest.equal(keys.rangeDays.first, "2026-11-29")
        SelfTest.equal(keys.rangeDays.last, "2026-12-28")
        SelfTest.equal(keys.rangeDays.count, 30)
    }

    // month shorter than 30 days
    do {
        let now = localDate(2026, 1, 5, 9, 0, timeZone: shanghai)
        let keys = UsageTime.dayKeys(now: now, timeZone: shanghai)
        SelfTest.equal(keys.today, "2026-01-05")
        SelfTest.equal(keys.monthPrefix, "2026-01")
        SelfTest.equal(keys.last30.count, 30)
        SelfTest.equal(keys.last30.first, "2025-12-07")
        SelfTest.equal(keys.rangeDays.first, "2025-12-07")
        SelfTest.equal(keys.rangeDays.last, "2026-01-05")
        SelfTest.equal(keys.rangeDays.count, 30)
    }

    // month longer than 30 days
    do {
        let now = localDate(2026, 12, 31, 12, 0, timeZone: shanghai)
        let keys = UsageTime.dayKeys(now: now, timeZone: shanghai)
        SelfTest.equal(keys.monthPrefix, "2026-12")
        SelfTest.equal(keys.rangeDays.first, "2026-12-01")
        SelfTest.equal(keys.rangeDays.count, 31)
    }

    // fractional-hour timezone
    do {
        let kolkata = TimeZone(identifier: "Asia/Kolkata")!
        let now = localDate(2026, 12, 28, 20, 53, timeZone: kolkata)
        let range = UsageTime.range(now: now, timeZone: kolkata)
        SelfTest.equal(range.tzSec, 18000)
        SelfTest.equal(range.startSec, utcEpoch(2026, 11, 28, 19))
        SelfTest.equal(range.endSec, utcEpoch(2026, 12, 28, 19))
    }

    // bucket day keys
    do {
        let bucket = utcEpoch(2026, 12, 28) - 28800
        SelfTest.equal(UsageTime.bucketDayKey(time: bucket, tzSec: 28800), "2026-12-28")
        SelfTest.equal(UsageTime.bucketDayKey(time: FlexDecimal(Decimal(bucket)), tzSec: 28800), "2026-12-28")
        let yesterday = utcEpoch(2026, 12, 27) - 28800
        SelfTest.equal(UsageTime.bucketDayKey(time: yesterday, tzSec: 28800), "2026-12-27")
        let millis = bucket * 1000
        SelfTest.equal(UsageTime.bucketDayKey(time: FlexDecimal(Decimal(millis)), tzSec: 28800), "2026-12-28")
    }

    // labels
    SelfTest.equal(UsageTime.weekdayName(of: "2026-12-28"), "一")
    SelfTest.equal(UsageTime.weekdayName(of: "2026-12-27"), "日")
    SelfTest.equal(UsageTime.shortDate(of: "2026-12-28"), "12/28")
    SelfTest.equal(UsageTime.displayDate(of: "2026-12-28"), "12月28日 周一")
    SelfTest.equal(UsageTime.monthRangeLabel(endingAt: "2026-12-28"), "12月1日 – 12月28日")

    // English labels
    SelfTest.equal(UsageTime.weekdayName(of: "2026-12-28", language: .en), "Mon")
    SelfTest.equal(UsageTime.weekdayName(of: "2026-12-27", language: .en), "Sun")
    SelfTest.equal(UsageTime.displayDate(of: "2026-12-28", language: .en), "Mon, Dec 28")
    SelfTest.equal(UsageTime.monthRangeLabel(endingAt: "2026-12-28", language: .en), "Dec 1 – Dec 28")
    SelfTest.equal(UsageTime.monthLabel(of: "2026-11-30"), "11月")
    SelfTest.equal(UsageTime.monthLabel(of: "2026-11-30", language: .en), "Nov")
    SelfTest.equal(UsageTime.displayDate(of: "2026-01-05", language: .en), "Mon, Jan 5")
    SelfTest.check(UsageTime.components(of: "bad") == nil, "invalid day key should not parse")

    // lifetime range: starts at the platform's earliest day (2024-04-26), ends at local midnight tomorrow
    do {
        let now = localDate(2026, 12, 28, 20, 53, timeZone: shanghai)
        let range = UsageTime.lifetimeRange(now: now, timeZone: shanghai)
        SelfTest.equal(range.tzSec, 28800)
        SelfTest.equal(range.startSec, utcEpoch(2024, 4, 26) - 28800)
        SelfTest.equal(range.endSec, utcEpoch(2026, 12, 29) - 28800)
        let keys = UsageTime.lifetimeDayKeys(now: now, timeZone: shanghai)
        SelfTest.equal(keys.start, "2024-04-26")
        SelfTest.equal(keys.endExclusive, "2026-12-29")
    }
    do {
        let kolkata = TimeZone(identifier: "Asia/Kolkata")!
        let now = localDate(2026, 12, 28, 20, 53, timeZone: kolkata)
        let range = UsageTime.lifetimeRange(now: now, timeZone: kolkata)
        SelfTest.equal(range.tzSec, 18000)
        // local midnight IST = 18:30 UTC on the previous day; +30min remainder → 19:00 UTC
        SelfTest.equal(range.startSec, utcEpoch(2024, 4, 25, 19))
        SelfTest.equal(range.endSec, utcEpoch(2026, 12, 28, 19))
    }

    // paged lifetime windows: chunks of at most 31 days, last one clamped to the end
    do {
        let now = localDate(2026, 12, 28, 20, 53, timeZone: shanghai)
        let windows = UsageTime.dayRangeWindows(startDay: "2024-04-26", endDayExclusive: "2024-06-10", now: now, timeZone: shanghai)
        SelfTest.equal(windows.count, 2)
        SelfTest.equal(windows[0].startSec, utcEpoch(2024, 4, 26) - 28800)
        SelfTest.equal(windows[0].endSec, utcEpoch(2024, 5, 27) - 28800) // +31 days
        SelfTest.equal(windows[1].startSec, utcEpoch(2024, 5, 27) - 28800)
        SelfTest.equal(windows[1].endSec, utcEpoch(2024, 6, 10) - 28800)
        SelfTest.equal(windows[1].tzSec, 28800)

        let full = UsageTime.dayRangeWindows(startDay: "2024-04-26", endDayExclusive: "2026-12-29", now: now, timeZone: shanghai)
        SelfTest.check(full.count >= 30, "32 months should need at least 30 windows")
        SelfTest.equal(full.last?.endSec, utcEpoch(2026, 12, 29) - 28800)
        for (a, b) in zip(full, full.dropFirst()) {
            SelfTest.equal(a.endSec, b.startSec, "windows must be contiguous")
            SelfTest.check(b.endSec - b.startSec <= 31 * 86_400, "each window must be at most 31 days")
        }
        SelfTest.check(UsageTime.dayRangeWindows(startDay: "2024-04-26", endDayExclusive: "2024-04-26", now: now, timeZone: shanghai).isEmpty,
                       "empty day range should produce no windows")
    }

    // DST spring-forward (Europe/Berlin, 2026-03-29): the month starts in CET but `now` is CEST;
    // boundaries must still land on local wall-clock midnight, not 01:00.
    do {
        let berlin = TimeZone(identifier: "Europe/Berlin")!
        let now = localDate(2026, 3, 31, 12, 0, timeZone: berlin)
        let range = UsageTime.range(now: now, timeZone: berlin)
        SelfTest.equal(range.tzSec, 7200)
        SelfTest.equal(range.startSec, utcEpoch(2026, 2, 28, 22)) // wall Mar 1 00:00 at tz+2
        SelfTest.equal(range.endSec, utcEpoch(2026, 3, 31, 22))   // wall Apr 1 00:00 at tz+2
        SelfTest.equal(range.endSec - range.startSec, 31 * 86_400)

        let lifetime = UsageTime.lifetimeRange(now: now, timeZone: berlin)
        SelfTest.equal(lifetime.startSec, utcEpoch(2024, 4, 25, 22)) // wall 2024-04-26 00:00 at tz+2
        SelfTest.equal(lifetime.endSec, utcEpoch(2026, 3, 31, 22))
    }

    // DST fall-back (Europe/Berlin, 2026-10-25): windows split at the offset change and stay ≤ 31 days.
    do {
        let berlin = TimeZone(identifier: "Europe/Berlin")!
        let now = localDate(2026, 10, 31, 12, 0, timeZone: berlin)

        // October is 31 calendar days but 31 days + 1 hour in real time; range() clamps to ≤31 days.
        let range = UsageTime.range(now: now, timeZone: berlin)
        SelfTest.equal(range.tzSec, 3600)
        SelfTest.equal(range.endSec, utcEpoch(2026, 10, 31, 23)) // Nov 1 00:00 CET
        SelfTest.equal(range.startSec, range.endSec - 31 * 86_400)
        SelfTest.check(range.endSec - range.startSec <= 31 * 86_400, "range must not exceed 31 days")

        let windows = UsageTime.dayRangeWindows(startDay: "2026-10-01", endDayExclusive: "2026-11-01", now: now, timeZone: berlin)
        SelfTest.equal(windows.count, 2)
        SelfTest.equal(windows[0].tzSec, 7200) // CEST before the switch
        SelfTest.equal(windows[0].startSec, utcEpoch(2026, 9, 30, 22))  // Oct 1 00:00 CEST
        SelfTest.equal(windows[0].endSec, utcEpoch(2026, 10, 25, 23))   // Oct 26 00:00 CET
        SelfTest.equal(windows[1].tzSec, 3600) // CET after the switch
        SelfTest.equal(windows[1].startSec, utcEpoch(2026, 10, 25, 23))
        SelfTest.equal(windows[1].endSec, utcEpoch(2026, 10, 31, 23))
        for w in windows {
            SelfTest.check(w.endSec - w.startSec <= 31 * 86_400, "DST window must not exceed 31 days")
        }
    }
}
