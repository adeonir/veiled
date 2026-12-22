import XCTest
import VeiledCore
@testable import VeiledApp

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

    func testTheAppRejectsAnUnsignedFeed() throws {
        XCTAssertEqual(info("SURequireSignedFeed") as? Bool, true)
        XCTAssertEqual(info("SUVerifyUpdateBeforeExtraction") as? Bool, true)
        XCTAssertEqual(
            info("SUSignedFeedFailureExpirationInterval") as? Int, 0,
            "a signing failure must never expire into accepting the feed"
        )
    }

    func testTheAppChecksInTheBackgroundWithoutInstallingAutomatically() throws {
        XCTAssertEqual(info("SUEnableAutomaticChecks") as? Bool, true)
        XCTAssertEqual(info("SUAutomaticallyUpdate") as? Bool, false)
        XCTAssertEqual(info("SUAllowsAutomaticUpdates") as? Bool, false)
    }

    func testTheAppExecutableIsNamedAfterTheApp() throws {
        XCTAssertEqual(ProcessInfo.processInfo.processName, "Veiled")
        XCTAssertEqual(Bundle.main.executableURL?.lastPathComponent, "Veiled")
    }

    func testTheTerminalLinkRunsTheBundledCommand() throws {
        let link = PathLink(directory: FileManager.default.temporaryDirectory)

        XCTAssertEqual(link.linkURL.lastPathComponent, "veiled")
        XCTAssertEqual(
            link.programURL.resolvingSymlinksInPath().path,
            AgentService().programURL.resolvingSymlinksInPath().path
        )
        XCTAssertEqual(link.programURL.lastPathComponent, "veiled-cli")
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: link.programURL.path))
    }

    func testTheBundledCommandReportsTheAppsVersion() throws {
        let version = try XCTUnwrap(info("CFBundleShortVersionString") as? String)
        let command = AgentService().programURL
        let process = Process()
        process.executableURL = command
        process.arguments = ["--version"]
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr
        try process.run()
        let output = stdout.fileHandleForReading.readDataToEndOfFile()
        let errors = stderr.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        XCTAssertEqual(process.terminationStatus, 0)
        XCTAssertEqual(String(decoding: errors, as: UTF8.self), "")
        XCTAssertEqual(
            String(decoding: output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines),
            "veiled \(version)"
        )
    }

    @MainActor
    func testTheModelDoesNotLookUpTheLinkFolderWhenItIsCreated() {
        let model = UpdatesModel(environment: ["VEILED_UI_TEST": "1"])

        XCTAssertFalse(model.pathLinkReady)
        XCTAssertFalse(model.pathLinkActive)
    }

    @MainActor
    func testThePathLinkToggleDoesNotPersistThePreferenceUnderTests() throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "veiled-updates-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let defaults = UserDefaults.standard
        let key = PathLink.automaticActivationDisabledKey
        let original = defaults.object(forKey: key)
        defaults.removeObject(forKey: key)
        defer {
            if let original {
                defaults.set(original, forKey: key)
            } else {
                defaults.removeObject(forKey: key)
            }
        }
        let program = directory.appending(path: "bundle/Contents/MacOS/veiled")
        let link = PathLink(directory: directory, programURL: program, homebrewPrefixes: [])
        let model = UpdatesModel(link: link, environment: ["VEILED_UI_TEST": "1"])

        model.setPathLink(true)
        XCTAssertTrue(link.isActive)
        XCTAssertNil(defaults.object(forKey: key))

        model.setPathLink(false)
        XCTAssertFalse(link.isActive)
        XCTAssertNil(defaults.object(forKey: key))
    }
}
