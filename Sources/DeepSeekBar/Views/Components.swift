// SPDX-License-Identifier: MIT
import SwiftUI

// MARK: - Popover layout

enum PopoverLayout {
    /// Shared minimum height for the usage and settings cards so switching views keeps
    /// the popover window the same size; content may grow beyond it at large text sizes.
    static let cardHeight: CGFloat = 568
}

// MARK: - Press feedback

/// Immediate press feedback (scale + opacity, 100ms ease-out), used by plain controls.
struct PressFeedbackButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.97
    var pressedOpacity: CGFloat = 0.8

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .opacity(configuration.isPressed ? pressedOpacity : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

// MARK: - Segmented control

struct SegmentedOption<Value: Hashable>: Identifiable {
    let value: Value
    let title: String
    var id: Value { value }
}

private struct SegmentWidthKey: PreferenceKey {
    static let defaultValue: [Int: CGFloat] = [:]
    static func reduce(value: inout [Int: CGFloat], nextValue: () -> [Int: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

/// Custom segmented control matching the HTML mockup.
/// The thumb is a single view that slides between measured option frames
/// (critically damped spring); label weight stays constant so the control
/// does not change width when the selection moves.
struct DSSegmented<Value: Hashable>: View {
    let options: [SegmentedOption<Value>]
    @Binding var selection: Value
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var compact = false
    /// When true, options share the available width equally (full-width control).
    var stretch = false
    @State private var widths: [Int: CGFloat] = [:]

    private var selectedIndex: Int {
        options.firstIndex { $0.value == selection } ?? 0
    }

    var body: some View {
        let index = selectedIndex
        let measured = widths
        let thumbX = (0..<index).reduce(CGFloat(0)) { $0 + (measured[$1] ?? 0) }
        let thumbWidth = measured[index] ?? 0

        HStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.element.id) { pair in
                let option = pair.element
                let optionIndex = pair.offset
                SegmentButton(
                    title: option.title,
                    compact: compact,
                    stretch: stretch,
                    selected: option.value == selection
                ) {
                    guard selection != option.value else { return }
                    selection = option.value
                }
                .background(
                    GeometryReader { geometry in
                        Color.clear.preference(
                            key: SegmentWidthKey.self,
                            value: [optionIndex: geometry.size.width]
                        )
                    }
                )
            }
        }
        .background(alignment: .leading) {
            GeometryReader { geometry in
                RoundedRectangle(cornerRadius: compact ? 5 : 6, style: .continuous)
                    .fill(Color.dsSegmentThumb)
                    .shadow(color: .black.opacity(0.12), radius: 1, y: 0.5)
                    .frame(width: thumbWidth, height: geometry.size.height)
                    .offset(x: thumbX)
                    .opacity(thumbWidth > 0 ? 1 : 0)
                    .animation(Motion.springSnappy(reduceMotion: reduceMotion), value: selection)
            }
        }
        .padding(compact ? 1.5 : 2)
        .background(Color.dsSegmentTrack, in: RoundedRectangle(cornerRadius: compact ? 7 : 8, style: .continuous))
        .onPreferenceChange(SegmentWidthKey.self) { newValue in
            if widths != newValue {
                widths = newValue
            }
        }
    }
}

private struct SegmentButton: View {
    let title: String
    let compact: Bool
    var stretch = false
    let selected: Bool
    let action: () -> Void
    @State private var hovered = false

    private var label: some View {
        let text = Text(title)
            .font(.ds(compact ? 12 : 13, weight: .medium))
            .foregroundStyle(selected || hovered ? Color.primary : Color.dsTextSecondary)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .padding(.horizontal, compact ? 9 : 16)
            .padding(.vertical, compact ? 3.5 : 5)
        // Fixed-size unless stretching: an unconstrained `frame(maxWidth:)` wrapper
        // makes the label compressible, which truncated 今日/本月 to "…" when the
        // row also contained the period note.
        return Group {
            if stretch {
                text.frame(maxWidth: .infinity)
            } else {
                text.fixedSize(horizontal: true, vertical: false)
            }
        }
    }

    var body: some View {
        Button(action: action) {
            label.contentShape(Rectangle())
        }
        .buttonStyle(PressFeedbackButtonStyle(scale: 0.96, pressedOpacity: 0.85))
        .onHover { hovered = $0 }
        .animation(Motion.hover, value: hovered)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Icon button (refresh)

struct IconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        IconButtonBody(configuration: configuration)
    }

    private struct IconButtonBody: View {
        let configuration: Configuration
        @State private var hovered = false

        var body: some View {
            configuration.label
                .frame(width: 26, height: 26)
                .foregroundStyle(hovered ? Color.primary : Color.dsTextSecondary)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(configuration.isPressed ? Color.dsHairlineStrong : (hovered ? Color.dsSurface : Color.clear))
                )
                .contentShape(Rectangle())
                .scaleEffect(configuration.isPressed ? 0.92 : 1)
                .opacity(configuration.isPressed ? 0.75 : 1)
                .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
                .animation(Motion.hover, value: hovered)
                .onHover { hovered = $0 }
        }
    }
}

// MARK: - Secondary button

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        SecondaryButtonBody(configuration: configuration)
    }

    private struct SecondaryButtonBody: View {
        let configuration: Configuration
        @State private var hovered = false

        var body: some View {
            configuration.label
                .font(.ds(12.5, weight: .medium))
                .foregroundStyle(Color.primary)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(
                    hovered ? Color.dsSurface : Color.dsCard,
                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(Color.dsHairlineStrong, lineWidth: 0.5)
                )
                .scaleEffect(configuration.isPressed ? 0.97 : 1)
                .opacity(configuration.isPressed ? 0.8 : 1)
                .contentShape(Rectangle())
                .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
                .animation(Motion.hover, value: hovered)
                .onHover { hovered = $0 }
        }
    }
}
