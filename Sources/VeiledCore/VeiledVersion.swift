import Foundation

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
