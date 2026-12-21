import Foundation

/// Reads what the person's shell sets up in a terminal session. An app opened
/// from Finder receives only the system folders in its own `PATH`.
enum LoginShell {
    /// The shell of the person's account, or zsh when the account names none.
    static var userShell: URL {
        let shell = getpwuid(getuid()).flatMap { $0.pointee.pw_shell }.map { String(cString: $0) } ?? ""
        return URL(fileURLWithPath: shell.isEmpty ? "/bin/zsh" : shell)
    }

    /// The `PATH` of a new session of `shell`, nil when the shell does not report
    /// one in time. The shell runs as login and interactive, as in Terminal, so
    /// it reads the profile and the rc file.
    static func searchPath(shell: URL, environment: [String: String], timeout: TimeInterval = 5) -> String? {
        // The markers separate the value from what the startup files print. The
        // output goes to a file because a process that a startup file leaves
        // running would keep a pipe open.
        let marker = "__veiled_path__"
        let outputURL = FileManager.default.temporaryDirectory.appending(path: "veiled-path-\(UUID().uuidString)")
        guard FileManager.default.createFile(atPath: outputURL.path, contents: nil),
              let output = try? FileHandle(forWritingTo: outputURL)
        else { return nil }
        defer {
            try? output.close()
            try? FileManager.default.removeItem(at: outputURL)
        }

        let process = Process()
        process.executableURL = shell
        let command = "echo \(marker); /usr/bin/printenv PATH; echo \(marker)"
        if ["tcsh", "csh"].contains(shell.lastPathComponent) {
            // These shells accept -l only as the sole flag, so the command goes to standard input.
            let input = Pipe()
            input.fileHandleForWriting.write(Data("\(command)\n".utf8))
            try? input.fileHandleForWriting.close()
            process.arguments = ["-l"]
            process.standardInput = input
        } else {
            process.arguments = ["-i", "-l", "-c", command]
            process.standardInput = FileHandle.nullDevice
        }
        process.environment = environment
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }
        do {
            try process.run()
        } catch {
            return nil
        }
        guard exited.wait(timeout: .now() + timeout) == .success else {
            // An interactive shell ignores SIGTERM.
            kill(process.processIdentifier, SIGKILL)
            return nil
        }

        guard let data = try? Data(contentsOf: outputURL) else { return nil }
        let parts = String(decoding: data, as: UTF8.self).components(separatedBy: marker)
        guard parts.count >= 3 else { return nil }
        return parts[parts.count - 2].trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
