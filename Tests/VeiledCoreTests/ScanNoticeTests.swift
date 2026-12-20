import Foundation
import Testing
@testable import VeiledCore

@Suite struct ScanNoticeTests {
    private let date = Date(timeIntervalSince1970: 1_764_600_000)

    // A scan that excluded new folders reports how many it excluded.
    @Test func scanThatExcludedFoldersNotifiesAppliedCount() throws {
        let notice = try #require(ScanNotice(summary: ScanSummary(date: date, applied: 12, returned: 0)))
        #expect(notice.title == "Veiled")
        #expect(notice.body == "12 folders excluded from the backup.")
    }

    // A scan that returned folders reports how many it returned.
    @Test func scanThatReturnedFoldersNotifiesReturnedCount() throws {
        let notice = try #require(ScanNotice(summary: ScanSummary(date: date, applied: 0, returned: 3)))
        #expect(notice.title == "Veiled")
        #expect(notice.body == "3 folders returned to the backup.")
    }

    @Test func scanThatExcludedAndReturnedFoldersNotifiesBothCounts() throws {
        let notice = try #require(ScanNotice(summary: ScanSummary(date: date, applied: 1, returned: 1)))
        #expect(notice.title == "Veiled")
        #expect(notice.body == "1 folder excluded from the backup; 1 folder returned to the backup.")
    }

    // A scan that changed nothing does not notify.
    @Test func scanWithoutChangesProducesNoNotice() {
        #expect(ScanNotice(summary: ScanSummary(date: date, applied: 0, returned: 0)) == nil)
    }

    // A failed scan tells the person to open the app to check permissions.
    @Test func failedScanNotifiesToCheckPermissions() throws {
        let summary = ScanSummary(date: date, applied: 0, returned: 0, error: "full disk access is missing")
        let notice = try #require(ScanNotice(summary: summary))
        #expect(notice.title == "Veiled")
        #expect(notice.body == "The daily scan failed. Open Veiled to check permissions.")
    }

    // A failed scan that also changed folders still reports the failure.
    @Test func failedScanWithChangesStillNotifiesFailure() throws {
        let summary = ScanSummary(date: date, applied: 4, returned: 0, error: "two folders could not be excluded")
        let notice = try #require(ScanNotice(summary: summary))
        #expect(notice.title == "Veiled")
        #expect(notice.body == "The daily scan failed. Open Veiled to check permissions.")
    }
}
