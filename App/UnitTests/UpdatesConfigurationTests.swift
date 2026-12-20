import XCTest

/// The app's update configuration: Sparkle checks for versions in the
/// background against the EdDSA-signed appcast and never installs without the
/// person choosing Install Update.
final class UpdatesConfigurationTests: XCTestCase {
    private func info(_ key: String) -> Any? {
        Bundle.main.object(forInfoDictionaryKey: key)
    }

    func testTheFeedIsTheAppcast() throws {
        let feed = try XCTUnwrap(info("SUFeedURL") as? String)
        XCTAssertEqual(
            feed,
            "https://github.com/adeonir/veiled/releases/latest/download/appcast.xml"
        )
        XCTAssertEqual(URL(string: feed)?.scheme, "https")
    }

    func testThePublicKeyIsAnEdDSAKey() throws {
        let key = try XCTUnwrap(info("SUPublicEDKey") as? String)
        let bytes = try XCTUnwrap(Data(base64Encoded: key))
        XCTAssertEqual(bytes.count, 32, "an EdDSA public key is 32 bytes")
    }

    func testTheAppChecksInTheBackgroundWithoutInstallingAutomatically() throws {
        XCTAssertEqual(info("SUEnableAutomaticChecks") as? Bool, true)
        XCTAssertEqual(info("SUAutomaticallyUpdate") as? Bool, false)
        XCTAssertEqual(info("SUAllowsAutomaticUpdates") as? Bool, false)
    }
}
