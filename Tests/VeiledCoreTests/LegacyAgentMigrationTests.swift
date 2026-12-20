import Darwin
import Foundation
import Testing
@testable import VeiledCore

private enum RegistrationFailure: LocalizedError {
    case denied

    var errorDescription: String? { "registration denied" }
}

struct LegacyAgentMigrationTests {
    private func makeHome() throws -> URL {
        let home = FileManager.default.temporaryDirectory
            .appending(path: "legacy-agent-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        return home
    }

    private func plantPlist(in home: URL) throws -> URL {
        let plist = LegacyAgentMigration.plistURL(home: home)
        try FileManager.default.createDirectory(
            at: plist.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("<plist version=\"1.0\"><dict><key>Label</key><string>com.veiled.agent</string></dict></plist>".utf8)
            .write(to: plist)
        return plist
    }

    @Test
    func defaultHomePrefersTheEnvironmentHome() {
        #expect(LegacyAgentMigration.defaultHome(environment: ["HOME": "/tmp/example"]) == URL(fileURLWithPath: "/tmp/example"))
    }

    @Test
    func migrationDoesNothingWithoutALegacyPlist() throws {
        let home = try makeHome()
        defer { try? FileManager.default.removeItem(at: home) }
        var calls: [String] = []

        let outcome = LegacyAgentMigration.migrate(
            home: home,
            operations: .init(
                isLoaded: { _ in calls.append("isLoaded"); return true },
                bootout: { _ in calls.append("bootout") },
                register: { calls.append("register") }
            ))

        #expect(!outcome.migrated)
        #expect(!outcome.wasActive)
        #expect(outcome.failure == nil)
        #expect(calls.isEmpty)
    }

    @Test
    func migrationRemovesAnInactiveLegacyPlistWithoutRegistering() throws {
        let home = try makeHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let plist = try plantPlist(in: home)
        var loadedTargets: [String] = []
        var bootedTargets: [String] = []
        var registered = false

        let outcome = LegacyAgentMigration.migrate(
            home: home,
            operations: .init(
                isLoaded: { target in loadedTargets.append(target); return false },
                bootout: { target in bootedTargets.append(target) },
                register: { registered = true }
            ))

        let target = "gui/\(getuid())/com.veiled.agent"
        #expect(outcome.migrated)
        #expect(!outcome.wasActive)
        #expect(outcome.failure == nil)
        #expect(loadedTargets == [target])
        #expect(bootedTargets == [target])
        #expect(!registered)
        #expect(!FileManager.default.fileExists(atPath: plist.path))
    }

    @Test
    func migrationReplacesAnActiveLegacyJobWithTheAgentRegistration() throws {
        let home = try makeHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let plist = try plantPlist(in: home)
        var booted = false
        var registered = 0
        var bootedBeforeRegistering = false
        var plistExistedWhenRegistering: Bool?

        let outcome = LegacyAgentMigration.migrate(
            home: home,
            operations: .init(
                isLoaded: { _ in true },
                bootout: { _ in booted = true },
                register: {
                    registered += 1
                    bootedBeforeRegistering = booted
                    plistExistedWhenRegistering = FileManager.default.fileExists(atPath: plist.path)
                }
            ))

        #expect(outcome.migrated)
        #expect(outcome.wasActive)
        #expect(outcome.failure == nil)
        #expect(registered == 1)
        #expect(bootedBeforeRegistering)
        #expect(plistExistedWhenRegistering == false)
        #expect(!FileManager.default.fileExists(atPath: plist.path))
    }

    @Test
    func migrationReportsARegistrationFailureAfterRemovingTheLegacyPlist() throws {
        let home = try makeHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let plist = try plantPlist(in: home)
        var registered = false

        let outcome = LegacyAgentMigration.migrate(
            home: home,
            operations: .init(
                isLoaded: { _ in true },
                bootout: { _ in },
                register: {
                    registered = true
                    throw RegistrationFailure.denied
                }
            ))

        #expect(outcome.migrated)
        #expect(outcome.wasActive)
        #expect(outcome.failure?.contains("registration denied") == true)
        #expect(registered)
        #expect(!FileManager.default.fileExists(atPath: plist.path))
    }

    @Test
    func migrationIgnoresANonFileAtTheLegacyPlistPath() throws {
        let home = try makeHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let plist = LegacyAgentMigration.plistURL(home: home)
        try FileManager.default.createDirectory(at: plist, withIntermediateDirectories: true)
        var calls: [String] = []

        let outcome = LegacyAgentMigration.migrate(
            home: home,
            operations: .init(
                isLoaded: { _ in calls.append("isLoaded"); return true },
                bootout: { _ in calls.append("bootout") },
                register: { calls.append("register") }
            ))

        #expect(!outcome.migrated)
        #expect(calls.isEmpty)
        #expect(FileManager.default.fileExists(atPath: plist.path))
    }
}
