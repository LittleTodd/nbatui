import AppKit
import Foundation
import Observation

enum BackendState: Equatable, Sendable {
    case idle
    case starting
    case running(owned: Bool)
    case needsRepoPath
    case missingVenv(repoPath: String)
    case invalidRepo(repoPath: String)
    case offline(String)

    var isRunning: Bool {
        if case .running = self { return true }
        return false
    }
}

@Observable
@MainActor
final class MenubarModel {
    private enum DefaultsKey {
        static let favoriteTeamTricode = "favoriteTeamTricode"
        static let repoPath = "nbatuiRepoPath"
    }

    var favoriteTeamTricode: String {
        didSet {
            UserDefaults.standard.set(favoriteTeamTricode, forKey: DefaultsKey.favoriteTeamTricode)
        }
    }

    var repoPath: String {
        didSet {
            UserDefaults.standard.set(repoPath, forKey: DefaultsKey.repoPath)
        }
    }

    var games: [Game] = []
    var lastUpdated: Date?
    var hasLoadedOnce: Bool = false
    var isRefreshing: Bool = false
    var showingSettings: Bool = false
    var backendState: BackendState = .idle
    var statusNotice: String?

    private let dataClient: NbaDataClient
    private let backendSupervisor: BackendSupervisor
    private var pollingTask: Task<Void, Never>?
    private var hasStarted: Bool = false
    private var wakeObserver: NSObjectProtocol?
    private var terminateObserver: NSObjectProtocol?

    init(
        dataClient: NbaDataClient = NbaDataClient(),
        backendSupervisor: BackendSupervisor? = nil
    ) {
        self.dataClient = dataClient
        self.backendSupervisor = backendSupervisor ?? BackendSupervisor(dataClient: dataClient)

        let defaults = UserDefaults.standard
        self.favoriteTeamTricode = defaults.string(forKey: DefaultsKey.favoriteTeamTricode) ?? ""

        let storedPath = defaults.string(forKey: DefaultsKey.repoPath) ?? ""
        if !storedPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self.repoPath = storedPath
        } else if let probed = BackendSupervisor.probeDefaultRepoPath() {
            self.repoPath = probed
            defaults.set(probed, forKey: DefaultsKey.repoPath)
        } else {
            self.repoPath = ""
        }

        registerLifecycleObservers()
        Task { @MainActor [weak self] in
            self?.start()
        }
    }

    // MARK: - Derived Game Lists

    var liveGames: [Game] {
        games.filter(\.isLive).sorted(by: sortForSection)
    }

    var scheduledGames: [Game] {
        games.filter(\.isScheduled).sorted(by: sortForSection)
    }

    var finalGames: [Game] {
        games.filter(\.isFinal).sorted(by: sortForSection)
    }

    var liveGameCount: Int {
        liveGames.count
    }

    // MARK: - Ticker Formatting

    var selectedTickerGame: Game? {
        let live = liveGames
        if !favoriteTeamTricode.isEmpty,
           let favLive = live.first(where: { $0.involves(tricode: favoriteTeamTricode) }) {
            return favLive
        }
        if let earliestLive = live.first {
            return earliestLive
        }

        let scheduled = scheduledGames
        if !favoriteTeamTricode.isEmpty,
           let favScheduled = scheduled.first(where: { $0.involves(tricode: favoriteTeamTricode) }) {
            return favScheduled
        }
        if let nextScheduled = scheduled.first {
            return nextScheduled
        }

        return nil
    }

    var tickerText: String? {
        guard let game = selectedTickerGame else {
            return nil
        }

        if game.isLive {
            let status = Self.liveStatusText(for: game)
            return "\(game.awayTeam.teamTricode) \(game.awayTeam.score)–\(game.homeTeam.score) \(game.homeTeam.teamTricode) · \(status)"
        }

        let localTime = GameTimeFormatter.formattedScheduledTime(for: game)
        return "\(game.awayTeam.teamTricode) vs \(game.homeTeam.teamTricode) \(localTime)"
    }

    static func liveStatusText(for game: Game) -> String {
        let clock = game.gameClock.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawStatus = game.gameStatusText.trimmingCharacters(in: .whitespacesAndNewlines)

        if game.period > 0 {
            let periodLabel: String
            if game.period <= 4 {
                periodLabel = "Q\(game.period)"
            } else if game.period == 5 {
                periodLabel = "OT"
            } else {
                periodLabel = "OT\(game.period - 4)"
            }

            let isZeroOrEmptyClock = clock.isEmpty || clock == "0:00" || clock == "00:00"
            if isZeroOrEmptyClock, !rawStatus.isEmpty {
                return rawStatus
            }
            if !clock.isEmpty {
                return "\(periodLabel) \(clock)"
            }
            return periodLabel
        }

        return rawStatus.isEmpty ? "LIVE" : rawStatus
    }

    private func sortForSection(_ lhs: Game, _ rhs: Game) -> Bool {
        let lhsFavorite = lhs.involves(tricode: favoriteTeamTricode)
        let rhsFavorite = rhs.involves(tricode: favoriteTeamTricode)
        if lhsFavorite != rhsFavorite {
            return lhsFavorite
        }
        return Self.sortByEarliestTipOff(lhs, rhs)
    }

    private static func sortByEarliestTipOff(_ lhs: Game, _ rhs: Game) -> Bool {
        let lhsDate = GameTimeFormatter.tipOffDate(for: lhs)
        let rhsDate = GameTimeFormatter.tipOffDate(for: rhs)
        switch (lhsDate, rhsDate) {
        case let (l?, r?):
            if l != r { return l < r }
        case (_?, nil):
            return true
        case (nil, _?):
            return false
        case (nil, nil):
            break
        }
        return lhs.gameId < rhs.gameId
    }

    // MARK: - Polling & Lifecycle

    func start() {
        guard !hasStarted else { return }
        hasStarted = true

        pollingTask = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.refresh()

            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                if Task.isCancelled { break }
                await self.refresh()
            }
        }
    }

    func popoverDidOpen() {
        if let lastUpdated, Date().timeIntervalSince(lastUpdated) <= 10 {
            return
        }
        Task { @MainActor [weak self] in
            await self?.refresh()
        }
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        if !backendState.isRunning {
            backendState = .starting
        }

        let ensureResult = await backendSupervisor.ensureBackendRunning(repoPath: repoPath)
        switch ensureResult {
        case let .running(owned):
            backendState = .running(owned: owned)
        case .needsRepoPath:
            backendState = .needsRepoPath
            return
        case let .invalidRepo(path):
            backendState = .invalidRepo(repoPath: path)
            return
        case let .missingVenv(path):
            backendState = .missingVenv(repoPath: path)
            return
        case let .failed(message):
            backendState = .offline(message)
            return
        }

        do {
            let fetched = try await dataClient.fetchTodayGames()
            games = fetched
            lastUpdated = Date()
            hasLoadedOnce = true
            statusNotice = nil
        } catch {
            backendState = .offline(error.localizedDescription)
        }
    }

    func updateRepoPath(_ newPath: String) {
        repoPath = newPath.trimmingCharacters(in: .whitespacesAndNewlines)
        Task { @MainActor [weak self] in
            await self?.refresh()
        }
    }

    func openNbaTui() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await backendSupervisor.openNbaTui(repoPath: repoPath)
                statusNotice = nil
            } catch {
                statusNotice = error.localizedDescription
            }
        }
    }

    var backendLogExists: Bool {
        FileManager.default.fileExists(atPath: BackendSupervisor.logFileURL.path)
    }

    func copyTodayScores() {
        let orderedGames = liveGames + scheduledGames + finalGames
        guard !orderedGames.isEmpty else { return }

        let dateLabel = Date.now.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        var lines = ["NBA · \(dateLabel)"]

        for game in orderedGames {
            let away = game.awayTeam.teamTricode
            let home = game.homeTeam.teamTricode
            if game.isLive {
                let status = Self.liveStatusText(for: game)
                lines.append("\(away) \(game.awayTeam.score) – \(game.homeTeam.score) \(home) (\(status))")
            } else if game.isFinal {
                let rawFinal = game.gameStatusText.trimmingCharacters(in: .whitespacesAndNewlines)
                let status = rawFinal.isEmpty ? "Final" : rawFinal
                lines.append("\(away) \(game.awayTeam.score) – \(game.homeTeam.score) \(home) (\(status))")
            } else {
                let tipOff = GameTimeFormatter.formattedScheduledTime(for: game)
                lines.append("\(away) @ \(home) (\(tipOff))")
            }
        }

        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(lines.joined(separator: "\n"), forType: .string)
    }

    func openBackendLog() {
        let logURL = BackendSupervisor.logFileURL
        guard FileManager.default.fileExists(atPath: logURL.path) else { return }
        NSWorkspace.shared.open(logURL)
    }

    func quitApp() {
        handleWillTerminate()
        NSApplication.shared.terminate(nil)
    }

    private func registerLifecycleObservers() {
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.refresh()
            }
        }

        terminateObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleWillTerminate()
            }
        }
    }

    private func handleWillTerminate() {
        pollingTask?.cancel()
        pollingTask = nil

        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
            self.wakeObserver = nil
        }
        if let terminateObserver {
            NotificationCenter.default.removeObserver(terminateObserver)
            self.terminateObserver = nil
        }

        backendSupervisor.stopIfOwned()
    }
}
