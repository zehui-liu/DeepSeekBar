// SPDX-License-Identifier: MIT
import Foundation

/// Pure aggregation of the three platform API payloads into one display snapshot.
public enum UsageAggregator {
    private struct DayAccumulator {
        var cost: Decimal = 0
        var hit: Int64 = 0
        var miss: Int64 = 0
        var out: Int64 = 0
        var requests: Int64 = 0

        var periodUsage: PeriodUsage {
            PeriodUsage(cost: cost, hitTokens: hit, missTokens: miss, outTokens: out, requests: requests)
        }
    }

    /// Chooses the display currency from the actual wallets first (the currency with the
    /// largest wallet balance; CNY wins ties), and only falls back to cost data when there
    /// are no wallets. A stray zero CNY entry elsewhere must not override a USD account.
    public static func primaryCurrency(summary: UserSummary, cost: UsageCostResponse? = nil) -> String {
        var order: [String] = []
        var totals: [String: Decimal] = [:]
        for wallet in (summary.normalWallets + summary.bonusWallets) {
            let code = wallet.currency.uppercased()
            guard !code.isEmpty else { continue }
            if totals[code] == nil { order.append(code) }
            totals[code, default: 0] += max(0, wallet.balance.value)
        }
        if !order.isEmpty {
            let maxTotal = order.map { totals[$0] ?? 0 }.max() ?? 0
            let top = order.filter { (totals[$0] ?? 0) == maxTotal }
            if top.contains("CNY") { return "CNY" }
            if let first = top.first { return first }
        }

        let costTotals = summary.totalCosts
            .map { ($0.currency.uppercased(), abs($0.amount.value)) }
            .filter { !$0.0.isEmpty }
        if let best = costTotals.filter({ $0.1 > 0 }).max(by: { $0.1 < $1.1 }) {
            return best.0
        }
        if costTotals.contains(where: { $0.0 == "CNY" }) { return "CNY" }
        if let first = costTotals.first { return first.0 }

        let costCurrencies = (cost?.data ?? []).map { $0.currency.uppercased() }.filter { !$0.isEmpty }
        if costCurrencies.contains("CNY") { return "CNY" }
        if let first = costCurrencies.first { return first }
        return "CNY"
    }

    public static func makeBalance(summary: UserSummary, currency: String) -> BalanceSnapshot {
        let code = currency.uppercased()
        let topped = summary.normalWallets
            .filter { $0.currency.uppercased() == code }
            .reduce(Decimal(0)) { $0 + $1.balance.value }
        let granted = summary.bonusWallets
            .filter { $0.currency.uppercased() == code }
            .reduce(Decimal(0)) { $0 + $1.balance.value }
        let estimated: Int64? = {
            if let direct = summary.totalAvailableTokenEstimation { return max(0, direct.int64Value) }
            let items = (summary.normalWallets + summary.bonusWallets).filter { $0.currency.uppercased() == code }
            let sum = items.compactMap { $0.tokenEstimation?.int64Value }.reduce(Int64(0), +)
            return sum > 0 ? sum : nil
        }()
        let lifetime = summary.totalCosts.first { $0.currency.uppercased() == code }?.amount.value
        return BalanceSnapshot(
            currency: code,
            total: topped + granted,
            toppedUp: topped,
            granted: granted,
            estimatedTokens: estimated,
            lifetimeCost: lifetime
        )
    }

    /// Totals an all-time usage response. Returns nil when the server doesn't
    /// actually cover the requested wide range (clamped/echoed start too new, or
    /// empty) so the UI can fall back instead of showing wrong "cumulative" data.
    /// `allowEmpty` is true for individual paged windows (an idle month is legitimate);
    /// the single wide-range probe rejects empty data to stay on the safe fallback.
    public static func makeLifetime(
        amount: UsageAmountResponse,
        cost: UsageCostResponse,
        query: UsageQueryRange,
        currency: String,
        allowEmpty: Bool = false
    ) -> PeriodUsage? {
        // Echoed start/end may be seconds or milliseconds — normalize like bucket times.
        func echoSeconds(_ value: FlexDecimal?) -> Double? {
            guard let value else { return nil }
            let raw = value.doubleValue
            return raw > 1_000_000_000_000 ? raw / 1000 : raw
        }
        // Boundaries are wall-clock aligned; allow only a small alignment tolerance so a
        // clamped/truncated response can't silently drop days of usage.
        let slack: Double = 2 * 3600
        guard let returnedStart = echoSeconds(amount.start ?? cost.start),
              returnedStart <= Double(query.startSec) + slack
        else { return nil }
        if let amountStart = echoSeconds(amount.start), amountStart > Double(query.startSec) + slack { return nil }
        if let costStart = echoSeconds(cost.start), costStart > Double(query.startSec) + slack { return nil }
        // Also make sure the response isn't truncated at the end (e.g. only the first
        // month returned). A missing echoed `end` is unverifiable → reject.
        guard let returnedEnd = echoSeconds(amount.end ?? cost.end),
              returnedEnd >= Double(query.endSec) - slack
        else { return nil }
        if let amountEnd = echoSeconds(amount.end), amountEnd < Double(query.endSec) - slack { return nil }
        if let costEnd = echoSeconds(cost.end), costEnd < Double(query.endSec) - slack { return nil }

        // Only buckets whose wall-clock day lies in [start day, end day) count. Explicit
        // day bounds from UsageTime handle DST offset changes (where seconds + tzSec alone
        // would mis-derive a boundary day); fall back to deriving them when absent.
        let firstDay = query.startDay ?? UsageTime.bucketDayKey(time: query.startSec, tzSec: query.tzSec)
        let endDayExclusive = query.endDayExclusive ?? UsageTime.bucketDayKey(time: query.endSec, tzSec: query.tzSec)
        func inRange(_ time: FlexDecimal) -> Bool {
            let day = UsageTime.bucketDayKey(time: time, tzSec: query.tzSec)
            return day >= firstDay && day < endDayExclusive
        }

        // Only use the series for the displayed currency — never silently add another
        // currency's amounts into the totals.
        let costSeries = cost.data.first { $0.currency.uppercased() == currency.uppercased() }
        if !allowEmpty, amount.series.isEmpty, costSeries?.series.isEmpty ?? true { return nil }

        var total = PeriodUsage.zero
        var includedBuckets = 0
        if let costSeries {
            for series in costSeries.series {
                for bucket in series.buckets where inRange(bucket.time) {
                    includedBuckets += 1
                    if bucket.cost.value > 0 { total.cost += bucket.cost.value }
                }
            }
        }
        for series in amount.series {
            for bucket in series.buckets where inRange(bucket.time) {
                includedBuckets += 1
                total.hitTokens += max(0, bucket.usage.promptCacheHitToken?.int64Value ?? 0)
                total.missTokens += max(0, bucket.usage.promptCacheMissToken?.int64Value ?? 0)
                total.outTokens += max(0, bucket.usage.responseToken?.int64Value ?? 0)
                total.requests += max(0, bucket.usage.request?.int64Value ?? 0)
            }
        }
        // The wide-range probe must see actual in-range buckets; series objects with no
        // (in-range) buckets would otherwise be accepted as a valid all-zero lifetime and
        // skip the paged fallback for the whole day.
        if !allowEmpty, includedBuckets == 0 { return nil }
        return total
    }

    public static func makeSnapshot(
        summary: UserSummary,
        amount: UsageAmountResponse,
        cost: UsageCostResponse,
        query: UsageQueryRange,
        now: Date = Date(),
        timeZone: TimeZone = .current
    ) -> UsageSnapshot {
        let keys = UsageTime.dayKeys(now: now, timeZone: timeZone)
        let currency = primaryCurrency(summary: summary, cost: cost)
        let balance = makeBalance(summary: summary, currency: currency)

        var days: [String: DayAccumulator] = [:]
        for key in keys.rangeDays { days[key] = DayAccumulator() }

        let costSeries: CurrencyCostSeries? =
            cost.data.first { $0.currency.uppercased() == currency }
        if let costSeries {
            for series in costSeries.series {
                for bucket in series.buckets {
                    let key = UsageTime.bucketDayKey(time: bucket.time, tzSec: query.tzSec)
                    guard var acc = days[key] else { continue }
                    if bucket.cost.value > 0 { acc.cost += bucket.cost.value }
                    days[key] = acc
                }
            }
        }

        for series in amount.series {
            for bucket in series.buckets {
                let key = UsageTime.bucketDayKey(time: bucket.time, tzSec: query.tzSec)
                guard var acc = days[key] else { continue }
                acc.hit += max(0, bucket.usage.promptCacheHitToken?.int64Value ?? 0)
                acc.miss += max(0, bucket.usage.promptCacheMissToken?.int64Value ?? 0)
                acc.out += max(0, bucket.usage.responseToken?.int64Value ?? 0)
                acc.requests += max(0, bucket.usage.request?.int64Value ?? 0)
                days[key] = acc
            }
        }

        let todayUsage = days[keys.today]?.periodUsage ?? .zero
        let monthUsage = keys.rangeDays
            .filter { $0.hasPrefix(keys.monthPrefix) }
            .reduce(PeriodUsage.zero) { $0 + (days[$1]?.periodUsage ?? .zero) }

        let dailyCosts = keys.rangeDays.map { key in
            DailyCostPoint(dayKey: key, cost: days[key]?.cost ?? 0)
        }

        return UsageSnapshot(
            fetchedAt: now,
            balance: balance,
            today: todayUsage,
            month: monthUsage,
            dailyCosts: dailyCosts
        )
    }
}
