// SPDX-License-Identifier: MIT
import AppKit
import SwiftUI

@main
@MainActor
struct DeepSeekBarApp: App {
    private let model = AppModel.shared

    init() {
        NSApplication.shared.setActivationPolicy(.accessory)
        PreviewRenderer.runIfRequested()
        Task { @MainActor in
            AppModel.shared.bootstrap()
        }
    }

    var body: some Scene {
        MenuBarExtra {
            PopoverView()
                .environment(model)
        } label: {
            MenuBarLabel()
                .environment(model)
        }
        .menuBarExtraStyle(.window)
    }
}
