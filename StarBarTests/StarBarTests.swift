import XCTest
@testable import StarBar

final class StarBarTests: XCTestCase {
    func testAppInfoDefaults() {
        XCTAssertEqual(AppInfo.displayName, "StarBar")
        XCTAssertEqual(AppInfo.statusIconName, "star.fill")
        XCTAssertEqual(AppInfo.bundleIdentifier, "com.brian.starbar")
        XCTAssertFalse(AppInfo.version.isEmpty)
        XCTAssertFalse(AppInfo.buildNumber.isEmpty)
    }

    func testStarlinkSpeedTestConfigurationMatchesAndroidDefaults() throws {
        let configuration = StarlinkSpeedTestConfiguration.androidDefault

        XCTAssertEqual(configuration.clientDownloadTarget.absoluteString, "https://speedtest.tibro.space/app-250MB.bin")
        XCTAssertEqual(configuration.clientUploadTarget.absoluteString, "https://speedtest.tibro.space/app-250MB.bin")
        XCTAssertEqual(configuration.clientDownloadDuration.components.seconds, 10)
        XCTAssertEqual(configuration.clientUploadDuration.components.seconds, 10)
        XCTAssertEqual(configuration.clientDownloadStreams, 8)
        XCTAssertEqual(configuration.clientUploadStreams, 3)
        XCTAssertEqual(configuration.uploadFileSize, 25_165_824)
        XCTAssertEqual(configuration.wifiDownloadDuration.components.seconds, 15)
        XCTAssertEqual(configuration.wifiUploadDuration.components.seconds, 15)
        XCTAssertEqual(configuration.wifiDownloadStreams, 8)
        XCTAssertEqual(configuration.wifiUploadStreams, 8)
        XCTAssertEqual(StarlinkSpeedTestConfiguration.wifiSpeedEndpoint(routerHost: "192.168.1.1")?.absoluteString, "http://192.168.1.1:80/speedtest")
    }

    @MainActor
    func testNativeSpeedTestCompletesWithInjectedRunner() async throws {
        let store = StarBarStore(speedTestRunner: StubSpeedTestRunner())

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

    func testRouterSpeedTestRunnerUsesRouterNativeValues() async throws {
        let runner = StarlinkRouterSpeedTestRunner(
            client: StubRouterSpeedTestClient(),
            pollInterval: .milliseconds(1),
            timeout: .seconds(1)
        )

        let result = try await runner.run { _ in }

        XCTAssertEqual(result.serverLabel, "Starlink")
        XCTAssertEqual(result.downloadMbps, 267)
        XCTAssertEqual(result.uploadMbps, 21)
        XCTAssertEqual(result.latencyMs, 21)
    }

    func testDemoClientBuildsCompleteSnapshot() async {
        let client = StarlinkDemoClient()
        let snapshot = await client.fetchSnapshot(includeObstructionMap: true)

        XCTAssertNotNil(snapshot.dishStatus)
        XCTAssertNotNil(snapshot.history)
        XCTAssertNotNil(snapshot.obstructionMap)
        XCTAssertNotNil(snapshot.routerStatus)
        XCTAssertFalse(snapshot.routerClients.isEmpty)
        XCTAssertNotNil(snapshot.routerConfig)
        XCTAssertNotNil(snapshot.dishDeviceInfo)
        XCTAssertNotNil(snapshot.routerDeviceInfo)
        XCTAssertFalse(snapshot.routerNetworkInterfaces.isEmpty)
        XCTAssertFalse(snapshot.routerRadioStats.isEmpty)
        XCTAssertNotNil(snapshot.routerSpeedtestStatus)
        XCTAssertNotNil(snapshot.routerClientHistory)
        XCTAssertNotNil(snapshot.routerGuestInfo)
        XCTAssertTrue(snapshot.errors.isEmpty)
    }

    func testDemoClientHistoryHasBurstyChartMovement() async throws {
        let client = StarlinkDemoClient()
        let history = try await client.fetchHistorySummary()

        XCTAssertGreaterThan(history.latencySamples.range, 20)
        XCTAssertGreaterThan(history.downloadSamplesMbps.range, 80)
        XCTAssertGreaterThan(history.powerSamplesWatts.range, 10)
        XCTAssertLessThan(history.pingSuccessSamples.min() ?? 1, 0.98)
    }
}

private struct StubSpeedTestRunner: NativeSpeedTestRunning {
    var serverLabel: String { "Stub" }

    func run(progress: @Sendable @escaping (NativeSpeedTestProgress) async -> Void) async throws -> NativeSpeedTestResult {
        await progress(NativeSpeedTestProgress(phase: .starting))
        await progress(NativeSpeedTestProgress(phase: .running))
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

private extension Array where Element == Double {
    var range: Double {
        guard let min = min(), let max = max() else {
            return 0
        }
        return max - min
    }
}

private actor StubRouterSpeedTestClient: StarlinkClient {
    func fetchDishStatus() async throws -> DishStatus {
        .sample
    }

    func fetchHistorySummary() async throws -> HistorySummary {
        .sample
    }

    func fetchObstructionMap() async throws -> StarBarObstructionMap {
        .sample
    }

    func fetchDishDeviceInfo() async throws -> StarlinkDeviceInfo {
        .sampleDish
    }

    func fetchRouterStatus() async throws -> RouterStatus {
        var status = RouterStatus.sample
        status.popPingLatencyMs = 21
        return status
    }

    func fetchRouterClients() async throws -> [RouterClient] {
        RouterClient.sampleClients
    }

    func fetchRouterConfig() async throws -> RouterConfig {
        .sample
    }

    func fetchRouterDeviceInfo() async throws -> StarlinkDeviceInfo {
        .sampleRouter
    }

    func fetchRouterNetworkInterfaces() async throws -> [RouterNetworkInterface] {
        RouterNetworkInterface.sampleInterfaces
    }

    func fetchRouterRadioStats() async throws -> [RouterRadioStats] {
        RouterRadioStats.sampleStats
    }

    func fetchRouterSpeedtestStatus() async throws -> RouterSpeedtestStatus {
        RouterSpeedtestStatus(
            id: "85F065AA",
            state: nil,
            running: false,
            downloadMbps: 267,
            uploadMbps: 21,
            downloadSamplesMbps: [231, 246, 267],
            uploadSamplesMbps: [19, 21],
            error: nil
        )
    }

    func startRouterSpeedtest() async throws -> RouterSpeedtestStatus? {
        RouterSpeedtestStatus(
            id: "85F065AA",
            state: nil,
            running: true,
            downloadMbps: nil,
            uploadMbps: nil,
            downloadSamplesMbps: [],
            uploadSamplesMbps: [],
            error: nil
        )
    }

    func fetchRouterClientHistory() async throws -> RouterClientHistory {
        .sample
    }

    func fetchRouterGuestInfo() async throws -> RouterGuestInfo {
        .sample
    }

    func fetchSnapshot(includeObstructionMap: Bool) async -> StarlinkSnapshot {
        .sample
    }
}
