import Foundation
import Testing
@testable import VeiledCore

@Suite struct DiskSizeTests {
    @Test(arguments: [
        (UInt64(0), "0 B"),
        (1023, "1023 B"),
        (1024, "1 KB"),
        (1536, "1.5 KB"),
        (2048, "2 KB"),
        (524_288, "512 KB"),
        (1_048_576, "1 MB"),
        (1_572_864, "1.5 MB"),
        (1_073_741_824, "1 GB"),
        (UInt64.max, "17179869184 GB"),
    ])
    func formatsSize(bytes: UInt64, expected: String) {
        #expect(DiskSize.format(bytes) == expected)
    }

    private func makeTree() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("sub"), withIntermediateDirectories: true)
        try Data(count: 100).write(to: root.appendingPathComponent("a"))
        try Data(count: 50).write(to: root.appendingPathComponent("sub/b"))
        return root
    }

    @Test func sumsFilesRecursively() throws {
        let root = try makeTree()
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(DiskSize.directorySize(at: root.path) == 150)
    }

    @Test func skipsSymlinks() throws {
        let root = try makeTree()
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createSymbolicLink(
            atPath: root.appendingPathComponent("link").path, withDestinationPath: root.path)
        #expect(DiskSize.directorySize(at: root.path) == 150)
    }

    @Test func missingPathIsZero() {
        #expect(DiskSize.directorySize(at: "/nonexistent-veiled-path") == 0)
    }

    @Test func countsANestedFolderOnce() throws {
        let root = try makeTree()
        defer { try? FileManager.default.removeItem(at: root) }
        let nested = root.appendingPathComponent("sub").path
        #expect(DiskSize.totalSize(of: [nested, root.path]) == 150)
    }

    @Test func countsFoldersThatOnlyShareANamePrefix() {
        let sizes: [String: UInt64] = ["/a/data": 1, "/a/data-old": 2, "/a/data/x/y": 4]
        #expect(DiskSize.sum(of: Array(sizes.keys), in: sizes) == 3)
    }

    @Test func totalsPathsInParallel() throws {
        let one = try makeTree()
        let two = try makeTree()
        defer { try? FileManager.default.removeItem(at: one); try? FileManager.default.removeItem(at: two) }
        #expect(DiskSize.totalSize(of: [one.path, two.path, "/nonexistent-veiled-path"]) == 300)
    }
}
