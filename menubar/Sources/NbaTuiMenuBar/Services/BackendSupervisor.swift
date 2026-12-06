import AppKit
import Darwin
import Foundation

enum RepoValidation: Equatable, Sendable {
    case valid(repoPath: String)
    case missingRepoPath
    case invalidRepo(repoPath: String)
    case missingVenv(repoPath: String)
}

enum BackendEnsureResult: Equatable, Sendable {
    case running(owned: Bool)
    case needsRepoPath
    case invalidRepo(repoPath: String)
    case missingVenv(repoPath: String)
    case failed(String)
}

enum BackendSupervisorError: LocalizedError, Sendable {
    case missingRepoPath
    case invalidRepoPath(String)
    case terminalLaunchFailed(String)

    var errorDescription: String? {
        switch self {
        case .missingRepoPath:
            return "Configure your nbatui folder in Settings first."
        case let .invalidRepoPath(path):
            return "No nbatui repository found at \(path)."
        case let .terminalLaunchFailed(detail):
            return "Could not launch Terminal: \(detail)"
        }
    }
}

@MainActor
final class BackendSupervisor {
    private let dataClient: NbaDataClient
    private var spawnedProcess: Process?
    private(set) var didSpawnBackend: Bool = false
    private var ensureInFlightTask: Task<BackendEnsureResult, Never>?

    static var logFileURL: URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return home
            .appendingPathComponent("Library/Logs/NbaTuiMenuBar", isDirectory: true)
            .appendingPathComponent("backend.log", isDirectory: false)
    }

    init(dataClient: NbaDataClient = NbaDataClient()) {
        self.dataClient = dataClient
    }

    static func probeDefaultRepoPath() -> String? {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path

        var candidates: [String] = [
            "\(home)/nbatui",
            "\(home)/Projects/nbatui",
            "\(home)/Developer/nbatui",
            "\(home)/code/nbatui",
            "\(home)/workspace/nbatui",
            "\(home)/src/nbatui"
        ]

        // Also check parent directories when launched from inside a checkout.
        var cursor = Bundle.main.bundleURL.deletingLastPathComponent()
        for _ in 0..<5 {
            candidates.append(cursor.path)
            let parent = cursor.deletingLastPathComponent()
            if parent.path == cursor.path { break }
            cursor = parent
        }

        for candidate in candidates {
            let expanded = (candidate as NSString).expandingTildeInPath
            let mainPy = URL(fileURLWithPath: expanded)
                .appendingPathComponent("data-service/main.py")
                .path
            if fm.fileExists(atPath: mainPy) {
                return expanded
            }
        }

        return nil
    }

    static func validateRepoPath(_ rawPath: String) -> RepoValidation {
        let trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .missingRepoPath
        }

        let expanded = (trimmed as NSString).expandingTildeInPath
        let fm = FileManager.default
        let rootURL = URL(fileURLWithPath: expanded, isDirectory: true)
        let mainPyPath = rootURL.appendingPathComponent("data-service/main.py").path

        guard fm.fileExists(atPath: mainPyPath) else {
            return .invalidRepo(repoPath: expanded)
        }

        let venvPythonPath = rootURL.appendingPathComponent("data-service/venv/bin/python3").path
        guard fm.isExecutableFile(atPath: venvPythonPath) else {
            return .missingVenv(repoPath: expanded)
        }

        return .valid(repoPath: expanded)
    }

    func ensureBackendRunning(repoPath: String) async -> BackendEnsureResult {
        if let inFlight = ensureInFlightTask {
            return await inFlight.value
        }

        let task = Task { @MainActor [weak self] () -> BackendEnsureResult in
            guard let self else { return .failed("Supervisor released.") }
            return await self.performEnsureBackendRunning(repoPath: repoPath)
        }
        ensureInFlightTask = task
        let result = await task.value
        ensureInFlightTask = nil
        return result
    }

    private func performEnsureBackendRunning(repoPath: String) async -> BackendEnsureResult {
        if await dataClient.checkHealth(timeout: 3.0) {
            let stillOwned = (spawnedProcess?.isRunning == true) && didSpawnBackend
            didSpawnBackend = stillOwned
            return .running(owned: stillOwned)
        }

        if let existing = spawnedProcess, !existing.isRunning {
            spawnedProcess = nil
            didSpawnBackend = false
        }

        switch Self.validateRepoPath(repoPath) {
        case .missingRepoPath:
            return .needsRepoPath
        case let .invalidRepo(path):
            return .invalidRepo(repoPath: path)
        case let .missingVenv(path):
            return .missingVenv(repoPath: path)
        case let .valid(validRepoPath):
            return await spawnAndWaitForHealth(repoPath: validRepoPath)
        }
    }

    private func spawnAndWaitForHealth(repoPath: String) async -> BackendEnsureResult {
        let rootURL = URL(fileURLWithPath: repoPath, isDirectory: true)
        let dataServiceURL = rootURL.appendingPathComponent("data-service", isDirectory: true)
        let pythonURL = dataServiceURL.appendingPathComponent("venv/bin/python3", isDirectory: false)

        let logURL = Self.logFileURL
        let logDirURL = logURL.deletingLastPathComponent()
        let fm = FileManager.default

        do {
            try fm.createDirectory(at: logDirURL, withIntermediateDirectories: true)
            if !fm.fileExists(atPath: logURL.path) {
                fm.createFile(atPath: logURL.path, contents: nil)
            }
        } catch {
            return .failed("Failed to prepare log directory: \(error.localizedDescription)")
        }

        guard let logHandle = try? FileHandle(forUpdating: logURL) else {
            return .failed("Unable to open backend log at \(logURL.path).")
        }

        do {
            try logHandle.seekToEnd()
        } catch {
            try? logHandle.close()
            return .failed("Unable to seek backend log: \(error.localizedDescription)")
        }

        let process = Process()
        process.executableURL = pythonURL
        process.arguments = ["main.py"]
        process.currentDirectoryURL = dataServiceURL
        process.standardOutput = logHandle
        process.standardError = logHandle

        do {
            try process.run()
        } catch {
            try? logHandle.close()
            return .failed("Failed to spawn backend: \(error.localizedDescription)")
        }

        // Child inherited duplicated descriptors via posix_spawn; close parent handle.
        try? logHandle.close()

        let launchedPID = process.processIdentifier
        process.terminationHandler = { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.spawnedProcess?.processIdentifier == launchedPID else { return }
                self.spawnedProcess = nil
                self.didSpawnBackend = false
            }
        }

        self.spawnedProcess = process
        self.didSpawnBackend = true

        // Poll /health every 0.5 s up to ~15 s.
        for _ in 0..<30 {
            if Task.isCancelled {
                return .failed("Backend startup cancelled.")
            }
            if !process.isRunning {
                let code = process.terminationStatus
                self.spawnedProcess = nil
                self.didSpawnBackend = false
                return .failed("Backend exited early (code \(code)). See \(logURL.path).")
            }
            if await dataClient.checkHealth(timeout: 1.5) {
                return .running(owned: true)
            }
            try? await Task.sleep(for: .milliseconds(500))
        }

        return .failed("Backend did not become healthy within 15 s. See \(logURL.path).")
    }

    func stopIfOwned() {
        guard didSpawnBackend, let process = spawnedProcess else {
            didSpawnBackend = false
            spawnedProcess = nil
            return
        }

        if process.isRunning {
            let pid = process.processIdentifier
            process.terminate() // SIGTERM

            for _ in 0..<30 {
                if !process.isRunning { break }
                Thread.sleep(forTimeInterval: 0.05)
            }

            if process.isRunning && pid > 0 {
                Darwin.kill(pid, SIGKILL)
            }
        }

        didSpawnBackend = false
        spawnedProcess = nil
    }

    func openNbaTui(repoPath: String) async throws {
        let trimmed = repoPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw BackendSupervisorError.missingRepoPath
        }

        let expanded = (trimmed as NSString).expandingTildeInPath
        let fm = FileManager.default
        let repoURL = URL(fileURLWithPath: expanded, isDirectory: true)
        let launcherPath = repoURL.appendingPathComponent("nbatui").path
        let packageJsonPath = repoURL.appendingPathComponent("package.json").path

        guard fm.fileExists(atPath: launcherPath) || fm.fileExists(atPath: packageJsonPath) else {
            throw BackendSupervisorError.invalidRepoPath(expanded)
        }

        // If backend is already healthy, run `bun run start` so ./nbatui does not kill port 8765.
        let backendIsUp = await dataClient.checkHealth(timeout: 3.0)
        let launchCommand = backendIsUp ? "bun run start" : "./nbatui"

        let scriptURL = fm.temporaryDirectory.appendingPathComponent("nbatui-launch.command")
        let scriptContent = """
        #!/bin/bash
        export BUN_INSTALL="$HOME/.bun"
        export PATH="$BUN_INSTALL/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
        cd \(Self.shellQuote(expanded)) || exit 1
        \(launchCommand)
        """

        do {
            try scriptContent.write(to: scriptURL, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: scriptURL.path)
        } catch {
            throw BackendSupervisorError.terminalLaunchFailed(error.localizedDescription)
        }

        if let terminalURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            do {
                _ = try await NSWorkspace.shared.open([scriptURL], withApplicationAt: terminalURL, configuration: config)
            } catch {
                throw BackendSupervisorError.terminalLaunchFailed(error.localizedDescription)
            }
        } else if !NSWorkspace.shared.open(scriptURL) {
            throw BackendSupervisorError.terminalLaunchFailed("Unable to open Terminal.app.")
        }
    }

    private static func shellQuote(_ value: String) -> String {
        let escaped = value.replacingOccurrences(of: "'", with: "'\"'\"'")
        return "'\(escaped)'"
    }
}
