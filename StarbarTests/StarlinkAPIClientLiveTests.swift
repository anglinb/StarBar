import XCTest
@testable import Starbar

final class StarlinkAPIClientLiveTests: XCTestCase {
    private func makeClient() throws -> StarlinkAPIClient {
        guard ProcessInfo.processInfo.environment["STARBAR_LIVE_TESTS"] == "1" else {
            throw XCTSkip("Set STARBAR_LIVE_TESTS=1 to run read-only tests against local Starlink hardware.")
        }

        return StarlinkAPIClient(timeoutSeconds: 8)
    }

    func testLiveDishStatus() async throws {
        let client = try makeClient()
        let status = try await readOnlyValue {
            try await client.fetchDishStatus()
        }

        XCTAssertFalse(status.hardwareVersion.isEmpty)
        XCTAssertFalse(status.softwareVersion.isEmpty)
        XCTAssertGreaterThanOrEqual(status.downlinkMbps, 0)
        XCTAssertGreaterThanOrEqual(status.uplinkMbps, 0)
    }

    func testLiveDishHistory() async throws {
        let client = try makeClient()
        let history = try await readOnlyValue {
            try await client.fetchHistorySummary()
        }

        XCTAssertGreaterThanOrEqual(history.latencySamples.count, 100)
        XCTAssertGreaterThanOrEqual(history.pingSuccessSamples.count, 100)
        XCTAssertNotNil(history.pingSuccessPercent)
    }

    func testLiveObstructionMap() async throws {
        let client = try makeClient()
        let map = try await readOnlyValue {
            try await client.fetchObstructionMap()
        }

        XCTAssertGreaterThan(map.coveragePercent, 0)
        XCTAssertGreaterThanOrEqual(map.obstructedPercent, 0)
        XCTAssertFalse(map.cells.isEmpty)
    }

    func testLiveRouterStatusAndClients() async throws {
        let client = try makeClient()
        let status = try await readOnlyValue {
            try await client.fetchRouterStatus()
        }
        let clients = try await readOnlyValue {
            try await client.fetchRouterClients()
        }
        let config = try await readOnlyValue {
            try await client.fetchRouterConfig()
        }

        XCTAssertFalse(status.hardwareVersion.isEmpty)
        XCTAssertGreaterThanOrEqual(status.clientCount, 0)
        XCTAssertGreaterThanOrEqual(clients.count, 1)
        XCTAssertTrue(config.setupComplete)
        XCTAssertFalse(config.ssids.isEmpty)
    }

    func testLiveSnapshotAllowsPartialTelemetry() async throws {
        let client = try makeClient()
        let snapshot = await client.fetchSnapshot(includeObstructionMap: true)

        XCTAssertNotNil(snapshot.refreshedAt)
        if snapshot.dishStatus == nil, snapshot.routerStatus == nil, snapshot.errors.allSatisfy(isSkippableLiveError) {
            throw XCTSkip(snapshot.errors.joined(separator: "\n"))
        }
        XCTAssertTrue(snapshot.dishStatus != nil || snapshot.routerStatus != nil)
    }

    private func readOnlyValue<T>(_ operation: () async throws -> T) async throws -> T {
        do {
            return try await operation()
        } catch let error as StarlinkAPIError where error.shouldSkipLiveTest {
            throw XCTSkip(error.localizedDescription)
        } catch {
            throw error
        }
    }

    private func isSkippableLiveError(_ message: String) -> Bool {
        let lowercased = message.lowercased()
        return lowercased.contains("no such file")
            || lowercased.contains("executable file not found")
            || lowercased.contains("failed to dial")
            || lowercased.contains("connection refused")
            || lowercased.contains("deadline exceeded")
            || lowercased.contains("context deadline exceeded")
            || lowercased.contains("operation timed out")
    }
}

private extension StarlinkAPIError {
    var shouldSkipLiveTest: Bool {
        switch self {
        case .grpcurlUnavailable:
            return true
        case let .grpcurlFailed(_, _, _, message):
            let lowercased = message.lowercased()
            return lowercased.contains("no such file")
                || lowercased.contains("executable file not found")
                || lowercased.contains("failed to dial")
                || lowercased.contains("connection refused")
                || lowercased.contains("deadline exceeded")
                || lowercased.contains("context deadline exceeded")
                || lowercased.contains("operation timed out")
        case .permissionDenied, .unimplemented, .invalidJSON, .missingResponseKey:
            return false
        }
    }
}
