// SPDX-License-Identifier: MIT
import AppKit
import SwiftUI
import DeepSeekBarCore

/// Settings shown in-place inside the popover card (opened from the footer's 设置
/// button, dismissed with 完成 or Esc).
///
/// Flat layout: no card boxes — sections are separated by hairlines, rows sit directly
/// on the popover surface. Interactive controls (buttons, segmented controls, steppers,
/// switches) carry explicit control styling + hover feedback; static text does not.
struct SettingsCardView: View {
    @Environment(AppModel.self) private var model
    @Bindable var settings: AppSettings
    @State private var loginError: String? = nil

    private var s: L10nStrings { L10n.shared.str }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Spacer(minLength: 6)
            accountSection
            Spacer(minLength: 10)
            generalSection
            Spacer(minLength: 10)
            menubarSection
            Spacer(minLength: 10)
            notificationsSection
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 14)
        .frame(minHeight: PopoverLayout.cardHeight, alignment: .top)
        .onExitCommand { model.showsSettings = false }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 8) {
            Text(s.settings)
                .font(.ds(14, weight: .semibold))
            Text("v\(appVersion)")
                .font(.ds(11.5))
                .monospacedDigit()
                .foregroundStyle(Color.dsTextTertiary)
            Spacer(minLength: 0)
            Button(s.done) {
                model.showsSettings = false
            }
            .buttonStyle(SettingsDoneButtonStyle())
            .accessibilityLabel(s.doneAccessibility)
        }
        .frame(height: 26)
    }

    /// Section title matches the usage popover's section titles (Token 构成 / 近 N 日消费).
    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.ds(13, weight: .semibold))
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Flat row: label left, control right, hairline underneath. No container box.
    private func settingRow<Control: View>(
        _ title: String,
        divider: Bool = true,
        @ViewBuilder control: () -> Control
    ) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(title)
                    .font(.ds(13, weight: .medium))
                    .lineLimit(1)
                Spacer(minLength: 8)
                control()
            }
            .padding(.vertical, 8)
            if divider {
                Rectangle()
                    .fill(Color.dsHairline)
                    .frame(height: 0.5)
            }
        }
    }

    private func smallSwitch(_ isOn: Binding<Bool>, label: String) -> some View {
        Toggle("", isOn: isOn)
            .labelsHidden()
            .toggleStyle(.switch)
            .tint(Color.dsAccentSolid)
            .controlSize(.small)
            .accessibilityLabel(label)
    }

    // MARK: - 账号

    private var accountSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader(s.accountSection)
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0x6b / 255, green: 0x82 / 255, blue: 0xff / 255),
                                    Color(red: 0x3b / 255, green: 0x57 / 255, blue: 0xe6 / 255),
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    Image(systemName: "person.fill")
                        .font(.ds(14))
                        .foregroundStyle(.white)
                }
                .frame(width: 34, height: 34)
                .shadow(color: Color(red: 0x3b / 255, green: 0x57 / 255, blue: 0xe6 / 255).opacity(0.25), radius: 4, y: 2)

                VStack(alignment: .leading, spacing: 1) {
                    Text(model.isLoggedIn ? s.deepSeekAccount : s.notSignedIn)
                        .font(.ds(13, weight: .semibold))
                    HStack(spacing: 5) {
                        if model.isLoggedIn {
                            Circle().fill(Color.dsGood).frame(width: 6, height: 6)
                        }
                        Text(model.accountSubtitle)
                            .font(.ds(11.5))
                            .foregroundStyle(Color.dsTextSecondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 6)

            HStack(spacing: 8) {
                Button(s.signInAgain) {
                    model.beginLogin()
                }
                .buttonStyle(SettingsPillButtonStyle())

                Button(s.signOut) {
                    model.logout()
                }
                .buttonStyle(SettingsDangerButtonStyle())
                .disabled(!model.isLoggedIn)
                .opacity(model.isLoggedIn ? 1 : 0.4)

                Spacer(minLength: 0)
            }
            .padding(.top, 8)
        }
    }

    // MARK: - 通用

    private var generalSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader(s.generalSection)
            VStack(spacing: 0) {
                settingRow(s.languageRow) {
                    DSSegmented(
                        options: AppLanguage.allCases.map {
                            SegmentedOption(value: $0, title: $0 == .zh ? "中文" : "English")
                        },
                        selection: $settings.language,
                        compact: true
                    )
                }
                settingRow(s.launchAtLoginRow) {
                    smallSwitch(launchBinding, label: s.launchAtLoginRow)
                }
                settingRow(s.refreshOnOpenRow) {
                    smallSwitch($settings.refreshOnOpen, label: s.refreshOnOpenRow)
                }
                settingRow(s.autoRefreshRow, divider: false) {
                    DSSegmented(
                        options: AppSettings.RefreshInterval.allCases.map {
                            SegmentedOption(value: $0, title: $0.title)
                        },
                        selection: $settings.refreshInterval,
                        compact: true
                    )
                }
            }

            if let error = loginError {
                Text(error)
                    .font(.ds(11))
                    .foregroundStyle(Color.dsDanger)
                    .padding(.top, 6)
            }
        }
        .onChange(of: settings.refreshInterval) { _, _ in
            model.restartScheduler()
        }
    }

    /// Thresholds must never go negative (a negative daily-spend threshold would
    /// make "spend > threshold" true even with zero usage).
    private func clampedThreshold(_ keyPath: ReferenceWritableKeyPath<AppSettings, Double>) -> Binding<Double> {
        Binding(
            get: { settings[keyPath: keyPath] },
            set: { settings[keyPath: keyPath] = max(0, $0) }
        )
    }

    private var launchBinding: Binding<Bool> {
        Binding(
            get: { settings.launchAtLogin },
            set: { newValue in
                if let error = LaunchAtLogin.set(newValue) {
                    loginError = error
                } else {
                    loginError = nil
                }
                settings.launchAtLogin = LaunchAtLogin.isAvailable ? LaunchAtLogin.isRegistered : false
            }
        )
    }

    // MARK: - 菜单栏

    private var menubarSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader(s.menuBarSection)
            menubarPreview
                .padding(.top, 8)
            DSSegmented(
                options: AppSettings.MenuBarStyle.allCases.map {
                    SegmentedOption(value: $0, title: $0.shortTitle)
                },
                selection: $settings.menuBarStyle,
                compact: true,
                stretch: true
            )
            .padding(.top, 8)
        }
    }

    private var menubarPreview: some View {
        let preview = model.menuBarPreview(for: settings.menuBarStyle)
        return HStack(spacing: 8) {
            Text(s.menuBarPreviewFinder)
                .font(.ds(11.5))
                .foregroundStyle(Color.white.opacity(0.62))
            Spacer(minLength: 4)
            HStack(spacing: 4) {
                AppGlyph(size: 13)
                Text(preview)
                    .font(.ds(11.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 2.5)
            .background(Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0x3a / 255, green: 0x40 / 255, blue: 0x4d / 255),
                    Color(red: 0x2b / 255, green: 0x30 / 255, blue: 0x3b / 255),
                ],
                startPoint: .top,
                endPoint: .bottom
            ),
            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5)
        )
        .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(s.menuBarPreviewA11y(preview))
    }

    // MARK: - 通知

    private var notificationsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader(s.notificationsSection)
            VStack(spacing: 0) {
                notifyRow(
                    title: s.lowBalanceAlert,
                    enabled: settings.lowBalanceEnabled,
                    threshold: clampedThreshold(\.lowBalanceThreshold),
                    step: 5,
                    toggle: $settings.lowBalanceEnabled,
                    divider: true
                )
                notifyRow(
                    title: s.dailySpendAlert,
                    enabled: settings.dailySpendEnabled,
                    threshold: clampedThreshold(\.dailySpendThreshold),
                    step: 10,
                    toggle: $settings.dailySpendEnabled,
                    divider: false
                )
            }
        }
        .onChange(of: settings.lowBalanceEnabled) { _, enabled in
            if enabled { Task { await NotificationService.shared.requestAuthorization() } }
        }
        .onChange(of: settings.dailySpendEnabled) { _, enabled in
            if enabled { Task { await NotificationService.shared.requestAuthorization() } }
        }
    }

    private func notifyRow(
        title: String,
        enabled: Bool,
        threshold: Binding<Double>,
        step: Double,
        toggle: Binding<Bool>,
        divider: Bool
    ) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.ds(13, weight: .medium))
                    .lineLimit(1)
                Spacer(minLength: 4)
                MoneyStepper(
                    value: threshold,
                    step: step,
                    currency: model.currencyCode,
                    disabled: !enabled,
                    label: s.thresholdA11y(title)
                )
                smallSwitch(toggle, label: title)
            }
            .padding(.vertical, 7.5)
            if divider {
                Rectangle()
                    .fill(Color.dsHairline)
                    .frame(height: 0.5)
            }
        }
    }

    // MARK: - Version

    private var appVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0.0"
    }

}

// MARK: - Pieces

private extension AppSettings.MenuBarStyle {
    @MainActor var shortTitle: String { L10n.shared.str.menuBarStyleShortTitle(self) }
}

private struct MoneyStepper: View {
    @Binding var value: Double
    let step: Double
    let currency: String
    let disabled: Bool
    let label: String

    private var s: L10nStrings { L10n.shared.str }
    private var symbol: String { UsageFormat.currencySymbol(currency) }

    var body: some View {
        HStack(spacing: 1) {
            stepButton(system: "minus", delta: -step, hint: s.decrease)
            Text(symbol)
                .font(.ds(11.5))
                .foregroundStyle(Color.dsTextSecondary)
                .padding(.leading, 3)
            TextField("", value: $value, format: .number.precision(.fractionLength(2)))
                .textFieldStyle(.plain)
                .font(.ds(12, weight: .semibold))
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .frame(width: 38)
                .disabled(disabled)
                .accessibilityLabel(label)
            stepButton(system: "plus", delta: step, hint: s.increase)
        }
        .padding(1.5)
        .background(Color.dsSurface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.dsHairlineStrong, lineWidth: 0.5)
        )
        .opacity(disabled ? 0.35 : 1)
        .allowsHitTesting(!disabled)
    }

    private func stepButton(system: String, delta: Double, hint: String) -> some View {
        Button {
            value = max(0, value + delta)
        } label: {
            Image(systemName: system)
                .font(.system(size: 8.5, weight: .bold))
                .foregroundStyle(Color.dsTextSecondary)
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(StepButtonStyle())
        .disabled(disabled)
        .accessibilityLabel(s.stepA11y(
            label: label,
            hint: hint,
            amount: UsageFormat.money(Decimal(step), currency: currency)
        ))
    }

    private struct StepButtonStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            StepBody(configuration: configuration)
        }

        private struct StepBody: View {
            let configuration: Configuration
            @State private var hovered = false

            var body: some View {
                configuration.label
                    .background(
                        hovered ? Color.dsHairline : Color.clear,
                        in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                    )
                    .scaleEffect(configuration.isPressed ? 0.88 : 1)
                    .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
                    .animation(Motion.hover, value: hovered)
                    .onHover { hovered = $0 }
            }
        }
    }
}

// MARK: - Button styles (clear affordance: border + fill + hover + press)

private struct SettingsDoneButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        DoneBody(configuration: configuration)
    }

    private struct DoneBody: View {
        let configuration: Configuration
        @State private var hovered = false

        var body: some View {
            configuration.label
                .font(.ds(13, weight: .semibold))
                .foregroundStyle(Color.dsAccent)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    hovered ? Color.dsAccentSoft : Color.clear,
                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                )
                .scaleEffect(configuration.isPressed ? 0.96 : 1)
                .contentShape(Rectangle())
                .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
                .animation(Motion.hover, value: hovered)
                .onHover { hovered = $0 }
        }
    }
}

private struct SettingsPillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PillBody(configuration: configuration)
    }

    private struct PillBody: View {
        let configuration: Configuration
        @State private var hovered = false

        var body: some View {
            configuration.label
                .font(.ds(12, weight: .medium))
                .foregroundStyle(Color.primary)
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(
                    hovered ? Color.dsHairline : Color.dsSurface,
                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(Color.dsHairlineStrong, lineWidth: 0.5)
                )
                .scaleEffect(configuration.isPressed ? 0.97 : 1)
                .contentShape(Rectangle())
                .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
                .animation(Motion.hover, value: hovered)
                .onHover { hovered = $0 }
        }
    }
}

private struct SettingsDangerButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        DangerBody(configuration: configuration)
    }

    private struct DangerBody: View {
        let configuration: Configuration
        @State private var hovered = false

        var body: some View {
            configuration.label
                .font(.ds(12, weight: .medium))
                .foregroundStyle(Color.dsDanger)
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(
                    hovered ? Color.dsDanger.opacity(0.08) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(Color.dsDanger.opacity(0.35), lineWidth: 0.5)
                )
                .scaleEffect(configuration.isPressed ? 0.97 : 1)
                .contentShape(Rectangle())
                .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
                .animation(Motion.hover, value: hovered)
                .onHover { hovered = $0 }
        }
    }
}
