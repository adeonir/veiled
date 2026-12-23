import Foundation
import Observation
import VeiledCore

@MainActor
@Observable
final class ScanLocationsModel {
    private(set) var searchPaths: [String] = []
    private(set) var ignorePaths: [String] = []
    private(set) var error: String?
    private(set) var saving = false
    /// The name of the Time Machine backup disk that was not added, until the person dismisses the alert.
    private(set) var refusedDisk: String?

    private let store: CoreStore
    private let isOnBackupDisk: @Sendable (String) -> Bool

    init(
        store: CoreStore = CoreStore(directory: CoreStore.dataDirectory()),
        isOnBackupDisk: @escaping @Sendable (String) -> Bool = { BackupDisks.mounted().contains($0) }
    ) {
        self.store = store
        self.isOnBackupDisk = isOnBackupDisk
    }

    func load() async {
        let store = store
        do {
            let config = try await Task.detached(priority: .utility) { try store.loadConfig() }.value
            searchPaths = config.searchPaths
            ignorePaths = config.ignorePaths
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    func addSearchPath(_ path: String) async {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !searchPaths.contains(trimmed) else { return }
        let isOnBackupDisk = isOnBackupDisk
        guard await !Task.detached(priority: .userInitiated, operation: { isOnBackupDisk(trimmed) }).value else {
            refusedDisk = (trimmed as NSString).lastPathComponent
            return
        }
        await mutate { $0.searchPaths.append(trimmed) }
    }

    func dismissRefusal() {
        refusedDisk = nil
    }

    func removeSearchPath(_ path: String) async {
        await mutate { $0.searchPaths.removeAll { $0 == path } }
    }

    func addIgnorePath(_ path: String) async {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !ignorePaths.contains(trimmed) else { return }
        await mutate { $0.ignorePaths.append(trimmed) }
    }

    func removeIgnorePath(_ path: String) async {
        await mutate { $0.ignorePaths.removeAll { $0 == path } }
    }

    private func mutate(_ body: @escaping @Sendable (inout Config) -> Void) async {
        saving = true
        defer { saving = false }
        let store = store
        var failure: String?
        do {
            try await Task.detached(priority: .utility) { try store.updateConfig(body) }.value
        } catch {
            failure = error.localizedDescription
        }
        await load()
        if let failure {
            error = failure
        }
    }
}
