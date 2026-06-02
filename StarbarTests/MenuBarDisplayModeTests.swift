import XCTest
@testable import Starbar

final class MenuBarDisplayModeTests: XCTestCase {
    func testLatencyMenuBarModeUsesLatestLatency() {
        let snapshot = StarlinkSnapshot.sample

        XCTAssertEqual(snapshot.menuBarTitle(mode: .latency), "24 ms")
        XCTAssertEqual(snapshot.stackedLatencyMenuBarTitle, "LATENCY\n24 ms")
    }

    func testThroughputMenuBarModeUsesLiveDownUpRates() {
        let snapshot = StarlinkSnapshot.sample

        XCTAssertEqual(snapshot.menuBarTitle(mode: .throughput), "↓ 39 KB/s ↑ 11 KB/s")
        XCTAssertEqual(snapshot.stackedThroughputMenuBarTitle, "↑\t 11\tKB/s\n↓\t 39\tKB/s")
    }

    func testStackedThroughputMenuBarTitleAlignsAmountsAndUnits() {
        var history = HistorySummary.sample
        history.currentUploadMbps = 0.304
        history.currentDownloadMbps = 8.0

        var snapshot = StarlinkSnapshot.sample
        snapshot.history = history

        XCTAssertEqual(snapshot.stackedThroughputMenuBarTitle, "↑\t 38\tKB/s\n↓\t1.0\tMB/s")
    }

    @MainActor
    func testThroughputMenuBarCanShowActiveSpeedTestValues() {
        let state = NativeSpeedTestState(
            phase: .running,
            result: NativeSpeedTestResult(
                startedAt: Date(),
                completedAt: nil,
                latencyMs: 12,
                downloadMbps: 123,
                uploadMbps: 45,
                serverLabel: "Starlink",
                error: nil
            )
        )

        XCTAssertEqual(
            StatusBarController.speedTestMenuBarTitle(for: state),
            "↓\t123\tMbps\n↑\t 45\tMbps\nP\t 12\tms"
        )
    }

    @MainActor
    func testThroughputMenuBarIgnoresIdleSpeedTestState() {
        XCTAssertNil(StatusBarController.speedTestMenuBarTitle(for: .idle))
    }

    func testThroughputMenuBarModeDoesNotUseBytesUnit() {
        var history = HistorySummary.sample
        history.currentUploadMbps = 0.001
        history.currentDownloadMbps = 0

        var snapshot = StarlinkSnapshot.sample
        snapshot.history = history

        XCTAssertEqual(snapshot.stackedThroughputMenuBarTitle, "↑\t  0\tKB/s\n↓\t  0\tKB/s")
    }

    func testSatelliteMenuBarModeFallsBackWhenLocalTelemetryHasNoSatellite() {
        let snapshot = StarlinkSnapshot.sample

        XCTAssertEqual(snapshot.menuBarTitle(mode: .satellite), "Satellite --")
        XCTAssertEqual(snapshot.satelliteMenuBarDetail, "Not exposed by local Starlink telemetry yet")
    }

    func testPingAndPowerMenuBarModesUseHistory() {
        let snapshot = StarlinkSnapshot.sample

        XCTAssertEqual(snapshot.menuBarTitle(mode: .ping), "99.8%")
        XCTAssertEqual(snapshot.stackedPingMenuBarTitle, "PING\n99.8%")
        XCTAssertEqual(snapshot.menuBarTitle(mode: .power), "21 W")
    }

    func testEventsMenuBarModeShowsRecentOutageCount() {
        var snapshot = StarlinkSnapshot.sample

        XCTAssertEqual(snapshot.menuBarTitle(mode: .events), "3 events")

        snapshot.history?.events = [StarlinkEvent.sampleEvents[0]]
        XCTAssertEqual(snapshot.menuBarTitle(mode: .events), "1 event")

        snapshot.history = nil
        XCTAssertEqual(snapshot.menuBarTitle(mode: .events), "-- events")
    }

    func testMenuBarModesDeepLinkToMatchingScreens() {
        XCTAssertEqual(MenuBarDisplayMode.status.destinationScreen, .home)
        XCTAssertEqual(MenuBarDisplayMode.latency.destinationScreen, .latency)
        XCTAssertEqual(MenuBarDisplayMode.throughput.destinationScreen, .throughput)
        XCTAssertEqual(MenuBarDisplayMode.ping.destinationScreen, .pingSuccess)
        XCTAssertEqual(MenuBarDisplayMode.events.destinationScreen, .events)
        XCTAssertEqual(MenuBarDisplayMode.power.destinationScreen, .powerDraw)
        XCTAssertEqual(MenuBarDisplayMode.satellite.destinationScreen, .hardware)
    }

    func testStoredOrderPreservesUserOrderingAndRemovesDuplicates() {
        let defaults = UserDefaults.standard
        let previousSingle = defaults.string(forKey: MenuBarDisplayMode.storageKey)
        let previousOrder = defaults.string(forKey: MenuBarDisplayMode.orderedStorageKey)
        defer {
            if let previousSingle {
                defaults.set(previousSingle, forKey: MenuBarDisplayMode.storageKey)
            } else {
                defaults.removeObject(forKey: MenuBarDisplayMode.storageKey)
            }
            if let previousOrder {
                defaults.set(previousOrder, forKey: MenuBarDisplayMode.orderedStorageKey)
            } else {
                defaults.removeObject(forKey: MenuBarDisplayMode.orderedStorageKey)
            }
        }

        MenuBarDisplayMode.storedOrder = [.throughput, .latency, .throughput, .ping]

        XCTAssertEqual(MenuBarDisplayMode.storedOrder, [.throughput, .latency, .ping])
        XCTAssertEqual(MenuBarDisplayMode.stored, .throughput)
    }

    func testStoredOrderExcludesSatelliteMenuBarMode() {
        let defaults = UserDefaults.standard
        let previousSingle = defaults.string(forKey: MenuBarDisplayMode.storageKey)
        let previousOrder = defaults.string(forKey: MenuBarDisplayMode.orderedStorageKey)
        defer {
            if let previousSingle {
                defaults.set(previousSingle, forKey: MenuBarDisplayMode.storageKey)
            } else {
                defaults.removeObject(forKey: MenuBarDisplayMode.storageKey)
            }
            if let previousOrder {
                defaults.set(previousOrder, forKey: MenuBarDisplayMode.orderedStorageKey)
            } else {
                defaults.removeObject(forKey: MenuBarDisplayMode.orderedStorageKey)
            }
        }

        MenuBarDisplayMode.storedOrder = [.satellite, .throughput]

        XCTAssertEqual(MenuBarDisplayMode.storedOrder, [.throughput])
        XCTAssertEqual(MenuBarDisplayMode.stored, .throughput)

        MenuBarDisplayMode.storedOrder = [.satellite]

        XCTAssertEqual(MenuBarDisplayMode.storedOrder, MenuBarDisplayMode.defaultOrder)
        XCTAssertEqual(MenuBarDisplayMode.stored, .latency)
    }

    func testTrackedSatelliteMapperNormalizesFutureSatelliteField() {
        let status: [String: Any] = [
            "activeSatelliteId": 12345
        ]

        XCTAssertEqual(StarlinkMapper.mapTrackedSatellite(status), "SAT 12345")
    }
}
