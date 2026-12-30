// SPDX-License-Identifier: MIT
import AppKit
import WebKit

/// Presents DeepSeek's own sign-in page in a WKWebView window, reusing the
/// persistent website data store. Watches `localStorage.userToken` and hands
/// the token to the caller as soon as the page writes it.
@MainActor
final class LoginWindowController: NSObject, NSWindowDelegate, WKScriptMessageHandler {
    private var window: NSWindow?
    private var webView: WKWebView?
    private let onToken: (String) -> Void
    private var finished = false

    private static let tokenMessageName = "dsbToken"

    init(onToken: @escaping (String) -> Void) {
        self.onToken = onToken
        super.init()
    }

    func show() {
        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        finished = false

        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.userContentController.add(self, name: Self.tokenMessageName)
        configuration.userContentController.addUserScript(
            WKUserScript(source: Self.tokenWatchScript, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
        )

        let frame = NSRect(x: 0, y: 0, width: 460, height: 660)
        let webView = WKWebView(frame: frame, configuration: configuration)
        webView.autoresizingMask = [.width, .height]

        let window = NSWindow(
            contentRect: frame,
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = L10n.shared.str.loginWindowTitle
        window.contentView = webView
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()

        self.window = window
        self.webView = webView

        webView.load(URLRequest(url: URL(string: "https://platform.deepseek.com/usage")!))
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func close() {
        teardown()
    }

    private func teardown() {
        webView?.stopLoading()
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: Self.tokenMessageName)
        window?.delegate = nil
        window?.close()
        window = nil
        webView = nil
    }

    // MARK: WKScriptMessageHandler

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == Self.tokenMessageName,
              let token = message.body as? String,
              !token.isEmpty
        else { return }
        guard !finished else { return }
        finished = true
        teardown()
        onToken(token)
    }

    // MARK: NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        teardown()
    }

    static func clearWebsiteData() async {
        let store = WKWebsiteDataStore.default()
        await store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
    }

    /// Polls localStorage for the persisted auth token (stored as JSON `{value: "..."}`),
    /// tolerating both the wrapped and raw forms.
    private static let tokenWatchScript = #"""
    (function () {
      if (window.__dsbTokenWatchInstalled) { return; }
      window.__dsbTokenWatchInstalled = true;
      function extract() {
        try {
          var raw = window.localStorage.getItem('userToken');
          if (!raw) { return null; }
          try {
            var parsed = JSON.parse(raw);
            if (parsed && typeof parsed === 'object' && 'value' in parsed) {
              return typeof parsed.value === 'string' && parsed.value.length > 0 ? parsed.value : null;
            }
            if (typeof parsed === 'string' && parsed.length > 0) { return parsed; }
          } catch (e) {}
          return typeof raw === 'string' && raw.length > 0 ? raw : null;
        } catch (e) { return null; }
      }
      // Whatever token is already stored when this window opens belongs to a previous
      // (possibly expired) session — or to the account we're re-authenticating. Ignore it;
      // only a token that appears/changes after this window opened signals a fresh sign-in.
      // The baseline lives in sessionStorage so it survives navigations: the site may write
      // the new token and redirect before the 500 ms poll fires in the old document, and a
      // fresh document must not mistake that new token for the pre-existing baseline.
      var BASELINE_KEY = '__dsbTokenBaseline';
      var SENT_KEY = '__dsbTokenLastSent';
      var baseline = null;
      try { baseline = window.sessionStorage.getItem(BASELINE_KEY); } catch (e) {}
      if (baseline === null) {
        baseline = extract() || '';
        try { window.sessionStorage.setItem(BASELINE_KEY, baseline); } catch (e) {}
      }
      var lastSent = baseline;
      try {
        var storedSent = window.sessionStorage.getItem(SENT_KEY);
        if (storedSent !== null) { lastSent = storedSent; }
      } catch (e) {}
      setInterval(function () {
        var token = extract();
        if (token && token !== lastSent) {
          lastSent = token;
          try { window.sessionStorage.setItem(SENT_KEY, token); } catch (e) {}
          try {
            window.webkit.messageHandlers.dsbToken.postMessage(token);
          } catch (e) {}
        }
      }, 500);
    })();
    """#
}
