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

        HStack(spacing: 6) {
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

            if showsStatusColumn {
                Rectangle()
                    .fill(colorScheme == .dark ? Color.white.opacity(0.14) : Color.primary.opacity(0.10))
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
