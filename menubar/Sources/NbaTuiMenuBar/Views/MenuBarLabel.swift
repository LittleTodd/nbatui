import AppKit
import SwiftUI

struct MenuBarLabel: View {
    let model: MenubarModel

    private static let basketballImage = LucideBasketballGlyph.templateNSImage(size: 18)

    var body: some View {
        let ticker = model.tickerText
        HStack(spacing: ticker == nil ? 0 : 5) {
            Image(nsImage: Self.basketballImage)
                .accessibilityHidden(true)

            if let ticker {
                Text(ticker)
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ticker ?? "NBA Scores")
    }
}
