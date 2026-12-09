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
    @State private var isLivePulsing: Bool = false
    @State private var statBarsRevealed: Bool = false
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

        let isBoxScore = !game.isScheduled && model.detailBoxScore != nil
        let resolvedHeight: CGFloat = isBoxScore ? 460 : 250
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
        .background(cardBackground(isLive: current.isLive))
        .overlay(cardBorder(isLive: current.isLive))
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
                Circle()
                    .fill(Color.red)
                    .frame(width: 6, height: 6)
                    .opacity(isLivePulsing ? 0.35 : 1.0)
                    .onAppear {
                        withAnimation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true)) {
                            isLivePulsing = true
                        }
                    }
                    .onDisappear {
                        isLivePulsing = false
                    }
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
            loadingCard(l10n.t("Loading matchup preview…", "正在加载对阵前瞻…"))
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
            loadingCard(l10n.t("Loading box score…", "正在加载技术统计…"))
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
        }
        .padding(12)
        .background(cardBackground(isLive: false))
        .overlay(cardBorder(isLive: false))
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

    // MARK: - Loading & Error Cards

    private func loadingCard(_ title: String) -> some View {
        HStack(spacing: 10) {
            ProgressView()
                .controlSize(.small)
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(cardBackground(isLive: false))
        .overlay(cardBorder(isLive: false))
    }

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
                    model.closeGameDetail()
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
}
