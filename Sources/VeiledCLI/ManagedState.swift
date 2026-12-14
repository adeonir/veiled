import Foundation
import VeiledCore

func listExclusions() throws {
    let store = CoreStore(directory: CoreStore.dataDirectory())
    for path in try store.previewRegistry().paths {
        print(path)
    }
}

func showStatus(refresh: Bool) {
    printAgentStatus()
    let store = CoreStore(directory: CoreStore.dataDirectory())
    do {
        try store.validateConfig()
        print("Config: valid")
    } catch {
        print("Config: invalid (\(error.localizedDescription))")
    }
    do {
        var registry = try store.previewRegistry()
        if refresh && !registry.paths.isEmpty {
            try store.updateRegistry {
                $0.savedBytes = DiskSize.totalSize(of: $0.paths)
                $0.savedBytesMeasuredAt = Int64(Date.now.timeIntervalSince1970)
                registry = $0
            }
        }
        let count = registry.paths.count
        if count == 0 {
            print("No exclusions managed by veiled.")
        } else {
            let paths = count == 1 ? "path is" : "paths are"
            let saved = registry.savedBytes.map { " (\(DiskSize.format($0)) saved)" } ?? ""
            print("\(count) \(paths) excluded by veiled\(saved)")
        }
    } catch {
        print("Registry: unavailable (\(error.localizedDescription))")
    }
}

private func printAgentStatus() {
    let agent = AgentService()
    guard FileManager.default.fileExists(atPath: agent.plistURL.path) else {
        print("Plist: not installed")
        return
    }

    print("Plist: installed")
    let daemon: String
    switch agent.state {
    case .enabled: daemon = "registered"
    case .requiresApproval: daemon = "requires approval"
    case .notRegistered, .notFound: daemon = "not registered"
    @unknown default: daemon = "not registered"
    }
    print("Daemon: \(daemon)")
    let path = agent.programURL.path
    let values = try? URL(fileURLWithPath: path).resourceValues(forKeys: [.isRegularFileKey])
    print("Binary: \(values?.isRegularFile == true ? "found" : "missing") \(path)")
}
