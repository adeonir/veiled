import Darwin
import Foundation
import Testing

private final class ExclusionTestBundleMarker {}

struct ExclusionCommandTests {
    @Test
    func addValidatesThePathAndRecordsTheExclusion() throws {
        let fixture = try ExclusionFixture()
        defer { fixture.cleanUp() }
        let file = fixture.root.appending(path: "regular-file")
        try Data().write(to: file)

        for path in [file.path, fixture.root.appending(path: "missing").path] {
            let result = try fixture.invoke(["add", path])
            #expect(result.status == 1)
            #expect(result.stderr.hasPrefix("error: "))
            #expect(result.stderr.contains(path))
        }
        #expect(!FileManager.default.fileExists(atPath: fixture.configDirectory.path))

        let folder = try fixture.folder("build artifacts")
        let result = try fixture.invoke(["add", "./build artifacts"])
        #expect(result.status == 0)
        #expect(result.stderr.isEmpty)
        #expect(fixture.isExcluded(folder))
        #expect(try fixture.configPaths() == [folder.path])
        #expect(try fixture.registryPaths() == [folder.path])
    }

    @Test(arguments: [false, true])
    func removeUnregistersTheDirectoryEvenIfItDisappeared(missing: Bool) throws {
        let fixture = try ExclusionFixture()
        defer { fixture.cleanUp() }
        let folder = try fixture.folder("artifact")
        _ = try fixture.folder("sub")
        try #require(fixture.invoke(["add", folder.path]).status == 0)
        try #require(fixture.isExcluded(folder))
        if missing { try FileManager.default.removeItem(at: folder) }

        let result = try fixture.invoke(["remove", "./sub/../artifact"])
        #expect(result.status == 0)
        #expect(result.stderr.isEmpty)
        #expect(!fixture.isExcluded(folder))
        #expect(try fixture.configPaths().isEmpty)
        #expect(try fixture.registryPaths().isEmpty)
    }

    @Test(arguments: [("outer/inner", 3072), ("outer", 1024)])
    func removeKeepsTheSpaceThatOtherExclusionsStillCover(removed: String, saved: Int) throws {
        let fixture = try ExclusionFixture()
        defer { fixture.cleanUp() }
        let outer = try fixture.folder("outer")
        let inner = try fixture.folder("outer/inner")
        try Data(count: 2048).write(to: outer.appending(path: "a"))
        try Data(count: 1024).write(to: inner.appending(path: "b"))
        for folder in [outer, inner] {
            try #require(fixture.invoke(["add", folder.path]).status == 0)
        }
        try #require(fixture.invoke(["status", "--refresh"]).status == 0)
        try #require(fixture.coreObject("registry")["saved_bytes"] as? Int == 3072)

        let result = try fixture.invoke(["remove", fixture.root.appending(path: removed).path])

        #expect(result.status == 0)
        #expect(try fixture.coreObject("registry")["saved_bytes"] as? Int == saved)
    }

    @Test(arguments: [
        (["reset"], "n\n", true, false),
        (["reset"], "Y\n", true, true),
        (["reset", "--yes"], "", false, true),
    ])
    func resetHonorsConfirmation(arguments: [String], input: String, prompts: Bool, removes: Bool) throws {
        let fixture = try ExclusionFixture()
        defer { fixture.cleanUp() }
        let folders = try ["build", "cache"].map(fixture.folder)
        for folder in folders {
            try #require(fixture.invoke(["add", folder.path]).status == 0)
        }

        let result = try fixture.invoke(arguments, input: input)
        #expect(result.status == 0)
        #expect(result.stderr.isEmpty)
        #expect(result.stdout.contains("[y/N]") == prompts)
        for folder in folders {
            #expect(fixture.isExcluded(folder) == !removes)
        }
        let remaining = removes ? [] : folders.map(\.path)
        #expect(try fixture.configPaths() == remaining)
        #expect(try fixture.registryPaths() == remaining)
    }

    @Test(arguments: [false, true])
    func attributeRemovalFailureWarnsWithoutFailingTheCommand(reset: Bool) throws {
        let fixture = try ExclusionFixture()
        defer { fixture.cleanUp() }
        let protected = try fixture.folder("protected")
        let other = try fixture.folder("other")
        for folder in [protected, other] {
            try #require(fixture.invoke(["add", folder.path]).status == 0)
        }
        try #require(chflags(protected.path, UInt32(UF_IMMUTABLE)) == 0)
        defer { _ = chflags(protected.path, 0) }

        let result = try fixture.invoke(reset ? ["reset", "--yes"] : ["remove", protected.path])
        #expect(result.status == 0)
        #expect(result.stderr.hasPrefix("warning: "))
        #expect(result.stderr.contains(protected.path))
        #expect(fixture.isExcluded(protected))
        #expect(fixture.isExcluded(other) == !reset)
        let remaining = reset ? [protected.path] : [other.path]
        #expect(try fixture.configPaths() == remaining)
        #expect(try fixture.registryPaths() == remaining)
    }

    @Test
    func addStoresTheExclusionWithoutMigratingTheLegacyScope() throws {
        let fixture = try ExclusionFixture()
        defer { fixture.cleanUp() }
        try fixture.writeLegacyConfig("search_paths = [\"~/Projects\", \"~/Developer\"]\n")
        let folder = try fixture.folder("artifact")

        let result = try fixture.invoke(["add", folder.path])

        #expect(result.status == 0)
        #expect(result.stderr.isEmpty)
        let config = try fixture.coreObject("config")
        #expect(config["search_paths"] as? [String] == ["~/Projects", "~/Developer"])
        #expect(config["config_version"] == nil)
        #expect(config["extra_exclusions"] as? [String] == [folder.path])
        #expect(!FileManager.default.fileExists(atPath: fixture.configDirectory.appending(path: "config.toml").path))
    }
}

private struct ExclusionFixture {
    let root: URL
    var configDirectory: URL { root.appending(path: "data") }

    init() throws {
        let temporaryPath = FileManager.default.temporaryDirectory.path
        let resolved = try #require(realpath(temporaryPath, nil))
        defer { free(resolved) }
        root = URL(fileURLWithPath: String(cString: resolved)).appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    func cleanUp() {
        try? FileManager.default.removeItem(at: root)
    }

    func folder(_ name: String) throws -> URL {
        let url = root.appending(path: name)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        return url
    }

    func configPaths() throws -> [String] {
        try paths(in: "config.json", key: "extra_exclusions")
    }

    func registryPaths() throws -> [String] {
        try paths(in: "registry.json", key: "paths")
    }

    func writeLegacyConfig(_ text: String) throws {
        try FileManager.default.createDirectory(at: configDirectory, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: configDirectory.appending(path: "config.toml"))
    }

    func coreObject(_ file: String) throws -> [String: Any] {
        let url = configDirectory.appending(path: "core").appending(path: "\(file).json")
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        return try #require(object)
    }

    private func paths(in file: String, key: String) throws -> [String] {
        let url = configDirectory.appending(path: "core").appending(path: file)
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        return try #require(object?[key] as? [String])
    }

    func isExcluded(_ url: URL) -> Bool {
        getxattr(url.path, "com.apple.metadata:com_apple_backup_excludeItem", nil, 0, 0, 0) > 0
    }

    func invoke(
        _ arguments: [String], input: String = ""
    ) throws -> (status: Int32, stdout: String, stderr: String) {
        let process = Process()
        let products = Bundle(for: ExclusionTestBundleMarker.self).bundleURL.deletingLastPathComponent()
        process.executableURL = products.appending(path: "veiled")
        process.arguments = arguments
        process.currentDirectoryURL = root
        process.environment = ["VEILED_CONFIG_DIR": configDirectory.path, "HOME": root.path]
        let stdin = Pipe()
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = stderr
        try stdin.fileHandleForWriting.write(contentsOf: Data(input.utf8))
        try stdin.fileHandleForWriting.close()
        try process.run()
        let output = stdout.fileHandleForReading.readDataToEndOfFile()
        let errors = stderr.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: output, as: UTF8.self), String(decoding: errors, as: UTF8.self))
    }
}
