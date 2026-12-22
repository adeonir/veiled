import Foundation

/// Reads and writes the core's own JSON files, importing the legacy files once.
///
/// The core files live in a `core` folder inside the data directory, so the legacy
/// `config.toml`, `config.json`, and `registry.json` beside it are never rewritten. Once the
/// core file is written, the legacy files it replaces are removed.
public struct CoreStore: Sendable {
    public let directory: URL
    let home: String
    private var fileManager: FileManager { .default }

    public init(directory: URL, home: String = NSHomeDirectory()) {
        self.directory = directory
        self.home = home
    }

    /// The data directory: `VEILED_CONFIG_DIR` when set, otherwise `~/.config/veiled`.
    public static func dataDirectory(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        home: String = NSHomeDirectory()
    ) -> URL {
        if let override = environment["VEILED_CONFIG_DIR"] {
            return URL(fileURLWithPath: override)
        }
        return URL(fileURLWithPath: home).appendingPathComponent(".config/veiled")
    }

    var coreConfigURL: URL { directory.appendingPathComponent("core/config.json") }
    var coreRegistryURL: URL { directory.appendingPathComponent("core/registry.json") }

    // MARK: Config

    /// Reads the scope a scan would use after legacy migration, without persisting it.
    public func previewScanConfig() throws -> Config {
        if var raw = try existingRawConfig() {
            raw.migrate(home: home, fileManager: fileManager)
            return raw.resolved(home: home)
        }
        return try loadConfigImporting()
    }

    /// Loads the config. On the first run it imports `config.toml` or else `config.json`,
    /// applies the scope migration, and writes the core file. Without any file it returns
    /// the defaults and writes nothing. A core file without the marker is migrated here too,
    /// so another command can store the config without taking the migration away from `run`.
    public func loadConfig() throws -> Config {
        if let config = try existingConfig() {
            guard config.version == nil else { return config }
            return try locked { try migrateCoreConfig() ?? config }
        }
        guard hasLegacyConfig else { return RawConfig().resolved(home: home) }
        return try locked {
            if let config = try existingConfig() {
                guard config.version == nil else { return config }
                return try migrateCoreConfig() ?? config
            }
            guard var raw = try legacyConfig() else { return RawConfig().resolved(home: home) }
            raw.migrate(home: home, fileManager: fileManager)
            try write(encode(raw), to: coreConfigURL)
            removeLegacy(["config.toml", "config.json"])
            return raw.resolved(home: home)
        }
    }

    /// Under the lock: the core config migrated and written, or nil when it is absent or marked.
    private func migrateCoreConfig() throws -> Config? {
        guard var raw = try existingRawConfig(), raw.version == nil else { return nil }
        raw.migrate(home: home, fileManager: fileManager)
        try write(encode(raw), to: coreConfigURL)
        return raw.resolved(home: home)
    }

    public func validateConfig() throws {
        if try existingConfig() == nil {
            _ = try legacyConfig()
        }
    }

    public func saveConfig(_ config: Config) throws {
        try locked { try saveConfigUnlocked(config) }
    }

    /// Reads the config, applies `body`, and writes the result, all under the exclusive lock.
    public func updateConfig(_ body: (inout Config) throws -> Void) throws {
        try locked {
            var config = try existingConfig() ?? loadConfigImporting()
            try body(&config)
            try saveConfigUnlocked(config)
        }
    }

    private func existingConfig() throws -> Config? {
        guard let raw = try existingRawConfig() else { return nil }
        return raw.resolved(home: home)
    }

    private func existingRawConfig() throws -> RawConfig? {
        guard let text = try read(coreConfigURL),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return try wrap(coreConfigURL) { try RawConfig(table: Self.table(json: text)) }
    }

    private var hasLegacyConfig: Bool {
        ["config.toml", "config.json"].contains { fileManager.fileExists(atPath: directory.appendingPathComponent($0).path) }
    }

    private func loadConfigImporting() throws -> Config {
        guard var raw = try legacyConfig() else { return RawConfig().resolved(home: home) }
        raw.migrate(home: home, fileManager: fileManager)
        return raw.resolved(home: home)
    }

    /// The legacy config as it stands, without the scope migration, so a command that only
    /// stores a setting leaves the migration to `run`.
    private func unmigratedLegacyConfig() throws -> Config {
        guard let raw = try legacyConfig() else { return RawConfig().resolved(home: home) }
        return raw.resolved(home: home)
    }

    private func saveConfigUnlocked(_ config: Config) throws {
        var raw = RawConfig()
        raw.searchPaths = config.searchPaths
        raw.extraExclusions = config.extraExclusions
        raw.ignorePaths = config.ignorePaths
        raw.autoUpdate = config.autoUpdate
        raw.version = config.version
        raw.rules = config.rules
        try write(encode(raw), to: coreConfigURL)
        removeLegacy(["config.toml", "config.json"])
    }

    private func legacyConfig() throws -> RawConfig? {
        let toml = directory.appendingPathComponent("config.toml")
        if fileManager.fileExists(atPath: toml.path) {
            let text = try String(contentsOf: toml, encoding: .utf8)
            return try wrap(toml) { try RawConfig(table: TOMLReader.parse(text)) }
        }
        let json = directory.appendingPathComponent("config.json")
        guard let text = try read(json), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return try wrap(json) { try RawConfig(legacy: Self.table(json: text)) }
    }

    private func encode(_ raw: RawConfig) throws -> Data {
        var object: [String: Any] = [:]
        func collapsed(_ paths: [String]?) -> [String]? { paths?.map { Paths.collapse($0, home: home) } }
        object["search_paths"] = collapsed(raw.searchPaths)
        object["extra_exclusions"] = collapsed(raw.extraExclusions)
        object["ignore_paths"] = collapsed(raw.ignorePaths)
        object["auto_update"] = raw.autoUpdate
        if let version = raw.version { object["config_version"] = version }
        object["rules"] = raw.rules.map { ["name": $0.name, "siblings": $0.siblings] as [String: Any] }
        return try Self.json(object)
    }

    // MARK: Registry

    /// Loads the registry. On the first run it imports the legacy `registry.json` into the
    /// core file. A missing or empty legacy file gives an empty registry.
    public func loadRegistry() throws -> Registry {
        do {
            if let registry = try existingRegistry() { return registry }
        } catch is CorruptRegistry {
            return try locked { try existingOrRecoveredRegistry() ?? Registry() }
        }
        guard legacyRegistry() != nil else { return Registry() }
        return try locked {
            if let registry = try existingRegistry() { return registry }
            let registry = try importedRegistry()
            try saveRegistryUnlocked(registry)
            return registry
        }
    }

    /// Reads the registry a scan would use without importing, recovering, or quarantining files on disk.
    public func previewRegistry() throws -> Registry {
        do {
            if let registry = try existingRegistry() { return registry }
        } catch is CorruptRegistry {
            return registryFromAttributes(legacy: try? parseLegacyRegistry())
        }
        return (try? parseLegacyRegistry()) ?? Registry()
    }

    public func saveRegistry(_ registry: Registry) throws {
        try locked { try saveRegistryUnlocked(registry) }
    }

    /// Reads the registry, applies `body`, and writes the result, all under the exclusive lock.
    public func updateRegistry(_ body: (inout Registry) throws -> Void) throws {
        try locked {
            var registry = try existingOrRecoveredRegistry() ?? importedRegistry()
            try body(&registry)
            try saveRegistryUnlocked(registry)
        }
    }

    /// Marks a core registry file that cannot be parsed.
    private struct CorruptRegistry: Error {}

    private func existingRegistry() throws -> Registry? {
        guard fileManager.fileExists(atPath: coreRegistryURL.path) else { return nil }
        let data = try Data(contentsOf: coreRegistryURL)
        guard let text = String(data: data, encoding: .utf8),
              let registry = try? Registry(table: Self.table(json: text)) else { throw CorruptRegistry() }
        return registry
    }

    /// Under the lock: the registry, or when the file is corrupt, the registry rebuilt from the xattrs.
    private func existingOrRecoveredRegistry() throws -> Registry? {
        do { return try existingRegistry() } catch is CorruptRegistry { return try recoverRegistry() }
    }

    /// Copies the corrupt file unchanged to `diagnostics`, then rebuilds the registry from the
    /// exclusion xattrs of the paths it can still name: those the corrupt file still shows as
    /// complete strings and those in the legacy `registry.json`. Fails, leaving the file in
    /// place, when the copy cannot be made.
    private func recoverRegistry() throws -> Registry {
        try quarantine(coreRegistryURL)

        let registry = registryFromAttributes(legacy: try? importedRegistry())
        try saveRegistryUnlocked(registry)
        return registry
    }

    private func registryFromAttributes(legacy: Registry?) -> Registry {
        var candidates = salvagedPaths(from: (try? Data(contentsOf: coreRegistryURL)) ?? Data())
        if let legacy { candidates += legacy.paths }
        var seen = Set<String>()
        return Registry(paths: candidates.filter { seen.insert($0).inserted && TimeMachine.isExcluded($0) })
    }

    /// The absolute paths among the complete JSON strings of a damaged file, in order.
    private func salvagedPaths(from data: Data) -> [String] {
        let text = String(decoding: data, as: UTF8.self)
        guard let pattern = try? NSRegularExpression(pattern: #""(?:[^"\\]|\\.)*""#) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return pattern.matches(in: text, range: range).compactMap { match in
            guard let literal = Range(match.range, in: text),
                  let decoded = try? JSONDecoder().decode(String.self, from: Data(text[literal].utf8)),
                  decoded.hasPrefix("/") else { return nil }
            return decoded
        }
    }

    /// Updates the custom exclusions and registry under the same exclusive lock. When a save
    /// fails, the config is written back and `onSaveFailure` runs before the lock is released.
    public func updateExclusions(
        onSaveFailure: () -> Void = {}, _ body: (inout Config, inout Registry) throws -> Void
    ) throws {
        try locked {
            let originalConfig = try existingConfig() ?? unmigratedLegacyConfig()
            let originalRegistry = try existingOrRecoveredRegistry() ?? importedRegistry()
            var config = originalConfig
            var registry = originalRegistry
            try body(&config, &registry)
            var savedConfig = false
            do {
                if config != originalConfig {
                    try saveConfigUnlocked(config)
                    savedConfig = true
                }
                if registry != originalRegistry { try saveRegistryUnlocked(registry) }
            } catch {
                if savedConfig { try? saveConfigUnlocked(originalConfig) }
                onSaveFailure()
                throw error
            }
        }
    }

    /// Excludes each path from Time Machine and registers the ones that succeed, returning one
    /// result per path in the order received. A corrupt registry is reconciled with the xattrs
    /// first, so nothing is applied when that fails.
    public func exclude(_ paths: [String]) throws -> [Result<Void, any Error>] {
        var results: [Result<Void, any Error>] = []
        try updateRegistry { registry in
            results = TimeMachine.add(paths)
            for (path, result) in zip(paths, results) {
                if case .success = result, !registry.paths.contains(path) { registry.paths.append(path) }
            }
        }
        return results
    }

    private func legacyRegistry() -> (url: URL, text: String)? {
        let url = directory.appendingPathComponent("registry.json")
        guard let text = try? read(url), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return (url, text)
    }

    private func parseLegacyRegistry() throws -> Registry? {
        guard let legacy = legacyRegistry() else { return nil }
        return try Registry(table: Self.table(json: legacy.text))
    }

    /// The legacy registry, or an empty one when it is missing or malformed. A malformed file
    /// is copied unchanged to `diagnostics` first, and the import fails when the copy cannot be made.
    private func importedRegistry() throws -> Registry {
        guard let legacy = legacyRegistry() else { return Registry() }
        if let registry = try? Registry(table: Self.table(json: legacy.text)) { return registry }
        try quarantine(legacy.url)
        return Registry()
    }

    /// Copies a damaged registry file unchanged into `diagnostics`.
    private func quarantine(_ url: URL) throws {
        let folder = directory.appendingPathComponent("diagnostics")
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = "registry-\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString).json"
        try fileManager.copyItem(at: url, to: folder.appendingPathComponent(name))
    }

    private func saveRegistryUnlocked(_ registry: Registry) throws {
        var object: [String: Any] = ["paths": registry.paths]
        object["saved_bytes"] = registry.savedBytes
        object["last_update_check"] = registry.lastUpdateCheck
        object["saved_bytes_measured_at"] = registry.savedBytesMeasuredAt
        try write(Self.json(object), to: coreRegistryURL)
        removeLegacy(["registry.json"])
    }

    /// Removes legacy files once the core file that replaces them is written. A file that
    /// cannot be removed stays; the core file already takes precedence over it.
    private func removeLegacy(_ names: [String]) {
        for name in names {
            try? fileManager.removeItem(at: directory.appendingPathComponent(name))
        }
    }

    // MARK: Scan state

    var scanStateURL: URL { directory.appendingPathComponent("core/scan.json") }

    /// Saves the summary of the last completed scan, replacing the previous one.
    /// The write is atomic under the exclusive lock, so a reader never sees a
    /// partial file.
    public func saveScanSummary(_ summary: ScanSummary) throws {
        try locked {
            try write(try Self.json(summary.jsonObject), to: scanStateURL)
        }
    }

    /// Loads the summary of the last completed scan. `nil` means no scan has run;
    /// a state file that cannot be parsed throws.
    public func loadScanSummary() throws -> ScanSummary? {
        guard let text = try read(scanStateURL),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return try wrap(scanStateURL) { try ScanSummary(table: Self.table(json: text)) }
    }

    // MARK: Files

    private func read(_ url: URL) throws -> String? {
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// Runs `body` while holding an exclusive `flock` on a lock file beside the core files.
    /// The lock is on a separate file because every write replaces the data file's inode.
    private func locked<T>(_ body: () throws -> T) throws -> T {
        let folder = coreConfigURL.deletingLastPathComponent()
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        let path = folder.appendingPathComponent(".lock").path
        let descriptor = open(path, O_RDWR | O_CREAT | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { throw CoreError("failed to open \(path): \(String(cString: strerror(errno)))") }
        defer { close(descriptor) }
        while flock(descriptor, LOCK_EX) != 0 {
            guard errno == EINTR else { throw CoreError("failed to lock \(path): \(String(cString: strerror(errno)))") }
        }
        defer { flock(descriptor, LOCK_UN) }
        return try body()
    }

    /// Writes to a temporary file in the same folder, syncs it, then renames it over `url`,
    /// so a reader sees the previous complete content or the new one.
    private func write(_ data: Data, to url: URL) throws {
        let folder = url.deletingLastPathComponent()
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        let temporary = folder.appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString).tmp")
        let descriptor = open(temporary.path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0o644)
        guard descriptor >= 0 else { throw CoreError("failed to write \(url.path): \(String(cString: strerror(errno)))") }
        var failure: String?
        let written = data.withUnsafeBytes { buffer -> Bool in
            var offset = 0
            while offset < buffer.count {
                let count = Darwin.write(descriptor, buffer.baseAddress! + offset, buffer.count - offset)
                if count < 0 { if errno == EINTR { continue }; return false }
                offset += count
            }
            return true
        }
        if !written || fsync(descriptor) != 0 { failure = String(cString: strerror(errno)) }
        close(descriptor)
        if failure == nil, rename(temporary.path, url.path) != 0 { failure = String(cString: strerror(errno)) }
        if let failure {
            unlink(temporary.path)
            throw CoreError("failed to write \(url.path): \(failure)")
        }
    }

    private func wrap<T>(_ url: URL, _ body: () throws -> T) throws -> T {
        do { return try body() } catch let error as CoreError {
            throw CoreError("failed to parse \(url.path): \(error.description)")
        }
    }

    private static func table(json text: String) throws -> [String: Value] {
        do {
            guard case .table(let table) = try JSONDecoder().decode(Value.self, from: Data(text.utf8)) else {
                throw CoreError("expected a JSON object")
            }
            return table
        } catch let error as CoreError {
            throw error
        } catch {
            throw CoreError("invalid JSON: \(error.localizedDescription)")
        }
    }

    private static func json(_ object: [String: Any]) throws -> Data {
        return try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    }
}
