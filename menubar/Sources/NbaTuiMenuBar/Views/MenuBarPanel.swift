import AppKit
import Observation
import SwiftUI

struct MenuBarPanel: View {
    @Bindable var model: MenubarModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var gamesLayout = PanelGamesLayoutState()
    @State private var hostWindow: NSWindow?
    @State private var isPopoverVisible: Bool = false
    @State private var dateSlideForward: Bool = true
    @State private var dateCascadeGeneration: Int = 0
    @State private var showDateLoadPendingCue: Bool = false
    @State private var dateLoadPendingCueGeneration: Int = 0

    private var palette: AppPalette { AppPalette(colorScheme: colorScheme) }

    private var activeScreenKey: String {
        switch model.currentRoute {
        case .settings:
            return "settings"
        case let .detail(gameId):
            return "detail:\(gameId)"
        case .games:
            return "games"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            PanelHeader(
                model: model,
                dateSlideForward: $dateSlideForward,
                dateCascadeGeneration: $dateCascadeGeneration,
                showDateLoadPendingCue: showDateLoadPendingCue
            )
                .overlay(alignment: .bottom) {
                    if case .games = model.currentRoute,
                       showDateLoadPendingCue,
                       !reduceMotion {
                        DateLoadProgressBar(tint: palette.cobaltAccent)
                            .padding(.horizontal, 8)
                            .offset(y: 7)
                            .transition(.opacity)
                            .allowsHitTesting(false)
                    }
                }

            Group {
                if model.showingSettings {
                    SettingsPanelView(model: model)
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.98)))
                } else if let detailGame = model.selectedDetailGame, model.isShowingGameDetail {
                    GameDetailView(model: model, game: detailGame)
                        .transition(reduceMotion ? .opacity : .asymmetric(
                            insertion: .move(edge: .trailing)
                                .combined(with: .scale(scale: 0.985))
                                .combined(with: .opacity),
                            removal: .move(edge: .trailing)
                                .combined(with: .scale(scale: 0.985))
                                .combined(with: .opacity)
                        ))
                } else {
                    PanelGamesContent(
                        model: model,
                        dateSlideForward: dateSlideForward,
                        dateCascadeGeneration: dateCascadeGeneration,
                        layout: gamesLayout,
                        showDateLoadPendingCue: showDateLoadPendingCue
                    )
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.97)))
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: showDateLoadPendingCue)
                }
            }
            .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.86), value: activeScreenKey)

            PanelFooter(model: model, hostWindow: hostWindow)
        }
        .padding(14)
        .frame(width: 404)
        .environment(\.isPopoverVisible, isPopoverVisible)
        .background {
            ZStack {
                PanelWindowAccessor(
                    onResolve: { resolved in
                        if hostWindow !== resolved {
                            hostWindow = resolved
                        }
                        if model.mainPanelWindow !== resolved {
                            model.mainPanelWindow = resolved
                        }
                    },
                    onVisibilityChange: { visible in
                        if isPopoverVisible != visible {
                            isPopoverVisible = visible
                        }
                    }
                )
                palette.panelBackdrop
                if case .games = model.currentRoute {
                    multiDayKeyboardShortcuts
                }
            }
        }
        .onAppear {
            if let hostWindow {
                isPopoverVisible = hostWindow.isVisible
            }
            model.popoverDidOpen()
            updateDateLoadPendingCue(isPending: model.isDateLoadPending)
        }
        .onDisappear {
            isPopoverVisible = false
            StandingsWindowController.shared.closeImmediately()
            TeamHubWindowController.shared.closeImmediately()
        }
        .onChange(of: model.showingSettings) { _, isShowing in
            if isShowing {
                StandingsWindowController.shared.closeAnimated()
                TeamHubWindowController.shared.closeAnimated()
            }
        }
        .onChange(of: model.selectedDetailGame?.gameId) { _, gameId in
            if gameId != nil {
                StandingsWindowController.shared.closeAnimated()
            }
        }
        .onChange(of: model.selectedDateString) { _, _ in
            StandingsWindowController.shared.closeAnimated()
            TeamHubWindowController.shared.closeAnimated()
        }
        .onChange(of: model.isDateLoadPending) { _, isPending in
            updateDateLoadPendingCue(isPending: isPending)
        }
    }

    private func updateDateLoadPendingCue(isPending: Bool) {
        dateLoadPendingCueGeneration &+= 1
        let generation = dateLoadPendingCueGeneration
        if isPending {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(150))
                guard generation == dateLoadPendingCueGeneration, model.isDateLoadPending else { return }
                showDateLoadPendingCue = true
            }
        } else if showDateLoadPendingCue {
            showDateLoadPendingCue = false
        }
    }

    private func navigateDate(forward: Bool, action: () -> Void) {
        dateSlideForward = forward
        dateCascadeGeneration &+= 1
        action()
    }

    private var multiDayKeyboardShortcuts: some View {
        ZStack {
            Button("") {
                navigateDate(forward: false) {
                    model.previousDay()
                }
            }
            .keyboardShortcut("[", modifiers: [])
            Button("") {
                navigateDate(forward: true) {
                    model.nextDay()
                }
            }
            .keyboardShortcut("]", modifiers: [])
            Button("") {
                if !model.isViewingToday {
                    navigateDate(forward: model.selectedDate < Calendar.current.startOfDay(for: Date())) {
                        model.jumpToToday()
                    }
                }
            }
            .keyboardShortcut("t", modifiers: [])
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .allowsHitTesting(false)
    }

}

private struct PanelHeader: View {
    @Bindable var model: MenubarModel
    @Environment(\.colorScheme) private var colorScheme
    private var l10n: L10n { L10n(model.appLanguage) }
    private var typography: AppTypography { AppTypography(theme: model.fontTheme, language: model.appLanguage) }
    private var palette: AppPalette { AppPalette(colorScheme: colorScheme) }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var dateSlideForward: Bool
    @Binding var dateCascadeGeneration: Int
    let showDateLoadPendingCue: Bool
    @State private var refreshSpinAngle: Double = 0

    var body: some View { headerView }

    // MARK: - Header

    private var headerView: some View {
        HStack(spacing: 6) {
            if model.showingSettings {
                Spacer()

                Button {
                    model.popRoute()
                } label: {
                    Text(l10n.t("Done", "完成"))
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                }
                .buttonStyle(GlassCapsuleButtonStyle())
                .keyboardShortcut(",", modifiers: .command)
                .help(l10n.t("Close Settings", "关闭设置"))
            } else if let detailGame = model.selectedDetailGame, model.isShowingGameDetail {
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
                .buttonStyle(GlassCapsuleButtonStyle())
                .keyboardShortcut(.escape, modifiers: [])
                .help(l10n.t("Back", "返回"))

                Spacer()

                if model.canPin(detailGame) {
                    let isPinned = model.isGamePinned(detailGame)
                    Button {
                        model.togglePin(for: detailGame)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: isPinned ? "pin.fill" : "pin")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(isPinned ? Color.accentColor : .primary)
                            Text(isPinned ? l10n.t("Pinned", "已置顶") : l10n.t("Pin", "置顶"))
                                .font(.caption.weight(.medium))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .frame(minHeight: 28)
                    }
                    .buttonStyle(GlassCapsuleButtonStyle())
                    .help(isPinned ? l10n.t("Unpin from menu bar", "取消菜单栏置顶") : l10n.t("Pin to menu bar", "置顶到菜单栏"))
                }
            } else {
                HStack(spacing: 0) {
                    DateStepperButton(
                        systemImage: "chevron.left",
                        helpText: l10n.t("Previous day (← or [)", "前一天 (← 或 [)"),
                        shortcut: .leftArrow
                    ) {
                        navigateDate(forward: false) {
                            model.previousDay()
                        }
                    }

                    Button {
                        if !model.isViewingToday {
                            navigateDate(forward: model.selectedDate < Calendar.current.startOfDay(for: Date())) {
                                model.jumpToToday()
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(headerDateText)
                                .font(typography.ui(size: 11.5, weight: .semibold))
                                .foregroundStyle(palette.primaryText)
                                .lineLimit(1)
                                .id(headerDateText)
                                .transition(reduceMotion ? .opacity : .asymmetric(
                                    insertion: .move(edge: dateSlideForward ? .trailing : .leading).combined(with: .opacity),
                                    removal: .move(edge: dateSlideForward ? .leading : .trailing).combined(with: .opacity)
                                ))

                            Text("·")
                                .font(.caption)
                                .foregroundStyle(palette.tertiaryText)

                            if !model.backendState.isRunning {
                                Text(headerUnavailableText)
                                    .font(.caption)
                                    .foregroundStyle(palette.secondaryText)
                                    .lineLimit(1)
                            } else if (model.isDisplayingToday && !model.hasLoadedOnce) || showDateLoadPendingCue {
                                Text(l10n.t("Loading…", "加载中…"))
                                    .font(.caption)
                                    .foregroundStyle(palette.secondaryText)
                                    .lineLimit(1)
                            } else if model.liveGameCount > 0 {
                                HStack(spacing: 3) {
                                    Circle()
                                        .fill(palette.liveAccent)
                                        .frame(width: 5, height: 5)
                                    Text(l10n.liveCount(model.liveGameCount))
                                        .font(.caption.weight(.medium))
                                        .monospacedDigit()
                                        .foregroundStyle(palette.primaryText.opacity(0.88))
                                        .lineLimit(1)
                                }
                            } else {
                                Text(headerGameCountText)
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(palette.secondaryText)
                                    .lineLimit(1)
                            }
                        }
                        .frame(width: 146, height: 28, alignment: .center)
                        .clipped()
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: headerDateText)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(model.isViewingToday ? l10n.t("Today's games", "今日比赛") : l10n.t("Click to jump to today (T)", "点击回到今天 (T)"))

                    DateStepperButton(
                        systemImage: "chevron.right",
                        helpText: l10n.t("Next day (→ or ])", "后一天 (→ 或 ])"),
                        shortcut: .rightArrow
                    ) {
                        navigateDate(forward: true) {
                            model.nextDay()
                        }
                    }
                }
                .glassEffect(.regular, in: .capsule)
                .transaction { $0.animation = nil }

                if !model.isViewingToday {
                    Button {
                        navigateDate(forward: model.selectedDate < Calendar.current.startOfDay(for: Date())) {
                            model.jumpToToday()
                        }
                    } label: {
                        Text(l10n.t("Today", "今天"))
                            .font(.caption2.weight(.semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .frame(minHeight: 28)
                    }
                    .buttonStyle(GlassCapsuleButtonStyle())
                    .transaction { $0.animation = nil }
                    .help(l10n.t("Jump to today (T)", "回到今天 (T)"))
                }

                Spacer(minLength: 4)

                GlassEffectContainer(spacing: 4) {
                    HStack(spacing: 4) {
                        Button {
                            StandingsWindowController.shared.closeAnimated()
                            if !reduceMotion {
                                withAnimation(.easeInOut(duration: 0.55)) {
                                    refreshSpinAngle += 360
                                }
                            }
                            Task {
                                await model.refresh()
                            }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 11, weight: .semibold))
                                .rotationEffect(.degrees(refreshSpinAngle))
                                .opacity(model.isRefreshing ? 0.55 : 1.0)
                                .frame(width: 28, height: 28)
                        }
                        .buttonStyle(GlassCapsuleButtonStyle())
                        .disabled(model.isRefreshing)
                        .keyboardShortcut("r", modifiers: .command)
                        .help(l10n.t("Refresh games", "刷新比赛"))

                        Button {
                            model.showingSettings = true
                        } label: {
                            Image(systemName: "gearshape")
                                .font(.system(size: 11, weight: .semibold))
                                .frame(width: 28, height: 28)
                        }
                        .buttonStyle(GlassCapsuleButtonStyle())
                        .keyboardShortcut(",", modifiers: .command)
                        .help(l10n.t("Settings", "设置"))
                    }
                }
            }
        }
        .animation(nil, value: model.isViewingToday)
        .animation(nil, value: model.selectedDateString)
    }

    private func navigateDate(forward: Bool, action: () -> Void) {
        dateSlideForward = forward
        dateCascadeGeneration &+= 1
        action()
    }

    private var headerDateText: String {
        model.headerDateText
    }

    private var headerGameCountText: String {
        l10n.gameCount(model.games.count)
    }

    private var headerUnavailableText: String {
        switch model.backendState {
        case .idle, .starting:
            return l10n.t("Starting…", "启动中…")
        case .running, .needsRepoPath, .invalidRepo, .missingVenv, .offline:
            return l10n.t("Offline", "离线")
        }
    }

}

@MainActor
@Observable
private final class PanelGamesLayoutState {
    var scrollPosition = ScrollPosition(edge: .top)
    var measuredGamesHeight: CGFloat = 0
}

private struct PanelGamesContent: View {
    @Bindable var model: MenubarModel
    @Environment(\.colorScheme) private var colorScheme
    private var l10n: L10n { L10n(model.appLanguage) }
    private var typography: AppTypography { AppTypography(theme: model.fontTheme, language: model.appLanguage) }
    private var palette: AppPalette { AppPalette(colorScheme: colorScheme) }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let dateSlideForward: Bool
    let dateCascadeGeneration: Int
    @Bindable var layout: PanelGamesLayoutState
    let showDateLoadPendingCue: Bool

    var body: some View { gamesContentView }

    private let gameGridColumns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    // MARK: - Body

    @ViewBuilder
    private var gamesContentView: some View {
        if let notice = activeBannerMessage {
            statusBanner(key: notice.key, message: notice.message, showSettingsButton: notice.suggestSettings)
        }

        if model.games.isEmpty {
            let isInitialStartup = model.isDisplayingToday
                && !model.hasLoadedOnce
                && (model.backendState.isRunning || model.backendState == .starting || model.backendState == .idle)
            if isInitialStartup {
                loadingStateCard
                    .opacity(showDateLoadPendingCue ? 0.55 : 1.0)
                    .allowsHitTesting(!showDateLoadPendingCue)
            } else {
                emptyStateCard
                    .opacity(showDateLoadPendingCue ? 0.55 : 1.0)
                    .allowsHitTesting(!showDateLoadPendingCue)
            }
        } else {
            let maxScrollHeight: CGFloat = 460
            let baseHeight = layout.measuredGamesHeight > 0 ? layout.measuredGamesHeight : estimatedGamesContentHeight
            let needsScrollFade = baseHeight > maxScrollHeight
            let scrollBottomPadding: CGFloat = needsScrollFade ? 14 : 2
            let resolvedHeight = min(baseHeight + scrollBottomPadding, maxScrollHeight)

            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    let liveCount = model.liveGames.count
                    let scheduledCount = model.scheduledGames.count

                    if !model.liveGames.isEmpty {
                        gameSection(
                            title: l10n.t("Live", "进行中"),
                            kind: .live,
                            games: model.liveGames,
                            indexOffset: 0
                        )
                    }

                    if !model.scheduledGames.isEmpty {
                        gameSection(
                            title: l10n.t("Scheduled", "未开始"),
                            kind: .scheduled,
                            games: model.scheduledGames,
                            indexOffset: liveCount
                        )
                    }

                    if !model.finalGames.isEmpty {
                        gameSection(
                            title: l10n.t("Final", "已结束"),
                            kind: .final,
                            games: model.finalGames,
                            indexOffset: liveCount + scheduledCount
                        )
                    }
                }
                .padding(.top, 2)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.height
                } action: { newHeight in
                    if abs(newHeight - layout.measuredGamesHeight) > 0.5 {
                        layout.measuredGamesHeight = newHeight
                    }
                }
                .padding(.bottom, scrollBottomPadding)
            }
            .scrollPosition($layout.scrollPosition)
            .scrollIndicators(.hidden)
            .frame(height: resolvedHeight)
            .mask {
                VStack(spacing: 0) {
                    Color.black
                    LinearGradient(
                        colors: [.black, needsScrollFade ? .clear : .black],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: needsScrollFade ? 18 : 0)
                }
            }
            .onChange(of: model.popoverOpenCount) { _, _ in
                if !model.liveGames.isEmpty {
                    layout.scrollPosition.scrollTo(edge: .top)
                }
            }
            .onChange(of: model.displayedDateString) { _, _ in
                layout.measuredGamesHeight = 0
                layout.scrollPosition.scrollTo(edge: .top)
            }
            .opacity(showDateLoadPendingCue ? 0.55 : 1.0)
            .allowsHitTesting(!showDateLoadPendingCue)
        }
    }

    private func gameSection(
        title: String,
        kind: AppPalette.SectionKind,
        games: [Game],
        indexOffset: Int
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionHeader(title, kind: kind)
            LazyVGrid(columns: gameGridColumns, spacing: 8) {
                ForEach(Array(games.enumerated()), id: \.element.id) { localIdx, game in
                    StaggeredGameCard(
                        index: indexOffset + localIdx,
                        generation: dateCascadeGeneration,
                        slideForward: dateSlideForward,
                        reduceMotion: reduceMotion
                    ) {
                        gameRow(for: game)
                    }
                    .id("\(model.displayedDateString)-\(game.gameId)")
                }
            }
        }
    }

    private var estimatedGamesContentHeight: CGFloat {
        let isCompact = model.games.count >= 14
        let rowHeight: CGFloat = isCompact ? 50 : 56
        let headerHeight: CGFloat = 18
        let sectionSpacing: CGFloat = 8
        let gridSpacing: CGFloat = 8

        func sectionHeight(count: Int) -> CGFloat {
            guard count > 0 else { return 0 }
            let rows = (count + 1) / 2
            return headerHeight + 6 + CGFloat(rows) * rowHeight + CGFloat(max(0, rows - 1)) * gridSpacing
        }

        let heights = [
            sectionHeight(count: model.liveGames.count),
            sectionHeight(count: model.scheduledGames.count),
            sectionHeight(count: model.finalGames.count)
        ].filter { $0 > 0 }

        guard !heights.isEmpty else { return 0 }
        let total = heights.reduce(0, +) + CGFloat(max(0, heights.count - 1)) * sectionSpacing + 2
        return ceil(total)
    }

    private func gameRow(for game: Game) -> some View {
        GameRowView(
            game: game,
            favoriteTricode: model.favoriteTeamTricode,
            isPinned: model.isGamePinned(game),
            isCompact: model.games.count >= 14,
            fontTheme: model.fontTheme,
            language: model.appLanguage,
            halftimeTickerText: model.halftimeTickerByGameId[game.gameId],
            onTogglePin: model.canPin(game) ? { model.togglePin(for: game) } : nil,
            onSelect: { model.openGameDetail(game) }
        )
    }

    private func sectionHeader(_ title: String, kind: AppPalette.SectionKind) -> some View {
        Text(title)
            .font(typography.ui(size: 11.5, weight: .semibold))
            .foregroundStyle(palette.sectionHeaderColor(for: kind))
            .padding(.horizontal, 4)
            .padding(.top, 2)
    }

    private var loadingStateCard: some View {
        GamesGridSkeletonView(cardCount: 6)
    }

    @ViewBuilder
    private var emptyStateCard: some View {
        if model.backendState.isRunning {
            EmptyCourtOffDayView(
                fontTheme: model.fontTheme,
                language: model.appLanguage
            )
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text(emptyStateTitle)
                    .font(.subheadline.weight(.semibold))
                if let subtitle = emptyStateSubtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 8) {
                    Button(l10n.t("Retry", "重试")) {
                        Task {
                            await model.refresh()
                            if !model.isViewingToday {
                                model.selectDate(model.selectedDate)
                            }
                        }
                    }
                    .controlSize(.small)
                    .disabled(model.isRefreshing)

                    Button(l10n.t("Settings", "设置")) {
                        model.showingSettings = true
                    }
                    .controlSize(.small)
                }
                .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.thinMaterial)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.10), lineWidth: 1)
            )
        }
    }

    private var emptyStateTitle: String {
        switch model.backendState {
        case .starting, .idle:
            return l10n.t("Starting data service…", "正在启动数据服务…")
        case .running:
            return model.isDisplayingToday ? l10n.t("No games today", "今日无比赛") : l10n.t("No games", "当日无比赛")
        case .needsRepoPath, .invalidRepo, .missingVenv, .offline:
            return l10n.t("Backend offline", "后台服务离线")
        }
    }

    private var emptyStateSubtitle: String? {
        switch model.backendState {
        case .starting, .idle:
            return "Waiting for http://127.0.0.1:8765/health"
        case .running:
            return nil
        case .needsRepoPath:
            return "Open Settings and select your nbatui folder."
        case .invalidRepo:
            return "Selected folder does not contain data-service/main.py."
        case .missingVenv:
            return "Run ./setup.sh in your nbatui folder to create data-service/venv."
        case let .offline(detail):
            return detail
        }
    }

    private var activeBannerMessage: (key: String, message: String, suggestSettings: Bool)? {
        if let notice = model.statusNotice {
            return ("notice:\(notice)", notice, true)
        }
        let candidate: (key: String, message: String, suggestSettings: Bool)? = switch model.backendState {
        case .idle, .running:
            nil
        case .starting:
            model.games.isEmpty ? nil : ("starting", "Refreshing backend connection…", false)
        case .needsRepoPath:
            ("needsRepoPath", "Set your nbatui folder in Settings to auto-start the backend.", true)
        case let .invalidRepo(path):
            ("invalidRepo:\(path)", "data-service/main.py missing in \(path).", true)
        case let .missingVenv(path):
            ("missingVenv:\(path)", "data-service/venv missing in \(path). Run ./setup.sh first.", true)
        case let .offline(detail):
            model.games.isEmpty ? nil : ("offline:\(detail)", "Backend offline: \(detail)", false)
        }
        guard let candidate, model.dismissedBannerKey != candidate.key else {
            return nil
        }
        return candidate
    }

    private func statusBanner(key: String, message: String, showSettingsButton: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 6) {
                Button("Retry") {
                    Task {
                        await model.refresh()
                        if !model.isViewingToday {
                            model.selectDate(model.selectedDate)
                        }
                    }
                }
                .controlSize(.small)
                .disabled(model.isRefreshing)

                if showSettingsButton {
                    Button("Settings") {
                        model.showingSettings = true
                    }
                    .controlSize(.small)
                }

                Spacer()

                Button("Dismiss") {
                    model.dismissBanner(key: key)
                }
                .controlSize(.small)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

}

private struct PanelFooter: View {
    @Bindable var model: MenubarModel
    @Environment(\.colorScheme) private var colorScheme
    private var l10n: L10n { L10n(model.appLanguage) }
    private var typography: AppTypography { AppTypography(theme: model.fontTheme, language: model.appLanguage) }
    private var palette: AppPalette { AppPalette(colorScheme: colorScheme) }
    let hostWindow: NSWindow?

    var body: some View { footerView }

    // MARK: - Footer

    private var footerView: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                TimelineView(.periodic(from: .now, by: 15)) { context in
                    Text(footerStatusText(at: context.date))
                        .font(typography.ui(size: 10.5, weight: .regular))
                        .foregroundStyle(palette.primaryText.opacity(colorScheme == .dark ? 0.72 : 0.78))
                        .lineLimit(1)
                }

                Spacer()

                HStack(spacing: 6) {
                    Button {
                        StandingsWindowController.shared.toggle(model: model, anchorWindow: hostWindow)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "trophy")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(palette.actionIconColor)
                            Text(l10n.t("Standings", "排名"))
                                .font(typography.ui(size: 11.5, weight: .medium))
                                .foregroundStyle(palette.primaryText)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(GlassCapsuleButtonStyle())
                    .keyboardShortcut("s", modifiers: .command)
                    .help(l10n.t("View Eastern & Western Conference Standings (⌘S)", "查看东西部联盟排名 (⌘S)"))

                    Button {
                        StandingsWindowController.shared.closeAnimated()
                        TeamHubWindowController.shared.closeAnimated()
                        model.openNbaTui()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "terminal")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(palette.actionIconColor)
                            Text(l10n.t("Open nbatui", "打开 nbatui"))
                                .font(typography.ui(size: 11.5, weight: .medium))
                                .foregroundStyle(palette.primaryText)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(GlassCapsuleButtonStyle())
                    .keyboardShortcut("o", modifiers: .command)
                }
            }
        }
    }

    private func footerStatusText(at now: Date) -> String {
        if let lastUpdated = model.lastUpdated {
            let elapsed = max(0, Int(now.timeIntervalSince(lastUpdated)))
            let relative: String
            if elapsed < 45 {
                relative = l10n.updatedJustNow()
            } else if elapsed < 3600 {
                relative = l10n.updatedMinutesAgo(elapsed / 60)
            } else {
                relative = l10n.updatedHoursAgo(elapsed / 3600)
            }
            if model.backendState.isRunning {
                return relative
            }
            switch model.backendState {
            case .idle, .starting:
                return "\(relative) · \(l10n.t("Syncing…", "同步中…"))"
            default:
                return "\(relative) · \(l10n.t("Offline", "离线"))"
            }
        }
        switch model.backendState {
        case .starting, .idle:
            return l10n.t("Connecting…", "连接中…")
        case .running:
            return l10n.t("Connected", "已连接")
        default:
            return l10n.t("Offline", "离线")
        }
    }
}

private struct DateLoadProgressBar: View {
    let tint: Color
    @State private var phase: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let trackWidth = max(geo.size.width, 1)
            let bandWidth = max(36, trackWidth * 0.34)
            Capsule()
                .fill(tint.opacity(0.18))
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(tint.opacity(0.92))
                        .frame(width: bandWidth)
                        .offset(x: phase * (trackWidth - bandWidth))
                }
                .clipShape(Capsule())
        }
        .frame(height: 2)
        .onAppear {
            phase = 0
            withAnimation(.easeInOut(duration: 0.85).repeatForever(autoreverses: true)) {
                phase = 1
            }
        }
        .accessibilityHidden(true)
    }
}

private struct DateStepperButton: View {
    let systemImage: String
    let helpText: String
    let shortcut: KeyEquivalent
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.primary.opacity(isHovered ? 1.0 : 0.85))
                .frame(width: 32, height: 28)
                .background(
                    Capsule()
                        .fill(Color.primary.opacity(isHovered ? 0.12 : 0.0))
                        .padding(2)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(shortcut, modifiers: [])
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.12)) {
                isHovered = hovering
            }
        }
        .help(helpText)
    }
}

private struct GlassCapsuleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        GlassCapsuleButtonBody(configuration: configuration)
    }
}

private struct GlassCapsuleButtonBody: View {
    let configuration: ButtonStyle.Configuration
    @State private var isHovered: Bool = false

    var body: some View {
        configuration.label
            .background(
                Capsule()
                    .fill(Color.primary.opacity(configuration.isPressed ? 0.16 : (isHovered ? 0.08 : 0.0)))
            )
            .contentShape(.capsule)
            .glassEffect(.regular, in: .capsule)
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .animation(.easeInOut(duration: 0.10), value: configuration.isPressed)
            .animation(.easeInOut(duration: 0.12), value: isHovered)
            .onHover { hovering in
                isHovered = hovering
            }
    }
}

private struct StaggeredGameCard<Content: View>: View {
    let index: Int
    let generation: Int
    let slideForward: Bool
    let reduceMotion: Bool
    @ViewBuilder let content: () -> Content

    @State private var revealed: Bool = false

    private var shouldAnimateEntry: Bool {
        generation > 0 && !reduceMotion
    }

    var body: some View {
        let isVisible = revealed || !shouldAnimateEntry
        content()
            .opacity(isVisible ? 1.0 : 0.0)
            .offset(x: isVisible ? 0 : (slideForward ? 10 : -10))
            .scaleEffect(isVisible ? 1.0 : 0.985)
            .onAppear {
                revealIfNeeded()
            }
            .onChange(of: shouldAnimateEntry) { _, _ in
                revealIfNeeded()
            }
    }

    private func revealIfNeeded() {
        guard !revealed else { return }
        if !shouldAnimateEntry {
            revealed = true
            return
        }
        let delay = min(0.18, Double(index) * 0.018)
        withAnimation(.spring(response: 0.28, dampingFraction: 0.86).delay(delay)) {
            revealed = true
        }
    }
}

private struct PopoverVisibilityKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

extension EnvironmentValues {
    var isPopoverVisible: Bool {
        get { self[PopoverVisibilityKey.self] }
        set { self[PopoverVisibilityKey.self] = newValue }
    }
}

private struct PanelWindowAccessor: NSViewRepresentable {
    let onResolve: (NSWindow?) -> Void
    let onVisibilityChange: (Bool) -> Void

    @MainActor
    final class WindowObservingView: NSView {
        var onWindowChange: (() -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            onWindowChange?()
        }
    }

    @MainActor
    final class Coordinator: NSObject {
        private var windowObservation: NSKeyValueObservation?
        private weak var observedWindow: NSWindow?
        var onResolve: (NSWindow?) -> Void
        var onVisibilityChange: (Bool) -> Void

        init(
            onResolve: @escaping (NSWindow?) -> Void,
            onVisibilityChange: @escaping (Bool) -> Void
        ) {
            self.onResolve = onResolve
            self.onVisibilityChange = onVisibilityChange
        }

        func scheduleSync(for view: NSView?) {
            Task { @MainActor [weak self, weak view] in
                guard let self else { return }
                let win = view?.window
                self.onResolve(win)
                self.attach(to: win)
            }
        }

        func attach(to window: NSWindow?) {
            guard observedWindow !== window else { return }
            windowObservation?.invalidate()
            windowObservation = nil
            observedWindow = window

            guard let window else {
                onVisibilityChange(false)
                return
            }

            onVisibilityChange(window.isVisible)
            windowObservation = window.observe(\.isVisible, options: [.new]) { [weak self] win, _ in
                MainActor.assumeIsolated {
                    self?.onVisibilityChange(win.isVisible)
                }
            }
        }

        nonisolated deinit {
            MainActor.assumeIsolated {
                windowObservation?.invalidate()
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onResolve: onResolve, onVisibilityChange: onVisibilityChange)
    }

    func makeNSView(context: Context) -> WindowObservingView {
        let view = WindowObservingView(frame: .zero)
        let coordinator = context.coordinator
        view.onWindowChange = { [weak coordinator, weak view] in
            coordinator?.scheduleSync(for: view)
        }
        coordinator.scheduleSync(for: view)
        return view
    }

    func updateNSView(_ nsView: WindowObservingView, context: Context) {
        let coordinator = context.coordinator
        coordinator.onResolve = onResolve
        coordinator.onVisibilityChange = onVisibilityChange
        nsView.onWindowChange = { [weak coordinator, weak nsView] in
            coordinator?.scheduleSync(for: nsView)
        }
        coordinator.scheduleSync(for: nsView)
    }
}
