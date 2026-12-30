// SPDX-License-Identifier: MIT
import SwiftUI

struct MenuBarLabel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 4) {
            Image(nsImage: MenuBarIcon.shared)
            Text(model.menuBarText)
                .font(.system(size: 12.5))
                .monospacedDigit()
        }
    }
}
