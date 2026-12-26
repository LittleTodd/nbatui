import Foundation

extension KeyedDecodingContainer {
    func decodeFlexibleString(forKeys keys: [Key], default defaultValue: String = "") -> String {
        for key in keys {
            if let str = try? decodeIfPresent(String.self, forKey: key) {
                return str
            }
            if let intVal = try? decodeIfPresent(Int.self, forKey: key) {
                return String(intVal)
            }
            if let doubleVal = try? decodeIfPresent(Double.self, forKey: key) {
                return String(Int(doubleVal))
            }
        }
        return defaultValue
    }

    func decodeFlexibleInt(forKeys keys: [Key], default defaultValue: Int = 0) -> Int {
        for key in keys {
            if let intVal = try? decodeIfPresent(Int.self, forKey: key) {
                return intVal
            }
            if let doubleVal = try? decodeIfPresent(Double.self, forKey: key) {
                return Int(doubleVal)
            }
            if let str = try? decodeIfPresent(String.self, forKey: key),
               let parsed = Int(str.trimmingCharacters(in: .whitespacesAndNewlines)) {
                return parsed
            }
        }
        return defaultValue
    }

    func decodeFlexibleDoubleIfPresent(forKey key: Key) -> Double? {
        if let val = try? decodeIfPresent(Double.self, forKey: key) {
            return val
        }
        if let intVal = try? decodeIfPresent(Int.self, forKey: key) {
            return Double(intVal)
        }
        if let str = try? decodeIfPresent(String.self, forKey: key) {
            return Double(str.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return nil
    }

    func decodeFlexibleStringIfPresent(forKeys keys: [Key]) -> String? {
        for key in keys {
            if let str = try? decodeIfPresent(String.self, forKey: key) {
                let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { return trimmed }
            }
            if let intVal = try? decodeIfPresent(Int.self, forKey: key) {
                return String(intVal)
            }
            if let doubleVal = try? decodeIfPresent(Double.self, forKey: key) {
                if doubleVal.rounded() == doubleVal {
                    return String(Int(doubleVal))
                }
                return String(doubleVal)
            }
        }
        return nil
    }

    func decodeFlexibleIntIfPresent(forKeys keys: [Key]) -> Int? {
        for key in keys {
            if let intVal = try? decodeIfPresent(Int.self, forKey: key) {
                return intVal
            }
            if let doubleVal = try? decodeIfPresent(Double.self, forKey: key) {
                return Int(doubleVal)
            }
            if let str = try? decodeIfPresent(String.self, forKey: key),
               let parsed = Int(str.trimmingCharacters(in: .whitespacesAndNewlines)) {
                return parsed
            }
        }
        return nil
    }

    func decodeFlexibleDoubleIfPresent(forKeys keys: [Key]) -> Double? {
        for key in keys {
            if let value = decodeFlexibleDoubleIfPresent(forKey: key) {
                return value
            }
        }
        return nil
    }
}

struct BoxScorePeriod: Codable, Sendable, Equatable, Identifiable {
    let period: Int
    let periodType: String
    let score: Int

    var id: Int { period }

    enum CodingKeys: String, CodingKey {
        case period, periodType, score
    }

    init(period: Int, periodType: String = "REGULAR", score: Int = 0) {
        self.period = period
        self.periodType = periodType
        self.score = score
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.period = container.decodeFlexibleInt(forKeys: [.period])
        self.periodType = container.decodeFlexibleString(forKeys: [.periodType], default: "REGULAR")
        self.score = container.decodeFlexibleInt(forKeys: [.score])
    }
}

struct BoxScoreTeamStatistics: Codable, Sendable, Equatable {
    let fieldGoalsMade: Int?
    let fieldGoalsAttempted: Int?
    let fieldGoalsPercentage: Double?
    let threePointersMade: Int?
    let threePointersAttempted: Int?
    let threePointersPercentage: Double?
    let reboundsTotal: Int?
    let assists: Int?
    let turnovers: Int?

    enum CodingKeys: String, CodingKey {
        case fieldGoalsMade
        case fieldGoalsAttempted
        case fieldGoalsPercentage
        case threePointersMade
        case threePointersAttempted
        case threePointersPercentage
        case reboundsTotal
        case assists
        case turnovers
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.fieldGoalsMade = try? container.decodeIfPresent(Int.self, forKey: .fieldGoalsMade)
        self.fieldGoalsAttempted = try? container.decodeIfPresent(Int.self, forKey: .fieldGoalsAttempted)
        self.fieldGoalsPercentage = container.decodeFlexibleDoubleIfPresent(forKey: .fieldGoalsPercentage)
        self.threePointersMade = try? container.decodeIfPresent(Int.self, forKey: .threePointersMade)
        self.threePointersAttempted = try? container.decodeIfPresent(Int.self, forKey: .threePointersAttempted)
        self.threePointersPercentage = container.decodeFlexibleDoubleIfPresent(forKey: .threePointersPercentage)
        self.reboundsTotal = try? container.decodeIfPresent(Int.self, forKey: .reboundsTotal)
        self.assists = try? container.decodeIfPresent(Int.self, forKey: .assists)
        self.turnovers = try? container.decodeIfPresent(Int.self, forKey: .turnovers)
    }
}

struct BoxScorePlayerStatistics: Codable, Sendable, Equatable {
    let points: Int
    let reboundsTotal: Int
    let assists: Int
    let minutes: String

    var formattedMinutes: String {
        if let seconds = GameTimeFormatter.remainingClockSeconds(from: minutes), seconds > 0 {
            return "\(Int((seconds / 60.0).rounded()))"
        }
        let trimmed = minutes.trimmingCharacters(in: .whitespacesAndNewlines)
        if let parsed = Double(trimmed), parsed > 0 {
            return "\(Int(parsed.rounded()))"
        }
        return "–"
    }

    enum CodingKeys: String, CodingKey {
        case points, reboundsTotal, assists, minutes
    }

    init(points: Int = 0, reboundsTotal: Int = 0, assists: Int = 0, minutes: String = "") {
        self.points = points
        self.reboundsTotal = reboundsTotal
        self.assists = assists
        self.minutes = minutes
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.points = container.decodeFlexibleInt(forKeys: [.points])
        self.reboundsTotal = container.decodeFlexibleInt(forKeys: [.reboundsTotal])
        self.assists = container.decodeFlexibleInt(forKeys: [.assists])
        self.minutes = container.decodeFlexibleString(forKeys: [.minutes])
    }
}

struct BoxScorePlayer: Codable, Sendable, Equatable, Identifiable {
    let personId: Int
    let name: String
    let nameI: String
    let jerseyNum: String
    let position: String
    let starter: String
    let played: String
    let oncourt: String
    let statistics: BoxScorePlayerStatistics

    var id: Int { personId }
    var didPlay: Bool { played == "1" }
    var isOnCourt: Bool { oncourt == "1" }
    var displayPosition: String {
        position.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    var isStarter: Bool {
        let trimmed = starter.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed == "1" { return true }
        if trimmed == "0" { return false }
        return !displayPosition.isEmpty
    }
    var displayName: String {
        let short = nameI.trimmingCharacters(in: .whitespacesAndNewlines)
        if !short.isEmpty { return short }
        let full = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return full.isEmpty ? "Player" : full
    }

    enum CodingKeys: String, CodingKey {
        case personId, name, nameI, jerseyNum, position, starter, played, oncourt, statistics
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.personId = container.decodeFlexibleInt(forKeys: [.personId])
        self.name = container.decodeFlexibleString(forKeys: [.name])
        self.nameI = container.decodeFlexibleString(forKeys: [.nameI])
        self.jerseyNum = container.decodeFlexibleString(forKeys: [.jerseyNum])
        self.position = container.decodeFlexibleString(forKeys: [.position])
        self.starter = container.decodeFlexibleString(forKeys: [.starter])
        self.played = container.decodeFlexibleString(forKeys: [.played])
        self.oncourt = container.decodeFlexibleString(forKeys: [.oncourt])
        self.statistics = (try? container.decodeIfPresent(BoxScorePlayerStatistics.self, forKey: .statistics))
            ?? BoxScorePlayerStatistics()
    }
}

struct BoxScoreTeam: Codable, Sendable, Equatable, Identifiable {
    let teamId: Int
    let teamName: String
    let teamCity: String
    let teamTricode: String
    let score: Int
    let periods: [BoxScorePeriod]
    let statistics: BoxScoreTeamStatistics?
    let players: [BoxScorePlayer]

    var id: Int { teamId }

    private static func comparePlayers(_ lhs: BoxScorePlayer, _ rhs: BoxScorePlayer) -> Bool {
        if lhs.statistics.points != rhs.statistics.points {
            return lhs.statistics.points > rhs.statistics.points
        }
        let lhsImpact = lhs.statistics.reboundsTotal + lhs.statistics.assists
        let rhsImpact = rhs.statistics.reboundsTotal + rhs.statistics.assists
        if lhsImpact != rhsImpact {
            return lhsImpact > rhsImpact
        }
        return lhs.personId < rhs.personId
    }

    var sortedPlayedPlayers: [BoxScorePlayer] {
        players
            .filter(\.didPlay)
            .sorted(by: Self.comparePlayers)
    }

    var sortedStarters: [BoxScorePlayer] {
        players
            .filter { $0.didPlay && $0.isStarter }
            .sorted(by: Self.comparePlayers)
    }

    var sortedBenchPlayers: [BoxScorePlayer] {
        players
            .filter { $0.didPlay && !$0.isStarter }
            .sorted(by: Self.comparePlayers)
    }

    var topPerformers: [BoxScorePlayer] {
        Array(sortedPlayedPlayers.prefix(3))
    }

    enum CodingKeys: String, CodingKey {
        case teamId, teamName, teamCity, teamTricode, score, periods, statistics, players
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.teamId = container.decodeFlexibleInt(forKeys: [.teamId])
        self.teamName = container.decodeFlexibleString(forKeys: [.teamName])
        self.teamCity = container.decodeFlexibleString(forKeys: [.teamCity])
        self.teamTricode = container.decodeFlexibleString(forKeys: [.teamTricode])
        self.score = container.decodeFlexibleInt(forKeys: [.score])
        self.periods = (try? container.decodeIfPresent([BoxScorePeriod].self, forKey: .periods)) ?? []
        self.statistics = try? container.decodeIfPresent(BoxScoreTeamStatistics.self, forKey: .statistics)
        self.players = (try? container.decodeIfPresent([BoxScorePlayer].self, forKey: .players)) ?? []
    }
}

struct BoxScoreGame: Codable, Sendable, Equatable {
    let gameId: String
    let gameStatus: Int
    let gameStatusText: String
    let period: Int
    let gameClock: String
    let homeTeam: BoxScoreTeam
    let awayTeam: BoxScoreTeam

    enum CodingKeys: String, CodingKey {
        case gameId, gameStatus, gameStatusText, period, gameClock, homeTeam, awayTeam
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.gameId = container.decodeFlexibleString(forKeys: [.gameId])
        self.gameStatus = container.decodeFlexibleInt(forKeys: [.gameStatus], default: 1)
        self.gameStatusText = container.decodeFlexibleString(forKeys: [.gameStatusText])
        self.period = container.decodeFlexibleInt(forKeys: [.period])
        self.gameClock = container.decodeFlexibleString(forKeys: [.gameClock])
        self.homeTeam = try container.decode(BoxScoreTeam.self, forKey: .homeTeam)
        self.awayTeam = try container.decode(BoxScoreTeam.self, forKey: .awayTeam)
    }
}

struct StandingEntry: Codable, Sendable, Equatable, Identifiable {
    let teamId: Int
    let teamCity: String
    let teamName: String
    let teamAbbreviation: String
    let conference: String
    let playoffRank: Int
    let wins: Int
    let losses: Int
    let l10: String
    let currentStreak: String
    let homeRecord: String
    let roadRecord: String
    let division: String
    let divisionRank: Int

    var id: Int { teamId }

    var recordText: String {
        "\(wins)-\(losses)"
    }

    var divisionRankText: String? {
        guard divisionRank > 0 else { return nil }
        let trimmedDivision = division.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedDivision.isEmpty {
            return "#\(divisionRank)"
        }
        return "#\(divisionRank) \(trimmedDivision)"
    }

    var conferenceRankText: String? {
        guard playoffRank > 0 else { return nil }
        let confShort: String
        if conference.caseInsensitiveCompare("East") == .orderedSame {
            confShort = "East"
        } else if conference.caseInsensitiveCompare("West") == .orderedSame {
            confShort = "West"
        } else {
            confShort = conference
        }
        return confShort.isEmpty ? "#\(playoffRank)" : "#\(playoffRank) \(confShort)"
    }

    enum CodingKeys: String, CodingKey {
        case teamIdUpper = "TeamID"
        case teamIdCamel = "teamId"
        case teamIdSnake = "team_id"
        case teamCityUpper = "TeamCity"
        case teamCityCamel = "teamCity"
        case teamNameUpper = "TeamName"
        case teamNameCamel = "teamName"
        case teamAbbreviationUpper = "TeamAbbreviation"
        case teamTricodeCamel = "teamTricode"
        case conferenceUpper = "Conference"
        case conferenceCamel = "conference"
        case playoffRankUpper = "PlayoffRank"
        case playoffRankCamel = "playoffRank"
        case winsUpper = "WINS"
        case winsTitle = "Wins"
        case winsCamel = "wins"
        case lossesUpper = "LOSSES"
        case lossesTitle = "Losses"
        case lossesCamel = "losses"
        case l10Upper = "L10"
        case l10Lower = "l10"
        case strCurrentStreak
        case currentStreak
        case homeUpper = "HOME"
        case homeRecordCamel = "homeRecord"
        case homeRecordTitle = "HomeRecord"
        case roadUpper = "ROAD"
        case roadRecordCamel = "roadRecord"
        case roadRecordTitle = "RoadRecord"
        case divisionUpper = "Division"
        case divisionCamel = "division"
        case divisionRankUpper = "DivisionRank"
        case divisionRankCamel = "divisionRank"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.teamId = container.decodeFlexibleInt(forKeys: [.teamIdUpper, .teamIdCamel, .teamIdSnake])
        self.teamCity = container.decodeFlexibleString(forKeys: [.teamCityUpper, .teamCityCamel])
        self.teamName = container.decodeFlexibleString(forKeys: [.teamNameUpper, .teamNameCamel])
        self.teamAbbreviation = container.decodeFlexibleString(forKeys: [.teamAbbreviationUpper, .teamTricodeCamel])
        self.conference = container.decodeFlexibleString(forKeys: [.conferenceUpper, .conferenceCamel])
        self.playoffRank = container.decodeFlexibleInt(forKeys: [.playoffRankUpper, .playoffRankCamel])
        self.wins = container.decodeFlexibleInt(forKeys: [.winsUpper, .winsTitle, .winsCamel])
        self.losses = container.decodeFlexibleInt(forKeys: [.lossesUpper, .lossesTitle, .lossesCamel])
        self.l10 = container.decodeFlexibleString(forKeys: [.l10Upper, .l10Lower])
        self.currentStreak = container.decodeFlexibleString(forKeys: [.strCurrentStreak, .currentStreak])
        self.homeRecord = container.decodeFlexibleString(forKeys: [.homeUpper, .homeRecordCamel, .homeRecordTitle])
        self.roadRecord = container.decodeFlexibleString(forKeys: [.roadUpper, .roadRecordCamel, .roadRecordTitle])
        self.division = container.decodeFlexibleString(forKeys: [.divisionUpper, .divisionCamel])
        self.divisionRank = container.decodeFlexibleInt(forKeys: [.divisionRankUpper, .divisionRankCamel])
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(teamId, forKey: .teamIdUpper)
        try container.encode(teamCity, forKey: .teamCityUpper)
        try container.encode(teamName, forKey: .teamNameUpper)
        try container.encode(teamAbbreviation, forKey: .teamAbbreviationUpper)
        try container.encode(conference, forKey: .conferenceUpper)
        try container.encode(playoffRank, forKey: .playoffRankUpper)
        try container.encode(wins, forKey: .winsUpper)
        try container.encode(losses, forKey: .lossesUpper)
        try container.encode(l10, forKey: .l10Upper)
        try container.encode(currentStreak, forKey: .strCurrentStreak)
        try container.encode(homeRecord, forKey: .homeUpper)
        try container.encode(roadRecord, forKey: .roadUpper)
        try container.encode(division, forKey: .divisionUpper)
        try container.encode(divisionRank, forKey: .divisionRankUpper)
    }
}

struct StandingsResponse: Codable, Sendable {
    let standings: [StandingEntry]
    let count: Int

    enum CodingKeys: String, CodingKey {
        case standings, count
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decoded = (try? container.decodeIfPresent([StandingEntry].self, forKey: .standings)) ?? []
        self.standings = decoded
        self.count = (try? container.decodeIfPresent(Int.self, forKey: .count)) ?? decoded.count
    }
}
