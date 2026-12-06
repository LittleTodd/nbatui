import AppKit
import SwiftUI

struct MenuBarPanel: View {
    @Bindable var model: MenubarModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerView

            if model.showingSettings {
                SettingsPanelView(model: model)
            } else {
                gamesContentView
            }

            footerView
        }
        .padding(14)
        .frame(width: 340)
        .onAppear {
            model.popoverDidOpen()
        }
    }

    // MARK: - Header

    private var headerView: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Text("NBA")
                        .font(.system(.subheadline, design: .rounded, weight: .bold))

                    if model.liveGameCount > 0 {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(Color.red)
                                .frame(width: 6, height: 6)
                            Text("\(model.liveGameCount) Live")
                                .font(.caption.weight(.medium))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    } else if model.backendState.isRunning {
                        Text(model.games.isEmpty ? "Today" : "\(model.games.count) Games")
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .glassEffect(.regular.interactive(), in: .capsule)

                Spacer()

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
                                .font(.system(size: 12, weight: .semibold))
                        }
                    }
                    .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
                .disabled(model.isRefreshing)
                .contentShape(.capsule)
                .glassEffect(.regular.interactive(), in: .capsule)
                .help("Refresh games")

                Button {
                    model.showingSettings.toggle()
                } label: {
                    Image(systemName: model.showingSettings ? "xmark" : "gearshape")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
                .contentShape(.capsule)
                .glassEffect(.regular.interactive(), in: .capsule)
                .help(model.showingSettings ? "Close Settings" : "Settings")

                AppKitMenuButton(
                    showingSettings: model.showingSettings,
                    onRefresh: {
                        Task {
                            await model.refresh()
                        }
                    },
                    onToggleSettings: {
                        model.showingSettings.toggle()
                    },
                    onOpenTui: {
                        model.openNbaTui()
                    },
                    onQuit: {
                        model.quitApp()
                    }
                )
                .frame(width: 28, height: 28)
                .contentShape(.capsule)
                .glassEffect(.regular.interactive(), in: .capsule)
            }
        }
    }

    // MARK: - Body

    @ViewBuilder
    private var gamesContentView: some View {
        if let notice = activeBannerMessage {
            statusBanner(notice.message, showSettingsButton: notice.suggestSettings)
        }

        if model.games.isEmpty {
            emptyStateCard
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if !model.liveGames.isEmpty {
                        sectionHeader("Live")
                        ForEach(model.liveGames) { game in
                            GameRowView(game: game, favoriteTricode: model.favoriteTeamTricode)
                        }
                    }

                    if !model.scheduledGames.isEmpty {
                        sectionHeader("Scheduled")
                        ForEach(model.scheduledGames) { game in
                            GameRowView(game: game, favoriteTricode: model.favoriteTeamTricode)
                        }
                    }

                    if !model.finalGames.isEmpty {
                        sectionHeader("Final")
                        ForEach(model.finalGames) { game in
                            GameRowView(game: game, favoriteTricode: model.favoriteTeamTricode)
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .frame(maxHeight: 420)
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
            .padding(.top, 2)
    }

    private var emptyStateCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(emptyStateTitle)
                .font(.subheadline.weight(.semibold))
            Text(emptyStateSubtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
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

    private var emptyStateTitle: String {
        switch model.backendState {
        case .starting, .idle:
            return "Starting data service…"
        case .running:
            return "No games today"
        case .needsRepoPath, .invalidRepo, .missingVenv, .offline:
            return "Backend offline"
        }
    }

    private var emptyStateSubtitle: String {
        switch model.backendState {
        case .starting, .idle:
            return "Waiting for http://127.0.0.1:8765/health"
        case .running:
            return "There are no NBA games scheduled for today."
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

    private var activeBannerMessage: (message: String, suggestSettings: Bool)? {
        if let notice = model.statusNotice {
            return (notice, true)
        }
        switch model.backendState {
        case .idle, .running:
            return nil
        case .starting:
            return model.games.isEmpty ? nil : ("Refreshing backend connection…", false)
        case .needsRepoPath:
            return ("Set your nbatui folder in Settings to auto-start the backend.", true)
        case let .invalidRepo(path):
            return ("data-service/main.py missing in \(path).", true)
        case let .missingVenv(path):
            return ("data-service/venv missing in \(path). Run ./setup.sh first.", true)
        case let .offline(detail):
            return model.games.isEmpty ? nil : ("Backend offline: \(detail)", false)
        }
    }

    private func statusBanner(_ message: String, showSettingsButton: Bool) -> some View {
        HStack(spacing: 8) {
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)

            if showSettingsButton {
                Button("Settings") {
                    model.showingSettings = true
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
                Text(footerStatusText)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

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
                .contentShape(.capsule)
                .glassEffect(.regular.interactive(), in: .capsule)

                Button {
                    model.quitApp()
                } label: {
                    Text("Quit")
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                .contentShape(.capsule)
                .glassEffect(.regular.interactive(), in: .capsule)
            }
        }
    }

    private var footerStatusText: String {
        if let lastUpdated = model.lastUpdated {
            return "Updated \(lastUpdated.formatted(date: .omitted, time: .shortened))"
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
