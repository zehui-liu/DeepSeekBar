// SPDX-License-Identifier: MIT
import SwiftUI
import DeepSeekBarCore

struct StatTilesView: View {
    @Environment(AppModel.self) private var model
    let snapshot: UsageSnapshot

    private var usage: PeriodUsage {
        switch model.period {
        case .today: return snapshot.today
        case .month: return snapshot.month
        case .cumulative: return .zero
        }
    }

    private var currency: String { snapshot.balance.currency }
    private var s: L10nStrings { L10n.shared.str }

    var body: some View {
        if model.period == .cumulative {
            let lifetime = snapshot.lifetime
            // Prefer the account-wide total from the summary (matches the website's 累计消费金额);
            // fall back to the summed usage buckets when the summary doesn't include it.
            let totalCost: Decimal? = {
                if let accountCost = snapshot.balance.lifetimeCost { return accountCost }
                if let lifetime, lifetime.cost > 0 { return lifetime.cost }
                return nil
            }()
            let averageCost = UsageFormat.averageCost(cost: totalCost ?? 0, requests: lifetime?.requests ?? 0, currency: currency)
            StatTileRow {
                StatTile(
                    title: s.totalSpentTitle,
                    value: totalCost.map { UsageFormat.money($0, currency: currency) } ?? "—",
                    sub: s.accountLifetimeSub
                )
                StatTile(
                    title: s.tokensTitle,
                    value: lifetime.map { UsageFormat.tokens($0.totalTokens) } ?? "—",
                    sub: lifetime.map { s.inputTokens(UsageFormat.tokens($0.inputTokens)) } ?? s.last30Only
                )
                StatTile(
                    title: s.requestsTitle,
                    value: lifetime.map { UsageFormat.integer($0.requests) } ?? "—",
                    suffix: lifetime == nil ? nil : s.requestsSuffix,
                    sub: lifetime == nil ? s.last30Only : s.averageCost(averageCost)
                )
            }
        } else {
            StatTileRow {
                StatTile(
                    title: s.costTitle,
                    value: UsageFormat.money(usage.cost, currency: currency),
                    sub: costSubtext
                )
                StatTile(
                    title: s.tokensTitle,
                    value: UsageFormat.tokens(usage.totalTokens),
                    sub: s.inputTokens(UsageFormat.tokens(usage.inputTokens))
                )
                StatTile(
                    title: s.requestsTitle,
                    value: UsageFormat.integer(usage.requests),
                    suffix: s.requestsSuffix,
                    sub: requestSubtext
                )
            }
        }
    }

    private var costSubtext: String {
        if model.period == .month {
            let todayKey = snapshot.todayKey ?? UsageTime.dayKey(Date())
            let month = UsageTime.components(of: todayKey)?.month ?? 0
            return s.monthToDate(month)
        }
        let costs = snapshot.dailyCosts
        guard costs.count >= 2 else { return s.vsYesterday(nil) }
        let today = costs[costs.count - 1].cost
        let yesterday = costs[costs.count - 2].cost
        return s.vsYesterday(today - yesterday)
    }

    private var requestSubtext: String {
        s.averageCost(UsageFormat.averageCost(cost: usage.cost, requests: usage.requests, currency: currency))
    }
}

/// Lays out the three stat tiles with identical widths and heights so the row
/// keeps the exact same geometry across 今日 / 本月 / 累计 (content-length based
/// HStack sizing made the boxes jump in size when switching periods).
struct StatTileRow: Layout {
    var spacing: CGFloat = 8

    private func tileWidth(for width: CGFloat, count: Int) -> CGFloat {
        guard count > 0 else { return 0 }
        return max(0, (width - spacing * CGFloat(count - 1)) / CGFloat(count))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 0
        let count = subviews.count
        guard count > 0 else { return CGSize(width: width, height: 0) }
        let tileWidth = tileWidth(for: width, count: count)
        var height: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: tileWidth, height: nil))
            height = max(height, size.height)
        }
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let count = subviews.count
        guard count > 0 else { return }
        let tileWidth = tileWidth(for: bounds.width, count: count)
        for (index, subview) in subviews.enumerated() {
            let x = bounds.minX + CGFloat(index) * (tileWidth + spacing)
            subview.place(
                at: CGPoint(x: x, y: bounds.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: tileWidth, height: bounds.height)
            )
        }
    }
}

struct StatTile: View {
    let title: String
    let value: String
    var suffix: String? = nil
    let sub: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.ds(12))
                .foregroundStyle(Color.dsTextSecondary)
                .lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.ds(20, weight: .semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                if let suffix {
                    Text(suffix)
                        .font(.ds(12.5, weight: .medium))
                        .foregroundStyle(Color.dsTextSecondary)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.top, 3)
            Text(sub)
                .font(.ds(12))
                .monospacedDigit()
                .foregroundStyle(Color.dsTextSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.top, 2)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .dsCardStyle()
        .accessibilityElement(children: .combine)
    }
}
