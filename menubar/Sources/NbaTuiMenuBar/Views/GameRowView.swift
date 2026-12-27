import AppKit
import SwiftUI

struct GameRowView: View {
    let game: Game
    let favoriteTricode: String
    var isPinned: Bool = false
    var isCompact: Bool = false
    var fontTheme: AppFontTheme = .broadcast
    var language: AppLanguage = .en
    var halftimeTickerText: String? = nil
    var onTogglePin: (() -> Void)? = nil
    var onSelect: (() -> Void)? = nil

    private var typography: AppTypography { AppTypography(theme: fontTheme, language: language) }
    private var l10n: L10n { L10n(language) }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false
    @State private var hoverPoint: CGPoint? = nil
    @State private var cardSize: CGSize = .zero
    @State private var isLivePulsing: Bool = false
    @State private var isTapped: Bool = false
    @State private var awayScoreFlashing: Bool = false
    @State private var homeScoreFlashing: Bool = false
    @State private var awayScoreDeltaEvent: ScoreDeltaEvent? = nil
    @State private var homeScoreDeltaEvent: ScoreDeltaEvent? = nil
    @State private var scoreDeltaCounter: Int = 0
    @State private var pinPressScale: CGFloat = 1.0
    @State private var pinTiltDegrees: Double = 0
    @State private var pinRippleProgress: CGFloat = 0
    @State private var pinRippleOpacity: Double = 0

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
        game.isLive || game.isScheduled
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

    private var isHalftime: Bool {
        GameTimeFormatter.isHalftime(for: game)
    }

    private var normalizedHover: (x: CGFloat, y: CGFloat)? {
        guard let pt = hoverPoint, cardSize.width > 1, cardSize.height > 1 else { return nil }
        let nx = min(1, max(0, pt.x / cardSize.width))
        let ny = min(1, max(0, pt.y / cardSize.height))
        return (nx, ny)
    }

    private var tiltDegreesX: Double {
        guard !reduceMotion, let norm = normalizedHover else { return 0 }
        return Double((0.5 - norm.y) * 3.6) // subtle ±1.8°
    }

    private var tiltDegreesY: Double {
        guard !reduceMotion, let norm = normalizedHover else { return 0 }
        return Double((norm.x - 0.5) * 4.4) // subtle ±2.2°
    }

    var body: some View {
        let cardShape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        let awayLeading = game.isLive && game.awayTeam.score > game.homeTeam.score
        let homeLeading = game.isLive && game.homeTeam.score > game.awayTeam.score
        let activeHalftimeText: String? = (isHalftime && !(halftimeTickerText?.isEmpty ?? true)) ? halftimeTickerText : nil
        let finalOvertimeTag: String? = {
            guard let extra = finalExtraLabel, !extra.isEmpty else { return nil }
            return extra
        }()

        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: finalOvertimeTag != nil ? 5 : 6) {
                VStack(alignment: .leading, spacing: isCompact ? 3 : 4) {
                    teamLine(
                        team: game.awayTeam,
                        isHome: false,
                        isEmphasized: !game.isFinal || awayWon,
                        isWinningScore: awayWon || awayLeading,
                        score: (game.isScheduled || finalOvertimeTag != nil) ? nil : game.awayTeam.score
                    )
                    teamLine(
                        team: game.homeTeam,
                        isHome: true,
                        isEmphasized: !game.isFinal || homeWon,
                        isWinningScore: homeWon || homeLeading,
                        score: (game.isScheduled || finalOvertimeTag != nil) ? nil : game.homeTeam.score
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if let overtimeTag = finalOvertimeTag {
                    Text(overtimeTag)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(colorScheme == .dark ? Color.primary.opacity(0.72) : Color.secondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)

                    Rectangle()
                        .fill(colorScheme == .dark ? Color.white.opacity(0.16) : palette.primaryText.opacity(0.12))
                        .frame(width: 1, height: isCompact ? 26 : 30)

                    VStack(alignment: .trailing, spacing: isCompact ? 3 : 4) {
                        scoreView(
                            score: game.awayTeam.score,
                            isHome: false,
                            isEmphasized: !game.isFinal || awayWon,
                            isWinningScore: awayWon || awayLeading
                        )
                        scoreView(
                            score: game.homeTeam.score,
                            isHome: true,
                            isEmphasized: !game.isFinal || homeWon,
                            isWinningScore: homeWon || homeLeading
                        )
                    }
                } else if showsStatusColumn {
                    Rectangle()
                        .fill(colorScheme == .dark ? Color.white.opacity(0.16) : palette.primaryText.opacity(0.12))
                        .frame(width: 1, height: isCompact ? 26 : 30)

                    statusColumn
                }
            }
            .frame(maxWidth: .infinity, minHeight: isCompact ? 38 : 40, alignment: .center)
            .padding(.horizontal, 10)
            .padding(.top, isCompact ? 6 : 8)
            .padding(.bottom, activeHalftimeText != nil ? 4 : (isCompact ? 6 : 8))

            if let tickerText = activeHalftimeText {
                Rectangle()
                    .fill(colorScheme == .dark ? Color.white.opacity(0.10) : palette.primaryText.opacity(0.08))
                    .frame(height: 0.5)
                    .padding(.horizontal, 8)

                HalftimeMarqueeBar(
                    text: tickerText,
                    isPaused: isHovered || reduceMotion,
                    colorScheme: colorScheme
                )
                .padding(.horizontal, 6)
                .padding(.vertical, 3.5)
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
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
                    } else if game.isScheduled {
                        TipOffSpotlightOverlay(
                            game: game,
                            accentColor: colorScheme == .dark ? prismColor : palette.cobaltAccent,
                            colorScheme: colorScheme,
                            reduceMotion: reduceMotion
                        )
                        .allowsHitTesting(false)
                    }
                }
                .overlay {
                    // Cursor-tracking Liquid Glass specular highlight
                    if !reduceMotion, let norm = normalizedHover {
                        RadialGradient(
                            colors: [
                                Color.white.opacity(colorScheme == .dark ? 0.15 : 0.34),
                                (colorScheme == .dark ? prismColor : palette.cobaltAccent)
                                    .opacity(colorScheme == .dark ? 0.10 : 0.06),
                                .clear
                            ],
                            center: UnitPoint(x: norm.x, y: norm.y),
                            startRadius: 2,
                            endRadius: max(cardSize.width * 0.58, 72)
                        )
                        .allowsHitTesting(false)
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
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.65), value: prismTeamTricode)
        .overlay {
            // Subtle cursor-tracking specular rim refraction
            if !reduceMotion, let norm = normalizedHover {
                cardShape
                    .strokeBorder(
                        RadialGradient(
                            colors: [
                                Color.white.opacity(colorScheme == .dark ? 0.55 : 0.92),
                                .clear
                            ],
                            center: UnitPoint(x: norm.x, y: norm.y),
                            startRadius: 2,
                            endRadius: max(cardSize.width * 0.45, 56)
                        ),
                        lineWidth: 1.0
                    )
                    .allowsHitTesting(false)
            }
        }
        .overlay {
            // Expanding rim pulse ripple when pinning the card
            if !reduceMotion, pinRippleOpacity > 0.001 {
                let maxSpan = max(cardSize.width, 180) * 1.15
                let outerRadius = max(14, pinRippleProgress * maxSpan + 10)
                let innerRadius = max(0, outerRadius - 42)
                let rippleAccent = colorScheme == .dark ? prismColor : palette.cobaltAccent

                cardShape
                    .strokeBorder(
                        RadialGradient(
                            colors: [
                                .clear,
                                rippleAccent.opacity(0.92),
                                Color.white.opacity(colorScheme == .dark ? 0.80 : 0.95),
                                .clear
                            ],
                            center: UnitPoint(x: 0.94, y: 0.14),
                            startRadius: innerRadius,
                            endRadius: outerRadius
                        ),
                        lineWidth: 1.8
                    )
                    .opacity(pinRippleOpacity)
                    .allowsHitTesting(false)
            }
        }
        .scaleEffect(isTapped ? 0.985 : 1.0)
        .rotation3DEffect(.degrees(tiltDegreesX), axis: (x: 1, y: 0, z: 0), perspective: 0.65)
        .rotation3DEffect(.degrees(tiltDegreesY), axis: (x: 0, y: 1, z: 0), perspective: 0.65)
        .animation(reduceMotion ? nil : .interactiveSpring(response: 0.24, dampingFraction: 0.82), value: hoverPoint)
        .onGeometryChange(for: CGSize.self) { proxy in
            proxy.size
        } action: { newSize in
            if abs(newSize.width - cardSize.width) > 0.5 || abs(newSize.height - cardSize.height) > 0.5 {
                cardSize = newSize
            }
        }
        .contentShape(cardShape)
        .onContinuousHover { phase in
            switch phase {
            case let .active(location):
                hoverPoint = location
                if !isHovered {
                    if reduceMotion {
                        isHovered = true
                    } else {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                            isHovered = true
                        }
                    }
                }
            case .ended:
                if reduceMotion {
                    hoverPoint = nil
                    isHovered = false
                } else {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                        hoverPoint = nil
                        isHovered = false
                    }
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
            let delta = newValue - oldValue
            if (1...6).contains(delta) {
                scoreDeltaCounter &+= 1
                awayScoreDeltaEvent = ScoreDeltaEvent(id: scoreDeltaCounter, delta: delta)
            }
        }
        .onChange(of: game.homeTeam.score) { oldValue, newValue in
            guard game.isLive, newValue > oldValue, !reduceMotion else { return }
            triggerScoreFlash(isHome: true)
            let delta = newValue - oldValue
            if (1...6).contains(delta) {
                scoreDeltaCounter &+= 1
                homeScoreDeltaEvent = ScoreDeltaEvent(id: scoreDeltaCounter, delta: delta)
            }
        }
        .onChange(of: isPinned) { _, pinned in
            guard pinned, !reduceMotion else { return }
            triggerPinRipple()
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
        if !team.teamTricode.isEmpty {
            return team.teamTricode
        }
        return language == .zh ? "待定" : "TBD"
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
                scoreView(
                    score: score,
                    isHome: isHome,
                    isEmphasized: isEmphasized,
                    isWinningScore: isWinningScore
                )
            }
        }
    }

    private func scoreView(
        score: Int,
        isHome: Bool,
        isEmphasized: Bool,
        isWinningScore: Bool
    ) -> some View {
        let isFlashing = isHome ? homeScoreFlashing : awayScoreFlashing
        let resolvedScoreColor: Color = {
            if isFlashing { return .orange }
            if isWinningScore { return palette.winningScoreColor }
            return isEmphasized ? palette.standardScoreColor : palette.secondaryText
        }()

        return Text("\(score)")
            .font(typography.score(size: 13.5, weight: .bold))
            .monospacedDigit()
            .contentTransition(.numericText())
            .foregroundStyle(resolvedScoreColor)
            .scaleEffect(isFlashing ? 1.12 : 1.0)
            .frame(minWidth: 26, alignment: .trailing)
            .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.84), value: score)
            .overlay(alignment: .topTrailing) {
                FloatingScoreDeltaBadge(
                    event: isHome ? homeScoreDeltaEvent : awayScoreDeltaEvent,
                    fontSize: 9.5,
                    riseDistance: 12
                )
                .offset(x: 2, y: -9)
            }
    }

    private func triggerPinPressAnimation(willPin: Bool) {
        guard !reduceMotion else { return }
        withAnimation(.spring(response: 0.12, dampingFraction: 0.72)) {
            pinPressScale = 0.78
            pinTiltDegrees = willPin ? -22 : 14
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(75))
            withAnimation(.spring(response: 0.24, dampingFraction: 0.56)) {
                pinPressScale = willPin ? 1.18 : 1.06
                pinTiltDegrees = 0
            }
            try? await Task.sleep(for: .milliseconds(130))
            withAnimation(.spring(response: 0.24, dampingFraction: 0.78)) {
                pinPressScale = 1.0
            }
        }
    }

    private func triggerPinRipple() {
        pinRippleProgress = 0
        pinRippleOpacity = 0.95
        withAnimation(.easeOut(duration: 0.38)) {
            pinRippleProgress = 1.0
            pinRippleOpacity = 0.0
        }
    }

    @ViewBuilder
    private var pinButton: some View {
        if let onTogglePin {
            Button {
                triggerPinPressAnimation(willPin: !isPinned)
                onTogglePin()
            } label: {
                Image(systemName: isPinned ? "pin.fill" : "pin")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(isPinned ? Color.accentColor : Color.secondary.opacity(0.9))
                    .scaleEffect(pinPressScale)
                    .rotationEffect(.degrees(pinTiltDegrees))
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
            TimelineView(.periodic(from: .now, by: 30)) { context in
                let isImminent = GameTimeFormatter.isWithinTipOffWindow(for: game, windowSeconds: 300, now: context.date)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(GameTimeFormatter.formattedScheduledTime(for: game))
                        .font(.system(size: 11, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(colorScheme == .dark ? Color.primary.opacity(0.88) : Color.primary.opacity(0.75))
                        .lineLimit(1)

                    if let countdown = GameTimeFormatter.tipOffCountdown(for: game, now: context.date) {
                        HStack(spacing: 3) {
                            if isImminent {
                                Circle()
                                    .fill(Color.orange)
                                    .frame(width: 4, height: 4)
                            }
                            Text(countdown)
                                .font(.system(size: 9.5, weight: isImminent ? .bold : .medium))
                                .monospacedDigit()
                                .foregroundStyle(.orange)
                                .lineLimit(1)
                        }
                    }
                }
                .frame(minWidth: 44, alignment: .trailing)
            }
        }
    }
}

// MARK: - Pre-Game 5-Min Tip-Off Spotlight Overlay

private struct TipOffSpotlightOverlay: View {
    let game: Game
    let accentColor: Color
    let colorScheme: ColorScheme
    let reduceMotion: Bool

    @Environment(\.isPopoverVisible) private var isPopoverVisible

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            if GameTimeFormatter.isWithinTipOffWindow(for: game, windowSeconds: 300, now: context.date) {
                ZStack {
                    // Subtle geometric court lines (center circle & half-court seam)
                    Canvas { ctx, size in
                        let lineColor = (isDark ? Color.white : accentColor).opacity(isDark ? 0.08 : 0.07)
                        var midLine = Path()
                        midLine.move(to: CGPoint(x: size.width * 0.56, y: 0))
                        midLine.addLine(to: CGPoint(x: size.width * 0.56, y: size.height))
                        ctx.stroke(midLine, with: .color(lineColor), lineWidth: 0.75)

                        let circleRadius = min(size.height * 0.34, 18)
                        let circleRect = CGRect(
                            x: size.width * 0.56 - circleRadius,
                            y: size.height * 0.5 - circleRadius,
                            width: circleRadius * 2,
                            height: circleRadius * 2
                        )
                        ctx.stroke(Path(ellipseIn: circleRect), with: .color(lineColor), lineWidth: 0.75)
                    }

                    // Diagonal arena spotlight sweep
                    if reduceMotion || !isPopoverVisible {
                        LinearGradient(
                            colors: [
                                .clear,
                                Color.orange.opacity(isDark ? 0.10 : 0.08),
                                .clear
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    } else {
                        TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { animContext in
                            GeometryReader { geo in
                                let cycle = 3.8
                                let phase = animContext.date.timeIntervalSinceReferenceDate
                                    .truncatingRemainder(dividingBy: cycle) / cycle
                                let beamWidth = max(54, geo.size.width * 0.42)
                                let travel = geo.size.width + beamWidth * 2
                                let xPos = -beamWidth + CGFloat(phase) * travel

                                LinearGradient(
                                    colors: [
                                        .clear,
                                        (isDark ? Color.white : Color.orange).opacity(isDark ? 0.14 : 0.10),
                                        Color.orange.opacity(isDark ? 0.12 : 0.08),
                                        .clear
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                                .frame(width: beamWidth, height: geo.size.height * 2.2)
                                .rotationEffect(.degrees(18))
                                .position(x: xPos, y: geo.size.height * 0.5)
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Halftime Top 3 Performers Marquee

private struct HalftimeMarqueeBar: View {
    let text: String
    let isPaused: Bool
    let colorScheme: ColorScheme

    @Environment(\.isPopoverVisible) private var isPopoverVisible
    @State private var originDate: Date = Date()
    @State private var pausedDuration: TimeInterval = 0
    @State private var pausedAt: Date? = nil

    private let gap: CGFloat = 32
    private let speed: CGFloat = 28 // pt/s

    private var effectivelyPaused: Bool {
        isPaused || !isPopoverVisible
    }

    private var textColor: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.76)
            : Color(red: 0.12, green: 0.18, blue: 0.28).opacity(0.82)
    }

    var body: some View {
        // Render inside Canvas so the marquee has zero SwiftUI child layout width
        // and can never expand the parent card beyond its grid column.
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: effectivelyPaused)) { context in
            let activeDate = pausedAt ?? context.date
            let elapsed = max(0, activeDate.timeIntervalSince(originDate) - pausedDuration)
            marqueeCanvas(scrollOffset: CGFloat(elapsed) * speed)
        }
        .onAppear {
            if effectivelyPaused && pausedAt == nil {
                pausedAt = Date()
            }
        }
        .onChange(of: effectivelyPaused) { _, nowPaused in
            let now = Date()
            if nowPaused {
                if pausedAt == nil {
                    pausedAt = now
                }
            } else if let startedPause = pausedAt {
                pausedDuration += max(0, now.timeIntervalSince(startedPause))
                pausedAt = nil
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity)
        .frame(height: 13)
        .clipped()
        .mask {
            HStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 8)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 8)
            }
        }
        .onChange(of: text) { _, _ in
            let now = Date()
            originDate = now
            pausedDuration = 0
            pausedAt = effectivelyPaused ? now : nil
        }
    }

    private func marqueeCanvas(scrollOffset: CGFloat) -> some View {
        Canvas { gfx, size in
            guard size.width > 1, size.height > 1 else { return }

            let styled = Text(text)
                .font(.system(size: 9.5, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(textColor)
            let resolved = gfx.resolve(styled)
            let textWidth = resolved.measure(
                in: CGSize(width: CGFloat.greatestFiniteMagnitude, height: size.height)
            ).width
            let midY = size.height / 2

            if textWidth > size.width - 4 {
                let cycleLength = max(1, textWidth + gap)
                let xOffset = scrollOffset.truncatingRemainder(dividingBy: cycleLength)
                gfx.draw(resolved, at: CGPoint(x: -xOffset, y: midY), anchor: .leading)
                gfx.draw(resolved, at: CGPoint(x: -xOffset + cycleLength, y: midY), anchor: .leading)
            } else {
                gfx.draw(resolved, at: CGPoint(x: 0, y: midY), anchor: .leading)
            }
        }
    }
}

// MARK: - Live Score Floating Delta Badge

struct ScoreDeltaEvent: Equatable {
    let id: Int
    let delta: Int
}

struct FloatingScoreDeltaBadge: View {
    let event: ScoreDeltaEvent?
    var fontSize: CGFloat = 9.5
    var riseDistance: CGFloat = 12

    @State private var displayedDelta: Int? = nil
    @State private var progress: CGFloat = 0
    @State private var opacity: Double = 0
    @State private var animationTask: Task<Void, Never>? = nil

    var body: some View {
        Group {
            if let delta = displayedDelta {
                Text("+\(delta)")
                    .font(.system(size: fontSize, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Color.orange)
                    .shadow(color: Color.black.opacity(0.35), radius: 2, x: 0, y: 1)
                    .fixedSize()
                    .scaleEffect(0.82 + 0.18 * min(1.0, progress * 2.2))
                    .offset(y: -riseDistance * progress)
                    .opacity(opacity)
            }
        }
        .allowsHitTesting(false)
        .onChange(of: event) { _, newEvent in
            animationTask?.cancel()
            guard let newEvent else { return }
            displayedDelta = newEvent.delta
            progress = 0
            opacity = 0
            withAnimation(.spring(response: 0.24, dampingFraction: 0.72)) {
                progress = 0.45
                opacity = 1.0
            }
            animationTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(260))
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.58)) {
                    progress = 1.0
                    opacity = 0.0
                }
                try? await Task.sleep(for: .milliseconds(600))
                guard !Task.isCancelled else { return }
                displayedDelta = nil
            }
        }
        .onDisappear {
            animationTask?.cancel()
            animationTask = nil
        }
    }
}
