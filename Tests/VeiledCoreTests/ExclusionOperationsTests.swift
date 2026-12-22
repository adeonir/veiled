import Darwin
import Foundation
import Testing

@testable import VeiledCore

struct ExclusionOperationsTests {
    @Test
    func addRefusesWhatIsNotADirectory() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let file = fixture.root.appending(path: "file").path
        try Data().write(to: URL(fileURLWithPath: file))
        let missing = fixture.root.appending(path: "missing").path

        #expect(throws: ExclusionError.notDirectory(file)) { try fixture.store.addExclusion(file) }
        #expect(throws: ExclusionError.noSuchDirectory(missing)) { try fixture.store.addExclusion(missing) }
    }

    @Test
    func addNamesTheManagedParentThatCoversTheFolder() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let parent = try fixture.folder("parent")
        let child = try fixture.folder("parent/child")

        #expect(try fixture.store.addExclusion(parent).coveringPath == nil)
        #expect(try fixture.store.addExclusion(child).coveringPath == parent)
    }

    @Test
    func aConfigThatCannotBeSavedLeavesTheFolderInTheBackup() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        _ = try fixture.store.addExclusion(fixture.folder("existing"))
        let folder = try fixture.folder("artifact")
        let core = fixture.root.appending(path: "data/core").path
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: core)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: core) }

        #expect(throws: (any Error).self) { try fixture.store.addExclusion(folder) }
        #expect(!TimeMachine.isExcluded(folder))
    }

    @Test
    func removeRefusesAnUnmanagedFolder() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let folder = try fixture.folder("artifact")
        try TimeMachine.add(folder)

        #expect(throws: ExclusionError.notManaged(folder)) { try fixture.store.removeExclusion(folder) }
        #expect(TimeMachine.isExcluded(folder))
    }

    @Test
    func removeUnregistersAFolderWhoseAttributeCannotBeCleared() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let folder = try fixture.folder("artifact")
        _ = try fixture.store.addExclusion(folder)
        try #require(chflags(folder, UInt32(UF_IMMUTABLE)) == 0)
        defer { _ = chflags(folder, 0) }

        let removal = try fixture.store.removeExclusion(folder)

        #expect(removal.attributeFailure?.path == folder)
        #expect(try fixture.store.loadRegistry().paths.isEmpty)
    }

    @Test
    func removeExclusionsTouchesOnlyTheConfirmedFoldersAndReportsFailures() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let folders = try ["kept", "returned", "gone", "unconfirmed"].map(fixture.folder)
        for folder in folders { _ = try fixture.store.addExclusion(folder) }
        try FileManager.default.removeItem(atPath: folders[2])
        try #require(chflags(folders[0], UInt32(UF_IMMUTABLE)) == 0)
        defer { _ = chflags(folders[0], 0) }

        let reset = try fixture.store.removeExclusions(Array(folders.prefix(3)))

        #expect(reset.removed == [folders[1], folders[2]])
        #expect(reset.failures.map(\.path) == [folders[0]])
        #expect(try fixture.store.loadRegistry().paths == [folders[0], folders[3]])
        #expect(try fixture.store.loadConfig().extraExclusions == [folders[0], folders[3]])
        #expect(TimeMachine.isExcluded(folders[3]))
    }
}

private struct Fixture {
    let root: URL
    var store: CoreStore { CoreStore(directory: root.appending(path: "data"), home: root.path) }

    init() throws {
        let resolved = try #require(realpath(FileManager.default.temporaryDirectory.path, nil))
        defer { free(resolved) }
        root = URL(fileURLWithPath: String(cString: resolved)).appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    func cleanUp() {
        try? FileManager.default.removeItem(at: root)
    }

    func folder(_ name: String) throws -> String {
        let url = root.appending(path: name)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url.path
    }
}
