import Foundation
import Testing
@testable import VeiledCore

private struct RecoveryFixture {
    let root: URL
    let directory: URL
    let store: CoreStore

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        directory = root.appendingPathComponent("data")
        try FileManager.default.createDirectory(at: directory.appendingPathComponent("core"), withIntermediateDirectories: true)
        store = CoreStore(directory: directory, home: root.path)
    }

    func folder(_ name: String, excluded: Bool) throws -> String {
        let url = root.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        if excluded { try TimeMachine.add(url.path) }
        return url.path
    }

    func corrupt(_ text: String) throws {
        try text.write(to: directory.appendingPathComponent("core/registry.json"), atomically: true, encoding: .utf8)
    }

    var quarantined: [URL] {
        let folder = directory.appendingPathComponent("diagnostics")
        return (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
    }
}

@Suite struct CorruptRegistryTests {
    @Test func corruptFileIsCopiedUnchangedToDiagnostics() throws {
        let f = try RecoveryFixture()
        defer { try? FileManager.default.removeItem(at: f.root) }
        let text = #"{"paths": ["/a", "/b""#
        try f.corrupt(text)

        _ = try f.store.loadRegistry()

        let copy = try #require(f.quarantined.first)
        #expect(f.quarantined.count == 1)
        #expect(try String(contentsOf: copy, encoding: .utf8) == text)
    }

    @Test func registryRebuildsFromTheXattrsOfRegisteredPaths() throws {
        let f = try RecoveryFixture()
        defer { try? FileManager.default.removeItem(at: f.root) }
        let kept = try f.folder("kept", excluded: true)
        let lost = try f.folder("lost", excluded: false)
        try f.corrupt(#"{"paths": ["\#(kept)", "\#(lost)", "/missing"], "saved_bytes": 12"#)

        let registry = try f.store.loadRegistry()

        #expect(registry.paths == [kept])
        #expect(try f.store.loadRegistry().paths == [kept])
        #expect(f.quarantined.count == 1)
    }

    @Test func invalidSavedSpaceMeasurementCorruptsTheRegistry() throws {
        let f = try RecoveryFixture()
        defer { try? FileManager.default.removeItem(at: f.root) }
        let kept = try f.folder("kept", excluded: true)
        try f.corrupt(#"{"paths": ["\#(kept)"], "saved_bytes_measured_at": -1}"#)

        let registry = try f.store.loadRegistry()

        #expect(registry.paths == [kept])
        #expect(registry.savedBytesMeasuredAt == nil)
        #expect(f.quarantined.count == 1)
    }

    @Test func newExclusionsApplyOnlyAfterReconciliation() throws {
        let f = try RecoveryFixture()
        defer { try? FileManager.default.removeItem(at: f.root) }
        let old = try f.folder("old", excluded: true)
        let stale = try f.folder("stale", excluded: false)
        let new = try f.folder("new", excluded: false)
        try f.corrupt(#"{"paths": ["\#(old)", "\#(stale)"] oops"#)

        let results = try f.store.exclude([new])

        #expect(results.count == 1)
        #expect(TimeMachine.isExcluded(new))
        #expect(try f.store.loadRegistry().paths == [old, new])
        #expect(f.quarantined.count == 1)
    }

    @Test func failedReconciliationAppliesNoNewExclusion() throws {
        let f = try RecoveryFixture()
        defer { try? FileManager.default.removeItem(at: f.root) }
        let new = try f.folder("new", excluded: false)
        try f.corrupt("not json")
        try "blocker".write(to: f.directory.appendingPathComponent("diagnostics"), atomically: true, encoding: .utf8)

        #expect(throws: (any Error).self) { try f.store.exclude([new]) }
        #expect(!TimeMachine.isExcluded(new))
    }

    @Test func rebuildUsesTheLegacyRegistryWhenTheCoreFileHoldsNoPaths() throws {
        let f = try RecoveryFixture()
        defer { try? FileManager.default.removeItem(at: f.root) }
        let kept = try f.folder("kept", excluded: true)
        try #"{"paths": ["\#(kept)"]}"#.write(to: f.directory.appendingPathComponent("registry.json"), atomically: true, encoding: .utf8)
        try f.corrupt("\u{0}\u{0}")

        #expect(try f.store.loadRegistry().paths == [kept])
    }
}
