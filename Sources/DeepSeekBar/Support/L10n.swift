// SPDX-License-Identifier: MIT
import Foundation
import Observation
import DeepSeekBarCore

/// Language state for the UI. Views read `L10n.shared.str` inside `body` (and in
/// computed strings used by `body`), which accesses the observable `language`
/// property — so switching language re-renders every visible string immediately.
@MainActor
@Observable
final class L10n {
    static let shared = L10n()

    private static let defaultsKey = "settings.language"

    var language: AppLanguage {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: Self.defaultsKey) }
    }

    private init() {
        if let forced = ProcessInfo.processInfo.environment["DEEPSEEKBAR_LANG"].flatMap(AppLanguage.init(rawValue:)) {
            // Debug/preview override (e.g. --render-preview in English); never persisted.
            language = forced
        } else if let saved = UserDefaults.standard.string(forKey: Self.defaultsKey).flatMap(AppLanguage.init(rawValue:)) {
            language = saved
        } else {
            let preferred = (Locale.preferredLanguages.first ?? "zh").lowercased()
            language = preferred.hasPrefix("zh") ? .zh : .en
        }
    }

    var str: L10nStrings { L10nStrings(language: language) }
}

/// All user-visible copy in 简体中文 and English.
struct L10nStrings {
    let language: AppLanguage

    private var isZh: Bool { language == .zh }
    private func pick(_ zh: String, _ en: String) -> String { isZh ? zh : en }

    // MARK: - App / shared

    var appTitle: String { pick("DeepSeek 用量", "DeepSeek Usage") }
    var refresh: String { pick("刷新", "Refresh") }
    var settings: String { pick("设置", "Settings") }
    var retry: String { pick("重试", "Retry") }
    var signInAgain: String { pick("重新登录", "Sign in again") }
    var quit: String { pick("退出", "Quit") }
    var openUsagePage: String { pick("打开用量网页", "Open usage page") }
    var done: String { pick("完成", "Done") }
    var doneAccessibility: String { pick("完成，返回用量", "Done, back to usage") }
    var loading: String { pick("正在加载", "Loading") }
    var notSignedIn: String { pick("未登录", "Not signed in") }
    var signedIn: String { pick("已登录", "Signed in") }

    // MARK: - Sync status / menu bar

    var notSyncedYet: String { pick("尚未更新", "Not synced yet") }
    var justNow: String { pick("刚刚", "just now") }

    func updated(_ relative: String) -> String {
        pick("\(relative)更新", "Updated \(relative)")
    }

    func stale(_ relative: String) -> String {
        pick("\(relative) · 已过期", "\(relative) · Stale")
    }

    var signInToViewUsage: String { pick("登录后查看用量", "Sign in to view usage") }

    func syncedSubtitle(_ relative: String) -> String {
        pick("已登录 · \(relative)同步", "Signed in · synced \(relative)")
    }

    func menuBarTodayBalance(today: String, balance: String) -> String {
        pick("\(today) · 余 \(balance)", "\(today) · Bal \(balance)")
    }

    func menuBarBalance(_ balance: String) -> String {
        pick("余 \(balance)", "Bal \(balance)")
    }

    func menuBarToday(_ today: String) -> String {
        pick("今日 \(today)", "Today \(today)")
    }

    func menuBarMonth(_ month: String) -> String {
        pick("本月 \(month)", "This month \(month)")
    }

    /// Used when the snapshot is from an earlier day (stale/offline): show its date
    /// instead of labelling it "今日 / Today".
    func menuBarDatedTodayBalance(date: String, amount: String, balance: String) -> String {
        pick("\(date) \(amount) · 余 \(balance)", "\(date) \(amount) · Bal \(balance)")
    }

    func menuBarDatedToday(date: String, amount: String) -> String {
        "\(date) \(amount)"
    }

    func menuBarDatedMonth(month: String, amount: String) -> String {
        "\(month) \(amount)"
    }

    func menuBarStyleShortTitle(_ style: AppSettings.MenuBarStyle) -> String {
        switch style {
        case .todayBalance: return pick("今日 + 余额", "Today+Bal")
        case .balance: return pick("仅余额", "Balance")
        case .today: return pick("仅今日消费", "Today")
        case .month: return pick("本月消费", "Month")
        }
    }

    func refreshIntervalTitle(_ minutes: Int) -> String {
        pick("\(minutes) 分钟", "\(minutes) min")
    }

    // MARK: - Popover

    func staleBanner(_ relative: String) -> String {
        pick("网络异常，显示的是 \(relative)的数据", "Network issue · data from \(relative)")
    }

    var totalBalance: String { pick("可用总余额", "Available balance") }
    var toppedUp: String { pick("充值", "Top-up") }
    var granted: String { pick("赠送", "Granted") }

    var periodToday: String { pick("今日", "Today") }
    var periodMonth: String { pick("本月", "Month") }
    var periodAll: String { pick("累计", "All") }
    var periodAllNote: String { pick("全部时间", "All time") }

    func periodNote(key: String, period: AppModel.Period) -> String {
        switch period {
        case .today: return UsageTime.displayDate(of: key, language: language)
        case .month: return UsageTime.monthRangeLabel(endingAt: key, language: language)
        case .cumulative: return periodAllNote
        }
    }

    var loggedOutBody: String {
        pick(
            "在应用内打开 DeepSeek 官方登录页，登录一次即可定期获取余额与用量。",
            "Opens the official DeepSeek sign-in page in the app. Sign in once to fetch your balance and usage automatically."
        )
    }
    var signInButton: String { pick("登录 DeepSeek 账号", "Sign in with DeepSeek") }
    var keychainNote: String { pick("登录凭证仅保存在本机钥匙串", "Credentials are stored only in your local Keychain") }
    var loadFailedTitle: String { pick("加载用量失败", "Failed to load usage") }
    var loginWindowTitle: String { pick("登录 DeepSeek", "Sign in to DeepSeek") }

    // MARK: - Stat tiles

    var totalSpentTitle: String { pick("累计消费", "Total spent") }
    var accountLifetimeSub: String { pick("账户累计", "Account lifetime") }
    var tokensTitle: String { "Tokens" }
    var costTitle: String { pick("消费金额", "Cost") }
    var requestsTitle: String { pick("请求数", "Requests") }
    var requestsSuffix: String? { isZh ? "次" : nil }
    var last30Only: String { pick("仅近 30 天", "Last 30 days only") }

    func inputTokens(_ value: String) -> String {
        pick("输入 \(value)", "Input \(value)")
    }

    func averageCost(_ value: String?) -> String {
        guard let value else { return pick("均价 —", "Avg —") }
        return pick("均价 \(value)", "Avg \(value)")
    }

    func monthToDate(_ month: Int) -> String {
        pick("\(month)月累计", "Month total")
    }

    func vsYesterday(_ diff: Decimal?) -> String {
        guard let diff else { return pick("较昨日 —", "vs yest. —") }
        if diff == 0 { return pick("较昨日 持平", "vs yest. even") }
        let sign = diff > 0 ? "+" : "−"
        let value = UsageFormat.fixed(abs(diff), digits: 2)
        return pick("较昨日 \(sign)\(value)", "vs yest. \(sign)\(value)")
    }

    // MARK: - Token composition

    var tokenBreakdownTitle: String { pick("Token 构成", "Token breakdown") }
    func totalTokens(_ value: String) -> String { pick("共 \(value)", "Total \(value)") }
    var cacheHit: String { pick("命中缓存", "Cache hit") }
    var cacheHitHint: String { pick("命中缓存（输入）", "Cache hit (input)") }
    var cacheMiss: String { pick("未命中缓存", "Cache miss") }
    var cacheMissHint: String { pick("未命中缓存（输入）", "Cache miss (input)") }
    var output: String { pick("输出", "Output") }
    var outputHint: String { pick("模型输出", "Model output") }

    func legendHelp(_ hint: String, tokens: String, percent: String) -> String {
        pick("\(hint)：\(tokens) tokens（\(percent)）", "\(hint): \(tokens) tokens (\(percent))")
    }

    var tokenBreakdownEmpty: String { pick("Token 构成：暂无数据", "Token breakdown: no data") }

    func tokenBreakdownA11y(hit: String, miss: String, out: String) -> String {
        pick(
            "Token 构成：命中缓存 \(hit)，未命中缓存 \(miss)，输出 \(out)",
            "Token breakdown: cache hit \(hit), cache miss \(miss), output \(out)"
        )
    }

    // MARK: - Trend chart

    func trendTitle(dense: Bool) -> String {
        dense ? pick("近一个月消费", "Last 30 days") : pick("近 7 日消费", "Last 7 days")
    }
    var trendWeek: String { pick("近 7 日", "7 days") }
    var trendMonth: String { pick("近一个月", "30 days") }
    var noTrendData: String { pick("暂无趋势数据", "No trend data yet") }
    func spendA11y(_ amount: String) -> String { pick("消费 \(amount)", "Spend \(amount)") }
    var todayLabel: String { pick("今天", "Today") }
    var axisDate: String { pick("日期", "Date") }
    var axisSpend: String { pick("消费", "Spend") }

    func tooltipDate(dayKey: String) -> String {
        let short = UsageTime.shortDate(of: dayKey)
        let weekday = UsageTime.weekdayName(of: dayKey, language: language)
        return isZh ? "\(short) 周\(weekday)" : "\(short) \(weekday)"
    }

    // MARK: - Settings

    var accountSection: String { pick("账号", "Account") }
    var deepSeekAccount: String { pick("DeepSeek 账号", "DeepSeek account") }
    var signOut: String { pick("退出登录", "Sign out") }
    var generalSection: String { pick("通用", "General") }
    var languageRow: String { pick("语言", "Language") }
    var launchAtLoginRow: String { pick("开机自动启动", "Launch at login") }
    var refreshOnOpenRow: String { pick("打开弹层时刷新", "Refresh when opened") }
    var autoRefreshRow: String { pick("自动刷新", "Auto refresh") }
    var menuBarSection: String { pick("菜单栏", "Menu Bar") }
    var menuBarPreviewFinder: String { pick("访达 · 文件", "Finder · File") }
    func menuBarPreviewA11y(_ preview: String) -> String {
        pick("菜单栏预览：\(preview)", "Menu bar preview: \(preview)")
    }
    var notificationsSection: String { pick("通知", "Notifications") }
    var lowBalanceAlert: String { pick("低余额提醒", "Low balance alert") }
    var dailySpendAlert: String { pick("每日消费提醒", "Daily spend alert") }
    func thresholdA11y(_ title: String) -> String { pick("\(title)阈值", "\(title) threshold") }
    var decrease: String { pick("减少", "Decrease") }
    var increase: String { pick("增加", "Increase") }
    func stepA11y(label: String, hint: String, amount: String) -> String {
        pick("\(label)\(hint) \(amount)", "\(label), \(hint) by \(amount)")
    }

    var launchAtLoginUnavailable: String {
        pick("开机自启仅在打包为 .app 并放入「应用程序」后可用。", "Launch at login is available only when running as a bundled .app.")
    }
    func launchAtLoginFailed(_ detail: String) -> String {
        pick("设置开机自启失败：\(detail)", "Failed to update launch at login: \(detail)")
    }
    var launchAtLoginNeedsApproval: String {
        pick(
            "已添加到登录项，请在「系统设置 → 通用 → 登录项」中允许后生效。",
            "Added to Login Items. Allow it in System Settings → General → Login Items to finish enabling."
        )
    }

    // MARK: - Notifications

    var lowBalanceNotificationTitle: String { pick("余额不足提醒", "Low balance") }
    func lowBalanceNotificationBody(balance: String, threshold: String) -> String {
        pick(
            "DeepSeek 可用余额 \(balance)，低于设定的 \(threshold)。",
            "DeepSeek available balance is \(balance), below your \(threshold) threshold."
        )
    }
    var dailySpendNotificationTitle: String { pick("每日消费提醒", "Daily spend alert") }
    func dailySpendNotificationBody(spend: String, threshold: String) -> String {
        pick(
            "今日消费已达 \(spend)，超过设定的 \(threshold)。",
            "Today's spending reached \(spend), above your \(threshold) threshold."
        )
    }
}
