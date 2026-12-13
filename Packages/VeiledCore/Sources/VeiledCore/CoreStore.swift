import Foundation

/// Reads and writes the core's own JSON files, importing the legacy files once.
///
/// The core files live in a `core` folder inside the data directory, so the legacy
/// `config.toml`, `config.json`, and `registry.json` beside it are only read, never rewritten.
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

    /// Loads the config. On the first run it imports `config.toml` or else `config.json`,
    /// applies the scope migration, and writes the core file. Without any file it returns
    /// the defaults and writes nothing.
    public func loadConfig() throws -> Config {
        if let config = try existingConfig() { return config }
        guard hasLegacyConfig else { return RawConfig().resolved(home: home) }
        return try locked {
            if let config = try existingConfig() { return config }
            guard var raw = try legacyConfig() else { return RawConfig().resolved(home: home) }
            raw.migrate(home: home, fileManager: fileManager)
            try write(encode(raw), to: coreConfigURL)
            return raw.resolved(home: home)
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
        guard let text = try read(coreConfigURL) else { return nil }
        return try wrap(coreConfigURL) { try RawConfig(table: Self.table(json: text)).resolved(home: home) }
    }

    private var hasLegacyConfig: Bool {
        ["config.toml", "config.json"].contains { fileManager.fileExists(atPath: directory.appendingPathComponent($0).path) }
    }

    private func loadConfigImporting() throws -> Config {
        guard var raw = try legacyConfig() else { return RawConfig().resolved(home: home) }
        raw.migrate(home: home, fileManager: fileManager)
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
        object["config_version"] = raw.version
        object["rules"] = raw.rules.map { ["name": $0.name, "siblings": $0.siblings] as [String: Any] }
        return try Self.json(object)
    }

    // MARK: Registry

    /// Loads the registry. On the first run it imports the legacy `registry.json` into the
    /// core file. A missing or empty legacy file gives an empty registry.
    public func loadRegistry() throws -> Registry {
        if let registry = try existingRegistry() { return registry }
        guard legacyRegistry() != nil else { return Registry() }
        return try locked {
            if let registry = try existingRegistry() { return registry }
            guard let legacy = legacyRegistry() else { return Registry() }
            let registry = try wrap(legacy.url) { try Registry(table: Self.table(json: legacy.text)) }
            try saveRegistryUnlocked(registry)
            return registry
        }
    }

    public func saveRegistry(_ registry: Registry) throws {
        try locked { try saveRegistryUnlocked(registry) }
    }

    /// Reads the registry, applies `body`, and writes the result, all under the exclusive lock.
    public func updateRegistry(_ body: (inout Registry) throws -> Void) throws {
        try locked {
            var registry = try existingRegistry() ?? importedRegistry()
            try body(&registry)
            try saveRegistryUnlocked(registry)
        }
    }

    private func existingRegistry() throws -> Registry? {
        guard let text = try read(coreRegistryURL) else { return nil }
        return try wrap(coreRegistryURL) { try Registry(table: Self.table(json: text)) }
    }

    private func legacyRegistry() -> (url: URL, text: String)? {
        let url = directory.appendingPathComponent("registry.json")
        guard let text = try? read(url), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return (url, text)
    }

    private func importedRegistry() throws -> Registry {
        guard let legacy = legacyRegistry() else { return Registry() }
        return try wrap(legacy.url) { try Registry(table: Self.table(json: legacy.text)) }
    }

    private func saveRegistryUnlocked(_ registry: Registry) throws {
        var object: [String: Any] = ["paths": registry.paths]
        object["saved_bytes"] = registry.savedBytes
        object["last_update_check"] = registry.lastUpdateCheck
        try write(Self.json(object), to: coreRegistryURL)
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
