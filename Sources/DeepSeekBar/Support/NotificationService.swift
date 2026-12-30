// SPDX-License-Identifier: MIT
import CryptoKit
import Foundation
import UserNotifications
import DeepSeekBarCore

/// Local threshold alerts (low balance / daily spend). Deduplicated per day.
@MainActor
final class NotificationService {
    static let shared = NotificationService()

    private let defaults = UserDefaults.standard
    private var center: UNUserNotificationCenter?

    private init() {}

    /// `UNUserNotificationCenter.current()` throws when the process has no app bundle
    /// (e.g. a raw SwiftPM binary), so only touch it from a real `.app`.
    private var isBundled: Bool {
        Bundle.main.bundleIdentifier != nil && Bundle.main.bundleURL.pathExtension == "app"
    }

    private func notificationCenter() -> UNUserNotificationCenter? {
        guard isBundled else { return nil }
        if let center { return center }
        let created = UNUserNotificationCenter.current()
        center = created
        return created
    }

    func requestAuthorization() async {
        guard let center = notificationCenter() else { return }
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
    }

    /// `account` scopes the per-day dedup keys so switching accounts on the same day
    /// doesn't suppress the new account's alerts. Only a short hash is stored.
    func evaluate(snapshot: UsageSnapshot, settings: AppSettings, now: Date = Date(), account: String? = nil) {
        guard isBundled else { return }
        Task { await self.evaluateAndSend(snapshot: snapshot, settings: settings, now: now, account: account) }
    }

    private static func accountScope(_ account: String?) -> String {
        guard let account, !account.isEmpty else { return "default" }
        let digest = SHA256.hash(data: Data(account.utf8))
        return digest.prefix(6).map { String(format: "%02x", $0) }.joined()
    }

    private func evaluateAndSend(snapshot: UsageSnapshot, settings: AppSettings, now: Date, account: String?) async {
        guard let center = notificationCenter() else { return }
        let day = UsageTime.dayKey(now, timeZone: .current)
        let scope = Self.accountScope(account)
        let currency = snapshot.balance.currency
        let s = L10n.shared.str

        if settings.lowBalanceEnabled {
            let threshold = Decimal(max(0, settings.lowBalanceThreshold))
            if snapshot.balance.total < threshold {
                let key = "notify.lowBalance.\(scope).\(day)"
                if defaults.string(forKey: key) == nil {
                    // Reserve the day's key before the first await so an overlapping
                    // evaluation can't send a duplicate; roll back only if delivery failed.
                    defaults.set(day, forKey: key)
                    let sent = await send(
                        center: center,
                        title: s.lowBalanceNotificationTitle,
                        body: s.lowBalanceNotificationBody(
                            balance: UsageFormat.money(snapshot.balance.total, currency: currency),
                            threshold: UsageFormat.money(threshold, currency: currency)
                        )
                    )
                    if !sent { defaults.removeObject(forKey: key) }
                }
            }
        }

        if settings.dailySpendEnabled {
            let threshold = Decimal(max(0, settings.dailySpendThreshold))
            if snapshot.today.cost > threshold {
                let key = "notify.dailySpend.\(scope).\(day)"
                if defaults.string(forKey: key) == nil {
                    defaults.set(day, forKey: key)
                    let sent = await send(
                        center: center,
                        title: s.dailySpendNotificationTitle,
                        body: s.dailySpendNotificationBody(
                            spend: UsageFormat.money(snapshot.today.cost, currency: currency),
                            threshold: UsageFormat.money(threshold, currency: currency)
                        )
                    )
                    if !sent { defaults.removeObject(forKey: key) }
                }
            }
        }
    }

    /// True when notifications may be posted; asks the user once when undetermined.
    private func ensureAuthorized(_ center: UNUserNotificationCenter) async -> Bool {
        func allowed(_ status: UNAuthorizationStatus) -> Bool {
            status == .authorized || status == .provisional
        }
        let status = await center.notificationSettings().authorizationStatus
        if allowed(status) { return true }
        guard status == .notDetermined else { return false }
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
        return allowed(await center.notificationSettings().authorizationStatus)
    }

    /// Returns true only when the system accepted the notification request.
    private func send(center: UNUserNotificationCenter, title: String, body: String) async -> Bool {
        guard await ensureAuthorized(center) else { return false }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        do {
            try await center.add(request)
            return true
        } catch {
            return false
        }
    }

}
