import AppKit
import SwiftUI

struct GameDetailView: View {
    @Bindable var model: MenubarModel
    let game: Game

    @Environment(\.colorScheme) private var colorScheme
    @State private var detailContentHeight: CGFloat = 0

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

    var body: some View {
        let barColors = NBATeams.resolvedBarColors(
            awayTricode: game.awayTeam.teamTricode,
            homeTricode: game.homeTeam.teamTricode,
            colorScheme: colorScheme
        )

        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                matchupHeaderCard(barColors: barColors)

                if game.isScheduled {
                    scheduledBody(barColors: barColors)
                } else {
                    boxScoreBody(barColors: barColors)
                }
            }
            .padding(.vertical, 2)
            .onGeometryChange(for: CGFloat.self) { geometry in
                geometry.size.height
            } action: { newHeight in
                detailContentHeight = newHeight
            }
        }
        .frame(height: detailContentHeight > 0 ? min(detailContentHeight, 460) : nil)
        .frame(maxHeight: 460)
    }

    // MARK: - Top Matchup Card

    private func matchupHeaderCard(barColors: (away: Color, home: Color)) -> some View {
        let current = displayGame
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                detailStatusPill(for: current)
                Spacer()
                if current.isScheduled, let countdown = GameTimeFormatter.tipOffCountdown(for: current) {
                    Text(countdown)
                        .font(.caption2.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.orange)
                }
            }

            teamHeaderRow(
                team: current.awayTeam,
                isHome: false,
                score: current.isScheduled ? nil : awayScore,
                isEmphasized: !current.isFinal || awayWon,
                barColor: barColors.away
            )

            teamHeaderRow(
                team: current.homeTeam,
                isHome: true,
                score: current.isScheduled ? nil : homeScore,
                isEmphasized: !current.isFinal || homeWon,
                barColor: barColors.home
            )
        }
        .padding(12)
        .background(cardBackground(isLive: current.isLive))
        .overlay(cardBorder(isLive: current.isLive))
    }

    private func teamHeaderRow(
        team: GameTeam,
        isHome: Bool,
        score: Int?,
        isEmphasized: Bool,
        barColor: Color
    ) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(barColor)
                .frame(width: 3, height: 16)
                .overlay(
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5)
                )

            if isHome {
                Text("@")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            Text(team.teamTricode)
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .foregroundStyle(isEmphasized ? .primary : .secondary)
                .frame(width: 36, alignment: .leading)

            Text(team.teamCity.isEmpty ? team.teamName : "\(team.teamCity) \(team.teamName)")
                .font(.caption)
                .foregroundStyle(isEmphasized ? .primary : .secondary)
                .lineLimit(1)

            Spacer(minLength: 6)

            if let score {
                Text("\(score)")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(isEmphasized ? .primary : .secondary)
            }
        }
    }

    @ViewBuilder
    private func detailStatusPill(for current: Game) -> some View {
        if current.isLive {
            HStack(spacing: 4) {
                Circle()
                    .fill(Color.red)
                    .frame(width: 6, height: 6)
                Text(MenubarModel.liveStatusText(for: current))
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                Capsule()
                    .fill(Color.red.opacity(0.12))
            )
        } else if current.isFinal {
            Text(MenubarModel.finalStatusText(for: current))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    Capsule()
                        .fill(Color.primary.opacity(0.06))
                )
        } else {
            Text("Tip-off · \(GameTimeFormatter.formattedScheduledTime(for: current))")
                .font(.caption2.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    Capsule()
                        .fill(Color.primary.opacity(0.06))
                )
        }
    }

    // MARK: - Scheduled Matchup Preview

    @ViewBuilder
    private func scheduledBody(barColors: (away: Color, home: Color)) -> some View {
        let awayStanding = model.standingsByTeamId[game.awayTeam.teamId]
        let homeStanding = model.standingsByTeamId[game.homeTeam.teamId]

        if model.isLoadingDetail && awayStanding == nil && homeStanding == nil {
            loadingCard("Loading matchup preview…")
        } else if let error = model.detailError, awayStanding == nil && homeStanding == nil {
            errorCard(message: error)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text("Matchup Preview")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                standingRow(team: game.awayTeam, standing: awayStanding, barColor: barColors.away)
                Divider()
                standingRow(team: game.homeTeam, standing: homeStanding, barColor: barColors.home)
            }
            .padding(12)
            .background(cardBackground(isLive: false))
            .overlay(cardBorder(isLive: false))
        }
    }

    private func standingRow(team: GameTeam, standing: StandingEntry?, barColor: Color) -> some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(barColor)
                .frame(width: 3, height: 28)
                .overlay(
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5)
                )

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(team.teamTricode)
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
                        Text("Record unavailable")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                if let standing {
                    HStack(spacing: 8) {
                        if !standing.l10.isEmpty {
                            Text("L10 \(standing.l10)")
                                .font(.caption2)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        if !standing.currentStreak.isEmpty {
                            let isWinStreak = standing.currentStreak.uppercased().hasPrefix("W")
                            Text("Streak \(standing.currentStreak)")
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
            loadingCard("Loading box score…")
        } else if let error = model.detailError, model.detailBoxScore == nil {
            errorCard(message: error)
        } else if let box = model.detailBoxScore {
            quarterScoresCard(box: box, barColors: barColors)
            teamComparisonCard(box: box, barColors: barColors)
            topPerformersCard(box: box, barColors: barColors)
        }
    }

    private func quarterScoresCard(box: BoxScoreGame, barColors: (away: Color, home: Color)) -> some View {
        let maxPeriod = max(
            4,
            box.awayTeam.periods.map(\.period).max() ?? 0,
            box.homeTeam.periods.map(\.period).max() ?? 0
        )
        let periodIndices = Array(1...maxPeriod)

        return VStack(alignment: .leading, spacing: 6) {
            Text("Scoring by Quarter")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            HStack(spacing: 4) {
                Text("TEAM")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .frame(width: 48, alignment: .leading)

                ForEach(periodIndices, id: \.self) { periodNum in
                    let isCurrent = box.gameStatus == 2 && box.period == periodNum
                    Text(periodLabel(for: periodNum))
                        .font(.caption2.weight(isCurrent ? .bold : .semibold))
                        .foregroundStyle(isCurrent ? .red : .secondary)
                        .frame(maxWidth: .infinity)
                }

                Text("T")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 30, alignment: .trailing)
            }

            quarterTeamRow(
                team: box.awayTeam,
                periodIndices: periodIndices,
                currentPeriod: box.gameStatus == 2 ? box.period : 0,
                isWinner: box.gameStatus == 3 && box.awayTeam.score > box.homeTeam.score,
                barColor: barColors.away
            )

            quarterTeamRow(
                team: box.homeTeam,
                periodIndices: periodIndices,
                currentPeriod: box.gameStatus == 2 ? box.period : 0,
                isWinner: box.gameStatus == 3 && box.homeTeam.score > box.awayTeam.score,
                barColor: barColors.home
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
        isWinner: Bool,
        barColor: Color
    ) -> some View {
        HStack(spacing: 4) {
            HStack(spacing: 5) {
                RoundedRectangle(cornerRadius: 1, style: .continuous)
                    .fill(barColor)
                    .frame(width: 2.5, height: 11)
                Text(team.teamTricode)
                    .font(.system(.caption, design: .rounded, weight: .bold))
            }
            .frame(width: 48, alignment: .leading)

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

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 1, style: .continuous)
                        .fill(barColors.away)
                        .frame(width: 3, height: 10)
                        .overlay(
                            RoundedRectangle(cornerRadius: 1, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5)
                        )
                    Text(box.awayTeam.teamTricode)
                        .font(.caption2.weight(.bold))
                }
                Spacer()
                Text("Team Stats")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                HStack(spacing: 4) {
                    Text(box.homeTeam.teamTricode)
                        .font(.caption2.weight(.bold))
                    RoundedRectangle(cornerRadius: 1, style: .continuous)
                        .fill(barColors.home)
                        .frame(width: 3, height: 10)
                        .overlay(
                            RoundedRectangle(cornerRadius: 1, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5)
                        )
                }
            }

            statRow(
                label: "FG%",
                awayText: formatPercentage(awayStats?.fieldGoalsPercentage),
                homeText: formatPercentage(homeStats?.fieldGoalsPercentage),
                awayValue: awayStats?.fieldGoalsPercentage ?? 0,
                homeValue: homeStats?.fieldGoalsPercentage ?? 0,
                higherIsBetter: true,
                awayColor: barColors.away,
                homeColor: barColors.home
            )

            statRow(
                label: "3P%",
                awayText: formatPercentage(awayStats?.threePointersPercentage),
                homeText: formatPercentage(homeStats?.threePointersPercentage),
                awayValue: awayStats?.threePointersPercentage ?? 0,
                homeValue: homeStats?.threePointersPercentage ?? 0,
                higherIsBetter: true,
                awayColor: barColors.away,
                homeColor: barColors.home
            )

            statRow(
                label: "REB",
                awayText: awayStats?.reboundsTotal.map(String.init) ?? "–",
                homeText: homeStats?.reboundsTotal.map(String.init) ?? "–",
                awayValue: Double(awayStats?.reboundsTotal ?? 0),
                homeValue: Double(homeStats?.reboundsTotal ?? 0),
                higherIsBetter: true,
                awayColor: barColors.away,
                homeColor: barColors.home
            )

            statRow(
                label: "TO",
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
        let awayRatio = total > 0 ? max(0, awayValue) / total : 0.5

        return VStack(spacing: 3) {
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
                let gap: CGFloat = 2
                let usable = max(0, geo.size.width - gap)
                let leftWidth = usable * CGFloat(awayRatio)
                let rightWidth = max(0, usable - leftWidth)

                HStack(spacing: gap) {
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(awayColor.opacity(awayBetter || awayValue == homeValue ? 0.9 : 0.45))
                        .frame(width: leftWidth, height: 3)

                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(homeColor.opacity(homeBetter || awayValue == homeValue ? 0.9 : 0.45))
                        .frame(width: rightWidth, height: 3)
                }
            }
            .frame(height: 3)
        }
    }

    private func formatPercentage(_ value: Double?) -> String {
        guard let value else { return "–" }
        let percent = value <= 1.0 ? value * 100.0 : value
        return "\(Int(percent.rounded()))%"
    }

    private func topPerformersCard(box: BoxScoreGame, barColors: (away: Color, home: Color)) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Top Performers")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            teamPerformersSection(team: box.awayTeam, barColor: barColors.away)
            Divider()
            teamPerformersSection(team: box.homeTeam, barColor: barColors.home)
        }
        .padding(12)
        .background(cardBackground(isLive: false))
        .overlay(cardBorder(isLive: false))
    }

    private func teamPerformersSection(team: BoxScoreTeam, barColor: Color) -> some View {
        let leaders = team.topPerformers

        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 1, style: .continuous)
                    .fill(barColor)
                    .frame(width: 3, height: 12)
                Text(team.teamTricode)
                    .font(.system(.caption, design: .rounded, weight: .bold))

                Spacer()

                Text("PTS")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .frame(width: 28, alignment: .trailing)
                Text("REB")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .frame(width: 28, alignment: .trailing)
                Text("AST")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .frame(width: 28, alignment: .trailing)
            }

            if leaders.isEmpty {
                Text("No player stats available yet.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(leaders) { player in
                    HStack(spacing: 6) {
                        Text(player.displayName)
                            .font(.caption)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        Text("\(player.statistics.points)")
                            .font(.caption.weight(.bold))
                            .monospacedDigit()
                            .frame(width: 28, alignment: .trailing)

                        Text("\(player.statistics.reboundsTotal)")
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 28, alignment: .trailing)

                        Text("\(player.statistics.assists)")
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 28, alignment: .trailing)
                    }
                }
            }
        }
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
            Text("Unable to load game details")
                .font(.subheadline.weight(.semibold))
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                Button("Retry") {
                    model.retryDetailLoad()
                }
                .controlSize(.small)

                Button("Back") {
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
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(Color(nsColor: .controlBackgroundColor))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isLive ? Color.red.opacity(0.05) : Color.clear)
            )
    }

    private func cardBorder(isLive: Bool) -> some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(
                isLive ? Color.red.opacity(0.28) : Color.primary.opacity(0.08),
                lineWidth: 1
            )
    }
}
