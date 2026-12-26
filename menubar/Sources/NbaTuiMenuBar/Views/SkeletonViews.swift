import SwiftUI

// MARK: - Lightweight Shimmer Skeleton Primitives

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
                shape.strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
            } else {
                shape.strokeBorder(palette.lightGlacierRimGradient(), lineWidth: 1)
            }
        }
        .clipShape(shape)
    }
}

/// Applies a single GPU-friendly diagonal shimmer sweep over a skeleton container
/// without wrapping or rebuilding the layout hierarchy.
private struct SkeletonShimmerSweep: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sweepActive: Bool = false

    private var highlightColor: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.16)
            : Color.white.opacity(0.55)
    }

    func body(content: Content) -> some View {
        content
            .overlay {
                if !reduceMotion {
                    GeometryReader { geo in
                        let width = max(geo.size.width, 120)
                        let bandWidth = max(72, width * 0.45)

                        LinearGradient(
                            colors: [.clear, highlightColor, .clear],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        .frame(width: bandWidth, height: geo.size.height * 1.6)
                        .offset(x: sweepActive ? (width + bandWidth) : -bandWidth)
                        .onAppear {
                            sweepActive = false
                            withAnimation(
                                .linear(duration: 1.35)
                                    .repeatForever(autoreverses: false)
                            ) {
                                sweepActive = true
                            }
                        }
                    }
                    .clipped()
                    .allowsHitTesting(false)
                }
            }
    }
}

private extension View {
    func skeletonShimmer() -> some View {
        modifier(SkeletonShimmerSweep())
    }
}

/// A deterministic gray placeholder block that renders immediately on frame 0.
struct SkeletonBlock: View {
    var width: CGFloat? = nil
    var height: CGFloat
    var cornerRadius: CGFloat = 4

    @Environment(\.colorScheme) private var colorScheme

    private var baseColor: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.14)
            : Color(red: 0.08, green: 0.14, blue: 0.24).opacity(0.11)
    }

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(baseColor)
            .frame(width: width, height: height)
    }
}

// MARK: - Games List 2-Column Skeleton Grid (MenuBarPanel)

struct GamesGridSkeletonView: View {
    var cardCount: Int = 6

    private let awayWidths: [CGFloat] = [66, 74, 58, 72, 62, 70]
    private let homeWidths: [CGFloat] = [74, 62, 70, 60, 76, 64]

    private var rowCount: Int {
        max(1, (cardCount + 1) / 2)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SkeletonBlock(width: 64, height: 11, cornerRadius: 4)
                .padding(.horizontal, 4)
                .padding(.top, 4)

            // Non-lazy 2-column grid guarantees immediate frame-0 sizing inside MenuBarExtra(.window)
            VStack(spacing: 8) {
                ForEach(0..<rowCount, id: \.self) { row in
                    let leftIndex = row * 2
                    let rightIndex = leftIndex + 1

                    HStack(spacing: 8) {
                        gameCardSkeleton(
                            awayWidth: awayWidths[leftIndex % awayWidths.count],
                            homeWidth: homeWidths[leftIndex % homeWidths.count]
                        )

                        if rightIndex < cardCount {
                            gameCardSkeleton(
                                awayWidth: awayWidths[rightIndex % awayWidths.count],
                                homeWidth: homeWidths[rightIndex % homeWidths.count]
                            )
                        } else {
                            Color.clear
                                .frame(maxWidth: .infinity)
                                .frame(height: 56)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func gameCardSkeleton(
        awayWidth: CGFloat,
        homeWidth: CGFloat
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        return HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 4) {
                    Color.clear
                        .frame(width: 9, height: 10)
                    SkeletonBlock(width: awayWidth, height: 11, cornerRadius: 4)
                }

                HStack(spacing: 4) {
                    SkeletonBlock(width: 7, height: 7, cornerRadius: 3.5)
                        .frame(width: 9, alignment: .center)
                    SkeletonBlock(width: homeWidth, height: 11, cornerRadius: 4)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(width: 1, height: 30)

            SkeletonBlock(width: 36, height: 11, cornerRadius: 4)
                .frame(minWidth: 44, alignment: .trailing)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .frame(height: 56)
        .background(SkeletonCardChrome(cornerRadius: 11))
        .skeletonShimmer()
        .clipShape(shape)
    }
}

// MARK: - Scheduled Matchup Preview Skeleton (GameDetailView)

struct ScheduledPreviewSkeletonCard: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return VStack(alignment: .leading, spacing: 10) {
            SkeletonBlock(width: 86, height: 11, cornerRadius: 4)

            teamStandingSkeletonRow(nameWidth: 112, subWidth: 86)
            Divider().opacity(0.45)
            teamStandingSkeletonRow(nameWidth: 124, subWidth: 78)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SkeletonCardChrome(cornerRadius: 12))
        .skeletonShimmer()
        .clipShape(shape)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func teamStandingSkeletonRow(
        nameWidth: CGFloat,
        subWidth: CGFloat
    ) -> some View {
        HStack(spacing: 8) {
            SkeletonBlock(width: 22, height: 22, cornerRadius: 11)

            VStack(alignment: .leading, spacing: 5) {
                SkeletonBlock(width: nameWidth, height: 11, cornerRadius: 4)
                SkeletonBlock(width: subWidth, height: 9, cornerRadius: 3)
            }

            Spacer()
        }
    }
}

// MARK: - Live / Final Box Score Skeleton (GameDetailView)

struct BoxScoreSkeletonView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            quarterScoresSkeleton
            teamStatsSkeleton
            playerStatsSkeleton
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var quarterScoresSkeleton: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return VStack(alignment: .leading, spacing: 8) {
            SkeletonBlock(width: 96, height: 11, cornerRadius: 4)

            HStack(spacing: 4) {
                SkeletonBlock(width: 34, height: 9, cornerRadius: 3)
                    .frame(width: 56, alignment: .leading)
                ForEach(0..<4, id: \.self) { _ in
                    SkeletonBlock(width: 18, height: 9, cornerRadius: 3)
                        .frame(maxWidth: .infinity)
                }
                SkeletonBlock(width: 18, height: 9, cornerRadius: 3)
                    .frame(width: 30, alignment: .trailing)
            }

            ForEach(0..<2, id: \.self) { _ in
                HStack(spacing: 4) {
                    HStack(spacing: 5) {
                        SkeletonBlock(width: 15, height: 15, cornerRadius: 7.5)
                        SkeletonBlock(width: 28, height: 10, cornerRadius: 3)
                    }
                    .frame(width: 56, alignment: .leading)

                    ForEach(0..<4, id: \.self) { _ in
                        SkeletonBlock(width: 20, height: 10, cornerRadius: 3)
                            .frame(maxWidth: .infinity)
                    }

                    SkeletonBlock(width: 24, height: 11, cornerRadius: 3)
                        .frame(width: 30, alignment: .trailing)
                }
            }

            Divider().opacity(0.35)

            SkeletonBlock(height: 36, cornerRadius: 6)
        }
        .padding(12)
        .background(SkeletonCardChrome(cornerRadius: 12))
        .skeletonShimmer()
        .clipShape(shape)
    }

    private var teamStatsSkeleton: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 5) {
                    SkeletonBlock(width: 15, height: 15, cornerRadius: 7.5)
                    SkeletonBlock(width: 26, height: 10, cornerRadius: 3)
                }
                Spacer()
                SkeletonBlock(width: 64, height: 11, cornerRadius: 4)
                Spacer()
                HStack(spacing: 5) {
                    SkeletonBlock(width: 26, height: 10, cornerRadius: 3)
                    SkeletonBlock(width: 15, height: 15, cornerRadius: 7.5)
                }
            }

            ForEach(0..<4, id: \.self) { _ in
                VStack(spacing: 5) {
                    HStack {
                        SkeletonBlock(width: 28, height: 9, cornerRadius: 3)
                        Spacer()
                        SkeletonBlock(width: 32, height: 9, cornerRadius: 3)
                        Spacer()
                        SkeletonBlock(width: 28, height: 9, cornerRadius: 3)
                    }
                    SkeletonBlock(height: 4, cornerRadius: 2)
                }
            }
        }
        .padding(12)
        .background(SkeletonCardChrome(cornerRadius: 12))
        .skeletonShimmer()
        .clipShape(shape)
    }

    private var playerStatsSkeleton: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let nameWidths: [CGFloat] = [92, 108, 84, 102, 88]

        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                SkeletonBlock(height: 24, cornerRadius: 7)
                SkeletonBlock(height: 24, cornerRadius: 7)
            }

            ForEach(0..<nameWidths.count, id: \.self) { idx in
                HStack(spacing: 4) {
                    SkeletonBlock(width: nameWidths[idx], height: 10, cornerRadius: 3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(0..<4, id: \.self) { _ in
                        SkeletonBlock(width: 18, height: 10, cornerRadius: 3)
                            .frame(width: 26, alignment: .trailing)
                    }
                }
            }
        }
        .padding(12)
        .background(SkeletonCardChrome(cornerRadius: 12))
        .skeletonShimmer()
        .clipShape(shape)
    }
}

// MARK: - Team Hub Skeletons

struct TeamHubOverviewSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            formSkeleton
            gamelogSkeleton
            TeamHubRanksSkeleton()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var formSkeleton: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return VStack(alignment: .leading, spacing: 8) {
            SkeletonBlock(width: 78, height: 11, cornerRadius: 4)
            HStack(spacing: 5) {
                ForEach(0..<10, id: \.self) { _ in
                    SkeletonBlock(width: 16, height: 16, cornerRadius: 8)
                }
                Spacer()
            }
        }
        .padding(12)
        .background(SkeletonCardChrome(cornerRadius: 12))
        .skeletonShimmer()
        .clipShape(shape)
    }

    private var gamelogSkeleton: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return VStack(alignment: .leading, spacing: 8) {
            SkeletonBlock(width: 64, height: 11, cornerRadius: 4)
            ForEach(0..<6, id: \.self) { _ in
                HStack(spacing: 8) {
                    SkeletonBlock(width: 40, height: 10, cornerRadius: 3)
                    SkeletonBlock(width: 72, height: 10, cornerRadius: 3)
                    Spacer()
                    SkeletonBlock(width: 42, height: 10, cornerRadius: 3)
                    SkeletonBlock(width: 18, height: 14, cornerRadius: 7)
                    SkeletonBlock(width: 64, height: 9, cornerRadius: 3)
                }
            }
        }
        .padding(12)
        .background(SkeletonCardChrome(cornerRadius: 12))
        .skeletonShimmer()
        .clipShape(shape)
    }
}

struct TeamHubRanksSkeleton: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return VStack(alignment: .leading, spacing: 8) {
            SkeletonBlock(width: 78, height: 11, cornerRadius: 4)
            ForEach(0..<4, id: \.self) { _ in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        SkeletonBlock(width: 36, height: 9, cornerRadius: 3)
                        Spacer()
                        SkeletonBlock(width: 28, height: 9, cornerRadius: 3)
                    }
                    SkeletonBlock(height: 5, cornerRadius: 2.5)
                }
            }
        }
        .padding(12)
        .background(SkeletonCardChrome(cornerRadius: 12))
        .skeletonShimmer()
        .clipShape(shape)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct TeamHubRosterSkeleton: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let nameWidths: [CGFloat] = [92, 108, 84, 102, 88, 96, 80, 110]
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                SkeletonBlock(width: 18, height: 9, cornerRadius: 3)
                SkeletonBlock(width: 48, height: 9, cornerRadius: 3)
                Spacer()
                ForEach(0..<5, id: \.self) { _ in
                    SkeletonBlock(width: 22, height: 9, cornerRadius: 3)
                }
            }
            ForEach(0..<nameWidths.count, id: \.self) { idx in
                HStack(spacing: 6) {
                    SkeletonBlock(width: 16, height: 10, cornerRadius: 3)
                    SkeletonBlock(width: nameWidths[idx], height: 10, cornerRadius: 3)
                    Spacer()
                    ForEach(0..<5, id: \.self) { _ in
                        SkeletonBlock(width: 22, height: 10, cornerRadius: 3)
                    }
                }
            }
            SkeletonBlock(width: 180, height: 9, cornerRadius: 3)
        }
        .padding(12)
        .background(SkeletonCardChrome(cornerRadius: 12))
        .skeletonShimmer()
        .clipShape(shape)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct TeamHubFranchiseSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            infoGridSkeleton
            chipsSkeleton(titleWidth: 58, chipCount: 5)
            chipsSkeleton(titleWidth: 92, chipCount: 4)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var infoGridSkeleton: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return VStack(alignment: .leading, spacing: 8) {
            SkeletonBlock(width: 64, height: 11, cornerRadius: 4)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(0..<6, id: \.self) { _ in
                    VStack(alignment: .leading, spacing: 5) {
                        SkeletonBlock(width: 42, height: 8, cornerRadius: 3)
                        SkeletonBlock(width: 96, height: 11, cornerRadius: 3)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(12)
        .background(SkeletonCardChrome(cornerRadius: 12))
        .skeletonShimmer()
        .clipShape(shape)
    }

    private func chipsSkeleton(titleWidth: CGFloat, chipCount: Int) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return VStack(alignment: .leading, spacing: 8) {
            SkeletonBlock(width: titleWidth, height: 11, cornerRadius: 4)
            HStack(spacing: 6) {
                ForEach(0..<chipCount, id: \.self) { idx in
                    SkeletonBlock(width: idx.isMultiple(of: 2) ? 54 : 68, height: 20, cornerRadius: 10)
                }
                Spacer()
            }
        }
        .padding(12)
        .background(SkeletonCardChrome(cornerRadius: 12))
        .skeletonShimmer()
        .clipShape(shape)
    }
}
