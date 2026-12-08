import AppKit
import SwiftUI

struct MenuBarPanel: View {
    @Bindable var model: MenubarModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var scrollPosition = ScrollPosition(edge: .top)
    @State private var measuredGamesHeight: CGFloat = 0
    @State private var hostWindow: NSWindow?

    private let gameGridColumns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            headerView

            if model.showingSettings {
                SettingsPanelView(model: model)
            } else if let detailGame = model.selectedDetailGame {
                GameDetailView(model: model, game: detailGame)
            } else {
                gamesContentView
            }

            footerView
        }
        .padding(14)
        .frame(width: 404)
        .background {
            ZStack {
                PanelWindowAccessor { resolved in
                    if hostWindow !== resolved {
                        hostWindow = resolved
                    }
                }
                if colorScheme == .dark {
                    Color.black.opacity(0.18)
                }
                if !model.showingSettings && model.selectedDetailGame == nil {
                    multiDayKeyboardShortcuts
                }
            }
        }
        .onAppear {
            model.popoverDidOpen()
        }
        .onDisappear {
            StandingsWindowController.shared.closeImmediately()
        }
    }

    // MARK: - Header

    private var headerView: some View {
        HStack(spacing: 6) {
            if model.showingSettings {
                Text("Settings")
                    .font(.system(.caption, design: .rounded, weight: .semibold))
                    .lineLimit(1)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .glassEffect(.regular, in: .capsule)

                Spacer()

                GlassEffectContainer(spacing: 4) {
                    HStack(spacing: 4) {
                        Button {
                            model.showingSettings = false
                        } label: {
                            Text("Done")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(GlassCapsuleButtonStyle())
                        .keyboardShortcut(",", modifiers: .command)
                        .help("Close Settings")

                        moreMenuButton
                    }
                }
            } else if let detailGame = model.selectedDetailGame {
                Button {
                    model.closeGameDetail()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 10, weight: .bold))
                        Text("Back")
                            .font(.caption.weight(.semibold))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .frame(minHeight: 28)
                }
                .buttonStyle(GlassCapsuleButtonStyle())
                .keyboardShortcut(.escape, modifiers: [])
                .help("Back to games")

                Spacer()

                GlassEffectContainer(spacing: 4) {
                    HStack(spacing: 4) {
                        if model.canPin(detailGame) {
                            let isPinned = model.isGamePinned(detailGame)
                            Button {
                                model.togglePin(for: detailGame)
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: isPinned ? "pin.fill" : "pin")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(isPinned ? Color.accentColor : .primary)
                                    Text(isPinned ? "Pinned" : "Pin")
                                        .font(.caption.weight(.medium))
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .frame(minHeight: 28)
                            }
                            .buttonStyle(GlassCapsuleButtonStyle())
                            .help(isPinned ? "Unpin from menu bar" : "Pin to menu bar")
                        }

                        moreMenuButton
                    }
                }
            } else {
                HStack(spacing: 0) {
                    DateStepperButton(
                        systemImage: "chevron.left",
                        helpText: "Previous day (← or [)",
                        shortcut: .leftArrow
                    ) {
                        model.previousDay()
                    }

                    Button {
                        if !model.isViewingToday {
                            model.jumpToToday()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(headerDateText)
                                .font(.system(.caption, design: .rounded, weight: .semibold))
                                .lineLimit(1)

                            Text("·")
                                .font(.caption)
                                .foregroundStyle(colorScheme == .dark ? Color.primary.opacity(0.55) : Color.primary.opacity(0.45))

                            if !model.backendState.isRunning {
                                Text(headerUnavailableText)
                                    .font(.caption)
                                    .foregroundStyle(colorScheme == .dark ? Color.primary.opacity(0.78) : Color.secondary)
                                    .lineLimit(1)
                            } else if model.liveGameCount > 0 {
                                HStack(spacing: 3) {
                                    Circle()
                                        .fill(Color.red)
                                        .frame(width: 5, height: 5)
                                    Text("\(model.liveGameCount) Live")
                                        .font(.caption.weight(.medium))
                                        .monospacedDigit()
                                        .foregroundStyle(colorScheme == .dark ? Color.primary.opacity(0.88) : Color.secondary)
                                        .lineLimit(1)
                                }
                            } else if (model.isViewingToday && !model.hasLoadedOnce) || model.isLoadingSelectedDate {
                                Text("Loading…")
                                    .font(.caption)
                                    .foregroundStyle(colorScheme == .dark ? Color.primary.opacity(0.78) : Color.secondary)
                                    .lineLimit(1)
                            } else {
                                Text(headerGameCountText)
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(colorScheme == .dark ? Color.primary.opacity(0.80) : Color.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .frame(width: 146, height: 28, alignment: .center)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(model.isViewingToday ? "Today's games" : "Click to jump to today (T)")

                    DateStepperButton(
                        systemImage: "chevron.right",
                        helpText: "Next day (→ or ])",
                        shortcut: .rightArrow
                    ) {
                        model.nextDay()
                    }
                }
                .glassEffect(.regular, in: .capsule)
                .transaction { $0.animation = nil }

                if !model.isViewingToday {
                    Button {
                        model.jumpToToday()
                    } label: {
                        Text("Today")
                            .font(.caption2.weight(.semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .frame(minHeight: 28)
                    }
                    .buttonStyle(GlassCapsuleButtonStyle())
                    .transaction { $0.animation = nil }
                    .help("Jump to today (T)")
                }

                Spacer(minLength: 4)

                GlassEffectContainer(spacing: 4) {
                    HStack(spacing: 4) {
                        Button {
                            Task {
                                await model.refresh()
                            }
                        } label: {
                            Group {
                                if model.isRefreshing {
                                    ProgressView()
                                        .controlSize(.small)
                                } else {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.system(size: 11, weight: .semibold))
                                }
                            }
                            .frame(width: 28, height: 28)
                        }
                        .buttonStyle(GlassCapsuleButtonStyle())
                        .disabled(model.isRefreshing)
                        .keyboardShortcut("r", modifiers: .command)
                        .help("Refresh games")

                        Button {
                            model.showingSettings = true
                        } label: {
                            Image(systemName: "gearshape")
                                .font(.system(size: 11, weight: .semibold))
                                .frame(width: 28, height: 28)
                        }
                        .buttonStyle(GlassCapsuleButtonStyle())
                        .keyboardShortcut(",", modifiers: .command)
                        .help("Settings")

                        moreMenuButton
                    }
                }
            }
        }
        .animation(nil, value: model.isViewingToday)
        .animation(nil, value: model.selectedDateString)
    }

    private var moreMenuButton: some View {
        AppKitMenuButton(entries: [
            .item(AppKitMenuItem(
                title: model.isViewingToday ? "Copy Today's Scores" : "Copy Scores",
                isEnabled: { !model.games.isEmpty },
                action: { model.copyTodayScores() }
            )),
            .item(AppKitMenuItem(
                title: "Open Backend Log",
                isEnabled: { model.backendLogExists },
                action: { model.openBackendLog() }
            )),
            .separator,
            .item(AppKitMenuItem(
                title: "Launch at Login",
                isEnabled: { model.isRunningFromAppBundle },
                isChecked: { model.isLaunchAtLoginEnabled },
                action: { model.toggleLaunchAtLogin() }
            )),
            .separator,
            .item(AppKitMenuItem(
                title: "Quit NbaTuiMenuBar",
                keyEquivalent: "q",
                action: { model.quitApp() }
            ))
        ])
        .frame(width: 28, height: 28)
        .contentShape(.capsule)
        .glassEffect(.regular, in: .capsule)
    }

    private var multiDayKeyboardShortcuts: some View {
        ZStack {
            Button("") { model.previousDay() }
                .keyboardShortcut("[", modifiers: [])
            Button("") { model.nextDay() }
                .keyboardShortcut("]", modifiers: [])
            Button("") { model.jumpToToday() }
                .keyboardShortcut("t", modifiers: [])
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .allowsHitTesting(false)
    }

    private var headerDateText: String {
        model.headerDateText
    }

    private var headerGameCountText: String {
        let count = model.games.count
        return count == 1 ? "1 Game" : "\(count) Games"
    }

    private var headerUnavailableText: String {
        switch model.backendState {
        case .idle, .starting:
            return "Starting…"
        case .running, .needsRepoPath, .invalidRepo, .missingVenv, .offline:
            return "Offline"
        }
    }

    // MARK: - Body

    @ViewBuilder
    private var gamesContentView: some View {
        if let notice = activeBannerMessage {
            statusBanner(key: notice.key, message: notice.message, showSettingsButton: notice.suggestSettings)
        }

        if model.games.isEmpty {
            if model.isLoadingSelectedDate || (model.isViewingToday && model.backendState.isRunning && !model.hasLoadedOnce) {
                loadingStateCard
            } else {
                emptyStateCard
            }
        } else {
            let maxScrollHeight: CGFloat = 460
            let baseHeight = measuredGamesHeight > 0 ? measuredGamesHeight : estimatedGamesContentHeight
            let needsScrollFade = baseHeight > maxScrollHeight
            let scrollBottomPadding: CGFloat = needsScrollFade ? 14 : 2
            let resolvedHeight = min(baseHeight + scrollBottomPadding, maxScrollHeight)

            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if !model.liveGames.isEmpty {
                        gameSection(title: "Live", games: model.liveGames)
                    }

                    if !model.scheduledGames.isEmpty {
                        gameSection(title: "Scheduled", games: model.scheduledGames)
                    }

                    if !model.finalGames.isEmpty {
                        gameSection(title: "Final", games: model.finalGames)
                    }
                }
                .padding(.top, 2)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.height
                } action: { newHeight in
                    if abs(newHeight - measuredGamesHeight) > 0.5 {
                        measuredGamesHeight = newHeight
                    }
                }
                .padding(.bottom, scrollBottomPadding)
            }
            .scrollPosition($scrollPosition)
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
                    scrollPosition.scrollTo(edge: .top)
                }
            }
            .onChange(of: model.selectedDateString) { _, _ in
                measuredGamesHeight = 0
                scrollPosition.scrollTo(edge: .top)
            }
        }
    }

    private func gameSection(title: String, games: [Game]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionHeader(title)
            LazyVGrid(columns: gameGridColumns, spacing: 8) {
                ForEach(games) { game in
                    gameRow(for: game)
                }
            }
        }
    }

    private var estimatedGamesContentHeight: CGFloat {
        let isCompact = model.games.count >= 14
        let regularRowHeight: CGFloat = isCompact ? 50 : 56
        let badgedRowHeight: CGFloat = isCompact ? 68 : 74
        let headerHeight: CGFloat = 18
        let sectionSpacing: CGFloat = 8
        let gridSpacing: CGFloat = 8

        func sectionHeight(count: Int, hasBadges: Bool) -> CGFloat {
            guard count > 0 else { return 0 }
            let rows = (count + 1) / 2
            let rowHeight = hasBadges ? badgedRowHeight : regularRowHeight
            return headerHeight + 6 + CGFloat(rows) * rowHeight + CGFloat(max(0, rows - 1)) * gridSpacing
        }

        let heights = [
            sectionHeight(count: model.liveGames.count, hasBadges: true),
            sectionHeight(count: model.scheduledGames.count, hasBadges: true),
            sectionHeight(count: model.finalGames.count, hasBadges: false)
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
            onTogglePin: model.canPin(game) ? { model.togglePin(for: game) } : nil,
            onSelect: { model.openGameDetail(game) }
        )
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.primary.opacity(colorScheme == .dark ? 0.88 : 0.75))
            .padding(.horizontal, 4)
            .padding(.top, 2)
    }

    private var loadingStateCard: some View {
        HStack(spacing: 10) {
            ProgressView()
                .controlSize(.small)

            VStack(alignment: .leading, spacing: 4) {
                Text(model.isViewingToday ? "Loading today's games…" : "Loading games for \(headerDateText)…")
                    .font(.subheadline.weight(.semibold))
                Text("Fetching scoreboard from local service.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private var emptyStateCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(emptyStateTitle)
                .font(.subheadline.weight(.semibold))
            Text(emptyStateSubtitle)
                .font(.caption)
                .foregroundStyle(.secondary)

            if !model.backendState.isRunning {
                HStack(spacing: 8) {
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

                    Button("Settings") {
                        model.showingSettings = true
                    }
                    .controlSize(.small)
                }
                .padding(.top, 2)
            }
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

    private var emptyStateTitle: String {
        switch model.backendState {
        case .starting, .idle:
            return "Starting data service…"
        case .running:
            return model.isViewingToday ? "No games today" : "No games scheduled"
        case .needsRepoPath, .invalidRepo, .missingVenv, .offline:
            return "Backend offline"
        }
    }

    private var emptyStateSubtitle: String {
        switch model.backendState {
        case .starting, .idle:
            return "Waiting for http://127.0.0.1:8765/health"
        case .running:
            return model.isViewingToday
                ? "There are no NBA games scheduled for today."
                : "No NBA games found for \(headerDateText)."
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

    // MARK: - Footer

    private var footerView: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                TimelineView(.periodic(from: .now, by: 15)) { context in
                    Text(footerStatusText(at: context.date))
                        .font(.caption2)
                        .foregroundStyle(.primary.opacity(colorScheme == .dark ? 0.80 : 0.68))
                        .lineLimit(1)
                }

                Spacer()

                HStack(spacing: 6) {
                    Button {
                        StandingsWindowController.shared.toggle(model: model, anchorWindow: hostWindow)
                    } label: {
                        Label("Standings", systemImage: "trophy")
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(GlassCapsuleButtonStyle())
                    .keyboardShortcut("s", modifiers: .command)
                    .help("View Eastern & Western Conference Standings (⌘S)")

                    Button {
                        model.openNbaTui()
                    } label: {
                        Label("Open nbatui", systemImage: "terminal")
                            .font(.caption.weight(.medium))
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
                relative = "Updated just now"
            } else if elapsed < 3600 {
                relative = "Updated \(elapsed / 60)m ago"
            } else {
                relative = "Updated \(elapsed / 3600)h ago"
            }
            return model.backendState.isRunning ? relative : "\(relative) · Offline"
        }
        switch model.backendState {
        case .starting, .idle:
            return "Connecting…"
        case .running:
            return "Connected"
        default:
            return "Offline"
        }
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

private struct PanelWindowAccessor: NSViewRepresentable {
    let onResolve: (NSWindow?) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        Task { @MainActor [weak view] in
            onResolve(view?.window)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        Task { @MainActor [weak nsView] in
            onResolve(nsView?.window)
        }
    }
}
