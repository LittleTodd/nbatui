import AppKit
import SwiftUI

struct MenuBarLabel: View {
    let model: MenubarModel

    private static let basketballImage = LucideBasketballGlyph.templateNSImage(size: 18)

    var body: some View {
        HStack(spacing: 5) {
            Image(nsImage: Self.basketballImage)
                .accessibilityHidden(true)

            Text(model.tickerText)
                .monospacedDigit()
                .lineLimit(1)
        }
    }
}
