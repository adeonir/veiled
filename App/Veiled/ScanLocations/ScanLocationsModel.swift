import Foundation
import Observation
import VeiledCore

/// The scan locations pane's state: the search and ignored paths the config
/// holds. Every edit goes through the core's locked config update, and the lists
/// reload from the saved config, so the pane shows what the disk holds.
@MainActor
@Observable
final class ScanLocationsModel {
    private(set) var searchPaths: [String] = []
    private(set) var ignorePaths: [String] = []
    /// The failure of the last load or edit.
    private(set) var error: String?
    /// Whether an edit is being saved, so the add and remove buttons hold.
    private(set) var saving = false

    private let store: CoreStore

    init(store: CoreStore = CoreStore(directory: CoreStore.dataDirectory())) {
        self.store = store
    }

    /// Reads the search and ignored paths the config holds, off the main thread.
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
        await mutate { $0.searchPaths.append(trimmed) }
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

    /// Saves one mutation under the core's exclusive lock, then reloads the lists.
    /// A failed save stays reported after the reload.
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
