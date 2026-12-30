// SPDX-License-Identifier: MIT
import Foundation
import DeepSeekBarCore

func runDecodingTests() async {
    SelfTest.suite("Decoding")

    do {
        let json = """
        {"code":0,"msg":"","data":{"biz_code":0,"biz_msg":"","biz_data":{
          "current_token":"1.24M",
          "total_usage":"128.60",
          "monthly_usage":"18.47",
          "total_available_token_estimation":12300000,
          "normal_wallets":[{"balance":"40.00","currency":"CNY","token_estimation":11800000}],
          "bonus_wallets":[{"balance":"2.10","currency":"CNY","token_estimation":500000}],
          "total_costs":[{"currency":"CNY","amount":"128.60"}]
        }}}
        """
        let summary = try DeepSeekClient.decodeSummary(from: Data(json.utf8))
        SelfTest.equal(summary.totalAvailableTokenEstimation?.int64Value, 12_300_000)
        SelfTest.equal(summary.normalWallets.count, 1)
        SelfTest.equal(summary.normalWallets.first?.balance.value, Decimal(string: "40.00"))
        SelfTest.equal(summary.bonusWallets.first?.currency, "CNY")
        SelfTest.equal(summary.totalCosts.first?.amount.value, Decimal(string: "128.60"))
        SelfTest.equal(summary.monthlyUsage?.value, Decimal(string: "18.47"))
    } catch {
        SelfTest.check(false, "summary decode threw \(error)")
    }

    do {
        let json = """
        {"code":0,"data":{"biz_code":0,"biz_data":{
          "start":1795881600,"end":1798387200,"bucket":86400,
          "models":["deepseek-chat"],
          "series":[{
            "api_key":{"tracking_id":"abc","name":"prod","sensitive_id":"sk-***","valid":true,"project_id":"p1","project_name":"default","project_status":"NORMAL"},
            "model":"deepseek-chat",
            "buckets":[{"time":1798300800,"usage":{"PROMPT_CACHE_HIT_TOKEN":820000,"PROMPT_CACHE_MISS_TOKEN":"310000","RESPONSE_TOKEN":110000,"REQUEST":56}}]
          }]
        }}}
        """
        let response = try DeepSeekClient.decodeUsageAmount(from: Data(json.utf8))
        SelfTest.equal(response.bucket?.int64Value, 86_400)
        SelfTest.equal(response.series.count, 1)
        if let series = response.series.first {
            SelfTest.equal(series.model, "deepseek-chat")
            SelfTest.equal(series.apiKey?.trackingId, "abc")
            SelfTest.equal(series.apiKey?.name, "prod")
            if let usage = series.buckets.first?.usage {
                SelfTest.equal(usage.promptCacheHitToken?.int64Value, 820_000)
                SelfTest.equal(usage.promptCacheMissToken?.int64Value, 310_000)
                SelfTest.equal(usage.responseToken?.int64Value, 110_000)
                SelfTest.equal(usage.request?.int64Value, 56)
            } else {
                SelfTest.check(false, "missing usage bucket")
            }
        } else {
            SelfTest.check(false, "missing series")
        }
    } catch {
        SelfTest.check(false, "amount decode threw \(error)")
    }

    do {
        let json = """
        {"code":0,"data":{"biz_code":0,"biz_data":{
          "start":1,"end":2,"bucket":86400,
          "data":[{"currency":"CNY","series":[
            {"api_key":null,"model":"deepseek-chat","buckets":[{"time":1798300800,"cost":"0.83"},{"time":1798214400,"cost":0.42}]}
          ]}]
        }}}
        """
        let response = try DeepSeekClient.decodeUsageCost(from: Data(json.utf8))
        SelfTest.equal(response.data.count, 1)
        SelfTest.equal(response.data.first?.currency, "CNY")
        if let series = response.data.first?.series.first {
            SelfTest.check(series.apiKey == nil, "api_key null should decode to nil")
            SelfTest.equal(series.buckets.map(\.cost.value), [Decimal(string: "0.83"), Decimal(string: "0.42")])
        } else {
            SelfTest.check(false, "missing cost series")
        }
    } catch {
        SelfTest.check(false, "cost decode threw \(error)")
    }

    SelfTest.expectThrows(DeepSeekAPIError.unauthorized) {
        _ = try DeepSeekClient.decodeSummary(from: Data(#"{"code":40003,"msg":"INVALID_TOKEN","data":null}"#.utf8))
    }
    SelfTest.expectThrows(DeepSeekAPIError.business(code: 123, message: "boom")) {
        _ = try DeepSeekClient.decodeUsageCost(from: Data(#"{"code":0,"msg":"","data":{"biz_code":123,"biz_msg":"boom"}}"#.utf8))
    }

    do {
        _ = try DeepSeekClient.decodeSummary(from: Data("not json".utf8))
        SelfTest.check(false, "malformed body should throw")
    } catch let error as DeepSeekAPIError {
        if case .decoding = error {
            SelfTest.check(true)
        } else {
            SelfTest.check(false, "expected decoding error, got \(error)")
        }
    } catch {
        SelfTest.check(false, "unexpected error \(error)")
    }

    // Headers & query
    do {
        let body = Data(#"{"code":0,"data":{"biz_code":0,"biz_data":{"start":1,"end":2,"bucket":86400,"data":[]}}}"#.utf8)
        let transport = RecordingTransport { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: nil)!
            return (body, response)
        }
        let config = DeepSeekClient.Configuration(timeZoneOffsetProvider: { 28800 })
        let client = DeepSeekClient(transport: transport, configuration: config)
        let query = [
            URLQueryItem(name: "start", value: "100"),
            URLQueryItem(name: "end", value: "200"),
            URLQueryItem(name: "tz", value: "28800"),
        ]
        _ = try await client.get(path: PlatformPath.usageCost, query: query, token: "tok123")
        if let request = transport.requests.first {
            SelfTest.equal(request.url?.path, "/api/v0/usage/by_api_key/cost")
            SelfTest.equal(request.url?.query, "start=100&end=200&tz=28800")
            SelfTest.equal(request.value(forHTTPHeaderField: "Authorization"), "Bearer tok123")
            SelfTest.equal(request.value(forHTTPHeaderField: "x-client-platform"), "web")
            SelfTest.equal(request.value(forHTTPHeaderField: "x-client-version"), "1.0.1")
            SelfTest.equal(request.value(forHTTPHeaderField: "x-client-timezone-offset"), "28800")
            SelfTest.equal(request.value(forHTTPHeaderField: "x-client-bundle-id"), "com.deepseek.chat")
        } else {
            SelfTest.check(false, "no request recorded")
        }
    } catch {
        SelfTest.check(false, "client request threw \(error)")
    }

    // HTTP status mapping
    let statusCases: [(Int, DeepSeekAPIError)] = [
        (401, .unauthorized),
        (403, .challenge),
        (502, .http(502)),
    ]
    for (status, expected) in statusCases {
        let transport = RecordingTransport { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil)!
            return (Data(), response)
        }
        let client = DeepSeekClient(transport: transport)
        do {
            _ = try await client.get(path: PlatformPath.summary, token: "t")
            SelfTest.check(false, "expected error for status \(status)")
        } catch let error as DeepSeekAPIError {
            SelfTest.equal(error, expected)
        } catch {
            SelfTest.check(false, "unexpected error \(error)")
        }
    }
}

final class RecordingTransport: HTTPTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var _requests: [URLRequest] = []
    private let handler: @Sendable (URLRequest) throws -> (Data, HTTPURLResponse)

    init(handler: @escaping @Sendable (URLRequest) throws -> (Data, HTTPURLResponse)) {
        self.handler = handler
    }

    var requests: [URLRequest] {
        lock.withLock { _requests }
    }

    func send(_ request: URLRequest) async throws -> (data: Data, response: HTTPURLResponse) {
        lock.withLock { _requests.append(request) }
        return try handler(request)
    }
}
