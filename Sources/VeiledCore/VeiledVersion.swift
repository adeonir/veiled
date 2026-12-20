import Foundation

/// The version of the app bundle that owns a command. A command run from
/// inside the bundle, directly or through its PATH link, reports the version
/// of that bundle so the app and its embedded CLI stay in step after an update.
public enum VeiledVersion {
    public static let fallback = "0.0.12"

    public static func current(
        executableURL: URL? = Bundle.main.executableURL,
        fallback: String = VeiledVersion.fallback
    ) -> String {
        guard let root = AgentService.bundleRoot(ofExecutable: executableURL),
              let bundle = Bundle(url: root),
              let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              !version.isEmpty
        else { return fallback }
        return version
    }
}
