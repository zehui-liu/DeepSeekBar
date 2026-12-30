// SPDX-License-Identifier: MIT
import Foundation
import DeepSeekBarCore

func runFormattingTests() {
    SelfTest.suite("Formatting")

    SelfTest.equal(UsageFormat.money(Decimal(string: "42.1")!, currency: "CNY"), "¥42.10")
    SelfTest.equal(UsageFormat.money(Decimal(string: "0.83")!, currency: "CNY"), "¥0.83")
    SelfTest.equal(UsageFormat.money(Decimal(1234), currency: "USD"), "$1234.00")
    SelfTest.equal(UsageFormat.currencySymbol("CNY"), "¥")
    SelfTest.equal(UsageFormat.currencySymbol("USD"), "$")
    SelfTest.equal(UsageFormat.currencySymbol("eur"), "€")

    SelfTest.equal(UsageFormat.tokens(Int64(1_240_000)), "1.24M")
    SelfTest.equal(UsageFormat.tokens(Int64(12_300_000)), "12.3M")
    SelfTest.equal(UsageFormat.tokens(Int64(820_000)), "820K")
    SelfTest.equal(UsageFormat.tokens(Int64(110_000)), "110K")
    SelfTest.equal(UsageFormat.tokens(Int64(512)), "512")
    SelfTest.equal(UsageFormat.tokens(Int64(0)), "0")
    SelfTest.equal(UsageFormat.tokens(Int64(999_600)), "1M")
    SelfTest.equal(UsageFormat.tokens(Decimal(1_500_000)), "1.5M")
    SelfTest.equal(UsageFormat.tokens(Int64(1_420_000_000)), "1.42B")
    SelfTest.equal(UsageFormat.tokens(Int64(24_236_730_000)), "24.24B")
    SelfTest.equal(UsageFormat.tokens(Int64(2_400_000_000)), "2.4B")
    SelfTest.equal(UsageFormat.tokens(Int64(1_000_000_000)), "1B")
    SelfTest.equal(UsageFormat.tokens(Int64(999_600_000)), "999.6M")
    SelfTest.equal(UsageFormat.tokens(Int64(999_600)), "1M")
    SelfTest.equal(UsageFormat.tokens(Int64(999_999_999)), "1B")
    SelfTest.equal(UsageFormat.tokens(Int64(999_400_000)), "999.4M")
    SelfTest.equal(UsageFormat.tokens(Int64(1_240_000_000_000)), "1.24T")
    // Rollover boundaries must promote instead of recursing forever.
    SelfTest.equal(UsageFormat.tokens(Int64(999_994_000_000)), "999.99B")
    SelfTest.equal(UsageFormat.tokens(Int64(999_995_000_000)), "1T")
    SelfTest.equal(UsageFormat.tokens(Int64(999_999_999_999)), "1T")
    SelfTest.equal(UsageFormat.tokens(Int64(1_000_000_000_000)), "1T")
    SelfTest.equal(UsageFormat.tokens(Int64(9_999_950_000_000)), "10T")
    SelfTest.equal(UsageFormat.tokens(Int64(2_000_000_000_000_000)), "2000T")

    SelfTest.equal(UsageFormat.integer(1284), "1,284")
    SelfTest.equal(UsageFormat.integer(56), "56")
    SelfTest.equal(UsageFormat.percent(0.66), "66%")
    SelfTest.equal(UsageFormat.percent(0.089), "9%")

    SelfTest.equal(UsageFormat.averageCost(cost: Decimal(string: "0.83")!, requests: 56), "¥0.015")
    SelfTest.check(UsageFormat.averageCost(cost: Decimal(1), requests: 0) == nil, "no requests → nil average")
    SelfTest.equal(UsageFormat.averageCost(cost: Decimal(string: "18.47")!, requests: 1284), "¥0.014")

    let now = Date(timeIntervalSince1970: 1_800_000_000)
    SelfTest.equal(UsageFormat.relativeTime(since: now.addingTimeInterval(-30), now: now), "刚刚")
    SelfTest.equal(UsageFormat.relativeTime(since: now.addingTimeInterval(-185), now: now), "3 分钟前")
    SelfTest.equal(UsageFormat.relativeTime(since: now.addingTimeInterval(-3700), now: now), "1 小时前")
    SelfTest.equal(UsageFormat.relativeTime(since: now.addingTimeInterval(-90_000), now: now), "1 天前")
    SelfTest.equal(UsageFormat.relativeTime(since: now.addingTimeInterval(30), now: now), "刚刚")

    // English relative time
    SelfTest.equal(UsageFormat.relativeTime(since: now.addingTimeInterval(-30), now: now, language: .en), "just now")
    SelfTest.equal(UsageFormat.relativeTime(since: now.addingTimeInterval(-185), now: now, language: .en), "3m ago")
    SelfTest.equal(UsageFormat.relativeTime(since: now.addingTimeInterval(-3700), now: now, language: .en), "1h ago")
    SelfTest.equal(UsageFormat.relativeTime(since: now.addingTimeInterval(-90_000), now: now, language: .en), "1d ago")

    // English API error messages
    SelfTest.equal(DeepSeekAPIError.unauthorized.userMessage(language: .en), "Your session expired. Please sign in again.")
    SelfTest.equal(DeepSeekAPIError.http(503).userMessage(language: .en), "Service temporarily unavailable (HTTP 503).")
    SelfTest.equal(DeepSeekAPIError.business(code: 1001, message: "boom").userMessage(language: .en), "boom")
    SelfTest.equal(DeepSeekAPIError.business(code: 1001, message: nil).userMessage(language: .en), "API error (1001).")
    SelfTest.equal(DeepSeekAPIError.network("无效的响应").userMessage(language: .en), "Network error: Invalid response")
    SelfTest.equal(DeepSeekAPIError.network("offline").userMessage(language: .en), "Network error: offline")
    SelfTest.equal(DeepSeekAPIError.unauthorized.userMessage(language: .zh), "登录已过期，请重新登录。")
    SelfTest.equal(DeepSeekAPIError.network("无效的响应").userMessage(language: .zh), "网络连接失败：无效的响应")
}
