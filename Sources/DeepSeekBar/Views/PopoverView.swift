// SPDX-License-Identifier: MIT
import AppKit
import SwiftUI
import DeepSeekBarCore

struct PopoverView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Usage sits to the left of settings: opening settings pushes forward from the
    /// trailing edge (where the gear lives), 完成 pops back along the same path.
    /// Reduce Motion degrades both to a cross-fade.
    private var settingsTransition: AnyTransition {
        reduceMotion ? .opacity : .asymmetric(
            insertion: .move(edge: .trailing).combined(with: .opacity),
            removal: .move(edge: .trailing).combined(with: .opacity)
        )
    }

    private var usageTransition: AnyTransition {
        reduceMotion ? .opacity : .asymmetric(
            insertion: .move(edge: .leading).combined(with: .opacity),
            removal: .move(edge: .leading).combined(with: .opacity)
        )
    }

    private var settingsAnimation: Animation {
        reduceMotion ? Motion.crossFade(reduceMotion: true) : .spring(response: 0.34, dampingFraction: 1.0)
    }

    var body: some View {
        Group {
            if model.showsSettings {
                SettingsCardView(settings: model.settings)
                    .transition(settingsTransition)
            } else if model.state == .loggedOut && model.snapshot == nil {
                LoggedOutView()
                    .transition(.opacity)
            } else if let snapshot = model.snapshot {
                LiveContentView(snapshot: snapshot)
                    .transition(usageTransition)
            } else if case .failed(let message) = model.state {
                ErrorStateView(message: message)
                    .transition(.opacity)
            } else {
                SkeletonView()
                    .transition(.opacity)
            }
        }
        .frame(width: 360)
        .clipped()
        .animation(Motion.crossFade(reduceMotion: reduceMotion), value: model.state)
        .animation(settingsAnimation, value: model.showsSettings)
        .onAppear { model.handlePopoverAppear() }
    }
}

struct LiveContentView: View {
    @Environment(AppModel.self) private var model
    let snapshot: UsageSnapshot
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PopoverHeaderView()

            if model.state == .stale {
                StaleBannerView()
                    .padding(.top, 10)
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
            }

            BalanceHeaderView(balance: snapshot.balance)
                .padding(.top, 12)

            PeriodSelectorView(snapshot: snapshot)
                .padding(.top, 14)

            StatTilesView(snapshot: snapshot)
                .padding(.top, 10)

            if model.period != .cumulative || snapshot.lifetime != nil {
                TokenCompositionView(usage: model.currentPeriodUsage, currency: snapshot.balance.currency)
                    .padding(.top, 14)
            }

            TrendChartView(snapshot: snapshot)
                .padding(.top, 14)

            Spacer(minLength: 0)

            FooterBarView()
                .padding(.top, 10)
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 10)
        .frame(minHeight: model.state == .stale ? nil : PopoverLayout.cardHeight, alignment: .top)
        .animation(Motion.spring(reduceMotion: reduceMotion), value: model.state)
    }
}

// MARK: - Header

struct PopoverHeaderView: View {
    @Environment(AppModel.self) private var model
    private var s: L10nStrings { L10n.shared.str }

    var body: some View {
        HStack(spacing: 8) {
            Text(s.appTitle)
                .font(.ds(14, weight: .semibold))
            Spacer(minLength: 8)

            HStack(spacing: 5) {
                Circle()
                    .fill(model.state == .stale ? Color.dsWarningDot : Color.dsGood)
                    .frame(width: 6, height: 6)
                Text(model.syncText)
                    .font(.ds(12))
                    .monospacedDigit()
                    .foregroundStyle(model.state == .stale ? Color.dsWarningText : Color.dsTextSecondary)
            }
            .fixedSize()

            Button {
                Task { await model.refresh() }
            } label: {
                RefreshGlyph(isRefreshing: model.isRefreshing)
                    .font(.ds(13, weight: .medium))
            }
            .buttonStyle(IconButtonStyle())
            .help(s.refresh)
            .accessibilityLabel(s.refresh)

            Button {
                model.showsSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.ds(13, weight: .medium))
            }
            .buttonStyle(IconButtonStyle())
            .help(s.settings)
            .accessibilityLabel(s.settings)
        }
        .frame(height: 26)
    }
}

/// Continuously rotating refresh icon.
/// Driven frame-by-frame by `TimelineView` while refreshing, so it starts and
/// stops from its current angle instead of snapping back to zero. Under Reduce
/// Motion it stays static.
struct RefreshGlyph: View {
    let isRefreshing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var restingAngle = 0.0
    @State private var spinBase = 0.0
    @State private var spinStart: Date? = nil

    private var isSpinning: Bool { isRefreshing && !reduceMotion }

    var body: some View {
        TimelineView(.animation(paused: !isSpinning)) { context in
            let degrees = angle(at: context.date)
            Image(systemName: "arrow.clockwise")
                .rotationEffect(.degrees(degrees))
                .onChange(of: context.date) { _, _ in
                    if isSpinning {
                        restingAngle = angle(at: context.date)
                    }
                }
        }
        .animation(isSpinning ? nil : .easeOut(duration: 0.22), value: isSpinning)
        .onChange(of: isRefreshing) { _, refreshing in
            if refreshing && !reduceMotion {
                spinBase = restingAngle
                spinStart = Date()
            } else {
                // Settle on the same rounded angle the stopped glyph shows, so the next
                // spin starts exactly where the icon visually rests instead of jumping.
                spinStart = nil
                restingAngle = (restingAngle / 360).rounded() * 360
            }
        }
        .onAppear {
            // The popover can open while a refresh is already running, in which case
            // onChange never fires — start the spin from here.
            if isRefreshing && !reduceMotion && spinStart == nil {
                spinBase = restingAngle
                spinStart = Date()
            }
        }
    }

    private func angle(at date: Date) -> Double {
        if isSpinning {
            let start = spinStart ?? date
            let elapsed = max(0, date.timeIntervalSince(start))
            return (spinBase + elapsed * 450).truncatingRemainder(dividingBy: 360)
        }
        return (restingAngle / 360).rounded() * 360
    }
}

// MARK: - Stale banner

struct StaleBannerView: View {
    @Environment(AppModel.self) private var model
    private var s: L10nStrings { L10n.shared.str }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle")
                .font(.ds(12, weight: .medium))
            Text(s.staleBanner(model.relativeLastUpdated))
                .font(.ds(12.5))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 4)
            Button(s.retry) {
                Task { await model.refresh() }
            }
            .buttonStyle(PressFeedbackButtonStyle(scale: 0.96, pressedOpacity: 0.7))
            .font(.ds(12.5, weight: .semibold))
            .underline()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .foregroundStyle(Color.dsWarningText)
        .background(Color.dsWarningBg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}

// MARK: - Balance

struct BalanceHeaderView: View {
    let balance: BalanceSnapshot
    private var s: L10nStrings { L10n.shared.str }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(s.totalBalance)
                .font(.ds(12.5))
                .foregroundStyle(Color.dsTextSecondary)
            Text(UsageFormat.money(balance.total, currency: balance.currency))
                .font(.ds(32, weight: .semibold))
                .monospacedDigit()
                .tracking(-0.4)
                .padding(.top, 2)
            HStack(spacing: 8) {
                balancePill(swatch: Color.dsSeries1, label: s.toppedUp, value: balance.toppedUp)
                balancePill(swatch: Color.dsSeries3, label: s.granted, value: balance.granted)
                if let tokens = balance.estimatedTokens {
                    Text("≈ \(UsageFormat.tokens(tokens)) tokens")
                        .font(.ds(12.5))
                        .monospacedDigit()
                        .foregroundStyle(Color.dsTextSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
            }
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func balancePill(swatch: Color, label: String, value: Decimal) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2.5)
                .fill(swatch)
                .frame(width: 7, height: 7)
            Text(label)
                .foregroundStyle(Color.dsTextSecondary)
            Text(UsageFormat.money(value, currency: balance.currency))
                .fontWeight(.semibold)
                .foregroundStyle(Color.primary)
        }
        .font(.ds(12))
        .monospacedDigit()
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Color.dsSurface, in: Capsule())
        .fixedSize(horizontal: true, vertical: false)
    }
}

// MARK: - Period selector

struct PeriodSelectorView: View {
    @Environment(AppModel.self) private var model
    let snapshot: UsageSnapshot
    private var s: L10nStrings { L10n.shared.str }

    var body: some View {
        @Bindable var model = model
        return HStack(spacing: 8) {
            DSSegmented(
                options: [
                    SegmentedOption(value: AppModel.Period.today, title: s.periodToday),
                    SegmentedOption(value: AppModel.Period.month, title: s.periodMonth),
                    SegmentedOption(value: AppModel.Period.cumulative, title: s.periodAll),
                ],
                selection: $model.period
            )
            Spacer(minLength: 4)
            Text(periodNote)
                .font(.ds(12))
                .monospacedDigit()
                .foregroundStyle(Color.dsTextSecondary)
                .lineLimit(1)
        }
    }

    private var periodNote: String {
        let key = snapshot.todayKey ?? UsageTime.dayKey(Date())
        return s.periodNote(key: key, period: model.period)
    }
}

// MARK: - Footer

struct FooterBarView: View {
    @Environment(AppModel.self) private var model
    private var s: L10nStrings { L10n.shared.str }

    var body: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Color.dsHairline)
                .frame(height: 0.5)
            HStack(spacing: 2) {
                FooterButton(icon: "arrow.up.right.square", title: s.openUsagePage, primary: true) {
                    NSWorkspace.shared.open(PlatformPath.usagePageURL)
                }
                Spacer(minLength: 0)
                FooterButton(title: s.quit) {
                    NSApp.terminate(nil)
                }
            }
            .padding(.top, 7)
        }
        .padding(.top, 4)
    }
}

struct FooterButton: View {
    var icon: String? = nil
    let title: String
    var primary = false
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon {
                    Image(systemName: icon)
                        .font(.ds(12, weight: .medium))
                }
                Text(title)
                    .font(.ds(12.5, weight: primary ? .semibold : .regular))
            }
            .foregroundStyle(primary ? Color.dsAccent : Color.dsTextSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(hovered ? Color.dsSurface : Color.clear, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressFeedbackButtonStyle(scale: 0.97, pressedOpacity: 0.85))
        .onHover { hovered = $0 }
        .animation(Motion.hover, value: hovered)
        .accessibilityLabel(title)
    }
}

// MARK: - Logged out

struct LoggedOutView: View {
    @Environment(AppModel.self) private var model
    private var s: L10nStrings { L10n.shared.str }

    var body: some View {
        VStack(spacing: 0) {
            AppGlyph(size: 44)
                .shadow(color: Color(red: 0x3b / 255, green: 0x57 / 255, blue: 0xe6 / 255).opacity(0.35), radius: 8, y: 6)
            Text(s.signInToViewUsage)
                .font(.ds(15, weight: .semibold))
                .padding(.top, 12)
            Text(s.loggedOutBody)
                .font(.ds(12.5))
                .foregroundStyle(Color.dsTextSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .frame(maxWidth: 244)
                .padding(.top, 6)
            Button {
                model.beginLogin()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "rectangle.portrait.and.arrow.right")
                        .font(.ds(11, weight: .semibold))
                    Text(s.signInButton)
                        .font(.ds(12.5, weight: .semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 7)
                .background(Color.dsAccentSolid, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .shadow(color: .black.opacity(0.18), radius: 1, y: 1)
            }
            .buttonStyle(PressFeedbackButtonStyle(scale: 0.97, pressedOpacity: 0.85))
            .padding(.top, 14)
            HStack(spacing: 4) {
                Image(systemName: "lock")
                Text(s.keychainNote)
            }
            .font(.ds(11.5))
            .foregroundStyle(Color.dsTextSecondary)
            .padding(.top, 10)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.top, 26)
        .padding(.bottom, 18)
    }
}

// MARK: - Error state (no cached data)

struct ErrorStateView: View {
    @Environment(AppModel.self) private var model
    let message: String
    private var s: L10nStrings { L10n.shared.str }

    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: "exclamationmark.triangle")
                .font(.ds(26, weight: .regular))
                .foregroundStyle(Color.dsWarningText)
            Text(s.loadFailedTitle)
                .font(.ds(15, weight: .semibold))
                .padding(.top, 10)
            Text(message)
                .font(.ds(12.5))
                .foregroundStyle(Color.dsTextSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .frame(maxWidth: 250)
                .padding(.top, 6)
            HStack(spacing: 8) {
                Button(s.retry) {
                    Task { await model.refresh() }
                }
                .buttonStyle(SecondaryButtonStyle())
                Button(s.signInAgain) {
                    model.beginLogin()
                }
                .buttonStyle(SecondaryButtonStyle())
            }
            .padding(.top, 14)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.top, 28)
        .padding(.bottom, 20)
    }
}

// MARK: - Skeleton

struct SkeletonView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dim = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                block(width: 96, height: 14)
                Spacer()
            }
            block(width: 120, height: 30)
            block(width: 220, height: 12)
            HStack(spacing: 8) {
                block(height: 62)
                block(height: 62)
                block(height: 62)
            }
            block(height: 70)
            block(height: 84)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .opacity(dim && !reduceMotion ? 0.55 : 1)
        .animation(
            reduceMotion ? nil : .easeInOut(duration: 0.9).repeatForever(autoreverses: true),
            value: dim
        )
        .onAppear { dim = true }
        .accessibilityLabel(L10n.shared.str.loading)
    }

    private func block(width: CGFloat? = nil, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(Color.dsSurface)
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
    }
}
