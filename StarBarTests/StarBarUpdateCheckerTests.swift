import Foundation
import XCTest
@testable import StarBar

final class StarBarUpdateCheckerTests: XCTestCase {
    func testDetectsNewerPublicRelease() async throws {
        let releaseURL = try XCTUnwrap(URL(string: "https://api.github.com/repos/anglinb/StarBar/releases/latest"))
        let session = MockUpdateURLSession(
            data: releaseJSON(
                tagName: "v1.0.1",
                name: "StarBar 1.0.1",
                body: "Fixed release checks.",
                htmlURL: "https://github.com/anglinb/StarBar/releases/tag/v1.0.1",
                assetName: "StarBar-1.0.1.dmg",
                assetURL: "https://github.com/anglinb/StarBar/releases/download/v1.0.1/StarBar-1.0.1.dmg"
            ),
            statusCode: 200,
            url: releaseURL
        )
        let checker = StarBarUpdateChecker(currentVersion: "1.0.0", latestReleaseURL: releaseURL, session: session)

        let result = try await checker.checkForUpdates()

        guard case let .updateAvailable(release) = result else {
            return XCTFail("Expected an available update.")
        }

        XCTAssertEqual(release.version, "1.0.1")
        XCTAssertEqual(release.name, "StarBar 1.0.1")
        XCTAssertEqual(release.releaseNotes, "Fixed release checks.")
        XCTAssertEqual(release.htmlURL.absoluteString, "https://github.com/anglinb/StarBar/releases/tag/v1.0.1")
        XCTAssertEqual(release.downloadURL.absoluteString, "https://github.com/anglinb/StarBar/releases/download/v1.0.1/StarBar-1.0.1.dmg")
        XCTAssertEqual(session.lastRequest?.value(forHTTPHeaderField: "Accept"), "application/vnd.github+json")
    }

    func testEqualPublicReleaseIsUpToDate() async throws {
        let releaseURL = try XCTUnwrap(URL(string: "https://api.github.com/repos/anglinb/StarBar/releases/latest"))
        let session = MockUpdateURLSession(
            data: releaseJSON(
                tagName: "v1.0.0",
                name: "StarBar 1.0.0",
                body: "Initial release.",
                htmlURL: "https://github.com/anglinb/StarBar/releases/tag/v1.0.0"
            ),
            statusCode: 200,
            url: releaseURL
        )
        let checker = StarBarUpdateChecker(currentVersion: "1.0.0", latestReleaseURL: releaseURL, session: session)

        let result = try await checker.checkForUpdates()

        XCTAssertEqual(result, .upToDate(currentVersion: "1.0.0"))
    }

    func testNoPublicReleaseMapsToFriendlyError() async throws {
        let releaseURL = try XCTUnwrap(URL(string: "https://api.github.com/repos/anglinb/StarBar/releases/latest"))
        let session = MockUpdateURLSession(data: Data("{}".utf8), statusCode: 404, url: releaseURL)
        let checker = StarBarUpdateChecker(currentVersion: "1.0.0", latestReleaseURL: releaseURL, session: session)

        do {
            _ = try await checker.checkForUpdates()
            XCTFail("Expected no public release error.")
        } catch let error as StarBarUpdateError {
            XCTAssertEqual(error, .noPublicRelease)
        }
    }

    func testSemanticVersionsCompareTagStrings() throws {
        let patch = try XCTUnwrap(SemanticVersion("v1.0.1"))
        let current = try XCTUnwrap(SemanticVersion("1.0.0"))
        let same = try XCTUnwrap(SemanticVersion("1.0"))

        XCTAssertGreaterThan(patch, current)
        XCTAssertEqual(same, current)
    }

    private func releaseJSON(
        tagName: String,
        name: String,
        body: String,
        htmlURL: String,
        assetName: String? = nil,
        assetURL: String? = nil
    ) -> Data {
        let assetsJSON: String
        if let assetName, let assetURL {
            assetsJSON = """
              "assets": [
                {
                  "name": "\(assetName)",
                  "browser_download_url": "\(assetURL)"
                }
              ]
            """
        } else {
            assetsJSON = """
              "assets": []
            """
        }

        return Data(
            """
            {
              "tag_name": "\(tagName)",
              "name": "\(name)",
              "body": "\(body)",
              "html_url": "\(htmlURL)",
              "draft": false,
              "prerelease": false,
            \(assetsJSON)
            }
            """.utf8
        )
    }
}

private final class MockUpdateURLSession: StarlinkURLSession {
    private let data: Data
    private let statusCode: Int
    private let url: URL
    private(set) var lastRequest: URLRequest?

    init(data: Data, statusCode: Int, url: URL) {
        self.data = data
        self.statusCode = statusCode
        self.url = url
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        lastRequest = request
        let response = HTTPURLResponse(
            url: url,
            statusCode: statusCode,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"]
        )!
        return (data, response)
    }
}
