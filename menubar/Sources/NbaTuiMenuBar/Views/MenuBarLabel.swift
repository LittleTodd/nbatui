import SwiftUI

struct MenuBarLabel: View {
    let model: MenubarModel

    var body: some View {
        Text(model.tickerText)
            .monospacedDigit()
            .lineLimit(1)
    }
}
