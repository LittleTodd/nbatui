import AppKit
import SwiftUI

struct MenuBarLabel: View {
    let model: MenubarModel

    var body: some View {
        let ticker = model.tickerText
        let icon = LucideBasketballGlyph.templateNSImage(
            size: 18,
            fillProgress: model.iconFillProgress
        )

        HStack(spacing: ticker == nil ? 0 : 5) {
            Image(nsImage: icon)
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
