import Foundation

struct StarBarRelease: Equatable, Sendable {
    var version: String
    var name: String
    var releaseNotes: String
    var htmlURL: URL
    var downloadURL: URL
}

enum StarBarUpdateCheckResult: Equatable, Sendable {
    case upToDate(currentVersion: String)
    case updateAvailable(StarBarRelease)
}

enum StarBarUpdateError: LocalizedError, Equatable {
    case invalidCurrentVersion(String)
    case invalidReleaseVersion(String)
    case invalidResponse
    case requestFailed(statusCode: Int)
    case noPublicRelease

    var errorDescription: String? {
        switch self {
        case let .invalidCurrentVersion(version):
            "StarBar could not read the current app version: \(version)."
        case let .invalidReleaseVersion(version):
            "The latest GitHub release has an invalid version tag: \(version)."
        case .invalidResponse:
            "GitHub returned an invalid release response."
        case let .requestFailed(statusCode):
            "GitHub release check failed with status \(statusCode)."
        case .noPublicRelease:
            "No public StarBar release has been published yet."
        }
    }
}

final class StarBarUpdateChecker: @unchecked Sendable {
    private let currentVersionString: String
    private let latestReleaseURL: URL
    private let session: any StarlinkURLSession

    init(
        currentVersion: String = AppInfo.version,
        latestReleaseURL: URL = StarBarAppSettings.latestReleaseAPIURL,
        session: any StarlinkURLSession = URLSession.shared
    ) {
        self.currentVersionString = currentVersion
        self.latestReleaseURL = latestReleaseURL
        self.session = session
    }

    func checkForUpdates() async throws -> StarBarUpdateCheckResult {
        guard let currentVersion = SemanticVersion(currentVersionString) else {
            throw StarBarUpdateError.invalidCurrentVersion(currentVersionString)
        }

        var request = URLRequest(url: latestReleaseURL)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 15
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw StarBarUpdateError.invalidResponse
        }

        if httpResponse.statusCode == 404 {
            throw StarBarUpdateError.noPublicRelease
        }

        guard (200..<300).contains(httpResponse.statusCode) else {
            throw StarBarUpdateError.requestFailed(statusCode: httpResponse.statusCode)
        }

        let gitHubRelease = try JSONDecoder().decode(GitHubReleaseResponse.self, from: data)
        guard gitHubRelease.draft == false, gitHubRelease.prerelease == false else {
            return .upToDate(currentVersion: currentVersionString)
        }

        guard let latestVersion = SemanticVersion(gitHubRelease.tagName) else {
            throw StarBarUpdateError.invalidReleaseVersion(gitHubRelease.tagName)
        }

        guard latestVersion > currentVersion else {
            return .upToDate(currentVersion: currentVersionString)
        }

        return .updateAvailable(
            StarBarRelease(
                version: latestVersion.displayString,
                name: gitHubRelease.name?.nilIfEmpty ?? "StarBar \(latestVersion.displayString)",
                releaseNotes: gitHubRelease.body?.nilIfEmpty ?? "No release notes were published for this release.",
                htmlURL: gitHubRelease.htmlURL,
                downloadURL: gitHubRelease.preferredDownloadURL ?? gitHubRelease.htmlURL
            )
        )
    }
}

private struct GitHubReleaseResponse: Decodable {
    var tagName: String
    var name: String?
    var body: String?
    var htmlURL: URL
    var draft: Bool
    var prerelease: Bool
    var assets: [GitHubReleaseAsset]?

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case body
        case htmlURL = "html_url"
        case draft
        case prerelease
        case assets
    }

    var preferredDownloadURL: URL? {
        let releaseAssets = assets ?? []
        return releaseAssets.firstDMG?.browserDownloadURL
            ?? releaseAssets.firstArchive?.browserDownloadURL
            ?? releaseAssets.first?.browserDownloadURL
    }
}

private struct GitHubReleaseAsset: Decodable {
    var name: String
    var browserDownloadURL: URL

    enum CodingKeys: String, CodingKey {
        case name
        case browserDownloadURL = "browser_download_url"
    }
}

private extension Array where Element == GitHubReleaseAsset {
    var firstDMG: GitHubReleaseAsset? {
        first { $0.name.lowercased().hasSuffix(".dmg") }
    }

    var firstArchive: GitHubReleaseAsset? {
        first { asset in
            let name = asset.name.lowercased()
            return name.hasSuffix(".zip") || name.hasSuffix(".pkg")
        }
    }
}

struct SemanticVersion: Comparable, Equatable, Sendable {
    let components: [Int]
    let displayString: String

    init?(_ rawValue: String) {
        var cleaned = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.first == "v" || cleaned.first == "V" {
            cleaned.removeFirst()
        }

        let metadataFree = cleaned.split(separator: "+", maxSplits: 1, omittingEmptySubsequences: false).first ?? ""
        let core = metadataFree.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false).first ?? ""
        let pieces = core.split(separator: ".", omittingEmptySubsequences: false)

        guard pieces.isEmpty == false else {
            return nil
        }

        var parsedComponents: [Int] = []
        for piece in pieces {
            guard piece.isEmpty == false, let value = Int(piece) else {
                return nil
            }
            parsedComponents.append(value)
        }

        while parsedComponents.count < 3 {
            parsedComponents.append(0)
        }

        self.components = parsedComponents
        self.displayString = parsedComponents.prefix(max(3, pieces.count)).map { String($0) }.joined(separator: ".")
    }

    static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        let count = max(lhs.components.count, rhs.components.count)
        for index in 0..<count {
            let left = lhs.components.indices.contains(index) ? lhs.components[index] : 0
            let right = rhs.components.indices.contains(index) ? rhs.components[index] : 0

            if left != right {
                return left < right
            }
        }

        return false
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
