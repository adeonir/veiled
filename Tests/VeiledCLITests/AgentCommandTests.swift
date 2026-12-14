import Foundation
import Testing

private final class AgentBundleMarker {}

struct AgentCommandTests {
    @Test(arguments: [false, true])
    func startInstallsDailyAgentAndScansOnlyAnEmptyRegistry(hasEntries: Bool) throws {
        let fixture = try AgentFixture()
        if hasEntries {
            try Data(#"{"paths":["/temporary/registered"]}"#.utf8).write(to: fixture.config.appending(path: "core/registry.json"))
        }
        let result = try fixture.invoke("start")
        #expect(result.status == 0)
        #expect(result.stderr.isEmpty)
        let data = try Data(contentsOf: fixture.plist)
        let properties = try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        #expect(properties["Label"] as? String == "com.veiled.agent")
        #expect(properties["ProgramArguments"] as? [String] == [fixture.binary.path, "run"])
        #expect(properties["StartCalendarInterval"] as? [String: Int] == ["Hour": 3, "Minute": 0])
        #expect(properties["RunAtLoad"] as? Bool == false)
        #expect(properties["StandardOutPath"] as? String == fixture.config.appending(path: "stdout.log").path)
        let calls = try fixture.calls()
        #expect(calls.contains("bootstrap gui/"))
        #expect(calls.contains(fixture.plist.path))
        #expect(calls.contains("kickstart gui/") == !hasEntries)
        let again = try fixture.invoke("start")
        #expect(again.status == 0)
        #expect(try fixture.calls() == calls)
    }

    @Test
    func stopDeactivatesAndRemovesTheAgent() throws {
        let fixture = try AgentFixture()
        _ = try fixture.invoke("start")
        let result = try fixture.invoke("stop")
        #expect(result.status == 0)
        #expect(result.stderr.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: fixture.plist.path))
        #expect(try fixture.calls().contains("bootout gui/"))
        #expect(try fixture.invoke("stop").status == 0)
    }
    @Test(arguments: ["bootstrap", "kickstart"])
    func startReportsLaunchctlFailures(operation: String) throws {
        let fixture = try AgentFixture()
        try fixture.stub("""
        [ "$1" != \"\(operation)\" ] || { echo refused >&2; exit 1; }
        """)
        let result = try fixture.invoke("start")
        #expect(result.status == 1)
        #expect(result.stderr.contains("error: launchctl \(operation) failed: refused"))
        #expect(FileManager.default.fileExists(atPath: fixture.plist.path) == (operation == "kickstart"))
    }

    @Test(arguments: ["missing", "retry", "failure"])
    func stopHandlesMissingServicesAndRetriesFailedBootout(mode: String) throws {
        let fixture = try AgentFixture()
        _ = try fixture.invoke("start")
        try fixture.stub("""
        if [ "$1" = bootout ]; then
            if [ "\(mode)" = missing ]; then echo 'Could not find service' >&2; exit 1; fi
            if [ "\(mode)" = retry ] && [ -f "$HOME/killed" ]; then exit 0; fi
            echo refused >&2
            exit 1
        fi
        if [ "$1" = kill ]; then echo killed > "$HOME/killed"; fi
        """)
        let result = try fixture.invoke("stop")
        #expect(result.status == (mode == "failure" ? 1 : 0))
        #expect(FileManager.default.fileExists(atPath: fixture.plist.path) == (mode == "failure"))
        if mode == "failure" { #expect(result.stderr.contains("error:")) }
        if mode == "retry" { #expect(try fixture.calls().contains("kill SIGTERM gui/")) }
    }

    @Test
    func startRecordsTheRunningBinaryWhenInvokedFromThePath() throws {
        let fixture = try AgentFixture()
        let directory = fixture.home.appending(path: "bin")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let binary = directory.appending(path: "veiled")
        try FileManager.default.copyItem(at: fixture.binary, to: binary)

        let result = try fixture.invokeFromPath("start", directory: directory)

        #expect(result.status == 0)
        #expect(result.stderr.isEmpty)
        let data = try Data(contentsOf: fixture.plist)
        let properties = try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        #expect(properties["ProgramArguments"] as? [String] == [binary.resolvingSymlinksInPath().path, "run"])
    }
}

private struct AgentFixture {
    let home: URL
    let config: URL
    let binary: URL
    var plist: URL { home.appending(path: "Library/LaunchAgents/com.veiled.agent.plist") }

    init() throws {
        home = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + " & agent")
        config = home.appending(path: ".config/veiled")
        binary = Bundle(for: AgentBundleMarker.self).bundleURL.deletingLastPathComponent().appending(path: "veiled")
        try FileManager.default.createDirectory(at: config.appending(path: "core"), withIntermediateDirectories: true)
        try stub("")
        try Data(#"{"search_paths":[],"ignore_paths":[],"extra_exclusions":[]}"#.utf8).write(to: config.appending(path: "core/config.json"))
    }

    func stub(_ behavior: String) throws {
        let script = """
        #!/bin/sh
        echo "$@" >> "$HOME/launchctl.calls"
        \(behavior)
        exit 0

        """
        let command = home.appending(path: "launchctl")
        try Data(script.utf8).write(to: command)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: command.path)
    }

    func calls() throws -> String {
        try String(contentsOf: home.appending(path: "launchctl.calls"), encoding: .utf8)
    }

    /// Runs the binary through `PATH`, so `argv[0]` is the bare command name as a shell passes it.
    func invokeFromPath(_ command: String, directory: URL) throws -> (status: Int32, stdout: String, stderr: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["veiled", command]
        process.environment = [
            "HOME": home.path,
            "VEILED_CONFIG_DIR": config.path,
            "PATH": "\(directory.path):\(home.path)",
        ]
        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        try process.run()
        let stdout = output.fileHandleForReading.readDataToEndOfFile()
        let stderr = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: stdout, as: UTF8.self), String(decoding: stderr, as: UTF8.self))
    }

    func invoke(_ command: String) throws -> (status: Int32, stdout: String, stderr: String) {
        let process = Process()
        process.executableURL = binary
        process.arguments = [command]
        process.environment = ["HOME": home.path, "VEILED_CONFIG_DIR": config.path, "PATH": home.path]
        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        try process.run()
        let stdout = output.fileHandleForReading.readDataToEndOfFile()
        let stderr = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: stdout, as: UTF8.self), String(decoding: stderr, as: UTF8.self))
    }
}
