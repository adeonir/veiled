import Foundation
import Testing
@testable import VeiledCore

private struct Box {
    let home: String

    init() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url.appendingPathComponent("home"), withIntermediateDirectories: true)
        home = url.resolvingSymlinksInPath().appendingPathComponent("home").path
    }

    func mkdir(_ relative: String) throws -> String {
        let path = "\(home)/\(relative)"
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
        return path
    }

    func touch(_ relative: String) throws {
        let path = "\(home)/\(relative)"
        try FileManager.default.createDirectory(
            atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try "x".write(toFile: path, atomically: true, encoding: .utf8)
    }

    func gitInit(_ relative: String, ignoring: [String] = []) throws {
        _ = try mkdir(relative)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git", "-C", "\(home)/\(relative)", "init", "-q"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        try touch("\(relative)/.gitignore")
        try ignoring.map { "\($0)/\n" }.joined().write(
            toFile: "\(home)/\(relative)/.gitignore", atomically: true, encoding: .utf8)
    }

    func reconfirm(_ paths: [String], config: Config? = nil) -> (Registry, Reconfirmation.Outcome) {
        var registry = Registry(paths: paths)
        let outcome = Reconfirmation.run(
            registry: &registry, config: config ?? Config(searchPaths: [home]), home: home)
        return (registry, outcome)
    }
}

@Suite struct ReconfirmationTests {
    @Test func tmpWithoutAnyRuleReturnsToBackup() throws {
        let box = try Box()
        let path = try box.mkdir("proj/tmp")
        try TimeMachine.add(path)

        let (registry, outcome) = box.reconfirm([path])

        #expect(registry.paths.isEmpty)
        #expect(outcome.returned == [path])
        #expect(!TimeMachine.isExcluded(path))
    }

    @Test func nameWithoutItsSiblingReturnsToBackupAndWithOneStays() throws {
        let box = try Box()
        let lonely = try box.mkdir("a/dist")
        let backed = try box.mkdir("b/dist")
        try box.touch("b/package.json")
        try TimeMachine.add(lonely)
        try TimeMachine.add(backed)

        let (registry, outcome) = box.reconfirm([lonely, backed])

        #expect(registry.paths == [backed])
        #expect(outcome.returned == [lonely])
        #expect(TimeMachine.isExcluded(backed))
    }

    @Test func customRuleWithoutSiblingsConfirmsTmp() throws {
        let box = try Box()
        let path = try box.mkdir("proj/tmp")
        try TimeMachine.add(path)
        let config = Config(searchPaths: [box.home], rules: [Rule(name: "tmp", siblings: [])])

        let (registry, _) = box.reconfirm([path], config: config)

        #expect(registry.paths == [path])
        #expect(TimeMachine.isExcluded(path))
    }

    @Test func extraExclusionStays() throws {
        let box = try Box()
        let path = try box.mkdir("proj/tmp")
        try TimeMachine.add(path)

        let (registry, _) = box.reconfirm([path], config: Config(searchPaths: [box.home], extraExclusions: [path]))

        #expect(registry.paths == [path])
    }

    @Test func gitIgnoredEntryStaysAndNotIgnoredReturns() throws {
        let box = try Box()
        try box.gitInit("repo", ignoring: ["/tmp"])
        let ignored = try box.mkdir("repo/tmp")
        let other = try box.mkdir("repo/sub/tmp")
        try box.touch("repo/tmp/f.bin")
        try TimeMachine.add(ignored)
        try TimeMachine.add(other)

        let (registry, outcome) = box.reconfirm([ignored, other])

        #expect(registry.paths == [ignored])
        #expect(outcome.returned == [other])
    }

    @Test func homeRepositoryGitignoreIsNotApplied() throws {
        let box = try Box()
        try box.gitInit(".", ignoring: ["tmp"])
        let path = try box.mkdir("tmp")
        try TimeMachine.add(path)

        let (registry, outcome) = box.reconfirm([path])

        #expect(registry.paths.isEmpty)
        #expect(outcome.returned == [path])
    }

    @Test func gitFailureKeepsTheEntry() throws {
        let box = try Box()
        // A .git file that is not a repository makes git fail.
        try box.touch("broken/.git")
        let path = try box.mkdir("broken/tmp")
        try TimeMachine.add(path)

        let (registry, outcome) = box.reconfirm([path])

        #expect(registry.paths == [path])
        #expect(outcome.returned.isEmpty)
        #expect(TimeMachine.isExcluded(path))
    }

    @Test func failedAttributeRemovalKeepsTheEntry() throws {
        let box = try Box()
        let path = try box.mkdir("proj/tmp")
        try TimeMachine.add(path)
        // An immutable folder denies the attribute removal.
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: path) }

        let (registry, outcome) = box.reconfirm([path])

        #expect(registry.paths == [path])
        #expect(outcome.returned.isEmpty)
        #expect(outcome.failures.count == 1)
    }

    @Test func registeredFolderListedInIgnorePathsReturnsToBackup() throws {
        let box = try Box()
        let byName = try box.mkdir("proj/node_modules")
        let lost = try box.mkdir("proj/keep")
        try TimeMachine.add(byName)

        let (registry, outcome) = box.reconfirm(
            [byName, lost], config: Config(searchPaths: [box.home], ignorePaths: [byName, lost]))

        #expect(registry.paths.isEmpty)
        #expect(outcome.returned == [byName, lost])
        #expect(outcome.reapplied.isEmpty)
        #expect(!TimeMachine.isExcluded(byName))
    }

    @Test func registeredParentOfAnIgnoredFolderReturnsWhenGitListsBoth() throws {
        let box = try Box()
        try box.gitInit("repo", ignoring: ["keep"])
        try box.touch("repo/sub/keep/f.bin")
        let parent = try box.mkdir("repo/sub")
        let kept = "\(parent)/keep"
        try TimeMachine.add(parent)
        try TimeMachine.add(kept)

        let (registry, outcome) = box.reconfirm(
            [parent, kept], config: Config(searchPaths: [box.home], ignorePaths: [kept]))

        #expect(registry.paths.isEmpty)
        #expect(outcome.returned == [parent, kept])
    }

    @Test func extraExclusionListedInIgnorePathsStays() throws {
        let box = try Box()
        let path = try box.mkdir("proj/keep")
        try TimeMachine.add(path)
        let config = Config(searchPaths: [box.home], extraExclusions: [path], ignorePaths: [path])

        let (registry, _) = box.reconfirm([path], config: config)

        #expect(registry.paths == [path])
        #expect(TimeMachine.isExcluded(path))
    }

    @Test func registeredFolderInsideAListedFolderReturnsToBackup() throws {
        let box = try Box()
        let nested = try box.mkdir("proj/node_modules")
        let added = try box.mkdir("proj/added")
        try TimeMachine.add(nested)
        try TimeMachine.add(added)
        let config = Config(
            searchPaths: [box.home], extraExclusions: [added], ignorePaths: ["\(box.home)/proj"])

        let (registry, outcome) = box.reconfirm([nested, added], config: config)

        #expect(registry.paths == [added])
        #expect(outcome.returned == [nested])
        #expect(TimeMachine.isExcluded(added))
    }

    @Test func registeredFolderMatchedByNameStaysWithAListedFolderInside() throws {
        let box = try Box()
        try box.gitInit("app", ignoring: ["mylib"])
        try box.touch("app/go.mod")
        try box.touch("app/vendor/mylib/f.bin")
        let vendor = "\(box.home)/app/vendor"
        try TimeMachine.add(vendor)

        let (registry, outcome) = box.reconfirm(
            [vendor], config: Config(searchPaths: [box.home], ignorePaths: ["\(vendor)/mylib"]))

        #expect(registry.paths == [vendor])
        #expect(outcome.returned.isEmpty)
    }

    @Test func folderThatLostTheAttributeIsReapplied() throws {
        let box = try Box()
        let path = try box.mkdir("proj/node_modules")
        #expect(!TimeMachine.isExcluded(path))

        let (registry, outcome) = box.reconfirm([path])

        #expect(registry.paths == [path])
        #expect(outcome.reapplied == [path])
        #expect(TimeMachine.isExcluded(path))
    }
}
