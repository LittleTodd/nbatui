import Foundation

struct GameTeam: Codable, Sendable, Equatable, Identifiable {
    let teamId: Int
    let teamName: String
    let teamCity: String
    let teamTricode: String
    let score: Int

    var id: Int { teamId }

    init(
        teamId: Int,
        teamName: String,
        teamCity: String,
        teamTricode: String,
        score: Int = 0
    ) {
        self.teamId = teamId
        self.teamName = teamName
        self.teamCity = teamCity
        self.teamTricode = teamTricode
        self.score = score
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.teamId = try container.decodeIfPresent(Int.self, forKey: .teamId) ?? 0
        self.teamName = try container.decodeIfPresent(String.self, forKey: .teamName) ?? ""
        self.teamCity = try container.decodeIfPresent(String.self, forKey: .teamCity) ?? ""
        self.teamTricode = try container.decodeIfPresent(String.self, forKey: .teamTricode) ?? ""
        self.score = try container.decodeIfPresent(Int.self, forKey: .score) ?? 0
    }
}

struct Game: Codable, Sendable, Equatable, Identifiable {
    let gameId: String
    let gameStatus: Int // 1 = scheduled, 2 = live, 3 = final
    let gameStatusText: String
    let period: Int
    let gameClock: String
    let gameTimeUTC: String?
    let gameDateET: String?
    let localDate: String?
    let homeTeam: GameTeam
    let awayTeam: GameTeam

    var id: String { gameId }

    var isScheduled: Bool { gameStatus == 1 }
    var isLive: Bool { gameStatus == 2 }
    var isFinal: Bool { gameStatus == 3 }

    /// Official NBA Clutch Time: last 5 minutes (<= 5:00) of Q4 or any OT
    /// (period >= 4) with a score differential of 5 points or fewer while live.
    var isClutchTime: Bool {
        guard isLive, period >= 4 else { return false }
        guard abs(homeTeam.score - awayTeam.score) <= 5 else { return false }
        guard let remaining = Self.parseRemainingSeconds(gameClock) else {
            return false
        }
        return remaining <= 300.0
    }

    static func parseRemainingSeconds(_ clock: String) -> Double? {
        let trimmed = clock.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // ISO-8601 duration format from NBA live API: PT04M32.00S / PT45.20S
        if trimmed.hasPrefix("PT") {
            let body = trimmed.dropFirst(2)
            var minutes: Double = 0
            var seconds: Double = 0
            var rest = body[...]
            if let mIdx = rest.firstIndex(of: "M") {
                minutes = Double(rest[..<mIdx]) ?? 0
                rest = rest[rest.index(after: mIdx)...]
            }
            if let sIdx = rest.firstIndex(of: "S") {
                seconds = Double(rest[..<sIdx]) ?? 0
            }
            return minutes * 60.0 + seconds
        }

        // Standard "M:SS" or "MM:SS.t" format (e.g. "4:32", "0:45", "12:00")
        let parts = trimmed.split(separator: ":")
        if parts.count == 2,
           let mins = Double(parts[0]),
           let secs = Double(parts[1]) {
            return mins * 60.0 + secs
        }

        // Seconds-only format (e.g. "45.2", "0.0")
        if let secs = Double(trimmed) {
            return secs
        }

        return nil
    }

    static func formatReadableClock(_ clock: String) -> String {
        let trimmed = clock.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("PT"), let totalSeconds = parseRemainingSeconds(trimmed) else {
            return trimmed
        }
        let whole = max(0, Int(totalSeconds))
        let mins = whole / 60
        let secs = whole % 60
        return String(format: "%d:%02d", mins, secs)
    }

    func involves(tricode: String) -> Bool {
        let trimmed = tricode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        return homeTeam.teamTricode.caseInsensitiveCompare(trimmed) == .orderedSame
            || awayTeam.teamTricode.caseInsensitiveCompare(trimmed) == .orderedSame
    }

    init(
        gameId: String,
        gameStatus: Int,
        gameStatusText: String,
        period: Int = 0,
        gameClock: String = "",
        gameTimeUTC: String? = nil,
        gameDateET: String? = nil,
        localDate: String? = nil,
        homeTeam: GameTeam,
        awayTeam: GameTeam
    ) {
        self.gameId = gameId
        self.gameStatus = gameStatus
        self.gameStatusText = gameStatusText
        self.period = period
        self.gameClock = gameClock
        self.gameTimeUTC = gameTimeUTC
        self.gameDateET = gameDateET
        self.localDate = localDate
        self.homeTeam = homeTeam
        self.awayTeam = awayTeam
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.gameId = try container.decode(String.self, forKey: .gameId)
        self.gameStatus = try container.decodeIfPresent(Int.self, forKey: .gameStatus) ?? 1
        self.gameStatusText = try container.decodeIfPresent(String.self, forKey: .gameStatusText) ?? ""
        self.period = try container.decodeIfPresent(Int.self, forKey: .period) ?? 0
        self.gameClock = try container.decodeIfPresent(String.self, forKey: .gameClock) ?? ""
        self.gameTimeUTC = try container.decodeIfPresent(String.self, forKey: .gameTimeUTC)
        self.gameDateET = try container.decodeIfPresent(String.self, forKey: .gameDateET)
        self.localDate = try container.decodeIfPresent(String.self, forKey: .localDate)
        self.homeTeam = try container.decode(GameTeam.self, forKey: .homeTeam)
        self.awayTeam = try container.decode(GameTeam.self, forKey: .awayTeam)
    }
}

struct GamesResponse: Codable, Sendable {
    let games: [Game]
    let count: Int

    init(games: [Game], count: Int? = nil) {
        self.games = games
        self.count = count ?? games.count
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedGames = try container.decodeIfPresent([Game].self, forKey: .games) ?? []
        self.games = decodedGames
        self.count = try container.decodeIfPresent(Int.self, forKey: .count) ?? decodedGames.count
    }
}

struct HealthResponse: Codable, Sendable {
    let status: String
    let service: String?
    let pid: Int?

    init(status: String, service: String? = nil, pid: Int? = nil) {
        self.status = status
        self.service = service
        self.pid = pid
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.status = try container.decodeIfPresent(String.self, forKey: .status) ?? ""
        self.service = try container.decodeIfPresent(String.self, forKey: .service)
        self.pid = try container.decodeIfPresent(Int.self, forKey: .pid)
    }
}
