// SPDX-License-Identifier: MIT
import Foundation

public enum PlatformPath {
    public static let summary = "/api/v0/users/get_user_summary"
    public static let usageAmount = "/api/v0/usage/by_api_key/amount"
    public static let usageCost = "/api/v0/usage/by_api_key/cost"
    public static let usagePageURL = URL(string: "https://platform.deepseek.com/usage")!
}

public enum DeepSeekAPIError: Error, Equatable, Sendable {
    case unauthorized
    case challenge
    case http(Int)
    case business(code: Int, message: String?)
    case decoding(String)
    case network(String)
}

public extension DeepSeekAPIError {
    var userMessage: String { userMessage(language: .zh) }

    func userMessage(language: AppLanguage) -> String {
        switch self {
        case .unauthorized:
            return language == .zh ? "登录已过期，请重新登录。" : "Your session expired. Please sign in again."
        case .challenge:
            return language == .zh
                ? "请求被平台风控拦截，请稍后重试或重新登录。"
                : "The request was blocked by platform protection. Try again later or sign in again."
        case .http(let code):
            return language == .zh ? "服务暂时不可用（HTTP \(code)）。" : "Service temporarily unavailable (HTTP \(code))."
        case .business(let code, let message):
            if let message, !message.isEmpty { return message }
            return language == .zh ? "接口返回错误（\(code)）。" : "API error (\(code))."
        case .decoding:
            return language == .zh
                ? "数据格式无法解析，平台接口可能已变更。"
                : "Could not parse the response. The platform API may have changed."
        case .network(let message):
            if language == .zh { return "网络连接失败：\(message)" }
            let detail: String
            switch message {
            case "无效的响应": detail = "Invalid response"
            case "无效的 URL": detail = "Invalid URL"
            default: detail = message
            }
            return "Network error: \(detail)"
        }
    }
}

public protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (data: Data, response: HTTPURLResponse)
}

public struct URLSessionTransport: HTTPTransport {
    public init() {}

    public func send(_ request: URLRequest) async throws -> (data: Data, response: HTTPURLResponse) {
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw DeepSeekAPIError.network("无效的响应")
            }
            return (data, http)
        } catch let error as DeepSeekAPIError {
            throw error
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch let error as CancellationError {
            throw error
        } catch {
            throw DeepSeekAPIError.network(error.localizedDescription)
        }
    }
}

/// Client for the DeepSeek platform web endpoints used by the usage page.
public struct DeepSeekClient: Sendable {
    public struct Configuration: Sendable {
        public var baseURL: URL
        public var bundleID: String
        public var clientVersion: String
        public var locale: String
        public var timeZoneOffsetProvider: @Sendable () -> Int

        public init(
            baseURL: URL = URL(string: "https://platform.deepseek.com")!,
            bundleID: String = "com.deepseek.chat",
            clientVersion: String = "1.0.1",
            locale: String = "zh_CN",
            timeZoneOffsetProvider: @escaping @Sendable () -> Int = { TimeZone.current.secondsFromGMT() }
        ) {
            self.baseURL = baseURL
            self.bundleID = bundleID
            self.clientVersion = clientVersion
            self.locale = locale
            self.timeZoneOffsetProvider = timeZoneOffsetProvider
        }
    }

    public static let authErrorCodes: Set<Int> = [40002, 40003, 401]

    public let configuration: Configuration
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport = URLSessionTransport(), configuration: Configuration = Configuration()) {
        self.transport = transport
        self.configuration = configuration
    }

    /// Headers sent alongside every platform request (also reused by the WebView fallback).
    public static func headers(token: String, configuration: Configuration = Configuration()) -> [String: String] {
        [
            "Accept": "application/json, text/plain, */*",
            "Authorization": "Bearer \(token)",
            "x-client-bundle-id": configuration.bundleID,
            "x-client-platform": "web",
            "x-client-version": configuration.clientVersion,
            "x-client-locale": configuration.locale,
            "x-client-timezone-offset": String(configuration.timeZoneOffsetProvider()),
        ]
    }

    public func makeRequest(path: String, query: [URLQueryItem], token: String) throws -> URLRequest {
        var components = URLComponents(url: configuration.baseURL, resolvingAgainstBaseURL: false)
        components?.path = path
        if !query.isEmpty { components?.queryItems = query }
        guard let url = components?.url else { throw DeepSeekAPIError.network("无效的 URL") }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 20
        for (name, value) in Self.headers(token: token, configuration: configuration) {
            request.setValue(value, forHTTPHeaderField: name)
        }
        return request
    }

    /// Performs a GET request and validates the platform envelope. Returns the raw JSON body.
    public func get(path: String, query: [URLQueryItem] = [], token: String) async throws -> Data {
        let request = try makeRequest(path: path, query: query, token: token)
        let (data, response) = try await transport.send(request)
        switch response.statusCode {
        case 200..<300:
            break
        case 401:
            throw DeepSeekAPIError.unauthorized
        case 403:
            throw DeepSeekAPIError.challenge
        default:
            throw DeepSeekAPIError.http(response.statusCode)
        }
        try Self.validateEnvelope(data)
        return data
    }

    static func validateEnvelope(_ data: Data) throws {
        struct Meta: Decodable {
            let code: Int?
            let msg: String?
            let data: MetaData?
            struct MetaData: Decodable {
                let bizCode: Int?
                let bizMsg: String?
                enum CodingKeys: String, CodingKey {
                    case bizCode = "biz_code"
                    case bizMsg = "biz_msg"
                }
            }
        }
        // If the body is not an envelope at all, let the typed decoder report the problem.
        guard let meta = try? JSONDecoder().decode(Meta.self, from: data) else { return }
        let code = meta.code ?? 0
        if Self.authErrorCodes.contains(code) { throw DeepSeekAPIError.unauthorized }
        if code != 0 { throw DeepSeekAPIError.business(code: code, message: meta.msg) }
        if let biz = meta.data {
            let bizCode = biz.bizCode ?? 0
            if Self.authErrorCodes.contains(bizCode) { throw DeepSeekAPIError.unauthorized }
            if bizCode != 0 { throw DeepSeekAPIError.business(code: bizCode, message: biz.bizMsg) }
        }
    }

    public static func decodePayload<T: Decodable & Sendable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            let envelope = try JSONDecoder().decode(APIEnvelope<T>.self, from: data)
            let code = envelope.code ?? 0
            if Self.authErrorCodes.contains(code) { throw DeepSeekAPIError.unauthorized }
            if code != 0 { throw DeepSeekAPIError.business(code: code, message: envelope.msg) }
            if let payload = envelope.data?.bizData {
                let bizCode = envelope.data?.bizCode ?? 0
                if Self.authErrorCodes.contains(bizCode) { throw DeepSeekAPIError.unauthorized }
                if bizCode != 0 { throw DeepSeekAPIError.business(code: bizCode, message: envelope.data?.bizMsg) }
                return payload
            }
            let bizCode = envelope.data?.bizCode ?? code
            if Self.authErrorCodes.contains(bizCode) { throw DeepSeekAPIError.unauthorized }
            throw DeepSeekAPIError.business(code: bizCode, message: envelope.data?.bizMsg ?? envelope.msg)
        } catch let error as DeepSeekAPIError {
            throw error
        } catch {
            throw DeepSeekAPIError.decoding(String(describing: error))
        }
    }

    public static func decodeSummary(from data: Data) throws -> UserSummary {
        try decodePayload(UserSummary.self, from: data)
    }

    public static func decodeUsageAmount(from data: Data) throws -> UsageAmountResponse {
        try decodePayload(UsageAmountResponse.self, from: data)
    }

    public static func decodeUsageCost(from data: Data) throws -> UsageCostResponse {
        try decodePayload(UsageCostResponse.self, from: data)
    }
}
