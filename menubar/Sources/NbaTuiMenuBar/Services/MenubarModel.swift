import AppKit
import Foundation
import Observation
import ServiceManagement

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
        static let compactTickerEnabled = "compactTickerEnabled"
        static let appLanguage = AppLanguage.defaultsKey
        static let fontTheme = AppFontTheme.defaultsKey
        static let standingsSyncedDate = "standingsSyncedDate"
        static let standingsSyncedFinalIds = "standingsSyncedFinalIds"
    }

    var appLanguage: AppLanguage {
        didSet {
            UserDefaults.standard.set(appLanguage.rawValue, forKey: DefaultsKey.appLanguage)
            if oldValue != appLanguage {
                headerDateText = GameTimeFormatter.headerDateLabel(for: selectedDate, locale: appLanguage.locale)
            }
        }
    }

    var fontTheme: AppFontTheme {
        didSet {
            UserDefaults.standard.set(fontTheme.rawValue, forKey: DefaultsKey.fontTheme)
        }
    }

    var favoriteTeamTricode: String {
        didSet {
            UserDefaults.standard.set(favoriteTeamTricode, forKey: DefaultsKey.favoriteTeamTricode)
            if oldValue != favoriteTeamTricode {
                rebuildDisplayedSections()
                updateClutchPulseTask()
            }
        }
    }

    var repoPath: String {
        didSet {
            UserDefaults.standard.set(repoPath, forKey: DefaultsKey.repoPath)
        }
    }

    var compactTickerEnabled: Bool {
        didSet {
            UserDefaults.standard.set(compactTickerEnabled, forKey: DefaultsKey.compactTickerEnabled)
        }
    }

    var todayGames: [Game] = [] {
        didSet {
            updateClutchPulseTask()
        }
    }
    var browsedGames: [Game] = []
    var selectedDate: Date
    private(set) var selectedDateString: String
    private(set) var displayedDateString: String
    private(set) var headerDateText: String
    private(set) var todayDateString: String
    var isDateLoadPending: Bool = false

    private(set) var liveGames: [Game] = []
    private(set) var scheduledGames: [Game] = []
    private(set) var finalGames: [Game] = []

    var lastUpdated: Date?
    var hasLoadedOnce: Bool = false
    var isRefreshing: Bool = false
    var isRestartingBackend: Bool = false
    var backendState: BackendState = .idle {
        didSet {
            updateIconFillProgress()
        }
    }
    var statusNotice: String?
    var dismissedBannerKey: String?
    var pinnedGameId: String? {
        didSet {
            updateClutchPulseTask()
        }
    }
    private(set) var clutchPulseStep: Int? = nil
    private(set) var reduceMotionEnabled: Bool = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    var popoverOpenCount: Int = 0
    var launchAtLoginStatus: SMAppService.Status = .notRegistered
    var iconFillProgress: Double = 0.0

    // MARK: - Game Detail State (P2-2)

    var selectedDetailGame: Game?
    var detailBoxScore: BoxScoreGame?
    var detailScoreCurve: [ScoreCurvePoint]?
    var standingsByTeamId: [Int: StandingEntry] = [:]
    var isLoadingDetail: Bool = false
    var detailError: String?
    var halftimeTickerByGameId: [String: String] = [:]
    private var halftimeFetchingIds: Set<String> = []
    private var scoreCurveCache: [String: ScoreCurveCacheEntry] = [:]
    private let liveScoreCurveTTL: TimeInterval = 10

    // MARK: - Panel Navigation

    private(set) var routeStack: [PanelRoute] = [.games]
    let teamHub: TeamHubStore
    @ObservationIgnored weak var mainPanelWindow: NSWindow?

    var currentRoute: PanelRoute {
        routeStack.last ?? .games
    }

    var showingSettings: Bool {
        get {
            if case .settings = currentRoute { return true }
            return false
        }
        set {
            if newValue {
                openSettings()
            } else if showingSettings {
                popRoute()
            }
        }
    }

    var isShowingGameDetail: Bool {
        if case .detail = currentRoute { return true }
        return false
    }

    private let dataClient: NbaDataClient
    private let backendSupervisor: BackendSupervisor
    private var pollingTask: Task<Void, Never>?
    private var dateFetchTask: Task<Void, Never>?
    private var prefetchTask: Task<Void, Never>?
    private var detailPollingTask: Task<Void, Never>?
    @ObservationIgnored private var detailCurveTask: Task<Void, Never>?
    @ObservationIgnored private var detailCurveGeneration = 0
    private var standingsFetchTask: Task<Void, Never>?
    private var standingsFetchIsForced: Bool = false
    private var postGameStandingsRefreshTask: Task<Void, Never>?
    private var cacheSaveTask: Task<Void, Never>?
    @ObservationIgnored private var clutchPulseTask: Task<Void, Never>?
    @ObservationIgnored private var clutchPulseGeneration = 0
    private var knownFinalGamesDate: String = ""
    private var knownTodayFinalGameIds: Set<String> = []
    private var dateLoadSequence: Int = 0
    private var browsedRefreshSequence: Int = 0
    private var cachedGamesByDate: [String: [Game]] = [:]
    private var cachedDateOrder: [String] = []
    private var hasPrefetchedAdjacentDates: Bool = false
    private var hasLoadedStandings: Bool = false
    private var lastStandingsLoadedAt: Date? = nil
    private let standingsStaleInterval: TimeInterval = 15 * 60
    private let regularPollingIntervalSeconds: Int = 60
    private let clutchPollingIntervalSeconds: Int = 15
    private var livePollingActivity: NSObjectProtocol?
    private var hasStarted: Bool = false
    private var wakeObserver: NSObjectProtocol?
    private var terminateObserver: NSObjectProtocol?
    @ObservationIgnored private var accessibilityObserver: NSObjectProtocol?

    init(
        dataClient: NbaDataClient = NbaDataClient(),
        backendSupervisor: BackendSupervisor? = nil
    ) {
        self.dataClient = dataClient
        self.backendSupervisor = backendSupervisor ?? BackendSupervisor(dataClient: dataClient)
        self.teamHub = TeamHubStore(dataClient: dataClient)

        AppFontRegistry.registerBundledFonts()
        let initialLanguage = AppLanguage.storedOrSystem
        self.appLanguage = initialLanguage
        self.fontTheme = AppFontTheme.storedOrDefault

        let today = Calendar.current.startOfDay(for: Date())
        let todayStr = GameTimeFormatter.localDateString(for: today)
        self.selectedDate = today
        self.selectedDateString = todayStr
        self.displayedDateString = todayStr
        self.headerDateText = GameTimeFormatter.headerDateLabel(for: today, locale: initialLanguage.locale)
        self.todayDateString = todayStr

        let defaults = UserDefaults.standard
        self.favoriteTeamTricode = defaults.string(forKey: DefaultsKey.favoriteTeamTricode) ?? ""
        self.compactTickerEnabled = defaults.bool(forKey: DefaultsKey.compactTickerEnabled)
        let storedSyncedDate = defaults.string(forKey: DefaultsKey.standingsSyncedDate) ?? ""
        if storedSyncedDate == todayStr {
            self.knownFinalGamesDate = storedSyncedDate
            self.knownTodayFinalGameIds = Set(defaults.stringArray(forKey: DefaultsKey.standingsSyncedFinalIds) ?? [])
        }

        let storedPath = defaults.string(forKey: DefaultsKey.repoPath) ?? ""
        if !storedPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self.repoPath = storedPath
        } else if let probed = BackendSupervisor.probeDefaultRepoPath() {
            self.repoPath = probed
            defaults.set(probed, forKey: DefaultsKey.repoPath)
        } else {
            self.repoPath = ""
        }

        restoreFromLocalCache()
        registerLifecycleObservers()
        refreshLaunchAtLoginStatus()
        Task { @MainActor [weak self] in
            self?.start()
        }
    }

    // MARK: - Derived Game Lists

    var isViewingToday: Bool {
        selectedDateString == todayDateString
    }

    var isDisplayingToday: Bool {
        displayedDateString == todayDateString
    }

    var games: [Game] {
        isDisplayingToday ? todayGames : browsedGames
    }

    var liveGameCount: Int {
        liveGames.count
    }

    private var shouldPulseClutchScoreboard: Bool {
        selectedTickerGame?.isClutchTime == true && !reduceMotionEnabled
    }

    private static let clutchPulseSchedule: [(step: Int, durationMs: Int)] = [
        (0, 92),
        (1, 92),
        (2, 92),
        (3, 92),
        (4, 92),
        (5, 640)
    ]

    /// Drives the menu bar clutch heartbeat from a regular MainActor async loop
    /// instead of SwiftUI's `TimelineView(.animation)` inside `MenuBarExtra`'s label.
    /// `MenuBarExtraHost.requestUpdate(after:)` re-enqueues synchronously onto
    /// `UpdateGroup.dispatchActions()` for `.animation` timelines, which livelocks
    /// the main thread and prevents the autorelease pool from draining.
    private func updateClutchPulseTask() {
        guard shouldPulseClutchScoreboard else {
            clutchPulseGeneration += 1
            clutchPulseTask?.cancel()
            clutchPulseTask = nil
            if clutchPulseStep != nil {
                clutchPulseStep = nil
            }
            return
        }

        guard clutchPulseTask == nil else { return }

        clutchPulseGeneration += 1
        let generation = clutchPulseGeneration
        clutchPulseTask = Task { @MainActor [weak self] in
            var index = 0
            while !Task.isCancelled {
                guard let self, self.shouldPulseClutchScoreboard else { break }
                let entry = Self.clutchPulseSchedule[index]
                if self.clutchPulseStep != entry.step {
                    self.clutchPulseStep = entry.step
                }
                index = (index + 1) % Self.clutchPulseSchedule.count
                do {
                    try await Task.sleep(for: .milliseconds(entry.durationMs))
                } catch {
                    break
                }
            }
            if let self, self.clutchPulseGeneration == generation {
                self.clutchPulseTask = nil
                if !self.shouldPulseClutchScoreboard, self.clutchPulseStep != nil {
                    self.clutchPulseStep = nil
                }
            }
        }
    }

    private struct SectionSortKey: Equatable {
        let id: String
        let status: Int
        let home: String
        let away: String
        let utc: String?
        let etDate: String?
        let localDate: String?
        let statusText: String

        init(_ game: Game) {
            id = game.gameId
            status = game.gameStatus
            home = game.homeTeam.teamTricode
            away = game.awayTeam.teamTricode
            utc = game.gameTimeUTC
            etDate = game.gameDateET
            localDate = game.localDate
            statusText = GameTimeFormatter.tipOffStatusCacheKey(for: game)
        }
    }

    @ObservationIgnored private var sectionSortKeys: [SectionSortKey] = []
    @ObservationIgnored private var sectionSortFavorite = ""
    @ObservationIgnored private var sectionOrder: ([Int], [Int], [Int]) = ([], [], [])

    private func rebuildDisplayedSections() {
        let source = games
        let sameOrder = favoriteTeamTricode == sectionSortFavorite
            && source.count == sectionSortKeys.count
            && zip(source, sectionSortKeys).allSatisfy { SectionSortKey($0.0) == $0.1 }

        if !sameOrder {
            sectionSortKeys = source.map(SectionSortKey.init)
            sectionSortFavorite = favoriteTeamTricode
            var live: [Int] = []
            var scheduled: [Int] = []
            var final: [Int] = []
            for (index, game) in source.enumerated() {
                if game.isLive {
                    live.append(index)
                } else if game.isScheduled {
                    scheduled.append(index)
                } else if game.isFinal {
                    final.append(index)
                }
            }
            let ordered: (Int, Int) -> Bool = { self.sortForSection(source[$0], source[$1]) }
            live.sort(by: ordered)
            scheduled.sort(by: ordered)
            final.sort(by: ordered)
            sectionOrder = (live, scheduled, final)
        }

        let live = sectionOrder.0.map { source[$0] }
        let scheduled = sectionOrder.1.map { source[$0] }
        let final = sectionOrder.2.map { source[$0] }
        if liveGames != live { liveGames = live }
        if scheduledGames != scheduled { scheduledGames = scheduled }
        if finalGames != final { finalGames = final }
        prefetchHalftimeSummaries(for: live)
    }

    private func prefetchHalftimeSummaries(for liveList: [Game]) {
        guard backendState.isRunning else { return }
        let activeHalftimeIds = Set(liveList.filter { GameTimeFormatter.isHalftime(for: $0) }.map(\.gameId))

        // Evict stale halftime summaries once a game resumes 3Q or finishes
        for cachedId in halftimeTickerByGameId.keys where !activeHalftimeIds.contains(cachedId) {
            halftimeTickerByGameId.removeValue(forKey: cachedId)
        }

        for game in liveList where activeHalftimeIds.contains(game.gameId) {
            let gameId = game.gameId
            guard halftimeTickerByGameId[gameId] == nil, !halftimeFetchingIds.contains(gameId) else {
                continue
            }
            halftimeFetchingIds.insert(gameId)
            Task { @MainActor [weak self] in
                guard let self else { return }
                defer { self.halftimeFetchingIds.remove(gameId) }
                do {
                    let box = try await self.dataClient.fetchBoxScore(gameId: gameId, timeout: 12.0)
                    if let formatted = Self.formatHalftimeTicker(from: box) {
                        self.halftimeTickerByGameId[gameId] = formatted
                        self.schedulePersistLocalCache()
                    }
                } catch {
                    // Best-effort lazy halftime ticker; silently skip on transient failure.
                }
            }
        }
    }

    private static func formatHalftimeTicker(from box: BoxScoreGame) -> String? {
        func teamSegment(_ team: BoxScoreTeam) -> String? {
            let leaders = team.topPerformers.filter { $0.statistics.points > 0 }
            guard !leaders.isEmpty else { return nil }
            let entries = leaders.map { player -> String in
                let s = player.statistics
                var parts = ["\(s.points)p"]
                if s.reboundsTotal >= 3 { parts.append("\(s.reboundsTotal)r") }
                if s.assists >= 3 { parts.append("\(s.assists)a") }
                return "\(player.displayName) \(parts.joined(separator: " "))"
            }
            return "\(team.teamTricode): " + entries.joined(separator: " · ")
        }

        let segments = [teamSegment(box.awayTeam), teamSegment(box.homeTeam)].compactMap { $0 }
        guard !segments.isEmpty else { return nil }
        return segments.joined(separator: "   •   ")
    }

    private func cacheGames(_ games: [Game], forDate dateString: String) {
        cachedGamesByDate[dateString] = games
        if let existingIdx = cachedDateOrder.firstIndex(of: dateString) {
            cachedDateOrder.remove(at: existingIdx)
        }
        cachedDateOrder.append(dateString)

        let maxCachedDates = 30
        while cachedDateOrder.count > maxCachedDates {
            let oldest = cachedDateOrder.removeFirst()
            if oldest != todayDateString && oldest != selectedDateString && oldest != displayedDateString {
                cachedGamesByDate.removeValue(forKey: oldest)
            }
        }
        schedulePersistLocalCache()
    }

    private func restoreFromLocalCache() {
        guard let snapshot = LocalSnapshotCache.load() else { return }

        var restoredOrder = snapshot.dateOrder.filter { snapshot.gamesByDate[$0] != nil }
        for key in snapshot.gamesByDate.keys where !restoredOrder.contains(key) {
            restoredOrder.append(key)
        }
        cachedGamesByDate = snapshot.gamesByDate
        cachedDateOrder = restoredOrder

        if let cachedToday = snapshot.gamesByDate[todayDateString] {
            todayGames = cachedToday
            browsedGames = cachedToday
            let activeHalftimeIds = Set(cachedToday.filter { GameTimeFormatter.isHalftime(for: $0) }.map(\.gameId))
            halftimeTickerByGameId = snapshot.halftimeTickerByGameId.filter { activeHalftimeIds.contains($0.key) }
            lastUpdated = snapshot.savedAt
            rebuildDisplayedSections()
            updateIconFillProgress()
        }

        if !snapshot.standings.isEmpty {
            standingsByTeamId = Dictionary(
                snapshot.standings.map { ($0.teamId, $0) },
                uniquingKeysWith: { _, latest in latest }
            )
            hasLoadedStandings = true
            lastStandingsLoadedAt = snapshot.standingsSavedAt
        }
    }

    private func makeLocalCacheSnapshot() -> LocalCacheSnapshot {
        LocalCacheSnapshot(
            savedAt: lastUpdated ?? Date(),
            gamesByDate: cachedGamesByDate,
            dateOrder: cachedDateOrder,
            standings: Array(standingsByTeamId.values),
            standingsSavedAt: lastStandingsLoadedAt,
            halftimeTickerByGameId: halftimeTickerByGameId
        )
    }

    private func schedulePersistLocalCache() {
        cacheSaveTask?.cancel()
        cacheSaveTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled, let self else { return }
            LocalSnapshotCache.saveAsync(self.makeLocalCacheSnapshot())
        }
    }

    private var todayLiveGames: [Game] {
        todayGames.filter(\.isLive).sorted(by: sortForSection)
    }

    private var todayScheduledGames: [Game] {
        todayGames.filter(\.isScheduled).sorted(by: sortForSection)
    }

    // MARK: - Pin & Ticker Formatting (Always Today's Slate)

    func canPin(_ game: Game) -> Bool {
        todayGames.contains(where: { $0.gameId == game.gameId })
    }

    func isGamePinned(_ game: Game) -> Bool {
        pinnedGameId == game.gameId
    }

    func togglePin(for game: Game) {
        if pinnedGameId == game.gameId {
            pinnedGameId = nil
        } else if canPin(game) {
            pinnedGameId = game.gameId
        }
    }

    var selectedTickerGame: Game? {
        if let pinnedGameId,
           let pinned = todayGames.first(where: { $0.gameId == pinnedGameId }) {
            return pinned
        }

        let live = todayLiveGames
        if !favoriteTeamTricode.isEmpty,
           let favLive = live.first(where: { $0.involves(tricode: favoriteTeamTricode) }) {
            return favLive
        }
        if let earliestLive = live.first {
            return earliestLive
        }

        let scheduled = todayScheduledGames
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
            let scorePart = "\(game.awayTeam.teamTricode) \(game.awayTeam.score)–\(game.homeTeam.score) \(game.homeTeam.teamTricode)"
            if compactTickerEnabled {
                return scorePart
            }
            let status = Self.liveStatusText(for: game)
            return "\(scorePart) · \(status)"
        }

        if game.isFinal {
            let scorePart = "\(game.awayTeam.teamTricode) \(game.awayTeam.score)–\(game.homeTeam.score) \(game.homeTeam.teamTricode)"
            if compactTickerEnabled {
                return scorePart
            }
            let status = Self.finalStatusText(for: game)
            return "\(scorePart) · \(status)"
        }

        let localTime = GameTimeFormatter.formattedScheduledTime(for: game)
        return "\(game.awayTeam.teamTricode) vs \(game.homeTeam.teamTricode) \(localTime)"
    }

    static func finalStatusText(for game: Game) -> String {
        let rawFinal = game.gameStatusText.trimmingCharacters(in: .whitespacesAndNewlines)
        return rawFinal.isEmpty ? "Final" : rawFinal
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

    // MARK: - Progressive Icon Fill (P2-3, Today's Slate Only)

    private func updateIconFillProgress() {
        let nextProgress: Double
        if backendState.isRunning, !todayGames.isEmpty {
            let total = todayGames.reduce(0.0) { partial, game in
                partial + Self.gameProgressContribution(for: game)
            }
            nextProgress = total / Double(todayGames.count)
        } else {
            nextProgress = 0.0
        }
        if abs(nextProgress - iconFillProgress) > 0.001 {
            iconFillProgress = nextProgress
        }
    }

    private static func gameProgressContribution(for game: Game) -> Double {
        if game.isFinal {
            return 1.0
        }
        if game.isScheduled {
            return 0.0
        }
        // Live game
        if game.period >= 5 {
            return 0.96
        }
        if game.period <= 0 {
            return 0.04
        }

        if let remainingSec = GameTimeFormatter.remainingClockSeconds(from: game.gameClock) {
            let elapsed = Double(game.period - 1) * 720.0 + max(0.0, 720.0 - remainingSec)
            return min(0.95, max(0.04, elapsed / 2880.0))
        }

        if game.gameStatusText.localizedCaseInsensitiveContains("halftime") {
            return 0.50
        }

        let elapsed = Double(game.period - 1) * 720.0
        return min(0.95, max(0.04, elapsed / 2880.0))
    }

    // MARK: - Multi-Day Switching (P2-1)

    func previousDay() {
        selectDate(GameTimeFormatter.addingDays(-1, to: selectedDate))
    }

    func nextDay() {
        selectDate(GameTimeFormatter.addingDays(1, to: selectedDate))
    }

    func jumpToToday() {
        let today = Calendar.current.startOfDay(for: Date())
        selectDate(today)
    }

    func selectDate(_ targetDate: Date) {
        _ = reconcileCalendarRollover()

        let normalized = Calendar.current.startOfDay(for: targetDate)
        let targetString = GameTimeFormatter.localDateString(for: normalized)
        let nextHeaderLabel = GameTimeFormatter.headerDateLabel(for: normalized, locale: appLanguage.locale)

        if selectedDate != normalized {
            selectedDate = normalized
        }
        if selectedDateString != targetString {
            selectedDateString = targetString
        }
        if headerDateText != nextHeaderLabel {
            headerDateText = nextHeaderLabel
        }

        dateLoadSequence += 1
        browsedRefreshSequence += 1
        let requestSeq = dateLoadSequence
        dateFetchTask?.cancel()
        dateFetchTask = nil

        if targetString == todayDateString {
            applyDisplayedDate(todayDateString, games: todayGames)
            return
        }

        if let cached = cachedGamesByDate[targetString] {
            applyDisplayedDate(targetString, games: cached)
            if cached.contains(where: \.isLive), backendState.isRunning {
                fetchBrowsedDate(dateString: targetString, sequence: requestSeq, showLoading: false, debounceMs: 0)
            }
            return
        }

        if !isDateLoadPending {
            isDateLoadPending = true
        }
        fetchBrowsedDate(dateString: targetString, sequence: requestSeq, showLoading: true, debounceMs: 120)
    }

    private func applyDisplayedDate(_ dateString: String, games: [Game]) {
        if browsedGames != games {
            browsedGames = games
        }
        if displayedDateString != dateString {
            displayedDateString = dateString
        }
        if isDateLoadPending {
            isDateLoadPending = false
        }
        rebuildDisplayedSections()
    }

    private func fetchBrowsedDate(dateString: String, sequence: Int, showLoading: Bool, debounceMs: Int) {
        dateFetchTask = Task { @MainActor [weak self] in
            guard let self else { return }
            if showLoading && !self.isDateLoadPending {
                self.isDateLoadPending = true
            }
            defer {
                if self.dateLoadSequence == sequence && self.isDateLoadPending {
                    self.isDateLoadPending = false
                }
            }

            if debounceMs > 0 {
                try? await Task.sleep(for: .milliseconds(debounceMs))
                guard !Task.isCancelled, self.dateLoadSequence == sequence else { return }
            }

            if !self.backendState.isRunning {
                let ensureResult = await self.backendSupervisor.ensureBackendRunning(repoPath: self.repoPath)
                guard !Task.isCancelled, self.dateLoadSequence == sequence else { return }
                switch ensureResult {
                case let .running(owned):
                    self.backendState = .running(owned: owned)
                case .needsRepoPath:
                    self.backendState = .needsRepoPath
                    return
                case let .invalidRepo(path):
                    self.backendState = .invalidRepo(repoPath: path)
                    return
                case let .missingVenv(path):
                    self.backendState = .missingVenv(repoPath: path)
                    return
                case let .failed(message):
                    self.backendState = .offline(message)
                    return
                }
            }

            do {
                let fetched = try await self.dataClient.fetchGames(forDate: dateString, timeout: 25.0)
                guard !Task.isCancelled, self.dateLoadSequence == sequence else { return }
                self.cacheGames(fetched, forDate: dateString)
                if self.selectedDateString == dateString {
                    self.applyDisplayedDate(dateString, games: fetched)
                    self.syncSelectedDetailGame(from: fetched)
                }
                if self.statusNotice != nil {
                    self.statusNotice = nil
                }
            } catch {
                guard !Task.isCancelled, self.dateLoadSequence == sequence else { return }
                guard self.selectedDateString == dateString else { return }
                if self.displayedDateString != dateString || !showLoading {
                    self.statusNotice = "Failed to load games for \(dateString): \(error.localizedDescription)"
                }
            }
        }
    }

    private func prefetchAdjacentDatesIfNeeded() {
        guard !hasPrefetchedAdjacentDates, backendState.isRunning else { return }
        hasPrefetchedAdjacentDates = true

        let baseDate = Calendar.current.startOfDay(for: Date())
        let candidateDates = [
            GameTimeFormatter.localDateString(for: GameTimeFormatter.addingDays(-1, to: baseDate)),
            GameTimeFormatter.localDateString(for: GameTimeFormatter.addingDays(1, to: baseDate))
        ]

        prefetchTask?.cancel()
        prefetchTask = Task(priority: .utility) { @MainActor [weak self] in
            guard let self else { return }
            for dateStr in candidateDates {
                guard !Task.isCancelled else { return }
                if self.cachedGamesByDate[dateStr] != nil { continue }
                do {
                    let fetched = try await self.dataClient.fetchGames(forDate: dateStr, timeout: 20.0)
                    guard !Task.isCancelled else { return }
                    self.cacheGames(fetched, forDate: dateStr)
                    if self.selectedDateString == dateStr {
                        self.applyDisplayedDate(dateStr, games: fetched)
                    }
                } catch {
                    // Best-effort background prefetch; ignore transient errors.
                }
            }
        }
    }

    @discardableResult
    private func reconcileCalendarRollover() -> Bool {
        let now = Date()
        let currentToday = GameTimeFormatter.localDateString(for: now)
        guard currentToday != todayDateString else {
            return false
        }
        let wasViewingToday = isViewingToday
        todayDateString = currentToday
        hasPrefetchedAdjacentDates = false
        cachedGamesByDate.removeValue(forKey: currentToday)
        if wasViewingToday {
            let normalizedToday = Calendar.current.startOfDay(for: now)
            selectedDate = normalizedToday
            selectedDateString = currentToday
            displayedDateString = currentToday
            headerDateText = GameTimeFormatter.headerDateLabel(for: normalizedToday, locale: appLanguage.locale)
            browsedGames = []
            if isDateLoadPending {
                isDateLoadPending = false
            }
            rebuildDisplayedSections()
        }
        return true
    }

    // MARK: - Panel Navigation

    func openSettings() {
        if case .settings = currentRoute { return }
        TeamHubWindowController.shared.closeAnimated()
        routeStack.append(.settings)
    }

    func popRoute() {
        guard routeStack.count > 1 else { return }
        let leaving = routeStack.removeLast()
        applyRouteAfterPop(leaving: leaving)
    }

    func setTeamHubTab(_ tab: TeamHubTab) {
        teamHub.selectedTab = tab
    }

    func openTeamHub(
        _ team: TeamRef,
        tab: TeamHubTab = .overview,
        anchorWindow: NSWindow? = nil,
        anchorScreenRect: NSRect? = nil
    ) {
        guard team.teamId != 0 else { return }

        if case .settings = currentRoute {
            routeStack.removeLast()
        }

        TeamHubWindowController.shared.noteTeamSelection()

        let isSameTeam = teamHub.selectedTeam?.teamId == team.teamId
        teamHub.select(team, tab: isSameTeam ? teamHub.selectedTab : tab)
        if isSameTeam {
            teamHub.selectedTab = tab
        }

        TeamHubWindowController.shared.show(
            model: self,
            anchorWindow: anchorWindow ?? resolvedMainPanelWindow(),
            anchorScreenRect: anchorScreenRect
        )

        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.ensureBackendReadyForTeamHub()
            await self.loadStandingsIfNeeded()
            await self.teamHub.load(team: team)
        }
    }

    func openTeamHub(
        standing: StandingEntry,
        tab: TeamHubTab = .overview,
        anchorWindow: NSWindow? = nil,
        anchorScreenRect: NSRect? = nil
    ) {
        openTeamHub(
            TeamRef(standing: standing),
            tab: tab,
            anchorWindow: anchorWindow,
            anchorScreenRect: anchorScreenRect
        )
    }

    func retryTeamHubInfo() async {
        await ensureBackendReadyForTeamHub()
        await teamHub.retryInfo()
    }

    func retryTeamHubRoster() async {
        await ensureBackendReadyForTeamHub()
        await teamHub.retryRoster()
    }

    func retryTeamHubGamelog() async {
        await ensureBackendReadyForTeamHub()
        await teamHub.retryGamelog()
    }

    func handleTeamHubDidClose() {
        teamHub.resetVisibleState()
    }

    func resolvedMainPanelWindow() -> NSWindow? {
        if let mainPanelWindow, mainPanelWindow.isVisible {
            return mainPanelWindow
        }
        return NSApp.windows
            .filter { window in
                window.isVisible
                    && !StandingsWindowController.shared.owns(window)
                    && abs(window.frame.width - 404) < 1.5
            }
            .max(by: { $0.frame.maxY < $1.frame.maxY })
    }

    func toggleFavoriteTeam(for team: TeamRef) {
        let tricode = team.resolvedTricode
        guard !tricode.isEmpty else { return }
        if favoriteTeamTricode.caseInsensitiveCompare(tricode) == .orderedSame {
            favoriteTeamTricode = ""
        } else {
            favoriteTeamTricode = tricode
        }
    }

    func isFavoriteTeam(_ team: TeamRef) -> Bool {
        let tricode = team.resolvedTricode
        guard !tricode.isEmpty, !favoriteTeamTricode.isEmpty else { return false }
        return favoriteTeamTricode.caseInsensitiveCompare(tricode) == .orderedSame
    }

    private func applyRouteAfterPop(leaving: PanelRoute) {
        switch leaving {
        case .detail:
            if case .detail = currentRoute {
                break
            }
            if !routeStack.contains(where: { if case .detail = $0 { return true }; return false }) {
                stopDetailPresentation()
            }
        case .settings, .games:
            break
        }

        if case let .detail(gameId) = currentRoute {
            restoreDetailIfNeeded(gameId: gameId)
        }
    }

    private func restoreDetailIfNeeded(gameId: String) {
        if selectedDetailGame?.gameId == gameId {
            if selectedDetailGame?.isScheduled == true {
                return
            }
            if detailBoxScore == nil && !isLoadingDetail, let game = selectedDetailGame {
                startBoxScorePolling(for: game)
            }
            return
        }

        if let match = games.first(where: { $0.gameId == gameId })
            ?? todayGames.first(where: { $0.gameId == gameId })
            ?? browsedGames.first(where: { $0.gameId == gameId }) {
            selectedDetailGame = match
            if match.isScheduled {
                isLoadingDetail = standingsByTeamId.isEmpty
                Task { @MainActor [weak self] in
                    await self?.loadStandingsIfNeeded(showLoadingOnDetail: true)
                }
            } else {
                startBoxScorePolling(for: match)
            }
        }
    }

    private func stopDetailPresentation() {
        cancelDetailCurveRefresh()
        detailPollingTask?.cancel()
        detailPollingTask = nil
        selectedDetailGame = nil
        detailBoxScore = nil
        detailScoreCurve = nil
        detailError = nil
        isLoadingDetail = false
    }

    @discardableResult
    private func ensureBackendReadyForTeamHub() async -> Bool {
        if backendState.isRunning { return true }
        let ensureResult = await backendSupervisor.ensureBackendRunning(repoPath: repoPath)
        switch ensureResult {
        case let .running(owned):
            backendState = .running(owned: owned)
            return true
        case .needsRepoPath:
            backendState = .needsRepoPath
        case let .invalidRepo(path):
            backendState = .invalidRepo(repoPath: path)
        case let .missingVenv(path):
            backendState = .missingVenv(repoPath: path)
        case let .failed(message):
            backendState = .offline(message)
        }
        return false
    }

    // MARK: - Game Detail & Standings (P2-2, P2-4)

    func openGameDetail(_ game: Game) {
        if case .settings = currentRoute {
            routeStack.removeLast()
        }

        cancelDetailCurveRefresh()
        selectedDetailGame = game
        detailBoxScore = nil
        detailScoreCurve = nil
        detailError = nil
        detailPollingTask?.cancel()
        detailPollingTask = nil

        if case .detail = currentRoute {
            routeStack[routeStack.count - 1] = .detail(gameId: game.gameId)
        } else {
            routeStack.append(.detail(gameId: game.gameId))
        }

        if game.isScheduled {
            isLoadingDetail = standingsByTeamId.isEmpty
            Task { @MainActor [weak self] in
                await self?.loadStandingsIfNeeded(showLoadingOnDetail: true)
            }
            return
        }

        startBoxScorePolling(for: game)
    }

    func closeGameDetail() {
        if case .detail = currentRoute {
            popRoute()
            return
        }
        stopDetailPresentation()
    }

    func retryDetailLoad() {
        guard let game = selectedDetailGame else { return }
        if game.isScheduled {
            detailError = nil
            isLoadingDetail = true
            Task { @MainActor [weak self] in
                await self?.loadStandingsIfNeeded(force: true, showLoadingOnDetail: true)
            }
        } else {
            startBoxScorePolling(for: game)
        }
    }

    private func startBoxScorePolling(for game: Game) {
        detailPollingTask?.cancel()
        cancelDetailCurveRefresh()
        let gameId = game.gameId
        let shouldPollWhileLive = game.isLive

        if let cached = reusableCachedScoreCurve(gameId: gameId, isFinal: game.isFinal) {
            detailScoreCurve = cached
        }

        detailPollingTask = Task { @MainActor [weak self] in
            guard !Task.isCancelled, let self, self.selectedDetailGame?.gameId == gameId else { return }
            self.isLoadingDetail = true
            self.detailError = nil

            do {
                self.startDetailCurveRefresh(gameId: gameId, isFinal: game.isFinal)
                let boxScore = try await self.dataClient.fetchBoxScore(gameId: gameId)
                guard !Task.isCancelled, self.selectedDetailGame?.gameId == gameId else { return }
                self.detailBoxScore = boxScore
                self.syncGames(from: boxScore)
                self.isLoadingDetail = false
                self.detailError = nil

                if boxScore.gameStatus == 3 {
                    if !game.isFinal {
                        self.startDetailCurveRefresh(gameId: gameId, isFinal: true)
                    }
                    return
                }
                if !shouldPollWhileLive {
                    return
                }
            } catch {
                guard !Task.isCancelled, self.selectedDetailGame?.gameId == gameId else { return }
                self.cancelDetailCurveRefresh()
                self.isLoadingDetail = false
                self.detailError = error.localizedDescription
                return
            }

            while !Task.isCancelled {
                let interval = self.detailPollingIntervalSeconds(for: self.detailBoxScore)
                try? await Task.sleep(for: .seconds(interval))
                if Task.isCancelled { break }
                guard self.selectedDetailGame?.gameId == gameId else { break }

                do {
                    let updated = try await self.dataClient.fetchBoxScore(gameId: gameId)
                    guard !Task.isCancelled, self.selectedDetailGame?.gameId == gameId else { break }
                    if self.detailBoxScore != updated {
                        self.detailBoxScore = updated
                    }
                    self.syncGames(from: updated)
                    if updated.gameStatus == 3 {
                        self.startDetailCurveRefresh(gameId: gameId, isFinal: true)
                        break
                    }
                    self.startDetailCurveRefresh(gameId: gameId, isFinal: false)
                } catch {
                    guard !Task.isCancelled, self.selectedDetailGame?.gameId == gameId else { break }
                    self.cancelDetailCurveRefresh()
                    // Keep the previously loaded box score visible during transient live poll failures.
                }
            }
        }
    }

    private func cancelDetailCurveRefresh() {
        detailCurveGeneration += 1
        detailCurveTask?.cancel()
        detailCurveTask = nil
    }

    private func startDetailCurveRefresh(gameId: String, isFinal: Bool) {
        cancelDetailCurveRefresh()
        if let cached = reusableCachedScoreCurve(gameId: gameId, isFinal: isFinal) {
            if selectedDetailGame?.gameId == gameId, detailScoreCurve != cached {
                detailScoreCurve = cached
            }
            return
        }

        let generation = detailCurveGeneration
        detailCurveTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if self.detailCurveGeneration == generation {
                    self.detailCurveTask = nil
                }
            }
            do {
                let response = try await self.dataClient.fetchScoreCurve(
                    gameId: gameId, isFinal: isFinal, timeout: 12.0
                )
                guard !Task.isCancelled, self.detailCurveGeneration == generation,
                      self.selectedDetailGame?.gameId == gameId else { return }
                if self.scoreCurveCache[gameId]?.isFinal == true && !isFinal { return }
                self.scoreCurveCache[gameId] = ScoreCurveCacheEntry(
                    points: response.points, fetchedAt: Date(), isFinal: isFinal
                )
                if self.detailScoreCurve != response.points {
                    self.detailScoreCurve = response.points
                }
            } catch {
                // Keep the existing chart or quarter summary on transient failure.
            }
        }
    }

    private func reusableCachedScoreCurve(gameId: String, isFinal: Bool) -> [ScoreCurvePoint]? {
        guard let entry = scoreCurveCache[gameId] else { return nil }
        if entry.isFinal {
            return entry.points
        }
        if !isFinal, Date().timeIntervalSince(entry.fetchedAt) < liveScoreCurveTTL {
            return entry.points
        }
        return nil
    }

    private var isStandingsStale: Bool {
        guard let lastStandingsLoadedAt else { return true }
        return Date().timeIntervalSince(lastStandingsLoadedAt) >= standingsStaleInterval
    }

    func loadStandingsIfNeeded(force: Bool = false, showLoadingOnDetail: Bool = false) async {
        if hasLoadedStandings && !force && !standingsByTeamId.isEmpty && !isStandingsStale {
            if showLoadingOnDetail {
                isLoadingDetail = false
            }
            return
        }

        if !backendState.isRunning {
            let ensureResult = await backendSupervisor.ensureBackendRunning(repoPath: repoPath)
            switch ensureResult {
            case let .running(owned):
                backendState = .running(owned: owned)
            case .needsRepoPath:
                backendState = .needsRepoPath
                if showLoadingOnDetail { isLoadingDetail = false }
                return
            case let .invalidRepo(path):
                backendState = .invalidRepo(repoPath: path)
                if showLoadingOnDetail { isLoadingDetail = false }
                return
            case let .missingVenv(path):
                backendState = .missingVenv(repoPath: path)
                if showLoadingOnDetail { isLoadingDetail = false }
                return
            case let .failed(message):
                backendState = .offline(message)
                if showLoadingOnDetail { isLoadingDetail = false }
                return
            }
        }

        if let existingTask = standingsFetchTask {
            if !force || standingsFetchIsForced {
                await existingTask.value
                if showLoadingOnDetail {
                    isLoadingDetail = false
                }
                return
            }
            existingTask.cancel()
            await existingTask.value
        }

        standingsFetchIsForced = force
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let entries = try await self.dataClient.fetchStandings(force: force)
                guard !Task.isCancelled else { return }
                if !entries.isEmpty {
                    self.standingsByTeamId = Dictionary(
                        entries.map { ($0.teamId, $0) },
                        uniquingKeysWith: { _, latest in latest }
                    )
                    self.hasLoadedStandings = true
                    self.lastStandingsLoadedAt = Date()
                    self.schedulePersistLocalCache()
                }
                if showLoadingOnDetail {
                    self.detailError = nil
                }
            } catch {
                if showLoadingOnDetail,
                   self.selectedDetailGame?.isScheduled == true,
                   self.standingsByTeamId.isEmpty {
                    self.detailError = error.localizedDescription
                }
            }
            if showLoadingOnDetail {
                self.isLoadingDetail = false
            }
        }
        standingsFetchTask = task
        await task.value
        standingsFetchTask = nil
        standingsFetchIsForced = false
    }

    private func trackFinalGamesForStandingsRefresh(_ fetchedToday: [Game]) {
        let currentFinalIds = Set(fetchedToday.filter(\.isFinal).map(\.gameId))
        let defaults = UserDefaults.standard

        if knownFinalGamesDate != todayDateString {
            knownFinalGamesDate = todayDateString
            knownTodayFinalGameIds = currentFinalIds
            defaults.set(todayDateString, forKey: DefaultsKey.standingsSyncedDate)
            defaults.set(Array(currentFinalIds), forKey: DefaultsKey.standingsSyncedFinalIds)
            if !currentFinalIds.isEmpty {
                schedulePostGameStandingsRefresh(delaySeconds: 5)
            }
            return
        }

        let newlyFinished = currentFinalIds.subtracting(knownTodayFinalGameIds)
        guard !newlyFinished.isEmpty else { return }

        knownTodayFinalGameIds.formUnion(newlyFinished)
        defaults.set(todayDateString, forKey: DefaultsKey.standingsSyncedDate)
        defaults.set(Array(knownTodayFinalGameIds), forKey: DefaultsKey.standingsSyncedFinalIds)
        schedulePostGameStandingsRefresh(delaySeconds: 15)
    }

    private func schedulePostGameStandingsRefresh(delaySeconds: Int = 15) {
        postGameStandingsRefreshTask?.cancel()
        postGameStandingsRefreshTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delaySeconds))
            guard !Task.isCancelled, let self else { return }
            guard self.backendState.isRunning else { return }
            await self.loadStandingsIfNeeded(force: true)
        }
    }

    private func syncSelectedDetailGame(from updatedGames: [Game]) {
        guard let current = selectedDetailGame,
              let match = updatedGames.first(where: { $0.gameId == current.gameId }) else {
            return
        }
        let wasScheduled = current.isScheduled
        selectedDetailGame = match
        if wasScheduled && match.isLive, case .detail = currentRoute {
            startBoxScorePolling(for: match)
        }
    }

    private func mergedGame(_ existing: Game, with boxScore: BoxScoreGame) -> Game {
        // Never regress a game to an older status or lower score total.
        if boxScore.gameStatus < existing.gameStatus {
            return existing
        }
        let boxTotal = boxScore.homeTeam.score + boxScore.awayTeam.score
        let curTotal = existing.homeTeam.score + existing.awayTeam.score
        if boxScore.gameStatus == existing.gameStatus
            && boxTotal < curTotal
            && boxScore.period <= existing.period {
            return existing
        }

        let formattedClock = boxScore.gameClock.isEmpty
            ? existing.gameClock
            : Game.formatReadableClock(boxScore.gameClock)
        let statusText = boxScore.gameStatusText.isEmpty
            ? existing.gameStatusText
            : boxScore.gameStatusText

        return Game(
            gameId: existing.gameId,
            gameStatus: boxScore.gameStatus,
            gameStatusText: statusText,
            period: boxScore.period > 0 ? boxScore.period : existing.period,
            gameClock: formattedClock,
            gameTimeUTC: existing.gameTimeUTC,
            gameDateET: existing.gameDateET,
            localDate: existing.localDate,
            homeTeam: GameTeam(
                teamId: existing.homeTeam.teamId,
                teamName: existing.homeTeam.teamName,
                teamCity: existing.homeTeam.teamCity,
                teamTricode: existing.homeTeam.teamTricode,
                score: boxScore.homeTeam.score
            ),
            awayTeam: GameTeam(
                teamId: existing.awayTeam.teamId,
                teamName: existing.awayTeam.teamName,
                teamCity: existing.awayTeam.teamCity,
                teamTricode: existing.awayTeam.teamTricode,
                score: boxScore.awayTeam.score
            )
        )
    }

    private func syncGames(from boxScore: BoxScoreGame) {
        var didUpdateToday = false
        if let idx = todayGames.firstIndex(where: { $0.gameId == boxScore.gameId }) {
            let updated = mergedGame(todayGames[idx], with: boxScore)
            if updated != todayGames[idx] {
                todayGames[idx] = updated
                didUpdateToday = true
            }
        }

        var didUpdateBrowsed = false
        if let idx = browsedGames.firstIndex(where: { $0.gameId == boxScore.gameId }) {
            let updated = mergedGame(browsedGames[idx], with: boxScore)
            if updated != browsedGames[idx] {
                browsedGames[idx] = updated
                didUpdateBrowsed = true
            }
        }

        if let current = selectedDetailGame, current.gameId == boxScore.gameId {
            let updated = mergedGame(current, with: boxScore)
            if updated != current {
                selectedDetailGame = updated
            }
        }

        if didUpdateToday {
            cacheGames(todayGames, forDate: todayDateString)
            updateIconFillProgress()
            updateLivePollingActivity()
            trackFinalGamesForStandingsRefresh(todayGames)
        }
        if didUpdateToday && isDisplayingToday {
            browsedGames = todayGames
            rebuildDisplayedSections()
        } else if didUpdateBrowsed {
            cacheGames(browsedGames, forDate: displayedDateString)
            rebuildDisplayedSections()
        }
    }

    /// 60s during regular time; 15s when any live game enters official NBA Clutch Time
    /// (last 5 minutes of Q4 or OT with a score differential <= 5 points).
    private var currentPollingIntervalSeconds: Int {
        todayGames.contains(where: \.isClutchTime)
            ? clutchPollingIntervalSeconds
            : regularPollingIntervalSeconds
    }

    private func detailPollingIntervalSeconds(for boxScore: BoxScoreGame?) -> Int {
        if let boxScore,
           boxScore.gameStatus == 2,
           boxScore.period >= 4,
           abs(boxScore.homeTeam.score - boxScore.awayTeam.score) <= 5,
           let remaining = Game.parseRemainingSeconds(boxScore.gameClock),
           remaining <= 300.0 {
            return clutchPollingIntervalSeconds
        }
        if selectedDetailGame?.isClutchTime == true {
            return clutchPollingIntervalSeconds
        }
        return regularPollingIntervalSeconds
    }

    private func updateLivePollingActivity() {
        let hasLive = todayGames.contains(where: \.isLive)
        if hasLive && livePollingActivity == nil {
            livePollingActivity = ProcessInfo.processInfo.beginActivity(
                options: [.userInitiatedAllowingIdleSystemSleep],
                reason: "Keeping live NBA scores up to date in the menu bar"
            )
        } else if !hasLive, let activity = livePollingActivity {
            ProcessInfo.processInfo.endActivity(activity)
            livePollingActivity = nil
        }
    }

    // MARK: - Polling & Lifecycle

    func start() {
        guard !hasStarted else { return }
        hasStarted = true
        TeamLogoCache.prewarmAllLogos()

        pollingTask = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.refresh()

            while !Task.isCancelled {
                let interval = self.currentPollingIntervalSeconds
                try? await Task.sleep(for: .seconds(interval))
                if Task.isCancelled { break }
                await self.refresh()
            }
        }
    }

    func popoverDidOpen() {
        popoverOpenCount &+= 1
        refreshLaunchAtLoginStatus()

        let didRollDay = reconcileCalendarRollover()
        if didRollDay || lastUpdated == nil || Date().timeIntervalSince(lastUpdated ?? .distantPast) > 10 {
            Task { @MainActor [weak self] in
                await self?.refresh()
            }
        }
    }

    func restartBackend() async {
        guard !isRestartingBackend else { return }
        isRestartingBackend = true
        defer { isRestartingBackend = false }

        dismissedBannerKey = nil
        statusNotice = nil
        backendState = .starting

        let ensureResult = await backendSupervisor.restartBackend(repoPath: repoPath)
        switch ensureResult {
        case let .running(owned):
            backendState = .running(owned: owned)
            hasLoadedStandings = false
            lastStandingsLoadedAt = nil
            await refresh()
            if !standingsByTeamId.isEmpty {
                await loadStandingsIfNeeded(force: true)
            }
        case .needsRepoPath:
            backendState = .needsRepoPath
        case let .invalidRepo(path):
            backendState = .invalidRepo(repoPath: path)
        case let .missingVenv(path):
            backendState = .missingVenv(repoPath: path)
        case let .failed(message):
            backendState = .offline(message)
        }
    }

    func refresh(restartExistingBackend: Bool = false) async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        _ = reconcileCalendarRollover()
        dismissedBannerKey = nil

        let skippedEnsure = backendState.isRunning && !restartExistingBackend
        if !skippedEnsure {
            guard await ensureBackendForRefresh(forceRestart: restartExistingBackend) else { return }
        }

        do {
            let fetchedToday: [Game]
            do {
                fetchedToday = try await dataClient.fetchTodayGames()
            } catch {
                guard !Task.isCancelled else { return }
                guard skippedEnsure else { throw error }
                // The cached running state may outlive the backend process.
                guard await ensureBackendForRefresh(forceRestart: false) else { return }
                fetchedToday = try await dataClient.fetchTodayGames()
            }
            if todayGames != fetchedToday {
                todayGames = fetchedToday
            }
            cacheGames(fetchedToday, forDate: todayDateString)
            updateIconFillProgress()
            updateLivePollingActivity()
            trackFinalGamesForStandingsRefresh(fetchedToday)

            if let pinnedGameId, !fetchedToday.contains(where: { $0.gameId == pinnedGameId }) {
                self.pinnedGameId = nil
            }

            if selectedDateString == todayDateString {
                applyDisplayedDate(todayDateString, games: fetchedToday)
                syncSelectedDetailGame(from: fetchedToday)
            } else if isDisplayingToday {
                rebuildDisplayedSections()
                syncSelectedDetailGame(from: fetchedToday)
            } else if !isDateLoadPending,
                      selectedDateString == displayedDateString,
                      browsedGames.contains(where: \.isLive) {
                let browsedDateStr = displayedDateString
                browsedRefreshSequence += 1
                let seq = browsedRefreshSequence
                do {
                    let refreshedBrowsed = try await dataClient.fetchGames(forDate: browsedDateStr, timeout: 25.0)
                    if browsedRefreshSequence == seq,
                       !isDateLoadPending,
                       selectedDateString == browsedDateStr,
                       displayedDateString == browsedDateStr {
                        cacheGames(refreshedBrowsed, forDate: browsedDateStr)
                        if browsedGames != refreshedBrowsed {
                            browsedGames = refreshedBrowsed
                        }
                        rebuildDisplayedSections()
                        syncSelectedDetailGame(from: refreshedBrowsed)
                    }
                } catch {
                    // Keep existing browsed games if background refresh for non-today live date fails.
                }
            }

            lastUpdated = Date()
            if !hasLoadedOnce {
                hasLoadedOnce = true
            }
            if statusNotice != nil, selectedDateString == displayedDateString {
                statusNotice = nil
            }
            prefetchAdjacentDatesIfNeeded()
        } catch {
            guard !Task.isCancelled else { return }
            backendState = .offline(error.localizedDescription)
        }
    }

    private func ensureBackendForRefresh(forceRestart: Bool) async -> Bool {
        backendState = .starting
        let result = await backendSupervisor.ensureBackendRunning(
            repoPath: repoPath, forceRestartExisting: forceRestart
        )
        guard !Task.isCancelled else { return false }
        switch result {
        case let .running(owned):
            backendState = .running(owned: owned)
            return true
        case .needsRepoPath:
            backendState = .needsRepoPath
        case let .invalidRepo(path):
            backendState = .invalidRepo(repoPath: path)
        case let .missingVenv(path):
            backendState = .missingVenv(repoPath: path)
        case let .failed(message):
            backendState = .offline(message)
        }
        return false
    }

    func dismissBanner(key: String) {
        if statusNotice != nil {
            statusNotice = nil
        } else {
            dismissedBannerKey = key
        }
    }

    // MARK: - Launch at Login (SMAppService)

    var isRunningFromAppBundle: Bool {
        Bundle.main.bundleURL.pathExtension.lowercased() == "app"
    }

    var isLaunchAtLoginEnabled: Bool {
        launchAtLoginStatus == .enabled
    }

    var launchAtLoginRequiresApproval: Bool {
        launchAtLoginStatus == .requiresApproval
    }

    func refreshLaunchAtLoginStatus() {
        guard isRunningFromAppBundle else {
            launchAtLoginStatus = .notRegistered
            return
        }
        launchAtLoginStatus = SMAppService.mainApp.status
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        guard isRunningFromAppBundle else {
            statusNotice = "Launch at Login requires running NbaTuiMenuBar.app (unavailable in swift run)."
            refreshLaunchAtLoginStatus()
            return
        }

        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            statusNotice = nil
        } catch {
            statusNotice = "Could not update Launch at Login: \(error.localizedDescription)"
        }
        refreshLaunchAtLoginStatus()
    }

    func toggleLaunchAtLogin() {
        setLaunchAtLogin(!isLaunchAtLoginEnabled)
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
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

    func openBackendLog() {
        let logURL = BackendSupervisor.logFileURL
        guard FileManager.default.fileExists(atPath: logURL.path) else { return }
        NSWorkspace.shared.open(logURL)
    }

    func revealBackendLog() {
        let logURL = BackendSupervisor.logFileURL
        if FileManager.default.fileExists(atPath: logURL.path) {
            NSWorkspace.shared.activateFileViewerSelecting([logURL])
        } else {
            let dirURL = logURL.deletingLastPathComponent()
            if FileManager.default.fileExists(atPath: dirURL.path) {
                NSWorkspace.shared.open(dirURL)
            }
        }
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

        accessibilityObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let next = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
                if self.reduceMotionEnabled != next {
                    self.reduceMotionEnabled = next
                }
                self.updateClutchPulseTask()
            }
        }
    }

    private func handleWillTerminate() {
        pollingTask?.cancel()
        pollingTask = nil
        dateFetchTask?.cancel()
        dateFetchTask = nil
        prefetchTask?.cancel()
        prefetchTask = nil
        detailPollingTask?.cancel()
        detailPollingTask = nil
        cancelDetailCurveRefresh()
        standingsFetchTask?.cancel()
        standingsFetchTask = nil
        postGameStandingsRefreshTask?.cancel()
        postGameStandingsRefreshTask = nil
        cacheSaveTask?.cancel()
        cacheSaveTask = nil
        clutchPulseGeneration += 1
        clutchPulseTask?.cancel()
        clutchPulseTask = nil
        TeamHubWindowController.shared.closeImmediately()
        teamHub.resetVisibleState()
        if !cachedGamesByDate.isEmpty || !standingsByTeamId.isEmpty {
            LocalSnapshotCache.saveSync(makeLocalCacheSnapshot())
        }

        if let livePollingActivity {
            ProcessInfo.processInfo.endActivity(livePollingActivity)
            self.livePollingActivity = nil
        }

        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
            self.wakeObserver = nil
        }
        if let terminateObserver {
            NotificationCenter.default.removeObserver(terminateObserver)
            self.terminateObserver = nil
        }
        if let accessibilityObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(accessibilityObserver)
            self.accessibilityObserver = nil
        }

        backendSupervisor.stopBackendOnQuit()
    }
}

private struct ScoreCurveCacheEntry: Sendable {
    let points: [ScoreCurvePoint]
    let fetchedAt: Date
    let isFinal: Bool
}
