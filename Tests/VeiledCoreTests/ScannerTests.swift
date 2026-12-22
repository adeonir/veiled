import Foundation
import Testing
@testable import VeiledCore

private struct Home {
    let root: String
    var home: String { "\(root)/home" }

    init() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url.appendingPathComponent("home"), withIntermediateDirectories: true)
        root = url.resolvingSymlinksInPath().path
    }

    func mkdir(_ relative: String) throws {
        try FileManager.default.createDirectory(atPath: "\(home)/\(relative)", withIntermediateDirectories: true)
    }

    func write(_ relative: String, _ text: String = "x") throws {
        let path = "\(home)/\(relative)"
        try FileManager.default.createDirectory(
            atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try text.write(toFile: path, atomically: true, encoding: .utf8)
    }

    func gitInit(_ relative: String, ignoring: [String] = []) throws {
        try mkdir(relative)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git", "-C", "\(home)/\(relative)", "init", "-q"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        try write("\(relative)/.gitignore", ignoring.map { "\($0)/\n" }.joined())
        for name in ignoring { try write("\(relative)/\(name)/f.bin") }
    }

    func scan(
        searchPaths: [String]? = nil, extra: [String] = [], ignore: [String] = [], rules: [Rule] = []
    ) -> [String] {
        let config = Config(
            searchPaths: searchPaths ?? [home], extraExclusions: extra, ignorePaths: ignore, rules: rules)
        return ArtifactScanner.scan(config: config, home: home)
    }
}

@Suite struct ScannerTests {
    @Test func builtinNameWithoutSiblingMatches() throws {
        let box = try Home()
        try box.write("proj/node_modules/a.js")
        #expect(box.scan() == ["\(box.home)/proj/node_modules"])
    }

    @Test func nameRequiringSiblingMatchesOnlyWithOneInTheSameParent() throws {
        let box = try Home()
        try box.write("a/dist/x.js")
        try box.write("b/dist/x.js")
        try box.write("b/package.json")
        try box.write("c/package.json")
        try box.write("c/sub/dist/x.js")
        #expect(box.scan() == ["\(box.home)/b/dist"])
    }

    @Test func tmpAndDotTmpAreNotBuiltin() throws {
        let box = try Home()
        try box.write("p/tmp/x")
        try box.write("p/.tmp/x")
        #expect(box.scan().isEmpty)
    }

    @Test func ruleWithoutSiblingsMakesTheNameDecide() throws {
        let box = try Home()
        try box.write("p/tmp/x")
        #expect(box.scan(rules: [Rule(name: "tmp")]) == ["\(box.home)/p/tmp"])
    }

    @Test func rulesForARepeatedNameAddSiblings() throws {
        let box = try Home()
        try box.write("a/gen/x")
        try box.write("a/one.cfg")
        try box.write("b/gen/x")
        try box.write("b/two.cfg")
        try box.write("c/gen/x")
        let rules = [Rule(name: "gen", siblings: ["one.cfg"]), Rule(name: "gen", siblings: ["two.cfg"])]
        #expect(box.scan(rules: rules) == ["\(box.home)/a/gen", "\(box.home)/b/gen"])
    }

    @Test func ruleSiblingsConfirmACustomName() throws {
        let box = try Home()
        try box.write("a/gen/x")
        try box.write("a/spec.yml")
        try box.write("b/gen/x")
        let rules = [Rule(name: "gen", siblings: ["spec.yml"])]
        #expect(box.scan(rules: rules) == ["\(box.home)/a/gen"])
    }

    @Test func wildcardSiblingMatches() throws {
        let box = try Home()
        try box.write("a/bin/x")
        try box.write("a/App.csproj")
        #expect(box.scan() == ["\(box.home)/a/bin"])
    }

    @Test func individualFilesAreSkipped() throws {
        let box = try Home()
        try box.write("p/node_modules", "a file")
        #expect(box.scan().isEmpty)
    }

    @Test func aMatchedDirectoryIsNotEntered() throws {
        let box = try Home()
        try box.write("p/node_modules/inner/node_modules/x")
        #expect(box.scan() == ["\(box.home)/p/node_modules"])
    }

    @Test func ignorePathsAreNotVisited() throws {
        let box = try Home()
        try box.write("Library/x/node_modules/a")
        #expect(box.scan(ignore: ["\(box.home)/Library"]).isEmpty)
    }

    @Test func anIgnoredFolderMatchedByNameOrByGitStaysInTheBackup() throws {
        let box = try Home()
        try box.gitInit("app", ignoring: ["keep", "generated"])
        try box.write("app/node_modules/a")
        let ignore = ["\(box.home)/app/keep", "\(box.home)/app/node_modules"]
        #expect(box.scan(ignore: ignore) == ["\(box.home)/app/generated"])
    }

    // git also lists a parent whose whole content is ignored.
    @Test func aParentOfAnIgnoredFolderIsNotExcludedWhenGitListsBoth() throws {
        let box = try Home()
        try box.gitInit("app", ignoring: ["keep", "generated"])
        try FileManager.default.removeItem(atPath: "\(box.home)/app/keep")
        try FileManager.default.removeItem(atPath: "\(box.home)/app/generated")
        try box.write("app/sub/keep/f")
        try box.write("app/sub/generated/f")
        #expect(box.scan(ignore: ["\(box.home)/app/sub/keep"]) == ["\(box.home)/app/sub/generated"])
    }

    @Test func aFolderMatchedByNameIsExcludedOrKeptAsAWhole() throws {
        let box = try Home()
        try box.gitInit("app")
        try box.write("app/.gitignore", "mylib/\n")
        try box.write("app/go.mod")
        try box.write("app/vendor/mylib/a")
        let vendor = "\(box.home)/app/vendor"
        #expect(box.scan(ignore: ["\(vendor)/mylib"]) == [vendor])
        #expect(box.scan(ignore: [vendor]).isEmpty)
    }

    @Test func aFolderWithoutItsSiblingThatGitIgnoresIsListedWithoutTheFoldersInside() throws {
        let home = try Home()
        try home.gitInit("app", ignoring: ["build"])
        try home.mkdir("app/build/node_modules")
        #expect(home.scan() == ["\(home.home)/app/build"])
    }

    @Test func aFolderGitIgnoresInsideAnIgnoredPathStaysInTheBackup() throws {
        let box = try Home()
        try box.gitInit("app", ignoring: ["data/cache"])
        #expect(box.scan(ignore: ["\(box.home)/app/data"]).isEmpty)
    }

    @Test func aSearchPathInsideAnIgnoredFolderIsStillScanned() throws {
        let box = try Home()
        try box.gitInit("Library/app", ignoring: ["generated"])
        try box.write("Library/app/node_modules/a")
        let found = box.scan(searchPaths: [box.home, "\(box.home)/Library/app"], ignore: ["\(box.home)/Library"])
        #expect(found == ["\(box.home)/Library/app/generated", "\(box.home)/Library/app/node_modules"])
    }

    @Test func anExtraExclusionWinsOverAnIgnoredPath() throws {
        let box = try Home()
        try box.mkdir("p/keep")
        let path = "\(box.home)/p/keep"
        #expect(box.scan(extra: [path], ignore: [path]) == [path])
    }

    @Test func hiddenDirectoriesUnderHomeAreSkipped() throws {
        let box = try Home()
        try box.write(".hidden/node_modules/a")
        try box.write("visible/node_modules/a")
        #expect(box.scan() == ["\(box.home)/visible/node_modules"])
    }

    @Test func aSearchPathCoveringAHiddenDirectoryScansIt() throws {
        let box = try Home()
        try box.write(".hidden/node_modules/a")
        try box.write(".other/node_modules/a")
        #expect(box.scan(searchPaths: [box.home, "\(box.home)/.hidden"]) == ["\(box.home)/.hidden/node_modules"])
    }

    @Test func aSearchPathInsideAHiddenDirectoryAllowsIt() throws {
        let box = try Home()
        try box.write(".hidden/proj/node_modules/a")
        #expect(
            box.scan(searchPaths: ["\(box.home)/.hidden/proj", box.home])
                == ["\(box.home)/.hidden/proj/node_modules"])
    }

    @Test func extraExclusionsAreScannedEvenInHiddenDirectories() throws {
        let box = try Home()
        try box.mkdir(".hidden/keep")
        let found = box.scan(extra: ["\(box.home)/.hidden/keep", "\(box.home)/missing"])
        #expect(found == ["\(box.home)/.hidden/keep"])
    }

    @Test func homeRepositoryGitignoreIsNotApplied() throws {
        let box = try Home()
        try box.gitInit(".", ignoring: ["Documents"])
        try box.write("p/node_modules/a")
        #expect(box.scan() == ["\(box.home)/p/node_modules"])
    }

    @Test func nestedRepositoriesStillWorkUnderARepositoryHome() throws {
        let box = try Home()
        try box.gitInit(".", ignoring: ["Documents"])
        try box.gitInit("work/app", ignoring: ["generated"])
        #expect(box.scan() == ["\(box.home)/work/app/generated"])
    }

    @Test func mergesRepositoryAndTraversalResultsWithoutDuplicates() throws {
        let box = try Home()
        try box.gitInit("app", ignoring: ["node_modules", "generated"])
        try box.write("other/node_modules/a")
        let found = box.scan(extra: ["\(box.home)/app/node_modules"])
        #expect(
            found == [
                "\(box.home)/app/generated", "\(box.home)/app/node_modules", "\(box.home)/other/node_modules",
            ])
    }
}
