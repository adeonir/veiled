import Foundation

/// Collects the directories that git ignores inside repositories.
public enum GitScanner {
    /// A folder with a `.git` directory or `.git` file is a repository, which covers worktrees and submodules.
    public static func isRepository(_ path: String) -> Bool {
        FileManager.default.fileExists(atPath: (path as NSString).appendingPathComponent(".git"))
    }

    /// The ignored directories of one repository, as absolute paths; ignored files are left out.
    public static func ignoredDirectories(in repository: String) throws -> [String] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = [
            "git", "-C", repository, "ls-files", "--ignored", "--others", "--exclude-standard", "--directory", "-z",
        ]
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
    /// A repository whose git call fails contributes nothing.
    public static func scan(repositories: [String]) -> [String] {
        guard !repositories.isEmpty else { return [] }
        let size = max(1, repositories.count / 8)
        let chunks = stride(from: 0, to: repositories.count, by: size).map {
            Array(repositories[$0..<min($0 + size, repositories.count)])
        }
        let collected = Collected()
        DispatchQueue.concurrentPerform(iterations: chunks.count) { index in
            var found: [String] = []
            for repository in chunks[index] {
                found += (try? ignoredDirectories(in: repository)) ?? []
            }
            collected.add(found)
        }
        return Array(Set(collected.paths)).sorted()
    }
}

private final class Collected: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String] = []

    func add(_ paths: [String]) {
        lock.lock()
        defer { lock.unlock() }
        storage += paths
    }

    var paths: [String] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}
