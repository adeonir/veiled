import Foundation
import Testing
@testable import VeiledCore

private struct Volumes {
    let root: String

    init() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        root = url.resolvingSymlinksInPath().path
    }

    func mkdir(_ relative: String) throws {
        try FileManager.default.createDirectory(atPath: "\(root)/\(relative)", withIntermediateDirectories: true)
    }

    func disks(_ names: String...) -> BackupDisks {
        BackupDisks(mounts: names.map { BackupDisks.Mount(source: "/dev/\($0)", path: "\(root)/\($0)") })
    }

    func scan(_ searchPaths: [String], backupDisks: BackupDisks, report: ((String) -> Void)? = nil) -> [String] {
        let config = Config(searchPaths: searchPaths, extraExclusions: [], ignorePaths: [], rules: [])
        return ArtifactScanner.scan(config: config, home: "\(root)/home", backupDisks: backupDisks, report: report)
    }
}

@Suite struct BackupDisksTests {
    @Test func scanSkipsAListedBackupDisk() throws {
        let volumes = try Volumes()
        try volumes.mkdir("Backup/Backups.backupdb/Mac/node_modules")
        var reports: [String] = []

        let found = volumes.scan(
            ["\(volumes.root)/Backup"], backupDisks: volumes.disks("Backup"), report: { reports.append($0) })

        #expect(found.isEmpty)
        #expect(reports.contains("skipping Time Machine backup disk: \(volumes.root)/Backup"))
    }

    @Test func scanSkipsABackupDiskInsideAListedFolder() throws {
        let volumes = try Volumes()
        try volumes.mkdir("Backup/Backups.backupdb/Mac/node_modules")
        try volumes.mkdir("Work/app/node_modules")

        let found = volumes.scan([volumes.root], backupDisks: volumes.disks("Backup", "Work"))

        #expect(found == ["\(volumes.root)/Work/app/node_modules"])
    }

    @Test func projectsFolderOnABackupDiskIsScanned() throws {
        let volumes = try Volumes()
        try volumes.mkdir("Backup/Backups.backupdb")
        try volumes.mkdir("Backup/Projects/app/node_modules")

        let found = volumes.scan(["\(volumes.root)/Backup/Projects"], backupDisks: volumes.disks("Backup"))

        #expect(found == ["\(volumes.root)/Backup/Projects/app/node_modules"])
    }

    @Test func backupDiskIsRecognizedThroughALinkAndATrailingSlash() throws {
        let volumes = try Volumes()
        try volumes.mkdir("Backup/Backups.backupdb")
        try volumes.mkdir("Work")
        let link = "\(volumes.root)/link"
        try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: "\(volumes.root)/Backup")
        let disks = volumes.disks("Backup", "Work")

        #expect(disks.contains("\(volumes.root)/Backup"))
        #expect(disks.contains("\(volumes.root)/Backup/"))
        #expect(disks.contains(link))
        #expect(disks.contains("\(volumes.root)/Backup/Backups.backupdb"))
        #expect(!disks.contains("\(volumes.root)/Work"))
        #expect(!disks.contains("\(volumes.root)/missing"))
    }

    @Test func everyFolderOnABackupVolumeIsOnTheBackupDisk() throws {
        let volumes = try Volumes()
        try volumes.mkdir("inside")
        var info = statfs()
        #expect(statfs(volumes.root, &info) == 0)
        let mount = BackupDisks.Mount(info)

        #expect(BackupDisks(mounts: [mount], hasBackupRole: { $0 == mount.device }).contains("\(volumes.root)/inside"))
        #expect(!BackupDisks(mounts: [mount], hasBackupRole: { _ in false }).contains("\(volumes.root)/inside"))
    }

    @Test func snapshotMountsNameTheirDevice() {
        let snapshot = BackupDisks.Mount(
            source: "com.apple.TimeMachine.2026-12-20-103000.backup@/dev/disk5s2", path: "/Volumes/.timemachine/a")

        #expect(snapshot.device == "disk5s2")
        #expect(snapshot.isTimeMachineSnapshot)
        #expect(!BackupDisks.Mount(source: "/dev/disk3s5", path: "/System/Volumes/Data").isTimeMachineSnapshot)
    }
}
