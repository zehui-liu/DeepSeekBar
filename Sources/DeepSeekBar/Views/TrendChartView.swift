// SPDX-License-Identifier: MIT
import Charts
import SwiftUI
import DeepSeekBarCore

struct TrendChartView: View {
    @Environment(AppModel.self) private var model
    let snapshot: UsageSnapshot
    @State private var hoveredIndex: Int? = nil

    private struct TrendPoint: Identifiable {
        let index: Int
        let dayKey: String
        let cost: Decimal
        let isLast: Bool
        var id: Int { index }
    }

    private var dense: Bool { model.trendRange == .month }
    private var s: L10nStrings { L10n.shared.str }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var points: [TrendPoint] {
        let slice = dense ? Array(snapshot.dailyCosts.suffix(30)) : Array(snapshot.dailyCosts.suffix(7))
        return slice.enumerated().map { index, point in
            TrendPoint(index: index, dayKey: point.dayKey, cost: point.cost, isLast: index == slice.count - 1)
        }
    }

    private var tickIndices: [Int] {
        guard !points.isEmpty else { return [] }
        if !dense { return Array(points.indices) }
        let last = points.count - 1
        let candidates = [0, 7, 14, 21, last]
        return Array(Set(candidates.filter { $0 >= 0 && $0 <= last })).sorted()
    }

    private var maxCost: Double {
        max(points.map { max(0, $0.cost.doubleValue) }.max() ?? 0, 0.0001)
    }

    private var currency: String { snapshot.balance.currency }

    /// False when the snapshot is from an earlier day (stale/offline): the newest bar
    /// then shows its real date instead of "今天 / Today".
    private var snapshotIsToday: Bool {
        (snapshot.todayKey ?? UsageTime.dayKey(Date())) == UsageTime.dayKey(Date())
    }

    var body: some View {
        @Bindable var model = model
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                Text(s.trendTitle(dense: dense))
                    .font(.ds(13, weight: .semibold))
                Spacer(minLength: 4)
                DSSegmented(
                    options: [
                        SegmentedOption(value: AppModel.TrendRange.week, title: s.trendWeek),
                        SegmentedOption(value: AppModel.TrendRange.month, title: s.trendMonth),
                    ],
                    selection: $model.trendRange,
                    compact: true
                )
            }

            if points.isEmpty {
                Text(s.noTrendData)
                    .font(.ds(12))
                    .foregroundStyle(Color.dsTextSecondary)
                    .frame(maxWidth: .infinity, minHeight: 82)
            } else {
                chart(tickIndices: tickIndices, maxCost: maxCost)
                    .frame(height: 90)
                    .padding(.top, 10)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .dsCardStyle()
        .onChange(of: model.trendRange) { _, _ in hoveredIndex = nil }
    }

    private func barAccessibilityValue(for point: TrendPoint) -> String {
        s.spendA11y(UsageFormat.money(point.cost, currency: currency))
    }

    private func chart(tickIndices: [Int], maxCost: Double) -> some View {
        let current = points
        let count = current.count
        let yMax = maxCost * 1.3
        // Numeric x domain with symmetric padding so first/last axis labels and the
        // today annotation stay inside the plot. (`.ratio` bar widths collapse under
        // an explicit x domain, so bars use fixed widths tuned to the 308pt plot.)
        // Extra trailing room (2.8 slots) so the "今天" axis label under the last bar
        // is not dropped/clipped by the chart's axis layout.
        let domainLower: Double = dense ? -1.5 : -0.9
        let domainUpper: Double = dense ? Double(count - 1) + 2.8 : Double(count - 1) + 0.9
        let barWidth: CGFloat = dense ? 6.5 : 22
        let cornerRadius: CGFloat = dense ? 2 : 4
        let lastIndex = count - 1

        return Chart(current) { point in
            BarMark(
                x: .value(s.axisDate, Double(point.index)),
                y: .value(s.axisSpend, max(0, point.cost.doubleValue)),
                width: .fixed(barWidth)
            )
            .foregroundStyle(point.isLast && snapshotIsToday ? Color.dsBarToday : Color.dsBarPast)
            .cornerRadius(cornerRadius)
            .annotation(position: .top, spacing: 2, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                if point.isLast {
                    Text(UsageFormat.money(point.cost, currency: currency))
                        .font(.ds(11, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Color.primary)
                }
            }
            .accessibilityLabel(UsageTime.displayDate(of: point.dayKey, language: L10n.shared.language))
            .accessibilityValue(barAccessibilityValue(for: point))
        }
        .chartXScale(domain: domainLower...domainUpper)
        .chartYScale(domain: 0...yMax)
        .chartXAxis {
            AxisMarks(values: tickIndices.map { Double($0) }) { value in
                AxisValueLabel {
                    if let raw = value.as(Double.self) {
                        let index = Int(raw.rounded())
                        if current.indices.contains(index) {
                            Text(xLabel(for: index, points: current))
                                .font(.ds(11, weight: index == lastIndex ? .semibold : .regular))
                                .foregroundStyle(index == lastIndex ? Color.primary : Color.dsTextSecondary)
                        }
                    }
                }
            }
        }
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        handleHover(phase, proxy: proxy, geometry: geometry, count: count)
                    }
            }
        }
        .overlay(alignment: .topLeading) {
            if let index = hoveredIndex, current.indices.contains(index) {
                hoverTooltip(for: current[index])
                    .transition(.opacity)
            }
        }
        .animation(Motion.crossFade(reduceMotion: reduceMotion), value: hoveredIndex)
    }

    private func handleHover(_ phase: HoverPhase, proxy: ChartProxy, geometry: GeometryProxy, count: Int) {
        switch phase {
        case .active(let location):
            guard let plotFrame = proxy.plotFrame else {
                hoveredIndex = nil
                return
            }
            let frame = geometry[plotFrame]
            let x = location.x - frame.origin.x
            guard x >= 0, x <= frame.width, count > 0 else {
                hoveredIndex = nil
                return
            }
            if let value: Double = proxy.value(atX: x) {
                hoveredIndex = min(max(Int(value.rounded()), 0), count - 1)
            }
        case .ended:
            hoveredIndex = nil
        @unknown default:
            hoveredIndex = nil
        }
    }

    private func hoverTooltip(for point: TrendPoint) -> some View {
        let prefix = s.tooltipDate(dayKey: point.dayKey)
        let amount = UsageFormat.money(point.cost, currency: currency)
        return Text("\(prefix) · \(amount)")
            .font(.ds(11.5, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.dsTooltipBg, in: Capsule())
            .shadow(color: .black.opacity(0.18), radius: 4, y: 1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func xLabel(for index: Int, points: [TrendPoint]) -> String {
        let point = points[index]
        if point.isLast { return snapshotIsToday ? s.todayLabel : UsageTime.shortDate(of: point.dayKey) }
        if dense { return UsageTime.shortDate(of: point.dayKey) }
        return UsageTime.weekdayName(of: point.dayKey, language: L10n.shared.language)
    }
}
