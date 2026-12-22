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

    @Test func theEnvironmentPinReplacesTheProbe() throws {
        let readable = try makeDirectory()
        let refused = try makeDirectory()
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: refused.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: refused.path) }
        #expect(DiskAccess.check(probe: readable, environment: ["VEILED_DISK_ACCESS": "missing"]) == .missing)
        #expect(DiskAccess.check(probe: refused, environment: ["VEILED_DISK_ACCESS": "granted"]) == .granted)
        #expect(DiskAccess.check(probe: refused, environment: ["VEILED_DISK_ACCESS": "other"]) == .missing)
    }

    @Test func doesNotReportMissingPermissionWhenTheProbeDoesNotExist() throws {
        let probe = try makeDirectory().appendingPathComponent("absent")
        #expect(DiskAccess.check(probe: probe) == .granted)
    }
}
