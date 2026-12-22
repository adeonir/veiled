import CryptoKit
import Foundation
import Testing
@testable import VeiledCore

private struct Sandbox {
    let root: String

    init() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        root = url.resolvingSymlinksInPath().path
    }

    func mkdir(_ relative: String) throws {
        try FileManager.default.createDirectory(atPath: "\(root)/\(relative)", withIntermediateDirectories: true)
    }

    func write(_ relative: String, _ text: String = "x") throws {
        let path = "\(root)/\(relative)"
        try FileManager.default.createDirectory(
            atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try text.write(toFile: path, atomically: true, encoding: .utf8)
    }

    func git(_ directory: String, _ arguments: String...) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git", "-C", "\(root)/\(directory)", "-c", "user.name=t", "-c", "user.email=t@t", "-c", "commit.gpgsign=false"] + arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
    }

    /// An executable outside every repository that creates `marker` when it runs.
    func markerProgram() throws -> String {
        try write("program.sh", "#!/bin/sh\ntouch '\(root)/marker'\nexit 1\n")
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: "\(root)/program.sh")
        return "\(root)/program.sh"
    }

    func repository(_ name: String, ignoring ignored: [String]) throws {
        try mkdir(name)
        try git(name, "init", "-q")
        try write("\(name)/.gitignore", ignored.map { "\($0)/\n" }.joined())
        try write("\(name)/src/main.txt")
        for directory in ignored { try write("\(name)/\(directory)/file.bin") }
    }
}

@Suite struct GitScannerTests {
    @Test func returnsExactlyTheIgnoredDirectories() throws {
        let box = try Sandbox()
        try box.repository("app", ignoring: ["node_modules", "dist"])
        try box.write("app/notes.log")
        let found = try GitScanner.ignoredDirectories(in: "\(box.root)/app")
        #expect(Set(found) == ["\(box.root)/app/node_modules", "\(box.root)/app/dist"])
        #expect(found.count == 2)
    }

    @Test func skipsIgnoredFiles() throws {
        let box = try Sandbox()
        try box.mkdir("app")
        try box.git("app", "init", "-q")
        try box.write("app/.gitignore", "*.log\n")
        try box.write("app/debug.log")
        #expect(try GitScanner.ignoredDirectories(in: "\(box.root)/app").isEmpty)
    }

    @Test func recognizesGitDirectoryAndGitFileAsRepository() throws {
        let box = try Sandbox()
        try box.repository("main", ignoring: [])
        try box.mkdir("plain")
        try box.write("tree/.git", "gitdir: ../main/.git/worktrees/tree\n")
        #expect(GitScanner.isRepository("\(box.root)/main"))
        #expect(GitScanner.isRepository("\(box.root)/tree"))
        #expect(!GitScanner.isRepository("\(box.root)/plain"))
    }

    @Test func scansAWorktreeAsARepository() throws {
        let box = try Sandbox()
        try box.repository("main", ignoring: ["build"])
        try box.git("main", "add", "-A")
        try box.git("main", "commit", "-q", "-m", "init")
        try box.git("main", "worktree", "add", "-q", "\(box.root)/tree")
        try box.write("tree/build/out.bin")
        #expect(FileManager.default.fileExists(atPath: "\(box.root)/tree/.git"))
        #expect(GitScanner.isRepository("\(box.root)/tree"))
        #expect(GitScanner.scan(repositories: ["\(box.root)/tree"]) == ["\(box.root)/tree/build"])
    }

    @Test func scansSeveralRepositoriesInParallelChunks() throws {
        let box = try Sandbox()
        var expected: Set<String> = []
        var repositories: [String] = []
        for index in 0..<20 {
            try box.repository("repo\(index)", ignoring: ["target", ".venv"])
            repositories.append("\(box.root)/repo\(index)")
            expected.insert("\(box.root)/repo\(index)/target")
            expected.insert("\(box.root)/repo\(index)/.venv")
        }
        let found = GitScanner.scan(repositories: repositories)
        #expect(Set(found) == expected)
        #expect(found.count == expected.count)
    }

    @Test func aFailingRepositoryDoesNotStopTheOthers() throws {
        let box = try Sandbox()
        try box.repository("good", ignoring: ["target"])
        try box.mkdir("broken")
        let found = GitScanner.scan(repositories: ["\(box.root)/broken", "\(box.root)/good"])
        #expect(found == ["\(box.root)/good/target"])
    }

    @Test func doesNotRunTheFsmonitorProgramOfTheLocalConfig() throws {
        let box = try Sandbox()
        try box.repository("app", ignoring: ["ign"])
        let program = try box.markerProgram()
        try box.git("app", "config", "core.fsmonitor", program)
        let found = try GitScanner.ignoredDirectories(in: "\(box.root)/app")
        #expect(found == ["\(box.root)/app/ign"])
        #expect(!FileManager.default.fileExists(atPath: "\(box.root)/marker"))
    }

    @Test func doesNotRunTheProgramOfALazyFetch() throws {
        let box = try Sandbox()
        try box.repository("app", ignoring: ["ign"])
        let program = try box.markerProgram()
        // A partial clone reads a skip-worktree .gitignore from a blob it has to fetch.
        try box.git("app", "add", ".gitignore")
        try box.git("app", "update-index", "--skip-worktree", ".gitignore")
        let blob = Insecure.SHA1.hash(data: Data("blob 5\0ign/\n".utf8)).map { String(format: "%02x", $0) }.joined()
        try FileManager.default.removeItem(atPath: "\(box.root)/app/.gitignore")
        try FileManager.default.removeItem(
            atPath: "\(box.root)/app/.git/objects/\(blob.prefix(2))/\(blob.dropFirst(2))")
        try box.git("app", "config", "core.repositoryformatversion", "1")
        try box.git("app", "config", "extensions.partialclone", "origin")
        try box.git("app", "config", "remote.origin.url", box.root)
        try box.git("app", "config", "remote.origin.promisor", "true")
        try box.git("app", "config", "remote.origin.uploadpack", program)
        _ = try? GitScanner.ignoredDirectories(in: "\(box.root)/app")
        #expect(!FileManager.default.fileExists(atPath: "\(box.root)/marker"))
    }
}
