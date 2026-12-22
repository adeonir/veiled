import Foundation
import Testing
@testable import VeiledCore

private struct Fixture {
    let root: URL
    let scan: String
    let store: CoreStore

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let data = root.appendingPathComponent("data")
        let scanURL = root.appendingPathComponent("scan")
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: scanURL, withIntermediateDirectories: true)
        scan = scanURL.resolvingSymlinksInPath().path
        store = CoreStore(directory: data, home: root.path)
        try Data("search_paths = [\"\(scan)\"]\n".utf8).write(to: data.appendingPathComponent("config.toml"))
    }

    func folder(_ name: String) throws -> String {
        let path = "\(scan)/\(name)"
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
        return path
    }

    func register(_ paths: [String]) throws {
        try store.updateRegistry { $0.paths = paths }
    }

    func registered() throws -> [String] {
        try store.loadRegistry().paths
    }
}

/// The scan with a selection: skipped changes keep their attribute, registry
/// entry, and config untouched, and the progress counts the changes processed.
@Suite struct ScanRunnerTests {
    /// The three kinds of change: a new exclusion, a lost attribute, and an
    /// unconfirmed entry that would return to the backup.
    private func seeded() throws -> (Fixture, new: String, lost: String, returning: String) {
        let fixture = try Fixture()
        let new = try fixture.folder(".venv")
        let lost = try fixture.folder("lost")
        let returning = try fixture.folder("tmp")
        try TimeMachine.add(returning)
        try fixture.register([lost, returning])
        return (fixture, new, lost, returning)
    }

    @Test func applyingWithoutASkipChangesEverything() throws {
        let (fixture, new, lost, returning) = try seeded()
        defer { try? FileManager.default.removeItem(at: fixture.root) }

        let applied = try ScanRunner.apply(store: fixture.store)

        #expect(applied.excluded == [new])
        #expect(applied.reapplied == [lost])
        #expect(applied.returned == [returning])
        #expect(TimeMachine.isExcluded(new))
        #expect(TimeMachine.isExcluded(lost))
        #expect(!TimeMachine.isExcluded(returning))
    }

    // The summary lists the new and reapplied folders as excluded from the backup
    // and the returned folder as included, each with its measured size.
    @Test func summaryOfAnAppliedScanListsTheFoldersWithTheirSizes() throws {
        let (fixture, new, lost, returning) = try seeded()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        try Data(count: 300).write(to: URL(fileURLWithPath: "\(new)/file"))
        try Data(count: 200).write(to: URL(fileURLWithPath: "\(lost)/file"))
        try Data(count: 100).write(to: URL(fileURLWithPath: "\(returning)/file"))

        let applied = try ScanRunner.apply(store: fixture.store)
        let summary = ScanSummary(date: .now, applied: applied)

        #expect(summary.excludedFromBackup == [.init(path: new, bytes: 300), .init(path: lost, bytes: 200)])
        #expect(summary.includedInBackup == [.init(path: returning, bytes: 100)])
    }

    @Test func skippedChangesLeaveAttributeRegistryAndConfigUntouched() throws {
        let (fixture, new, lost, returning) = try seeded()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let config = try fixture.store.loadConfig()

        let applied = try ScanRunner.apply(store: fixture.store, skipping: [new, lost, returning])

        #expect(applied.excluded.isEmpty)
        #expect(applied.reapplied.isEmpty)
        #expect(applied.returned.isEmpty)
        #expect(!TimeMachine.isExcluded(new))
        #expect(!TimeMachine.isExcluded(lost))
        #expect(TimeMachine.isExcluded(returning))
        #expect(try fixture.registered() == [lost, returning])
        #expect(try fixture.store.loadConfig() == config)
    }

    @Test func skippingOneChangeStillAppliesTheOthers() throws {
        let (fixture, new, lost, returning) = try seeded()
        defer { try? FileManager.default.removeItem(at: fixture.root) }

        let applied = try ScanRunner.apply(store: fixture.store, skipping: [lost])

        #expect(applied.excluded == [new])
        #expect(applied.reapplied.isEmpty)
        #expect(applied.returned == [returning])
        #expect(TimeMachine.isExcluded(new))
        #expect(!TimeMachine.isExcluded(lost))
        #expect(try fixture.registered() == [lost, new])
    }

    @Test func progressCountsEveryProcessedChange() throws {
        let (fixture, _, _, _) = try seeded()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        var counts: [Int] = []

        _ = try ScanRunner.apply(store: fixture.store, progress: { counts.append($0) })

        #expect(counts == [1, 2, 3])
    }

    @Test func aFailedChangeIsReportedWithItsFolderAndReason() throws {
        let fixture = try Fixture()
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: "\(fixture.scan)/locked")
            try? FileManager.default.removeItem(at: fixture.root)
        }
        let locked = try fixture.folder("locked")
        try fixture.register([locked])
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: locked)

        let applied = try ScanRunner.apply(store: fixture.store)

        #expect(applied.failures.map(\.path) == [locked])
        #expect(applied.failures.first?.reason.isEmpty == false)
        let summary = ScanSummary(date: .now, applied: applied)
        #expect(summary.failures == applied.failures)
        #expect(summary.error == applied.failures.first?.message)
        #expect(applied.reapplied.isEmpty)
    }

    /// A registered folder under the scan that was then replaced by a link to a folder outside it.
    private func replacedByALink() throws -> (Fixture, link: String, target: String) {
        let fixture = try Fixture()
        let link = "\(fixture.scan)/node_modules"
        let target = fixture.root.appendingPathComponent("outside").path
        try FileManager.default.createDirectory(atPath: target, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: target)
        try fixture.register([link])
        return (fixture, link, try #require(CoreStore.canonicalPath(target)))
    }

    @Test func aRegisteredFolderReplacedByALinkIsDroppedAndItsTargetStaysInTheBackup() throws {
        let (fixture, _, target) = try replacedByALink()
        defer { try? FileManager.default.removeItem(at: fixture.root) }

        let preview = try ScanRunner.preview(store: fixture.store)
        let applied = try ScanRunner.apply(store: fixture.store)

        #expect(preview.isEmpty)
        #expect(applied.excluded.isEmpty)
        #expect(applied.reapplied.isEmpty)
        #expect(!TimeMachine.isExcluded(target))
        #expect(try fixture.registered().isEmpty)
    }

    @Test func anExtraExclusionReplacedByALinkDoesNotExcludeItsTarget() throws {
        let (fixture, link, target) = try replacedByALink()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        try fixture.store.updateExclusions { config, _ in config.extraExclusions = [link] }

        let preview = try ScanRunner.preview(store: fixture.store)
        let applied = try ScanRunner.apply(store: fixture.store)

        #expect(preview.isEmpty)
        #expect(applied.excluded.isEmpty)
        #expect(!TimeMachine.isExcluded(target))
        #expect(try fixture.registered().isEmpty)
    }

    @Test func aTrailingSlashDoesNotMakeALinkCountAsAFolder() throws {
        let (fixture, link, target) = try replacedByALink()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        try fixture.register([link + "/"])
        try fixture.store.updateExclusions { config, _ in config.extraExclusions = [link + "/"] }

        let applied = try ScanRunner.apply(store: fixture.store)

        #expect(applied.excluded.isEmpty)
        #expect(applied.reapplied.isEmpty)
        #expect(!TimeMachine.isExcluded(target))
        #expect(try fixture.registered().isEmpty)
    }

    @Test func aDroppedLinkWhoseTargetIsExcludedWarnsWithTheTarget() throws {
        let (fixture, _, target) = try replacedByALink()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        try TimeMachine.add(target)
        var warnings: [String] = []

        _ = try ScanRunner.apply(store: fixture.store, warn: { warnings.append($0) })

        #expect(warnings.count == 1)
        #expect(warnings.first?.contains(target) == true)
        #expect(TimeMachine.isExcluded(target))
    }

    @Test func theExcludedTargetOfADroppedLinkStaysListedAcrossScans() throws {
        let (fixture, _, target) = try replacedByALink()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        try TimeMachine.add(target)

        _ = try ScanRunner.apply(store: fixture.store)
        _ = try ScanRunner.apply(store: fixture.store)

        #expect(try fixture.store.loadRegistry().linkedTargets == [target])
    }

    @Test func includingALinkedTargetReturnsItToTheBackup() throws {
        let (fixture, _, target) = try replacedByALink()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        try TimeMachine.add(target)
        _ = try ScanRunner.finishWithoutChanges(store: fixture.store)

        try fixture.store.includeLinkedTarget(target)

        #expect(!TimeMachine.isExcluded(target))
        #expect(try fixture.store.loadRegistry().linkedTargets.isEmpty)
    }

    @Test func aLinkedTargetThatCannotBeIncludedStaysListed() throws {
        let (fixture, _, target) = try replacedByALink()
        defer {
            _ = chflags(target, 0)
            try? FileManager.default.removeItem(at: fixture.root)
        }
        try TimeMachine.add(target)
        _ = try ScanRunner.finishWithoutChanges(store: fixture.store)
        #expect(chflags(target, UInt32(UF_IMMUTABLE)) == 0)

        #expect(throws: ExclusionError.self) { try fixture.store.includeLinkedTarget(target) }

        #expect(TimeMachine.isExcluded(target))
        #expect(try fixture.store.loadRegistry().pendingLinkedTargets == [target])
    }

    @Test func aLinkedTargetWithAnUnreadableAttributeIsListed() throws {
        let (fixture, _, target) = try replacedByALink()
        defer {
            _ = chmod(target, 0o700)
            try? FileManager.default.removeItem(at: fixture.root)
        }
        try TimeMachine.add(target)
        #expect(chmod(target, 0) == 0)

        _ = try ScanRunner.finishWithoutChanges(store: fixture.store)

        #expect(try fixture.store.loadRegistry().linkedTargets == [target])
    }

    @Test func aLinkedTargetIncludedOutsideVeiledIsNoLongerPending() throws {
        let (fixture, _, target) = try replacedByALink()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        try TimeMachine.add(target)
        _ = try ScanRunner.finishWithoutChanges(store: fixture.store)

        try TimeMachine.remove(target)

        #expect(try fixture.store.loadRegistry().pendingLinkedTargets.isEmpty)
    }

    @Test func finishingWithoutChangesExcludesNoFolder() throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let appeared = try fixture.folder(".venv")

        _ = try ScanRunner.finishWithoutChanges(store: fixture.store)

        #expect(!TimeMachine.isExcluded(appeared))
        #expect(try fixture.registered().isEmpty)
    }
}
