import XCTest
@testable import VeiledCore

final class AgentServiceTests: XCTestCase {
    func testBundleRootFollowsASymlinkToTheOwningBundle() throws {
        let home = FileManager.default.temporaryDirectory
            .appending(path: "agent-service-tests-\(UUID().uuidString)")
        let bundle = home.appending(path: "Veiled.app/Contents/MacOS")
        try FileManager.default.createDirectory(at: bundle, withIntermediateDirectories: true)
        let program = bundle.appending(path: "veiled")
        try Data("#!/bin/sh\n".utf8).write(to: program)
        let link = home.appending(path: "bin")
        try FileManager.default.createDirectory(at: link, withIntermediateDirectories: true)
        let linkTarget = link.appending(path: "veiled")
        try FileManager.default.createSymbolicLink(at: linkTarget, withDestinationURL: program)
        defer { try? FileManager.default.removeItem(at: home) }

        let root = AgentService.bundleRoot(ofExecutable: linkTarget)
        XCTAssertEqual(root?.standardizedFileURL.path, home.appending(path: "Veiled.app").standardizedFileURL.path)
    }

    func testBundleRootFindsTheBundleBehindARealExecutablePath() throws {
        let home = FileManager.default.temporaryDirectory
            .appending(path: "agent-service-tests-\(UUID().uuidString)")
        let bundle = home.appending(path: "Veiled.app/Contents/MacOS")
        try FileManager.default.createDirectory(at: bundle, withIntermediateDirectories: true)
        let program = bundle.appending(path: "veiled")
        try Data("#!/bin/sh\n".utf8).write(to: program)
        defer { try? FileManager.default.removeItem(at: home) }

        let root = AgentService.bundleRoot(ofExecutable: program)
        XCTAssertEqual(root?.standardizedFileURL.path, home.appending(path: "Veiled.app").standardizedFileURL.path)
    }

    func testBundleRootIgnoresAContentsFolderAboveTheBundle() throws {
        let home = FileManager.default.temporaryDirectory
            .appending(path: "agent-service-tests-\(UUID().uuidString)")
        let bundle = home.appending(path: "Contents/Veiled.app")
        let programs = bundle.appending(path: "Contents/MacOS")
        try FileManager.default.createDirectory(at: programs, withIntermediateDirectories: true)
        let program = programs.appending(path: "veiled-cli")
        try Data("#!/bin/sh\n".utf8).write(to: program)
        defer { try? FileManager.default.removeItem(at: home) }

        let root = AgentService.bundleRoot(ofExecutable: program)
        XCTAssertEqual(root?.standardizedFileURL.path, bundle.standardizedFileURL.path)
    }

    func testBundleRootReturnsNilWithoutABundle() throws {
        let home = FileManager.default.temporaryDirectory
            .appending(path: "agent-service-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        let program = home.appending(path: "veiled")
        try Data("#!/bin/sh\n".utf8).write(to: program)
        defer { try? FileManager.default.removeItem(at: home) }

        XCTAssertNil(AgentService.bundleRoot(ofExecutable: program))
    }
}
