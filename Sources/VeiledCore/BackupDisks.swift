import Foundation
import IOKit

/// The mounted disks that store Time Machine backups. macOS protects the copies on them, so an
/// exclusion there always fails, and Time Machine does not back up its own disk.
public struct BackupDisks: Sendable {
    struct Mount: Sendable {
        /// The device, or `snapshot@device` for a mounted snapshot.
        let source: String
        let path: String

        var device: String {
            let device = source.split(separator: "@").last.map(String.init) ?? source
            return device.hasPrefix("/dev/") ? String(device.dropFirst("/dev/".count)) : device
        }

        var isTimeMachineSnapshot: Bool { source.hasPrefix("com.apple.TimeMachine.") }
    }

    private struct FolderID: Hashable {
        let device: dev_t
        let inode: ino_t

        init?(_ path: String) {
            var info = stat()
            guard stat(path, &info) == 0 else { return nil }
            device = info.st_dev
            inode = info.st_ino
        }
    }

    /// Sources of the APFS volumes and snapshots that hold only backups.
    private var volumes: Set<String> = []
    /// An HFS+ disk can hold other folders beside its `Backups.backupdb`, so only its root and that
    /// folder count.
    private var folders: Set<FolderID> = []

    init(mounts: [Mount], hasBackupRole: (String) -> Bool = { _ in false }) {
        for mount in mounts {
            if mount.isTimeMachineSnapshot || hasBackupRole(mount.device) {
                volumes.insert(mount.source)
                continue
            }
            let database = (mount.path as NSString).appendingPathComponent("Backups.backupdb")
            if let database = FolderID(database), let root = FolderID(mount.path) {
                folders.formUnion([root, database])
            }
        }
    }

    public static func mounted() -> BackupDisks {
        BackupDisks(mounts: currentMounts(), hasBackupRole: hasBackupRole)
    }

    public func contains(_ path: String) -> Bool {
        if !volumes.isEmpty {
            var info = statfs()
            if statfs(path, &info) == 0, volumes.contains(Mount(info).source) { return true }
        }
        guard !folders.isEmpty, let folder = FolderID(path) else { return false }
        return folders.contains(folder)
    }

    private static func currentMounts() -> [Mount] {
        let count = getfsstat(nil, 0, MNT_NOWAIT)
        guard count > 0 else { return [] }
        var buffer = Array(repeating: statfs(), count: Int(count))
        let filled = getfsstat(&buffer, count * Int32(MemoryLayout<statfs>.stride), MNT_NOWAIT)
        return buffer.prefix(max(0, Int(filled))).map(Mount.init)
    }

    /// Time Machine gives the APFS volume it backs up to the `Backup` role.
    private static func hasBackupRole(_ device: String) -> Bool {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOBSDNameMatching(kIOMainPortDefault, 0, device))
        guard service != IO_OBJECT_NULL else { return false }
        defer { IOObjectRelease(service) }
        let roles = IORegistryEntryCreateCFProperty(service, "Role" as CFString, kCFAllocatorDefault, 0)
        return (roles?.takeRetainedValue() as? [String])?.contains("Backup") == true
    }
}

extension BackupDisks.Mount {
    init(_ info: statfs) {
        self.init(source: Self.string(info.f_mntfromname), path: Self.string(info.f_mntonname))
    }

    private static func string<T>(_ field: T) -> String {
        withUnsafeBytes(of: field) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }
}
