import Foundation

enum NbaDataClientError: LocalizedError, Sendable {
    case invalidURL(String)
    case httpError(Int)
    case decodingFailed(String)

    var errorDescription: String? {
        switch self {
        case let .invalidURL(url):
            return "Invalid backend URL: \(url)"
        case let .httpError(statusCode):
            return "Backend returned HTTP \(statusCode)"
        case let .decodingFailed(detail):
            return "Failed to decode backend response: \(detail)"
        }
    }
}

final class NbaDataClient: Sendable {
    static let defaultBaseURL = "http://127.0.0.1:8765"

    let baseURL: String
    private let session: URLSession

    init(
        baseURL: String = ProcessInfo.processInfo.environment["DATA_SERVICE_URL"] ?? NbaDataClient.defaultBaseURL,
        session: URLSession = .shared
    ) {
        self.baseURL = baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        self.session = session
    }

    func fetchHealth(timeout: TimeInterval = 3.0) async -> HealthResponse? {
        guard let url = URL(string: "\(baseURL)/health") else {
            return nil
        }

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        request.httpMethod = "GET"

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return nil
            }
            return try Self.decoder.decode(HealthResponse.self, from: data)
        } catch {
            return nil
        }
    }

    func checkHealth(timeout: TimeInterval = 3.0) async -> Bool {
        await fetchHealth(timeout: timeout)?.status == "ok"
    }

    func fetchTodayGames(timeout: TimeInterval = 10.0) async throws -> [Game] {
        let decoded: GamesResponse = try await get(path: "/games/today", timeout: timeout)
        return decoded.games
    }

    func fetchGames(forDate dateString: String, timeout: TimeInterval = 25.0) async throws -> [Game] {
        let encodedDate = dateString.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? dateString
        let decoded: GamesResponse = try await get(path: "/games/date/\(encodedDate)", timeout: timeout)
        return decoded.games
    }

    func fetchBoxScore(gameId: String, timeout: TimeInterval = 15.0) async throws -> BoxScoreGame {
        let encodedId = gameId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? gameId
        return try await get(path: "/games/\(encodedId)/boxscore", timeout: timeout)
    }

    func fetchScoreCurve(
        gameId: String,
        isFinal: Bool,
        timeout: TimeInterval = 15.0
    ) async throws -> ScoreCurveResponse {
        let encodedId = gameId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? gameId
        var path = "/games/\(encodedId)/score-curve"
        if isFinal {
            path += "?status=3"
        }
        return try await get(path: path, timeout: timeout)
    }

    func fetchStandings(force: Bool = false, timeout: TimeInterval = 15.0) async throws -> [StandingEntry] {
        let path = force ? "/games/standings?force=true" : "/games/standings"
        let decoded: StandingsResponse = try await get(path: path, timeout: timeout)
        return decoded.standings
    }

    private func get<Response: Decodable>(path: String, timeout: TimeInterval) async throws -> Response {
        let urlString = "\(baseURL)\(path)"
        guard let url = URL(string: urlString) else {
            throw NbaDataClientError.invalidURL(urlString)
        }

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        request.httpMethod = "GET"

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw NbaDataClientError.httpError(-1)
        }
        guard (200..<300).contains(http.statusCode) else {
            throw NbaDataClientError.httpError(http.statusCode)
        }

        do {
            return try Self.decoder.decode(Response.self, from: data)
        } catch {
            throw NbaDataClientError.decodingFailed(error.localizedDescription)
        }
    }

    private static let decoder = JSONDecoder()
}
