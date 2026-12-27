import AppKit
import SwiftUI

@MainActor
enum SceneAssetCache {
    private static var cache: [String: NSImage] = [:]

    private static let resourceBundle: Bundle? = {
        let bundleName = "NbaTuiMenuBar_NbaTuiMenuBar.bundle"
        let candidates: [URL?] = [
            Bundle.main.resourceURL?.appendingPathComponent(bundleName),
            Bundle.main.bundleURL.appendingPathComponent(bundleName),
            Bundle.main.executableURL?.deletingLastPathComponent().appendingPathComponent(bundleName)
        ]
        for candidate in candidates {
            if let url = candidate, let bundle = Bundle(url: url) {
                return bundle
            }
        }
        if Bundle.main.bundleURL.pathExtension.lowercased() != "app" {
            return Bundle.module
        }
        return nil
    }()

    static func image(named name: String) -> NSImage? {
        if let cached = cache[name] {
            return cached
        }

        let candidates: [URL?] = [
            Bundle.main.resourceURL?.appendingPathComponent("Images/\(name).png"),
            resourceBundle?.url(forResource: name, withExtension: "png", subdirectory: "Images")
        ]

        for candidate in candidates {
            guard let url = candidate, let img = NSImage(contentsOf: url) else {
                continue
            }
            cache[name] = img
            return img
        }
        return nil
    }
}

/// Atmospheric off-day empty court card:
/// - At rest: serene empty perspective court corner with quiet typography ("Off the clock" / "休赛日").
/// - On hover: drops a basketball from above the top edge, bouncing with decaying gravity,
///   contact shadow, squash-and-stretch, and gentle wood-floor rolling friction until it rolls
///   naturally out of the right edge of the card.
struct EmptyCourtOffDayView: View {
    let fontTheme: AppFontTheme
    let language: AppLanguage

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isPopoverVisible) private var isPopoverVisible

    private enum DropPhase: Equatable {
        case idle
        case animating(startDate: Date)
    }

    @State private var phase: DropPhase = .idle
    @State private var hasPlayedForHover: Bool = false

    private var palette: AppPalette { AppPalette(colorScheme: colorScheme) }
    private var typography: AppTypography { AppTypography(theme: fontTheme, language: language) }
    private var l10n: L10n { L10n(language) }

    private let ballDiameter: CGFloat = 24

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)

        GeometryReader { geo in
            ZStack {
                // 1. Base frosted glass card surface
                if colorScheme == .light {
                    shape.fill(.ultraThinMaterial)
                    shape.fill(palette.surfaceFill())
                    shape.fill(palette.lightGlacierSheen())
                } else {
                    shape.fill(palette.surfaceFill())
                }

                // 2. Perspective empty court corner artwork
                if let courtImage = SceneAssetCache.image(
                    named: colorScheme == .dark ? "empty_court_dark" : "empty_court_light"
                ) {
                    Image(nsImage: courtImage)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .opacity(colorScheme == .dark ? 0.92 : 0.88)
                        .allowsHitTesting(false)
                }

                // 3. Quiet editorial copy in right negative space
                HStack {
                    Spacer()
                    offDayTitle
                        .padding(.trailing, 22)
                        .padding(.bottom, 12)
                }
                .allowsHitTesting(false)

                // 4. Hover-triggered physics bouncing basketball rolling off the right edge
                switch phase {
                case .idle:
                    EmptyView()

                case let .animating(startDate):
                    TimelineView(.animation(paused: !isPopoverVisible)) { context in
                        let elapsed = max(0, context.date.timeIntervalSince(startDate))
                        let state = computeBallPhysics(
                            elapsed: elapsed,
                            cardWidth: geo.size.width,
                            cardHeight: geo.size.height
                        )

                        ballWithShadow(
                            x: state.x,
                            y: state.y,
                            floorY: state.floorY,
                            diameter: state.ballDiameter,
                            rotationRadians: state.rotationRadians,
                            squashX: state.squashX,
                            squashY: state.squashY,
                            shadowOpacity: state.shadowOpacity,
                            shadowScaleX: state.shadowScaleX,
                            shadowScaleY: state.shadowScaleY,
                            shadowBlur: state.shadowBlur,
                            opacity: 1.0
                        )
                        .onChange(of: state.isFinished) { _, finished in
                            guard finished else { return }
                            phase = .idle
                        }
                    }
                    .allowsHitTesting(false)
                }
            }
            .clipShape(shape)
            .overlay {
                if colorScheme == .dark {
                    shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
                } else {
                    shape.strokeBorder(palette.lightGlacierRimGradient(), lineWidth: 1)
                }
            }
            .shadow(
                color: palette.cardShadowColor,
                radius: colorScheme == .dark ? 6 : 4,
                x: 0,
                y: colorScheme == .dark ? 2 : 2
            )
        }
        .frame(maxWidth: .infinity)
        .frame(height: 108)
        .contentShape(shape)
        .onHover { hovering in
            if hovering {
                guard !reduceMotion, !hasPlayedForHover else { return }
                hasPlayedForHover = true
                if case .idle = phase {
                    phase = .animating(startDate: Date())
                }
            } else {
                hasPlayedForHover = false
            }
        }
        .onDisappear {
            phase = .idle
            hasPlayedForHover = false
        }
    }

    @ViewBuilder
    private func ballWithShadow(
        x: CGFloat,
        y: CGFloat,
        floorY: CGFloat,
        diameter: CGFloat,
        rotationRadians: Double,
        squashX: CGFloat,
        squashY: CGFloat,
        shadowOpacity: Double,
        shadowScaleX: CGFloat,
        shadowScaleY: CGFloat,
        shadowBlur: CGFloat,
        opacity: Double
    ) -> some View {
        ZStack {
            // Dynamic floor contact shadow
            Ellipse()
                .fill(
                    Color.black.opacity(
                        (colorScheme == .dark ? 0.52 : 0.28)
                            * shadowOpacity
                            * opacity
                    )
                )
                .frame(
                    width: diameter * shadowScaleX,
                    height: diameter * 0.28 * shadowScaleY
                )
                .blur(radius: shadowBlur)
                .position(x: x, y: floorY + diameter * 0.44)

            // Bouncing & rolling basketball sprite
            basketballView(diameter: diameter)
                .rotationEffect(.radians(rotationRadians))
                .scaleEffect(x: squashX, y: squashY, anchor: .bottom)
                .opacity(opacity)
                .position(x: x, y: y)
        }
    }

    @ViewBuilder
    private var offDayTitle: some View {
        if language == .zh {
            Text(l10n.t("Off the clock", "休赛日"))
                .font(typography.ui(size: 15, weight: .semibold))
                .tracking(2.0)
                .foregroundStyle(palette.primaryText.opacity(colorScheme == .dark ? 0.84 : 0.80))
        } else {
            Text(l10n.t("Off the clock", "休赛日"))
                .font(typography.score(size: 17.5, weight: .semibold))
                .tracking(0.9)
                .foregroundStyle(palette.primaryText.opacity(colorScheme == .dark ? 0.86 : 0.82))
        }
    }

    @ViewBuilder
    private func basketballView(diameter: CGFloat) -> some View {
        if let sprite = SceneAssetCache.image(named: "basketball_sprite") {
            Image(nsImage: sprite)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: diameter, height: diameter)
        } else {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 0.95, green: 0.52, blue: 0.22),
                            Color(red: 0.62, green: 0.22, blue: 0.06)
                        ],
                        center: .topLeading,
                        startRadius: 2,
                        endRadius: diameter * 0.7
                    )
                )
                .frame(width: diameter, height: diameter)
        }
    }

    // MARK: - Analytical 2D Gravity + Bounce + Friction Roll-to-Stop Physics

    private struct BallPhysicsState {
        let x: CGFloat
        let y: CGFloat
        let floorY: CGFloat
        let ballDiameter: CGFloat
        let rotationRadians: Double
        let squashX: CGFloat
        let squashY: CGFloat
        let shadowOpacity: Double
        let shadowScaleX: CGFloat
        let shadowScaleY: CGFloat
        let shadowBlur: CGFloat
        let isFinished: Bool
    }

    private func computeBallPhysics(
        elapsed rawT: Double,
        cardWidth: CGFloat,
        cardHeight: CGFloat
    ) -> BallPhysicsState {
        let diameter = ballDiameter
        let radius = diameter / 2
        let floorY = cardHeight * 0.76
        let startX = cardWidth * 0.13
        let startY: CGFloat = -diameter * 0.85

        let gravity: Double = 780.0 // pt/s^2
        let initialDropHeight = Double(floorY - startY)
        let tDrop0 = sqrt(2.0 * initialDropHeight / gravity)
        let vImpact0 = gravity * tDrop0

        // Restitution coefficients for 4 decaying bounces
        let restitutions: [Double] = [0.58, 0.54, 0.48, 0.38]

        var bounceTimes: [(start: Double, duration: Double, vUp: Double)] = []
        var cursor = tDrop0
        var vPrev = vImpact0
        for e in restitutions {
            let vUp = vPrev * e
            let dur = 2.0 * vUp / gravity
            bounceTimes.append((start: cursor, duration: dur, vUp: vUp))
            cursor += dur
            vPrev = vUp
        }
        let rollStartTime = cursor
        let t = max(0, rawT)

        // Compute vertical height above floor & impact squash
        var heightAboveFloor: Double = 0
        var squashX: CGFloat = 1.0
        var squashY: CGFloat = 1.0

        if t < tDrop0 {
            let fallen = 0.5 * gravity * t * t
            heightAboveFloor = max(0, initialDropHeight - fallen)
        } else if t < rollStartTime {
            for (idx, b) in bounceTimes.enumerated() {
                if t >= b.start && t < b.start + b.duration {
                    let localT = t - b.start
                    heightAboveFloor = max(0, b.vUp * localT - 0.5 * gravity * localT * localT)

                    // Subtle squash-and-stretch on impact (first 58ms after touch)
                    let squashWindow = 0.058
                    if localT < squashWindow {
                        let phase = sin((localT / squashWindow) * .pi)
                        let strength = max(0.22, 1.0 - Double(idx) * 0.24) * phase
                        squashX = CGFloat(1.0 + 0.12 * strength)
                        squashY = CGFloat(1.0 - 0.14 * strength)
                    }
                    break
                }
            }
        } else {
            heightAboveFloor = 0
        }

        // Natural wood-floor horizontal kinematics:
        // Steady forward drift during bounces, then gentle rolling friction as the ball
        // glides past the title and rolls cleanly out of the right edge of the card.
        let exitX = Double(cardWidth + diameter * 0.9)
        let airVx = max(105.0, Double(cardWidth) * 0.30)
        let xAtRollStart = Double(startX) + airVx * rollStartTime
        let remainingDX = max(1.0, exitX - xAtRollStart)
        let minExitVx = 48.0
        let maxSafeDecel = max(0.0, (airVx * airVx - minExitVx * minExitVx) / (2.0 * remainingDX))
        let rollDecel = min(18.0, maxSafeDecel)

        let currentX: Double
        if t <= rollStartTime {
            currentX = Double(startX) + airVx * t
        } else {
            let rollT = t - rollStartTime
            currentX = xAtRollStart + airVx * rollT - 0.5 * rollDecel * rollT * rollT
        }

        let distanceTraveled = max(0, currentX - Double(startX))
        let rotationRadians = distanceTraveled / Double(radius)

        let y = floorY - CGFloat(heightAboveFloor)

        // Contact shadow reacts smoothly to height above floor
        let heightFactor = min(1.0, heightAboveFloor / max(1.0, initialDropHeight * 0.75))
        let shadowOpacity = max(0.08, 1.0 - heightFactor * 0.82)
        let shadowScaleX = CGFloat(0.88 + heightFactor * 0.48)
        let shadowScaleY = CGFloat(0.92 + heightFactor * 0.35)
        let shadowBlur = CGFloat(2.2 + heightFactor * 6.5)

        let isFinished = currentX >= exitX

        return BallPhysicsState(
            x: CGFloat(currentX),
            y: y,
            floorY: floorY,
            ballDiameter: diameter,
            rotationRadians: rotationRadians,
            squashX: squashX,
            squashY: squashY,
            shadowOpacity: shadowOpacity,
            shadowScaleX: shadowScaleX,
            shadowScaleY: shadowScaleY,
            shadowBlur: shadowBlur,
            isFinished: isFinished
        )
    }
}
