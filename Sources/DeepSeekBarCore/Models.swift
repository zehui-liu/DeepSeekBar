// SPDX-License-Identifier: MIT
import Foundation

// MARK: - Flexible scalar

/// A decimal value that decodes from either a JSON number or a numeric string.
/// The platform API mixes both representations (e.g. balances as strings, costs as numbers).
public struct FlexDecimal: Hashable, Sendable, Codable, Comparable {
    public var value: Decimal

    public init(_ value: Decimal) {
        self.value = value
    }

    public init?(string: String) {
        guard let d = Decimal(string: string.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        self.value = d
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let string = try? container.decode(String.self) {
            guard let d = Decimal(string: string.trimmingCharacters(in: .whitespacesAndNewlines)) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid decimal string: \(string)")
            }
            self.value = d
        } else if let decimal = try? container.decode(Decimal.self) {
            self.value = decimal
        } else if let int = try? container.decode(Int64.self) {
            self.value = Decimal(int)
        } else if let double = try? container.decode(Double.self) {
            self.value = Decimal(double)
        } else {
            throw DecodingError.typeMismatch(
                FlexDecimal.self,
                DecodingError.Context(codingPath: container.codingPath, debugDescription: "Expected number or numeric string")
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }

    public static func < (lhs: FlexDecimal, rhs: FlexDecimal) -> Bool {
        lhs.value < rhs.value
    }

    public var doubleValue: Double {
        NSDecimalNumber(decimal: value).doubleValue
    }

    public var int64Value: Int64 {
        NSDecimalNumber(decimal: value).int64Value
    }
}

// MARK: - Envelope

public struct APIEnvelope<Payload: Decodable & Sendable>: Decodable, Sendable {
    public let code: Int?
    public let msg: String?
    public let data: APIData<Payload>?

    public init(code: Int?, msg: String?, data: APIData<Payload>?) {
        self.code = code
        self.msg = msg
        self.data = data
    }
}

public struct APIData<Payload: Decodable & Sendable>: Decodable, Sendable {
    public let bizCode: Int?
    public let bizMsg: String?
    public let bizData: Payload?

    public init(bizCode: Int?, bizMsg: String?, bizData: Payload?) {
        self.bizCode = bizCode
        self.bizMsg = bizMsg
        self.bizData = bizData
    }

    enum CodingKeys: String, CodingKey {
        case bizCode = "biz_code"
        case bizMsg = "biz_msg"
        case bizData = "biz_data"
    }
}

// MARK: - User summary

public struct WalletItem: Decodable, Sendable, Equatable {
    public let balance: FlexDecimal
    public let currency: String
    public let tokenEstimation: FlexDecimal?

    public init(balance: FlexDecimal, currency: String, tokenEstimation: FlexDecimal? = nil) {
        self.balance = balance
        self.currency = currency
        self.tokenEstimation = tokenEstimation
    }

    enum CodingKeys: String, CodingKey {
        case balance
        case currency
        case tokenEstimation = "token_estimation"
    }
}

public struct CostTotal: Decodable, Sendable, Equatable {
    public let currency: String
    public let amount: FlexDecimal

    public init(currency: String, amount: FlexDecimal) {
        self.currency = currency
        self.amount = amount
    }
}

public struct UserSummary: Decodable, Sendable, Equatable {
    public let currentToken: FlexDecimal?
    public let totalUsage: FlexDecimal?
    public let monthlyUsage: FlexDecimal?
    public let totalAvailableTokenEstimation: FlexDecimal?
    public let normalWallets: [WalletItem]
    public let bonusWallets: [WalletItem]
    public let totalCosts: [CostTotal]

    public init(
        currentToken: FlexDecimal? = nil,
        totalUsage: FlexDecimal? = nil,
        monthlyUsage: FlexDecimal? = nil,
        totalAvailableTokenEstimation: FlexDecimal? = nil,
        normalWallets: [WalletItem] = [],
        bonusWallets: [WalletItem] = [],
        totalCosts: [CostTotal] = []
    ) {
        self.currentToken = currentToken
        self.totalUsage = totalUsage
        self.monthlyUsage = monthlyUsage
        self.totalAvailableTokenEstimation = totalAvailableTokenEstimation
        self.normalWallets = normalWallets
        self.bonusWallets = bonusWallets
        self.totalCosts = totalCosts
    }

    enum CodingKeys: String, CodingKey {
        case currentToken = "current_token"
        case totalUsage = "total_usage"
        case monthlyUsage = "monthly_usage"
        case totalAvailableTokenEstimation = "total_available_token_estimation"
        case normalWallets = "normal_wallets"
        case bonusWallets = "bonus_wallets"
        case totalCosts = "total_costs"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        currentToken = try c.decodeIfPresent(FlexDecimal.self, forKey: .currentToken)
        totalUsage = try c.decodeIfPresent(FlexDecimal.self, forKey: .totalUsage)
        monthlyUsage = try c.decodeIfPresent(FlexDecimal.self, forKey: .monthlyUsage)
        totalAvailableTokenEstimation = try c.decodeIfPresent(FlexDecimal.self, forKey: .totalAvailableTokenEstimation)
        normalWallets = try c.decodeIfPresent([WalletItem].self, forKey: .normalWallets) ?? []
        bonusWallets = try c.decodeIfPresent([WalletItem].self, forKey: .bonusWallets) ?? []
        totalCosts = try c.decodeIfPresent([CostTotal].self, forKey: .totalCosts) ?? []
    }
}

// MARK: - Usage amount (tokens / requests)

public struct APIKeyInfo: Decodable, Sendable, Equatable {
    public let trackingId: String?
    public let name: String?
    public let sensitiveId: String?
    public let valid: Bool?
    public let projectId: String?
    public let projectName: String?
    public let projectStatus: String?

    public init(trackingId: String? = nil, name: String? = nil) {
        self.trackingId = trackingId
        self.name = name
        self.sensitiveId = nil
        self.valid = nil
        self.projectId = nil
        self.projectName = nil
        self.projectStatus = nil
    }

    enum CodingKeys: String, CodingKey {
        case trackingId = "tracking_id"
        case name
        case sensitiveId = "sensitive_id"
        case valid
        case projectId = "project_id"
        case projectName = "project_name"
        case projectStatus = "project_status"
    }
}

public struct TokenUsage: Decodable, Sendable, Equatable {
    public let promptCacheHitToken: FlexDecimal?
    public let promptCacheMissToken: FlexDecimal?
    public let responseToken: FlexDecimal?
    public let request: FlexDecimal?

    public init(
        promptCacheHitToken: FlexDecimal? = nil,
        promptCacheMissToken: FlexDecimal? = nil,
        responseToken: FlexDecimal? = nil,
        request: FlexDecimal? = nil
    ) {
        self.promptCacheHitToken = promptCacheHitToken
        self.promptCacheMissToken = promptCacheMissToken
        self.responseToken = responseToken
        self.request = request
    }

    enum CodingKeys: String, CodingKey {
        case promptCacheHitToken = "PROMPT_CACHE_HIT_TOKEN"
        case promptCacheMissToken = "PROMPT_CACHE_MISS_TOKEN"
        case responseToken = "RESPONSE_TOKEN"
        case request = "REQUEST"
    }
}

public struct AmountBucket: Decodable, Sendable, Equatable {
    public let time: FlexDecimal
    public let usage: TokenUsage

    public init(time: FlexDecimal, usage: TokenUsage) {
        self.time = time
        self.usage = usage
    }
}

public struct AmountSeries: Decodable, Sendable, Equatable {
    public let apiKey: APIKeyInfo?
    public let model: String
    public let buckets: [AmountBucket]

    public init(apiKey: APIKeyInfo? = nil, model: String, buckets: [AmountBucket]) {
        self.apiKey = apiKey
        self.model = model
        self.buckets = buckets
    }

    enum CodingKeys: String, CodingKey {
        case apiKey = "api_key"
        case model
        case buckets
    }
}

public struct UsageAmountResponse: Decodable, Sendable, Equatable {
    public let start: FlexDecimal?
    public let end: FlexDecimal?
    public let bucket: FlexDecimal?
    public let models: [String]
    public let series: [AmountSeries]

    public init(start: FlexDecimal? = nil, end: FlexDecimal? = nil, bucket: FlexDecimal? = nil, models: [String] = [], series: [AmountSeries]) {
        self.start = start
        self.end = end
        self.bucket = bucket
        self.models = models
        self.series = series
    }

    enum CodingKeys: String, CodingKey {
        case start, end, bucket, models, series
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        start = try c.decodeIfPresent(FlexDecimal.self, forKey: .start)
        end = try c.decodeIfPresent(FlexDecimal.self, forKey: .end)
        bucket = try c.decodeIfPresent(FlexDecimal.self, forKey: .bucket)
        models = try c.decodeIfPresent([String].self, forKey: .models) ?? []
        series = try c.decodeIfPresent([AmountSeries].self, forKey: .series) ?? []
    }
}

// MARK: - Usage cost

public struct CostBucket: Decodable, Sendable, Equatable {
    public let time: FlexDecimal
    public let cost: FlexDecimal

    public init(time: FlexDecimal, cost: FlexDecimal) {
        self.time = time
        self.cost = cost
    }
}

public struct CostSeries: Decodable, Sendable, Equatable {
    public let apiKey: APIKeyInfo?
    public let model: String
    public let buckets: [CostBucket]

    public init(apiKey: APIKeyInfo? = nil, model: String, buckets: [CostBucket]) {
        self.apiKey = apiKey
        self.model = model
        self.buckets = buckets
    }

    enum CodingKeys: String, CodingKey {
        case apiKey = "api_key"
        case model
        case buckets
    }
}

public struct CurrencyCostSeries: Decodable, Sendable, Equatable {
    public let currency: String
    public let series: [CostSeries]

    public init(currency: String, series: [CostSeries]) {
        self.currency = currency
        self.series = series
    }
}

public struct UsageCostResponse: Decodable, Sendable, Equatable {
    public let start: FlexDecimal?
    public let end: FlexDecimal?
    public let bucket: FlexDecimal?
    public let data: [CurrencyCostSeries]

    public init(start: FlexDecimal? = nil, end: FlexDecimal? = nil, bucket: FlexDecimal? = nil, data: [CurrencyCostSeries]) {
        self.start = start
        self.end = end
        self.bucket = bucket
        self.data = data
    }

    enum CodingKeys: String, CodingKey {
        case start, end, bucket, data
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        start = try c.decodeIfPresent(FlexDecimal.self, forKey: .start)
        end = try c.decodeIfPresent(FlexDecimal.self, forKey: .end)
        bucket = try c.decodeIfPresent(FlexDecimal.self, forKey: .bucket)
        data = try c.decodeIfPresent([CurrencyCostSeries].self, forKey: .data) ?? []
    }
}

// MARK: - Domain snapshot (cached & displayed)

public struct BalanceSnapshot: Codable, Sendable, Equatable {
    public var currency: String
    public var total: Decimal
    public var toppedUp: Decimal
    public var granted: Decimal
    public var estimatedTokens: Int64?
    public var lifetimeCost: Decimal?

    public init(currency: String, total: Decimal, toppedUp: Decimal, granted: Decimal, estimatedTokens: Int64? = nil, lifetimeCost: Decimal? = nil) {
        self.currency = currency
        self.total = total
        self.toppedUp = toppedUp
        self.granted = granted
        self.estimatedTokens = estimatedTokens
        self.lifetimeCost = lifetimeCost
    }
}

public struct PeriodUsage: Codable, Sendable, Equatable {
    public var cost: Decimal
    public var hitTokens: Int64
    public var missTokens: Int64
    public var outTokens: Int64
    public var requests: Int64

    public init(cost: Decimal = 0, hitTokens: Int64 = 0, missTokens: Int64 = 0, outTokens: Int64 = 0, requests: Int64 = 0) {
        self.cost = cost
        self.hitTokens = hitTokens
        self.missTokens = missTokens
        self.outTokens = outTokens
        self.requests = requests
    }

    public static let zero = PeriodUsage()

    public var totalTokens: Int64 { hitTokens + missTokens + outTokens }

    public var inputTokens: Int64 { hitTokens + missTokens }

    public static func + (lhs: PeriodUsage, rhs: PeriodUsage) -> PeriodUsage {
        PeriodUsage(
            cost: lhs.cost + rhs.cost,
            hitTokens: lhs.hitTokens + rhs.hitTokens,
            missTokens: lhs.missTokens + rhs.missTokens,
            outTokens: lhs.outTokens + rhs.outTokens,
            requests: lhs.requests + rhs.requests
        )
    }
}

public struct DailyCostPoint: Codable, Sendable, Equatable, Identifiable {
    public var dayKey: String
    public var cost: Decimal

    public init(dayKey: String, cost: Decimal) {
        self.dayKey = dayKey
        self.cost = cost
    }

    public var id: String { dayKey }
}

public struct UsageSnapshot: Codable, Sendable, Equatable {
    public var fetchedAt: Date
    public var balance: BalanceSnapshot
    public var today: PeriodUsage
    public var month: PeriodUsage
    public var dailyCosts: [DailyCostPoint]
    /// All-time usage (cost + tokens + requests). `nil` → cumulative tokens aren't available.
    public var lifetime: PeriodUsage?
    /// Day key (exclusive end, usually tomorrow) through which `lifetime` is valid;
    /// computed once per day, so cached values are reused until the day rolls over.
    public var lifetimeCoveredThrough: String?

    public init(
        fetchedAt: Date,
        balance: BalanceSnapshot,
        today: PeriodUsage,
        month: PeriodUsage,
        dailyCosts: [DailyCostPoint],
        lifetime: PeriodUsage? = nil,
        lifetimeCoveredThrough: String? = nil
    ) {
        self.fetchedAt = fetchedAt
        self.balance = balance
        self.today = today
        self.month = month
        self.dailyCosts = dailyCosts
        self.lifetime = lifetime
        self.lifetimeCoveredThrough = lifetimeCoveredThrough
    }

    /// Day key ("yyyy-MM-dd") of the newest daily bucket in the snapshot.
    public var todayKey: String? { dailyCosts.last?.dayKey }
}
