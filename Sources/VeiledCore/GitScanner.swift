import Foundation

public enum GitScanner {
    static func appliesGitignore(ofRepository repository: String, home: String) -> Bool {
        repository != home
    }

    /// A folder with a `.git` directory or `.git` file is a repository, which covers worktrees and submodules.
    public static func isRepository(_ path: String) -> Bool {
        FileManager.default.fileExists(atPath: (path as NSString).appendingPathComponent(".git"))
    }

    /// The ignored directories of one repository, as absolute paths; ignored files are left out.
    public static func ignoredDirectories(in repository: String) throws -> [String] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        // The repository's local config is untrusted: a filesystem monitor and the lazy fetch of a partial
        // clone both run the program it names. GIT_ALLOW_PROTOCOL covers a git without GIT_NO_LAZY_FETCH,
        // and core.hooksPath stops the hooks that fetch still runs before the protocol check.
        process.arguments = [
            "git", "-C", repository, "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null",
            "ls-files", "--ignored", "--others", "--exclude-standard", "--directory", "-z",
        ]
        process.environment = ProcessInfo.processInfo.environment.merging(
            ["GIT_NO_LAZY_FETCH": "1", "GIT_ALLOW_PROTOCOL": ""]) { _, new in new }
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            throw CoreError("git command failed in \(repository): \(error.localizedDescription)")
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw CoreError("git ls-files failed in \(repository)")
        }
        return parseIgnored(repository: repository, output: String(decoding: data, as: UTF8.self))
    }

    static func parseIgnored(repository: String, output: String) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for entry in output.split(separator: "\0") {
            guard entry.hasSuffix("/") else { continue }
            let path = (repository as NSString).appendingPathComponent(String(entry.dropLast()))
            if seen.insert(path).inserted { result.append(path) }
        }
        return result
    }

    /// Scans the repositories in parallel chunks and returns the deduplicated, sorted union.
    /// A repository whose git call fails contributes nothing, and `report` receives the failure.
    public static func scan(repositories: [String], report: ((String) -> Void)? = nil) -> [String] {
        guard !repositories.isEmpty else { return [] }
        let size = max(1, repositories.count / 8)
        let chunks = stride(from: 0, to: repositories.count, by: size).map {
            Array(repositories[$0..<min($0 + size, repositories.count)])
        }
        let collected = Collected()
        DispatchQueue.concurrentPerform(iterations: chunks.count) { index in
            for repository in chunks[index] {
                do {
                    collected.add(try ignoredDirectories(in: repository))
                } catch {
                    collected.add(failure: error.localizedDescription)
                }
            }
        }
        collected.failures.forEach { report?($0) }
        return Array(Set(collected.paths)).sorted()
    }
}

private final class Collected: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String] = []
    private var errors: [String] = []

    func add(_ paths: [String]) {
        lock.lock()
        defer { lock.unlock() }
        storage += paths
    }

    func add(failure: String) {
        lock.lock()
        defer { lock.unlock() }
        errors.append(failure)
    }

    var paths: [String] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    var failures: [String] {
        lock.lock()
        defer { lock.unlock() }
        return errors
    }
}
