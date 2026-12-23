import XCTest
import VeiledCore
@testable import VeiledApp

@MainActor
final class ScanLocationsModelTests: XCTestCase {
    private var directory: URL!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory
            .appending(path: "veiled-locations-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory.path)
        try? FileManager.default.removeItem(at: directory)
    }

    private func makeModel() -> ScanLocationsModel {
        ScanLocationsModel(store: CoreStore(directory: directory, home: directory.path))
    }

    func testAddingAndRemovingASearchPathSavesTheConfig() async {
        let model = makeModel()
        await model.load()
        let before = model.searchPaths

        await model.addSearchPath("/private/tmp/veiled-search")
        XCTAssertEqual(model.searchPaths, before + ["/private/tmp/veiled-search"])

        let reloaded = makeModel()
        await reloaded.load()
        XCTAssertEqual(reloaded.searchPaths, model.searchPaths, "the path is on disk")

        await model.removeSearchPath("/private/tmp/veiled-search")
        XCTAssertEqual(model.searchPaths, before)
    }

    func testAddingAndRemovingAnIgnoredPathSavesTheConfig() async {
        let model = makeModel()
        await model.load()
        let before = model.ignorePaths

        await model.addIgnorePath("/private/tmp/veiled-ignore")
        XCTAssertEqual(model.ignorePaths, before + ["/private/tmp/veiled-ignore"])

        await model.removeIgnorePath("/private/tmp/veiled-ignore")
        XCTAssertEqual(model.ignorePaths, before)
    }

    func testADuplicateOrBlankPathIsNotAdded() async {
        let model = makeModel()
        await model.load()
        await model.addSearchPath("/private/tmp/veiled-search")
        let after = model.searchPaths

        await model.addSearchPath("/private/tmp/veiled-search")
        await model.addSearchPath("   ")

        XCTAssertEqual(model.searchPaths, after)
    }

    func testABackupDiskIsRefusedAsASearchPath() async {
        let model = ScanLocationsModel(
            store: CoreStore(directory: directory, home: directory.path),
            isOnBackupDisk: { $0 == "/Volumes/Backup" }
        )
        await model.load()
        let before = model.searchPaths

        await model.addSearchPath("/Volumes/Backup")
        XCTAssertEqual(model.refusedLocationName, "Backup")
        XCTAssertEqual(model.searchPaths, before)

        model.dismissRefusal()
        XCTAssertNil(model.refusedLocationName)

        await model.addSearchPath("/Volumes/Work")
        XCTAssertNil(model.refusedLocationName)
        XCTAssertEqual(model.searchPaths, before + ["/Volumes/Work"])
    }

    func testAFailedSaveIsReportedAndKeepsThePaths() async throws {
        let model = makeModel()
        await model.load()
        let before = model.searchPaths
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: directory.path)

        await model.addSearchPath("/private/tmp/veiled-search")

        XCTAssertNotNil(model.error, "the failure stays reported after the reload")
        XCTAssertEqual(model.searchPaths, before)
        XCTAssertFalse(model.saving)
    }
}
