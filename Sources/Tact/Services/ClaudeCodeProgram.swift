import Foundation

/// Claude Code itself, as a program Tact may ask: the one you installed, or the one the
/// Claude app brings along. It keeps its own sign-in and renews it when it is used, so
/// it is the one to ask for the plan limits. Asking costs nothing: `/usage` runs on this
/// Mac and sends no message to a model.
enum ClaudeCodeProgram {
    static func url() -> URL? {
        let files = FileManager.default
        let home = files.homeDirectoryForCurrentUser
        let usual = [home.appendingPathComponent(".local/bin/claude"),
                     URL(fileURLWithPath: "/opt/homebrew/bin/claude"),
                     URL(fileURLWithPath: "/usr/local/bin/claude")]
        if let found = usual.first(where: { files.isExecutableFile(atPath: $0.path) }) { return found }
        // The Claude app: claude-code/<version>/<build>/claude.app, the newest version first.
        let root = home.appendingPathComponent("Library/Application Support/Claude/claude-code")
        let versions = ((try? files.contentsOfDirectory(atPath: root.path)) ?? [])
            .filter { $0.first?.isNumber == true }
            .sorted { $0.compare($1, options: .numeric) == .orderedDescending }
        for version in versions {
            let folder = root.appendingPathComponent(version)
            for build in [""] + ((try? files.contentsOfDirectory(atPath: folder.path)) ?? []) {
                let program = folder.appendingPathComponent(build).appendingPathComponent("claude.app/Contents/MacOS/claude")
                if files.isExecutableFile(atPath: program.path) { return program }
            }
        }
        return nil
    }

    private static func process(_ arguments: [String]) -> Process? {
        guard let url = url() else { return nil }
        let process = Process()
        process.executableURL = url
        process.arguments = arguments
        let own = ProcessInfo.processInfo.environment
        process.environment = ["HOME": NSHomeDirectory(), "USER": NSUserName(), "LOGNAME": NSUserName(),
                               "PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "TMPDIR": own["TMPDIR"] ?? "/tmp"]
        process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Tact")
        process.standardError = FileHandle.nullDevice
        return process
    }

    /// Lets Claude Code fetch the limits: it renews its sign-in if it has to and notes the
    /// answer in ~/.claude.json, where Tact reads it. No hooks, plugins or servers of yours run.
    /// Waits for the end (about half a second); not for the main thread.
    static func fetchUsage() {
        guard let process = process(["-p", "/usage", "--output-format", "json", "--no-session-persistence",
                                     "--strict-mcp-config", "--setting-sources", ""]) else { return }
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        let done = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in done.signal() }
        guard (try? process.run()) != nil else { return }
        if done.wait(timeout: .now() + 30) == .timedOut { process.terminate() }
    }

    /// Claude Code's own sign-in: it opens the page in your browser and waits until you are
    /// through. Tact sees neither the password nor the code.
    static func signIn(_ done: @escaping @Sendable (Bool) -> Void) -> Process? {
        guard let process = process(["auth", "login", "--claudeai"]) else { return nil }
        process.standardInput = Pipe()
        process.standardOutput = FileHandle.nullDevice
        process.terminationHandler = { done($0.terminationStatus == 0) }
        guard (try? process.run()) != nil else { return nil }
        return process
    }
}
