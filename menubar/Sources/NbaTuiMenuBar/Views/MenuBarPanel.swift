import AppKit
import SwiftUI

struct MenuBarPanel: View {
    @Bindable var model: MenubarModel
    @State private var listContentHeight: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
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
        .frame(width: 364)
        .background {
            if !model.showingSettings && model.selectedDetailGame == nil {
                multiDayKeyboardShortcuts
            }
        }
        .onAppear {
            model.popoverDidOpen()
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
                        .buttonStyle(.plain)
                        .keyboardShortcut(",", modifiers: .command)
                        .contentShape(.capsule)
                        .glassEffect(.regular.interactive(), in: .capsule)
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
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.escape, modifiers: [])
                .contentShape(.capsule)
                .glassEffect(.regular.interactive(), in: .capsule)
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
                            }
                            .buttonStyle(.plain)
                            .contentShape(.capsule)
                            .glassEffect(.regular.interactive(), in: .capsule)
                            .help(isPinned ? "Unpin from menu bar" : "Pin to menu bar")
                        }

                        moreMenuButton
                    }
                }
            } else {
                HStack(spacing: 0) {
                    Button {
                        model.previousDay()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 10, weight: .semibold))
                            .frame(width: 22, height: 26)
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.leftArrow, modifiers: [])
                    .contentShape(Rectangle())
                    .help("Previous day (← or [)")

                    Button {
                        if !model.isViewingToday {
                            model.jumpToToday()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(headerDateText)
                                .font(.system(.caption, design: .rounded, weight: .semibold))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)

                            Text("·")
                                .font(.caption)
                                .foregroundStyle(.tertiary)

                            if !model.backendState.isRunning {
                                Text(headerUnavailableText)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            } else if model.liveGameCount > 0 {
                                HStack(spacing: 3) {
                                    Circle()
                                        .fill(Color.red)
                                        .frame(width: 5, height: 5)
                                    Text("\(model.liveGameCount) Live")
                                        .font(.caption.weight(.medium))
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)
                                }
                            } else if (model.isViewingToday && !model.hasLoadedOnce) || model.isLoadingSelectedDate {
                                Text("Loading…")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            } else {
                                Text(headerGameCountText)
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                        }
                        .padding(.horizontal, 4)
                        .padding(.vertical, 5)
                    }
                    .buttonStyle(.plain)
                    .help(model.isViewingToday ? "Today's games" : "Click to jump to today (T)")

                    Button {
                        model.nextDay()
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .frame(width: 22, height: 26)
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.rightArrow, modifiers: [])
                    .contentShape(Rectangle())
                    .help("Next day (→ or ])")
                }
                .padding(.horizontal, 2)
                .glassEffect(.regular.interactive(), in: .capsule)
                .transaction { $0.animation = nil }

                if !model.isViewingToday {
                    Button {
                        model.jumpToToday()
                    } label: {
                        Text("Today")
                            .font(.caption2.weight(.semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut("t", modifiers: [])
                    .contentShape(.capsule)
                    .glassEffect(.regular.interactive(), in: .capsule)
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
                            .frame(width: 26, height: 26)
                        }
                        .buttonStyle(.plain)
                        .disabled(model.isRefreshing)
                        .keyboardShortcut("r", modifiers: .command)
                        .contentShape(.capsule)
                        .glassEffect(.regular.interactive(), in: .capsule)
                        .help("Refresh games")

                        Button {
                            model.showingSettings = true
                        } label: {
                            Image(systemName: "gearshape")
                                .font(.system(size: 11, weight: .semibold))
                                .frame(width: 26, height: 26)
                        }
                        .buttonStyle(.plain)
                        .keyboardShortcut(",", modifiers: .command)
                        .contentShape(.capsule)
                        .glassEffect(.regular.interactive(), in: .capsule)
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
        .frame(width: 26, height: 26)
        .contentShape(.capsule)
        .glassEffect(.regular.interactive(), in: .capsule)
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
            let needsScrollFade = listContentHeight > 460
            let scrollBottomPadding: CGFloat = needsScrollFade ? 16 : 2
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 7) {
                        Color.clear
                            .frame(height: 0)
                            .id("gamesTop")

                        if !model.liveGames.isEmpty {
                            sectionHeader("Live")
                            ForEach(model.liveGames) { game in
                                gameRow(for: game)
                            }
                        }

                        if !model.scheduledGames.isEmpty {
                            sectionHeader("Scheduled")
                            ForEach(model.scheduledGames) { game in
                                gameRow(for: game)
                            }
                        }

                        if !model.finalGames.isEmpty {
                            sectionHeader("Final")
                            ForEach(model.finalGames) { game in
                                gameRow(for: game)
                            }
                        }
                    }
                    .padding(.top, 2)
                    .onGeometryChange(for: CGFloat.self) { geometry in
                        ceil(geometry.size.height)
                    } action: { newHeight in
                        if abs(newHeight - listContentHeight) > 0.5 {
                            listContentHeight = newHeight
                        }
                    }
                    .padding(.bottom, scrollBottomPadding)
                }
                .scrollIndicators(.hidden)
                .frame(height: listContentHeight > 0 ? min(listContentHeight + scrollBottomPadding, 460) : nil)
                .frame(maxHeight: 460)
                .mask {
                    if needsScrollFade {
                        VStack(spacing: 0) {
                            Color.black
                            LinearGradient(
                                colors: [.black, .clear],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .frame(height: 20)
                        }
                    } else {
                        Color.black
                    }
                }
                .onAppear {
                    if !model.liveGames.isEmpty {
                        proxy.scrollTo("gamesTop", anchor: .top)
                    }
                }
                .onChange(of: model.popoverOpenCount) { _, _ in
                    if !model.liveGames.isEmpty {
                        proxy.scrollTo("gamesTop", anchor: .top)
                    }
                }
                .onChange(of: model.selectedDateString) { _, _ in
                    proxy.scrollTo("gamesTop", anchor: .top)
                }
            }
        }
    }

    private func gameRow(for game: Game) -> some View {
        GameRowView(
            game: game,
            favoriteTricode: model.favoriteTeamTricode,
            isPinned: model.isGamePinned(game),
            isCompact: model.games.count >= 10,
            onTogglePin: model.canPin(game) ? { model.togglePin(for: game) } : nil,
            onSelect: { model.openGameDetail(game) }
        )
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.primary.opacity(0.75))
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
                        .foregroundStyle(.primary.opacity(0.68))
                        .lineLimit(1)
                }

                Spacer()

                Button {
                    model.openNbaTui()
                } label: {
                    Label("Open nbatui", systemImage: "terminal")
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                .keyboardShortcut("o", modifiers: .command)
                .contentShape(.capsule)
                .glassEffect(.regular.interactive(), in: .capsule)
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
