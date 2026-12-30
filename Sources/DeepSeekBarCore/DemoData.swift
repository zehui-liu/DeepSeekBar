// SPDX-License-Identifier: MIT
import Foundation

/// Mock data mirroring the approved HTML mockup, used for `DEEPSEEKBAR_MOCK=1` / `--mock`
/// development runs, SwiftUI previews and tests.
public enum DemoData {
    /// 30 daily costs (oldest → newest) summing to ¥18.47; the last 7 match the mockup chart.
    public static let dailyCostStrings: [String] = [
        "0.36", "0.49", "0.57", "0.41", "0.68", "0.33", "0.38",
        "0.46", "0.62", "0.67", "0.48", "0.82", "0.39", "0.44",
        "0.51", "0.73", "0.78", "0.56", "0.93", "0.45", "0.52",
        "0.66", "0.88", "0.42", "0.95", "0.61", "1.28", "0.74",
        "0.52", "0.83",
    ]

    private static func dec(_ string: String) -> Decimal {
        Decimal(string: string) ?? 0
    }

    public static func snapshot(now: Date = Date(), timeZone: TimeZone = .current) -> UsageSnapshot {
        let keys = UsageTime.dayKeys(now: now, timeZone: timeZone)
        let dayKeys = keys.last30
        let values = dailyCostStrings.suffix(dayKeys.count)
        let daily: [DailyCostPoint] = zip(dayKeys, values).map { key, raw in
            DailyCostPoint(dayKey: key, cost: dec(raw))
        }
        return UsageSnapshot(
            fetchedAt: now,
            balance: BalanceSnapshot(
                currency: "CNY",
                total: dec("42.10"),
                toppedUp: dec("40.00"),
                granted: dec("2.10"),
                estimatedTokens: 12_300_000,
                lifetimeCost: dec("128.60")
            ),
            today: PeriodUsage(
                cost: dec("0.83"),
                hitTokens: 820_000,
                missTokens: 310_000,
                outTokens: 110_000,
                requests: 56
            ),
            month: PeriodUsage(
                cost: dec("18.47"),
                hitTokens: 18_900_000,
                missTokens: 6_200_000,
                outTokens: 2_500_000,
                requests: 1_284
            ),
            dailyCosts: daily,
            lifetime: PeriodUsage(
                cost: dec("128.60"),
                hitTokens: 1_420_000_000,
                missTokens: 310_000_000,
                outTokens: 130_000_000,
                requests: 42_180
            ),
            lifetimeCoveredThrough: UsageTime.lifetimeDayKeys(now: now, timeZone: timeZone).endExclusive
        )
    }
}
