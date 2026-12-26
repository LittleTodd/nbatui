import Foundation

enum TeamHubTab: String, CaseIterable, Hashable, Sendable, Identifiable {
    case overview
    case roster
    case franchise

    var id: String { rawValue }
}

struct TeamRef: Hashable, Sendable, Equatable, Identifiable {
    let teamId: Int
    let tricode: String
    let teamName: String
    let teamCity: String

    var id: Int { teamId }

    var displayName: String {
        if !teamName.isEmpty { return teamName }
        if !teamCity.isEmpty { return teamCity }
        if !tricode.isEmpty { return tricode }
        return NBATeams.team(forId: teamId)?.name ?? "Team"
    }

    var fullName: String {
        if !teamCity.isEmpty && !teamName.isEmpty {
            return "\(teamCity) \(teamName)"
        }
        if let catalog = NBATeams.team(forId: teamId) {
            return catalog.fullName
        }
        return displayName
    }

    var resolvedTricode: String {
        let trimmed = tricode.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        return NBATeams.team(forId: teamId)?.tricode ?? ""
    }

    init(teamId: Int, tricode: String = "", teamName: String = "", teamCity: String = "") {
        self.teamId = teamId
        let catalog = NBATeams.team(forId: teamId)
        let trimmedTricode = tricode.trimmingCharacters(in: .whitespacesAndNewlines)
        self.tricode = trimmedTricode.isEmpty ? (catalog?.tricode ?? "") : trimmedTricode
        let trimmedName = teamName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.teamName = trimmedName.isEmpty ? (catalog?.name ?? "") : trimmedName
        let trimmedCity = teamCity.trimmingCharacters(in: .whitespacesAndNewlines)
        self.teamCity = trimmedCity.isEmpty ? (catalog?.city ?? "") : trimmedCity
    }

    init(gameTeam: GameTeam) {
        self.init(
            teamId: gameTeam.teamId,
            tricode: gameTeam.teamTricode,
            teamName: gameTeam.teamName,
            teamCity: gameTeam.teamCity
        )
    }

    init(standing: StandingEntry) {
        self.init(
            teamId: standing.teamId,
            tricode: standing.teamAbbreviation,
            teamName: standing.teamName,
            teamCity: standing.teamCity
        )
    }
}

enum PanelRoute: Hashable, Sendable {
    case games
    case detail(gameId: String)
    case team(TeamRef, tab: TeamHubTab)
    case settings
}

// MARK: - Team Info

struct TeamBackground: Codable, Sendable, Equatable {
    let nickname: String?
    let city: String?
    let arena: String?
    let arenaCapacity: Int?
    let owner: String?
    let gm: String?
    let headCoach: String?
    let dLeagueAffiliate: String?
    let yearFounded: Int?

    var isEmpty: Bool {
        [nickname, city, arena, owner, gm, headCoach, dLeagueAffiliate]
            .allSatisfy { ($0 ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            && arenaCapacity == nil
            && yearFounded == nil
    }

    enum CodingKeys: String, CodingKey {
        case nickname, city, arena, arenaCapacity, owner, gm, headCoach, dLeagueAffiliate, yearFounded
    }

    init(
        nickname: String? = nil,
        city: String? = nil,
        arena: String? = nil,
        arenaCapacity: Int? = nil,
        owner: String? = nil,
        gm: String? = nil,
        headCoach: String? = nil,
        dLeagueAffiliate: String? = nil,
        yearFounded: Int? = nil
    ) {
        self.nickname = nickname
        self.city = city
        self.arena = arena
        self.arenaCapacity = arenaCapacity
        self.owner = owner
        self.gm = gm
        self.headCoach = headCoach
        self.dLeagueAffiliate = dLeagueAffiliate
        self.yearFounded = yearFounded
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.nickname = container.decodeFlexibleStringIfPresent(forKeys: [.nickname])
        self.city = container.decodeFlexibleStringIfPresent(forKeys: [.city])
        self.arena = container.decodeFlexibleStringIfPresent(forKeys: [.arena])
        self.arenaCapacity = container.decodeFlexibleIntIfPresent(forKeys: [.arenaCapacity])
        self.owner = container.decodeFlexibleStringIfPresent(forKeys: [.owner])
        self.gm = container.decodeFlexibleStringIfPresent(forKeys: [.gm])
        self.headCoach = container.decodeFlexibleStringIfPresent(forKeys: [.headCoach])
        self.dLeagueAffiliate = container.decodeFlexibleStringIfPresent(forKeys: [.dLeagueAffiliate])
        self.yearFounded = container.decodeFlexibleIntIfPresent(forKeys: [.yearFounded])
    }
}

struct TeamSeasonInfo: Codable, Sendable, Equatable {
    let seasonYear: String?
    let teamCity: String?
    let teamName: String?
    let tricode: String?
    let conference: String?
    let division: String?
    let wins: Int?
    let losses: Int?
    let pct: Double?
    let confRank: Int?
    let divRank: Int?

    var isEmpty: Bool {
        [seasonYear, teamCity, teamName, tricode, conference, division]
            .allSatisfy { ($0 ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            && wins == nil
            && losses == nil
            && pct == nil
            && confRank == nil
            && divRank == nil
    }

    enum CodingKeys: String, CodingKey {
        case seasonYear, teamCity, teamName, tricode, conference, division
        case wins, losses, pct, confRank, divRank
    }

    init(
        seasonYear: String? = nil,
        teamCity: String? = nil,
        teamName: String? = nil,
        tricode: String? = nil,
        conference: String? = nil,
        division: String? = nil,
        wins: Int? = nil,
        losses: Int? = nil,
        pct: Double? = nil,
        confRank: Int? = nil,
        divRank: Int? = nil
    ) {
        self.seasonYear = seasonYear
        self.teamCity = teamCity
        self.teamName = teamName
        self.tricode = tricode
        self.conference = conference
        self.division = division
        self.wins = wins
        self.losses = losses
        self.pct = pct
        self.confRank = confRank
        self.divRank = divRank
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.seasonYear = container.decodeFlexibleStringIfPresent(forKeys: [.seasonYear])
        self.teamCity = container.decodeFlexibleStringIfPresent(forKeys: [.teamCity])
        self.teamName = container.decodeFlexibleStringIfPresent(forKeys: [.teamName])
        self.tricode = container.decodeFlexibleStringIfPresent(forKeys: [.tricode])
        self.conference = container.decodeFlexibleStringIfPresent(forKeys: [.conference])
        self.division = container.decodeFlexibleStringIfPresent(forKeys: [.division])
        self.wins = container.decodeFlexibleIntIfPresent(forKeys: [.wins])
        self.losses = container.decodeFlexibleIntIfPresent(forKeys: [.losses])
        self.pct = container.decodeFlexibleDoubleIfPresent(forKeys: [.pct])
        self.confRank = container.decodeFlexibleIntIfPresent(forKeys: [.confRank])
        self.divRank = container.decodeFlexibleIntIfPresent(forKeys: [.divRank])
    }
}

struct TeamSeasonRanks: Codable, Sendable, Equatable {
    let ptsRank: Int?
    let ptsPg: Double?
    let rebRank: Int?
    let rebPg: Double?
    let astRank: Int?
    let astPg: Double?
    let oppPtsRank: Int?
    let oppPtsPg: Double?

    var isEmpty: Bool {
        ptsRank == nil && ptsPg == nil
            && rebRank == nil && rebPg == nil
            && astRank == nil && astPg == nil
            && oppPtsRank == nil && oppPtsPg == nil
    }

    enum CodingKeys: String, CodingKey {
        case ptsRank, ptsPg, rebRank, rebPg, astRank, astPg, oppPtsRank, oppPtsPg
    }

    init(
        ptsRank: Int? = nil,
        ptsPg: Double? = nil,
        rebRank: Int? = nil,
        rebPg: Double? = nil,
        astRank: Int? = nil,
        astPg: Double? = nil,
        oppPtsRank: Int? = nil,
        oppPtsPg: Double? = nil
    ) {
        self.ptsRank = ptsRank
        self.ptsPg = ptsPg
        self.rebRank = rebRank
        self.rebPg = rebPg
        self.astRank = astRank
        self.astPg = astPg
        self.oppPtsRank = oppPtsRank
        self.oppPtsPg = oppPtsPg
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.ptsRank = container.decodeFlexibleIntIfPresent(forKeys: [.ptsRank])
        self.ptsPg = container.decodeFlexibleDoubleIfPresent(forKeys: [.ptsPg])
        self.rebRank = container.decodeFlexibleIntIfPresent(forKeys: [.rebRank])
        self.rebPg = container.decodeFlexibleDoubleIfPresent(forKeys: [.rebPg])
        self.astRank = container.decodeFlexibleIntIfPresent(forKeys: [.astRank])
        self.astPg = container.decodeFlexibleDoubleIfPresent(forKeys: [.astPg])
        self.oppPtsRank = container.decodeFlexibleIntIfPresent(forKeys: [.oppPtsRank])
        self.oppPtsPg = container.decodeFlexibleDoubleIfPresent(forKeys: [.oppPtsPg])
    }
}

struct TeamAwardYear: Codable, Sendable, Equatable, Identifiable {
    let year: String

    var id: String { year }

    enum CodingKeys: String, CodingKey {
        case year
    }

    init(year: String) {
        self.year = year
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.year = container.decodeFlexibleString(forKeys: [.year])
    }
}

struct TeamRetiredNumber: Codable, Sendable, Equatable, Identifiable {
    let playerId: Int?
    let player: String
    let jersey: String
    let position: String?

    var id: String { "\(playerId ?? 0)-\(jersey)-\(player)" }

    enum CodingKeys: String, CodingKey {
        case playerId, player, jersey, position
    }

    init(playerId: Int? = nil, player: String, jersey: String, position: String? = nil) {
        self.playerId = playerId
        self.player = player
        self.jersey = jersey
        self.position = position
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.playerId = container.decodeFlexibleIntIfPresent(forKeys: [.playerId])
        self.player = container.decodeFlexibleString(forKeys: [.player])
        self.jersey = container.decodeFlexibleString(forKeys: [.jersey])
        self.position = container.decodeFlexibleStringIfPresent(forKeys: [.position])
    }
}

struct TeamHallOfFameMember: Codable, Sendable, Equatable, Identifiable {
    let playerId: Int?
    let player: String
    let position: String?
    let year: String?

    var id: String { "\(playerId ?? 0)-\(player)-\(year ?? "")" }

    enum CodingKeys: String, CodingKey {
        case playerId, player, position, year
    }

    init(playerId: Int? = nil, player: String, position: String? = nil, year: String? = nil) {
        self.playerId = playerId
        self.player = player
        self.position = position
        self.year = year
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.playerId = container.decodeFlexibleIntIfPresent(forKeys: [.playerId])
        self.player = container.decodeFlexibleString(forKeys: [.player])
        self.position = container.decodeFlexibleStringIfPresent(forKeys: [.position])
        self.year = container.decodeFlexibleStringIfPresent(forKeys: [.year])
    }
}

struct TeamInfo: Codable, Sendable, Equatable {
    let teamId: Int
    let background: TeamBackground
    let seasonInfo: TeamSeasonInfo
    let seasonRanks: TeamSeasonRanks
    let championships: [TeamAwardYear]
    let confTitles: [TeamAwardYear]
    let divTitles: [TeamAwardYear]
    let retiredNumbers: [TeamRetiredNumber]
    let hallOfFame: [TeamHallOfFameMember]

    var isUnavailable: Bool {
        background.isEmpty
            && seasonInfo.isEmpty
            && seasonRanks.isEmpty
            && championships.isEmpty
            && confTitles.isEmpty
            && divTitles.isEmpty
            && retiredNumbers.isEmpty
            && hallOfFame.isEmpty
    }

    static func empty(teamId: Int) -> TeamInfo {
        TeamInfo(
            teamId: teamId,
            background: TeamBackground(),
            seasonInfo: TeamSeasonInfo(),
            seasonRanks: TeamSeasonRanks(),
            championships: [],
            confTitles: [],
            divTitles: [],
            retiredNumbers: [],
            hallOfFame: []
        )
    }

    enum CodingKeys: String, CodingKey {
        case teamId, background, seasonInfo, seasonRanks
        case championships, confTitles, divTitles, retiredNumbers, hallOfFame
    }

    init(
        teamId: Int,
        background: TeamBackground,
        seasonInfo: TeamSeasonInfo,
        seasonRanks: TeamSeasonRanks,
        championships: [TeamAwardYear],
        confTitles: [TeamAwardYear],
        divTitles: [TeamAwardYear],
        retiredNumbers: [TeamRetiredNumber],
        hallOfFame: [TeamHallOfFameMember]
    ) {
        self.teamId = teamId
        self.background = background
        self.seasonInfo = seasonInfo
        self.seasonRanks = seasonRanks
        self.championships = championships
        self.confTitles = confTitles
        self.divTitles = divTitles
        self.retiredNumbers = retiredNumbers
        self.hallOfFame = hallOfFame
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.teamId = container.decodeFlexibleInt(forKeys: [.teamId])
        self.background = (try? container.decodeIfPresent(TeamBackground.self, forKey: .background)) ?? TeamBackground()
        self.seasonInfo = (try? container.decodeIfPresent(TeamSeasonInfo.self, forKey: .seasonInfo)) ?? TeamSeasonInfo()
        self.seasonRanks = (try? container.decodeIfPresent(TeamSeasonRanks.self, forKey: .seasonRanks)) ?? TeamSeasonRanks()
        self.championships = (try? container.decodeIfPresent([TeamAwardYear].self, forKey: .championships)) ?? []
        self.confTitles = (try? container.decodeIfPresent([TeamAwardYear].self, forKey: .confTitles)) ?? []
        self.divTitles = (try? container.decodeIfPresent([TeamAwardYear].self, forKey: .divTitles)) ?? []
        self.retiredNumbers = (try? container.decodeIfPresent([TeamRetiredNumber].self, forKey: .retiredNumbers)) ?? []
        self.hallOfFame = (try? container.decodeIfPresent([TeamHallOfFameMember].self, forKey: .hallOfFame)) ?? []
    }
}

// MARK: - Roster

struct TeamPlayerStats: Codable, Sendable, Equatable {
    let gp: Int?
    let ppg: Double?
    let rpg: Double?
    let apg: Double?
    let spg: Double?
    let bpg: Double?
    let fgPct: Double?
    let fg3Pct: Double?
    let ftPct: Double?
    let min: Double?

    enum CodingKeys: String, CodingKey {
        case gp, ppg, rpg, apg, spg, bpg, fgPct, fg3Pct, ftPct, min
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.gp = container.decodeFlexibleIntIfPresent(forKeys: [.gp])
        self.ppg = container.decodeFlexibleDoubleIfPresent(forKeys: [.ppg])
        self.rpg = container.decodeFlexibleDoubleIfPresent(forKeys: [.rpg])
        self.apg = container.decodeFlexibleDoubleIfPresent(forKeys: [.apg])
        self.spg = container.decodeFlexibleDoubleIfPresent(forKeys: [.spg])
        self.bpg = container.decodeFlexibleDoubleIfPresent(forKeys: [.bpg])
        self.fgPct = container.decodeFlexibleDoubleIfPresent(forKeys: [.fgPct])
        self.fg3Pct = container.decodeFlexibleDoubleIfPresent(forKeys: [.fg3Pct])
        self.ftPct = container.decodeFlexibleDoubleIfPresent(forKeys: [.ftPct])
        self.min = container.decodeFlexibleDoubleIfPresent(forKeys: [.min])
    }
}

struct TeamRosterPlayer: Codable, Sendable, Equatable, Identifiable {
    let playerId: Int
    let name: String
    let num: String
    let position: String
    let height: String?
    let weight: String?
    let age: Int?
    let exp: String?
    let school: String?
    let stats: TeamPlayerStats?

    var id: String { playerId == 0 ? "\(name)-\(num)" : String(playerId) }

    var minutesValue: Double {
        stats?.min ?? -1
    }

    var hasSeasonStats: Bool {
        stats != nil
    }

    enum CodingKeys: String, CodingKey {
        case playerId, name, num, position, height, weight, age, exp, school, stats
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.playerId = container.decodeFlexibleInt(forKeys: [.playerId])
        self.name = container.decodeFlexibleString(forKeys: [.name])
        self.num = container.decodeFlexibleString(forKeys: [.num])
        self.position = container.decodeFlexibleString(forKeys: [.position])
        self.height = container.decodeFlexibleStringIfPresent(forKeys: [.height])
        self.weight = container.decodeFlexibleStringIfPresent(forKeys: [.weight])
        self.age = container.decodeFlexibleIntIfPresent(forKeys: [.age])
        self.exp = container.decodeFlexibleStringIfPresent(forKeys: [.exp])
        self.school = container.decodeFlexibleStringIfPresent(forKeys: [.school])
        self.stats = try? container.decodeIfPresent(TeamPlayerStats.self, forKey: .stats)
    }
}

struct TeamCoach: Codable, Sendable, Equatable, Identifiable {
    let coachId: Int?
    let name: String
    let type: String?
    let isAssistant: Bool

    var id: String { "\(coachId ?? 0)-\(name)-\(type ?? "")" }

    enum CodingKeys: String, CodingKey {
        case coachId, name, type, isAssistant
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.coachId = container.decodeFlexibleIntIfPresent(forKeys: [.coachId])
        self.name = container.decodeFlexibleString(forKeys: [.name])
        self.type = container.decodeFlexibleStringIfPresent(forKeys: [.type])
        if let flag = container.decodeFlexibleIntIfPresent(forKeys: [.isAssistant]) {
            self.isAssistant = flag != 0
        } else if let raw = container.decodeFlexibleStringIfPresent(forKeys: [.isAssistant]) {
            self.isAssistant = ["1", "true", "yes"].contains(raw.lowercased())
        } else {
            let typeText = (self.type ?? "").lowercased()
            self.isAssistant = typeText.contains("assistant")
        }
    }
}

struct TeamRoster: Codable, Sendable, Equatable {
    let teamId: Int
    let players: [TeamRosterPlayer]
    let coaches: [TeamCoach]

    var isUnavailable: Bool {
        players.isEmpty
    }

    var sortedByMinutes: [TeamRosterPlayer] {
        players.sorted { lhs, rhs in
            if lhs.minutesValue != rhs.minutesValue {
                return lhs.minutesValue > rhs.minutesValue
            }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    var headCoach: TeamCoach? {
        coaches.first { !$0.isAssistant && !$0.name.isEmpty }
            ?? coaches.first { ($0.type ?? "").localizedCaseInsensitiveContains("head") }
    }

    static func empty(teamId: Int) -> TeamRoster {
        TeamRoster(teamId: teamId, players: [], coaches: [])
    }

    enum CodingKeys: String, CodingKey {
        case teamId, players, coaches
    }

    init(teamId: Int, players: [TeamRosterPlayer], coaches: [TeamCoach]) {
        self.teamId = teamId
        self.players = players
        self.coaches = coaches
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.teamId = container.decodeFlexibleInt(forKeys: [.teamId])
        self.players = (try? container.decodeIfPresent([TeamRosterPlayer].self, forKey: .players)) ?? []
        self.coaches = (try? container.decodeIfPresent([TeamCoach].self, forKey: .coaches)) ?? []
    }
}

// MARK: - Game Log

struct TeamGamelogGame: Codable, Sendable, Equatable, Identifiable {
    let gameId: String
    let date: String
    let matchup: String
    let result: String
    let wins: Int?
    let losses: Int?
    let points: Int?
    let oppPoints: Int?
    let plusMinus: Int?
    let fgm: Int?
    let fga: Int?
    let fgPct: Double?
    let fg3m: Int?
    let fg3a: Int?
    let fg3Pct: Double?
    let reb: Int?
    let ast: Int?

    var id: String {
        if !gameId.isEmpty { return gameId }
        return "\(date)-\(matchup)-\(points ?? 0)"
    }

    var isWin: Bool {
        result.trimmingCharacters(in: .whitespacesAndNewlines).uppercased().hasPrefix("W")
    }

    var isLoss: Bool {
        result.trimmingCharacters(in: .whitespacesAndNewlines).uppercased().hasPrefix("L")
    }

    var isAway: Bool {
        matchup.contains("@")
    }

    var opponentTricode: String {
        let trimmed = matchup.trimmingCharacters(in: .whitespacesAndNewlines)
        if let atRange = trimmed.range(of: "@") {
            return String(trimmed[atRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let vsRange = trimmed.range(of: "vs.", options: .caseInsensitive)
            ?? trimmed.range(of: "vs", options: .caseInsensitive) {
            return String(trimmed[vsRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let parts = trimmed.split(separator: " ")
        return parts.last.map(String.init) ?? ""
    }

    var scoreText: String {
        guard let points, let oppPoints else { return "–" }
        return "\(points)–\(oppPoints)"
    }

    enum CodingKeys: String, CodingKey {
        case gameId, date, matchup, result, wins, losses, points, oppPoints, plusMinus
        case fgm, fga, fgPct, fg3m, fg3a, fg3Pct, reb, ast
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.gameId = container.decodeFlexibleString(forKeys: [.gameId])
        self.date = container.decodeFlexibleString(forKeys: [.date])
        self.matchup = container.decodeFlexibleString(forKeys: [.matchup])
        self.result = container.decodeFlexibleString(forKeys: [.result])
        self.wins = container.decodeFlexibleIntIfPresent(forKeys: [.wins])
        self.losses = container.decodeFlexibleIntIfPresent(forKeys: [.losses])
        self.points = container.decodeFlexibleIntIfPresent(forKeys: [.points])
        self.oppPoints = container.decodeFlexibleIntIfPresent(forKeys: [.oppPoints])
        self.plusMinus = container.decodeFlexibleIntIfPresent(forKeys: [.plusMinus])
        self.fgm = container.decodeFlexibleIntIfPresent(forKeys: [.fgm])
        self.fga = container.decodeFlexibleIntIfPresent(forKeys: [.fga])
        self.fgPct = container.decodeFlexibleDoubleIfPresent(forKeys: [.fgPct])
        self.fg3m = container.decodeFlexibleIntIfPresent(forKeys: [.fg3m])
        self.fg3a = container.decodeFlexibleIntIfPresent(forKeys: [.fg3a])
        self.fg3Pct = container.decodeFlexibleDoubleIfPresent(forKeys: [.fg3Pct])
        self.reb = container.decodeFlexibleIntIfPresent(forKeys: [.reb])
        self.ast = container.decodeFlexibleIntIfPresent(forKeys: [.ast])
    }
}

struct TeamGamelog: Codable, Sendable, Equatable {
    let teamId: Int
    let games: [TeamGamelogGame]
    let streak: Int?
    let streakType: String?

    var isUnavailable: Bool {
        games.isEmpty
    }

    /// Newest-first payload reversed into oldest-to-newest form badges.
    var recentFormOldestToNewest: [TeamGamelogGame] {
        Array(games.prefix(10).reversed())
    }

    static func empty(teamId: Int) -> TeamGamelog {
        TeamGamelog(teamId: teamId, games: [], streak: nil, streakType: nil)
    }

    enum CodingKeys: String, CodingKey {
        case teamId, games, streak, streakType
    }

    init(teamId: Int, games: [TeamGamelogGame], streak: Int?, streakType: String?) {
        self.teamId = teamId
        self.games = games
        self.streak = streak
        self.streakType = streakType
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.teamId = container.decodeFlexibleInt(forKeys: [.teamId])
        self.games = (try? container.decodeIfPresent([TeamGamelogGame].self, forKey: .games)) ?? []
        self.streak = container.decodeFlexibleIntIfPresent(forKeys: [.streak])
        self.streakType = container.decodeFlexibleStringIfPresent(forKeys: [.streakType])
    }
}

enum TeamGamelogFormatting {
    static func displayDate(_ raw: String, locale: Locale) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "–" }

        let parsers: [DateFormatter] = {
            let formats = [
                "yyyy-MM-dd'T'HH:mm:ss",
                "yyyy-MM-dd",
                "MMM dd, yyyy",
                "MMM d, yyyy"
            ]
            return formats.map { format in
                let formatter = DateFormatter()
                formatter.locale = Locale(identifier: "en_US_POSIX")
                formatter.dateFormat = format
                return formatter
            }
        }()

        for parser in parsers {
            if let date = parser.date(from: trimmed) {
                let display = DateFormatter()
                display.locale = locale
                display.setLocalizedDateFormatFromTemplate("MMMd")
                return display.string(from: date)
            }
        }
        return trimmed
    }

    static func matchupLabel(for game: TeamGamelogGame, l10n: L10n) -> String {
        let opponent = game.opponentTricode
        guard !opponent.isEmpty else { return game.matchup }
        if game.isAway {
            return "@ \(opponent)"
        }
        return "\(l10n.t("vs", "vs")) \(opponent)"
    }

    static func shootingSummary(for game: TeamGamelogGame) -> String {
        let fg = formatPct(game.fgPct)
        let three = formatPct(game.fg3Pct)
        return "\(fg) · \(three)"
    }

    static func formatPct(_ value: Double?) -> String {
        guard let value else { return "–" }
        let percent = value <= 1.0 ? value * 100.0 : value
        return String(format: "%.1f%%", percent)
    }

    static func stubGame(from log: TeamGamelogGame, team: TeamRef) -> Game? {
        let gameId = log.gameId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !gameId.isEmpty else { return nil }

        let opponentCode = log.opponentTricode
        let opponentCatalog = NBATeams.team(forTricode: opponentCode)
        let teamScore = log.points ?? 0
        let oppScore = log.oppPoints ?? 0

        let current = GameTeam(
            teamId: team.teamId,
            teamName: team.teamName,
            teamCity: team.teamCity,
            teamTricode: team.resolvedTricode,
            score: teamScore
        )
        let opponent = GameTeam(
            teamId: opponentCatalog?.id ?? 0,
            teamName: opponentCatalog?.name ?? opponentCode,
            teamCity: opponentCatalog?.city ?? "",
            teamTricode: opponentCatalog?.tricode ?? opponentCode,
            score: oppScore
        )

        return Game(
            gameId: gameId,
            gameStatus: 3,
            gameStatusText: "Final",
            homeTeam: log.isAway ? opponent : current,
            awayTeam: log.isAway ? current : opponent
        )
    }
}
