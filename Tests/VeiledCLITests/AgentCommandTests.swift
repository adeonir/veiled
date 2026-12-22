import Foundation
import Testing
import VeiledCore

@testable import VeiledCLI

struct AgentCommandTests {
    @Test
    func startWithAnEmptyRegistryRegistersAndRunsAnInitialScan() throws {
        let fixture = AgentCommandFixture(registered: false)
        defer { fixture.cleanUp() }

        try startAgent(operations: fixture.operations, store: fixture.store)

        #expect(fixture.calls.list == ["register", "clear pending refresh", "launch run"])
    }

    @Test
    func startWithManagedFoldersRegistersWithoutAScan() throws {
        let fixture = AgentCommandFixture(registered: false)
        defer { fixture.cleanUp() }
        try fixture.store.updateRegistry { $0.paths = ["/veiled-tests/node_modules"] }

        try startAgent(operations: fixture.operations, store: fixture.store)

        #expect(fixture.calls.list == ["register", "clear pending refresh"])
    }

    @Test
    func startWhileRegisteredDoesNotRegisterAgain() throws {
        let fixture = AgentCommandFixture(registered: true)
        defer { fixture.cleanUp() }

        try startAgent(operations: fixture.operations, store: fixture.store)

        #expect(fixture.calls.list == ["clear pending refresh"])
    }

    @Test
    func aRefusedRegistrationRunsNoScan() {
        let fixture = AgentCommandFixture(registered: false, failure: AgentRefusal())
        defer { fixture.cleanUp() }

        #expect(throws: AgentRefusal.self) {
            try startAgent(operations: fixture.operations, store: fixture.store)
        }

        #expect(fixture.calls.list == ["register"])
    }

    @Test
    func stopUnregistersARegisteredAgent() throws {
        let fixture = AgentCommandFixture(registered: true)
        defer { fixture.cleanUp() }

        try stopAgent(operations: fixture.operations)

        #expect(fixture.calls.list == ["unregister", "clear pending refresh"])
    }

    @Test
    func stopWithoutARegistrationUnregistersNothing() throws {
        let fixture = AgentCommandFixture(registered: false)
        defer { fixture.cleanUp() }

        try stopAgent(operations: fixture.operations)

        #expect(fixture.calls.list == ["clear pending refresh"])
    }

    @Test
    func aRefusedRemovalOfTheScheduleIsReported() {
        let fixture = AgentCommandFixture(registered: true, failure: AgentRefusal())
        defer { fixture.cleanUp() }

        #expect(throws: AgentRefusal.self) {
            try stopAgent(operations: fixture.operations)
        }

        #expect(fixture.calls.list == ["unregister"])
    }
}

private struct AgentRefusal: Error {}

private final class AgentCalls {
    var list: [String] = []
}

/// Operations that only record what `start` and `stop` ask for, over a store in a temporary folder.
private struct AgentCommandFixture {
    let calls = AgentCalls()
    let registered: Bool
    var failure: Error?
    private let directory = FileManager.default.temporaryDirectory
        .appending(path: "veiled-agent-command-tests-\(UUID().uuidString)")

    init(registered: Bool, failure: Error? = nil) {
        self.registered = registered
        self.failure = failure
    }

    var store: CoreStore { CoreStore(directory: directory, home: directory.path) }

    var operations: AgentOperations {
        AgentOperations(
            isRegistered: { registered },
            register: {
                calls.list.append("register")
                if let failure { throw failure }
            },
            unregister: {
                calls.list.append("unregister")
                if let failure { throw failure }
            },
            launchProgram: { calls.list.append("launch \($0.joined(separator: " "))") },
            clearPendingRefresh: { calls.list.append("clear pending refresh") }
        )
    }

    func cleanUp() {
        try? FileManager.default.removeItem(at: directory)
    }
}
