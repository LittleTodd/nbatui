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

    func checkHealth(timeout: TimeInterval = 3.0) async -> Bool {
        guard let url = URL(string: "\(baseURL)/health") else {
            return false
        }

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        request.httpMethod = "GET"

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return false
            }
            let decoded = try JSONDecoder().decode(HealthResponse.self, from: data)
            return decoded.status == "ok"
        } catch {
            return false
        }
    }

    func fetchTodayGames(timeout: TimeInterval = 10.0) async throws -> [Game] {
        let urlString = "\(baseURL)/games/today"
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
            let decoded = try JSONDecoder().decode(GamesResponse.self, from: data)
            return decoded.games
        } catch {
            throw NbaDataClientError.decodingFailed(error.localizedDescription)
        }
    }
}
