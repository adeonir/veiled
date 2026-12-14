import Foundation

public struct ReleaseChecker: Sendable {
    public static let latestReleaseURL = URL(string: "https://api.github.com/repos/adeonir/veiled/releases/latest")!

    public init() {}

    public func latestVersion(comparedTo current: String, endpoint: URL = Self.latestReleaseURL) async throws -> String? {
        var request = URLRequest(url: endpoint)
        request.timeoutInterval = 15
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("veiled/\(current)", forHTTPHeaderField: "User-Agent")
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse, response.statusCode == 200 else {
            throw ReleaseError(message: "failed to fetch latest release")
        }
        let release = try JSONDecoder().decode(Release.self, from: data)
        let latest = release.tag_name.hasPrefix("v") ? String(release.tag_name.dropFirst()) : release.tag_name
        let currentVersion = try SemanticVersion(current)
        let latestVersion = try SemanticVersion(latest)
        return currentVersion < latestVersion ? latest : nil
    }
}

private struct Release: Decodable {
    let tag_name: String
}

private struct ReleaseError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

private struct SemanticVersion: Comparable {
    let numbers: [Int]
    let prerelease: [String]

    init(_ text: String) throws {
        let pattern = #"^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(?:-((?:0|[1-9][0-9]*|[0-9]*[A-Za-z-][0-9A-Za-z-]*)(?:\.(?:0|[1-9][0-9]*|[0-9]*[A-Za-z-][0-9A-Za-z-]*))*))?(?:\+[0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*)?$"#
        guard text.range(of: pattern, options: .regularExpression) != nil else {
            throw ReleaseError(message: "invalid release version: \(text)")
        }
        let version = text.split(separator: "+", maxSplits: 1)[0].split(separator: "-", maxSplits: 1)
        let parsed = version[0].split(separator: ".").compactMap { Int($0) }
        guard parsed.count == 3 else { throw ReleaseError(message: "invalid release version: \(text)") }
        numbers = parsed
        prerelease = version.count == 2 ? version[1].split(separator: ".").map(String.init) : []
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        if lhs.numbers != rhs.numbers { return lhs.numbers.lexicographicallyPrecedes(rhs.numbers) }
        if lhs.prerelease.isEmpty { return false }
        if rhs.prerelease.isEmpty { return true }
        for (left, right) in zip(lhs.prerelease, rhs.prerelease) where left != right {
            if left.allSatisfy(\.isNumber), right.allSatisfy(\.isNumber) {
                return left.count == right.count ? left < right : left.count < right.count
            }
            if left.allSatisfy(\.isNumber) { return true }
            if right.allSatisfy(\.isNumber) { return false }
            return left < right
        }
        return lhs.prerelease.count < rhs.prerelease.count
    }
}
