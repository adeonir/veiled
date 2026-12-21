import Foundation
import Testing
@testable import VeiledCore

private struct Fixture {
    let root: URL
    let home: String
    let directory: URL
    let store: CoreStore

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let homeURL = root.appendingPathComponent("home")
        directory = root.appendingPathComponent("data")
        try FileManager.default.createDirectory(at: homeURL, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        home = homeURL.resolvingSymlinksInPath().path
        store = CoreStore(directory: directory, home: home)
    }

    func put(_ name: String, _ text: String) throws {
        try text.write(to: directory.appendingPathComponent(name), atomically: true, encoding: .utf8)
    }

    func text(_ name: String) throws -> String {
        try String(contentsOf: directory.appendingPathComponent(name), encoding: .utf8)
    }

    func exists(_ name: String) -> Bool {
        FileManager.default.fileExists(atPath: directory.appendingPathComponent(name).path)
    }
}

@Suite struct ConfigImportTests {
    @Test func importsTomlWithSnakeCaseKeys() throws {
        let f = try Fixture()
        try f.put("config.toml", """
        # my settings
        search_paths = ["~/Code", "/opt/work"]
        extra_exclusions = [
            "~/Code/big", # comment
        ]
        ignore_paths = ["~/Library"]
        auto_update = false
        config_version = 2

        [[rules]]
        name = "tmp"

        [[rules]]
        name = "gen"
        siblings = ["a.txt", "b.txt"]
        """)
        let config = try f.store.loadConfig()
        #expect(config.searchPaths == ["\(f.home)/Code", "/opt/work"])
        #expect(config.extraExclusions == ["\(f.home)/Code/big"])
        #expect(config.ignorePaths == ["\(f.home)/Library"])
        #expect(config.version == 2)
        #expect(config.rules == [Rule(name: "tmp"), Rule(name: "gen", siblings: ["a.txt", "b.txt"])])
    }

    @Test func importsTomlEscapedStrings() throws {
        let f = try Fixture()
        try f.put("config.toml", #"config_version = 2"# + "\n" + #"extra_exclusions = ["/a \"b\" \\c"]"#)
        #expect(try f.store.loadConfig().extraExclusions == [#"/a "b" \c"#])
    }

    @Test func importsLegacyJsonWithCamelCaseKeys() throws {
        let f = try Fixture()
        try f.put("config.json", #"{"searchPaths":["~/Code"],"extraExclusions":["~/x"],"ignorePaths":["~/Library"],"autoUpdate":false}"#)
        let config = try f.store.loadConfig()
        #expect(config.searchPaths == ["\(f.home)/Code"])
        #expect(config.extraExclusions == ["\(f.home)/x"])
        #expect(config.version == 2)
    }

    @Test func tomlWinsOverLegacyJson() throws {
        let f = try Fixture()
        try f.put("config.toml", "config_version = 2\nsearch_paths = [\"/a\"]")
        try f.put("config.json", #"{"searchPaths":["/b"]}"#)
        #expect(try f.store.loadConfig().searchPaths == ["/a"])
    }

    @Test func importsRegistryWithAllFields() throws {
        let f = try Fixture()
        try f.put("registry.json", #"{"paths":["/a/node_modules","/b/target"],"saved_bytes":4096,"last_update_check":1700000000}"#)
        let registry = try f.store.loadRegistry()
        #expect(registry == Registry(paths: ["/a/node_modules", "/b/target"], savedBytes: 4096))
    }

    @Test(arguments: [
        ("config.toml", "config_version = 2\nauto_update = false"),
        ("config.toml", "config_version = 2\nauto_update = \"yes\""),
        ("config.json", #"{"autoUpdate":false}"#),
        ("core/config.json", #"{"auto_update":true,"config_version":2}"#),
    ])
    func configWithTheRetiredUpdateSettingLoadsAndSavesWithoutIt(name: String, text: String) throws {
        let f = try Fixture()
        try FileManager.default.createDirectory(at: f.directory.appendingPathComponent("core"), withIntermediateDirectories: true)
        try f.put(name, text)

        try f.store.updateConfig { $0.searchPaths = ["/a"] }

        #expect(try f.store.loadConfig().searchPaths == ["/a"])
        #expect(try !f.text("core/config.json").contains("auto_update"))
    }

    @Test(arguments: ["registry.json", "core/registry.json"])
    func registryWithTheRetiredUpdateCheckLoadsAndSavesWithoutIt(name: String) throws {
        let f = try Fixture()
        try FileManager.default.createDirectory(at: f.directory.appendingPathComponent("core"), withIntermediateDirectories: true)
        try f.put(name, #"{"paths":["/a"],"last_update_check":1700000000}"#)

        try f.store.updateRegistry { $0.paths.append("/b") }

        #expect(try f.store.loadRegistry().paths == ["/a", "/b"])
        #expect(try !f.text("core/registry.json").contains("last_update_check"))
    }

    @Test func registryOptionalKeysMayBeAbsent() throws {
        let f = try Fixture()
        try f.put("registry.json", #"{"paths":["/a"]}"#)
        #expect(try f.store.loadRegistry() == Registry(paths: ["/a"]))
    }

    @Test func missingOrEmptyFilesGiveDefaults() throws {
        let f = try Fixture()
        #expect(try f.store.loadConfig() == Config(searchPaths: [f.home], ignorePaths: Config.defaultIgnorePaths.map { Paths.expand($0, home: f.home) }))
        #expect(try f.store.loadRegistry() == Registry())
        try f.put("config.json", "  \n")
        try f.put("registry.json", "")
        #expect(try f.store.loadConfig().version == nil)
        #expect(try f.store.loadRegistry() == Registry())
    }

    @Test func emptyCoreConfigFallsBackToImportOrDefaults() throws {
        let f = try Fixture()
        try FileManager.default.createDirectory(at: f.directory.appendingPathComponent("core"), withIntermediateDirectories: true)
        try f.put("core/config.json", " \n")
        #expect(try f.store.loadConfig().version == nil)

        try f.put("config.toml", "config_version = 2\nsearch_paths = [\"/a\"]")
        #expect(try f.store.loadConfig().searchPaths == ["/a"])
        #expect(!f.exists("config.toml"))
    }

    @Test func importRemovesLegacyFiles() throws {
        let f = try Fixture()
        try f.put("config.toml", "search_paths = [\"~/Projects\", \"~/Developer\"]\nignore_paths = []\n")
        try f.put("config.json", #"{"searchPaths":["~/x"]}"#)
        try f.put("registry.json", #"{"paths":["/a"]}"#)

        _ = try f.store.loadConfig()
        #expect(try f.store.loadRegistry().paths == ["/a"])

        #expect(!f.exists("config.toml"))
        #expect(!f.exists("config.json"))
        #expect(!f.exists("registry.json"))
        #expect(f.exists("core/config.json"))
        #expect(f.exists("core/registry.json"))
    }

    @Test func importThroughUpdateRemovesLegacyFiles() throws {
        let f = try Fixture()
        try f.put("config.toml", "config_version = 2\nsearch_paths = [\"/a\"]")
        try f.put("registry.json", #"{"paths":["/a"]}"#)

        try f.store.updateConfig { $0.extraExclusions = ["/x"] }
        try f.store.updateRegistry { $0.paths.append("/b") }

        #expect(!f.exists("config.toml"))
        #expect(!f.exists("registry.json"))
        #expect(try f.store.loadRegistry().paths == ["/a", "/b"])
    }

    @Test func failedImportKeepsLegacyFiles() throws {
        let f = try Fixture()
        try f.put("config.toml", "search_paths = 1")

        #expect(throws: (any Error).self) { try f.store.loadConfig() }

        #expect(f.exists("config.toml"))
        #expect(!f.exists("core/config.json"))
    }

    @Test(arguments: [#"{"paths":1}"#, #"{"paths":["/a""#])
    func malformedLegacyRegistryIsQuarantined(text: String) throws {
        let f = try Fixture()
        try f.put("registry.json", text)

        #expect(try f.store.loadRegistry() == Registry())

        let copies = try FileManager.default.contentsOfDirectory(atPath: f.directory.appendingPathComponent("diagnostics").path)
        #expect(copies.count == 1)
        #expect(try f.text("diagnostics/\(copies[0])") == text)
        #expect(!f.exists("registry.json"))
        #expect(f.exists("core/registry.json"))
        try f.store.updateRegistry { $0.paths.append("/b") }
        #expect(try f.store.loadRegistry().paths == ["/b"])
    }

    @Test func malformedLegacyRegistryIsQuarantinedThroughUpdate() throws {
        let f = try Fixture()
        try f.put("registry.json", #"{"paths":["/a""#)

        try f.store.updateRegistry { $0.paths.append("/b") }

        #expect(try f.store.loadRegistry().paths == ["/b"])
        #expect(f.exists("diagnostics"))
        #expect(!f.exists("registry.json"))
    }

    @Test func importHappensOnce() throws {
        let f = try Fixture()
        try f.put("config.toml", "config_version = 2\nsearch_paths = [\"/a\"]")
        _ = try f.store.loadConfig()
        try f.put("config.toml", "config_version = 2\nsearch_paths = [\"/changed\"]")
        #expect(try f.store.loadConfig().searchPaths == ["/a"])

        try f.put("registry.json", #"{"paths":["/a"]}"#)
        _ = try f.store.loadRegistry()
        try f.put("registry.json", #"{"paths":["/changed"]}"#)
        #expect(try f.store.loadRegistry().paths == ["/a"])
    }

    @Test func saveRoundTripsAndKeepsTildeNotation() throws {
        let f = try Fixture()
        let config = Config(
            searchPaths: ["\(f.home)/Code", "/opt"],
            extraExclusions: [f.home],
            ignorePaths: ["\(f.home)/Library"],
            version: 2,
            rules: [Rule(name: "gen", siblings: ["a"])]
        )
        try f.store.saveConfig(config)
        let written = try f.text("core/config.json")
        #expect(written.contains("\"~/Code\""))
        #expect(written.contains("\"~\""))
        #expect(!written.contains(f.home))
        #expect(try f.store.loadConfig() == config)
    }

    @Test func registryRoundTrips() throws {
        let f = try Fixture()
        let registry = Registry(paths: ["/a", "/b"], savedBytes: 10)
        try f.store.saveRegistry(registry)
        #expect(try f.store.loadRegistry() == registry)
    }

    @Test func registryRoundTripsTheSavedSpaceMeasurement() throws {
        let f = try Fixture()
        let registry = Registry(paths: ["/a"], savedBytes: 10, savedBytesMeasuredAt: 1_765_000_000)
        try f.store.saveRegistry(registry)
        #expect(try f.store.loadRegistry() == registry)
        #expect(try f.text("core/registry.json").contains("saved_bytes_measured_at"))
    }

    @Test func registryReadsTheSavedSpaceMeasurementFromJson() throws {
        let f = try Fixture()
        try FileManager.default.createDirectory(at: f.directory.appendingPathComponent("core"), withIntermediateDirectories: true)
        try f.put("core/registry.json", #"{"paths":["/a"],"saved_bytes":4096,"saved_bytes_measured_at":1765000000}"#)
        let registry = try f.store.previewRegistry()
        #expect(registry.savedBytesMeasuredAt == 1_765_000_000)
    }

    @Test func dataDirectoryFollowsEnvironment() {
        let redirected = CoreStore.dataDirectory(environment: ["VEILED_CONFIG_DIR": "/tmp/veiled-x"], home: "/Users/a")
        #expect(redirected.path == "/tmp/veiled-x")
        #expect(CoreStore.dataDirectory(environment: [:], home: "/Users/a").path == "/Users/a/.config/veiled")
    }
}

@Suite struct ScopeMigrationTests {
    @Test(arguments: [
        #"["~/Projects", "~/Developer"]"#,
        #"["~/Developer", "~/Projects"]"#,
    ])
    func oldScopeBecomesHomeInEitherOrder(paths: String) throws {
        let f = try Fixture()
        try f.put("config.toml", "search_paths = \(paths)\nignore_paths = [\"~/Library\"]\n")
        let config = try f.store.loadConfig()
        #expect(config.searchPaths == [f.home])
        #expect(config.ignorePaths == ["\(f.home)/Library", "\(f.home)/Music", "\(f.home)/Movies", "\(f.home)/Pictures"])
        #expect(config.version == 2)
    }

    @Test func absentScopeUsesHomeAndAddsMedia() throws {
        let f = try Fixture()
        try f.put("config.toml", "ignore_paths = [\"~/Music\"]\n")
        let config = try f.store.loadConfig()
        #expect(config.searchPaths == [f.home])
        #expect(config.ignorePaths == ["\(f.home)/Music", "\(f.home)/Movies", "\(f.home)/Pictures"])
    }

    @Test func otherScopeStaysButGetsTheMarker() throws {
        let f = try Fixture()
        try f.put("config.toml", "search_paths = [\"~/Projects\"]\nignore_paths = [\"~/Library\"]\n")
        let config = try f.store.loadConfig()
        #expect(config.searchPaths == ["\(f.home)/Projects"])
        #expect(config.ignorePaths == ["\(f.home)/Library"])
        #expect(config.version == 2)
    }

    @Test func markedConfigNeverMigrates() throws {
        let f = try Fixture()
        try f.put("config.toml", "config_version = 2\nsearch_paths = [\"~/Projects\", \"~/Developer\"]\nignore_paths = []\n")
        let config = try f.store.loadConfig()
        #expect(config.searchPaths == ["\(f.home)/Projects", "\(f.home)/Developer"])
        #expect(config.ignorePaths == [])
    }

    @Test func linkedFolderOutsideHomeIsKept() throws {
        let f = try Fixture()
        let outside = f.root.appendingPathComponent("outside")
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: "\(f.home)/Developer", withDestinationPath: outside.path)
        try FileManager.default.createDirectory(atPath: "\(f.home)/Projects", withIntermediateDirectories: true)
        try f.put("config.toml", "search_paths = [\"~/Projects\", \"~/Developer\"]\n")
        #expect(try f.store.loadConfig().searchPaths == [f.home, "\(f.home)/Developer"])
    }

    @Test func linkedFolderOutsideHomeIsKeptWhenScopeIsAbsent() throws {
        let f = try Fixture()
        let outside = f.root.appendingPathComponent("outside")
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: "\(f.home)/Projects", withDestinationPath: outside.path)
        try f.put("config.toml", "auto_update = true\n")
        #expect(try f.store.loadConfig().searchPaths == [f.home, "\(f.home)/Projects"])
    }

    @Test func linkedFolderInsideHomeIsNotKept() throws {
        let f = try Fixture()
        try FileManager.default.createDirectory(atPath: "\(f.home)/real", withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: "\(f.home)/Developer", withDestinationPath: "\(f.home)/real")
        try f.put("config.toml", "search_paths = [\"~/Projects\", \"~/Developer\"]\n")
        #expect(try f.store.loadConfig().searchPaths == [f.home])
    }

    @Test func newDefaultNeverFillsTheMarker() throws {
        let f = try Fixture()
        #expect(try f.store.loadConfig().version == nil)
        #expect(!f.exists("core/config.json"))
    }
}

@Suite struct ConfigValidationTests {
    @Test(arguments: [
        "[[rules]]\nsiblings = [\"a\"]",
        "[[rules]]\nname = \"\"",
        "[[rules]]\nname = \"a/b\"",
        "[[rules]]\nname = \"node_modules\"",
        "[[rules]]\nname = 5",
        "[[rules]]\nname = \"x\"\nsiblings = \"a\"",
        "[[rules]]\nname = \"x\"\nextra = 1",
        "search_paths = \"~\"",
        "config_version = true",
        "extra_exclusions = [1]",
    ])
    func rejectsInvalidConfig(toml: String) throws {
        let f = try Fixture()
        try f.put("config.toml", toml)
        #expect(throws: CoreError.self) { try f.store.loadConfig() }
        #expect(!f.exists("core/config.json"))
    }

    @Test func rejectsInvalidLegacyJson() throws {
        let f = try Fixture()
        try f.put("config.json", #"{"searchPaths":1}"#)
        #expect(throws: CoreError.self) { try f.store.loadConfig() }
    }

    @Test func tmpAndDotTmpAreValidRuleNames() throws {
        let f = try Fixture()
        try f.put("config.toml", "[[rules]]\nname = \"tmp\"\n\n[[rules]]\nname = \".tmp\"\n")
        #expect(try f.store.loadConfig().rules.map(\.name) == ["tmp", ".tmp"])
    }

    @Test func builtinLookupIsCaseSensitive() throws {
        let f = try Fixture()
        try f.put("config.toml", "[[rules]]\nname = \"Node_Modules\"\n")
        #expect(try f.store.loadConfig().rules.count == 1)
    }
}

@Suite struct RuleSiblingTests {
    @Test func repeatedRulesAddUpSiblings() {
        let rules = [Rule(name: "gen", siblings: ["a"]), Rule(name: "gen", siblings: ["b"]), Rule(name: "other", siblings: ["z"])]
        #expect(Builtins.siblings(for: "gen", rules: rules) == ["a", "b"])
    }

    @Test func ruleWithoutSiblingsMakesTheNameDecide() {
        let rules = [Rule(name: "gen", siblings: ["a"]), Rule(name: "gen")]
        #expect(Builtins.siblings(for: "gen", rules: rules) == [])
    }

    @Test func builtinNamesKeepTheirOwnSiblings() {
        #expect(Builtins.siblings(for: "dist", rules: []) == ["setup.py", "package.json"])
        #expect(Builtins.siblings(for: "node_modules", rules: []) == [])
        #expect(Builtins.siblings(for: "src", rules: []) == nil)
    }
}

@Suite struct LockingAndAtomicWriteTests {
    @Test func secondWriterWaitsForTheFirst() async throws {
        let f = try Fixture()
        let events = EventLog()
        let store = f.store

        let first = Task.detached {
            try store.updateRegistry { registry in
                events.add("first holds")
                Thread.sleep(forTimeInterval: 0.4)
                events.add("first done")
                registry.paths.append("/a")
            }
        }
        while !events.all.contains("first holds") { try await Task.sleep(for: .milliseconds(5)) }
        let second = Task.detached {
            try store.updateRegistry { registry in
                events.add("second start")
                registry.paths.append("/b")
            }
        }
        try await first.value
        try await second.value

        #expect(events.all == ["first holds", "first done", "second start"])
        #expect(try f.store.loadRegistry().paths == ["/a", "/b"])
    }

    @Test func concurrentUpdatesLoseNothing() async throws {
        let f = try Fixture()
        let store = f.store
        try await withThrowingTaskGroup(of: Void.self) { group in
            for index in 0..<20 {
                group.addTask { try store.updateRegistry { $0.paths.append("/p\(index)") } }
            }
            try await group.waitForAll()
        }
        #expect(Set(try f.store.loadRegistry().paths).count == 20)
    }

    @Test func failedWriteKeepsThePreviousContent() throws {
        let f = try Fixture()
        try f.store.saveRegistry(Registry(paths: ["/old"]))
        let folder = f.directory.appendingPathComponent("core").path
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder) }

        #expect(throws: (any Error).self) { try f.store.saveRegistry(Registry(paths: ["/new"])) }

        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder)
        #expect(try f.store.loadRegistry().paths == ["/old"])
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: folder).filter { $0.hasSuffix(".tmp") }
        #expect(leftovers.isEmpty)
    }

    @Test func writeReplacesContentWholly() throws {
        let f = try Fixture()
        try f.store.saveRegistry(Registry(paths: Array(repeating: "/long/path/to/something", count: 200)))
        try f.store.saveRegistry(Registry(paths: ["/x"]))
        #expect(try f.store.loadRegistry().paths == ["/x"])
    }
}

private final class EventLog: @unchecked Sendable {
    private let lock = NSLock()
    private var events: [String] = []
    func add(_ event: String) { lock.lock(); events.append(event); lock.unlock() }
    var all: [String] { lock.lock(); defer { lock.unlock() }; return events }
}
