import Foundation
import Testing
@testable import VeiledCore

struct TimeMachineTests {
    private func makeDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func rawValue(of path: String) -> [UInt8]? {
        let name = "com.apple.metadata:com_apple_backup_excludeItem"
        let size = getxattr(path, name, nil, 0, 0, 0)
        guard size >= 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: size)
        let read = getxattr(path, name, &buffer, size, 0, 0)
        return read >= 0 ? Array(buffer.prefix(read)) : nil
    }

    @Test func excludingWritesTheBackupdPlist() throws {
        let dir = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        try TimeMachine.add(dir.path)

        let value = try #require(rawValue(of: dir.path))
        #expect(value.count == 61)
        #expect(Array(value.prefix(8)) == Array("bplist00".utf8))
        #expect(String(decoding: value, as: UTF8.self).contains("com.apple.backupd"))
        #expect(TimeMachine.isExcluded(dir.path))
    }

    @Test func removingAnAbsentAttributeSucceeds() throws {
        let dir = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        try TimeMachine.remove(dir.path)

        #expect(!TimeMachine.isExcluded(dir.path))
    }

    @Test func removingClearsAnExclusion() throws {
        let dir = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        try TimeMachine.add(dir.path)

        try TimeMachine.remove(dir.path)

        #expect(rawValue(of: dir.path) == nil)
    }

    @Test func removingFromAMissingPathFails() {
        #expect(throws: (any Error).self) {
            try TimeMachine.remove("/nonexistent/\(UUID().uuidString)")
        }
    }

    @Test func batchAddReturnsOneResultPerPathInOrder() throws {
        let dir = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let missing = "/nonexistent/\(UUID().uuidString)"
        let other = dir.appendingPathComponent("b")
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: false)

        let results = TimeMachine.add([dir.path, missing, other.path])

        #expect(results.count == 3)
        #expect(results.map(\.isSuccess) == [true, false, true])
        #expect(TimeMachine.isExcluded(other.path))
    }

    @Test func batchRemoveReturnsOneResultPerPathInOrder() throws {
        let dir = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let missing = "/nonexistent/\(UUID().uuidString)"
        try TimeMachine.add(dir.path)

        let results = TimeMachine.remove([missing, dir.path])

        #expect(results.map(\.isSuccess) == [false, true])
        #expect(!TimeMachine.isExcluded(dir.path))
    }

    @Test func checkingComparesTheFullValue() throws {
        let dir = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let name = "com.apple.metadata:com_apple_backup_excludeItem"
        let other: [UInt8] = [1, 2, 3]
        #expect(setxattr(dir.path, name, other, other.count, 0, 0) == 0)

        #expect(!TimeMachine.isExcluded(dir.path))
        #expect(!TimeMachine.isExcluded("/nonexistent/\(UUID().uuidString)"))
    }
}

private extension Result {
    var isSuccess: Bool {
        if case .success = self { true } else { false }
    }
}
