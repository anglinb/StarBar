import XCTest
@testable import Starbar

final class StarbarTests: XCTestCase {
    func testAppInfoDefaults() {
        XCTAssertEqual(AppInfo.displayName, "Starbar")
        XCTAssertEqual(AppInfo.statusIconName, "star.fill")
        XCTAssertEqual(AppInfo.bundleIdentifier, "com.brian.starbar")
    }

    @MainActor
    func testNativeSpeedTestCompletesWithInjectedRunner() async throws {
        let store = StarbarStore(speedTestRunner: StubSpeedTestRunner())

        store.startNativeSpeedTest()

        for _ in 0..<20 where store.nativeSpeedTest.phase != .complete {
            try await Task.sleep(for: .milliseconds(10))
        }

        XCTAssertEqual(store.nativeSpeedTest.phase, .complete)
        XCTAssertEqual(store.nativeSpeedTest.result?.serverLabel, "Stub")
        XCTAssertEqual(store.nativeSpeedTest.result?.downloadMbps, 123)
        XCTAssertEqual(store.nativeSpeedTest.result?.uploadMbps, 45)
        XCTAssertEqual(store.nativeSpeedTest.result?.latencyMs, 12)
    }
}

private struct StubSpeedTestRunner: NativeSpeedTestRunning {
    var serverLabel: String { "Stub" }

    func run(progress: @Sendable @escaping (NativeSpeedTestPhase) async -> Void) async throws -> NativeSpeedTestResult {
        await progress(.starting)
        await progress(.running)
        return NativeSpeedTestResult(
            startedAt: Date(),
            completedAt: Date(),
            latencyMs: 12,
            downloadMbps: 123,
            uploadMbps: 45,
            serverLabel: serverLabel,
            error: nil
        )
    }
}
