import Foundation
import Testing

private final class TestBundleMarker {}

struct TerminalContractTests {
    @Test(arguments: [
        (["start"], "start"), (["stop"], "stop"), (["run", "--dry-run"], "--dry-run"),
        (["list"], "list"), (["reset", "--yes"], "--yes"), (["add", "a path"], "<path>"),
        (["remove", "a path"], "<path>"), (["status", "--refresh"], "--refresh"),
        (["update"], "update"),
    ])
    func commandHelpAcceptsGlobalVerboseAndCommandArguments(arguments: [String], expected: String) throws {
        for invocation in [
            ["--verbose"] + arguments + ["--help"],
            arguments + ["--verbose", "--help"],
        ] {
            let result = try invoke(invocation)
            #expect(result.status == 0)
            #expect(result.stderr.isEmpty)
            #expect(result.stdout.contains("Usage: veiled \(arguments[0])"))
            #expect(result.stdout.contains(expected))
            #expect(result.stdout.contains("--verbose"))
        }
    }

    @Test(arguments: [
        (["unknown"], "unknown"), (["run", "--refresh"], "--refresh"),
        (["add"], "<path>"), (["remove"], "<path>"), (["add", "one", "two"], "two"),
        (["--", "list"], "list"), (["run", "--verbose", "--verbose", "--help"], "--verbose"),
        (["help", "run", "extra"], "extra"),
    ])
    func invalidInvocationReportsAUsageError(arguments: [String], expected: String) throws {
        let result = try invoke(arguments)
        #expect(result.status == 2)
        #expect(result.stdout.isEmpty)
        #expect(result.stderr.hasPrefix("error: "))
        #expect(result.stderr.contains(expected))
    }

    @Test
    func commandFailureReportsAnErrorOnStderr() throws {
        let missingPath = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let result = try invoke(["add", missingPath.path])
        #expect(result.status == 1)
        #expect(result.stdout.isEmpty)
        #expect(result.stderr.hasPrefix("error: "))
        #expect(!result.stderr.dropFirst("error: ".count).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    @Test
    func commandFailureCarriesTheCoreErrorMessage() throws {
        let config = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: config.appending(path: "core"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: config) }
        try Data(#"{"search_paths":42}"#.utf8).write(to: config.appending(path: "core/config.json"))

        let result = try invoke(["run", "--dry-run"], configDirectory: config)

        #expect(result.status == 1)
        #expect(result.stdout.isEmpty)
        #expect(result.stderr.contains("search_paths must be an array of strings"))
    }

    @Test
    func versionPrintsTheCurrentRelease() throws {
        let result = try invoke(["--version"])
        #expect(result.status == 0)
        #expect(result.stderr.isEmpty)
        #expect(result.stdout.wholeMatch(of: /veiled [0-9]+\.[0-9]+\.[0-9]+\n/) != nil)
    }

    @Test
    func helpListsCommandsAndOptions() throws {
        let result = try invoke(["--help"])
        #expect(result.status == 0)
        #expect(result.stderr.isEmpty)
        for synopsis in [
            "--verbose", "start", "stop", "run [--dry-run]", "list", "reset [--yes]",
            "add <path>", "remove <path>", "status [--refresh]", "update",
        ] {
            #expect(result.stdout.contains(synopsis))
        }
    }
}

private func invoke(_ arguments: [String], configDirectory: URL? = nil) throws -> (status: Int32, stdout: String, stderr: String) {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }

    let process = Process()
    process.currentDirectoryURL = directory
    process.environment = [
        "HOME": directory.path,
        "VEILED_CONFIG_DIR": (configDirectory ?? directory.appending(path: "config")).path,
    ]
    let productsDirectory = Bundle(for: TestBundleMarker.self).bundleURL.deletingLastPathComponent()
    process.executableURL = productsDirectory.appending(path: "veiled")
    process.arguments = arguments
    let stdout = Pipe()
    let stderr = Pipe()
    process.standardOutput = stdout
    process.standardError = stderr
    try process.run()
    let output = stdout.fileHandleForReading.readDataToEndOfFile()
    let errors = stderr.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return (
        process.terminationStatus,
        String(decoding: output, as: UTF8.self),
        String(decoding: errors, as: UTF8.self)
    )
}
