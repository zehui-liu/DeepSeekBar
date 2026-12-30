// SPDX-License-Identifier: MIT
import AppKit
import SwiftUI

/// App glyph: DeepSeek blue rounded square with the white whale mark.
struct AppGlyph: View {
    var size: CGFloat = 15

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.29, style: .continuous)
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
            WhaleShape()
                .fill(.white)
                .padding(size * 0.17)
        }
        .frame(width: size, height: size)
    }
}

/// Template-free NSImage of the glyph for the menu bar status item.
enum MenuBarIcon {
    static let shared: NSImage = {
        let side: CGFloat = 17
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            let background = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 4.5, yRadius: 4.5)
            NSColor(srgbRed: 0x4d / 255, green: 0x6b / 255, blue: 0xfe / 255, alpha: 1).setFill()
            background.fill()
            let whaleRect = rect.insetBy(dx: 2.3, dy: 2.3)
            let path = WhaleLogo.path(in: whaleRect)
            if let context = NSGraphicsContext.current?.cgContext {
                context.addPath(path.cgPath)
                context.setFillColor(NSColor.white.cgColor)
                context.fillPath()
            }
            return true
        }
        image.isTemplate = false
        return image
    }()
}
