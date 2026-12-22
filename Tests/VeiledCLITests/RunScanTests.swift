import Darwin
import Foundation
import Testing

private final class RunTestBundleMarker {}

struct RunScanTests {
    @Test
    func dryRunShowsThreeGroupsWithoutChangingConfigRegistryOrAttributes() throws {
        let fixture = try RunFixture()
        defer { fixture.cleanUp() }
        let candidate = try fixture.folder("new")
        let lost = try fixture.folder("lost")
        let returned = try fixture.folder("tmp")
        try markExcluded(returned)
        let config = try fixture.writeConfig(extraExclusions: [candidate], autoUpdate: true)
        let registry = try fixture.writeRegistry(paths: [lost, returned])

        let result = try fixture.run("--dry-run")

        #expect(result.status == 0)
        #expect(result.stderr.isEmpty)
        #expect(result.stdout.contains("Would exclude:\n  \(candidate)"))
        #expect(result.stdout.contains("Would re-apply:\n  \(lost)"))
        #expect(result.stdout.contains("Would return to backup:\n  \(returned)"))
        #expect(try Data(contentsOf: fixture.legacyConfig) == config)
        #expect(try Data(contentsOf: fixture.legacyRegistry) == registry)
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.data.path).sorted() == ["config.toml", "registry.json"])
        #expect(!hasExclusion(candidate))
        #expect(!hasExclusion(lost))
        #expect(hasExclusion(returned))
    }

    @Test
    func runWarnsWhenThePinnedDiskAccessIsMissing() throws {
        var fixture = try RunFixture()
        fixture.diskAccess = "missing"
        defer { fixture.cleanUp() }
        try fixture.writeConfig(extraExclusions: [])

        let result = try fixture.run("--dry-run")

        #expect(result.status == 0)
        #expect(result.stderr.contains("warning: full disk access is missing"))
    }

    @Test
    func runMigratesConfigAndAppliesTheScanWithCountsAndSavedSpace() throws {
        let fixture = try RunFixture()
        defer { fixture.cleanUp() }
        let candidate = try fixture.folder("node_modules")
        let lost = try fixture.folder("lost")
        let returned = try fixture.folder("tmp")
        try Data().write(to: fixture.scan.appending(path: "package.json"))
        try Data(repeating: 0, count: 1024).write(to: URL(fileURLWithPath: candidate).appending(path: "artifact"))
        try markExcluded(returned)
        try fixture.writeConfig(extraExclusions: [])
        try fixture.writeRegistry(paths: [lost, returned])

        let result = try fixture.run()

        #expect(result.status == 0)
        #expect(result.stderr.isEmpty)
        #expect(result.stdout.contains("Excluded: 1 new path"))
        #expect(result.stdout.contains("Re-applied: 1 lost exclusion"))
        #expect(result.stdout.contains("Returned to backup: 1 exclusion"))
        #expect(result.stdout.contains("1 KB saved"))
        #expect(try fixture.readCoreFile("config")["config_version"] as? Int == 2)
        let registry = try fixture.readCoreFile("registry")
        #expect(registry["paths"] as? [String] == [lost, candidate])
        #expect(registry["saved_bytes"] as? Int == 1024)
        #expect(registry["last_update_check"] as? Int == 123)
        #expect(hasExclusion(candidate))
        #expect(hasExclusion(lost))
        #expect(!hasExclusion(returned))
    }

    @Test
    func runCountsAManagedFolderInsideAnotherOnce() throws {
        let fixture = try RunFixture()
        defer { fixture.cleanUp() }
        let outer = try fixture.folder("outer")
        let inner = URL(fileURLWithPath: outer).appending(path: "inner")
        try FileManager.default.createDirectory(at: inner, withIntermediateDirectories: false)
        try Data(repeating: 0, count: 1024).write(to: inner.appending(path: "artifact"))
        try fixture.writeConfig(extraExclusions: [outer, inner.path])

        let result = try fixture.run()

        #expect(result.status == 0)
        #expect(result.stdout.contains("2 total, 1 KB saved"))
        #expect(try fixture.readCoreFile("registry")["saved_bytes"] as? Int == 1024)
    }

    @Test
    func runPrunesMissingEntriesAndClearsStaleSavedSpace() throws {
        let fixture = try RunFixture()
        defer { fixture.cleanUp() }
        let folder = try fixture.folder("existing")
        let missing = fixture.scan.appending(path: "missing").path
        try markExcluded(folder)
        try fixture.writeConfig(extraExclusions: [])
        try fixture.writeRegistry(paths: [folder, missing], savedBytes: 1024)

        let result = try fixture.run()

        #expect(result.status == 0)
        #expect(result.stderr.isEmpty)
        let registry = try fixture.readCoreFile("registry")
        #expect(registry["paths"] as? [String] == [folder])
        #expect(registry["saved_bytes"] == nil)
        #expect(result.stdout.contains("0 B saved"))
    }

    @Test
    func failedExclusionWarnsAndOtherPathsStayRegistered() throws {
        let fixture = try RunFixture()
        defer { fixture.cleanUp() }
        let blocked = try fixture.folder("blocked")
        let candidate = try fixture.folder("candidate")
        let existing = try fixture.folder("existing")
        try markExcluded(existing)
        try fixture.writeConfig(extraExclusions: [blocked, candidate])
        try fixture.writeRegistry(paths: [existing])
        try #require(chflags(blocked, UInt32(UF_IMMUTABLE)) == 0)
        defer { _ = chflags(blocked, 0) }

        let result = try fixture.run()

        #expect(result.status == 0)
        #expect(result.stderr.hasPrefix("warning: "))
        #expect(result.stderr.contains(blocked))
        #expect(try fixture.readCoreFile("registry")["paths"] as? [String] == [existing, candidate])
        #expect(!hasExclusion(blocked))
        #expect(hasExclusion(existing))
        #expect(hasExclusion(candidate))
    }

    @Test
    func verboseReportsReturnedPathsAndRefusedFolders() throws {
        let fixture = try RunFixture()
        defer { fixture.cleanUp() }
        let returned = try fixture.folder("tmp")
        let refused = try fixture.folder("build")
        try markExcluded(returned)
        try fixture.writeConfig(extraExclusions: [])
        try fixture.writeRegistry(paths: [returned])

        let result = try fixture.run("--verbose")

        #expect(result.status == 0)
        #expect(result.stderr.contains("verbose: returned to backup: \(returned)"))
        #expect(result.stderr.contains("verbose: refused \(refused): expected a sibling named"))
    }

    @Test
    func aPlainRunPrintsNoDiagnostics() throws {
        let fixture = try RunFixture()
        defer { fixture.cleanUp() }
        _ = try fixture.folder("build")
        try fixture.writeConfig(extraExclusions: [])
        try fixture.writeRegistry(paths: [])

        let result = try fixture.run()

        #expect(result.status == 0)
        #expect(!result.stderr.contains("verbose:"))
    }

    @Test
    func runMigratesACoreConfigWithoutTheMarker() throws {
        let fixture = try RunFixture()
        defer { fixture.cleanUp() }
        try fixture.writeCoreConfig(
            #"{"search_paths":["~/Projects","~/Developer"],"ignore_paths":["~/.Trash","~/Library","~/Downloads"]}"#
        )

        let result = try fixture.run()

        #expect(result.status == 0)
        #expect(result.stderr.isEmpty)
        let config = try fixture.readCoreFile("config")
        #expect(config["config_version"] as? Int == 2)
        #expect(config["search_paths"] as? [String] == ["~"])
        #expect((config["ignore_paths"] as? [String])?.contains("~/Music") == true)
    }

    @Test
    func dryRunLeavesACoreConfigWithoutTheMarkerInPlace() throws {
        let fixture = try RunFixture()
        defer { fixture.cleanUp() }
        let original = try fixture.writeCoreConfig(#"{"search_paths":["~/Projects","~/Developer"]}"#)

        let result = try fixture.run("--dry-run")

        #expect(result.status == 0)
        #expect(result.stderr.isEmpty)
        #expect(try Data(contentsOf: fixture.coreConfig) == original)
    }
}

private struct RunFixture {
    let root: URL
    let data: URL
    let scan: URL
    /// The `VEILED_DISK_ACCESS` pin the runs carry: `granted` keeps the existing
    /// assertions' empty stderr; `missing` exercises the missing-access warning.
    var diskAccess = "granted"

    var legacyConfig: URL { data.appending(path: "config.toml") }
    var legacyRegistry: URL { data.appending(path: "registry.json") }
    var coreConfig: URL { data.appending(path: "core/config.json") }

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        data = root.appending(path: "data")
        scan = root.appending(path: "scan")
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: scan, withIntermediateDirectories: true)
    }

    func cleanUp() {
        try? FileManager.default.removeItem(at: root)
    }

    func folder(_ name: String) throws -> String {
        let folder = scan.appending(path: name)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        return folder.path
    }

    @discardableResult
    func writeConfig(extraExclusions: [String], autoUpdate: Bool = false) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        let roots = String(decoding: try encoder.encode([scan.path]), as: UTF8.self)
        let extras = String(decoding: try encoder.encode(extraExclusions), as: UTF8.self)
        let config = Data("""
            search_paths = \(roots)
            extra_exclusions = \(extras)
            auto_update = \(autoUpdate)
            """.utf8)
        try config.write(to: legacyConfig)
        return config
    }

    @discardableResult
    func writeRegistry(paths: [String], savedBytes: Int? = nil) throws -> Data {
        var contents: [String: Any] = ["paths": paths, "last_update_check": 123]
        contents["saved_bytes"] = savedBytes
        let registry = try JSONSerialization.data(withJSONObject: contents)
        try registry.write(to: legacyRegistry)
        return registry
    }

    func readCoreFile(_ name: String) throws -> [String: Any] {
        let data = try Data(contentsOf: self.data.appending(path: "core/\(name).json"))
        let json = try JSONSerialization.jsonObject(with: data)
        return try #require(json as? [String: Any])
    }

    @discardableResult
    func writeCoreConfig(_ text: String) throws -> Data {
        let contents = Data(text.utf8)
        try FileManager.default.createDirectory(
            at: coreConfig.deletingLastPathComponent(), withIntermediateDirectories: true)
        try contents.write(to: coreConfig)
        return contents
    }

    func run(_ flags: String...) throws -> (status: Int32, stdout: String, stderr: String) {
        let process = Process()
        let products = Bundle(for: RunTestBundleMarker.self).bundleURL.deletingLastPathComponent()
        process.executableURL = products.appending(path: "veiled")
        process.currentDirectoryURL = scan
        process.environment = ProcessInfo.processInfo.environment.merging([
            "HOME": root.path,
            "CFFIXED_USER_HOME": root.path,
            "VEILED_CONFIG_DIR": data.path,
            "VEILED_DISK_ACCESS": diskAccess,
        ]) { _, fixture in fixture }
        process.arguments = ["run"] + flags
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

private let exclusionAttribute = "com.apple.metadata:com_apple_backup_excludeItem"

private func markExcluded(_ path: String) throws {
    let bytes = try PropertyListSerialization.data(fromPropertyList: "com.apple.backupd", format: .binary, options: 0)
    try bytes.withUnsafeBytes { buffer in
        if setxattr(path, exclusionAttribute, buffer.baseAddress, buffer.count, 0, 0) != 0 {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }
}

private func hasExclusion(_ path: String) -> Bool {
    getxattr(path, exclusionAttribute, nil, 0, 0, 0) > 0
}
