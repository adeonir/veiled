import Foundation
import Testing
@testable import VeiledCore

private enum RefreshFailure: LocalizedError {
    case denied

    var errorDescription: String? { "registration denied" }
}

struct AgentLaunchRefreshTests {
    @Test
    func refreshReRegistersARegisteredAgentAfterABundleUpdate() {
        var calls: [String] = []

        let outcome = AgentLaunchRefresh.refresh(
            lastBuild: "1",
            currentBuild: "2",
            operations: .init(
                isRegistered: { calls.append("isRegistered"); return true },
                unregister: { calls.append("unregister") },
                register: { calls.append("register") }
            ))

        #expect(outcome.refreshed)
        #expect(!outcome.pendingRefresh)
        #expect(outcome.failure == nil)
        #expect(calls == ["isRegistered", "unregister", "register"])
    }

    @Test
    func refreshRetriesAPendingRegistrationOnALaterLaunch() {
        var calls: [String] = []

        let outcome = AgentLaunchRefresh.refresh(
            lastBuild: "1",
            currentBuild: "2",
            pendingRefresh: true,
            operations: .init(
                isRegistered: { calls.append("isRegistered"); return false },
                unregister: { calls.append("unregister") },
                register: { calls.append("register") }
            ))

        #expect(outcome.refreshed)
        #expect(!outcome.pendingRefresh)
        #expect(outcome.failure == nil)
        #expect(calls == ["register"])
    }

    @Test
    func refreshKeepsThePendingRegistrationWhenItsRetryFails() {
        var calls: [String] = []

        let outcome = AgentLaunchRefresh.refresh(
            lastBuild: "1",
            currentBuild: "2",
            pendingRefresh: true,
            operations: .init(
                isRegistered: { calls.append("isRegistered"); return false },
                unregister: { calls.append("unregister") },
                register: {
                    calls.append("register")
                    throw RefreshFailure.denied
                }
            ))

        #expect(!outcome.refreshed)
        #expect(outcome.pendingRefresh)
        #expect(outcome.failure?.contains("registration denied") == true)
        #expect(calls == ["register"])
    }

    @Test
    func refreshDoesNothingOnTheSameBuild() {
        var calls: [String] = []

        let outcome = AgentLaunchRefresh.refresh(
            lastBuild: "2",
            currentBuild: "2",
            operations: .init(
                isRegistered: { calls.append("isRegistered"); return true },
                unregister: { calls.append("unregister") },
                register: { calls.append("register") }
            ))

        #expect(!outcome.refreshed)
        #expect(outcome.failure == nil)
        #expect(calls.isEmpty)
    }

    @Test
    func refreshDoesNotRegisterAnAgentThePersonTurnedOff() {
        var calls: [String] = []

        let outcome = AgentLaunchRefresh.refresh(
            lastBuild: "1",
            currentBuild: "2",
            operations: .init(
                isRegistered: { calls.append("isRegistered"); return false },
                unregister: { calls.append("unregister") },
                register: { calls.append("register") }
            ))

        #expect(!outcome.refreshed)
        #expect(outcome.failure == nil)
        #expect(calls == ["isRegistered"])
    }

    @Test
    func refreshReportsAFailureWhenRegistrationFails() {
        var calls: [String] = []

        let outcome = AgentLaunchRefresh.refresh(
            lastBuild: "1",
            currentBuild: "2",
            operations: .init(
                isRegistered: { calls.append("isRegistered"); return true },
                unregister: { calls.append("unregister") },
                register: {
                    calls.append("register")
                    throw RefreshFailure.denied
                }
            ))

        #expect(!outcome.refreshed)
        #expect(outcome.pendingRefresh)
        #expect(outcome.failure?.contains("registration denied") == true)
        #expect(calls == ["isRegistered", "unregister", "register"])
    }

    @Test
    func refreshDoesNotRegisterWhenUnregisteringFails() {
        var calls: [String] = []

        let outcome = AgentLaunchRefresh.refresh(
            lastBuild: "1",
            currentBuild: "2",
            operations: .init(
                isRegistered: { calls.append("isRegistered"); return true },
                unregister: {
                    calls.append("unregister")
                    throw RefreshFailure.denied
                },
                register: { calls.append("register") }
            ))

        #expect(!outcome.refreshed)
        #expect(outcome.failure?.contains("registration denied") == true)
        #expect(calls == ["isRegistered", "unregister"])
    }

    @Test
    func refreshDoesNothingWithoutTheBundlesBuild() {
        var calls: [String] = []

        let outcome = AgentLaunchRefresh.refresh(
            lastBuild: nil,
            currentBuild: nil,
            operations: .init(
                isRegistered: { calls.append("isRegistered"); return true },
                unregister: { calls.append("unregister") },
                register: { calls.append("register") }
            ))

        #expect(!outcome.refreshed)
        #expect(outcome.failure == nil)
        #expect(calls.isEmpty)
    }
}
