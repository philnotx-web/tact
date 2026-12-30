import Foundation

/// Another program that works for Tact: the Now Playing adapter, Claude Code.
///
/// macOS lets a program that an app starts with `Process` use the app's permissions, so
/// here Accessibility, the calendar and the sound of other apps. These need none of that,
/// and some of them lie where other software can replace them. Started this way, a program
/// stands on its own: macOS judges it by itself. It also gets a fresh environment, since
/// variables such as PERL5OPT would let someone slip in code.
final class Program: @unchecked Sendable {
    enum Input {
        case nothing
        /// Stays open without anything in it, for programs that end when it closes.
        case open
    }

    struct Failure: LocalizedError {
        let code: Int32
        var errorDescription: String? { String(cString: strerror(code)) }
    }

    /// What the program prints, if asked for.
    let output: FileHandle?

    private let pid: pid_t
    private let input: FileHandle?
    private var watch: DispatchSourceProcess?
    private let lock = NSLock()
    private var running = true

    var isRunning: Bool { lock.withLock { running } }

    /// `ended` gets the exit code, or -1 if a signal ended the program. It is called on a
    /// background queue.
    init(_ program: URL, _ arguments: [String], input: Input = .nothing, readsOutput: Bool = false,
         folder: URL? = nil, ended: @escaping @Sendable (Program, Int32) -> Void) throws {
        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        var attributes: posix_spawnattr_t?
        posix_spawnattr_init(&attributes)
        defer { posix_spawnattr_destroy(&attributes) }

        let stdin = input == .open ? Pipe() : nil
        let stdout = readsOutput ? Pipe() : nil
        if let stdin {
            posix_spawn_file_actions_adddup2(&actions, stdin.fileHandleForReading.fileDescriptor, 0)
        } else {
            posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0)
        }
        if let stdout {
            posix_spawn_file_actions_adddup2(&actions, stdout.fileHandleForWriting.fileDescriptor, 1)
        } else {
            posix_spawn_file_actions_addopen(&actions, 1, "/dev/null", O_WRONLY, 0)
        }
        posix_spawn_file_actions_addopen(&actions, 2, "/dev/null", O_WRONLY, 0)
        if let folder { posix_spawn_file_actions_addchdir_np(&actions, folder.path) }

        // Nothing else that Tact has open goes along, and signals work as usual.
        var all = sigset_t(), none = sigset_t()
        sigfillset(&all)
        sigemptyset(&none)
        posix_spawnattr_setsigdefault(&attributes, &all)
        posix_spawnattr_setsigmask(&attributes, &none)
        posix_spawnattr_setpgroup(&attributes, 0)
        posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_CLOEXEC_DEFAULT | POSIX_SPAWN_SETSIGDEF
                                                        | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETPGROUP))
        _ = Self.standsAlone?(&attributes, 1)

        var argv: [UnsafeMutablePointer<CChar>?] = ([program.path] + arguments).map { strdup($0) } + [nil]
        var envp: [UnsafeMutablePointer<CChar>?] = Self.environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer { (argv + envp).forEach { free($0) } }
        var pid: pid_t = 0
        let result = posix_spawn(&pid, program.path, &actions, &attributes, &argv, &envp)
        try? stdin?.fileHandleForReading.close()
        try? stdout?.fileHandleForWriting.close()
        guard result == 0 else { throw Failure(code: result) }

        self.pid = pid
        self.input = stdin?.fileHandleForWriting
        self.output = stdout?.fileHandleForReading
        let watch = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .global(qos: .utility))
        self.watch = watch
        // Holds on to the program until it has ended, as the caller may not.
        watch.setEventHandler { [self] in
            var status: Int32 = 0
            // Under the lock: once collected, the number may belong to another program.
            lock.withLock {
                while waitpid(pid, &status, 0) == -1, errno == EINTR {}
                running = false
            }
            self.watch?.cancel()
            self.watch = nil
            try? self.input?.close()
            ended(self, status & 0x7f == 0 ? (status >> 8) & 0xff : -1)
        }
        watch.resume()
    }

    func terminate() {
        lock.withLock { if running { kill(pid, SIGTERM) } }
    }

    private static let environment = ["HOME": NSHomeDirectory(), "USER": NSUserName(), "LOGNAME": NSUserName(),
                                      "PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "TMPDIR": NSTemporaryDirectory()]

    /// What browsers use for their helpers too. Not in the public headers, hence looked up.
    private typealias StandsAlone = @convention(c) (UnsafeMutablePointer<posix_spawnattr_t?>, Int32) -> Int32
    private static let standsAlone: StandsAlone? =
        dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_spawnattrs_setdisclaim")
            .map { unsafeBitCast($0, to: StandsAlone.self) }
}
