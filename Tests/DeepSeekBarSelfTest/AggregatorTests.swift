// SPDX-License-Identifier: MIT
import Foundation
import DeepSeekBarCore

private let aggregatorTZ = TimeZone(identifier: "Asia/Shanghai")!

private func utcEpoch(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0) -> Int {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    return Int(calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h))!.timeIntervalSince1970)
}

private func bucketTime(_ y: Int, _ m: Int, _ d: Int, tzSec: Int = 28800) -> FlexDecimal {
    FlexDecimal(Decimal(utcEpoch(y, m, d) - tzSec))
}

private func makeNow() -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = aggregatorTZ
    return calendar.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 20, minute: 53))!
}

private func makeSummary() -> UserSummary {
    UserSummary(
        totalAvailableTokenEstimation: FlexDecimal(Decimal(12_300_000)),
        normalWallets: [
            WalletItem(balance: FlexDecimal(Decimal(string: "40.00")!), currency: "CNY", tokenEstimation: FlexDecimal(Decimal(11_800_000))),
            WalletItem(balance: FlexDecimal(Decimal(string: "5.00")!), currency: "USD"),
        ],
        bonusWallets: [
            WalletItem(balance: FlexDecimal(Decimal(string: "2.10")!), currency: "CNY", tokenEstimation: FlexDecimal(Decimal(500_000))),
        ],
        totalCosts: [
            CostTotal(currency: "USD", amount: FlexDecimal(Decimal(string: "1.00")!)),
            CostTotal(currency: "CNY", amount: FlexDecimal(Decimal(string: "128.60")!)),
        ]
    )
}

private func makeAmount() -> UsageAmountResponse {
    UsageAmountResponse(
        models: ["deepseek-chat"],
        series: [
            AmountSeries(
                apiKey: APIKeyInfo(trackingId: "k1", name: "prod"),
                model: "deepseek-chat",
                buckets: [
                    AmountBucket(
                        time: bucketTime(2026, 12, 28),
                        usage: TokenUsage(
                            promptCacheHitToken: FlexDecimal(Decimal(820_000)),
                            promptCacheMissToken: FlexDecimal(Decimal(310_000)),
                            responseToken: FlexDecimal(Decimal(110_000)),
                            request: FlexDecimal(Decimal(56))
                        )
                    ),
                    AmountBucket(
                        time: bucketTime(2026, 12, 27),
                        usage: TokenUsage(
                            promptCacheHitToken: FlexDecimal(Decimal(100_000)),
                            request: FlexDecimal(Decimal(10))
                        )
                    ),
                ]
            ),
            AmountSeries(
                apiKey: nil,
                model: "deepseek-reasoner",
                buckets: [
                    AmountBucket(
                        time: bucketTime(2026, 12, 1),
                        usage: TokenUsage(
                            responseToken: FlexDecimal(Decimal(5_000)),
                            request: FlexDecimal(Decimal(2))
                        )
                    ),
                    // Outside the queried range: must be ignored.
                    AmountBucket(
                        time: bucketTime(2026, 11, 1),
                        usage: TokenUsage(request: FlexDecimal(Decimal(999)))
                    ),
                ]
            ),
        ]
    )
}

private func makeCost() -> UsageCostResponse {
    UsageCostResponse(data: [
        CurrencyCostSeries(
            currency: "USD",
            series: [
                CostSeries(model: "deepseek-chat", buckets: [
                    CostBucket(time: bucketTime(2026, 12, 28), cost: FlexDecimal(Decimal(string: "9.99")!))
                ])
            ]
        ),
        CurrencyCostSeries(
            currency: "CNY",
            series: [
                CostSeries(model: "deepseek-chat", buckets: [
                    CostBucket(time: bucketTime(2026, 12, 28), cost: FlexDecimal(Decimal(string: "0.50")!)),
                    CostBucket(time: bucketTime(2026, 12, 27), cost: FlexDecimal(Decimal(string: "0.40")!)),
                ]),
                CostSeries(model: "deepseek-reasoner", buckets: [
                    CostBucket(time: bucketTime(2026, 12, 1), cost: FlexDecimal(Decimal(string: "0.25")!)),
                    CostBucket(time: bucketTime(2026, 11, 30), cost: FlexDecimal(Decimal(string: "0.10")!)),
                ]),
            ]
        ),
    ])
}

func runAggregatorTests() {
    SelfTest.suite("Aggregator")

    // Full aggregation
    do {
        let now = makeNow()
        let range = UsageTime.range(now: now, timeZone: aggregatorTZ)
        let snapshot = UsageAggregator.makeSnapshot(
            summary: makeSummary(),
            amount: makeAmount(),
            cost: makeCost(),
            query: range,
            now: now,
            timeZone: aggregatorTZ
        )

        SelfTest.equal(snapshot.fetchedAt, now)
        SelfTest.equal(snapshot.balance.currency, "CNY")
        SelfTest.equal(snapshot.balance.total, Decimal(string: "42.10"))
        SelfTest.equal(snapshot.balance.toppedUp, Decimal(string: "40.00"))
        SelfTest.equal(snapshot.balance.granted, Decimal(string: "2.10"))
        SelfTest.equal(snapshot.balance.estimatedTokens, 12_300_000)
        SelfTest.equal(snapshot.balance.lifetimeCost, Decimal(string: "128.60"))

        SelfTest.equal(snapshot.today.cost, Decimal(string: "0.50"))
        SelfTest.equal(snapshot.today.hitTokens, 820_000)
        SelfTest.equal(snapshot.today.missTokens, 310_000)
        SelfTest.equal(snapshot.today.outTokens, 110_000)
        SelfTest.equal(snapshot.today.requests, 56)
        SelfTest.equal(snapshot.today.totalTokens, 1_240_000)

        SelfTest.equal(snapshot.month.cost, Decimal(string: "1.15"))
        SelfTest.equal(snapshot.month.hitTokens, 920_000)
        SelfTest.equal(snapshot.month.outTokens, 115_000)
        SelfTest.equal(snapshot.month.requests, 68)

        SelfTest.equal(snapshot.dailyCosts.count, 30)
        SelfTest.equal(snapshot.todayKey, "2026-12-28")
        let costs = Dictionary(uniqueKeysWithValues: snapshot.dailyCosts.map { ($0.dayKey, $0.cost) })
        SelfTest.equal(costs["2026-12-28"], Decimal(string: "0.50"))
        SelfTest.equal(costs["2026-12-27"], Decimal(string: "0.40"))
        SelfTest.equal(costs["2026-12-22"], Decimal(0))
        SelfTest.equal(costs["2026-12-01"], Decimal(string: "0.25"))
        SelfTest.equal(costs["2026-11-30"], Decimal(string: "0.10"))
        SelfTest.equal(costs["2026-11-29"], Decimal(0))
    }

    // Currency fallback
    let usdOnly = UserSummary(
        normalWallets: [WalletItem(balance: FlexDecimal(Decimal(5)), currency: "USD")],
        totalCosts: []
    )
    SelfTest.equal(UsageAggregator.primaryCurrency(summary: usdOnly), "USD")

    // Estimated tokens fallback
    let fallbackEstimate = UserSummary(
        normalWallets: [WalletItem(balance: FlexDecimal(Decimal(10)), currency: "CNY", tokenEstimation: FlexDecimal(Decimal(2_000_000)))],
        bonusWallets: [WalletItem(balance: FlexDecimal(Decimal(1)), currency: "CNY", tokenEstimation: FlexDecimal(Decimal(200_000)))]
    )
    let balance = UsageAggregator.makeBalance(summary: fallbackEstimate, currency: "CNY")
    SelfTest.equal(balance.estimatedTokens, 2_200_000)
    SelfTest.equal(balance.total, Decimal(11))
    SelfTest.check(balance.lifetimeCost == nil, "lifetimeCost should be nil without totalCosts")

    // Empty responses
    do {
        let now = makeNow()
        let range = UsageTime.range(now: now, timeZone: aggregatorTZ)
        let snapshot = UsageAggregator.makeSnapshot(
            summary: UserSummary(),
            amount: UsageAmountResponse(series: []),
            cost: UsageCostResponse(data: []),
            query: range,
            now: now,
            timeZone: aggregatorTZ
        )
        SelfTest.equal(snapshot.balance.currency, "CNY")
        SelfTest.equal(snapshot.balance.total, 0)
        SelfTest.equal(snapshot.today, .zero)
        SelfTest.equal(snapshot.month, .zero)
        SelfTest.equal(snapshot.dailyCosts.count, 30)
        SelfTest.check(snapshot.dailyCosts.allSatisfy { $0.cost == 0 }, "empty responses should zero-fill the trend")
    }

    // Lifetime aggregation: wide range accepted only when response covers it
    do {
        let now = makeNow()
        let range = UsageTime.lifetimeRange(now: now, timeZone: aggregatorTZ)
        let amount = UsageAmountResponse(
            start: FlexDecimal(Decimal(range.startSec)),
            end: FlexDecimal(Decimal(range.endSec)),
            series: [
                AmountSeries(model: "deepseek-chat", buckets: [
                    AmountBucket(time: bucketTime(2025, 1, 15), usage: TokenUsage(
                        promptCacheHitToken: FlexDecimal(Decimal(1_000_000)),
                        promptCacheMissToken: FlexDecimal(Decimal(200_000)),
                        responseToken: FlexDecimal(Decimal(50_000)),
                        request: FlexDecimal(Decimal(10))
                    )),
                    AmountBucket(time: bucketTime(2026, 12, 28), usage: TokenUsage(
                        promptCacheHitToken: FlexDecimal(Decimal(500_000)),
                        promptCacheMissToken: FlexDecimal(Decimal(30_000)),
                        responseToken: FlexDecimal(Decimal(2_000)),
                        request: FlexDecimal(Decimal(4))
                    )),
                ])
            ]
        )
        let cost = UsageCostResponse(
            start: FlexDecimal(Decimal(range.startSec)),
            end: FlexDecimal(Decimal(range.endSec)),
            data: [
                CurrencyCostSeries(currency: "USD", series: [CostSeries(model: "deepseek-chat", buckets: [
                    CostBucket(time: bucketTime(2025, 1, 15), cost: FlexDecimal(Decimal(1)))
                ])]),
                CurrencyCostSeries(currency: "CNY", series: [CostSeries(model: "deepseek-chat", buckets: [
                    CostBucket(time: bucketTime(2025, 1, 15), cost: FlexDecimal(Decimal(string: "10.50")!)),
                    CostBucket(time: bucketTime(2026, 12, 28), cost: FlexDecimal(Decimal(string: "0.75")!)),
                ])]),
            ]
        )
        let lifetime = UsageAggregator.makeLifetime(amount: amount, cost: cost, query: range, currency: "CNY")
        SelfTest.check(lifetime != nil, "wide-range response covering requested start should produce lifetime")
        SelfTest.equal(lifetime?.hitTokens, 1_500_000)
        SelfTest.equal(lifetime?.missTokens, 230_000)
        SelfTest.equal(lifetime?.outTokens, 52_000)
        SelfTest.equal(lifetime?.requests, 14)
        SelfTest.equal(lifetime?.cost, Decimal(string: "11.25"))

        // Server echoed a start far newer than requested (clamped) → must reject.
        let clamped = UsageAmountResponse(
            start: FlexDecimal(Decimal(range.endSec - 30 * 86_400)),
            end: FlexDecimal(Decimal(range.endSec)),
            series: amount.series
        )
        SelfTest.check(UsageAggregator.makeLifetime(amount: clamped, cost: cost, query: range, currency: "CNY") == nil,
                       "clamped range must not be reported as lifetime")

        // No echoed start at all → reject rather than guess.
        let noStart = UsageAmountResponse(series: amount.series)
        let noStartCost = UsageCostResponse(data: cost.data)
        SelfTest.check(UsageAggregator.makeLifetime(amount: noStart, cost: noStartCost, query: range, currency: "CNY") == nil,
                       "response without echoed start must not be reported as lifetime")

        // Truncated end (only first 31 days returned) → reject as lifetime.
        let truncatedEnd = UsageAmountResponse(
            start: FlexDecimal(Decimal(range.startSec)),
            end: FlexDecimal(Decimal(range.startSec + 31 * 86_400)),
            series: amount.series
        )
        let truncatedCost = UsageCostResponse(
            start: FlexDecimal(Decimal(range.startSec)),
            end: FlexDecimal(Decimal(range.startSec + 31 * 86_400)),
            data: cost.data
        )
        SelfTest.check(UsageAggregator.makeLifetime(amount: truncatedEnd, cost: truncatedCost, query: range, currency: "CNY") == nil,
                       "response whose end doesn't reach the requested end must be rejected")

        // A currency that isn't present in the cost response must not fall back to another currency.
        let usdOnlyCost = UsageCostResponse(
            start: FlexDecimal(Decimal(range.startSec)),
            end: FlexDecimal(Decimal(range.endSec)),
            data: [CurrencyCostSeries(currency: "USD", series: [CostSeries(model: "deepseek-chat", buckets: [
                CostBucket(time: bucketTime(2026, 12, 28), cost: FlexDecimal(Decimal(7)))
            ])])]
        )
        let noUsdInLifetime = UsageAggregator.makeLifetime(amount: amount, cost: usdOnlyCost, query: range, currency: "CNY")
        SelfTest.equal(noUsdInLifetime?.cost, Decimal(0), "foreign-currency cost must not be summed as CNY")
        SelfTest.equal(noUsdInLifetime?.requests, 14)

        let usdOnlySnapshot = UsageAggregator.makeSnapshot(
            summary: makeSummary(),
            amount: makeAmount(),
            cost: usdOnlyCost,
            query: UsageTime.range(now: now, timeZone: aggregatorTZ),
            now: now,
            timeZone: aggregatorTZ
        )
        SelfTest.equal(usdOnlySnapshot.month.cost, Decimal(0), "CNY snapshot must not show USD cost as CNY")
        SelfTest.check(usdOnlySnapshot.dailyCosts.allSatisfy { $0.cost == 0 }, "CNY daily costs must ignore USD buckets")

        // Empty data → reject for the wide probe (fallback UI), but an empty paged window is just zero.
        let emptyAmount = UsageAmountResponse(
            start: FlexDecimal(Decimal(range.startSec)),
            end: FlexDecimal(Decimal(range.endSec)),
            series: []
        )
        let emptyCost = UsageCostResponse(
            start: FlexDecimal(Decimal(range.startSec)),
            end: FlexDecimal(Decimal(range.endSec)),
            data: []
        )
        SelfTest.check(UsageAggregator.makeLifetime(amount: emptyAmount, cost: emptyCost, query: range, currency: "CNY") == nil,
                       "empty lifetime response should return nil")
        SelfTest.check(UsageAggregator.makeLifetime(amount: emptyAmount, cost: emptyCost, query: range, currency: "CNY", allowEmpty: true) == .zero,
                       "empty paged window with allowEmpty should contribute zero")

        // Missing echoed end on both responses → unverifiable, reject.
        let noEndAmount = UsageAmountResponse(start: FlexDecimal(Decimal(range.startSec)), series: amount.series)
        let noEndCost = UsageCostResponse(start: FlexDecimal(Decimal(range.startSec)), data: cost.data)
        SelfTest.check(UsageAggregator.makeLifetime(amount: noEndAmount, cost: noEndCost, query: range, currency: "CNY") == nil,
                       "response without echoed end must be rejected")
        SelfTest.check(UsageAggregator.makeLifetime(amount: noEndAmount, cost: noEndCost, query: range, currency: "CNY", allowEmpty: true) == nil,
                       "paged window without echoed end must also be rejected")

        // Series objects exist but contain no buckets → wide probe rejects (falls back to paging).
        let noBucketAmount = UsageAmountResponse(
            start: FlexDecimal(Decimal(range.startSec)),
            end: FlexDecimal(Decimal(range.endSec)),
            series: [AmountSeries(model: "deepseek-chat", buckets: [])]
        )
        let noBucketCost = UsageCostResponse(
            start: FlexDecimal(Decimal(range.startSec)),
            end: FlexDecimal(Decimal(range.endSec)),
            data: [CurrencyCostSeries(currency: "CNY", series: [CostSeries(model: "deepseek-chat", buckets: [])])]
        )
        SelfTest.check(UsageAggregator.makeLifetime(amount: noBucketAmount, cost: noBucketCost, query: range, currency: "CNY") == nil,
                       "wide probe with zero in-range buckets must be rejected")
        SelfTest.check(UsageAggregator.makeLifetime(amount: noBucketAmount, cost: noBucketCost, query: range, currency: "CNY", allowEmpty: true) == .zero,
                       "empty paged window without buckets is still zero")

        // Snapshot lifetime fields survive a Codable round trip (cache).
        var snap = UsageAggregator.makeSnapshot(
            summary: makeSummary(),
            amount: makeAmount(),
            cost: makeCost(),
            query: UsageTime.range(now: now, timeZone: aggregatorTZ),
            now: now,
            timeZone: aggregatorTZ
        )
        snap.lifetime = PeriodUsage(
            cost: Decimal(string: "128.60")!,
            hitTokens: 1_420_000_000,
            missTokens: 310_000_000,
            outTokens: 130_000_000,
            requests: 42_180
        )
        snap.lifetimeCoveredThrough = "2026-12-29"
        do {
            let data = try JSONEncoder().encode(snap)
            let decoded = try JSONDecoder().decode(UsageSnapshot.self, from: data)
            SelfTest.equal(decoded, snap)
            SelfTest.equal(decoded.lifetime?.totalTokens, 1_860_000_000)
            SelfTest.equal(decoded.lifetimeCoveredThrough, "2026-12-29")
        } catch {
            SelfTest.check(false, "snapshot round trip failed: \(error)")
        }
    }

    // Millisecond echoes are normalized like bucket timestamps.
    do {
        let now = makeNow()
        let range = UsageTime.lifetimeRange(now: now, timeZone: aggregatorTZ)
        let ms = Decimal(1000)
        let amount = UsageAmountResponse(
            start: FlexDecimal(Decimal(range.startSec) * ms),
            end: FlexDecimal(Decimal(range.endSec) * ms),
            series: [AmountSeries(model: "deepseek-chat", buckets: [
                AmountBucket(time: bucketTime(2026, 12, 28), usage: TokenUsage(
                    promptCacheHitToken: FlexDecimal(Decimal(1000)),
                    request: FlexDecimal(Decimal(2))
                ))
            ])]
        )
        let cost = UsageCostResponse(
            start: FlexDecimal(Decimal(range.startSec) * ms),
            end: FlexDecimal(Decimal(range.endSec) * ms),
            data: [CurrencyCostSeries(currency: "CNY", series: [CostSeries(model: "deepseek-chat", buckets: [
                CostBucket(time: bucketTime(2026, 12, 28), cost: FlexDecimal(Decimal(string: "0.50")!))
            ])])]
        )
        let lifetime = UsageAggregator.makeLifetime(amount: amount, cost: cost, query: range, currency: "CNY")
        SelfTest.equal(lifetime?.requests, 2)
        SelfTest.equal(lifetime?.hitTokens, 1000)
        SelfTest.equal(lifetime?.cost, Decimal(string: "0.50"))
    }

    // Tightened tolerance: end 3 hours short is rejected; within 2 hours is accepted.
    do {
        let now = makeNow()
        let range = UsageTime.lifetimeRange(now: now, timeZone: aggregatorTZ)
        let series = [AmountSeries(model: "m", buckets: [AmountBucket(time: bucketTime(2026, 12, 28), usage: TokenUsage(request: FlexDecimal(Decimal(1))))])]
        func run(endOffset: Int) -> PeriodUsage? {
            let end = FlexDecimal(Decimal(range.endSec + endOffset))
            let amount = UsageAmountResponse(start: FlexDecimal(Decimal(range.startSec)), end: end, series: series)
            let cost = UsageCostResponse(start: FlexDecimal(Decimal(range.startSec)), end: end, data: [])
            return UsageAggregator.makeLifetime(amount: amount, cost: cost, query: range, currency: "CNY")
        }
        SelfTest.check(run(endOffset: -3 * 3600) == nil, "end 3h short must be rejected")
        SelfTest.equal(run(endOffset: -3600)?.requests, 1, "end within 2h tolerance is accepted")
        SelfTest.equal(run(endOffset: 0)?.requests, 1, "exact end is accepted")
    }

    // DST spring-forward (Europe/Berlin 2026-03-29): transition day is counted once, not dropped.
    do {
        let berlin = TimeZone(identifier: "Europe/Berlin")!
        let windows = UsageTime.dayRangeWindows(
            startDay: "2026-03-01",
            endDayExclusive: "2026-04-01",
            now: makeNow(),
            timeZone: berlin
        )
        SelfTest.equal(windows.count, 2)
        SelfTest.equal(windows[0].startDay, "2026-03-01")
        SelfTest.equal(windows[0].endDayExclusive, "2026-03-30")
        SelfTest.equal(windows[0].tzSec, 3600)
        SelfTest.equal(windows[1].startDay, "2026-03-30")
        SelfTest.equal(windows[1].endDayExclusive, "2026-04-01")
        SelfTest.equal(windows[1].tzSec, 7200)

        func response(for window: UsageQueryRange) -> (UsageAmountResponse, UsageCostResponse) {
            let mar29 = FlexDecimal(Decimal(utcEpoch(2026, 3, 29) - window.tzSec))
            let mar30 = FlexDecimal(Decimal(utcEpoch(2026, 3, 30) - window.tzSec))
            let series = [AmountSeries(model: "m", buckets: [
                AmountBucket(time: mar29, usage: TokenUsage(request: FlexDecimal(Decimal(1)))),
                AmountBucket(time: mar30, usage: TokenUsage(request: FlexDecimal(Decimal(1)))),
            ])]
            let start = FlexDecimal(Decimal(window.startSec))
            let end = FlexDecimal(Decimal(window.endSec))
            return (
                UsageAmountResponse(start: start, end: end, series: series),
                UsageCostResponse(start: start, end: end, data: [])
            )
        }
        let (a0, c0) = response(for: windows[0])
        let (a1, c1) = response(for: windows[1])
        let first = UsageAggregator.makeLifetime(amount: a0, cost: c0, query: windows[0], currency: "CNY", allowEmpty: true)
        let second = UsageAggregator.makeLifetime(amount: a1, cost: c1, query: windows[1], currency: "CNY", allowEmpty: true)
        SelfTest.equal(first?.requests, 1, "spring window 1 counts Mar 29")
        SelfTest.equal(second?.requests, 1, "spring window 2 counts Mar 30")
        SelfTest.equal((first?.requests ?? 0) + (second?.requests ?? 0), 2, "spring transition days are neither dropped nor doubled")
    }

    // DST boundary day is not double counted across split windows (Europe/Berlin 2026-10).
    do {
        let berlin = TimeZone(identifier: "Europe/Berlin")!
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = berlin
        let now = cal.date(from: DateComponents(year: 2026, month: 10, day: 31, hour: 12))!
        let windows = UsageTime.dayRangeWindows(startDay: "2026-10-01", endDayExclusive: "2026-11-01", now: now, timeZone: berlin)
        SelfTest.equal(windows.count, 2)
        func response(for window: UsageQueryRange) -> (UsageAmountResponse, UsageCostResponse) {
            let oct25 = FlexDecimal(Decimal(utcEpoch(2026, 10, 25) - window.tzSec))
            let oct26 = FlexDecimal(Decimal(utcEpoch(2026, 10, 26) - window.tzSec))
            let series = [AmountSeries(model: "m", buckets: [
                AmountBucket(time: oct25, usage: TokenUsage(request: FlexDecimal(Decimal(1)))),
                AmountBucket(time: oct26, usage: TokenUsage(request: FlexDecimal(Decimal(1)))),
            ])]
            let start = FlexDecimal(Decimal(window.startSec))
            let end = FlexDecimal(Decimal(window.endSec))
            return (
                UsageAmountResponse(start: start, end: end, series: series),
                UsageCostResponse(start: start, end: end, data: [])
            )
        }
        let (a0, c0) = response(for: windows[0])
        let (a1, c1) = response(for: windows[1])
        let first = UsageAggregator.makeLifetime(amount: a0, cost: c0, query: windows[0], currency: "CNY", allowEmpty: true)
        let second = UsageAggregator.makeLifetime(amount: a1, cost: c1, query: windows[1], currency: "CNY", allowEmpty: true)
        SelfTest.equal(first?.requests, 1, "window 1 counts Oct 25 only")
        SelfTest.equal(second?.requests, 1, "window 2 counts Oct 26 once")
        SelfTest.equal((first?.requests ?? 0) + (second?.requests ?? 0), 2, "no double count across DST split")
    }

    // USD-only wallet must not be overridden by a zero CNY entry elsewhere.
    do {
        let usdSummary = UserSummary(
            normalWallets: [WalletItem(balance: FlexDecimal(Decimal(5)), currency: "USD")],
            totalCosts: [
                CostTotal(currency: "CNY", amount: FlexDecimal(Decimal(0))),
                CostTotal(currency: "USD", amount: FlexDecimal(Decimal(1))),
            ]
        )
        let usdCost = UsageCostResponse(data: [
            CurrencyCostSeries(currency: "CNY", series: []),
            CurrencyCostSeries(currency: "USD", series: []),
        ])
        SelfTest.equal(UsageAggregator.primaryCurrency(summary: usdSummary, cost: usdCost), "USD")
        let balance = UsageAggregator.makeBalance(summary: usdSummary, currency: "USD")
        SelfTest.equal(balance.total, Decimal(5))
        SelfTest.equal(balance.currency, "USD")
    }
}
