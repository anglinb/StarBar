import Foundation
import XCTest
@testable import StarBar

final class StarlinkMapperTests: XCTestCase {
    func testHistorySummaryDerivesCoreMetrics() throws {
        let history = try fixtureObject("dish_get_history", key: "dishGetHistory")
        let summary = StarlinkMapper.mapHistorySummary(history)

        XCTAssertGreaterThanOrEqual(summary.latencySamples.count, 100)
        XCTAssertGreaterThanOrEqual(summary.pingSuccessPercent ?? 0, 0)
        XCTAssertGreaterThan(summary.events.count, 0)
        XCTAssertGreaterThan(summary.totalOutageSeconds, 0)
    }

    func testRouterClientMapperFindsWirelessDetails() throws {
        let root = try fixtureRoot("router_wifi_get_clients")
        let clients = root.object("wifiGetClients")?.array("clients")?.compactMap { $0 as? [String: Any] } ?? []
        let mapped = clients.map(StarlinkMapper.mapRouterClient)

        XCTAssertGreaterThanOrEqual(mapped.count, 1)
        XCTAssertTrue(mapped.contains { $0.interface == "RF_2GHZ" || $0.interface == "RF_5GHZ" })
    }

    func testObstructionMapUsesPolarSkyProjection() throws {
        let obstruction = try fixtureObject("dish_dish_get_obstruction_map", key: "dishGetObstructionMap")
        let map = StarlinkMapper.mapObstructionMap(obstruction)

        XCTAssertGreaterThan(map.coveragePercent, 0)
        XCTAssertGreaterThan(map.obstructedPercent, 0)
        XCTAssertGreaterThan(map.cells.count, 500)
        XCTAssertTrue(map.cells.contains { $0.severity < 0 })
        XCTAssertTrue(map.cells.contains { $0.severity >= 0.45 })
        XCTAssertTrue(map.cells.allSatisfy { sqrt($0.mapX * $0.mapX + $0.mapY * $0.mapY) <= 1.001 })
        XCTAssertLessThan(map.cells.map(\.azimuth).min() ?? 360, 5)
        XCTAssertGreaterThan(map.cells.map(\.azimuth).max() ?? 0, 355)
    }

    func testDishStatusMapsAlignmentTarget() throws {
        let status = try fixtureObject("dish_get_status", key: "dishGetStatus")
        let mapped = StarlinkMapper.mapDishStatus(status)

        XCTAssertEqual(mapped.attitudeEstimationState, "FILTER_CONVERGED")
        XCTAssertEqual(mapped.boresightAzimuthDeg ?? 0, 21.59688, accuracy: 0.0001)
        XCTAssertEqual(mapped.desiredBoresightElevationDeg ?? 0, 66.00461, accuracy: 0.0001)
        XCTAssertEqual(mapped.tiltAngleDeg ?? 0, 19.13982, accuracy: 0.0001)
        XCTAssertTrue(mapped.isMisaligned)
    }

    func testNewRouterTelemetryMappers() {
        let deviceInfo = StarlinkMapper.mapDeviceInfo([
            "id": "Router-1",
            "hardwareVersion": "v4",
            "softwareVersion": "2026.05.08",
            "countryCode": "US",
            "bootcount": 12,
            "hardwareIndex": "ROUTER_MINI_COHOUSED_1",
            "dishCohoused": true
        ])
        XCTAssertEqual(deviceInfo.id, "Router-1")
        XCTAssertEqual(deviceInfo.bootCount, 12)
        XCTAssertEqual(deviceInfo.hardwareIndex, "ROUTER_MINI_COHOUSED_1")
        XCTAssertEqual(deviceInfo.dishCohoused, true)

        let radio = StarlinkMapper.mapRouterRadioStats([
            "band": "RF_5GHZ",
            "rxStats": ["bytes": "1134641441", "packets": "3107352", "frameErrors": "2651670"],
            "txStats": ["bytes": "495184924", "packets": "4305297"],
            "thermalStatus": ["temp2": 48, "dutyCycle": 100],
            "antennaStatus": ["rssi1": -72, "rssi2": -66, "rssi3": -71, "rssi4": "NaN"]
        ])
        XCTAssertEqual(radio.bandLabel, "5 GHz")
        XCTAssertEqual(radio.rxBytes, 1_134_641_441)
        XCTAssertEqual(radio.frameErrors, 2_651_670)
        XCTAssertEqual(radio.rssiValues.count, 3)
        XCTAssertEqual(Int(radio.averageRssi?.rounded() ?? 0), -70)

        let history = StarlinkMapper.mapRouterClientHistory([
            "current": "51257",
            "txThroughputMbps": [0, 0.2, 0.4],
            "rxThroughputMbps": [0.1, 1.2, 0.3]
        ])
        XCTAssertEqual(history.latestTxMbps, 0.4)
        XCTAssertEqual(history.latestRxMbps, 0.3)

        let guest = StarlinkMapper.mapRouterGuestInfo([
            "isOnline": true,
            "routerHardwareVersion": "v4",
            "dishHardwareVersion": "mini1_prod2"
        ])
        XCTAssertTrue(guest.isOnline)
        XCTAssertEqual(guest.routerHardwareVersion, "v4")

        let speedtest = StarlinkMapper.mapRouterSpeedtestStatus([
            "running": true,
            "id": 955577223,
            "down": ["throughputsMbps": [75.7, 147.3, 153.3]],
            "up": ["throughputsMbps": [18.2, 28.9]]
        ])
        XCTAssertTrue(speedtest.running)
        XCTAssertEqual(speedtest.id, "955577223")
        XCTAssertEqual(speedtest.downloadMbps, 153.3)
        XCTAssertEqual(speedtest.uploadMbps, 28.9)
        XCTAssertEqual(speedtest.downloadSamplesMbps.count, 3)
    }

    func testNetworkInterfaceMapperCapturesTrafficAndAddresses() {
        let networkInterface = StarlinkMapper.mapRouterNetworkInterface([
            "name": "br-lan",
            "up": true,
            "macAddress": "74:24:9f:11:f6:bc",
            "ipv4Addresses": ["192.168.1.1/24"],
            "rxStats": ["bytes": "11939431310"],
            "txStats": ["bytes": "661314711"],
            "bridge": ["memberNames": ["eth0", "ra0", "rax0"]]
        ])

        XCTAssertEqual(networkInterface.name, "br-lan")
        XCTAssertTrue(networkInterface.up)
        XCTAssertEqual(networkInterface.ipv4Addresses.first, "192.168.1.1/24")
        XCTAssertEqual(networkInterface.rxBytes, 11_939_431_310)
        XCTAssertEqual(networkInterface.kindLabel, "Bridge")
        XCTAssertEqual(networkInterface.bridgeMembers.count, 3)
    }

    private func fixtureObject(_ name: String, key: String) throws -> [String: Any] {
        let root = try fixtureRoot(name)
        return try XCTUnwrap(root.object(key))
    }

    private func fixtureRoot(_ name: String) throws -> [String: Any] {
        let file = URL(fileURLWithPath: #filePath)
        let testsRoot = file
            .deletingLastPathComponent()
        let path = testsRoot
            .appendingPathComponent("Fixtures/StarlinkGrpcurl/\(name).json")
        let data = try Data(contentsOf: path)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }
}
