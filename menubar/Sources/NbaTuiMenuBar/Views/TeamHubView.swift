import AppKit
import SwiftUI

struct TeamHubView: View {
    @Bindable var model: MenubarModel
    @Bindable var presentationState: TeamHubPresentationState
    var panelWidth: CGFloat = 340
    var panelHeight: CGFloat = 352
    var onClose: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var teamHubTabNamespace
    @State private var rosterExpanded: Bool = false
    @State private var rankBarsRevealed: Bool = false
    @State private var hoveredFormGameId: String?

    private var l10n: L10n { L10n(model.appLanguage) }
    private var typography: AppTypography { AppTypography(theme: model.fontTheme, language: model.appLanguage) }
    private var palette: AppPalette { AppPalette(colorScheme: colorScheme) }
    private var team: TeamRef? { model.teamHub.selectedTeam }
    private var standing: StandingEntry? {
        guard let team else { return nil }
        return model.standingsByTeamId[team.teamId]
    }
    private var prismColor: Color {
        AppPalette.prismTintColor(forTricode: team?.resolvedTricode ?? "")
    }
    private var selectedTab: TeamHubTab { model.teamHub.selectedTab }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)

        VStack(alignment: .leading, spacing: 8) {
            if let team {
                heroCard(team: team)
                tabBar
                tabContent
            }
        }
        .padding(12)
        .frame(width: panelWidth, height: panelHeight, alignment: .top)
        .background(
            ZStack {
                shape.fill(.ultraThinMaterial)
                palette.panelBackdrop
            }
        )
        .overlay(
            Group {
                if colorScheme == .dark {
                    shape.strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
                } else {
                    shape.strokeBorder(palette.lightGlacierRimGradient(), lineWidth: 1)
                }
            }
        )
        .clipShape(shape)
        .shadow(
            color: Color.black.opacity(colorScheme == .dark ? 0.36 : 0.16),
            radius: 12,
            x: 0,
            y: 6
        )
        .scaleEffect(presentationState.isPresented ? 1.0 : (reduceMotion ? 1.0 : 0.96))
        .opacity(presentationState.isPresented ? 1.0 : 0.0)
        .onAppear {
            rosterExpanded = false
            rankBarsRevealed = reduceMotion
            hoveredFormGameId = nil
        }
        .onChange(of: team?.teamId) { _, _ in
            rosterExpanded = false
            rankBarsRevealed = reduceMotion
            hoveredFormGameId = nil
        }
        .onExitCommand(perform: onClose)
        .background { tabKeyboardShortcuts }
    }

    // MARK: - Hero

    private func heroCard(team: TeamRef) -> some View {
        let info = model.teamHub.info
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
        let championshipCount = info?.championships.count ?? 0
        let titleName = resolvedFullName(info: info, team: team)
        let rankLine = [record, confRank, divRank].compactMap { $0 }.joined(separator: " · ")
        let isFavorite = model.isFavoriteTeam(team)

        return ZStack(alignment: .topTrailing) {
            TeamLogoView(tricode: team.resolvedTricode, size: 78)
                .opacity(colorScheme == .dark ? 0.16 : 0.12)
                .rotationEffect(.degrees(-16))
                .offset(x: 16, y: 10)
                .allowsHitTesting(false)

            HStack(alignment: .center, spacing: 10) {
                TeamLogoView(tricode: team.resolvedTricode, size: 44)

                VStack(alignment: .leading, spacing: 4) {
                    Text(titleName)
                        .font(typography.teamName(size: 13.5, weight: .bold))
                        .foregroundStyle(palette.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                        .padding(.trailing, 52)

                    if !rankLine.isEmpty {
                        Text(rankLine)
                            .font(.system(size: 10.5, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(palette.secondaryText)
                            .lineLimit(1)
                            .minimumScaleFactor(0.82)
                    }

                    HStack(spacing: 6) {
                        if let streak, !streak.isEmpty {
                            streakPill(streak)
                        }
                        if !homeRecord.isEmpty {
                            metaText("\(l10n.t("Home", "主场")) \(homeRecord)")
                        }
                        if !roadRecord.isEmpty {
                            metaText("\(l10n.t("Road", "客场")) \(roadRecord)")
                        }
                        if championshipCount > 0 {
                            metaText("🏆 \(championshipCount)")
                        }
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)

            HStack(spacing: 4) {
                Button {
                    model.toggleFavoriteTeam(for: team)
                } label: {
                    Image(systemName: isFavorite ? "star.fill" : "star")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(isFavorite ? Color.yellow : palette.primaryText.opacity(0.86))
                        .frame(width: 22, height: 22)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(
                    isFavorite
                        ? l10n.t("Remove favourite team", "取消主队")
                        : l10n.t("Set as favourite team", "设为主队")
                )

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(palette.secondaryText)
                        .frame(width: 22, height: 22)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.escape, modifiers: [])
                .help(l10n.t("Close team panel", "关闭球队面板"))
            }
            .padding(.top, 7)
            .padding(.trailing, 7)
        }
        .frame(maxWidth: .infinity, minHeight: 88, maxHeight: 96, alignment: .leading)
        .background(heroBackground)
        .overlay(heroBorder)
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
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
        return "\(type)\(count)"
    }

    private func resolvedFullName(info: TeamInfo?, team: TeamRef) -> String {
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
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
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
        RoundedRectangle(cornerRadius: 13, style: .continuous)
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
        return Text(streak.replacingOccurrences(of: " ", with: ""))
            .font(.system(size: 9.5, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(isWin ? Color.green : Color.red)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                Capsule()
                    .fill((isWin ? Color.green : Color.red).opacity(colorScheme == .dark ? 0.18 : 0.12))
            )
    }

    private func metaText(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .medium))
            .foregroundStyle(palette.secondaryText)
            .lineLimit(1)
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
                        .font(typography.ui(size: 11, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? .primary : .secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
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
        Group {
            switch selectedTab {
            case .overview:
                overviewTab
            case .roster:
                scrollingTab { rosterTab }
            case .franchise:
                scrollingTab { franchiseTab }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func scrollingTab<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ScrollView {
            content()
                .padding(.bottom, 8)
        }
        .scrollIndicators(.hidden)
        .mask {
            VStack(spacing: 0) {
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 16)
            }
        }
    }

    // MARK: - Overview

    @ViewBuilder
    private var overviewTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch model.teamHub.gamelogState {
            case .idle, .loading:
                if model.teamHub.gamelog == nil {
                    TeamHubOverviewSkeleton()
                } else {
                    formCard
                    ranksSection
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
                formCard
                ranksSection
            }
        }
    }

    private var formCard: some View {
        let games = model.teamHub.gamelog?.recentFormOldestToNewest ?? []
        let hoveredGame = games.first(where: { $0.id == hoveredFormGameId })

        return VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(l10n.t("Recent Form", "近期状态"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 6)
                Text(formReadout(hoveredGame: hoveredGame, games: games))
                    .font(.system(size: 10.5, weight: hoveredGame == nil ? .medium : .semibold))
                    .monospacedDigit()
                    .foregroundStyle(hoveredGame == nil ? palette.tertiaryText : palette.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                    .frame(height: 14, alignment: .trailing)
            }

            if games.isEmpty {
                Text(l10n.t("No recent results", "暂无近期赛果"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .frame(height: 18, alignment: .leading)
            } else {
                HStack(spacing: 5) {
                    ForEach(games) { game in
                        formDot(game)
                    }
                    Spacer(minLength: 0)
                }
                .frame(height: 20)
            }
        }
        .padding(10)
        .background(sectionCardBackground)
        .overlay(sectionCardBorder)
    }

    private func formReadout(hoveredGame: TeamGamelogGame?, games: [TeamGamelogGame]) -> String {
        if let hoveredGame {
            return TeamGamelogFormatting.hoverScoreLine(for: hoveredGame, l10n: l10n)
        }
        if let l10 = standing?.l10.trimmingCharacters(in: .whitespacesAndNewlines), !l10.isEmpty {
            let pretty = l10.replacingOccurrences(of: "-", with: "–")
            return "\(l10n.t("L10", "近10")) \(pretty)"
        }
        if let latest = games.last {
            return TeamGamelogFormatting.hoverScoreLine(for: latest, l10n: l10n)
        }
        return l10n.t("Hover a dot for score", "悬停查看比分")
    }

    private func formDot(_ game: TeamGamelogGame) -> some View {
        let isHovered = hoveredFormGameId == game.id
        let fill = game.isWin ? Color.green : (game.isLoss ? Color.red : Color.secondary)
        let label = game.isWin ? "W" : (game.isLoss ? "L" : "·")

        return Button {
            openFormGame(game)
        } label: {
            Text(label)
                .font(.system(size: 8.5, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 16, height: 16)
                .background(Circle().fill(fill))
                .overlay(
                    Circle()
                        .strokeBorder(Color.white.opacity(isHovered ? 0.72 : 0.0), lineWidth: 1)
                )
                .scaleEffect((isHovered && !reduceMotion) ? 1.18 : 1.0)
                .shadow(color: fill.opacity(isHovered ? 0.45 : 0.0), radius: isHovered ? 4 : 0, y: 0)
        }
        .buttonStyle(.plain)
        .pointerStyle(.link)
        .disabled(game.gameId.isEmpty)
        .onHover { hovering in
            if reduceMotion {
                hoveredFormGameId = hovering ? game.id : (hoveredFormGameId == game.id ? nil : hoveredFormGameId)
            } else {
                withAnimation(.easeInOut(duration: 0.12)) {
                    hoveredFormGameId = hovering ? game.id : (hoveredFormGameId == game.id ? nil : hoveredFormGameId)
                }
            }
        }
        .help(TeamGamelogFormatting.hoverScoreLine(for: game, l10n: l10n))
        .accessibilityLabel(TeamGamelogFormatting.hoverScoreLine(for: game, l10n: l10n))
        .accessibilityHint(l10n.t("Open game details", "查看比赛详情"))
    }

    private func openFormGame(_ game: TeamGamelogGame) {
        guard let team, let stub = TeamGamelogFormatting.stubGame(from: game, team: team) else { return }
        model.openGameDetail(stub)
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
                Text(l10n.t("Season Ranks", "赛季排名"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 10),
                        GridItem(.flexible(), spacing: 10)
                    ],
                    spacing: 8
                ) {
                    rankCell(label: l10n.t("PTS", "得分"), rank: ranks.ptsRank, value: ranks.ptsPg, lowerIsBetter: false)
                    rankCell(label: l10n.t("OPP PTS", "失分"), rank: ranks.oppPtsRank, value: ranks.oppPtsPg, lowerIsBetter: true)
                    rankCell(label: l10n.t("REB", "篮板"), rank: ranks.rebRank, value: ranks.rebPg, lowerIsBetter: false)
                    rankCell(label: l10n.t("AST", "助攻"), rank: ranks.astRank, value: ranks.astPg, lowerIsBetter: false)
                }
            }
            .padding(10)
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

    private func rankCell(label: String, rank: Int?, value: Double?, lowerIsBetter: Bool) -> some View {
        let resolvedRank = rank ?? 0
        let fill = resolvedRank > 0 ? CGFloat(31 - resolvedRank) / 30.0 : 0
        let progress = (reduceMotion || rankBarsRevealed) ? fill : 0
        let valueText: String = {
            guard let value else { return "–" }
            return String(format: "%.1f", value)
        }()

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text(label)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 2)
                Text(valueText)
                    .font(.system(size: 10, weight: .semibold))
                    .monospacedDigit()
                Text(resolvedRank > 0 ? "#\(resolvedRank)" : "–")
                    .font(.system(size: 9.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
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
            .frame(height: 4.5)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.04))
        )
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

        return VStack(alignment: .leading, spacing: 6) {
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
                        .padding(.vertical, 5)
                }
                .buttonStyle(.plain)
                .foregroundStyle(palette.cobaltAccent)
            }

            if let coachesLine = coachesSummary {
                Text(coachesLine)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .padding(.top, 2)
            }
        }
        .padding(10)
        .background(sectionCardBackground)
        .overlay(sectionCardBorder)
    }

    private func rosterHeader(usesStats: Bool) -> some View {
        HStack(spacing: 3) {
            Text("#")
                .frame(width: 16, alignment: .center)
            Text(l10n.t("NAME", "球员"))
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(l10n.t("POS", "位置"))
                .frame(width: 26, alignment: .center)
            if usesStats {
                Text(l10n.t("MIN", "时间")).frame(width: 26, alignment: .trailing)
                Text(l10n.t("PPG", "得分")).frame(width: 26, alignment: .trailing)
                Text(l10n.t("RPG", "篮板")).frame(width: 26, alignment: .trailing)
                Text(l10n.t("APG", "助攻")).frame(width: 26, alignment: .trailing)
            } else {
                Text(l10n.t("HT", "身高")).frame(width: 34, alignment: .trailing)
                Text(l10n.t("WT", "体重")).frame(width: 26, alignment: .trailing)
                Text(l10n.t("AGE", "年龄")).frame(width: 24, alignment: .trailing)
                Text(l10n.t("EXP", "经验")).frame(width: 26, alignment: .trailing)
            }
        }
        .font(.system(size: 8.5, weight: .semibold))
        .foregroundStyle(.tertiary)
    }

    private func rosterRow(_ player: TeamRosterPlayer, usesStats: Bool) -> some View {
        HStack(spacing: 3) {
            Text(player.num.isEmpty ? "–" : player.num)
                .font(.caption2.weight(.semibold))
                .monospacedDigit()
                .frame(width: 16, alignment: .center)
            Text(player.name)
                .font(.system(size: 10.5, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.82)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(player.position.isEmpty ? "–" : player.position)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .frame(width: 26, alignment: .center)

            if usesStats {
                Text(formatOptional(player.stats?.min, digits: 1))
                    .frame(width: 26, alignment: .trailing)
                Text(formatOptional(player.stats?.ppg, digits: 1))
                    .fontWeight(.semibold)
                    .frame(width: 26, alignment: .trailing)
                Text(formatOptional(player.stats?.rpg, digits: 1))
                    .frame(width: 26, alignment: .trailing)
                Text(formatOptional(player.stats?.apg, digits: 1))
                    .frame(width: 26, alignment: .trailing)
            } else {
                Text(player.height ?? "–")
                    .frame(width: 34, alignment: .trailing)
                Text(player.weight ?? "–")
                    .frame(width: 26, alignment: .trailing)
                Text(player.age.map(String.init) ?? "–")
                    .frame(width: 24, alignment: .trailing)
                Text(player.exp ?? "–")
                    .frame(width: 26, alignment: .trailing)
            }
        }
        .font(.caption2)
        .monospacedDigit()
        .padding(.vertical, 2.5)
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
        return VStack(alignment: .leading, spacing: 8) {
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
        let coach = background?.headCoach
            ?? model.teamHub.roster?.headCoach?.name
            ?? "–"

        return VStack(alignment: .leading, spacing: 8) {
            Text(l10n.t("Club Info", "球队信息"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                infoCell(label: l10n.t("Head Coach", "主教练"), value: coach)
                infoCell(label: l10n.t("Arena", "主场馆"), value: arena)
                infoCell(label: l10n.t("Founded", "成立"), value: background?.yearFounded.map(String.init) ?? "–")
                infoCell(label: l10n.t("GM", "总经理"), value: background?.gm ?? "–")
                infoCell(label: l10n.t("Owner", "老板"), value: background?.owner ?? "–")
            }
        }
        .padding(10)
        .background(sectionCardBackground)
        .overlay(sectionCardBorder)
    }

    private func infoCell(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 8.5, weight: .semibold))
                .foregroundStyle(.tertiary)
            Text(value.isEmpty ? "–" : value)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(palette.primaryText)
                .lineLimit(2)
                .minimumScaleFactor(0.82)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(7)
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
        .padding(10)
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
                                .font(typography.score(size: 12, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 32, height: 36)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(prismColor.opacity(0.92))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder(Color.white.opacity(0.28), lineWidth: 1)
                                )
                            Text(item.player)
                                .font(.system(size: 8, weight: .medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .frame(width: 54)
                        }
                    }
                }
            }
        }
        .padding(10)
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
        .padding(10)
        .background(sectionCardBackground)
        .overlay(sectionCardBorder)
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
        .padding(12)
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
        .padding(12)
        .background(sectionCardBackground)
        .overlay(sectionCardBorder)
    }

    private func formatOptional(_ value: Double?, digits: Int) -> String {
        guard let value else { return "–" }
        return String(format: "%.\(digits)f", value)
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
        let maxWidth = proposal.width ?? 296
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
