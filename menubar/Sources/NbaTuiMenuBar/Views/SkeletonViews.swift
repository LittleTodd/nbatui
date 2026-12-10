import SwiftUI

// MARK: - Synchronized Shimmer Skeleton Primitives

private struct SkeletonCardChrome: View {
    let cornerRadius: CGFloat
    @Environment(\.colorScheme) private var colorScheme

    private var palette: AppPalette { AppPalette(colorScheme: colorScheme) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        ZStack {
            if colorScheme == .light {
                shape.fill(.ultraThinMaterial)
                shape.fill(palette.surfaceFill())
                shape.fill(palette.lightGlacierSheen())
            } else {
                shape.fill(palette.surfaceFill())
            }
        }
        .overlay {
            if colorScheme == .dark {
                shape.strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
            } else {
                shape.strokeBorder(palette.lightGlacierRimGradient(), lineWidth: 1)
            }
        }
        .clipShape(shape)
    }
}

/// A soft gray placeholder block that participates in a synchronized diagonal shimmer sweep.
struct SkeletonBlock: View {
    var width: CGFloat? = nil
    var height: CGFloat
    var cornerRadius: CGFloat = 4
    var phase: CGFloat = 0

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var baseColor: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.10)
            : Color(red: 0.08, green: 0.14, blue: 0.24).opacity(0.09)
    }

    private var highlightColor: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.22)
            : Color.white.opacity(0.68)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        shape
            .fill(baseColor)
            .overlay {
                if !reduceMotion {
                    GeometryReader { geo in
                        let w = max(geo.size.width, 24)
                        let bandWidth = max(36, w * 0.65)
                        let travel = w + bandWidth * 2
                        let xOffset = -bandWidth + phase * travel

                        LinearGradient(
                            colors: [.clear, highlightColor, .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: bandWidth)
                        .offset(x: xOffset)
                    }
                    .clipped()
                }
            }
            .clipShape(shape)
            .frame(width: width, height: height)
    }
}

/// Drives a smooth, synchronized shimmer phase (0...1) for all child skeleton blocks.
private struct SkeletonShimmerContainer<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewBuilder let content: (CGFloat) -> Content

    private let cycleDuration: Double = 1.45

    var body: some View {
        if reduceMotion {
            content(0)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                let phase = CGFloat(t.truncatingRemainder(dividingBy: cycleDuration) / cycleDuration)
                content(phase)
            }
        }
    }
}

// MARK: - Games List 2-Column Skeleton Grid (MenuBarPanel)

struct GamesGridSkeletonView: View {
    var cardCount: Int = 6

    private let columns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    private let awayWidths: [CGFloat] = [66, 74, 58, 72, 62, 70]
    private let homeWidths: [CGFloat] = [74, 62, 70, 60, 76, 64]

    var body: some View {
        SkeletonShimmerContainer { phase in
            VStack(alignment: .leading, spacing: 6) {
                SkeletonBlock(width: 64, height: 11, cornerRadius: 4, phase: phase)
                    .padding(.horizontal, 4)
                    .padding(.top, 4)

                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(0..<cardCount, id: \.self) { index in
                        gameCardSkeleton(
                            awayWidth: awayWidths[index % awayWidths.count],
                            homeWidth: homeWidths[index % homeWidths.count],
                            phase: phase
                        )
                    }
                }
            }
            .padding(.bottom, 2)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func gameCardSkeleton(
        awayWidth: CGFloat,
        homeWidth: CGFloat,
        phase: CGFloat
    ) -> some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 4) {
                    Color.clear
                        .frame(width: 9, height: 10)
                    SkeletonBlock(width: awayWidth, height: 11, cornerRadius: 4, phase: phase)
                }

                HStack(spacing: 4) {
                    SkeletonBlock(width: 7, height: 7, cornerRadius: 3.5, phase: phase)
                        .frame(width: 9, alignment: .center)
                    SkeletonBlock(width: homeWidth, height: 11, cornerRadius: 4, phase: phase)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(width: 1, height: 30)

            SkeletonBlock(width: 36, height: 11, cornerRadius: 4, phase: phase)
                .frame(minWidth: 44, alignment: .trailing)
        }
        .frame(maxWidth: .infinity, minHeight: 40, alignment: .center)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(SkeletonCardChrome(cornerRadius: 11))
    }
}

// MARK: - Scheduled Matchup Preview Skeleton (GameDetailView)

struct ScheduledPreviewSkeletonCard: View {
    var body: some View {
        SkeletonShimmerContainer { phase in
            VStack(alignment: .leading, spacing: 10) {
                SkeletonBlock(width: 86, height: 11, cornerRadius: 4, phase: phase)

                teamStandingSkeletonRow(nameWidth: 112, subWidth: 86, phase: phase)
                Divider().opacity(0.45)
                teamStandingSkeletonRow(nameWidth: 124, subWidth: 78, phase: phase)
            }
            .padding(12)
            .background(SkeletonCardChrome(cornerRadius: 12))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func teamStandingSkeletonRow(
        nameWidth: CGFloat,
        subWidth: CGFloat,
        phase: CGFloat
    ) -> some View {
        HStack(spacing: 8) {
            SkeletonBlock(width: 22, height: 22, cornerRadius: 11, phase: phase)

            VStack(alignment: .leading, spacing: 5) {
                SkeletonBlock(width: nameWidth, height: 11, cornerRadius: 4, phase: phase)
                SkeletonBlock(width: subWidth, height: 9, cornerRadius: 3, phase: phase)
            }

            Spacer()
        }
    }
}

// MARK: - Live / Final Box Score Skeleton (GameDetailView)

struct BoxScoreSkeletonView: View {
    var body: some View {
        SkeletonShimmerContainer { phase in
            VStack(alignment: .leading, spacing: 10) {
                quarterScoresSkeleton(phase: phase)
                teamStatsSkeleton(phase: phase)
                playerStatsSkeleton(phase: phase)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func quarterScoresSkeleton(phase: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SkeletonBlock(width: 96, height: 11, cornerRadius: 4, phase: phase)

            // Column headers
            HStack(spacing: 4) {
                SkeletonBlock(width: 34, height: 9, cornerRadius: 3, phase: phase)
                    .frame(width: 56, alignment: .leading)
                ForEach(0..<4, id: \.self) { _ in
                    SkeletonBlock(width: 18, height: 9, cornerRadius: 3, phase: phase)
                        .frame(maxWidth: .infinity)
                }
                SkeletonBlock(width: 18, height: 9, cornerRadius: 3, phase: phase)
                    .frame(width: 30, alignment: .trailing)
            }

            ForEach(0..<2, id: \.self) { _ in
                HStack(spacing: 4) {
                    HStack(spacing: 5) {
                        SkeletonBlock(width: 15, height: 15, cornerRadius: 7.5, phase: phase)
                        SkeletonBlock(width: 28, height: 10, cornerRadius: 3, phase: phase)
                    }
                    .frame(width: 56, alignment: .leading)

                    ForEach(0..<4, id: \.self) { _ in
                        SkeletonBlock(width: 20, height: 10, cornerRadius: 3, phase: phase)
                            .frame(maxWidth: .infinity)
                    }

                    SkeletonBlock(width: 24, height: 11, cornerRadius: 3, phase: phase)
                        .frame(width: 30, alignment: .trailing)
                }
            }

            Divider().opacity(0.35)

            // Momentum wave area placeholder
            SkeletonBlock(height: 36, cornerRadius: 6, phase: phase)
        }
        .padding(12)
        .background(SkeletonCardChrome(cornerRadius: 12))
    }

    private func teamStatsSkeleton(phase: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 5) {
                    SkeletonBlock(width: 15, height: 15, cornerRadius: 7.5, phase: phase)
                    SkeletonBlock(width: 26, height: 10, cornerRadius: 3, phase: phase)
                }
                Spacer()
                SkeletonBlock(width: 64, height: 11, cornerRadius: 4, phase: phase)
                Spacer()
                HStack(spacing: 5) {
                    SkeletonBlock(width: 26, height: 10, cornerRadius: 3, phase: phase)
                    SkeletonBlock(width: 15, height: 15, cornerRadius: 7.5, phase: phase)
                }
            }

            ForEach(0..<4, id: \.self) { _ in
                VStack(spacing: 5) {
                    HStack {
                        SkeletonBlock(width: 28, height: 9, cornerRadius: 3, phase: phase)
                        Spacer()
                        SkeletonBlock(width: 32, height: 9, cornerRadius: 3, phase: phase)
                        Spacer()
                        SkeletonBlock(width: 28, height: 9, cornerRadius: 3, phase: phase)
                    }
                    SkeletonBlock(height: 4, cornerRadius: 2, phase: phase)
                }
            }
        }
        .padding(12)
        .background(SkeletonCardChrome(cornerRadius: 12))
    }

    private func playerStatsSkeleton(phase: CGFloat) -> some View {
        let nameWidths: [CGFloat] = [92, 108, 84, 102, 88]

        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                SkeletonBlock(height: 24, cornerRadius: 7, phase: phase)
                SkeletonBlock(height: 24, cornerRadius: 7, phase: phase)
            }

            ForEach(0..<nameWidths.count, id: \.self) { idx in
                HStack(spacing: 4) {
                    SkeletonBlock(width: nameWidths[idx], height: 10, cornerRadius: 3, phase: phase)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(0..<4, id: \.self) { _ in
                        SkeletonBlock(width: 18, height: 10, cornerRadius: 3, phase: phase)
                            .frame(width: 26, alignment: .trailing)
                    }
                }
            }
        }
        .padding(12)
        .background(SkeletonCardChrome(cornerRadius: 12))
    }
}
