import Foundation
import Testing

private final class UpdateBundleMarker {}

struct UpdateCommandTests {
    @Test(arguments: [
        ("v0.0.13", "Update available: 0.0.12 → 0.0.13"),
        ("0.0.12", "Already up to date (0.0.12)."),
        ("v0.0.9", "Already up to date (0.0.12)."),
        ("v0.0.12-beta.1", "Already up to date (0.0.12)."),
    ])
    func reportsReleaseWithoutInstalling(tag: String, expected: String) throws {
        let result = try invokeUpdate(body: "{\"tag_name\":\"\(tag)\"}")
        #expect(result.status == 0)
        #expect(result.stdout.contains(expected))
        #expect(result.stderr.isEmpty)
    }

    @Test(arguments: [(200, "{}"), (200, "invalid"), (503, "{}"), (200, "{\"tag_name\":\"bad\"}")])
    func releaseFailuresReportCommandError(status: Int, body: String) throws {
        let result = try invokeUpdate(body: body, status: status)
        #expect(result.status == 1)
        #expect(result.stdout.isEmpty)
        #expect(result.stderr.hasPrefix("error: "))
    }
}

private func invokeUpdate(body: String, status: Int = 200) throws -> (status: Int32, stdout: String, stderr: String) {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let portFile = directory.appending(path: "port")
    let server = Process()
    server.executableURL = URL(filePath: "/usr/bin/python3")
    server.arguments = ["-c", """
    import http.server, os, sys
    class Handler(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            assert self.path == '/repos/adeonir/veiled/releases/latest'
            self.send_response(int(sys.argv[2]))
            self.end_headers()
            self.wfile.write(sys.argv[3].encode())
        def log_message(self, *args): pass
    server = http.server.HTTPServer(('127.0.0.1', 0), Handler)
    with open(sys.argv[1] + '.tmp', 'w') as f: f.write(str(server.server_port))
    os.replace(sys.argv[1] + '.tmp', sys.argv[1])
    server.handle_request()
    """, portFile.path, String(status), body]
    try server.run()
    defer { if server.isRunning { server.terminate() }; server.waitUntilExit() }
    let deadline = Date().addingTimeInterval(10)
    while !FileManager.default.fileExists(atPath: portFile.path), Date() < deadline {
        Thread.sleep(forTimeInterval: 0.01)
    }
    let port = try String(contentsOf: portFile, encoding: .utf8)
    let process = Process()
    let products = Bundle(for: UpdateBundleMarker.self).bundleURL.deletingLastPathComponent()
    process.executableURL = products.appending(path: "veiled")
    let before = try Data(contentsOf: process.executableURL!)
    process.arguments = ["update"]
    process.currentDirectoryURL = directory
    process.environment = [
        "HOME": directory.path,
        "VEILED_CONFIG_DIR": directory.appending(path: "config").path,
        "VEILED_RELEASES_URL": "http://127.0.0.1:\(port)/repos/adeonir/veiled/releases/latest",
    ]
    let stdout = Pipe()
    let stderr = Pipe()
    process.standardOutput = stdout
    process.standardError = stderr
    try process.run()
    let output = stdout.fileHandleForReading.readDataToEndOfFile()
    let errors = stderr.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    #expect(try Data(contentsOf: process.executableURL!) == before)
    #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted() == ["port"])
    return (process.terminationStatus, String(decoding: output, as: UTF8.self), String(decoding: errors, as: UTF8.self))
}
