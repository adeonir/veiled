import Foundation
import Testing

private final class UpdateBundleMarker {}

struct UpdateCommandTests {
    @Test
    func updateChecksImmediatelyAndInstallsThroughSparkle() throws {
        let bundle = try makeBundle()
        let result = try invokeUpdate(bundle: bundle, status: 0)

        #expect(result.status == 0)
        #expect(result.stdout.contains("Update installed."))
        #expect(result.stderr.isEmpty)
        #expect(result.arguments == [
            bundle.app.resolvingSymlinksInPath().path,
            "--check-immediately",
            "--user-agent-name",
            "veiled",
        ])
    }

    @Test
    func updateReportsUpToDateWhenSparkleFindsNoUpdate() throws {
        let bundle = try makeBundle()
        let result = try invokeUpdate(bundle: bundle, status: 4)

        #expect(result.status == 0)
        #expect(result.stdout.contains("Already up to date (0.0.12)."))
        #expect(result.stderr.isEmpty)
    }

    @Test
    func updatePassesVerboseToSparkle() throws {
        let bundle = try makeBundle()
        let result = try invokeUpdate(bundle: bundle, arguments: ["update", "--verbose"], status: 0)

        #expect(result.status == 0)
        #expect(result.arguments == [
            bundle.app.resolvingSymlinksInPath().path,
            "--check-immediately",
            "--user-agent-name",
            "veiled",
            "--verbose",
        ])
    }

    @Test
    func updateMapsSparkleFailuresToCommandError() throws {
        for status: Int32 in [1, 2, 3, 5, 6, 8] {
            let bundle = try makeBundle()
            let result = try invokeUpdate(bundle: bundle, status: status)

            #expect(result.status == 1)
            #expect(result.stdout.isEmpty)
            #expect(result.stderr.hasPrefix("error: "))
        }
    }

    @Test
    func updateReportsTheSparkleDiagnosticOnFailure() throws {
        let bundle = try makeBundle()
        let result = try invokeUpdate(bundle: bundle, status: 8, stderr: "cannot replace the app")

        #expect(result.status == 1)
        #expect(result.stdout.isEmpty)
        #expect(result.stderr.hasPrefix("error: "))
        #expect(result.stderr.contains("cannot replace the app"))
    }

    @Test
    func updateWithoutTheSparkleHelperReportsCommandError() throws {
        let bundle = try makeBundle(includeSparkle: false)
        let result = try invokeUpdate(bundle: bundle, status: 0)

        #expect(result.status == 1)
        #expect(result.stdout.isEmpty)
        #expect(result.stderr.hasPrefix("error: "))
    }

    @Test
    func updateThroughASymlinkedCommandUpdatesTheBundleItPointsTo() throws {
        let bundle = try makeBundle()
        let linkDirectory = bundle.root.appending(path: "bin")
        try FileManager.default.createDirectory(at: linkDirectory, withIntermediateDirectories: true)
        let link = linkDirectory.appending(path: "veiled")
        try FileManager.default.createSymbolicLink(
            at: link,
            withDestinationURL: bundle.app.appending(path: "Contents/MacOS/veiled-cli")
        )

        let result = try invokeUpdate(bundle: bundle, executable: link, status: 0)

        #expect(result.status == 0)
        #expect(result.arguments.first == bundle.app.resolvingSymlinksInPath().path)
    }
}

private struct FakeBundle {
    let root: URL
    let app: URL
}

private func makeBundle(includeSparkle: Bool = true) throws -> FakeBundle {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let app = root.appending(path: "Veiled.app")
    let binaries = app.appending(path: "Contents/MacOS")
    try FileManager.default.createDirectory(at: binaries, withIntermediateDirectories: true)
    try FileManager.default.copyItem(
        at: Bundle(for: UpdateBundleMarker.self).bundleURL.deletingLastPathComponent().appending(path: "veiled"),
        to: binaries.appending(path: "veiled-cli")
    )
    if includeSparkle {
        let sparkle = binaries.appending(path: "sparkle")
        let script = """
        #!/bin/sh
        : > "$VEILED_TEST_ARGS"
        for argument in "$@"; do
            printf '%s\\n' "$argument" >> "$VEILED_TEST_ARGS"
        done
        if [ -n "${VEILED_TEST_STDERR:-}" ]; then
            printf '%s\\n' "$VEILED_TEST_STDERR" >&2
        fi
        exit "${VEILED_TEST_STATUS:-0}"
        """
        try Data(script.utf8).write(to: sparkle)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: sparkle.path)
    }
    return FakeBundle(root: root, app: app)
}

private func invokeUpdate(
    bundle: FakeBundle,
    executable: URL? = nil,
    arguments: [String] = ["update"],
    status: Int32 = 0,
    stderr: String = ""
) throws -> (status: Int32, stdout: String, stderr: String, arguments: [String]) {
    defer { try? FileManager.default.removeItem(at: bundle.root) }
    let argsFile = bundle.root.appending(path: "args")
    let process = Process()
    process.executableURL = executable ?? bundle.app.appending(path: "Contents/MacOS/veiled-cli")
    process.arguments = arguments
    process.currentDirectoryURL = bundle.root
    process.environment = [
        "HOME": bundle.root.path,
        "VEILED_CONFIG_DIR": bundle.root.appending(path: "config").path,
        "VEILED_TEST_ARGS": argsFile.path,
        "VEILED_TEST_STATUS": String(status),
        "VEILED_TEST_STDERR": stderr,
    ]
    let stdout = Pipe()
    let stderrPipe = Pipe()
    process.standardOutput = stdout
    process.standardError = stderrPipe
    try process.run()
    let output = stdout.fileHandleForReading.readDataToEndOfFile()
    let errors = stderrPipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    let recorded = (try? String(contentsOf: argsFile, encoding: .utf8)) ?? ""
    let recordedArguments = recorded.split(separator: "\n").map(String.init)
    return (
        process.terminationStatus,
        String(decoding: output, as: UTF8.self),
        String(decoding: errors, as: UTF8.self),
        recordedArguments
    )
}
