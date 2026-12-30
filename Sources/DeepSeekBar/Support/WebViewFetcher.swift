// SPDX-License-Identifier: MIT
import AppKit
import WebKit
import DeepSeekBarCore

/// Fallback transport: runs a same-origin `fetch` inside a hidden WKWebView that
/// shares the persistent website data store with the login window. Used only when
/// the native request is challenged by the platform's risk control.
@MainActor
final class WebViewFetcher: NSObject {
    private var webView: WKWebView?
    private var loadedAt: Date?
    /// Single in-flight page-load task shared by concurrent callers, so nobody runs
    /// JS against a page that is still loading. `loadedAt` is only set once the page
    /// is confirmed ready.
    private var loadTask: Task<Void, Error>?
    private var loadGeneration = 0
    private var idleReleaseTask: Task<Void, Never>?

    /// The hidden web view (and its WebContent/GPU helper processes, tens of MB)
    /// is torn down after this much inactivity so it never lingers for the whole
    /// app lifetime once the fallback has been used.
    private static let idleTimeout: Duration = .seconds(180)
    private static let loadDeadline: TimeInterval = 15
    private static let requestTimeoutMS = 15_000

    /// Drops the web view immediately (logout / session reset).
    func clear() {
        releaseWebView()
    }

    private func releaseWebView() {
        idleReleaseTask?.cancel()
        idleReleaseTask = nil
        loadTask?.cancel()
        loadTask = nil
        loadGeneration += 1
        webView?.stopLoading()
        webView = nil
        loadedAt = nil
    }

    private func scheduleIdleRelease() {
        idleReleaseTask?.cancel()
        idleReleaseTask = Task { [weak self] in
            try? await Task.sleep(for: Self.idleTimeout)
            guard !Task.isCancelled else { return }
            self?.releaseWebView()
        }
    }

    func fetch(path: String, query: [URLQueryItem], token: String) async throws -> Data {
        // A pending idle release from an earlier fetch would tear down the web view
        // while this request is in flight; cancel it and reschedule after completion.
        idleReleaseTask?.cancel()
        idleReleaseTask = nil
        let webView = try await ensureLoaded()
        defer { scheduleIdleRelease() }

        var components = URLComponents()
        components.path = path
        if !query.isEmpty { components.queryItems = query }
        let relativeURL = components.string ?? path
        let headers = DeepSeekClient.headers(token: token)

        // AbortSignal.timeout guarantees the JS fetch never hangs a refresh forever.
        let script = """
        const resp = await fetch(url, {
            method: "GET",
            headers: headers,
            credentials: "include",
            signal: AbortSignal.timeout(\(Self.requestTimeoutMS))
        });
        const text = await resp.text();
        return JSON.stringify({ status: resp.status, text: text });
        """
        do {
            let result = try await webView.callAsyncJavaScript(
                script,
                arguments: ["url": relativeURL, "headers": headers],
                in: nil,
                contentWorld: .page
            )
            guard let string = result as? String,
                  let raw = string.data(using: .utf8),
                  let object = try JSONSerialization.jsonObject(with: raw) as? [String: Any],
                  let status = object["status"] as? Int,
                  let text = object["text"] as? String
            else {
                throw DeepSeekAPIError.challenge
            }
            if status == 401 { throw DeepSeekAPIError.unauthorized }
            guard (200..<300).contains(status), let body = text.data(using: .utf8) else {
                throw DeepSeekAPIError.challenge
            }
            return body
        } catch let error as DeepSeekAPIError {
            throw error
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw DeepSeekAPIError.challenge
        }
    }

    private func ensureLoaded() async throws -> WKWebView {
        // An already-loaded view stays usable for as long as it's kept alive; lifetime is
        // governed by the idle-release timer (180s), not by the age of `loadedAt`.
        if let webView, loadedAt != nil {
            return webView
        }

        // Join an in-flight load instead of racing it.
        if let task = loadTask, let existing = webView {
            let generation = loadGeneration
            do {
                try await task.value
            } catch {
                cleanupFailedLoad(generation: generation, webView: existing)
                if error is CancellationError { throw error }
                throw DeepSeekAPIError.challenge
            }
            if loadedAt != nil {
                return existing
            }
        }

        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        let webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 1000, height: 700), configuration: configuration)
        self.webView?.stopLoading()
        self.webView = webView
        loadedAt = nil
        loadTask?.cancel()
        loadGeneration += 1
        let generation = loadGeneration
        let task = Task { @MainActor [weak self] () throws -> Void in
            guard let self else { throw CancellationError() }
            try await self.waitUntilReady(webView)
            guard self.loadGeneration == generation, self.webView === webView else {
                throw CancellationError()
            }
            self.loadedAt = Date()
            self.loadTask = nil
        }
        loadTask = task
        do {
            try await task.value
        } catch {
            cleanupFailedLoad(generation: generation, webView: webView)
            if error is CancellationError { throw error }
            throw DeepSeekAPIError.challenge
        }
        return webView
    }

    private func cleanupFailedLoad(generation: Int, webView: WKWebView) {
        guard loadGeneration == generation, self.webView === webView else { return }
        webView.stopLoading()
        self.webView = nil
        loadedAt = nil
        loadTask = nil
    }

    private func waitUntilReady(_ webView: WKWebView) async throws {
        webView.load(URLRequest(url: PlatformPath.usagePageURL))
        let deadline = Date().addingTimeInterval(Self.loadDeadline)
        while Date() < deadline {
            try Task.checkCancellation()
            let ready = (try? await webView.evaluateJavaScript("document.readyState")) as? String
            let origin = (try? await webView.evaluateJavaScript("location.origin")) as? String
            if ready == "complete", origin == "https://platform.deepseek.com" {
                return
            }
            try? await Task.sleep(for: .milliseconds(200))
        }
        throw DeepSeekAPIError.challenge
    }
}
