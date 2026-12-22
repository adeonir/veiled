import Foundation
import Testing
import VeiledCore

private final class AgentBundleMarker {}

struct VeiledAgentTests {
    @Test
    func aFailingScanRecordsWhatTheCommandReported() throws {
        let fixture = try AgentFixture()
        defer { fixture.cleanUp() }
        try fixture.installCommand("echo 'error: could not read the config' >&2; exit 1")

        let status = try fixture.runAgent()

        #expect(status == 1)
        let summary = try #require(try fixture.store.loadScanSummary())
        #expect(summary.error == "error: could not read the config")
        #expect(summary.applied == 0)
        #expect(summary.returned == 0)
    }

    @Test
    func aFailingScanWithoutAMessageRecordsTheExitCode() throws {
        let fixture = try AgentFixture()
        defer { fixture.cleanUp() }
        try fixture.installCommand("exit 3")

        let status = try fixture.runAgent()

        #expect(status == 1)
        #expect(try fixture.store.loadScanSummary()?.error == "the scan failed (exit code 3)")
    }

    @Test
    func aScanKilledByASignalRecordsTheSignal() throws {
        let fixture = try AgentFixture()
        defer { fixture.cleanUp() }
        try fixture.installCommand("kill -9 $$")

        let status = try fixture.runAgent()

        #expect(status == 1)
        #expect(try fixture.store.loadScanSummary()?.error == "the scan failed (signal 9)")
    }

    @Test
    func aMissingCommandRecordsThatItCouldNotStart() throws {
        let fixture = try AgentFixture()
        defer { fixture.cleanUp() }

        let status = try fixture.runAgent()

        #expect(status == 1)
        let error = try #require(try fixture.store.loadScanSummary()?.error)
        #expect(error.hasPrefix("the embedded CLI could not be started: "))
    }

    @Test
    func aSuccessfulScanKeepsTheSummaryTheCommandLeft() throws {
        let fixture = try AgentFixture()
        defer { fixture.cleanUp() }
        let previous = ScanSummary(date: Date(timeIntervalSince1970: 1_700_000_000), applied: 2, returned: 1)
        try fixture.store.saveScanSummary(previous)
        try fixture.installCommand("echo \"$@\" > \"$VEILED_CONFIG_DIR/arguments\"")

        let status = try fixture.runAgent()

        #expect(status == 0)
        #expect(try fixture.store.loadScanSummary() == previous)
        let arguments = try String(contentsOf: fixture.data.appending(path: "arguments"), encoding: .utf8)
        #expect(arguments == "run\n")
    }
}

/// A folder that holds a copy of the built agent, with the bundled
/// `veiled-cli` program beside it replaced by a shell script.
private struct AgentFixture {
    let root: URL
    let data: URL
    private let agent: URL

    var store: CoreStore { CoreStore(directory: data, home: root.path) }

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "veiled-agent-tests-\(UUID().uuidString)")
        data = root.appending(path: "data")
        let programs = root.appending(path: "programs")
        agent = programs.appending(path: "VeiledAgent")
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: programs, withIntermediateDirectories: true)
        // A copy, not a link: the agent resolves links and would look beside the built one.
        let products = Bundle(for: AgentBundleMarker.self).bundleURL.deletingLastPathComponent()
        try FileManager.default.copyItem(at: products.appending(path: "VeiledAgent"), to: agent)
    }

    func installCommand(_ script: String) throws {
        let command = agent.deletingLastPathComponent().appending(path: "veiled-cli")
        try Data("#!/bin/sh\n\(script)\n".utf8).write(to: command)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: command.path)
    }

    func runAgent() throws -> Int32 {
        let process = Process()
        process.executableURL = agent
        var environment = ProcessInfo.processInfo.environment
        environment["HOME"] = root.path
        environment["CFFIXED_USER_HOME"] = root.path
        environment["VEILED_CONFIG_DIR"] = data.path
        process.environment = environment
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus
    }

    func cleanUp() {
        try? FileManager.default.removeItem(at: root)
    }
}
