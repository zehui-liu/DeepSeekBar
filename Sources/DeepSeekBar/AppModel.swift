// SPDX-License-Identifier: MIT
import AppKit
import Darwin
import Foundation
import Observation
import DeepSeekBarCore

@MainActor
@Observable
final class AppModel {
    enum LoadState: Equatable {
        case idle
        case loading
        case normal
        case stale
        case loggedOut
        case failed(String)
    }

    enum Period: String, Hashable {
        case today
        case month
        case cumulative
    }

    enum TrendRange: Int, Hashable {
        case week = 7
        case month = 30
    }

    static let shared = AppModel()

    let settings: AppSettings
    private let client: DeepSeekClient
    private let cache: SnapshotCache
    private let demoMode: Bool
    private let webFetcher = WebViewFetcher()
    private var loginController: LoginWindowController?
    private var refreshTask: Task<Void, Never>?
    private var inFlightRefreshToken: String?
    private var pendingRefresh = false
    private var lifetimeTask: Task<Void, Never>?
    private var lifetimeTaskKey: String?
    private var lifetimeGeneration = 0
    private var websiteDataClearTask: Task<Void, Never>?
    private var didBootstrap = false

    private(set) var token: String?
    private(set) var snapshot: UsageSnapshot?
    private(set) var lastUpdated: Date?
    private(set) var state: LoadState
    private(set) var isRefreshing = false

    var period: Period = .today
    var trendRange: TrendRange = .week
    var showsSettings = false

    init(
        settings: AppSettings = AppSettings(),
        cache: SnapshotCache = SnapshotCache(),
        demoMode: Bool? = nil
    ) {
        self.settings = settings
        self.cache = cache
        self.client = DeepSeekClient()
        let resolvedDemo = demoMode
            ?? (ProcessInfo.processInfo.environment["DEEPSEEKBAR_MOCK"] == "1" || CommandLine.arguments.contains("--mock"))
        self.demoMode = resolvedDemo

        if resolvedDemo {
            self.token = "demo"
            let demo = DemoData.snapshot()
            self.snapshot = demo
            self.lastUpdated = demo.fetchedAt
            self.state = .normal
        } else {
            let token = KeychainStore.readToken()
            self.token = token
            if token == nil {
                // Logged out: show the login guide instead of stale cached data.
                self.state = .loggedOut
            } else if let cached = cache.load() {
                self.snapshot = cached
                self.lastUpdated = cached.fetchedAt
                self.state = .normal
            } else {
                self.state = .idle
            }
        }
    }

    var isLoggedIn: Bool { token != nil }

    // MARK: - Lifecycle

    func bootstrap() {
        guard !didBootstrap else { return }
        didBootstrap = true

        if LaunchAtLogin.isAvailable {
            settings.launchAtLogin = LaunchAtLogin.isRegistered
        }

        if demoMode || token != nil {
            Task { await refresh() }
        } else {
            state = .loggedOut
        }
        if !demoMode && (settings.lowBalanceEnabled || settings.dailySpendEnabled) {
            // Defaults enable the low-balance alert, so make sure authorization is
            // requested even if the user never touches the toggles in Settings.
            Task { await NotificationService.shared.requestAuthorization() }
        }
        startScheduler()
        startMemoryTrimTimer()
    }

    /// Called whenever the popover appears (i.e. the user clicked the status item).
    func handlePopoverAppear() {
        showsSettings = false
        guard settings.refreshOnOpen else { return }
        if let lastUpdated, Date().timeIntervalSince(lastUpdated) < 20 { return }
        if !demoMode && token == nil {
            state = .loggedOut
            return
        }
        Task { await refresh() }
    }

    func startScheduler() {
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                let interval = self?.settings.refreshInterval.seconds ?? 300
                try? await Task.sleep(for: .seconds(interval))
                guard !Task.isCancelled else { break }
                // Run each refresh in its own unstructured task: restarting the scheduler
                // (interval change) must not cancel an in-flight network request.
                Task { [weak self] in await self?.refresh() }
            }
        }
    }

    func restartScheduler() {
        startScheduler()
    }

    /// The popover + chart allocate a burst of short-lived SwiftUI/AppKit objects
    /// on first open; malloc keeps the freed pages cached, so the process footprint
    /// stays elevated while idle. Periodically hand those free pages back to the OS.
    private func startMemoryTrimTimer() {
        guard !demoMode else { return }
        Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                guard !Task.isCancelled, self != nil else { break }
                malloc_zone_pressure_relief(nil, 0)
            }
        }
    }

    // MARK: - Refresh

    func refresh() async {
        if demoMode {
            let snap = DemoData.snapshot()
            snapshot = snap
            lastUpdated = snap.fetchedAt
            state = .normal
            NotificationService.shared.evaluate(snapshot: snap, settings: settings, account: "demo")
            return
        }

        guard let token else {
            state = .loggedOut
            return
        }
        if isRefreshing {
            // A refresh for a different token (re-login / account switch) must not be
            // dropped: run it right after the in-flight one finishes, whose result will
            // be discarded by its own token guard.
            if token != inFlightRefreshToken { pendingRefresh = true }
            return
        }
        isRefreshing = true
        inFlightRefreshToken = token
        if snapshot == nil { state = .loading }
        defer {
            isRefreshing = false
            inFlightRefreshToken = nil
            if pendingRefresh {
                pendingRefresh = false
                Task { await self.refresh() }
            }
        }

        let now = Date()
        let timeZone = TimeZone.current
        let range = UsageTime.range(now: now, timeZone: timeZone)

        do {
            async let summaryData = fetchData(path: PlatformPath.summary, query: [], token: token)
            async let amountData = fetchData(path: PlatformPath.usageAmount, query: range.queryItems, token: token)
            async let costData = fetchData(path: PlatformPath.usageCost, query: range.queryItems, token: token)

            let summary = try DeepSeekClient.decodeSummary(from: try await summaryData)
            let amount = try DeepSeekClient.decodeUsageAmount(from: try await amountData)
            let cost = try DeepSeekClient.decodeUsageCost(from: try await costData)

            guard self.token == token else { return }

            var snap = UsageAggregator.makeSnapshot(
                summary: summary,
                amount: amount,
                cost: cost,
                query: range,
                now: now,
                timeZone: timeZone
            )
            // Keep the all-time totals computed earlier today; they are refreshed
            // in the background when the day rolls over (see refreshLifetime).
            snap.lifetime = self.snapshot?.lifetime
            snap.lifetimeCoveredThrough = self.snapshot?.lifetimeCoveredThrough

            snapshot = snap
            lastUpdated = snap.fetchedAt
            state = .normal
            try? cache.save(snap)
            NotificationService.shared.evaluate(snapshot: snap, settings: settings, now: now, account: token)
            startLifetimeRefresh(now: now, timeZone: timeZone, token: token)
        } catch is CancellationError {
            return
        } catch DeepSeekAPIError.unauthorized {
            guard self.token == token else { return }
            handleUnauthorized()
        } catch {
            guard self.token == token else { return }
            if let snapshot {
                lastUpdated = snapshot.fetchedAt
                state = .stale
            } else {
                let message = (error as? DeepSeekAPIError)?.userMessage(language: L10n.shared.language) ?? error.localizedDescription
                state = .failed(message)
            }
        }
    }

    // MARK: - All-time (累计) usage

    private func startLifetimeRefresh(now: Date, timeZone: TimeZone, token: String) {
        let days = UsageTime.lifetimeDayKeys(now: now, timeZone: timeZone)
        // Already covered for today — nothing to compute.
        if let current = snapshot, current.lifetime != nil, current.lifetimeCoveredThrough == days.endExclusive {
            return
        }
        // Never restart a computation that is still running for the same account/day:
        // frequent refreshes must not keep cancelling slow paged totals from scratch.
        let key = "\(token)|\(days.endExclusive)"
        if let task = lifetimeTask, !task.isCancelled, lifetimeTaskKey == key {
            return
        }
        cancelLifetimeRefresh()
        lifetimeTaskKey = key
        let generation = lifetimeGeneration
        lifetimeTask = Task { [weak self] in
            guard let self else { return }
            await self.refreshLifetime(now: now, timeZone: timeZone, token: token, generation: generation)
            self.finishLifetimeRefresh(generation: generation)
        }
    }

    private func finishLifetimeRefresh(generation: Int) {
        guard generation == lifetimeGeneration else { return }
        lifetimeTask = nil
        lifetimeTaskKey = nil
    }

    private func cancelLifetimeRefresh() {
        lifetimeTask?.cancel()
        lifetimeTask = nil
        lifetimeTaskKey = nil
        lifetimeGeneration += 1
    }

    /// Computes all-time tokens / requests for the 累计 tab. The usage endpoints only
    /// document a 31-day range, so: try one wide request first; if the server rejects
    /// it or clamps the range, page through consecutive 31-day windows instead.
    /// Result is cached in the snapshot for the rest of the day; on failure the
    /// previous value (or nil → "—" fallback in the UI) stays untouched.
    private func refreshLifetime(now: Date, timeZone: TimeZone, token: String, generation: Int) async {
        guard self.token == token, generation == lifetimeGeneration, let current = snapshot else { return }
        let days = UsageTime.lifetimeDayKeys(now: now, timeZone: timeZone)
        if current.lifetime != nil, current.lifetimeCoveredThrough == days.endExclusive { return }
        let currency = current.balance.currency

        // Fast path: one wide-range request, accepted only if the response really
        // starts at the earliest day (not clamped by the server).
        let wide = UsageTime.lifetimeRange(now: now, timeZone: timeZone)
        if let totals = await fetchLifetimeTotals(query: wide, currency: currency, token: token, allowEmpty: false) {
            guard self.token == token, generation == lifetimeGeneration, !Task.isCancelled else { return }
            applyLifetime(totals, coveredThrough: days.endExclusive, token: token, generation: generation)
            return
        }
        guard self.token == token, generation == lifetimeGeneration, !Task.isCancelled else { return }

        // Paged path: consecutive 31-day windows from the earliest day through today.
        let windows = UsageTime.dayRangeWindows(
            startDay: days.start,
            endDayExclusive: days.endExclusive,
            now: now,
            timeZone: timeZone
        )
        guard !windows.isEmpty else { return }

        var total = PeriodUsage.zero
        let batchSize = 4
        var index = 0
        while index < windows.count {
            guard self.token == token, generation == lifetimeGeneration, !Task.isCancelled else { return }
            let batch = Array(windows[index..<min(index + batchSize, windows.count)])
            let results = await withTaskGroup(of: PeriodUsage?.self) { group -> [PeriodUsage?] in
                for window in batch {
                    group.addTask { [self] in
                        await self.fetchLifetimeTotals(query: window, currency: currency, token: token, allowEmpty: true)
                    }
                }
                var collected: [PeriodUsage?] = []
                for await result in group { collected.append(result) }
                return collected
            }
            guard self.token == token, generation == lifetimeGeneration, !Task.isCancelled else { return }
            for result in results {
                guard let result else {
                    // Any failed window aborts the whole sum: never label partial data as 累计.
                    return
                }
                total = total + result
            }
            index += batchSize
        }
        applyLifetime(total, coveredThrough: days.endExclusive, token: token, generation: generation)
    }

    private func fetchLifetimeTotals(
        query: UsageQueryRange,
        currency: String,
        token: String,
        allowEmpty: Bool
    ) async -> PeriodUsage? {
        do {
            async let amountData = fetchData(path: PlatformPath.usageAmount, query: query.queryItems, token: token)
            async let costData = fetchData(path: PlatformPath.usageCost, query: query.queryItems, token: token)
            let amount = try DeepSeekClient.decodeUsageAmount(from: try await amountData)
            let cost = try DeepSeekClient.decodeUsageCost(from: try await costData)
            guard self.token == token else { return nil }
            return UsageAggregator.makeLifetime(
                amount: amount,
                cost: cost,
                query: query,
                currency: currency,
                allowEmpty: allowEmpty
            )
        } catch {
            return nil
        }
    }

    private func applyLifetime(_ lifetime: PeriodUsage, coveredThrough: String, token: String, generation: Int) {
        guard self.token == token, generation == lifetimeGeneration, var snap = snapshot else { return }
        // Never let an older computation overwrite newer coverage.
        if let existing = snap.lifetimeCoveredThrough, existing > coveredThrough, snap.lifetime != nil { return }
        snap.lifetime = lifetime
        snap.lifetimeCoveredThrough = coveredThrough
        snapshot = snap
        try? cache.save(snap)
    }

    private func fetchData(path: String, query: [URLQueryItem], token: String) async throws -> Data {
        do {
            return try await client.get(path: path, query: query, token: token)
        } catch DeepSeekAPIError.challenge {
            return try await webFetcher.fetch(path: path, query: query, token: token)
        }
    }

    private func handleUnauthorized() {
        KeychainStore.delete()
        token = nil
        snapshot = nil
        lastUpdated = nil
        cache.clear()
        pendingRefresh = false
        cancelLifetimeRefresh()
        webFetcher.clear()
        loginController?.close()
        loginController = nil
        showsSettings = false
        state = .loggedOut
        // An expired session must not linger in WebKit storage, otherwise the next
        // sign-in window opens already signed in and never emits a fresh token.
        clearWebsiteDataInBackground()
    }

    private func clearWebsiteDataInBackground() {
        websiteDataClearTask = Task { await LoginWindowController.clearWebsiteData() }
    }

    // MARK: - Login / logout

    func beginLogin() {
        if demoMode {
            // Mock runs never open the real login window or persist credentials.
            token = "demo"
            showsSettings = false
            Task { await refresh() }
            return
        }
        Task { [weak self] in await self?.presentLogin() }
    }

    /// Waits for any pending "clear website data" (from logout / 401) before loading
    /// the login page, so old cookies can't auto-sign-in and a late clear can't wipe
    /// fresh login state.
    private func presentLogin() async {
        if let clear = websiteDataClearTask {
            await clear.value
            websiteDataClearTask = nil
        }
        if let existing = loginController {
            existing.show()
            return
        }
        let controller = LoginWindowController { [weak self] token in
            self?.handleLoginToken(token)
        }
        loginController = controller
        controller.show()
    }

    private func handleLoginToken(_ token: String) {
        if demoMode {
            self.token = token
            loginController = nil
            showsSettings = false
            state = .loading
            Task { await refresh() }
            return
        }
        if self.token != token {
            // A different account (or fresh session): never carry over the previous
            // account's snapshot, cached all-time totals or hidden web view state.
            snapshot = nil
            lastUpdated = nil
            cache.clear()
            pendingRefresh = false
            cancelLifetimeRefresh()
            webFetcher.clear()
        }
        KeychainStore.save(token: token)
        self.token = token
        loginController = nil
        showsSettings = false
        state = .loading
        Task { await refresh() }
    }

    func logout() {
        if demoMode {
            // Only reset in-memory demo state; never delete the real Keychain token,
            // cached snapshot or WebKit website data from a mock run.
            token = nil
            snapshot = nil
            lastUpdated = nil
            pendingRefresh = false
            cancelLifetimeRefresh()
            showsSettings = false
            state = .loggedOut
            return
        }
        KeychainStore.delete()
        token = nil
        snapshot = nil
        lastUpdated = nil
        cache.clear()
        pendingRefresh = false
        cancelLifetimeRefresh()
        showsSettings = false
        state = .loggedOut
        webFetcher.clear()
        loginController?.close()
        loginController = nil
        clearWebsiteDataInBackground()
    }

    // MARK: - Presentation helpers

    var currentPeriodUsage: PeriodUsage {
        guard let snapshot else { return .zero }
        switch period {
        case .today: return snapshot.today
        case .month: return snapshot.month
        case .cumulative: return snapshot.lifetime ?? .zero
        }
    }

    var currencyCode: String {
        snapshot?.balance.currency ?? "CNY"
    }

    var currencySymbol: String {
        UsageFormat.currencySymbol(currencyCode)
    }

    var todayKey: String {
        snapshot?.todayKey ?? UsageTime.dayKey(Date())
    }

    var syncText: String {
        let s = L10n.shared.str
        guard let lastUpdated else { return s.notSyncedYet }
        let relative = UsageFormat.relativeTime(since: lastUpdated, language: L10n.shared.language)
        if state == .stale { return s.stale(relative) }
        return s.updated(relative)
    }

    /// Relative time of the snapshot, used by the stale banner ("3 分钟前").
    var relativeLastUpdated: String {
        guard let lastUpdated else { return L10n.shared.str.justNow }
        return UsageFormat.relativeTime(since: lastUpdated, language: L10n.shared.language)
    }

    var accountSubtitle: String {
        let s = L10n.shared.str
        guard isLoggedIn else { return s.signInToViewUsage }
        guard let lastUpdated else { return s.signedIn }
        let relative = UsageFormat.relativeTime(since: lastUpdated, language: L10n.shared.language)
        return s.syncedSubtitle(relative)
    }

    var menuBarText: String {
        if let snapshot, state != .loggedOut {
            return menuBarString(
                style: settings.menuBarStyle,
                currency: snapshot.balance.currency,
                todayCost: snapshot.today.cost,
                monthCost: snapshot.month.cost,
                balance: snapshot.balance.total,
                dayKey: snapshot.todayKey ?? todayKey
            )
        }
        if state == .loggedOut { return L10n.shared.str.notSignedIn }
        if state == .loading || state == .idle { return "…" }
        return "—"
    }

    /// Sample text shown in Settings → 菜单栏 rows, using live numbers when available.
    func menuBarPreview(for style: AppSettings.MenuBarStyle) -> String {
        menuBarString(
            style: style,
            currency: currencyCode,
            todayCost: snapshot?.today.cost ?? 0,
            monthCost: snapshot?.month.cost ?? 0,
            balance: snapshot?.balance.total ?? 0,
            dayKey: snapshot?.todayKey ?? todayKey
        )
    }

    private func menuBarString(
        style: AppSettings.MenuBarStyle,
        currency: String,
        todayCost: Decimal,
        monthCost: Decimal,
        balance: Decimal,
        dayKey: String
    ) -> String {
        let s = L10n.shared.str
        let isFromToday = dayKey == UsageTime.dayKey(Date())
        let dateLabel = UsageTime.shortDate(of: dayKey)
        switch style {
        case .todayBalance:
            let today = UsageFormat.money(todayCost, currency: currency)
            let total = UsageFormat.money(balance, currency: currency)
            if isFromToday { return s.menuBarTodayBalance(today: today, balance: total) }
            return s.menuBarDatedTodayBalance(date: dateLabel, amount: today, balance: total)
        case .balance:
            return s.menuBarBalance(UsageFormat.money(balance, currency: currency))
        case .today:
            let today = UsageFormat.money(todayCost, currency: currency)
            if isFromToday { return s.menuBarToday(today) }
            return s.menuBarDatedToday(date: dateLabel, amount: today)
        case .month:
            let amount = UsageFormat.money(monthCost, currency: currency)
            let isSameMonth = dayKey.prefix(7) == UsageTime.dayKey(Date()).prefix(7)
            if isSameMonth { return s.menuBarMonth(amount) }
            return s.menuBarDatedMonth(
                month: UsageTime.monthLabel(of: dayKey, language: L10n.shared.language),
                amount: amount
            )
        }
    }
}

