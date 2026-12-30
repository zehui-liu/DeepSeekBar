// SPDX-License-Identifier: MIT
import Foundation
import ServiceManagement

@MainActor
enum LaunchAtLogin {
    static var isRegistered: Bool {
        let status = SMAppService.mainApp.status
        return status == .enabled || status == .requiresApproval
    }

    static var isAvailable: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }

    /// Registers/unregisters the main app as a login item. Returns an error message on failure.
    @discardableResult
    static func set(_ enabled: Bool) -> String? {
        guard isAvailable else {
            return L10n.shared.str.launchAtLoginUnavailable
        }
        do {
            if enabled {
                try SMAppService.mainApp.register()
                if SMAppService.mainApp.status == .requiresApproval {
                    SMAppService.openSystemSettingsLoginItems()
                    return L10n.shared.str.launchAtLoginNeedsApproval
                }
            } else {
                try SMAppService.mainApp.unregister()
            }
            return nil
        } catch {
            return L10n.shared.str.launchAtLoginFailed(error.localizedDescription)
        }
    }
}
