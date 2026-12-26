import AppKit
import SwiftUI

struct TeamHubView: View {
    @Bindable var model: MenubarModel
    @Bindable var presentationState: TeamHubPresentationState
    var panelWidth: CGFloat = 198
    var panelHeight: CGFloat = 268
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
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)

        VStack(alignment: .leading, spacing: 6) {
            if let team {
                heroCard(team: team)
                tabBar
                tabContent
            }
        }
        .padding(9)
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
        .scaleEffect(presentationState.isPresented ? 1.0 : (reduceMotion ? 1.0 : 0.95))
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
        let shortConfRank: String? = {
            if let rank = standing?.playoffRank, rank > 0 {
                let conf = standing?.conference.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if conf.caseInsensitiveCompare("West") == .orderedSame { return "#\(rank) W" }
                if conf.caseInsensitiveCompare("East") == .orderedSame { return "#\(rank) E" }
                return "#\(rank)"
            }
            if let rank = season?.confRank, rank > 0 {
                return "#\(rank)"
            }
            return nil
        }()
        let streak = preferredStreak
        let homeRecord = standing?.homeRecord.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let roadRecord = standing?.roadRecord.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let shortName = resolvedShortName(info: info, team: team)
        let recordLine = [record, shortConfRank].compactMap { $0 }.joined(separator: " · ")
        let isFavorite = model.isFavoriteTeam(team)

        return ZStack(alignment: .topTrailing) {
            TeamLogoView(tricode: team.resolvedTricode, size: 52)
                .opacity(colorScheme == .dark ? 0.14 : 0.10)
                .rotationEffect(.degrees(-16))
                .offset(x: 12, y: 12)
                .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .center, spacing: 7) {
                    TeamLogoView(tricode: team.resolvedTricode, size: 28)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(shortName)
                            .font(typography.teamName(size: 13, weight: .bold))
                            .foregroundStyle(palette.primaryText)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)

                        if !recordLine.isEmpty {
                            Text(recordLine)
                                .font(.system(size: 9.5, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(palette.secondaryText)
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 34)
                }

                HStack(spacing: 5) {
                    if let streak, !streak.isEmpty {
                        streakPill(streak)
                    }
                    if !homeRecord.isEmpty {
                        metaText("\(l10n.t("H", "主")) \(homeRecord)")
                    }
                    if !roadRecord.isEmpty {
                        metaText("\(l10n.t("R", "客")) \(roadRecord)")
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)

            HStack(spacing: 1) {
                Button {
                    model.toggleFavoriteTeam(for: team)
                } label: {
                    Image(systemName: isFavorite ? "star.fill" : "star")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(isFavorite ? Color.yellow : palette.primaryText.opacity(0.80))
                        .frame(width: 19, height: 19)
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
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(palette.secondaryText)
                        .frame(width: 19, height: 19)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.escape, modifiers: [])
                .help(l10n.t("Close team panel", "关闭球队面板"))
            }
            .padding(.top, 5)
            .padding(.trailing, 5)
        }
        .frame(maxWidth: .infinity, minHeight: 62, maxHeight: 66, alignment: .leading)
        .background(heroBackground)
        .overlay(heroBorder)
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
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

    private func resolvedShortName(info: TeamInfo?, team: TeamRef) -> String {
        if let name = info?.seasonInfo.teamName, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return name
        }
        if let nickname = info?.background.nickname, !nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return nickname
        }
        return team.displayName
    }

    private var heroBackground: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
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
        RoundedRectangle(cornerRadius: 11, style: .continuous)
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
            .font(.system(size: 8.5, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(isWin ? Color.green : Color.red)
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(
                Capsule()
                    .fill((isWin ? Color.green : Color.red).opacity(colorScheme == .dark ? 0.18 : 0.12))
            )
    }

    private func metaText(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(palette.secondaryText)
            .lineLimit(1)
    }

    // MARK: - Tabs

    private var tabBar: some View {
        HStack(spacing: 2) {
            ForEach(TeamHubTab.allCases) { tab in
                let isSelected = selectedTab == tab
                Button {
                    selectTab(tab)
                } label: {
                    Text(tabTitle(tab))
                        .font(typography.ui(size: 10, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? .primary : .secondary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(colorScheme == .dark ? Color.white.opacity(0.16) : Color.white.opacity(0.85))
                                    .matchedGeometryEffect(id: "teamHubTab", in: teamHubTabNamespace)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2.5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(colorScheme == .dark ? Color.black.opacity(0.26) : Color.primary.opacity(0.07))
        )
    }

    private func tabTitle(_ tab: TeamHubTab) -> String {
        switch tab {
        case .overview: return l10n.t("Overview", "概览")
        case .roster: return l10n.t("Roster", "阵容")
        case .franchise: return l10n.t("Info", "资料")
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

        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(l10n.t("Form", "状态"))
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .fixedSize()
                Spacer(minLength: 4)
                Text(formReadout(hoveredGame: hoveredGame, games: games))
                    .font(.system(size: 9.5, weight: hoveredGame == nil ? .medium : .semibold))
                    .monospacedDigit()
                    .foregroundStyle(hoveredGame == nil ? palette.tertiaryText : palette.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .frame(height: 12, alignment: .trailing)
            }

            if games.isEmpty {
                Text(l10n.t("No recent results", "暂无近期赛果"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .frame(height: 14, alignment: .leading)
            } else {
                HStack(spacing: 3.5) {
                    ForEach(games) { game in
                        formDot(game)
                    }
                    Spacer(minLength: 0)
                }
                .frame(height: 16)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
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
        return l10n.t("Hover for score", "悬停看比分")
    }

    private func formDot(_ game: TeamGamelogGame) -> some View {
        let isHovered = hoveredFormGameId == game.id
        let fill = game.isWin ? Color.green : (game.isLoss ? Color.red : Color.secondary)
        let label = game.isWin ? "W" : (game.isLoss ? "L" : "·")

        return Button {
            openFormGame(game)
        } label: {
            Text(label)
                .font(.system(size: 7, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 12.5, height: 12.5)
                .background(Circle().fill(fill))
                .overlay(
                    Circle()
                        .strokeBorder(Color.white.opacity(isHovered ? 0.78 : 0.0), lineWidth: 1)
                )
                .scaleEffect((isHovered && !reduceMotion) ? 1.2 : 1.0)
                .shadow(color: fill.opacity(isHovered ? 0.45 : 0.0), radius: isHovered ? 3 : 0, y: 0)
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
            VStack(alignment: .leading, spacing: 5) {
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 5),
                        GridItem(.flexible(), spacing: 5)
                    ],
                    spacing: 5
                ) {
                    rankCell(label: l10n.t("PTS", "得分"), rank: ranks.ptsRank, value: ranks.ptsPg, lowerIsBetter: false)
                    rankCell(label: l10n.t("OPP", "失分"), rank: ranks.oppPtsRank, value: ranks.oppPtsPg, lowerIsBetter: true)
                    rankCell(label: l10n.t("REB", "篮板"), rank: ranks.rebRank, value: ranks.rebPg, lowerIsBetter: false)
                    rankCell(label: l10n.t("AST", "助攻"), rank: ranks.astRank, value: ranks.astPg, lowerIsBetter: false)
                }
            }
            .padding(7)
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

        return VStack(alignment: .leading, spacing: 2.5) {
            HStack(spacing: 2) {
                Text(label)
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 2)
                Text(resolvedRank > 0 ? "#\(resolvedRank)" : "–")
                    .font(.system(size: 8.5, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            Text(valueText)
                .font(.system(size: 11, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(palette.primaryText)
                .lineLimit(1)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.08))
                    Capsule()
                        .fill(prismColor.opacity(lowerIsBetter ? 0.78 : 0.90))
                        .frame(width: max(0, geo.size.width * progress))
                }
            }
            .frame(height: 3.5)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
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
        .padding(8)
        .background(sectionCardBackground)
        .overlay(sectionCardBorder)
    }

    private func rosterHeader(usesStats: Bool) -> some View {
        HStack(spacing: 3) {
            Text("#")
                .frame(width: 14, alignment: .center)
            Text(l10n.t("NAME", "球员"))
                .frame(maxWidth: .infinity, alignment: .leading)
            if usesStats {
                Text(l10n.t("PPG", "得分")).frame(width: 26, alignment: .trailing)
                Text(l10n.t("RPG", "篮板")).frame(width: 24, alignment: .trailing)
                Text(l10n.t("APG", "助攻")).frame(width: 24, alignment: .trailing)
            } else {
                Text(l10n.t("POS", "位置")).frame(width: 26, alignment: .center)
                Text(l10n.t("HT", "身高")).frame(width: 34, alignment: .trailing)
            }
        }
        .font(.system(size: 8, weight: .semibold))
        .foregroundStyle(.tertiary)
    }

    private func rosterRow(_ player: TeamRosterPlayer, usesStats: Bool) -> some View {
        HStack(spacing: 3) {
            Text(player.num.isEmpty ? "–" : player.num)
                .font(.system(size: 9, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 14, alignment: .center)
            Text(compactPlayerName(player.name))
                .font(.system(size: 9.5, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.78)
                .frame(maxWidth: .infinity, alignment: .leading)

            if usesStats {
                Text(formatOptional(player.stats?.ppg, digits: 1))
                    .fontWeight(.semibold)
                    .frame(width: 26, alignment: .trailing)
                Text(formatOptional(player.stats?.rpg, digits: 1))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, alignment: .trailing)
                Text(formatOptional(player.stats?.apg, digits: 1))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, alignment: .trailing)
            } else {
                Text(player.position.isEmpty ? "–" : player.position)
                    .foregroundStyle(.secondary)
                    .frame(width: 26, alignment: .center)
                Text(player.height ?? "–")
                    .foregroundStyle(.secondary)
                    .frame(width: 34, alignment: .trailing)
            }
        }
        .font(.system(size: 9))
        .monospacedDigit()
        .padding(.vertical, 2)
    }

    private func compactPlayerName(_ fullName: String) -> String {
        let parts = fullName.split(separator: " ").map(String.init)
        guard parts.count >= 2, let first = parts.first?.first else { return fullName }
        let rest = parts.dropFirst().joined(separator: " ")
        return "\(first). \(rest)"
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

        return VStack(alignment: .leading, spacing: 6) {
            Text(l10n.t("Club Info", "球队信息"))
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(.secondary)

            VStack(spacing: 4) {
                infoRow(label: l10n.t("Coach", "主教练"), value: coach)
                infoRow(label: l10n.t("Arena", "主场馆"), value: arena)
                infoRow(label: l10n.t("Founded", "成立"), value: background?.yearFounded.map(String.init) ?? "–")
                infoRow(label: l10n.t("GM", "总经理"), value: background?.gm ?? "–")
                infoRow(label: l10n.t("Owner", "老板"), value: background?.owner ?? "–")
            }
        }
        .padding(8)
        .background(sectionCardBackground)
        .overlay(sectionCardBorder)
    }

    private func infoRow(label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(label)
                .font(.system(size: 8.5, weight: .semibold))
                .foregroundStyle(.tertiary)
                .frame(width: 44, alignment: .leading)
            Text(value.isEmpty ? "–" : value)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(palette.primaryText)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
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

                HStack(spacing: 4) {
                    metaCapsule("\(l10n.t("Conf", "分区")) \(confCount)")
                    metaCapsule("\(l10n.t("Div", "赛区")) \(divCount)")
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(8)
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
        .padding(8)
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
        .padding(8)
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
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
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
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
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
        .padding(8)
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
        .padding(8)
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
        let maxWidth = proposal.width ?? 160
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
