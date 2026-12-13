import Foundation
import Testing
@testable import VeiledCore

@Suite struct DiskAccessTests {
    private func makeDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func grantedWhenTheProbeCanBeRead() throws {
        let probe = try makeDirectory()
        #expect(DiskAccess.check(probe: probe) == .granted)
    }

    @Test func reportsMissingPermissionWhenTheProbeIsRefused() throws {
        let probe = try makeDirectory()
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: probe.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: probe.path) }
        #expect(DiskAccess.check(probe: probe) == .missing)
    }

    @Test func doesNotReportMissingPermissionWhenTheProbeDoesNotExist() throws {
        let probe = try makeDirectory().appendingPathComponent("absent")
        #expect(DiskAccess.check(probe: probe) == .granted)
    }
}
