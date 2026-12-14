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
    let home = ProcessInfo.processInfo.environment["HOME"] ?? NSHomeDirectory()
    let agent = LaunchAgent(home: home)
    guard agent.isInstalled else {
        print("Plist: not installed")
        return
    }

    print("Plist: installed")
    print("Daemon: \(agent.isLoaded ? "loaded" : "not loaded")")
    guard let path = agent.binaryPath else {
        print("Binary: unknown")
        return
    }

    let binary = URL(fileURLWithPath: path).resolvingSymlinksInPath()
    let values = try? binary.resourceValues(forKeys: [.isRegularFileKey])
    print("Binary: \(values?.isRegularFile == true ? "found" : "missing") \(path)")
}
