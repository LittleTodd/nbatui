import Foundation
import Observation

enum TeamSectionLoadState: Equatable, Sendable {
    case idle
    case loading
    case ready
    case unavailable
    case failed(String)
}

@Observable
@MainActor
final class TeamHubStore {
    private struct CacheEntry {
        var info: TeamInfo?
        var infoLoadedAt: Date?
        var roster: TeamRoster?
        var rosterLoadedAt: Date?
        var gamelog: TeamGamelog?
        var gamelogLoadedAt: Date?
    }

    private(set) var selectedTeam: TeamRef?
    var selectedTab: TeamHubTab = .overview

    private(set) var info: TeamInfo?
    private(set) var roster: TeamRoster?
    private(set) var gamelog: TeamGamelog?

    private(set) var infoState: TeamSectionLoadState = .idle
    private(set) var rosterState: TeamSectionLoadState = .idle
    private(set) var gamelogState: TeamSectionLoadState = .idle

    private let dataClient: NbaDataClient
    private var cache: [Int: CacheEntry] = [:]
    private var teamLoadSequence: Int = 0
    private var infoLoadSequence: Int = 0
    private var rosterLoadSequence: Int = 0
    private var gamelogLoadSequence: Int = 0
    private var loadTask: Task<Void, Never>?

    private let infoTTL: TimeInterval = 6 * 60 * 60
    private let rosterTTL: TimeInterval = 60 * 60
    private let gamelogTTL: TimeInterval = 10 * 60

    init(dataClient: NbaDataClient) {
        self.dataClient = dataClient
    }

    func select(_ team: TeamRef, tab: TeamHubTab) {
        selectedTeam = team
        selectedTab = tab
        applyCachedSnapshot(for: team.teamId)
    }

    func resetVisibleState() {
        loadTask?.cancel()
        loadTask = nil
        teamLoadSequence += 1
        infoLoadSequence += 1
        rosterLoadSequence += 1
        gamelogLoadSequence += 1
        selectedTeam = nil
        selectedTab = .overview
        info = nil
        roster = nil
        gamelog = nil
        infoState = .idle
        rosterState = .idle
        gamelogState = .idle
    }

    func load(team: TeamRef, force: Bool = false) async {
        selectedTeam = team
        applyCachedSnapshot(for: team.teamId)

        teamLoadSequence += 1
        infoLoadSequence += 1
        rosterLoadSequence += 1
        gamelogLoadSequence += 1
        let sequence = teamLoadSequence
        let infoSeq = infoLoadSequence
        let rosterSeq = rosterLoadSequence
        let gamelogSeq = gamelogLoadSequence
        loadTask?.cancel()

        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.performParallelLoad(
                team: team,
                sequence: sequence,
                infoSeq: infoSeq,
                rosterSeq: rosterSeq,
                gamelogSeq: gamelogSeq,
                force: force
            )
        }
        loadTask = task
        await task.value
    }

    func retryInfo() async {
        guard let team = selectedTeam else { return }
        infoLoadSequence += 1
        await loadInfo(teamId: team.teamId, sequence: teamLoadSequence, sectionSequence: infoLoadSequence, force: true)
    }

    func retryRoster() async {
        guard let team = selectedTeam else { return }
        rosterLoadSequence += 1
        await loadRoster(teamId: team.teamId, sequence: teamLoadSequence, sectionSequence: rosterLoadSequence, force: true)
    }

    func retryGamelog() async {
        guard let team = selectedTeam else { return }
        gamelogLoadSequence += 1
        await loadGamelog(teamId: team.teamId, sequence: teamLoadSequence, sectionSequence: gamelogLoadSequence, force: true)
    }

    private func performParallelLoad(
        team: TeamRef,
        sequence: Int,
        infoSeq: Int,
        rosterSeq: Int,
        gamelogSeq: Int,
        force: Bool
    ) async {
        async let infoLoad: Void = loadInfo(teamId: team.teamId, sequence: sequence, sectionSequence: infoSeq, force: force)
        async let rosterLoad: Void = loadRoster(teamId: team.teamId, sequence: sequence, sectionSequence: rosterSeq, force: force)
        async let gamelogLoad: Void = loadGamelog(teamId: team.teamId, sequence: sequence, sectionSequence: gamelogSeq, force: force)
        _ = await (infoLoad, rosterLoad, gamelogLoad)
    }

    private func applyCachedSnapshot(for teamId: Int) {
        let entry = cache[teamId]
        if let cachedInfo = entry?.info, isFresh(entry?.infoLoadedAt, ttl: infoTTL), !cachedInfo.isUnavailable {
            info = cachedInfo
            infoState = .ready
        } else if info?.teamId != teamId {
            info = entry?.info
            infoState = (entry?.info?.isUnavailable == false) ? .ready : .idle
        }

        if let cachedRoster = entry?.roster, isFresh(entry?.rosterLoadedAt, ttl: rosterTTL), !cachedRoster.isUnavailable {
            roster = cachedRoster
            rosterState = .ready
        } else if roster?.teamId != teamId {
            roster = entry?.roster
            rosterState = (entry?.roster?.isUnavailable == false) ? .ready : .idle
        }

        if let cachedGamelog = entry?.gamelog, isFresh(entry?.gamelogLoadedAt, ttl: gamelogTTL), !cachedGamelog.isUnavailable {
            gamelog = cachedGamelog
            gamelogState = .ready
        } else if gamelog?.teamId != teamId {
            gamelog = entry?.gamelog
            gamelogState = (entry?.gamelog?.isUnavailable == false) ? .ready : .idle
        }
    }

    private func loadInfo(teamId: Int, sequence: Int, sectionSequence: Int, force: Bool) async {
        if !force,
           let cached = cache[teamId]?.info,
           isFresh(cache[teamId]?.infoLoadedAt, ttl: infoTTL) {
            guard isCurrent(teamId: teamId, sequence: sequence, sectionSequence: sectionSequence, section: .info) else { return }
            info = cached
            infoState = cached.isUnavailable ? .unavailable : .ready
            return
        }

        if info?.teamId != teamId || info?.isUnavailable != false {
            infoState = .loading
        }

        do {
            let fetched = try await dataClient.fetchTeamInfo(teamId: teamId)
            guard isCurrent(teamId: teamId, sequence: sequence, sectionSequence: sectionSequence, section: .info) else { return }
            var entry = cache[teamId] ?? CacheEntry()
            entry.info = fetched
            entry.infoLoadedAt = Date()
            cache[teamId] = entry
            info = fetched
            infoState = fetched.isUnavailable ? .unavailable : .ready
        } catch {
            guard isCurrent(teamId: teamId, sequence: sequence, sectionSequence: sectionSequence, section: .info) else { return }
            if let cached = cache[teamId]?.info, !cached.isUnavailable {
                info = cached
                infoState = .ready
            } else {
                infoState = .failed(error.localizedDescription)
            }
        }
    }

    private func loadRoster(teamId: Int, sequence: Int, sectionSequence: Int, force: Bool) async {
        if !force,
           let cached = cache[teamId]?.roster,
           isFresh(cache[teamId]?.rosterLoadedAt, ttl: rosterTTL) {
            guard isCurrent(teamId: teamId, sequence: sequence, sectionSequence: sectionSequence, section: .roster) else { return }
            roster = cached
            rosterState = cached.isUnavailable ? .unavailable : .ready
            return
        }

        if roster?.teamId != teamId || roster?.isUnavailable != false {
            rosterState = .loading
        }

        do {
            let fetched = try await dataClient.fetchTeamRoster(teamId: teamId)
            guard isCurrent(teamId: teamId, sequence: sequence, sectionSequence: sectionSequence, section: .roster) else { return }
            var entry = cache[teamId] ?? CacheEntry()
            entry.roster = fetched
            entry.rosterLoadedAt = Date()
            cache[teamId] = entry
            roster = fetched
            rosterState = fetched.isUnavailable ? .unavailable : .ready
        } catch {
            guard isCurrent(teamId: teamId, sequence: sequence, sectionSequence: sectionSequence, section: .roster) else { return }
            if let cached = cache[teamId]?.roster, !cached.isUnavailable {
                roster = cached
                rosterState = .ready
            } else {
                rosterState = .failed(error.localizedDescription)
            }
        }
    }

    private func loadGamelog(teamId: Int, sequence: Int, sectionSequence: Int, force: Bool) async {
        if !force,
           let cached = cache[teamId]?.gamelog,
           isFresh(cache[teamId]?.gamelogLoadedAt, ttl: gamelogTTL) {
            guard isCurrent(teamId: teamId, sequence: sequence, sectionSequence: sectionSequence, section: .gamelog) else { return }
            gamelog = cached
            gamelogState = cached.isUnavailable ? .unavailable : .ready
            return
        }

        if gamelog?.teamId != teamId || gamelog?.isUnavailable != false {
            gamelogState = .loading
        }

        do {
            let fetched = try await dataClient.fetchTeamGamelog(teamId: teamId, lastN: 15)
            guard isCurrent(teamId: teamId, sequence: sequence, sectionSequence: sectionSequence, section: .gamelog) else { return }
            var entry = cache[teamId] ?? CacheEntry()
            entry.gamelog = fetched
            entry.gamelogLoadedAt = Date()
            cache[teamId] = entry
            gamelog = fetched
            gamelogState = fetched.isUnavailable ? .unavailable : .ready
        } catch {
            guard isCurrent(teamId: teamId, sequence: sequence, sectionSequence: sectionSequence, section: .gamelog) else { return }
            if let cached = cache[teamId]?.gamelog, !cached.isUnavailable {
                gamelog = cached
                gamelogState = .ready
            } else {
                gamelogState = .failed(error.localizedDescription)
            }
        }
    }

    private enum SectionKind {
        case info, roster, gamelog
    }

    private func isCurrent(teamId: Int, sequence: Int, sectionSequence: Int, section: SectionKind) -> Bool {
        guard teamLoadSequence == sequence, selectedTeam?.teamId == teamId else { return false }
        switch section {
        case .info: return infoLoadSequence == sectionSequence
        case .roster: return rosterLoadSequence == sectionSequence
        case .gamelog: return gamelogLoadSequence == sectionSequence
        }
    }

    private func isFresh(_ date: Date?, ttl: TimeInterval) -> Bool {
        guard let date else { return false }
        return Date().timeIntervalSince(date) < ttl
    }
}
