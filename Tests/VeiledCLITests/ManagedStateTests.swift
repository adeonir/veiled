import Foundation
import Testing

private final class ManagedStateBundleMarker {}

struct ManagedStateTests {
    @Test
    func statusReportsAPlistOnlyWhenOneIsInPlace() throws {
        let fixture = try ManagedStateFixture()

        let absent = try fixture.invoke(["status"])
        #expect(absent.status == 0)
        #expect(absent.stdout.contains("Plist: not installed"))
        #expect(absent.stdout.contains("Config: valid"))
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.config.path).isEmpty)
        #expect(!absent.stdout.contains("Daemon:"))
        #expect(!absent.stdout.contains("Binary:"))
        #expect(absent.stderr.isEmpty)
    }

    @Test
    func statusRefreshRecalculatesTheSpaceSavedByRegisteredPaths() throws {
        let fixture = try ManagedStateFixture()
        let excluded = fixture.home.appending(path: "excluded")
        try FileManager.default.createDirectory(at: excluded, withIntermediateDirectories: false)
        try Data(repeating: 0, count: 4096).write(to: excluded.appending(path: "contents"))
        let registry = try JSONSerialization.data(withJSONObject: ["paths": [excluded.path], "saved_bytes": 1024])
        try fixture.write(String(decoding: registry, as: UTF8.self), to: "core/registry.json")

        let cached = try fixture.invoke(["status"])
        #expect(cached.status == 0)
        #expect(cached.stdout.contains("1 path is excluded by veiled (1 KB saved)"))

        let refreshed = try fixture.invoke(["status", "--refresh"])
        #expect(refreshed.status == 0)
        #expect(refreshed.stderr.isEmpty)
        #expect(refreshed.stdout.contains("1 path is excluded by veiled (4 KB saved)"))
        let refreshedRegistry = try JSONSerialization.jsonObject(with: Data(try String(contentsOf: fixture.config.appending(path: "core/registry.json"), encoding: .utf8).utf8)) as? [String: Any]
        #expect(refreshedRegistry?["saved_bytes"] as? Int == 4096)
        #expect(refreshedRegistry?["saved_bytes_measured_at"] != nil)

        let subsequent = try fixture.invoke(["status"])
        #expect(subsequent.stdout.contains("4 KB saved"))
    }

    @Test(arguments: [
        ("config.toml", "search_paths = [\"~/Projects\", \"~/Developer\"]", "valid"),
        ("config.json", #"{"searchPaths":["~/Projects","~/Developer"]}"#, "valid"),
        ("config.toml", "search_paths = 42", "invalid"),
        ("core/config.json", #"{"search_paths":42}"#, "invalid"),
    ])
    func statusDiagnosesConfigWithoutMigrating(path: String, contents: String, validity: String) throws {
        let fixture = try ManagedStateFixture()
        try fixture.write(contents, to: path)

        let result = try fixture.invoke(["status"])

        #expect(result.status == 0)
        #expect(result.stderr.isEmpty)
        #expect(!result.stdout.contains("Daemon:"))
        #expect(!result.stdout.contains("Binary:"))
        #expect(result.stdout.contains("Config: \(validity)"))
        if validity == "invalid" {
            #expect(result.stdout.contains("search_paths must be an array of strings"))
        }
        #expect(result.stdout.contains("No exclusions managed by veiled."))
        let original = fixture.config.appending(path: path)
        #expect(try String(contentsOf: original, encoding: .utf8) == contents)
        if path != "core/config.json" {
            #expect(!FileManager.default.fileExists(atPath: fixture.config.appending(path: "core").path))
        }
    }

    @Test
    func statusAndListLeaveTheLegacyRegistryInPlace() throws {
        let fixture = try ManagedStateFixture()
        let legacy = #"{"paths":["/tmp/registered"]}"#
        try fixture.write(legacy, to: "registry.json")

        let listed = try fixture.invoke(["list"])
        #expect(listed.status == 0)
        #expect(listed.stdout == "/tmp/registered\n")
        #expect(try String(contentsOf: fixture.config.appending(path: "registry.json"), encoding: .utf8) == legacy)
        #expect(!FileManager.default.fileExists(atPath: fixture.config.appending(path: "core").path))

        let status = try fixture.invoke(["status"])
        #expect(status.status == 0)
        #expect(status.stdout.contains("1 path is excluded by veiled"))
        #expect(!FileManager.default.fileExists(atPath: fixture.config.appending(path: "core").path))
    }

    // An unreadable plist makes the migration warn before it reaches launchd.
    @Test(arguments: [["status"], ["list"], ["run", "--dry-run"]])
    func readOnlyCommandsDoNotAttemptTheLegacyAgentMigration(arguments: [String]) throws {
        let fixture = try ManagedStateFixture()
        try fixture.plantUnreadableLegacyAgent()

        let result = try fixture.invoke(arguments)

        #expect(result.status == 0)
        #expect(!result.stderr.contains("legacy agent"))
    }

    @Test
    func aChangingCommandAttemptsTheLegacyAgentMigration() throws {
        let fixture = try ManagedStateFixture()
        try fixture.plantUnreadableLegacyAgent()

        let result = try fixture.invoke(["reset", "--yes"])

        #expect(result.status == 0)
        #expect(result.stderr.contains("warning: could not read the legacy agent plist"))
    }

    @Test
    func listPrintsRegisteredPathsOnePerLine() throws {
        let fixture = try ManagedStateFixture()
        try fixture.write(
            #"{"paths":["/tmp/path with spaces","/tmp/second"]}"#,
            to: "core/registry.json"
        )

        let result = try fixture.invoke(["list"])

        #expect(result.status == 0)
        #expect(result.stderr.isEmpty)
        #expect(result.stdout == "/tmp/path with spaces\n/tmp/second\n")
    }
}

private struct ManagedStateFixture {
    let home: URL
    let config: URL

    init() throws {
        home = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        config = home.appending(path: ".config/veiled")
        try FileManager.default.createDirectory(at: config, withIntermediateDirectories: true)
    }

    func write(_ text: String, to path: String) throws {
        let file = config.appending(path: path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    func plantUnreadableLegacyAgent() throws {
        let plist = home.appending(path: "Library/LaunchAgents/com.veiled.agent.plist")
        try FileManager.default.createDirectory(at: plist.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: plist)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: plist.path)
    }

    func invoke(_ arguments: [String]) throws -> (status: Int32, stdout: String, stderr: String) {
        let process = Process()
        let productsDirectory = Bundle(for: ManagedStateBundleMarker.self).bundleURL.deletingLastPathComponent()
        process.executableURL = productsDirectory.appending(path: "veiled")
        process.arguments = arguments
        process.environment = [
            "HOME": home.path,
            "CFFIXED_USER_HOME": home.path,
            "PATH": home.path,
            "VEILED_CONFIG_DIR": config.path,
        ]
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr
        try process.run()
        let output = stdout.fileHandleForReading.readDataToEndOfFile()
        let errors = stderr.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: output, as: UTF8.self), String(decoding: errors, as: UTF8.self))
    }
}
