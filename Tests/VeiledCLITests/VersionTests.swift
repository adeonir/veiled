import Foundation
import Testing

private final class VersionBundleMarker {}

struct VersionTests {
    @Test
    func reportsTheVersionOfTheBundleThatOwnsTheCommand() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let app = directory.appending(path: "Veiled.app")
        let executables = app.appending(path: "Contents/MacOS")
        let linkDirectory = directory.appending(path: "bin")
        try FileManager.default.createDirectory(at: executables, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: linkDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let installed = executables.appending(path: "veiled-cli")
        let product = Bundle(for: VersionBundleMarker.self).bundleURL
            .deletingLastPathComponent().appending(path: "veiled")
        try FileManager.default.copyItem(at: product, to: installed)
        try """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict>
        <key>CFBundleIdentifier</key><string>com.veiled.app</string>
        <key>CFBundleShortVersionString</key><string>2.3.4</string>
        </dict></plist>
        """.write(to: app.appending(path: "Contents/Info.plist"), atomically: true, encoding: .utf8)
        let link = linkDirectory.appending(path: "veiled")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: installed)

        for executable in [installed, link] {
            let result = try invokeVersion(of: executable)
            #expect(result.status == 0)
            #expect(result.stderr.isEmpty)
            #expect(result.stdout == "veiled 2.3.4\n")
        }
    }
}

private func invokeVersion(of executable: URL) throws -> (status: Int32, stdout: String, stderr: String) {
    let process = Process()
    process.executableURL = executable
    process.arguments = ["--version"]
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
