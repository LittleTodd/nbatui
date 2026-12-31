import SwiftUI

struct LivePulseDot: View {
    let size: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isPopoverVisible) private var isPopoverVisible
    @State private var isPulsing = false

    var body: some View {
        Circle()
            .fill(Color.red)
            .frame(width: size, height: size)
            .opacity(isPulsing ? 0.35 : 1.0)
            .task(id: !reduceMotion && isPopoverVisible) {
                if !reduceMotion && isPopoverVisible {
                    withAnimation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true)) {
                        isPulsing = true
                    }
                } else {
                    withAnimation(nil) { isPulsing = false }
                }
            }
            .onDisappear {
                withAnimation(nil) { isPulsing = false }
            }
            .accessibilityHidden(true)
    }
}
