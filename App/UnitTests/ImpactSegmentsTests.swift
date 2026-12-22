import XCTest
@testable import VeiledApp

/// The impact segments built from the measured folders.
@MainActor
final class ImpactSegmentsTests: XCTestCase {
    func testAFolderInsideAnotherAddsNoSpace() {
        let segments = AppState.segments(from: [
            FolderMeasurement(path: "/a/data", bytes: 10),
            FolderMeasurement(path: "/a/data/x/node_modules", bytes: 10),
        ])

        XCTAssertEqual(segments, [ImpactSegment(name: "data", bytes: 10)])
    }
}
