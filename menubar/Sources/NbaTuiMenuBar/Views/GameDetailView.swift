import AppKit
import SwiftUI

struct GameDetailView: View {
    private enum TeamTab: Hashable {
        case away
        case home
    }

    @Bindable var model: MenubarModel
    let game: Game

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var teamTabNamespace
    @State private var selectedTeamTab: TeamTab = .away
    @State private var statBarsRevealed: Bool = false
    @State private var clashPulseStrength: Double = 0
    @State private var awayScoreDeltaEvent: ScoreDeltaEvent? = nil
    @State private var homeScoreDeltaEvent: ScoreDeltaEvent? = nil
    @State private var scoreDeltaCounter: Int = 0
    private var l10n: L10n { L10n(model.appLanguage) }
    private var typography: AppTypography { AppTypography(theme: model.fontTheme, language: model.appLanguage) }
    private var palette: AppPalette { AppPalette(colorScheme: colorScheme) }

    private var awayWon: Bool {
        displayGame.isFinal && awayScore > homeScore
    }

    private var homeWon: Bool {
        displayGame.isFinal && homeScore > awayScore
    }

    private var awayScore: Int {
        model.detailBoxScore?.awayTeam.score ?? game.awayTeam.score
    }

    private var homeScore: Int {
        model.detailBoxScore?.homeTeam.score ?? game.homeTeam.score
    }

    private var displayGame: Game {
        guard let box = model.detailBoxScore else {
            return game
        }
        return Game(
            gameId: game.gameId,
            gameStatus: box.gameStatus,
            gameStatusText: box.gameStatusText.isEmpty ? game.gameStatusText : box.gameStatusText,
            period: box.period,
            gameClock: GameTimeFormatter.formattedClock(from: box.gameClock),
            gameTimeUTC: game.gameTimeUTC,
            localDate: game.localDate,
            homeTeam: GameTeam(
                teamId: game.homeTeam.teamId,
                teamName: game.homeTeam.teamName,
                teamCity: game.homeTeam.teamCity,
                teamTricode: game.homeTeam.teamTricode,
                score: box.homeTeam.score
            ),
            awayTeam: GameTeam(
                teamId: game.awayTeam.teamId,
                teamName: game.awayTeam.teamName,
                teamCity: game.awayTeam.teamCity,
                teamTricode: game.awayTeam.teamTricode,
                score: box.awayTeam.score
            )
        )
    }

    private var cardSurfaceColor: Color {
        palette.surfaceFill()
    }

    private func shortTeamName(name: String, city: String, tricode: String) -> String {
        if !name.isEmpty { return name }
        if !city.isEmpty { return city }
        return tricode
    }

    var body: some View {
        let barColors = NBATeams.resolvedBarColors(
            awayTricode: game.awayTeam.teamTricode,
            homeTricode: game.homeTeam.teamTricode,
            colorScheme: colorScheme
        )

        let isBoxScore = !game.isScheduled && (model.detailBoxScore != nil || model.isLoadingDetail)
        let resolvedHeight: CGFloat = isBoxScore ? 500 : 250
        let scrollBottomPadding: CGFloat = isBoxScore ? 18 : 2

        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                matchupHeaderCard

                if game.isScheduled {
                    scheduledBody
                } else {
                    boxScoreBody(barColors: barColors)
                }
            }
            .padding(.top, 2)
            .padding(.bottom, scrollBottomPadding)
        }
        .scrollIndicators(.hidden)
        .frame(height: resolvedHeight)
        .mask {
            VStack(spacing: 0) {
                Color.black
                LinearGradient(
                    colors: [.black, isBoxScore ? .clear : .black],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: isBoxScore ? 22 : 0)
            }
        }
        .onAppear {
            if !model.favoriteTeamTricode.isEmpty,
               game.homeTeam.teamTricode.caseInsensitiveCompare(model.favoriteTeamTricode) == .orderedSame {
                selectedTeamTab = .home
            } else {
                selectedTeamTab = .away
            }
        }
    }

    // MARK: - Top Matchup Card (Symmetrical Horizontal Scoreboard)

    private var matchupHeaderCard: some View {
        let current = displayGame
        let awayLeading = current.isLive && awayScore > homeScore
        let homeLeading = current.isLive && homeScore > awayScore
        let prismPair = AppPalette.resolvedPrismPair(
            awayTricode: current.awayTeam.teamTricode,
            homeTricode: current.homeTeam.teamTricode
        )
        let margin = current.isScheduled ? 0 : (awayScore - homeScore)
        let splitRatio = 0.50 + max(-0.14, min(0.14, Double(margin) / 140.0))

        return HStack(alignment: .center, spacing: 8) {
            teamScoreColumn(
                team: current.awayTeam,
                score: current.isScheduled ? nil : awayScore,
                isEmphasized: !current.isFinal || awayWon,
                isWinningScore: awayWon || awayLeading,
                isHome: false
            )

            VStack(spacing: 4) {
                detailStatusPill(for: current)
                if current.isScheduled, let countdown = GameTimeFormatter.tipOffCountdown(for: current) {
                    Text(countdown)
                        .font(.caption2.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.orange)
                }
            }
            .frame(minWidth: 74)

            teamScoreColumn(
                team: current.homeTeam,
                score: current.isScheduled ? nil : homeScore,
                isEmphasized: !current.isFinal || homeWon,
                isWinningScore: homeWon || homeLeading,
                isHome: true
            )
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .background(
            RivalryClashBackdrop(
                awayColor: prismPair.away,
                homeColor: prismPair.home,
                splitRatio: splitRatio,
                isLive: current.isLive,
                pulseStrength: clashPulseStrength,
                colorScheme: colorScheme,
                reduceMotion: reduceMotion
            )
        )
        .overlay(
            rivalryClashBorder(
                awayColor: prismPair.away,
                homeColor: prismPair.home,
                isLive: current.isLive
            )
        )
        .onChange(of: awayScore + homeScore) { oldTotal, newTotal in
            guard current.isLive, !reduceMotion, oldTotal > 0, newTotal != oldTotal else { return }
            withAnimation(.easeOut(duration: 0.16)) {
                clashPulseStrength = 1.0
            }
            withAnimation(.easeOut(duration: 0.65).delay(0.16)) {
                clashPulseStrength = 0.0
            }
        }
        .onChange(of: awayScore) { oldValue, newValue in
            guard current.isLive, !reduceMotion, oldValue > 0 else { return }
            let delta = newValue - oldValue
            if (1...6).contains(delta) {
                scoreDeltaCounter &+= 1
                awayScoreDeltaEvent = ScoreDeltaEvent(id: scoreDeltaCounter, delta: delta)
            }
        }
        .onChange(of: homeScore) { oldValue, newValue in
            guard current.isLive, !reduceMotion, oldValue > 0 else { return }
            let delta = newValue - oldValue
            if (1...6).contains(delta) {
                scoreDeltaCounter &+= 1
                homeScoreDeltaEvent = ScoreDeltaEvent(id: scoreDeltaCounter, delta: delta)
            }
        }
    }

    private func teamScoreColumn(
        team: GameTeam,
        score: Int?,
        isEmphasized: Bool,
        isWinningScore: Bool,
        isHome: Bool
    ) -> some View {
        VStack(spacing: 5) {
            TeamLogoView(tricode: team.teamTricode, size: 32)
                .opacity(isEmphasized ? 1.0 : 0.72)

            Text(shortTeamName(name: team.teamName, city: team.teamCity, tricode: team.teamTricode))
                .font(typography.teamName(size: 11.5, weight: isEmphasized ? .semibold : .medium))
                .foregroundStyle(isEmphasized ? palette.primaryText : palette.secondaryText)
                .lineLimit(1)

            if let score {
                Text("\(score)")
                    .font(typography.score(size: 22, weight: .bold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(isWinningScore ? palette.winningScoreColor : (isEmphasized ? palette.primaryText : palette.secondaryText))
                    .animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.84), value: score)
                    .overlay(alignment: .topTrailing) {
                        FloatingScoreDeltaBadge(
                            event: isHome ? homeScoreDeltaEvent : awayScoreDeltaEvent,
                            fontSize: 11,
                            riseDistance: 16
                        )
                        .offset(x: 16, y: -6)
                    }
            } else {
                Text(isHome ? l10n.t("HOME", "主队") : l10n.t("AWAY", "客队"))
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(palette.tertiaryText)
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func detailStatusPill(for current: Game) -> some View {
        if current.isLive {
            HStack(spacing: 4) {
                LivePulseDot(size: 6)
                Text(MenubarModel.liveStatusText(for: current))
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule()
                    .fill(Color.red.opacity(0.12))
            )
        } else if current.isFinal {
            Text(MenubarModel.finalStatusText(for: current))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(colorScheme == .dark ? Color.primary.opacity(0.88) : Color.secondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    Capsule()
                        .fill(colorScheme == .dark ? Color.white.opacity(0.10) : Color.primary.opacity(0.06))
                )
        } else {
            Text(GameTimeFormatter.formattedScheduledTime(for: current))
                .font(.caption2.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(colorScheme == .dark ? Color.primary.opacity(0.88) : Color.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    Capsule()
                        .fill(colorScheme == .dark ? Color.white.opacity(0.10) : Color.primary.opacity(0.06))
                )
        }
    }

    // MARK: - Scheduled Matchup Preview

    @ViewBuilder
    private var scheduledBody: some View {
        let awayStanding = model.standingsByTeamId[game.awayTeam.teamId]
        let homeStanding = model.standingsByTeamId[game.homeTeam.teamId]

        if model.isLoadingDetail && awayStanding == nil && homeStanding == nil {
            ScheduledPreviewSkeletonCard()
                .transition(.opacity)
        } else if let error = model.detailError, awayStanding == nil && homeStanding == nil {
            errorCard(message: error)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text(l10n.t("Matchup Preview", "对阵前瞻"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                standingRow(team: game.awayTeam, standing: awayStanding)
                Divider()
                standingRow(team: game.homeTeam, standing: homeStanding)
            }
            .padding(12)
            .background(cardBackground(isLive: false))
            .overlay(cardBorder(isLive: false))
        }
    }

    private func standingRow(team: GameTeam, standing: StandingEntry?) -> some View {
        HStack(spacing: 8) {
            TeamLogoView(tricode: team.teamTricode, size: 22)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(shortTeamName(name: team.teamName, city: team.teamCity, tricode: team.teamTricode))
                        .font(.system(.caption, design: .rounded, weight: .bold))
                    if let standing {
                        Text(standing.recordText)
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                        if let rank = standing.conferenceRankText {
                            Text("(\(rank))")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        Text(l10n.t("Record unavailable", "暂无战绩"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                if let standing {
                    HStack(spacing: 8) {
                        if !standing.l10.isEmpty {
                            Text("\(l10n.t("L10", "近10")) \(standing.l10)")
                                .font(.caption2)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        if !standing.currentStreak.isEmpty {
                            let isWinStreak = standing.currentStreak.uppercased().hasPrefix("W")
                            Text("\(l10n.t("Streak", "连势")) \(standing.currentStreak)")
                                .font(.caption2.weight(.medium))
                                .monospacedDigit()
                                .foregroundStyle(isWinStreak ? .green : .red)
                        }
                    }
                }
            }

            Spacer()
        }
    }

    // MARK: - Live / Final Box Score

    @ViewBuilder
    private func boxScoreBody(barColors: (away: Color, home: Color)) -> some View {
        if model.isLoadingDetail && model.detailBoxScore == nil {
            BoxScoreSkeletonView()
                .transition(.opacity)
        } else if let error = model.detailError, model.detailBoxScore == nil {
            errorCard(message: error)
        } else if let box = model.detailBoxScore {
            quarterScoresCard(box: box)
            teamComparisonCard(box: box, barColors: barColors)
            playerStatsCard(box: box)
        }
    }

    private func quarterScoresCard(box: BoxScoreGame) -> some View {
        let maxPeriod = max(
            4,
            box.awayTeam.periods.map(\.period).max() ?? 0,
            box.homeTeam.periods.map(\.period).max() ?? 0
        )
        let periodIndices = Array(1...maxPeriod)
        let prismPair = AppPalette.resolvedPrismPair(
            awayTricode: box.awayTeam.teamTricode,
            homeTricode: box.homeTeam.teamTricode
        )
        let cumulativeDiffs = cumulativeQuarterDiffs(box: box, periodIndices: periodIndices)

        return VStack(alignment: .leading, spacing: 6) {
            Text(l10n.t("Scoring by Quarter", "单节比分"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            HStack(spacing: 4) {
                Text(l10n.t("TEAM", "球队"))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .frame(width: 56, alignment: .leading)

                ForEach(periodIndices, id: \.self) { periodNum in
                    let isCurrent = box.gameStatus == 2 && box.period == periodNum
                    Text(periodLabel(for: periodNum))
                        .font(.caption2.weight(isCurrent ? .bold : .semibold))
                        .foregroundStyle(isCurrent ? .red : .secondary)
                        .frame(maxWidth: .infinity)
                }

                Text(l10n.t("T", "总分"))
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 30, alignment: .trailing)
            }

            quarterTeamRow(
                team: box.awayTeam,
                periodIndices: periodIndices,
                currentPeriod: box.gameStatus == 2 ? box.period : 0,
                isWinner: box.gameStatus == 3 && box.awayTeam.score > box.homeTeam.score
            )

            quarterTeamRow(
                team: box.homeTeam,
                periodIndices: periodIndices,
                currentPeriod: box.gameStatus == 2 ? box.period : 0,
                isWinner: box.gameStatus == 3 && box.homeTeam.score > box.awayTeam.score
            )

            if let curve = model.detailScoreCurve, curve.count >= 2 {
                Divider()
                    .opacity(colorScheme == .dark ? 0.35 : 0.55)
                    .padding(.top, 2)

                ScoreCurveWaveView(
                    points: curve,
                    awayTricode: box.awayTeam.teamTricode,
                    homeTricode: box.homeTeam.teamTricode,
                    awayColor: prismPair.away,
                    homeColor: prismPair.home,
                    title: l10n.t("Momentum", "分差走势"),
                    evenLabel: l10n.t("Even", "平局"),
                    isLive: box.gameStatus == 2,
                    currentPeriod: box.period,
                    gameClock: box.gameClock,
                    colorScheme: colorScheme,
                    reduceMotion: reduceMotion
                )
            } else if cumulativeDiffs.count >= 2 {
                Divider()
                    .opacity(colorScheme == .dark ? 0.35 : 0.55)
                    .padding(.top, 2)

                MomentumWaveView(
                    cumulativeDiffs: cumulativeDiffs,
                    awayTricode: box.awayTeam.teamTricode,
                    homeTricode: box.homeTeam.teamTricode,
                    awayColor: prismPair.away,
                    homeColor: prismPair.home,
                    title: l10n.t("Momentum", "分差走势"),
                    evenLabel: l10n.t("Even", "平局"),
                    colorScheme: colorScheme,
                    reduceMotion: reduceMotion
                )
            }
        }
        .padding(12)
        .background(cardBackground(isLive: false))
        .overlay(cardBorder(isLive: false))
    }

    private func cumulativeQuarterDiffs(box: BoxScoreGame, periodIndices: [Int]) -> [Int] {
        var diffs: [Int] = [0]
        var runningAway = 0
        var runningHome = 0
        for periodNum in periodIndices {
            let awayP = box.awayTeam.periods.first(where: { $0.period == periodNum })?.score
            let homeP = box.homeTeam.periods.first(where: { $0.period == periodNum })?.score
            guard awayP != nil || homeP != nil else { continue }
            // Skip future unplayed 0-0 quarters while live
            if box.gameStatus == 2 && periodNum > box.period && (awayP ?? 0) == 0 && (homeP ?? 0) == 0 {
                continue
            }
            runningAway += awayP ?? 0
            runningHome += homeP ?? 0
            diffs.append(runningAway - runningHome)
        }
        return diffs
    }

    private func quarterTeamRow(
        team: BoxScoreTeam,
        periodIndices: [Int],
        currentPeriod: Int,
        isWinner: Bool
    ) -> some View {
        HStack(spacing: 4) {
            HStack(spacing: 5) {
                TeamLogoView(tricode: team.teamTricode, size: 15)
                Text(team.teamTricode)
                    .font(.system(.caption, design: .rounded, weight: .bold))
            }
            .frame(width: 56, alignment: .leading)

            ForEach(periodIndices, id: \.self) { periodNum in
                let matched = team.periods.first(where: { $0.period == periodNum })
                let isCurrent = currentPeriod == periodNum
                Text(matched.map { "\($0.score)" } ?? "–")
                    .font(.caption2.weight(isCurrent ? .bold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(isCurrent ? .primary : .secondary)
                    .frame(maxWidth: .infinity)
            }

            Text("\(team.score)")
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(isWinner ? .primary : .secondary)
                .frame(width: 30, alignment: .trailing)
        }
    }

    private func periodLabel(for period: Int) -> String {
        if period <= 4 { return "Q\(period)" }
        if period == 5 { return "OT" }
        return "OT\(period - 4)"
    }

    private func teamComparisonCard(box: BoxScoreGame, barColors: (away: Color, home: Color)) -> some View {
        let awayStats = box.awayTeam.statistics
        let homeStats = box.homeTeam.statistics

        return VStack(alignment: .leading, spacing: 9) {
            HStack {
                HStack(spacing: 5) {
                    TeamLogoView(tricode: box.awayTeam.teamTricode, size: 15)
                    Text(box.awayTeam.teamTricode)
                        .font(.caption2.weight(.bold))
                }
                Spacer()
                Text(l10n.t("Team Stats", "球队数据"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                HStack(spacing: 5) {
                    Text(box.homeTeam.teamTricode)
                        .font(.caption2.weight(.bold))
                    TeamLogoView(tricode: box.homeTeam.teamTricode, size: 15)
                }
            }

            statRow(
                label: l10n.t("FG%", "投篮%"),
                awayText: formatPercentage(awayStats?.fieldGoalsPercentage),
                homeText: formatPercentage(homeStats?.fieldGoalsPercentage),
                awayValue: awayStats?.fieldGoalsPercentage ?? 0,
                homeValue: homeStats?.fieldGoalsPercentage ?? 0,
                higherIsBetter: true,
                awayColor: barColors.away,
                homeColor: barColors.home
            )

            statRow(
                label: l10n.t("3P%", "三分%"),
                awayText: formatPercentage(awayStats?.threePointersPercentage),
                homeText: formatPercentage(homeStats?.threePointersPercentage),
                awayValue: awayStats?.threePointersPercentage ?? 0,
                homeValue: homeStats?.threePointersPercentage ?? 0,
                higherIsBetter: true,
                awayColor: barColors.away,
                homeColor: barColors.home
            )

            statRow(
                label: l10n.t("REB", "篮板"),
                awayText: awayStats?.reboundsTotal.map(String.init) ?? "–",
                homeText: homeStats?.reboundsTotal.map(String.init) ?? "–",
                awayValue: Double(awayStats?.reboundsTotal ?? 0),
                homeValue: Double(homeStats?.reboundsTotal ?? 0),
                higherIsBetter: true,
                awayColor: barColors.away,
                homeColor: barColors.home
            )

            statRow(
                label: l10n.t("TO", "失误"),
                awayText: awayStats?.turnovers.map(String.init) ?? "–",
                homeText: homeStats?.turnovers.map(String.init) ?? "–",
                awayValue: Double(awayStats?.turnovers ?? 0),
                homeValue: Double(homeStats?.turnovers ?? 0),
                higherIsBetter: false,
                awayColor: barColors.away,
                homeColor: barColors.home
            )
        }
        .padding(12)
        .background(cardBackground(isLive: false))
        .overlay(cardBorder(isLive: false))
    }

    private func statRow(
        label: String,
        awayText: String,
        homeText: String,
        awayValue: Double,
        homeValue: Double,
        higherIsBetter: Bool,
        awayColor: Color,
        homeColor: Color
    ) -> some View {
        let awayBetter = higherIsBetter ? awayValue > homeValue : awayValue < homeValue
        let homeBetter = higherIsBetter ? homeValue > awayValue : homeValue < awayValue
        let total = max(0, awayValue) + max(0, homeValue)
        let awayRatio: Double = {
            guard total > 0 else { return 0.5 }
            let raw = max(0, awayValue) / total
            return higherIsBetter ? raw : (1.0 - raw)
        }()

        return VStack(spacing: 4) {
            HStack {
                Text(awayText)
                    .font(.caption2.weight(awayBetter ? .bold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(awayBetter ? .primary : .secondary)
                    .frame(width: 44, alignment: .leading)

                Spacer()

                Text(label)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)

                Spacer()

                Text(homeText)
                    .font(.caption2.weight(homeBetter ? .bold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(homeBetter ? .primary : .secondary)
                    .frame(width: 44, alignment: .trailing)
            }

            GeometryReader { geo in
                let gap: CGFloat = 4
                let usable = max(0, geo.size.width - gap)
                let progress: CGFloat = (reduceMotion || statBarsRevealed) ? 1.0 : 0.0
                let leftWidth = usable * CGFloat(awayRatio) * progress
                let rightWidth = max(0, usable - usable * CGFloat(awayRatio)) * progress

                ZStack {
                    Capsule()
                        .fill(Color.primary.opacity(0.06))
                        .frame(height: 4)

                    HStack(spacing: gap) {
                        Capsule()
                            .fill(awayColor.opacity(awayBetter || awayValue == homeValue ? 0.92 : 0.35))
                            .frame(width: leftWidth, height: 4)

                        Spacer(minLength: 0)

                        Capsule()
                            .fill(homeColor.opacity(homeBetter || awayValue == homeValue ? 0.92 : 0.35))
                            .frame(width: rightWidth, height: 4)
                    }
                }
            }
            .frame(height: 4)
            .onAppear {
                if !statBarsRevealed {
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.42)) {
                        statBarsRevealed = true
                    }
                }
            }
        }
    }

    private func formatPercentage(_ value: Double?) -> String {
        guard let value else { return "–" }
        let percent = value <= 1.0 ? value * 100.0 : value
        return "\(Int(percent.rounded()))%"
    }

    // MARK: - Tabbed Full Player Box Score

    private func playerStatsCard(box: BoxScoreGame) -> some View {
        let activeTeam = selectedTeamTab == .away ? box.awayTeam : box.homeTeam
        let starters = activeTeam.sortedStarters
        let bench = activeTeam.sortedBenchPlayers
        let isLive = box.gameStatus == 2

        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 4) {
                teamTabButton(team: box.awayTeam, tab: .away)
                teamTabButton(team: box.homeTeam, tab: .home)
            }
            .padding(3)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(colorScheme == .dark ? Color.black.opacity(0.28) : Color.primary.opacity(0.06))
            )

            HStack(spacing: 4) {
                Text(l10n.t("PLAYER", "球员"))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text(l10n.t("MIN", "时间"))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .frame(width: 26, alignment: .trailing)

                Text(l10n.t("PTS", "得分"))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .frame(width: 26, alignment: .trailing)

                Text(l10n.t("REB", "篮板"))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .frame(width: 26, alignment: .trailing)

                Text(l10n.t("AST", "助攻"))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .frame(width: 26, alignment: .trailing)
            }

            if starters.isEmpty && bench.isEmpty {
                Text(l10n.t("No player stats available yet.", "暂无球员技术统计。"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    if !starters.isEmpty {
                        if !bench.isEmpty {
                            playerGroupHeader(l10n.t("STARTERS", "首发"))
                        }
                        ForEach(starters) { player in
                            playerStatRow(player: player, isLive: isLive, isStarter: true)
                        }
                    }

                    if !starters.isEmpty && !bench.isEmpty {
                        Divider()
                            .opacity(colorScheme == .dark ? 0.45 : 0.7)
                            .padding(.vertical, 3)
                        playerGroupHeader(l10n.t("BENCH", "替补"))
                    }

                    ForEach(bench) { player in
                        playerStatRow(player: player, isLive: isLive, isStarter: false)
                    }
                }
            }
        }
        .padding(12)
        .background(cardBackground(isLive: false))
        .overlay(cardBorder(isLive: false))
    }

    private func playerGroupHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 9, weight: .semibold))
            .tracking(0.5)
            .foregroundStyle(.tertiary)
            .padding(.bottom, 1)
    }

    private func playerStatRow(player: BoxScorePlayer, isLive: Bool, isStarter: Bool) -> some View {
        HStack(spacing: 4) {
            HStack(spacing: 4) {
                if isLive && player.isOnCourt {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 5, height: 5)
                }
                Text(player.displayName)
                    .font(.caption.weight(isStarter ? .semibold : .regular))
                    .foregroundStyle(isStarter ? Color.primary : Color.primary.opacity(0.80))
                    .lineLimit(1)
                if isStarter && !player.displayPosition.isEmpty {
                    Text(player.displayPosition)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(player.statistics.formattedMinutes)
                .font(.caption2)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 26, alignment: .trailing)

            Text("\(player.statistics.points)")
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(isStarter ? Color.primary : Color.primary.opacity(0.90))
                .frame(width: 26, alignment: .trailing)

            Text("\(player.statistics.reboundsTotal)")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 26, alignment: .trailing)

            Text("\(player.statistics.assists)")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 26, alignment: .trailing)
        }
    }

    private func teamTabButton(team: BoxScoreTeam, tab: TeamTab) -> some View {
        let isSelected = selectedTeamTab == tab
        return Button {
            if reduceMotion {
                selectedTeamTab = tab
            } else {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                    selectedTeamTab = tab
                }
            }
        } label: {
            HStack(spacing: 5) {
                TeamLogoView(tricode: team.teamTricode, size: 15)
                Text(shortTeamName(name: team.teamName, city: team.teamCity, tricode: team.teamTricode))
                    .font(.caption.weight(isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(colorScheme == .dark ? Color.white.opacity(0.16) : Color.white.opacity(0.92))
                        .matchedGeometryEffect(id: "detailTeamTab", in: teamTabNamespace)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Error Card

    private func errorCard(message: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(l10n.t("Unable to load game details", "无法加载比赛详情"))
                .font(.subheadline.weight(.semibold))
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                Button(l10n.t("Retry", "重试")) {
                    model.retryDetailLoad()
                }
                .controlSize(.small)

                Button(l10n.t("Back", "返回")) {
                    model.popRoute()
                }
                .controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(cardBackground(isLive: false))
        .overlay(cardBorder(isLive: false))
    }

    private func cardBackground(isLive: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return ZStack {
            if colorScheme == .light {
                shape.fill(.ultraThinMaterial)
            }
            shape.fill(cardSurfaceColor)
            if colorScheme == .light {
                shape.fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.24), Color.white.opacity(0.02)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
            if isLive {
                shape.fill(Color.red.opacity(colorScheme == .dark ? 0.08 : 0.06))
            }
        }
        .clipShape(shape)
    }

    private func cardBorder(isLive: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return Group {
            if colorScheme == .light && !isLive {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.65), Color.primary.opacity(0.10)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
            } else {
                shape.strokeBorder(
                    isLive
                        ? Color.red.opacity(colorScheme == .dark ? 0.35 : 0.25)
                        : Color.white.opacity(0.12),
                    lineWidth: 1
                )
            }
        }
    }

    private func rivalryClashBorder(awayColor: Color, homeColor: Color, isLive: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let rimOpacity: Double = colorScheme == .dark ? (isLive ? 0.50 : 0.34) : (isLive ? 0.42 : 0.28)
        return shape.strokeBorder(
            LinearGradient(
                colors: [
                    awayColor.opacity(rimOpacity),
                    (colorScheme == .dark ? Color.white : Color.white).opacity(colorScheme == .dark ? 0.22 : 0.72),
                    homeColor.opacity(rimOpacity)
                ],
                startPoint: .leading,
                endPoint: .trailing
            ),
            lineWidth: 1
        )
    }
}

// MARK: - Dynamic Rivalry Clash Backdrop

private struct RivalryClashBackdrop: View {
    let awayColor: Color
    let homeColor: Color
    let splitRatio: Double
    let isLive: Bool
    let pulseStrength: Double
    let colorScheme: ColorScheme
    let reduceMotion: Bool

    @Environment(\.isPopoverVisible) private var isPopoverVisible

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        if isLive && !reduceMotion && isPopoverVisible {
            TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                let drift = sin(t * 1.15) * 0.022
                let breathe = sin(t * 1.85) * 0.045
                clashCanvas(effectiveSplit: splitRatio + drift, breatheDelta: breathe)
            }
        } else {
            clashCanvas(effectiveSplit: splitRatio, breatheDelta: 0)
        }
    }

    private func clashCanvas(effectiveSplit: Double, breatheDelta: Double) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let clampedSplit = max(0.32, min(0.68, effectiveSplit))
        let baseGlow = isDark ? (isLive ? 0.34 : 0.24) : (isLive ? 0.17 : 0.13)
        let glowOpacity = max(0.08, baseGlow + breatheDelta + pulseStrength * 0.14)
        let seamOpacity = (isDark ? 0.14 : 0.24) + pulseStrength * 0.26

        return ZStack {
            if !isDark {
                shape.fill(.ultraThinMaterial)
            }
            shape.fill(AppPalette(colorScheme: colorScheme).surfaceFill())

            // Dual-sided luminous team clash wash
            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                let splitX = w * CGFloat(clampedSplit)

                ZStack {
                    // Away (left) radial prism aura
                    RadialGradient(
                        colors: [
                            awayColor.opacity(glowOpacity),
                            awayColor.opacity(glowOpacity * 0.38),
                            .clear
                        ],
                        center: UnitPoint(x: max(0.08, clampedSplit * 0.42), y: 0.48),
                        startRadius: 4,
                        endRadius: max(w * 0.56, 120)
                    )

                    // Home (right) radial prism aura
                    RadialGradient(
                        colors: [
                            homeColor.opacity(glowOpacity),
                            homeColor.opacity(glowOpacity * 0.38),
                            .clear
                        ],
                        center: UnitPoint(x: min(0.92, clampedSplit + (1.0 - clampedSplit) * 0.58), y: 0.48),
                        startRadius: 4,
                        endRadius: max(w * 0.56, 120)
                    )

                    // Subtle vertical clash seam where the two glows meet
                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [
                                    .clear,
                                    Color.white.opacity(seamOpacity),
                                    .clear
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: 24, height: h)
                        .blur(radius: 10)
                        .position(x: splitX, y: h * 0.5)
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.55), value: splitRatio)

            if !isDark {
                shape.fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.32), Color.white.opacity(0.04)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
        }
        .clipShape(shape)
    }
}

// MARK: - Play-by-Play Score Curve Chart

private struct ScoreCurveWaveView: View {
    let points: [ScoreCurvePoint]
    let awayTricode: String
    let homeTricode: String
    let awayColor: Color
    let homeColor: Color
    let title: String
    let evenLabel: String
    let isLive: Bool
    let currentPeriod: Int
    let gameClock: String
    let colorScheme: ColorScheme
    let reduceMotion: Bool

    @State private var revealProgress: CGFloat = 0
    @State private var dotPopped: Bool = false
    @State private var hoverX: CGFloat? = nil

    private let plotHeight: CGFloat = 64
    private let axisHeight: CGFloat = 10
    private let regulationPeriodSeconds: Double = 720
    private let overtimePeriodSeconds: Double = 300

    private var isDark: Bool { colorScheme == .dark }

    private var plottedPoints: [ScoreCurvePoint] {
        var result = points
        let origin = ScoreCurvePoint(time: 0, homeScore: 0, awayScore: 0, period: 1)
        if let first = result.first {
            if first.time > 0.05 || first.homeScore != 0 || first.awayScore != 0 {
                result.insert(origin, at: 0)
            }
        } else {
            result = [origin]
        }
        return result
    }

    private var latestPoint: ScoreCurvePoint {
        plottedPoints.last ?? ScoreCurvePoint(time: 0, homeScore: 0, awayScore: 0, period: 1)
    }

    private var latestDiff: Int { latestPoint.diff }

    private var maxPeriod: Int {
        max(4, currentPeriod, plottedPoints.map(\.period).max() ?? 4)
    }

    private var totalGameSeconds: Double {
        (4.0 * regulationPeriodSeconds) + Double(max(0, maxPeriod - 4)) * overtimePeriodSeconds
    }

    private var liveElapsedProgress: Double? {
        guard isLive, currentPeriod > 0 else { return nil }
        let remaining = GameTimeFormatter.remainingClockSeconds(from: gameClock)
            ?? (currentPeriod > 4 ? overtimePeriodSeconds : regulationPeriodSeconds)
        let elapsed: Double
        if currentPeriod <= 4 {
            elapsed = Double(currentPeriod - 1) * regulationPeriodSeconds
                + max(0.0, regulationPeriodSeconds - remaining)
        } else {
            elapsed = (4.0 * regulationPeriodSeconds)
                + Double(currentPeriod - 5) * overtimePeriodSeconds
                + max(0.0, overtimePeriodSeconds - remaining)
        }
        guard totalGameSeconds > 0 else { return nil }
        return min(100.0, max(0.0, (elapsed / totalGameSeconds) * 100.0))
    }

    private var displayEndProgress: Double {
        let lastTime = latestPoint.time
        if let liveElapsedProgress {
            return max(lastTime, liveElapsedProgress)
        }
        return lastTime
    }

    private var leadBadgeText: String {
        if latestDiff > 0 {
            return "\(awayTricode) +\(latestDiff)"
        } else if latestDiff < 0 {
            return "\(homeTricode) +\(abs(latestDiff))"
        }
        return evenLabel
    }

    private var leadBadgeColor: Color {
        if latestDiff > 0 { return awayColor }
        if latestDiff < 0 { return homeColor }
        return .secondary
    }

    private var maxLeadBadgeText: String? {
        let diffs = plottedPoints.map(\.diff)
        let maxAwayLead = max(0, diffs.max() ?? 0)
        let maxHomeLead = max(0, -(diffs.min() ?? 0))
        var parts: [String] = []
        if maxAwayLead > 0 {
            parts.append("\(awayTricode) +\(maxAwayLead)")
        }
        if maxHomeLead > 0 {
            parts.append("\(homeTricode) +\(maxHomeLead)")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var periodSpans: [PeriodSpan] {
        var spans: [PeriodSpan] = []
        let total = max(totalGameSeconds, 1)
        for period in 1...maxPeriod {
            let startSeconds: Double
            let duration: Double
            if period <= 4 {
                startSeconds = Double(period - 1) * regulationPeriodSeconds
                duration = regulationPeriodSeconds
            } else {
                startSeconds = (4.0 * regulationPeriodSeconds) + Double(period - 5) * overtimePeriodSeconds
                duration = overtimePeriodSeconds
            }
            let start = (startSeconds / total) * 100.0
            let end = min(100.0, ((startSeconds + duration) / total) * 100.0)
            spans.append(
                PeriodSpan(
                    period: period,
                    start: start,
                    end: end,
                    label: periodLabel(for: period)
                )
            )
        }
        return spans
    }

    var body: some View {
        let effectiveReveal: CGFloat = reduceMotion ? 1.0 : revealProgress
        let effectiveDotPop: Bool = reduceMotion || dotPopped
        let maxAbsDiff = max(6, plottedPoints.map { abs($0.diff) }.max() ?? 6)

        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(title)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.secondary)

                if let maxLeadBadgeText {
                    Text(maxLeadBadgeText)
                        .font(.system(size: 8.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(isDark ? Color.white.opacity(0.62) : Color.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Text(leadBadgeText)
                    .font(.system(size: 9.5, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(leadBadgeColor)
            }

            HStack(alignment: .top, spacing: 6) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(awayTricode)
                        .font(.system(size: 8, weight: .bold, design: .rounded))
                        .foregroundStyle(awayColor.opacity(0.90))
                    Spacer(minLength: 0)
                    Text(homeTricode)
                        .font(.system(size: 8, weight: .bold, design: .rounded))
                        .foregroundStyle(homeColor.opacity(0.90))
                }
                .frame(width: 24, height: plotHeight, alignment: .leading)

                VStack(spacing: 1) {
                    ZStack(alignment: .topLeading) {
                        Canvas { context, size in
                            drawBaseline(context: context, size: size)
                        }

                        Canvas { context, size in
                            drawCurve(context: context, size: size, maxAbsDiff: maxAbsDiff)
                        }
                        .mask {
                            GeometryReader { geo in
                                Rectangle()
                                    .frame(width: max(0, geo.size.width * effectiveReveal), alignment: .leading)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }

                        if plottedPoints.count >= 2 {
                            GeometryReader { geo in
                                let last = chartPoint(
                                    progress: displayEndProgress,
                                    diff: latestDiff,
                                    size: geo.size,
                                    maxAbsDiff: maxAbsDiff
                                )
                                let dotColor = latestDiff > 0 ? awayColor : (latestDiff < 0 ? homeColor : Color.secondary)

                                ZStack {
                                    Circle()
                                        .fill(dotColor.opacity(0.32))
                                        .frame(width: 9, height: 9)
                                    Circle()
                                        .fill(dotColor)
                                        .frame(width: 4.6, height: 4.6)
                                }
                                .scaleEffect(effectiveDotPop ? 1.0 : 0.2)
                                .opacity(effectiveDotPop ? 1.0 : 0.0)
                                .position(x: last.x, y: last.y)
                            }
                        }

                        if hoverX != nil {
                            GeometryReader { geo in
                                hoverOverlay(size: geo.size)
                            }
                        }
                    }
                    .frame(height: plotHeight)
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let location):
                            hoverX = location.x
                        case .ended:
                            hoverX = nil
                        }
                    }

                    GeometryReader { geo in
                        quarterAxis(width: geo.size.width)
                    }
                    .frame(height: axisHeight)
                }
                .onAppear {
                    if reduceMotion {
                        revealProgress = 1.0
                        dotPopped = true
                    } else {
                        revealProgress = 0
                        dotPopped = false
                        withAnimation(.easeOut(duration: 0.50)) {
                            revealProgress = 1.0
                        }
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.62).delay(0.42)) {
                            dotPopped = true
                        }
                    }
                }
            }
        }
        .padding(.top, 2)
    }

    private func drawBaseline(context: GraphicsContext, size: CGSize) {
        let midY = size.height * 0.5
        var zeroLine = Path()
        zeroLine.move(to: CGPoint(x: 0, y: midY))
        zeroLine.addLine(to: CGPoint(x: size.width, y: midY))
        context.stroke(
            zeroLine,
            with: .color((isDark ? Color.white : Color.primary).opacity(isDark ? 0.18 : 0.16)),
            style: StrokeStyle(lineWidth: 0.75, dash: [3, 3])
        )

        for span in periodSpans.dropFirst() {
            let x = CGFloat(span.start / 100.0) * size.width
            var tick = Path()
            tick.move(to: CGPoint(x: x, y: 0))
            tick.addLine(to: CGPoint(x: x, y: size.height))
            context.stroke(
                tick,
                with: .color((isDark ? Color.white : Color.primary).opacity(isDark ? 0.10 : 0.12)),
                lineWidth: 0.6
            )
        }
    }

    private func drawCurve(context: GraphicsContext, size: CGSize, maxAbsDiff: Int) {
        let midY = size.height * 0.5
        let chartPoints = renderedChartPoints(size: size, maxAbsDiff: maxAbsDiff)
        let wavePoints = waveControlPoints(from: chartPoints, midY: midY)
        guard wavePoints.count >= 2 else { return }

        let curvePath = smoothWavePath(points: wavePoints)
        var closedArea = curvePath
        closedArea.addLine(to: CGPoint(x: wavePoints.last!.x, y: midY))
        closedArea.addLine(to: CGPoint(x: wavePoints.first!.x, y: midY))
        closedArea.closeSubpath()

        context.drawLayer { layer in
            layer.clip(to: Path(CGRect(x: 0, y: 0, width: size.width, height: midY)))
            layer.fill(
                closedArea,
                with: .linearGradient(
                    Gradient(colors: [
                        awayColor.opacity(isDark ? 0.52 : 0.42),
                        awayColor.opacity(0.05)
                    ]),
                    startPoint: CGPoint(x: 0, y: 0),
                    endPoint: CGPoint(x: 0, y: midY)
                )
            )
        }

        context.drawLayer { layer in
            layer.clip(to: Path(CGRect(x: 0, y: midY, width: size.width, height: size.height - midY)))
            layer.fill(
                closedArea,
                with: .linearGradient(
                    Gradient(colors: [
                        homeColor.opacity(0.05),
                        homeColor.opacity(isDark ? 0.52 : 0.42)
                    ]),
                    startPoint: CGPoint(x: 0, y: midY),
                    endPoint: CGPoint(x: 0, y: size.height)
                )
            )
        }

        context.drawLayer { layer in
            layer.clip(to: Path(CGRect(x: 0, y: 0, width: size.width, height: midY)))
            layer.stroke(
                curvePath,
                with: .color(awayColor.opacity(0.95)),
                style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round)
            )
        }
        context.drawLayer { layer in
            layer.clip(to: Path(CGRect(x: 0, y: midY, width: size.width, height: size.height - midY)))
            layer.stroke(
                curvePath,
                with: .color(homeColor.opacity(0.95)),
                style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round)
            )
        }
    }

    private func renderedChartPoints(size: CGSize, maxAbsDiff: Int) -> [CGPoint] {
        var chartPoints = plottedPoints.map { point in
            chartPoint(progress: point.time, diff: point.diff, size: size, maxAbsDiff: maxAbsDiff)
        }
        if displayEndProgress > latestPoint.time + 0.05, let last = chartPoints.last {
            let extendedX = CGFloat(displayEndProgress / 100.0) * size.width
            chartPoints.append(CGPoint(x: extendedX, y: last.y))
        }
        return chartPoints
    }

    private func chartPoint(progress: Double, diff: Int, size: CGSize, maxAbsDiff: Int) -> CGPoint {
        let midY = size.height * 0.5
        let paddingY: CGFloat = 6
        let usableHalfH = max(4, midY - paddingY)
        let clampedProgress = min(100.0, max(0.0, progress))
        let x = CGFloat(clampedProgress / 100.0) * size.width
        let normalized = CGFloat(diff) / CGFloat(max(maxAbsDiff, 1))
        let y = midY - normalized * usableHalfH
        return CGPoint(x: x, y: y)
    }

    private func waveControlPoints(from rawPoints: [CGPoint], midY: CGFloat) -> [CGPoint] {
        guard rawPoints.count > 2,
              let first = rawPoints.first,
              let last = rawPoints.last else {
            return rawPoints
        }

        let minStepX: CGFloat = 5.0
        var result: [CGPoint] = [first]
        var clusterStartX: CGFloat?
        var clusterBest: CGPoint?

        for point in rawPoints.dropFirst().dropLast() {
            if let startX = clusterStartX, let best = clusterBest {
                if point.x - startX < minStepX {
                    if abs(point.y - midY) >= abs(best.y - midY) {
                        clusterBest = point
                    }
                    continue
                }
                if best.x > result.last!.x + 0.5 {
                    result.append(best)
                }
            }
            clusterStartX = point.x
            clusterBest = point
        }

        if let best = clusterBest, best.x > result.last!.x + 0.5 {
            result.append(best)
        }

        if last.x > result.last!.x + 0.5 {
            result.append(last)
        } else if result.count > 1 {
            result[result.count - 1] = last
        } else if last.x > first.x {
            result.append(last)
        }

        return result
    }

    private func smoothWavePath(points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)

        let count = points.count
        guard count >= 2 else { return path }

        if count == 2 {
            let p0 = points[0]
            let p1 = points[1]
            let midX = (p0.x + p1.x) * 0.5
            path.addCurve(
                to: p1,
                control1: CGPoint(x: midX, y: p0.y),
                control2: CGPoint(x: midX, y: p1.y)
            )
            return path
        }

        // Fritsch–Butland / Fritsch–Carlson monotone cubic Hermite spline
        // so the curve flows smoothly without overshooting peaks or crossing midY falsely.
        var widths: [CGFloat] = []
        var slopes: [CGFloat] = []
        widths.reserveCapacity(count - 1)
        slopes.reserveCapacity(count - 1)

        for i in 0..<(count - 1) {
            let dx = points[i + 1].x - points[i].x
            let dy = points[i + 1].y - points[i].y
            widths.append(dx)
            slopes.append(dx > 1e-4 ? dy / dx : 0)
        }

        var tangents = Array<CGFloat>(repeating: 0, count: count)
        tangents[0] = slopes[0]
        tangents[count - 1] = slopes[count - 2]

        for i in 1..<(count - 1) {
            let prevSlope = slopes[i - 1]
            let nextSlope = slopes[i]
            if prevSlope * nextSlope <= 0 {
                tangents[i] = 0
            } else {
                let w1 = 2 * widths[i] + widths[i - 1]
                let w2 = widths[i] + 2 * widths[i - 1]
                tangents[i] = (w1 + w2) / (w1 / prevSlope + w2 / nextSlope)
            }
        }

        for i in 0..<(count - 1) {
            let slope = slopes[i]
            if abs(slope) < 1e-6 {
                tangents[i] = 0
                tangents[i + 1] = 0
                continue
            }
            let alpha = tangents[i] / slope
            let beta = tangents[i + 1] / slope
            let sumSq = alpha * alpha + beta * beta
            if sumSq > 9 {
                let tau = 3 / sqrt(sumSq)
                tangents[i] = tau * alpha * slope
                tangents[i + 1] = tau * beta * slope
            }
        }

        for i in 0..<(count - 1) {
            let p0 = points[i]
            let p1 = points[i + 1]
            let h = widths[i]
            path.addCurve(
                to: p1,
                control1: CGPoint(x: p0.x + h / 3, y: p0.y + tangents[i] * h / 3),
                control2: CGPoint(x: p1.x - h / 3, y: p1.y - tangents[i + 1] * h / 3)
            )
        }
        return path
    }

    private func quarterAxis(width: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(periodSpans) { span in
                let mid = (span.start + span.end) * 0.5
                let x = CGFloat(mid / 100.0) * width
                let isCurrent = isLive && currentPeriod == span.period
                Text(span.label)
                    .font(.system(size: 7.5, weight: isCurrent ? .bold : .semibold))
                    .foregroundStyle(
                        isCurrent
                            ? Color.red.opacity(isDark ? 0.95 : 0.88)
                            : (isDark ? Color.white.opacity(0.48) : Color.secondary.opacity(0.90))
                    )
                    .position(x: x, y: axisHeight * 0.5)
            }
        }
    }

    private func hoverOverlay(size: CGSize) -> some View {
        let snapped = nearestPoint(toX: hoverX ?? 0, width: size.width)
        let x = CGFloat(min(100.0, max(0.0, snapped.time)) / 100.0) * size.width
        let tooltip = "\(periodLabel(for: snapped.period)) · \(awayTricode) \(snapped.awayScore)–\(snapped.homeScore) \(homeTricode)"
        let tooltipWidth: CGFloat = min(size.width, 132)
        let tooltipX = min(max(tooltipWidth * 0.5 + 2, x), size.width - tooltipWidth * 0.5 - 2)

        return ZStack(alignment: .topLeading) {
            Rectangle()
                .fill((isDark ? Color.white : Color.primary).opacity(isDark ? 0.42 : 0.34))
                .frame(width: 0.8, height: size.height)
                .position(x: x, y: size.height * 0.5)

            Text(tooltip)
                .font(.system(size: 8.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(isDark ? Color.white.opacity(0.94) : Color.primary.opacity(0.90))
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(.ultraThinMaterial)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isDark ? Color.black.opacity(0.28) : Color.white.opacity(0.55))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(
                                    (isDark ? Color.white : Color.primary).opacity(isDark ? 0.18 : 0.12),
                                    lineWidth: 0.6
                                )
                        )
                }
                .position(x: tooltipX, y: 9)
        }
        .allowsHitTesting(false)
    }

    private func nearestPoint(toX hoverX: CGFloat, width: CGFloat) -> ScoreCurvePoint {
        let usableWidth = max(width, 1)
        return plottedPoints.min { lhs, rhs in
            let lhsX = CGFloat(min(100.0, max(0.0, lhs.time)) / 100.0) * usableWidth
            let rhsX = CGFloat(min(100.0, max(0.0, rhs.time)) / 100.0) * usableWidth
            return abs(lhsX - hoverX) < abs(rhsX - hoverX)
        } ?? latestPoint
    }

    private func periodLabel(for period: Int) -> String {
        if period <= 4 { return "Q\(period)" }
        if period == 5 { return "OT" }
        return "OT\(period - 4)"
    }

    private struct PeriodSpan: Identifiable {
        let period: Int
        let start: Double
        let end: Double
        let label: String

        var id: Int { period }
    }
}

// MARK: - Quarter Momentum Wave Chart

private struct MomentumWaveView: View {
    let cumulativeDiffs: [Int]
    let awayTricode: String
    let homeTricode: String
    let awayColor: Color
    let homeColor: Color
    let title: String
    let evenLabel: String
    let colorScheme: ColorScheme
    let reduceMotion: Bool

    @State private var revealProgress: CGFloat = 0
    @State private var dotPopped: Bool = false

    private var isDark: Bool { colorScheme == .dark }

    private var latestDiff: Int {
        cumulativeDiffs.last ?? 0
    }

    private var leadBadgeText: String {
        if latestDiff > 0 {
            return "\(awayTricode) +\(latestDiff)"
        } else if latestDiff < 0 {
            return "\(homeTricode) +\(abs(latestDiff))"
        }
        return evenLabel
    }

    private var leadBadgeColor: Color {
        if latestDiff > 0 { return awayColor }
        if latestDiff < 0 { return homeColor }
        return .secondary
    }

    var body: some View {
        let effectiveReveal: CGFloat = reduceMotion ? 1.0 : revealProgress
        let effectiveDotPop: Bool = reduceMotion || dotPopped
        let maxAbsDiff = max(6, cumulativeDiffs.map { abs($0) }.max() ?? 6)

        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.secondary)

                Spacer()

                Text(leadBadgeText)
                    .font(.system(size: 9.5, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(leadBadgeColor)
            }

            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(awayTricode)
                        .font(.system(size: 8, weight: .bold, design: .rounded))
                        .foregroundStyle(awayColor.opacity(0.90))
                    Spacer(minLength: 0)
                    Text(homeTricode)
                        .font(.system(size: 8, weight: .bold, design: .rounded))
                        .foregroundStyle(homeColor.opacity(0.90))
                }
                .frame(width: 24, height: 42, alignment: .leading)

                ZStack {
                    // Static baseline & quarter tick marks
                    Canvas { context, size in
                        let midY = size.height * 0.5
                        let count = cumulativeDiffs.count
                        let stepX = count > 1 ? size.width / CGFloat(count - 1) : size.width

                        var zeroLine = Path()
                        zeroLine.move(to: CGPoint(x: 0, y: midY))
                        zeroLine.addLine(to: CGPoint(x: size.width, y: midY))
                        context.stroke(
                            zeroLine,
                            with: .color((isDark ? Color.white : Color.primary).opacity(0.14)),
                            style: StrokeStyle(lineWidth: 0.75, dash: [3, 3])
                        )

                        if count > 2 {
                            for idx in 1..<(count - 1) {
                                let x = CGFloat(idx) * stepX
                                var tick = Path()
                                tick.move(to: CGPoint(x: x, y: midY - 3))
                                tick.addLine(to: CGPoint(x: x, y: midY + 3))
                                context.stroke(
                                    tick,
                                    with: .color((isDark ? Color.white : Color.primary).opacity(0.14)),
                                    lineWidth: 0.75
                                )
                            }
                        }
                    }

                    // Left-to-right animated momentum curve & dual-color area fills
                    Canvas { context, size in
                        let midY = size.height * 0.5
                        let paddingY: CGFloat = 5
                        let usableHalfH = max(4, midY - paddingY)
                        let count = cumulativeDiffs.count
                        let stepX = count > 1 ? size.width / CGFloat(count - 1) : size.width

                        let points: [CGPoint] = cumulativeDiffs.enumerated().map { idx, diff in
                            let x = CGFloat(idx) * stepX
                            let normalized = CGFloat(diff) / CGFloat(maxAbsDiff)
                            let y = midY - normalized * usableHalfH
                            return CGPoint(x: x, y: y)
                        }

                        guard points.count >= 2 else { return }
                        let curvePath = smoothCurvePath(points: points)

                        var closedArea = curvePath
                        closedArea.addLine(to: CGPoint(x: points.last!.x, y: midY))
                        closedArea.addLine(to: CGPoint(x: points.first!.x, y: midY))
                        closedArea.closeSubpath()

                        // Away (above centerline) gradient fill
                        context.drawLayer { layer in
                            layer.clip(to: Path(CGRect(x: 0, y: 0, width: size.width, height: midY)))
                            layer.fill(
                                closedArea,
                                with: .linearGradient(
                                    Gradient(colors: [
                                        awayColor.opacity(isDark ? 0.52 : 0.42),
                                        awayColor.opacity(0.05)
                                    ]),
                                    startPoint: CGPoint(x: 0, y: 0),
                                    endPoint: CGPoint(x: 0, y: midY)
                                )
                            )
                        }

                        // Home (below centerline) gradient fill
                        context.drawLayer { layer in
                            layer.clip(to: Path(CGRect(x: 0, y: midY, width: size.width, height: size.height - midY)))
                            layer.fill(
                                closedArea,
                                with: .linearGradient(
                                    Gradient(colors: [
                                        homeColor.opacity(0.05),
                                        homeColor.opacity(isDark ? 0.52 : 0.42)
                                    ]),
                                    startPoint: CGPoint(x: 0, y: midY),
                                    endPoint: CGPoint(x: 0, y: size.height)
                                )
                            )
                        }

                        // Dual-clipped luminous stroke
                        context.drawLayer { layer in
                            layer.clip(to: Path(CGRect(x: 0, y: 0, width: size.width, height: midY)))
                            layer.stroke(
                                curvePath,
                                with: .color(awayColor.opacity(0.95)),
                                style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round)
                            )
                        }
                        context.drawLayer { layer in
                            layer.clip(to: Path(CGRect(x: 0, y: midY, width: size.width, height: size.height - midY)))
                            layer.stroke(
                                curvePath,
                                with: .color(homeColor.opacity(0.95)),
                                style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round)
                            )
                        }
                    }
                    .mask {
                        GeometryReader { geo in
                            Rectangle()
                                .frame(width: max(0, geo.size.width * effectiveReveal), alignment: .leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    // Popping glowing endpoint dot
                    if cumulativeDiffs.count >= 2 {
                        GeometryReader { geo in
                            let midY = geo.size.height * 0.5
                            let paddingY: CGFloat = 5
                            let usableHalfH = max(4, midY - paddingY)
                            let normalized = CGFloat(latestDiff) / CGFloat(maxAbsDiff)
                            let lastY = midY - normalized * usableHalfH
                            let dotColor = latestDiff > 0 ? awayColor : (latestDiff < 0 ? homeColor : Color.secondary)

                            ZStack {
                                Circle()
                                    .fill(dotColor.opacity(0.32))
                                    .frame(width: 9, height: 9)
                                Circle()
                                    .fill(dotColor)
                                    .frame(width: 4.6, height: 4.6)
                            }
                            .scaleEffect(effectiveDotPop ? 1.0 : 0.2)
                            .opacity(effectiveDotPop ? 1.0 : 0.0)
                            .position(x: geo.size.width, y: lastY)
                        }
                    }
                }
                .frame(height: 42)
                .onAppear {
                    if reduceMotion {
                        revealProgress = 1.0
                        dotPopped = true
                    } else {
                        revealProgress = 0
                        dotPopped = false
                        withAnimation(.easeOut(duration: 0.50)) {
                            revealProgress = 1.0
                        }
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.62).delay(0.42)) {
                            dotPopped = true
                        }
                    }
                }
            }
        }
        .padding(.top, 2)
    }

    private func smoothCurvePath(points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        for i in 0..<(points.count - 1) {
            let p0 = points[i]
            let p1 = points[i + 1]
            let midX = (p0.x + p1.x) * 0.5
            path.addCurve(
                to: p1,
                control1: CGPoint(x: midX, y: p0.y),
                control2: CGPoint(x: midX, y: p1.y)
            )
        }
        return path
    }
}
