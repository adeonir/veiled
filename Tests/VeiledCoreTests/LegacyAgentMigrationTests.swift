import Darwin
import Foundation
import Testing
@testable import VeiledCore

private enum RegistrationFailure: LocalizedError {
    case denied

    var errorDescription: String? { "registration denied" }
}

private enum RemovalFailure: LocalizedError {
    case denied

    var errorDescription: String? { "permission denied" }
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
                bootstrap: { _ in calls.append("bootstrap") },
                removeItem: { _ in calls.append("remove") },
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
        var bootstrapped: [URL] = []
        var registered = false

        let outcome = LegacyAgentMigration.migrate(
            home: home,
            operations: .init(
                isLoaded: { target in loadedTargets.append(target); return false },
                bootout: { target in bootedTargets.append(target) },
                bootstrap: { url in bootstrapped.append(url) },
                removeItem: { try FileManager.default.removeItem(at: $0) },
                register: { registered = true }
            ))

        let target = "gui/\(getuid())/com.veiled.agent"
        #expect(outcome.migrated)
        #expect(!outcome.wasActive)
        #expect(outcome.failure == nil)
        #expect(loadedTargets == [target])
        #expect(bootedTargets.isEmpty)
        #expect(bootstrapped.isEmpty)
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
        var bootstrapped: [URL] = []

        let outcome = LegacyAgentMigration.migrate(
            home: home,
            operations: .init(
                isLoaded: { _ in true },
                bootout: { _ in booted = true },
                bootstrap: { url in bootstrapped.append(url) },
                removeItem: { try FileManager.default.removeItem(at: $0) },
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
        #expect(bootstrapped.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: plist.path))
    }

    @Test
    func migrationRestoresTheActiveLegacyPlistWhenRegistrationFails() throws {
        let home = try makeHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let plist = try plantPlist(in: home)
        let original = try Data(contentsOf: plist)
        var registered = false
        var bootstrapped: [URL] = []
        var plistExistedWhenBootstrapping: Bool?

        let outcome = LegacyAgentMigration.migrate(
            home: home,
            operations: .init(
                isLoaded: { _ in true },
                bootout: { _ in },
                bootstrap: { url in
                    bootstrapped.append(url)
                    plistExistedWhenBootstrapping = FileManager.default.fileExists(atPath: url.path)
                },
                removeItem: { try FileManager.default.removeItem(at: $0) },
                register: {
                    registered = true
                    throw RegistrationFailure.denied
                }
            ))

        #expect(!outcome.migrated)
        #expect(outcome.wasActive)
        #expect(outcome.failure?.contains("registration denied") == true)
        #expect(registered)
        #expect(bootstrapped == [plist])
        #expect(plistExistedWhenBootstrapping == true)
        #expect(try Data(contentsOf: plist) == original)
    }

    @Test
    func migrationKeepsAnActiveLegacyJobWhenRemovingThePlistFails() throws {
        let home = try makeHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let plist = try plantPlist(in: home)
        var booted = false
        var bootstrapped = false
        var registered = false

        let outcome = LegacyAgentMigration.migrate(
            home: home,
            operations: .init(
                isLoaded: { _ in true },
                bootout: { _ in booted = true },
                bootstrap: { _ in bootstrapped = true },
                removeItem: { _ in throw RemovalFailure.denied },
                register: { registered = true }
            ))

        #expect(!outcome.migrated)
        #expect(outcome.wasActive)
        #expect(outcome.failure?.contains("could not remove the legacy agent plist: permission denied") == true)
        #expect(!booted)
        #expect(!bootstrapped)
        #expect(!registered)
        #expect(FileManager.default.fileExists(atPath: plist.path))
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
                bootstrap: { _ in calls.append("bootstrap") },
                removeItem: { _ in calls.append("remove") },
                register: { calls.append("register") }
            ))

        #expect(!outcome.migrated)
        #expect(calls.isEmpty)
        #expect(FileManager.default.fileExists(atPath: plist.path))
    }
}
