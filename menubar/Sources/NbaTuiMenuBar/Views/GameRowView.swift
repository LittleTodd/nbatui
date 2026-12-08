import AppKit
import SwiftUI

struct GameRowView: View {
    let game: Game
    let favoriteTricode: String
    var isPinned: Bool = false
    var isCompact: Bool = false
    var fontTheme: AppFontTheme = .broadcast
    var language: AppLanguage = .en
    var onTogglePin: (() -> Void)? = nil
    var onSelect: (() -> Void)? = nil

    private var typography: AppTypography { AppTypography(theme: fontTheme, language: language) }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false
    @State private var isLivePulsing: Bool = false
    @State private var isTapped: Bool = false
    @State private var awayScoreFlashing: Bool = false
    @State private var homeScoreFlashing: Bool = false

    private var awayWon: Bool {
        game.isFinal && game.awayTeam.score > game.homeTeam.score
    }

    private var homeWon: Bool {
        game.isFinal && game.homeTeam.score > game.awayTeam.score
    }

    private var hasStatusBadge: Bool {
        if game.isScheduled || game.isLive {
            return true
        }
        return MenubarModel.finalStatusText(for: game).caseInsensitiveCompare("Final") != .orderedSame
    }

    private var showsPinButton: Bool {
        onTogglePin != nil && (isPinned || isHovered)
    }

    private var borderColor: Color {
        if isPinned {
            return Color.accentColor.opacity(isHovered ? 0.80 : 0.60)
        }
        if game.isLive {
            return Color.red.opacity(isHovered ? 0.48 : 0.32)
        }
        if colorScheme == .dark {
            return Color.white.opacity(isHovered ? 0.22 : 0.12)
        }
        return Color.primary.opacity(isHovered ? 0.18 : 0.08)
    }

    private var borderWidth: CGFloat {
        isPinned ? 1.5 : 1
    }

    private var cardSurfaceColor: Color {
        if colorScheme == .dark {
            return Color.black.opacity(isHovered ? 0.44 : 0.34)
        }
        return Color.white.opacity(isHovered ? 0.36 : 0.24)
    }

    private var lightGlassRimGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color.white.opacity(isHovered ? 0.80 : 0.62),
                Color.white.opacity(isHovered ? 0.28 : 0.16),
                Color.primary.opacity(isHovered ? 0.16 : 0.10)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    private var homeAmbientColor: Color {
        guard let team = NBATeams.team(forTricode: game.homeTeam.teamTricode) else {
            return .clear
        }
        if colorScheme == .dark,
           let primary = RGBColorComponents(hex: team.primaryHex),
           primary.relativeLuminance < 0.035,
           let secondary = RGBColorComponents(hex: team.secondaryHex) {
            return secondary.swiftUIColor
        }
        return team.primaryColor
    }

    var body: some View {
        let cardShape = RoundedRectangle(cornerRadius: 11, style: .continuous)

        VStack(alignment: .leading, spacing: isCompact ? 4 : 5) {
            if hasStatusBadge {
                HStack(spacing: 4) {
                    statusBadge
                    Spacer(minLength: 4)
                    if showsPinButton {
                        pinButton
                            .transition(.opacity)
                    }
                }
            }

            HStack(spacing: 4) {
                VStack(alignment: .leading, spacing: isCompact ? 3 : 4) {
                    teamLine(
                        team: game.awayTeam,
                        isHome: false,
                        isEmphasized: !game.isFinal || awayWon,
                        score: game.isScheduled ? nil : game.awayTeam.score
                    )
                    teamLine(
                        team: game.homeTeam,
                        isHome: true,
                        isEmphasized: !game.isFinal || homeWon,
                        score: game.isScheduled ? nil : game.homeTeam.score
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if !hasStatusBadge && showsPinButton {
                    pinButton
                        .transition(.opacity)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .padding(.horizontal, 10)
        .padding(.vertical, isCompact ? 6 : 8)
        .background(
            ZStack {
                if colorScheme == .light {
                    cardShape
                        .fill(.ultraThinMaterial)
                }
                cardShape
                    .fill(cardSurfaceColor)
                if colorScheme == .light {
                    cardShape
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(isHovered ? 0.34 : 0.24),
                                    Color.white.opacity(0.02)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                }
            }
                .overlay {
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.0),
                            .init(color: .clear, location: 0.22),
                            .init(
                                color: homeAmbientColor.opacity(
                                    colorScheme == .dark
                                        ? (isHovered ? 0.22 : 0.16)
                                        : (isHovered ? 0.14 : 0.10)
                                ),
                                location: 1.0
                            )
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .allowsHitTesting(false)
                }
                .overlay {
                    if let homeLogo = TeamLogoCache.image(forTricode: game.homeTeam.teamTricode) {
                        let logoSize: CGFloat = isCompact ? 116 : 128
                        let luminance = TeamLogoCache.averageLuminance(forTricode: game.homeTeam.teamTricode)
                        let isDarkLogoInDarkMode = colorScheme == .dark && luminance < 0.24
                        let darkBrightnessBoost: Double = isDarkLogoInDarkMode
                            ? min(0.34, (0.24 - luminance) * 1.7)
                            : 0.0
                        let darkBaseOpacity: Double = isDarkLogoInDarkMode ? 0.24 : 0.14
                        let darkHoverOpacity: Double = isDarkLogoInDarkMode ? 0.34 : 0.23

                        Image(nsImage: homeLogo)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: logoSize, height: logoSize)
                            .brightness(darkBrightnessBoost)
                            .saturation(isDarkLogoInDarkMode ? 1.25 : 1.0)
                            .scaleEffect(isHovered ? 1.12 : 1.0)
                            .rotationEffect(.degrees(isHovered ? -11 : -14))
                            .blur(radius: isHovered ? 0 : 0.7)
                            .opacity(
                                colorScheme == .dark
                                    ? (isHovered ? darkHoverOpacity : darkBaseOpacity)
                                    : (isHovered ? 0.17 : 0.11)
                            )
                            .offset(x: isHovered ? 12 : 16, y: isHovered ? 2 : 4)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                            .mask(
                                LinearGradient(
                                    stops: [
                                        .init(color: .clear, location: 0.0),
                                        .init(color: .clear, location: 0.22),
                                        .init(color: .black.opacity(0.75), location: 0.58),
                                        .init(color: .black, location: 1.0)
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .allowsHitTesting(false)
                    }
                }
                .overlay {
                    if game.isLive {
                        cardShape
                            .fill(Color.red.opacity(colorScheme == .dark ? 0.08 : 0.06))
                    }
                }
                .clipShape(cardShape)
        )
        .overlay {
            if colorScheme == .light && !isPinned && !game.isLive {
                cardShape
                    .strokeBorder(lightGlassRimGradient, lineWidth: 1)
            } else {
                cardShape
                    .strokeBorder(borderColor, lineWidth: borderWidth)
            }
        }
        .scaleEffect(isTapped ? 0.985 : 1.0)
        .contentShape(cardShape)
        .onHover { hovering in
            if reduceMotion {
                isHovered = hovering
            } else {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                    isHovered = hovering
                }
            }
        }
        .onTapGesture {
            if !reduceMotion {
                withAnimation(.spring(response: 0.16, dampingFraction: 0.7)) {
                    isTapped = true
                }
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(90))
                    withAnimation(.spring(response: 0.22, dampingFraction: 0.8)) {
                        isTapped = false
                    }
                }
            }
            onSelect?()
        }
        .onChange(of: game.awayTeam.score) { oldValue, newValue in
            guard game.isLive, newValue > oldValue, !reduceMotion else { return }
            triggerScoreFlash(isHome: false)
        }
        .onChange(of: game.homeTeam.score) { oldValue, newValue in
            guard game.isLive, newValue > oldValue, !reduceMotion else { return }
            triggerScoreFlash(isHome: true)
        }
    }

    private func triggerScoreFlash(isHome: Bool) {
        withAnimation(.spring(response: 0.22, dampingFraction: 0.72)) {
            if isHome {
                homeScoreFlashing = true
            } else {
                awayScoreFlashing = true
            }
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(480))
            withAnimation(.easeOut(duration: 0.28)) {
                if isHome {
                    homeScoreFlashing = false
                } else {
                    awayScoreFlashing = false
                }
            }
        }
    }

    private func isFavoriteTeam(_ team: GameTeam) -> Bool {
        !favoriteTricode.isEmpty
            && team.teamTricode.caseInsensitiveCompare(favoriteTricode) == .orderedSame
    }

    private func displayName(for team: GameTeam) -> String {
        if !team.teamName.isEmpty {
            return team.teamName
        }
        if !team.teamCity.isEmpty {
            return team.teamCity
        }
        return team.teamTricode
    }

    private func teamLine(
        team: GameTeam,
        isHome: Bool,
        isEmphasized: Bool,
        score: Int?
    ) -> some View {
        HStack(spacing: 4) {
            Text(isHome ? "@" : "")
                .font(.caption2)
                .foregroundStyle(colorScheme == .dark ? Color.secondary.opacity(0.90) : Color.primary.opacity(0.45))
                .frame(width: 9, alignment: .center)

            Text(displayName(for: team))
                .font(typography.teamName(size: 12.5, weight: isEmphasized ? .semibold : .medium))
                .foregroundStyle(isEmphasized ? .primary : .secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)

            if isFavoriteTeam(team) {
                Image(systemName: "star.fill")
                    .font(.system(size: 8.5))
                    .foregroundStyle(.yellow)
            }

            Spacer(minLength: 4)

            if let score {
                let isFlashing = isHome ? homeScoreFlashing : awayScoreFlashing
                Text("\(score)")
                    .font(typography.score(size: 13.5, weight: .bold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(isFlashing ? Color.orange : (isEmphasized ? Color.primary : Color.secondary))
                    .scaleEffect(isFlashing ? 1.12 : 1.0)
                    .frame(minWidth: 26, alignment: .trailing)
                    .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.84), value: score)
            }
        }
    }

    @ViewBuilder
    private var pinButton: some View {
        if let onTogglePin {
            Button(action: onTogglePin) {
                Image(systemName: isPinned ? "pin.fill" : "pin")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(isPinned ? Color.accentColor : Color.secondary.opacity(0.85))
                    .frame(width: 16, height: 16, alignment: .center)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(isPinned ? "Unpin from menu bar" : "Pin to menu bar")
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        if game.isScheduled {
            HStack(spacing: 5) {
                Text(GameTimeFormatter.formattedScheduledTime(for: game))
                    .font(.system(size: 10.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(colorScheme == .dark ? Color.primary.opacity(0.88) : Color.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(colorScheme == .dark ? Color.black.opacity(0.42) : Color.primary.opacity(0.06))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(colorScheme == .dark ? Color.white.opacity(0.12) : .clear, lineWidth: 0.75)
                            )
                    )

                if let countdown = GameTimeFormatter.tipOffCountdown(for: game) {
                    Text(countdown)
                        .font(.system(size: 10.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.orange)
                        .lineLimit(1)
                }
            }
        } else if game.isLive {
            HStack(spacing: 4) {
                Circle()
                    .fill(Color.red)
                    .frame(width: 5, height: 5)
                    .opacity(isLivePulsing ? 0.35 : 1.0)
                    .onAppear {
                        withAnimation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true)) {
                            isLivePulsing = true
                        }
                    }
                    .onDisappear {
                        isLivePulsing = false
                    }
                Text(MenubarModel.liveStatusText(for: game))
                    .font(.system(size: 10.5, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.red.opacity(colorScheme == .dark ? 0.22 : 0.12))
            )
        } else {
            let finalText = MenubarModel.finalStatusText(for: game)
            if finalText.caseInsensitiveCompare("Final") != .orderedSame {
                Text(finalText)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(colorScheme == .dark ? Color.primary.opacity(0.88) : Color.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(colorScheme == .dark ? Color.black.opacity(0.42) : Color.primary.opacity(0.06))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(colorScheme == .dark ? Color.white.opacity(0.12) : .clear, lineWidth: 0.75)
                            )
                    )
            }
        }
    }
}
