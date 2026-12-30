// SPDX-License-Identifier: MIT
import SwiftUI
import DeepSeekBarCore

struct TokenCompositionView: View {
    let usage: PeriodUsage
    let currency: String

    private var total: Int64 { usage.totalTokens }
    private var s: L10nStrings { L10n.shared.str }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(s.tokenBreakdownTitle)
                    .font(.ds(13, weight: .semibold))
                Spacer(minLength: 4)
                Text(s.totalTokens(UsageFormat.tokens(total)))
                    .font(.ds(12))
                    .monospacedDigit()
                    .foregroundStyle(Color.dsTextSecondary)
            }

            stackBar
                .frame(height: 9)
                .padding(.top, 9)

            HStack(alignment: .top, spacing: 10) {
                legendItem(name: s.cacheHit, hint: s.cacheHitHint, color: Color.dsSeries1, tokens: usage.hitTokens)
                legendItem(name: s.cacheMiss, hint: s.cacheMissHint, color: Color.dsSeries2, tokens: usage.missTokens)
                legendItem(name: s.output, hint: s.outputHint, color: Color.dsSeries3, tokens: usage.outTokens)
            }
            .padding(.top, 9)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilitySummary)
    }

    private var stackBar: some View {
        GeometryReader { geometry in
            let gap: CGFloat = 2
            let values: [(Int64, Color)] = [
                (usage.hitTokens, Color.dsSeries1),
                (usage.missTokens, Color.dsSeries2),
                (usage.outTokens, Color.dsSeries3),
            ]
            let present = values.filter { $0.0 > 0 }
            if total <= 0 || present.isEmpty {
                Capsule().fill(Color.dsSurface)
            } else {
                let widths = sliceWidths(for: present, containerWidth: geometry.size.width, gap: gap)
                HStack(spacing: gap) {
                    ForEach(Array(present.enumerated()), id: \.offset) { index, item in
                        Capsule()
                            .fill(item.1)
                            .frame(width: widths[index])
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    /// Proportional slice widths with a visible minimum per slice, guaranteed to fit the
    /// container (sum of widths + gaps ≤ containerWidth).
    private func sliceWidths(for present: [(Int64, Color)], containerWidth: CGFloat, gap: CGFloat) -> [CGFloat] {
        let minWidth: CGFloat = 4
        let gaps = gap * CGFloat(max(present.count - 1, 0))
        let usable = max(containerWidth - gaps, 1)
        let presentTotal = Double(present.reduce(Int64(0)) { $0 + $1.0 })
        var widths = present.map { item -> CGFloat in
            max(minWidth, usable * CGFloat(Double(item.0) / presentTotal))
        }
        let rawSum = widths.reduce(0, +)
        if rawSum > usable {
            let slack = widths.map { max(0, $0 - minWidth) }
            let slackSum = slack.reduce(0, +)
            let overflow = rawSum - usable
            if slackSum > 0 {
                let keep = max(0, slackSum - overflow) / slackSum
                widths = zip(widths, slack).map { minWidth + $1 * keep }
            } else {
                widths = widths.map { _ in usable / CGFloat(widths.count) }
            }
        }
        return widths
    }

    private func legendItem(name: String, hint: String, color: Color, tokens: Int64) -> some View {
        let fraction = total > 0 ? Double(tokens) / Double(total) : 0
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 3)
                    .fill(color)
                    .frame(width: 8, height: 8)
                Text(name)
                    .font(.ds(12))
                    .foregroundStyle(Color.dsTextSecondary)
                    .lineLimit(1)
            }
            Text("\(UsageFormat.tokens(tokens)) · \(UsageFormat.percent(fraction))")
                .font(.ds(12.5, weight: .semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.leading, 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .help(s.legendHelp(hint, tokens: UsageFormat.tokens(tokens), percent: UsageFormat.percent(fraction)))
    }

    private var accessibilitySummary: String {
        guard total > 0 else { return s.tokenBreakdownEmpty }
        let hit = UsageFormat.percent(Double(usage.hitTokens) / Double(total))
        let miss = UsageFormat.percent(Double(usage.missTokens) / Double(total))
        let out = UsageFormat.percent(Double(usage.outTokens) / Double(total))
        return s.tokenBreakdownA11y(hit: hit, miss: miss, out: out)
    }
}
