// SPDX-License-Identifier: MIT
import AppKit
import SwiftUI

extension Color {
    static func adaptive(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        })
    }

    static let dsTextSecondary = Color(nsColor: .secondaryLabelColor)
    static let dsTextTertiary = Color(nsColor: .tertiaryLabelColor)

    static let dsAccent = adaptive(
        light: NSColor(srgbRed: 0x3e / 255, green: 0x5b / 255, blue: 0xe8 / 255, alpha: 1),
        dark: NSColor(srgbRed: 0x9d / 255, green: 0xb0 / 255, blue: 0xff / 255, alpha: 1)
    )
    static let dsAccentSolid = Color(nsColor: NSColor(srgbRed: 0x3b / 255, green: 0x57 / 255, blue: 0xe6 / 255, alpha: 1))
    static let dsAccentSoft = adaptive(
        light: NSColor(srgbRed: 77 / 255, green: 107 / 255, blue: 254 / 255, alpha: 0.12),
        dark: NSColor(srgbRed: 120 / 255, green: 145 / 255, blue: 255 / 255, alpha: 0.18)
    )

    static let dsSurface = adaptive(
        light: NSColor(white: 0, alpha: 0.045),
        dark: NSColor(white: 1, alpha: 0.08)
    )
    static let dsCard = adaptive(
        light: NSColor(white: 1, alpha: 0.90),
        dark: NSColor(white: 1, alpha: 0.07)
    )
    static let dsHairline = adaptive(
        light: NSColor(white: 0, alpha: 0.10),
        dark: NSColor(white: 1, alpha: 0.10)
    )
    static let dsHairlineStrong = adaptive(
        light: NSColor(white: 0, alpha: 0.16),
        dark: NSColor(white: 1, alpha: 0.18)
    )
    static let dsSegmentTrack = adaptive(
        light: NSColor(white: 0, alpha: 0.05),
        dark: NSColor(white: 1, alpha: 0.08)
    )
    static let dsSegmentThumb = adaptive(
        light: NSColor(white: 1, alpha: 0.92),
        dark: NSColor(white: 1, alpha: 0.17)
    )

    static let dsSeries1 = adaptive(
        light: NSColor(srgbRed: 0x25 / 255, green: 0x7d / 255, blue: 0xe0 / 255, alpha: 1),
        dark: NSColor(srgbRed: 0x33 / 255, green: 0x8c / 255, blue: 0xed / 255, alpha: 1)
    )
    static let dsSeries2 = adaptive(
        light: NSColor(srgbRed: 0xf4 / 255, green: 0x72 / 255, blue: 0x30 / 255, alpha: 1),
        dark: NSColor(srgbRed: 0xe7 / 255, green: 0x66 / 255, blue: 0x24 / 255, alpha: 1)
    )
    // Trend chart bars: past days in a clearly visible lighter blue, today in brand accent.
    static let dsBarPast = adaptive(
        light: NSColor(srgbRed: 0x51 / 255, green: 0x9c / 255, blue: 0xed / 255, alpha: 1),
        dark: NSColor(srgbRed: 0x25 / 255, green: 0x7d / 255, blue: 0xe0 / 255, alpha: 1)
    )
    static let dsBarToday = adaptive(
        light: NSColor(srgbRed: 0x3e / 255, green: 0x5b / 255, blue: 0xe8 / 255, alpha: 1),
        dark: NSColor(srgbRed: 0x9d / 255, green: 0xb0 / 255, blue: 0xff / 255, alpha: 1)
    )

    static let dsSeries3 = adaptive(
        light: NSColor(srgbRed: 0x00 / 255, green: 0xb8 / 255, blue: 0x94 / 255, alpha: 1),
        dark: NSColor(srgbRed: 0x00 / 255, green: 0xa8 / 255, blue: 0x88 / 255, alpha: 1)
    )

    static let dsGood = Color(nsColor: NSColor(srgbRed: 0x0a / 255, green: 0xac / 255, blue: 0x23 / 255, alpha: 1))
    static let dsWarningDot = Color(nsColor: NSColor(srgbRed: 0xfb / 255, green: 0xb3 / 255, blue: 0x15 / 255, alpha: 1))
    static let dsWarningBg = adaptive(
        light: NSColor(srgbRed: 0xfb / 255, green: 0xb3 / 255, blue: 0x15 / 255, alpha: 0.16),
        dark: NSColor(srgbRed: 0xfb / 255, green: 0xb3 / 255, blue: 0x15 / 255, alpha: 0.14)
    )
    static let dsWarningText = adaptive(
        light: NSColor(srgbRed: 0x8a / 255, green: 0x5a / 255, blue: 0x00 / 255, alpha: 1),
        dark: NSColor(srgbRed: 0xff / 255, green: 0xd2 / 255, blue: 0x7a / 255, alpha: 1)
    )
    static let dsTooltipBg = Color(red: 30 / 255, green: 30 / 255, blue: 34 / 255).opacity(0.94)

    static let dsDanger = adaptive(
        light: NSColor(srgbRed: 0xdc / 255, green: 0x3c / 255, blue: 0x3d / 255, alpha: 1),
        dark: NSColor(srgbRed: 0xf0 / 255, green: 0x77 / 255, blue: 0x77 / 255, alpha: 1)
    )
}

// MARK: - Typography scale (respects the system text-size preference)

import AppKit

enum DSTextScale {
    /// Ratio between the system's preferred body size and the standard 13pt body.
    @MainActor
    static var factor: CGFloat {
        let preferred = NSFont.preferredFont(forTextStyle: .body).pointSize
        guard preferred > 0 else { return 1 }
        return min(max(preferred / 13.0, 0.9), 1.3)
    }
}

extension Font {
    /// System font at `size` scaled with the user's text-size preference.
    @MainActor
    static func ds(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size * DSTextScale.factor, weight: weight)
    }
}

// MARK: - Card surface

/// Standard card surface: opaque-ish surface + hairline + soft top highlight.
/// Adapts to Reduce Transparency (solid) and Increase Contrast (stronger border).
struct DSCardStyle: ViewModifier {
    var cornerRadius: CGFloat = 10
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    @MainActor
    func body(content: Content) -> some View {
        let increaseContrast = colorSchemeContrast == .increased
        let background: Color = reduceTransparency
            ? Color.adaptive(
                light: NSColor(white: 1, alpha: 1),
                dark: NSColor(srgbRed: 0.19, green: 0.19, blue: 0.21, alpha: 1)
            )
            : Color.dsCard
        let border: Color = increaseContrast ? Color.dsHairlineStrong : Color.dsHairline
        let lineWidth: CGFloat = increaseContrast ? 1 : 0.5

        return content
            .background(background, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(border, lineWidth: lineWidth)
            )
            .overlay(alignment: .top) {
                if !reduceTransparency && !increaseContrast {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(0.55), Color.white.opacity(0)],
                                startPoint: .top,
                                endPoint: .center
                            ),
                            lineWidth: 0.5
                        )
                        .allowsHitTesting(false)
                }
            }
    }
}

extension View {
    @MainActor
    func dsCardStyle(cornerRadius: CGFloat = 10) -> some View {
        modifier(DSCardStyle(cornerRadius: cornerRadius))
    }
}
