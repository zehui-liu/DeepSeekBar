// SPDX-License-Identifier: MIT
import AppKit
import SwiftUI
import DeepSeekBarCore

/// Development helper: renders the key views to PNG files without opening the UI,
/// useful for visual review / regression checks in CI or scripts.
///
/// Usage: `DEEPSEEKBAR_MOCK=1 DeepSeekBar.app/Contents/MacOS/DeepSeekBar --render-preview <dir>`
@MainActor
enum PreviewRenderer {
    static func runIfRequested() {
        let args = CommandLine.arguments
        guard let index = args.firstIndex(of: "--render-preview"), index + 1 < args.count else { return }
        let directory = URL(fileURLWithPath: args[index + 1], isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let model = AppModel.shared
        guard let snapshot = model.snapshot else {
            print("preview: no snapshot available (run with DEEPSEEKBAR_MOCK=1)")
            exit(1)
        }

        renderScheme(dark: false, to: directory, model: model, snapshot: snapshot)
        renderScheme(dark: true, to: directory, model: model, snapshot: snapshot)
        print("preview written to \(directory.path)")
        exit(0)
    }

    private static func renderScheme(dark: Bool, to directory: URL, model: AppModel, snapshot: UsageSnapshot) {
        let suffix = dark ? "dark" : "light"
        let previous = NSApp?.appearance
        NSApp?.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)

        let background = dark
            ? Color(red: 36 / 255, green: 36 / 255, blue: 40 / 255)
            : Color(red: 246 / 255, green: 246 / 255, blue: 248 / 255)

        // Popover: today + 7-day trend
        model.period = .today
        model.trendRange = .week
        let popoverToday = LiveContentView(snapshot: snapshot)
            .frame(width: 360)
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .environment(model)
            .environment(\.colorScheme, dark ? .dark : .light)
        write(popoverToday, scale: 2, to: directory.appendingPathComponent("popover-today-\(suffix).png"))

        // Popover: month + 30-day trend
        model.period = .month
        model.trendRange = .month
        let popoverMonth = LiveContentView(snapshot: snapshot)
            .frame(width: 360)
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .environment(model)
            .environment(\.colorScheme, dark ? .dark : .light)
        write(popoverMonth, scale: 2, to: directory.appendingPathComponent("popover-month-\(suffix).png"))

        // Popover: cumulative
        model.period = .cumulative
        model.trendRange = .week
        var cumulativeSnapshot = snapshot
        if cumulativeSnapshot.lifetime == nil {
            cumulativeSnapshot.lifetime = PeriodUsage(
                cost: snapshot.balance.lifetimeCost ?? Decimal(string: "128.60")!,
                hitTokens: 1_420_000_000,
                missTokens: 310_000_000,
                outTokens: 130_000_000,
                requests: 42_180
            )
        }
        let popoverCumulative = LiveContentView(snapshot: cumulativeSnapshot)
            .frame(width: 360)
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .environment(model)
            .environment(\.colorScheme, dark ? .dark : .light)
        write(popoverCumulative, scale: 2, to: directory.appendingPathComponent("popover-cumulative-\(suffix).png"))

        model.period = .today
        model.trendRange = .week

        // Logged out
        let loggedOut = LoggedOutView()
            .frame(width: 360)
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .environment(model)
            .environment(\.colorScheme, dark ? .dark : .light)
        write(loggedOut, scale: 2, to: directory.appendingPathComponent("loggedout-\(suffix).png"))

        // Settings card (shown in-place inside the popover)
        let settingsCard = SettingsCardView(settings: model.settings)
            .frame(width: 360)
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .environment(model)
            .environment(\.colorScheme, dark ? .dark : .light)
        write(settingsCard, scale: 2, to: directory.appendingPathComponent("settings-card-\(suffix).png"))

        NSApp?.appearance = previous
    }

    private static func write<V: View>(_ view: V, scale: CGFloat, to url: URL) {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        guard let cgImage = renderer.cgImage else {
            print("preview: failed to render \(url.lastPathComponent)")
            return
        }
        let representation = NSBitmapImageRep(cgImage: cgImage)
        guard let data = representation.representation(using: .png, properties: [:]) else { return }
        try? data.write(to: url)
    }
}
