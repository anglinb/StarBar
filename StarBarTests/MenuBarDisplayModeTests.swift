import AppKit
import XCTest
@testable import StarBar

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

    @MainActor
    func testDemoModeAddsMenuBarBadgeWidth() {
        let snapshot = StarlinkSnapshot.sample
        let liveWidth = StatusBarController.menuBarWidth(for: snapshot, mode: .latency)
        let demoWidth = StatusBarController.menuBarWidth(for: snapshot, mode: .latency, isDemoMode: true)

        XCTAssertEqual(demoWidth, liveWidth + StatusBarController.demoMenuBarBadgeWidth + StatusBarController.demoMenuBarBadgeGap)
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

    func testPingMenuBarColorBandThresholds() {
        XCTAssertEqual(PingMenuBarColorBand.band(forPingSuccessPercent: 100), .good)
        XCTAssertEqual(PingMenuBarColorBand.band(forPingSuccessPercent: 96), .good)
        XCTAssertEqual(PingMenuBarColorBand.band(forPingSuccessPercent: 95.9), .warning)
        XCTAssertEqual(PingMenuBarColorBand.band(forPingSuccessPercent: 90.1), .warning)
        XCTAssertEqual(PingMenuBarColorBand.band(forPingSuccessPercent: 90), .poor)
        XCTAssertEqual(PingMenuBarColorBand.band(forPingSuccessPercent: nil), .unavailable)
        XCTAssertEqual(PingMenuBarColorBand.band(forPingSuccessPercent: .nan), .unavailable)
    }

    func testEventsMenuBarModeShowsRecentOutageCount() {
        var snapshot = StarlinkSnapshot.sample

        XCTAssertEqual(snapshot.menuBarTitle(mode: .events), "3 events")

        snapshot.history?.events = [StarlinkEvent.sampleEvents[0]]
        XCTAssertEqual(snapshot.menuBarTitle(mode: .events), "1 event")

        snapshot.history = nil
        XCTAssertEqual(snapshot.menuBarTitle(mode: .events), "-- events")
    }

    @MainActor
    func testLatencyAndPingStackedMenuBarTitlesAreLeftAligned() {
        let snapshot = StarlinkSnapshot.sample
        let titles: [(mode: MenuBarDisplayMode, title: String)] = [
            (.latency, snapshot.stackedLatencyMenuBarTitle),
            (.ping, snapshot.stackedPingMenuBarTitle)
        ]

        for item in titles {
            let title = StatusBarController.stackedMenuBarTitle(item.title, mode: item.mode)
            let paragraphStyle = title.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle

            XCTAssertEqual(paragraphStyle?.alignment, .left)
        }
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

    func testStoredOrderAllowsFewerThanDefaultModes() {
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

        MenuBarDisplayMode.storedOrder = [.latency]
        XCTAssertEqual(MenuBarDisplayMode.storedOrder, [.latency])

        MenuBarDisplayMode.storedOrder = [.power, .events]
        XCTAssertEqual(MenuBarDisplayMode.storedOrder, [.power, .events])
    }

    func testNormalizingMenuBarOrderDoesNotPadNonEmptySelections() {
        XCTAssertEqual(MenuBarDisplayMode.normalizedMenuBarOrder([.latency]), [.latency])
        XCTAssertEqual(MenuBarDisplayMode.normalizedMenuBarOrder([.power, .events]), [.power, .events])
        XCTAssertEqual(MenuBarDisplayMode.normalizedMenuBarOrder([.power, .power]), [.power])
        XCTAssertEqual(MenuBarDisplayMode.normalizedMenuBarOrder([]), MenuBarDisplayMode.defaultOrder)
    }

    func testTogglingMenuBarOrderAddsUncheckedMode() {
        XCTAssertEqual(
            MenuBarDisplayMode.toggledMenuBarOrder(.power, in: [.latency, .ping]),
            [.latency, .ping, .power]
        )
    }

    func testTogglingMenuBarOrderRemovesCheckedMode() {
        XCTAssertEqual(
            MenuBarDisplayMode.toggledMenuBarOrder(.latency, in: [.latency, .ping, .power]),
            [.ping, .power]
        )
    }

    func testTogglingMenuBarOrderKeepsLastVisibleMode() {
        XCTAssertEqual(
            MenuBarDisplayMode.toggledMenuBarOrder(.latency, in: [.latency]),
            [.latency]
        )
    }

    func testTogglingMenuBarOrderIgnoresNonMenuBarMode() {
        XCTAssertEqual(
            MenuBarDisplayMode.toggledMenuBarOrder(.satellite, in: [.latency, .ping]),
            [.latency, .ping]
        )
    }

    func testStoredOrderPostsScopedChangeNotification() {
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

        let expectation = expectation(description: "menu bar display modes changed")
        let token = NotificationCenter.default.addObserver(
            forName: MenuBarDisplayMode.didChangeNotification,
            object: nil,
            queue: nil
        ) { _ in
            expectation.fulfill()
        }
        defer {
            NotificationCenter.default.removeObserver(token)
        }

        MenuBarDisplayMode.storedOrder = [.events]

        wait(for: [expectation], timeout: 1)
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

    func testStoredMenuBarOrderMapsToLeftToRightVisualPositions() {
        let storedOrder: [MenuBarDisplayMode] = [.status, .latency, .throughput, .ping, .events]

        XCTAssertEqual(
            MenuBarDisplayMode.visualMenuBarOrder(from: storedOrder),
            [.events, .ping, .throughput, .latency, .status]
        )
        XCTAssertEqual(MenuBarDisplayMode.visualMenuBarPosition(of: .events, in: storedOrder), 1)
        XCTAssertEqual(MenuBarDisplayMode.visualMenuBarPosition(of: .status, in: storedOrder), 5)
        XCTAssertEqual(
            MenuBarDisplayMode.storedMenuBarOrder(fromVisualOrder: [.events, .ping, .throughput, .latency, .status]),
            storedOrder
        )
    }

    func testTrackedSatelliteMapperNormalizesFutureSatelliteField() {
        let status: [String: Any] = [
            "activeSatelliteId": 12345
        ]

        XCTAssertEqual(StarlinkMapper.mapTrackedSatellite(status), "SAT 12345")
    }
}
