import Foundation

struct ScoreCurvePoint: Codable, Sendable, Equatable {
    let time: Double
    let homeScore: Int
    let awayScore: Int
    let period: Int

    var diff: Int { awayScore - homeScore }

    enum CodingKeys: String, CodingKey {
        case time, homeScore, awayScore, period
    }

    init(time: Double, homeScore: Int, awayScore: Int, period: Int) {
        self.time = time
        self.homeScore = homeScore
        self.awayScore = awayScore
        self.period = period
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let value = try? container.decode(Double.self, forKey: .time) {
            self.time = value
        } else if let value = try? container.decode(Int.self, forKey: .time) {
            self.time = Double(value)
        } else if let raw = try? container.decode(String.self, forKey: .time),
                  let value = Double(raw.trimmingCharacters(in: .whitespacesAndNewlines)) {
            self.time = value
        } else {
            self.time = 0
        }
        self.homeScore = Self.decodeFlexibleInt(container, forKey: .homeScore)
        self.awayScore = Self.decodeFlexibleInt(container, forKey: .awayScore)
        self.period = Self.decodeFlexibleInt(container, forKey: .period, default: 1)
    }

    private static func decodeFlexibleInt(
        _ container: KeyedDecodingContainer<CodingKeys>,
        forKey key: CodingKeys,
        default defaultValue: Int = 0
    ) -> Int {
        if let value = try? container.decodeIfPresent(Int.self, forKey: key) {
            return value
        }
        if let value = try? container.decodeIfPresent(Double.self, forKey: key) {
            return Int(value)
        }
        if let raw = try? container.decodeIfPresent(String.self, forKey: key),
           let value = Int(raw.trimmingCharacters(in: .whitespacesAndNewlines)) {
            return value
        }
        return defaultValue
    }
}

struct ScoreCurveResponse: Codable, Sendable, Equatable {
    let points: [ScoreCurvePoint]
    let homeTeam: String
    let awayTeam: String

    enum CodingKeys: String, CodingKey {
        case points, homeTeam, awayTeam
    }

    init(points: [ScoreCurvePoint], homeTeam: String, awayTeam: String) {
        self.points = points
        self.homeTeam = homeTeam
        self.awayTeam = awayTeam
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.points = (try? container.decodeIfPresent([ScoreCurvePoint].self, forKey: .points)) ?? []
        self.homeTeam = (try? container.decodeIfPresent(String.self, forKey: .homeTeam)) ?? ""
        self.awayTeam = (try? container.decodeIfPresent(String.self, forKey: .awayTeam)) ?? ""
    }
}
