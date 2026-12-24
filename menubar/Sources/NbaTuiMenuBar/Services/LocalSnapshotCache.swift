import Foundation

struct LocalCacheSnapshot: Codable, Sendable {
    static let currentVersion = 1

    let version: Int
    let savedAt: Date
    let gamesByDate: [String: [Game]]
    let dateOrder: [String]
    let standings: [StandingEntry]
    let standingsSavedAt: Date?
    let halftimeTickerByGameId: [String: String]

    init(
        version: Int = Self.currentVersion,
        savedAt: Date = Date(),
        gamesByDate: [String: [Game]],
        dateOrder: [String],
        standings: [StandingEntry],
        standingsSavedAt: Date?,
        halftimeTickerByGameId: [String: String]
    ) {
        self.version = version
        self.savedAt = savedAt
        self.gamesByDate = gamesByDate
        self.dateOrder = dateOrder
        self.standings = standings
        self.standingsSavedAt = standingsSavedAt
        self.halftimeTickerByGameId = halftimeTickerByGameId
    }
}

enum LocalSnapshotCache {
    private static let writeQueue = DispatchQueue(
        label: "com.nbatui.menubar.snapshot-cache",
        qos: .utility
    )

    static var cacheFileURL: URL {
        let baseDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return baseDir
            .appendingPathComponent("NbaTuiMenuBar", isDirectory: true)
            .appendingPathComponent("snapshot_cache.json", isDirectory: false)
    }

    static func load() -> LocalCacheSnapshot? {
        let url = cacheFileURL
        guard FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }
        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let snapshot = try decoder.decode(LocalCacheSnapshot.self, from: data)
            guard snapshot.version == LocalCacheSnapshot.currentVersion else {
                return nil
            }
            return snapshot
        } catch {
            return nil
        }
    }

    static func saveAsync(_ snapshot: LocalCacheSnapshot) {
        writeQueue.async {
            writeToDisk(snapshot)
        }
    }

    static func saveSync(_ snapshot: LocalCacheSnapshot) {
        writeQueue.sync {
            writeToDisk(snapshot)
        }
    }

    private static func writeToDisk(_ snapshot: LocalCacheSnapshot) {
        let url = cacheFileURL
        let dirURL = url.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(snapshot)
            try data.write(to: url, options: .atomic)
        } catch {
            // Best-effort local cache; ignore disk write failures.
        }
    }
}
