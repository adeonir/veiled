import Darwin
import XCTest
import VeiledCore

/// A home folder in the temporary directory with its data directory and one search path,
/// so a model reads and writes nothing of the person running the tests.
struct TemporaryHome {
    let root: URL

    var data: URL { root.appending(path: "data") }
    var scan: URL { root.appending(path: "scan") }
    var config: URL { data.appending(path: "core/config.json") }
    var store: CoreStore { CoreStore(directory: data, home: root.path) }

    init() throws {
        let resolved = try XCTUnwrap(realpath(FileManager.default.temporaryDirectory.path, nil))
        defer { free(resolved) }
        root = URL(fileURLWithPath: String(cString: resolved))
            .appending(path: "veiled-app-tests-\(UUID().uuidString)")
        for folder in [data.appending(path: "core"), scan] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        let settings: [String: Any] = ["config_version": 2, "search_paths": [scan.path], "ignore_paths": [String]()]
        try JSONSerialization.data(withJSONObject: settings).write(to: config)
    }

    /// A project with a `node_modules` folder the scan excludes; returns that folder.
    func project(_ name: String) throws -> String {
        let project = scan.appending(path: name)
        let modules = project.appending(path: "node_modules")
        try FileManager.default.createDirectory(at: modules, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: project.appending(path: "package.json"))
        return modules.path
    }

    func remove(unlocking locked: [String] = []) {
        for path in locked { _ = chflags(path, 0) }
        try? FileManager.default.removeItem(at: root)
    }
}
