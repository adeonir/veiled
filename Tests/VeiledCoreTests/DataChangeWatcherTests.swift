import Foundation
import Testing
@testable import VeiledCore

@Suite struct DataChangeWatcherTests {
    @Test func reportsAChangeInsideTheWatchedFolder() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let (changes, continuation) = AsyncStream.makeStream(of: Void.self)
        let watcher = DataChangeWatcher(paths: [folder]) { continuation.yield() }
        watcher.start()
        defer { watcher.stop() }

        // The atomic write the core makes: a temporary file renamed over the target.
        try Data("{}".utf8).write(to: folder.appendingPathComponent("registry.json"), options: .atomic)

        let detected = await withTaskGroup(of: Bool.self) { group in
            group.addTask {
                for await _ in changes { return true }
                return false
            }
            group.addTask {
                try? await Task.sleep(for: .seconds(5))
                return false
            }
            let detected = await group.next() ?? false
            group.cancelAll()
            return detected
        }
        #expect(detected)
    }
}
