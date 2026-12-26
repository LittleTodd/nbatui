import AppKit
import SwiftUI

struct TeamHubView: View {
    @Bindable var model: MenubarModel
    let team: TeamRef
    var initialTab: TeamHubTab = .overview

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var teamHubTabNamespace
    @State private var rosterExpanded: Bool = false
    @State private var rankBarsRevealed: Bool = false

    private var l10n: L10n { L10n(model.appLanguage) }
    private var typography: AppTypography { AppTypography(theme: model.fontTheme, language: model.appLanguage) }
    private var palette: AppPalette { AppPalette(colorScheme: colorScheme) }
    private var standing: StandingEntry? { model.standingsByTeamId[team.teamId] }
    private var prismColor: Color { AppPalette.prismTintColor(forTricode: team.resolvedTricode) }
    private var selectedTab: TeamHubTab { model.teamHub.selectedTab }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            headerBar
            heroCard
            tabBar
            tabContent
        }
        .onAppear {
            model.teamHub.selectedTab = initialTab
            rosterExpanded = false
            rankBarsRevealed = reduceMotion
            if model.teamHub.selectedTeam?.teamId != team.teamId {
                Task { await model.teamHub.load(team: team) }
            }
        }
        .onChange(of: team.teamId) { _, _ in
            rosterExpanded = false
            rankBarsRevealed = reduceMotion
        }
        .background { tabKeyboardShortcuts }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 6) {
            Button {
                model.popRoute()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 10, weight: .bold))
                    Text(l10n.t("Back", "返回"))
                        .font(.caption.weight(.semibold))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .frame(minHeight: 28)
            }
            .buttonStyle(TeamHubGlassCapsuleButtonStyle())
            .keyboardShortcut(.escape, modifiers: [])
            .help(l10n.t("Back", "返回"))

            Spacer()

            let isFavorite = model.isFavoriteTeam(team)
            Button {
                model.toggleFavoriteTeam(for: team)
            } label: {
                Image(systemName: isFavorite ? "star.fill" : "star")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(isFavorite ? Color.yellow : palette.primaryText)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(TeamHubGlassCapsuleButtonStyle())
            .help(
                isFavorite
                    ? l10n.t("Remove favourite team", "取消主队")
                    : l10n.t("Set as favourite team", "设为主队")
            )
        }
    }

    // MARK: - Hero

    private var heroCard: some View {
        let info = model.teamHub.info
        let background = info?.background
        let season = info?.seasonInfo
        let record = standing?.recordText
            ?? {
                if let wins = season?.wins, let losses = season?.losses {
                    return "\(wins)-\(losses)"
                }
                return nil
            }()
        let confRank = standing?.conferenceRankText
            ?? {
                guard let rank = season?.confRank, rank > 0 else { return nil }
                let conf = season?.conference ?? standing?.conference ?? ""
                return conf.isEmpty ? "#\(rank)" : "#\(rank) \(conf)"
            }()
        let divRank: String? = {
            if let standing, let text = standing.divisionRankText { return text }
            guard let rank = season?.divRank, rank > 0 else { return nil }
            let division = season?.division ?? standing?.division ?? ""
            return division.isEmpty ? "#\(rank)" : "#\(rank) \(division)"
        }()
        let streak = preferredStreak
        let homeRecord = standing?.homeRecord.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let roadRecord = standing?.roadRecord.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let l10 = standing?.l10.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let championshipCount = info?.championships.count ?? 0
        let coach = background?.headCoach ?? model.teamHub.roster?.headCoach?.name
        let founded = background?.yearFounded
        let titleName = resolvedFullName(info: info)

        return ZStack(alignment: .trailing) {
            TeamLogoView(tricode: team.resolvedTricode, size: 92)
                .opacity(colorScheme == .dark ? 0.16 : 0.12)
                .rotationEffect(.degrees(-16))
                .offset(x: 18, y: 8)
                .allowsHitTesting(false)

            HStack(alignment: .center, spacing: 12) {
                TeamLogoView(tricode: team.resolvedTricode, size: 52)

                VStack(alignment: .leading, spacing: 5) {
                    Text(titleName)
                        .font(typography.teamName(size: 15, weight: .bold))
                        .foregroundStyle(palette.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)

                    HStack(spacing: 6) {
                        if let record {
                            Text(record)
                                .font(typography.score(size: 13, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(palette.primaryText)
                        }
                        if let confRank {
                            Text(confRank)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(palette.secondaryText)
                        }
                        if let divRank {
                            Text(divRank)
                                .font(.caption2)
                                .foregroundStyle(palette.tertiaryText)
                        }
                    }

                    HStack(spacing: 6) {
                        if let streak, !streak.isEmpty {
                            streakPill(streak)
                        }
                        if !homeRecord.isEmpty {
                            metaCapsule("\(l10n.t("Home", "主场")) \(homeRecord)")
                        }
                        if !roadRecord.isEmpty {
                            metaCapsule("\(l10n.t("Road", "客场")) \(roadRecord)")
                        }
                        if !l10.isEmpty {
                            metaCapsule("\(l10n.t("L10", "近10")) \(l10)")
                        }
                    }

                    HStack(spacing: 6) {
                        if championshipCount > 0 {
                            metaCapsule("🏆 \(championshipCount)")
                        }
                        if let coach, !coach.isEmpty {
                            metaCapsule(coach)
                        }
                        if let founded {
                            metaCapsule("\(l10n.t("Est.", "成立")) \(founded)")
                        }
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
        .frame(maxWidth: .infinity, minHeight: 118, alignment: .leading)
        .background(heroBackground)
        .overlay(heroBorder)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var preferredStreak: String? {
        if let standingStreak = standing?.currentStreak.trimmingCharacters(in: .whitespacesAndNewlines),
           !standingStreak.isEmpty {
            return standingStreak
        }
        guard let gamelog = model.teamHub.gamelog,
              let type = gamelog.streakType?.trimmingCharacters(in: .whitespacesAndNewlines),
              !type.isEmpty,
              let count = gamelog.streak,
              count > 0 else {
            return nil
        }
        return "\(type) \(count)"
    }

    private func resolvedFullName(info: TeamInfo?) -> String {
        if let city = info?.seasonInfo.teamCity, let name = info?.seasonInfo.teamName,
           !city.isEmpty, !name.isEmpty {
            return "\(city) \(name)"
        }
        if let city = info?.background.city, let nickname = info?.background.nickname,
           !city.isEmpty, !nickname.isEmpty {
            return "\(city) \(nickname)"
        }
        return team.fullName
    }

    private var heroBackground: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        let alpha: Double = colorScheme == .dark ? 0.55 : 0.30
        return ZStack {
            if colorScheme == .light {
                shape.fill(.ultraThinMaterial)
            }
            shape.fill(palette.surfaceFill())
            shape.fill(
                LinearGradient(
                    colors: [
                        prismColor.opacity(alpha),
                        prismColor.opacity(alpha * 0.42),
                        prismColor.opacity(colorScheme == .dark ? 0.10 : 0.08)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            if colorScheme == .light {
                shape.fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.28), Color.white.opacity(0.04)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
        }
    }

    private var heroBorder: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .strokeBorder(
                LinearGradient(
                    colors: [
                        prismColor.opacity(colorScheme == .dark ? 0.55 : 0.38),
                        Color.white.opacity(colorScheme == .dark ? 0.16 : 0.70)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1
            )
    }

    private func streakPill(_ streak: String) -> some View {
        let isWin = streak.uppercased().hasPrefix("W")
        return Text(streak)
            .font(.system(size: 10, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(isWin ? Color.green : Color.red)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                Capsule()
                    .fill((isWin ? Color.green : Color.red).opacity(colorScheme == .dark ? 0.18 : 0.12))
            )
    }

    private func metaCapsule(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .medium))
            .foregroundStyle(palette.secondaryText)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(
                Capsule()
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.06))
            )
    }

    // MARK: - Tabs

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(TeamHubTab.allCases) { tab in
                let isSelected = selectedTab == tab
                Button {
                    selectTab(tab)
                } label: {
                    Text(tabTitle(tab))
                        .font(typography.ui(size: 11.5, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? .primary : .secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(colorScheme == .dark ? Color.white.opacity(0.16) : Color.white.opacity(0.85))
                                    .matchedGeometryEffect(id: "teamHubTab", in: teamHubTabNamespace)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(colorScheme == .dark ? Color.black.opacity(0.26) : Color.primary.opacity(0.07))
        )
    }

    private func tabTitle(_ tab: TeamHubTab) -> String {
        switch tab {
        case .overview: return l10n.t("Overview", "概览")
        case .roster: return l10n.t("Roster", "阵容")
        case .franchise: return l10n.t("Franchise", "球队资料")
        }
    }

    private func selectTab(_ tab: TeamHubTab) {
        if reduceMotion {
            model.setTeamHubTab(tab)
        } else {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                model.setTeamHubTab(tab)
            }
        }
    }

    private var tabKeyboardShortcuts: some View {
        ZStack {
            Button("") { selectTab(.overview) }
                .keyboardShortcut("1", modifiers: [])
            Button("") { selectTab(.roster) }
                .keyboardShortcut("2", modifiers: [])
            Button("") { selectTab(.franchise) }
                .keyboardShortcut("3", modifiers: [])
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .allowsHitTesting(false)
    }

    // MARK: - Tab Content

    private var tabContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                switch selectedTab {
                case .overview:
                    overviewTab
                case .roster:
                    rosterTab
                case .franchise:
                    franchiseTab
                }
            }
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .frame(height: 292)
        .mask {
            VStack(spacing: 0) {
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 18)
            }
        }
    }

    // MARK: - Overview

    @ViewBuilder
    private var overviewTab: some View {
        switch model.teamHub.gamelogState {
        case .idle, .loading:
            if model.teamHub.gamelog == nil {
                TeamHubOverviewSkeleton()
            } else {
                overviewContent
            }
        case .unavailable:
            unavailableCard(
                title: l10n.t("Recent games unavailable", "暂无近期战绩"),
                retry: { Task { await model.retryTeamHubGamelog() } }
            )
            ranksSection
        case let .failed(message):
            failedCard(
                title: l10n.t("Unable to load recent games", "无法加载近期战绩"),
                message: message,
                retry: { Task { await model.retryTeamHubGamelog() } }
            )
            ranksSection
        case .ready:
            overviewContent
        }
    }

    private var overviewContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            formCard
            gamelogCard
            ranksSection
        }
    }

    private var formCard: some View {
        let games = model.teamHub.gamelog?.recentFormOldestToNewest ?? []
        return VStack(alignment: .leading, spacing: 8) {
            Text(l10n.t("Recent Form", "近期状态"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            if games.isEmpty {
                Text(l10n.t("No recent results", "暂无近期赛果"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                HStack(spacing: 5) {
                    ForEach(games) { game in
                        Text(game.isWin ? "W" : (game.isLoss ? "L" : "·"))
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 16, height: 16)
                            .background(
                                Circle()
                                    .fill(game.isWin ? Color.green : (game.isLoss ? Color.red : Color.secondary))
                            )
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(12)
        .background(sectionCardBackground)
        .overlay(sectionCardBorder)
    }

    private var gamelogCard: some View {
        let games = model.teamHub.gamelog?.games ?? []
        return VStack(alignment: .leading, spacing: 8) {
            Text(l10n.t("Game Log", "比赛记录"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            if games.isEmpty {
                Text(l10n.t("No completed games yet", "暂无已结束比赛"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(games.enumerated()), id: \.element.id) { index, game in
                        gamelogRow(game)
                        if index < games.count - 1 {
                            Divider().opacity(colorScheme == .dark ? 0.28 : 0.50)
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(sectionCardBackground)
        .overlay(sectionCardBorder)
    }

    private func gamelogRow(_ game: TeamGamelogGame) -> some View {
        Button {
            if let stub = TeamGamelogFormatting.stubGame(from: game, team: team) {
                model.openGameDetail(stub)
            }
        } label: {
            HStack(spacing: 8) {
                Text(TeamGamelogFormatting.displayDate(game.date, locale: model.appLanguage.locale))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .frame(width: 46, alignment: .leading)

                Text(TeamGamelogFormatting.matchupLabel(for: game, l10n: l10n))
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text(game.scoreText)
                    .font(typography.score(size: 11.5, weight: .semibold))
                    .monospacedDigit()
                    .frame(width: 52, alignment: .trailing)

                Text(game.isWin ? "W" : (game.isLoss ? "L" : "–"))
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 18, height: 16)
                    .background(
                        Capsule()
                            .fill(game.isWin ? Color.green : (game.isLoss ? Color.red : Color.secondary))
                    )

                Text(TeamGamelogFormatting.shootingSummary(for: game))
                    .font(.system(size: 9.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 78, alignment: .trailing)
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pointerStyle(.link)
        .disabled(game.gameId.isEmpty)
        .help(l10n.t("Open game details", "查看比赛详情"))
    }

    @ViewBuilder
    private var ranksSection: some View {
        switch model.teamHub.infoState {
        case .idle, .loading:
            if model.teamHub.info?.seasonRanks.isEmpty != false {
                TeamHubRanksSkeleton()
            } else {
                ranksCard
            }
        case .unavailable, .failed:
            EmptyView()
        case .ready:
            ranksCard
        }
    }

    @ViewBuilder
    private var ranksCard: some View {
        if let ranks = model.teamHub.info?.seasonRanks, !ranks.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(l10n.t("League Ranks", "联盟排名"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                rankBar(label: l10n.t("PTS", "得分"), rank: ranks.ptsRank, value: ranks.ptsPg, lowerIsBetter: false)
                rankBar(label: l10n.t("REB", "篮板"), rank: ranks.rebRank, value: ranks.rebPg, lowerIsBetter: false)
                rankBar(label: l10n.t("AST", "助攻"), rank: ranks.astRank, value: ranks.astPg, lowerIsBetter: false)
                rankBar(label: l10n.t("OPP PTS", "失分"), rank: ranks.oppPtsRank, value: ranks.oppPtsPg, lowerIsBetter: true)
            }
            .padding(12)
            .background(sectionCardBackground)
            .overlay(sectionCardBorder)
            .onAppear {
                if reduceMotion {
                    rankBarsRevealed = true
                } else if !rankBarsRevealed {
                    withAnimation(.easeOut(duration: 0.42)) {
                        rankBarsRevealed = true
                    }
                }
            }
        }
    }

    private func rankBar(label: String, rank: Int?, value: Double?, lowerIsBetter: Bool) -> some View {
        let resolvedRank = rank ?? 0
        let fill = resolvedRank > 0 ? CGFloat(31 - resolvedRank) / 30.0 : 0
        let progress = (reduceMotion || rankBarsRevealed) ? fill : 0
        let valueText: String = {
            guard let value else { return "–" }
            return String(format: "%.1f", value)
        }()

        return VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(label)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(valueText)
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                Text(resolvedRank > 0 ? "#\(resolvedRank)" : "–")
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 28, alignment: .trailing)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.07))
                    Capsule()
                        .fill(prismColor.opacity(lowerIsBetter ? 0.78 : 0.90))
                        .frame(width: max(0, geo.size.width * progress))
                }
            }
            .frame(height: 5)
        }
    }

    // MARK: - Roster

    @ViewBuilder
    private var rosterTab: some View {
        switch model.teamHub.rosterState {
        case .idle, .loading:
            if model.teamHub.roster == nil {
                TeamHubRosterSkeleton()
            } else {
                rosterContent
            }
        case .unavailable:
            unavailableCard(
                title: l10n.t("Roster unavailable", "暂无阵容数据"),
                retry: { Task { await model.retryTeamHubRoster() } }
            )
        case let .failed(message):
            failedCard(
                title: l10n.t("Unable to load roster", "无法加载阵容"),
                message: message,
                retry: { Task { await model.retryTeamHubRoster() } }
            )
        case .ready:
            rosterContent
        }
    }

    private var rosterContent: some View {
        let players = model.teamHub.roster?.sortedByMinutes ?? []
        let visible = rosterExpanded ? players : Array(players.prefix(8))
        let usesStats = players.contains(where: \.hasSeasonStats)

        return VStack(alignment: .leading, spacing: 8) {
            rosterHeader(usesStats: usesStats)

            ForEach(visible) { player in
                rosterRow(player, usesStats: usesStats)
            }

            if players.count > 8 {
                Button {
                    if reduceMotion {
                        rosterExpanded.toggle()
                    } else {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            rosterExpanded.toggle()
                        }
                    }
                } label: {
                    Text(rosterExpanded ? l10n.t("Show less", "收起") : l10n.t("Show all", "显示全部"))
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                .foregroundStyle(palette.cobaltAccent)
            }

            if let coachesLine = coachesSummary {
                Text(coachesLine)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
            }
        }
        .padding(12)
        .background(sectionCardBackground)
        .overlay(sectionCardBorder)
    }

    private func rosterHeader(usesStats: Bool) -> some View {
        HStack(spacing: 4) {
            Text("#")
                .frame(width: 18, alignment: .center)
            Text(l10n.t("NAME", "球员"))
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(l10n.t("POS", "位置"))
                .frame(width: 28, alignment: .center)
            if usesStats {
                Text(l10n.t("MIN", "时间")).frame(width: 28, alignment: .trailing)
                Text(l10n.t("PPG", "得分")).frame(width: 28, alignment: .trailing)
                Text(l10n.t("RPG", "篮板")).frame(width: 28, alignment: .trailing)
                Text(l10n.t("APG", "助攻")).frame(width: 28, alignment: .trailing)
                Text(l10n.t("FG%", "投篮")).frame(width: 32, alignment: .trailing)
            } else {
                Text(l10n.t("HT", "身高")).frame(width: 36, alignment: .trailing)
                Text(l10n.t("WT", "体重")).frame(width: 28, alignment: .trailing)
                Text(l10n.t("AGE", "年龄")).frame(width: 26, alignment: .trailing)
                Text(l10n.t("EXP", "经验")).frame(width: 28, alignment: .trailing)
            }
        }
        .font(.system(size: 9, weight: .semibold))
        .foregroundStyle(.tertiary)
    }

    private func rosterRow(_ player: TeamRosterPlayer, usesStats: Bool) -> some View {
        HStack(spacing: 4) {
            Text(player.num.isEmpty ? "–" : player.num)
                .font(.caption2.weight(.semibold))
                .monospacedDigit()
                .frame(width: 18, alignment: .center)
            Text(player.name)
                .font(.caption.weight(.medium))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(player.position.isEmpty ? "–" : player.position)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .frame(width: 28, alignment: .center)

            if usesStats {
                Text(formatOptional(player.stats?.min, digits: 1))
                    .frame(width: 28, alignment: .trailing)
                Text(formatOptional(player.stats?.ppg, digits: 1))
                    .fontWeight(.semibold)
                    .frame(width: 28, alignment: .trailing)
                Text(formatOptional(player.stats?.rpg, digits: 1))
                    .frame(width: 28, alignment: .trailing)
                Text(formatOptional(player.stats?.apg, digits: 1))
                    .frame(width: 28, alignment: .trailing)
                Text(formatPct(player.stats?.fgPct))
                    .frame(width: 32, alignment: .trailing)
            } else {
                Text(player.height ?? "–")
                    .frame(width: 36, alignment: .trailing)
                Text(player.weight ?? "–")
                    .frame(width: 28, alignment: .trailing)
                Text(player.age.map(String.init) ?? "–")
                    .frame(width: 26, alignment: .trailing)
                Text(player.exp ?? "–")
                    .frame(width: 28, alignment: .trailing)
            }
        }
        .font(.caption2)
        .monospacedDigit()
        .padding(.vertical, 3)
    }

    private var coachesSummary: String? {
        guard let coaches = model.teamHub.roster?.coaches, !coaches.isEmpty else {
            if let coach = model.teamHub.info?.background.headCoach, !coach.isEmpty {
                return "\(l10n.t("Head Coach", "主教练")): \(coach)"
            }
            return nil
        }
        let head = coaches.first(where: { !$0.isAssistant })?.name
            ?? model.teamHub.info?.background.headCoach
        let assistants = coaches.filter(\.isAssistant).map(\.name).filter { !$0.isEmpty }
        var parts: [String] = []
        if let head, !head.isEmpty {
            parts.append("\(l10n.t("Head Coach", "主教练")): \(head)")
        }
        if !assistants.isEmpty {
            parts.append("\(l10n.t("Assistants", "助理教练")): \(assistants.joined(separator: ", "))")
        }
        return parts.isEmpty ? nil : parts.joined(separator: "  ·  ")
    }

    // MARK: - Franchise

    @ViewBuilder
    private var franchiseTab: some View {
        switch model.teamHub.infoState {
        case .idle, .loading:
            if model.teamHub.info == nil || model.teamHub.info?.isUnavailable == true {
                TeamHubFranchiseSkeleton()
            } else {
                franchiseContent
            }
        case .unavailable:
            unavailableCard(
                title: l10n.t("Franchise info unavailable", "暂无球队资料"),
                retry: { Task { await model.retryTeamHubInfo() } }
            )
        case let .failed(message):
            failedCard(
                title: l10n.t("Unable to load franchise info", "无法加载球队资料"),
                message: message,
                retry: { Task { await model.retryTeamHubInfo() } }
            )
        case .ready:
            franchiseContent
        }
    }

    private var franchiseContent: some View {
        let info = model.teamHub.info
        let background = info?.background
        return VStack(alignment: .leading, spacing: 10) {
            franchiseGrid(background: background)
            titlesCard(info: info)
            retiredCard(info: info)
            hofCard(info: info)
        }
    }

    private func franchiseGrid(background: TeamBackground?) -> some View {
        let arena: String = {
            guard let name = background?.arena, !name.isEmpty else { return "–" }
            if let capacity = background?.arenaCapacity, capacity > 0 {
                return "\(name) · \(capacity.formatted())"
            }
            return name
        }()

        return VStack(alignment: .leading, spacing: 8) {
            Text(l10n.t("Club Info", "球队信息"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                infoCell(label: l10n.t("Arena", "主场馆"), value: arena)
                infoCell(label: l10n.t("Founded", "成立"), value: background?.yearFounded.map(String.init) ?? "–")
                infoCell(label: l10n.t("GM", "总经理"), value: background?.gm ?? "–")
                infoCell(label: l10n.t("Owner", "老板"), value: background?.owner ?? "–")
                infoCell(label: l10n.t("G-League", "发展联盟"), value: background?.dLeagueAffiliate ?? "–")
                infoCell(label: l10n.t("Head Coach", "主教练"), value: background?.headCoach ?? "–")
            }
        }
        .padding(12)
        .background(sectionCardBackground)
        .overlay(sectionCardBorder)
    }

    private func infoCell(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.tertiary)
            Text(value.isEmpty ? "–" : value)
                .font(.caption.weight(.medium))
                .foregroundStyle(palette.primaryText)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.04))
        )
    }

    private func titlesCard(info: TeamInfo?) -> some View {
        let championships = info?.championships ?? []
        let confCount = info?.confTitles.count ?? 0
        let divCount = info?.divTitles.count ?? 0

        return VStack(alignment: .leading, spacing: 8) {
            Text(l10n.t("Honours", "荣誉"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            if championships.isEmpty && confCount == 0 && divCount == 0 {
                Text(l10n.t("No recorded titles", "暂无冠军记录"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                if !championships.isEmpty {
                    TeamHubChipFlow(spacing: 6) {
                        ForEach(championships) { award in
                            Text("🏆 \(award.year)")
                                .font(.system(size: 10, weight: .semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule()
                                        .fill(prismColor.opacity(colorScheme == .dark ? 0.22 : 0.14))
                                )
                        }
                    }
                }

                HStack(spacing: 8) {
                    metaCapsule("\(l10n.t("Conf. titles", "分区冠军")) \(confCount)")
                    metaCapsule("\(l10n.t("Div. titles", "赛区冠军")) \(divCount)")
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(12)
        .background(sectionCardBackground)
        .overlay(sectionCardBorder)
    }

    private func retiredCard(info: TeamInfo?) -> some View {
        let retired = info?.retiredNumbers ?? []
        return VStack(alignment: .leading, spacing: 8) {
            Text(l10n.t("Retired Numbers", "退役号码"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            if retired.isEmpty {
                Text(l10n.t("No retired numbers", "暂无退役号码"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                TeamHubChipFlow(spacing: 8) {
                    ForEach(retired) { item in
                        VStack(spacing: 3) {
                            Text(item.jersey.isEmpty ? "–" : item.jersey)
                                .font(typography.score(size: 13, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 34, height: 38)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(prismColor.opacity(0.92))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder(Color.white.opacity(0.28), lineWidth: 1)
                                )
                            Text(item.player)
                                .font(.system(size: 8.5, weight: .medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .frame(width: 58)
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(sectionCardBackground)
        .overlay(sectionCardBorder)
    }

    private func hofCard(info: TeamInfo?) -> some View {
        let members = info?.hallOfFame ?? []
        return VStack(alignment: .leading, spacing: 8) {
            Text(l10n.t("Hall of Fame", "名人堂"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            if members.isEmpty {
                Text(l10n.t("No Hall of Fame members listed", "暂无名人堂成员"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                TeamHubChipFlow(spacing: 6) {
                    ForEach(members) { member in
                        Text(member.year.map { "\(member.player) · \($0)" } ?? member.player)
                            .font(.system(size: 10, weight: .medium))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                Capsule()
                                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.06))
                            )
                    }
                }
            }
        }
        .padding(12)
        .background(sectionCardBackground)
        .overlay(sectionCardBorder)
    }

    // MARK: - Shared chrome

    private var sectionCardBackground: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return ZStack {
            if colorScheme == .light {
                shape.fill(.ultraThinMaterial)
            }
            shape.fill(palette.surfaceFill())
            if colorScheme == .light {
                shape.fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.24), Color.white.opacity(0.02)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
        }
        .clipShape(shape)
    }

    private var sectionCardBorder: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return Group {
            if colorScheme == .light {
                shape.strokeBorder(palette.lightGlacierRimGradient(), lineWidth: 1)
            } else {
                shape.strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
            }
        }
    }

    private func unavailableCard(title: String, retry: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
            Text(l10n.t("The data service returned an empty payload.", "数据服务返回了空数据。"))
                .font(.caption)
                .foregroundStyle(.secondary)
            Button(l10n.t("Retry", "重试"), action: retry)
                .controlSize(.small)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(sectionCardBackground)
        .overlay(sectionCardBorder)
    }

    private func failedCard(title: String, message: String, retry: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
            Button(l10n.t("Retry", "重试"), action: retry)
                .controlSize(.small)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(sectionCardBackground)
        .overlay(sectionCardBorder)
    }

    private func formatOptional(_ value: Double?, digits: Int) -> String {
        guard let value else { return "–" }
        return String(format: "%.\(digits)f", value)
    }

    private func formatPct(_ value: Double?) -> String {
        guard let value else { return "–" }
        let percent = value <= 1.0 ? value * 100.0 : value
        return String(format: "%.1f", percent)
    }
}

private struct TeamHubGlassCapsuleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                Capsule()
                    .fill(Color.primary.opacity(configuration.isPressed ? 0.16 : 0.0))
            )
            .contentShape(.capsule)
            .glassEffect(.regular, in: .capsule)
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
    }
}

private struct TeamHubChipFlow<Content: View>: View {
    var spacing: CGFloat = 6
    @ViewBuilder var content: () -> Content

    var body: some View {
        TeamHubFlowLayout(spacing: spacing) {
            content()
        }
    }
}

private struct TeamHubFlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(proposal: proposal, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(proposal: proposal, subviews: subviews)
        for (index, origin) in result.origins.enumerated() {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y),
                proposal: .unspecified
            )
        }
    }

    private func arrange(proposal: ProposedViewSize, subviews: Subviews) -> (size: CGSize, origins: [CGPoint]) {
        let maxWidth = proposal.width ?? 376
        var origins: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxX: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            origins.append(CGPoint(x: x, y: y))
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
            maxX = max(maxX, x - spacing)
        }

        return (CGSize(width: max(maxX, maxWidth), height: y + rowHeight), origins)
    }
}
