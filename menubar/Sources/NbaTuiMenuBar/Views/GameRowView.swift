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

    private var livePeriodAndClock: (period: String, clock: String?) {
        let clock = game.gameClock.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawStatus = game.gameStatusText.trimmingCharacters(in: .whitespacesAndNewlines)

        if rawStatus.localizedCaseInsensitiveContains("half") {
            return ("HALF", nil)
        }

        if game.period > 0 {
            let periodLabel: String
            if game.period <= 4 {
                periodLabel = "Q\(game.period)"
            } else if game.period == 5 {
                periodLabel = "OT"
            } else {
                periodLabel = "OT\(game.period - 4)"
            }

            let isZeroOrEmpty = clock.isEmpty || clock == "0:00" || clock == "00:00"
            if isZeroOrEmpty {
                if rawStatus.localizedCaseInsensitiveContains("end") {
                    return ("END", periodLabel)
                }
                return (periodLabel, nil)
            }
            return (periodLabel, clock)
        }

        return (rawStatus.isEmpty ? "LIVE" : rawStatus, nil)
    }

    private var finalExtraLabel: String? {
        guard game.isFinal else { return nil }
        if game.period > 4 {
            let otCount = game.period - 4
            return otCount == 1 ? "OT" : "\(otCount)OT"
        }
        let raw = MenubarModel.finalStatusText(for: game)
        guard raw.caseInsensitiveCompare("Final") != .orderedSame else {
            return nil
        }
        return raw.replacingOccurrences(of: "Final/", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "Final", with: "", options: .caseInsensitive)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var showsStatusColumn: Bool {
        game.isLive || game.isScheduled || finalExtraLabel != nil
    }

    private var showsPinButton: Bool {
        onTogglePin != nil && (isPinned || isHovered)
    }

    private var palette: AppPalette { AppPalette(colorScheme: colorScheme) }

    /// The team whose signature color drives the Dark Mode Prism Glass card tint.
    private var prismTeamTricode: String {
        if game.isFinal {
            if awayWon { return game.awayTeam.teamTricode }
            return game.homeTeam.teamTricode
        }
        if game.isLive {
            if game.awayTeam.score > game.homeTeam.score {
                return game.awayTeam.teamTricode
            }
            return game.homeTeam.teamTricode
        }
        if !favoriteTricode.isEmpty,
           game.awayTeam.teamTricode.caseInsensitiveCompare(favoriteTricode) == .orderedSame {
            return game.awayTeam.teamTricode
        }
        return game.homeTeam.teamTricode
    }

    private var prismColor: Color {
        AppPalette.prismTintColor(forTricode: prismTeamTricode)
    }

    private var borderWidth: CGFloat {
        isPinned ? 1.5 : 1.0
    }

    private var darkPrismBorderGradient: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: Color.white.opacity(isHovered ? 0.52 : 0.36), location: 0.0),
                .init(color: prismColor.opacity(isHovered ? 0.92 : 0.72), location: 0.32),
                .init(color: prismColor.opacity(isHovered ? 0.65 : 0.45), location: 1.0)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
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
        let awayLeading = game.isLive && game.awayTeam.score > game.homeTeam.score
        let homeLeading = game.isLive && game.homeTeam.score > game.awayTeam.score

        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: isCompact ? 3 : 4) {
                teamLine(
                    team: game.awayTeam,
                    isHome: false,
                    isEmphasized: !game.isFinal || awayWon,
                    isWinningScore: awayWon || awayLeading,
                    score: game.isScheduled ? nil : game.awayTeam.score
                )
                teamLine(
                    team: game.homeTeam,
                    isHome: true,
                    isEmphasized: !game.isFinal || homeWon,
                    isWinningScore: homeWon || homeLeading,
                    score: game.isScheduled ? nil : game.homeTeam.score
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if showsStatusColumn {
                Rectangle()
                    .fill(colorScheme == .dark ? Color.white.opacity(0.16) : palette.primaryText.opacity(0.12))
                    .frame(width: 1, height: isCompact ? 26 : 30)

                statusColumn
            }
        }
        .frame(maxWidth: .infinity, minHeight: isCompact ? 38 : 40, alignment: .center)
        .padding(.horizontal, 10)
        .padding(.vertical, isCompact ? 6 : 8)
        .overlay(alignment: .topTrailing) {
            if showsPinButton {
                pinButton
                    .padding(.top, 4)
                    .padding(.trailing, 4)
                    .transition(.opacity)
            }
        }
        .background(
            ZStack {
                if colorScheme == .light {
                    cardShape
                        .fill(.ultraThinMaterial)
                    cardShape
                        .fill(palette.surfaceFill(isHovered: isHovered))
                    cardShape
                        .fill(palette.lightGlacierSheen(isHovered: isHovered))
                } else {
                    cardShape
                        .fill(palette.surfaceFill(isHovered: isHovered))
                    // Team-Tinted Prism Glass translucent wash
                    cardShape
                        .fill(
                            LinearGradient(
                                stops: [
                                    .init(color: prismColor.opacity(isHovered ? 0.36 : 0.27), location: 0.0),
                                    .init(color: prismColor.opacity(isHovered ? 0.20 : 0.14), location: 0.52),
                                    .init(color: prismColor.opacity(isHovered ? 0.30 : 0.22), location: 1.0)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    // Subtle top glass specular reflection
                    cardShape
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(isHovered ? 0.14 : 0.09),
                                    Color.white.opacity(0.0)
                                ],
                                startPoint: .top,
                                endPoint: .center
                            )
                        )
                }
            }
                .overlay {
                    if colorScheme == .light {
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: .clear, location: 0.35),
                                .init(
                                    color: homeAmbientColor.opacity(isHovered ? 0.10 : 0.06),
                                    location: 1.0
                                )
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .allowsHitTesting(false)
                    }
                }
                .overlay {
                    if let homeLogo = TeamLogoCache.image(forTricode: game.homeTeam.teamTricode) {
                        let logoSize: CGFloat = isCompact ? 116 : 128
                        let luminance = TeamLogoCache.averageLuminance(forTricode: game.homeTeam.teamTricode)
                        let isDarkLogoInDarkMode = colorScheme == .dark && luminance < 0.24
                        let darkBrightnessBoost: Double = isDarkLogoInDarkMode
                            ? min(0.34, (0.24 - luminance) * 1.7)
                            : 0.0
                        let darkBaseOpacity: Double = isDarkLogoInDarkMode ? 0.22 : 0.14
                        let darkHoverOpacity: Double = isDarkLogoInDarkMode ? 0.32 : 0.22

                        Image(nsImage: homeLogo)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: logoSize, height: logoSize)
                            .brightness(darkBrightnessBoost)
                            .saturation(colorScheme == .dark ? (isDarkLogoInDarkMode ? 1.15 : 0.85) : 1.18)
                            .scaleEffect(isHovered ? 1.12 : 1.0)
                            .rotationEffect(.degrees(isHovered ? -11 : -14))
                            .blur(radius: isHovered ? 0 : 0.5)
                            .opacity(
                                colorScheme == .dark
                                    ? (isHovered ? darkHoverOpacity : darkBaseOpacity)
                                    : (isHovered ? 0.21 : 0.15)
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
                            .fill(palette.liveAccent.opacity(colorScheme == .dark ? 0.10 : 0.05))
                    }
                }
                .clipShape(cardShape)
        )
        .overlay {
            if isPinned {
                cardShape
                    .strokeBorder(
                        (colorScheme == .dark ? prismColor : palette.cobaltAccent).opacity(isHovered ? 0.90 : 0.72),
                        lineWidth: 1.5
                    )
            } else if game.isLive {
                cardShape
                    .strokeBorder(
                        palette.liveAccent.opacity(isHovered ? 0.65 : 0.45),
                        lineWidth: 1.15
                    )
            } else if colorScheme == .dark {
                cardShape
                    .strokeBorder(darkPrismBorderGradient, lineWidth: 1.0)
            } else {
                cardShape
                    .strokeBorder(palette.lightGlacierRimGradient(isHovered: isHovered), lineWidth: 1.0)
            }
        }
        .shadow(
            color: colorScheme == .dark
                ? prismColor.opacity(isHovered ? 0.30 : 0.16)
                : palette.cardShadowColor,
            radius: colorScheme == .dark ? (isHovered ? 8 : 5) : (isHovered ? 6 : 4),
            x: 0,
            y: colorScheme == .dark ? 0 : 2
        )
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
        isWinningScore: Bool,
        score: Int?
    ) -> some View {
        HStack(spacing: 4) {
            Text(isHome ? "@" : "")
                .font(.caption2)
                .foregroundStyle(palette.tertiaryText)
                .frame(width: 9, alignment: .center)

            Text(displayName(for: team))
                .font(typography.teamName(size: 12.5, weight: isEmphasized ? .semibold : .medium))
                .foregroundStyle(isEmphasized ? palette.primaryText : palette.secondaryText)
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
                let resolvedScoreColor: Color = {
                    if isFlashing { return .orange }
                    if isWinningScore { return palette.winningScoreColor }
                    return isEmphasized ? palette.standardScoreColor : palette.secondaryText
                }()

                Text("\(score)")
                    .font(typography.score(size: 13.5, weight: .bold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(resolvedScoreColor)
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
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(isPinned ? Color.accentColor : Color.secondary.opacity(0.9))
                    .frame(width: 18, height: 18, alignment: .center)
                    .background(
                        Circle()
                            .fill(
                                colorScheme == .dark
                                    ? Color.black.opacity(0.55)
                                    : Color.white.opacity(0.82)
                            )
                            .overlay(
                                Circle()
                                    .strokeBorder(
                                        colorScheme == .dark
                                            ? Color.white.opacity(0.14)
                                            : Color.primary.opacity(0.10),
                                        lineWidth: 0.75
                                    )
                            )
                    )
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(isPinned ? "Unpin from menu bar" : "Pin to menu bar")
        }
    }

    @ViewBuilder
    private var statusColumn: some View {
        if game.isLive {
            let info = livePeriodAndClock
            VStack(spacing: 2) {
                HStack(spacing: 3) {
                    Circle()
                        .fill(Color.red)
                        .frame(width: 4.5, height: 4.5)
                        .opacity(isLivePulsing ? 0.35 : 1.0)
                        .onAppear {
                            withAnimation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true)) {
                                isLivePulsing = true
                            }
                        }
                        .onDisappear {
                            isLivePulsing = false
                        }

                    Text(info.period)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color.red.opacity(colorScheme == .dark ? 0.95 : 0.85))
                        .lineLimit(1)
                }

                if let clock = info.clock {
                    Text(clock)
                        .font(.system(size: 10, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(colorScheme == .dark ? Color.primary.opacity(0.80) : Color.secondary)
                        .lineLimit(1)
                }
            }
            .frame(minWidth: 34, alignment: .center)
        } else if game.isScheduled {
            VStack(alignment: .trailing, spacing: 2) {
                Text(GameTimeFormatter.formattedScheduledTime(for: game))
                    .font(.system(size: 11, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(colorScheme == .dark ? Color.primary.opacity(0.88) : Color.primary.opacity(0.75))
                    .lineLimit(1)

                if let countdown = GameTimeFormatter.tipOffCountdown(for: game) {
                    Text(countdown)
                        .font(.system(size: 9.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.orange)
                        .lineLimit(1)
                }
            }
            .frame(minWidth: 44, alignment: .trailing)
        } else if let extra = finalExtraLabel, !extra.isEmpty {
            Text(extra)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(colorScheme == .dark ? Color.primary.opacity(0.72) : Color.secondary)
                .lineLimit(1)
                .frame(minWidth: 24, alignment: .center)
        }
    }
}
