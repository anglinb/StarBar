import Foundation
import Darwin

enum StarbarHealth: String, Sendable {
    case healthy
    case degraded
    case offline
    case unavailable

    var title: String {
        switch self {
        case .healthy: "Online"
        case .degraded: "Degraded"
        case .offline: "Offline"
        case .unavailable: "Unavailable"
        }
    }
}

private struct MenuBarThroughputValue {
    var amount: String
    var unit: String

    var formatted: String {
        "\(amount) \(unit)"
    }
}

struct DishStatus: Equatable, Sendable {
    var hardwareVersion: String
    var softwareVersion: String
    var uptimeSeconds: TimeInterval?
    var disablementCode: String
    var alerts: [String]
    var downlinkMbps: Double
    var uplinkMbps: Double
    var popPingLatencyMs: Double?
    var obstructionFraction: Double?
    var timeObstructed: Double?
    var avgProlongedObstructionDurationS: Double?
    var avgProlongedObstructionIntervalS: Double?
    var boresightAzimuthDeg: Double?
    var boresightElevationDeg: Double?
    var connectedRouterCount: Int
    var trackedSatellite: String?

    var isObstructed: Bool {
        alerts.contains("obstructed") || (obstructionFraction ?? 0) > 0.05 || (timeObstructed ?? 0) > 0.001
    }

    var statusTitle: String {
        if disablementCode != "OKAY" {
            return disablementCode.replacingOccurrences(of: "_", with: " ").capitalized
        }
        if isObstructed {
            return "Obstructed"
        }
        if !alerts.isEmpty {
            return alerts.first?.replacingOccurrences(of: "_", with: " ").capitalized ?? "Alert"
        }
        return "Online"
    }

    static let sample = DishStatus(
        hardwareVersion: "mini1_prod2",
        softwareVersion: "2026.05.11.mr80032.1",
        uptimeSeconds: 41491,
        disablementCode: "OKAY",
        alerts: ["obstructed"],
        downlinkMbps: 11.1,
        uplinkMbps: 0.26,
        popPingLatencyMs: 19.4,
        obstructionFraction: 0.3096,
        timeObstructed: 0.004,
        avgProlongedObstructionDurationS: 1.03,
        avgProlongedObstructionIntervalS: 345.6,
        boresightAzimuthDeg: nil,
        boresightElevationDeg: nil,
        connectedRouterCount: 1,
        trackedSatellite: nil
    )
}

struct HistorySummary: Equatable, Sendable {
    var pingSuccessPercent: Double?
    var medianLatencyMs: Double?
    var latestLatencyMs: Double?
    var averagePowerWatts: Double?
    var currentDownloadMbps: Double?
    var currentUploadMbps: Double?
    var latencySamples: [Double]
    var pingSuccessSamples: [Double]
    var downloadSamplesMbps: [Double]
    var uploadSamplesMbps: [Double]
    var powerSamplesWatts: [Double]
    var events: [StarlinkEvent]

    var totalOutageSeconds: Double {
        events.reduce(0) { $0 + $1.durationSeconds }
    }

    var longestEventSeconds: Double {
        events.map(\.durationSeconds).max() ?? 0
    }

    var mostCommonEventTitle: String {
        let grouped = Dictionary(grouping: events, by: \.title)
        return grouped.max { $0.value.count < $1.value.count }?.key ?? "None"
    }

    static let sample = HistorySummary(
        pingSuccessPercent: 99.8,
        medianLatencyMs: 20,
        latestLatencyMs: 24,
        averagePowerWatts: 21,
        currentDownloadMbps: 0.31,
        currentUploadMbps: 0.09,
        latencySamples: [18, 19, 21, 20, 23, 19, 20, 24, 21, 20],
        pingSuccessSamples: [1, 1, 0.998, 1, 0.997, 1, 1, 0.999],
        downloadSamplesMbps: [0.1, 0.2, 2.8, 0.4, 0.2, 0.31],
        uploadSamplesMbps: [0.05, 0.1, 0.08, 2.31, 0.09],
        powerSamplesWatts: [21, 22, 20, 24, 21, 22, 21],
        events: StarlinkEvent.sampleEvents
    )
}

struct StarlinkEvent: Identifiable, Equatable, Sendable {
    var id: String
    var startedAt: Date?
    var durationSeconds: Double
    var reason: String
    var severity: String
    var source: String

    var title: String {
        switch reason {
        case "EVENT_REASON_OUTAGE_OBSTRUCTED": "Obstructed"
        case "EVENT_REASON_OUTAGE_NO_PINGS": "Network interruption"
        case "EVENT_REASON_OUTAGE_NO_DOWNLINK": "Unable to reach satellite"
        case "EVENT_REASON_OUTAGE_SKY_SEARCH": "Sky search"
        case "EVENT_REASON_OUTAGE_BOOTING": "Booting"
        case "EVENT_REASON_OUTAGE_UNKNOWN": "Unknown outage"
        default:
            reason
                .replacingOccurrences(of: "EVENT_REASON_OUTAGE_", with: "")
                .replacingOccurrences(of: "_", with: " ")
                .capitalized
        }
    }

    var severityRank: Int {
        switch severity {
        case "EVENT_SEVERITY_ERROR": 3
        case "EVENT_SEVERITY_WARNING": 2
        case "EVENT_SEVERITY_ADVISORY": 1
        default: 0
        }
    }

    var sourceGroup: StarlinkEventSourceGroup {
        switch source.lowercased() {
        case let value where value.contains("router"):
            .router
        case let value where value.contains("device"):
            .device
        default:
            .starlink
        }
    }

    var explanation: String {
        switch reason {
        case "EVENT_REASON_OUTAGE_OBSTRUCTED":
            "Starlink encountered an obstruction while talking to satellites. A clearer sky view should reduce these interruptions."
        case "EVENT_REASON_OUTAGE_NO_PINGS":
            "The internet gateway stopped responding briefly. Short interruptions may not be noticeable, but repeated drops are worth watching."
        case "EVENT_REASON_OUTAGE_NO_DOWNLINK":
            "Starlink could not establish or maintain a satellite link during this event."
        case "EVENT_REASON_OUTAGE_SKY_SEARCH":
            "Starlink was searching for satellites to connect to."
        case "EVENT_REASON_OUTAGE_BOOTING":
            "Starlink was booting or reconnecting."
        default:
            "Starlink reported this outage event in the local history feed."
        }
    }

    static let sampleEvents = [
        StarlinkEvent(
            id: "sample-1",
            startedAt: Date().addingTimeInterval(-120),
            durationSeconds: 2,
            reason: "EVENT_REASON_OUTAGE_NO_PINGS",
            severity: "EVENT_SEVERITY_WARNING",
            source: "Dish"
        ),
        StarlinkEvent(
            id: "sample-2",
            startedAt: Date().addingTimeInterval(-320),
            durationSeconds: 11,
            reason: "EVENT_REASON_OUTAGE_OBSTRUCTED",
            severity: "EVENT_SEVERITY_WARNING",
            source: "Dish"
        ),
        StarlinkEvent(
            id: "sample-3",
            startedAt: Date().addingTimeInterval(-640),
            durationSeconds: 8,
            reason: "EVENT_REASON_OUTAGE_SKY_SEARCH",
            severity: "EVENT_SEVERITY_WARNING",
            source: "Dish"
        )
    ]
}

enum StarlinkEventSourceGroup: String, CaseIterable, Identifiable, Sendable {
    case starlink
    case router
    case device

    var id: String { rawValue }

    var title: String {
        switch self {
        case .starlink: "Starlink"
        case .router: "Router"
        case .device: "Device"
        }
    }

    var detail: String {
        switch self {
        case .starlink: "Connection to satellites"
        case .router: "Local network"
        case .device: "Individual devices"
        }
    }
}

struct RouterStatus: Equatable, Sendable {
    var hardwareVersion: String
    var softwareVersion: String
    var uptimeSeconds: TimeInterval?
    var pingLatencyMs: Double?
    var dishPingLatencyMs: Double?
    var popPingLatencyMs: Double?
    var clientCount: Int
    var activeLeaseCount: Int
    var setupComplete: Bool
    var dishDisablementCode: String

    static let sample = RouterStatus(
        hardwareVersion: "v4",
        softwareVersion: "2026.05.08.mr76937",
        uptimeSeconds: 41495,
        pingLatencyMs: 23.2,
        dishPingLatencyMs: 0.5,
        popPingLatencyMs: 27.8,
        clientCount: 4,
        activeLeaseCount: 3,
        setupComplete: true,
        dishDisablementCode: "OKAY"
    )
}

struct RouterClient: Identifiable, Equatable, Sendable {
    var id: String
    var name: String
    var ipAddress: String?
    var macAddress: String?
    var interface: String
    var role: String
    var signalStrengthDbm: Double?
    var snrDb: Double?
    var rxRateMbps: Double?
    var txRateMbps: Double?
    var channelWidthMhz: Double?
    var active: Bool
    var dhcpLeaseActive: Bool

    var interfaceLabel: String {
        switch interface {
        case "RF_2GHZ": "2.4 GHz"
        case "RF_5GHZ": "5 GHz"
        case "ETH": "Ethernet"
        default: interface.replacingOccurrences(of: "_", with: " ")
        }
    }

    static let sampleClients = [
        RouterClient(
            id: "mac",
            name: "This Mac",
            ipAddress: "192.168.1.77",
            macAddress: "5e:14:cf:XX:XX:XX",
            interface: "RF_5GHZ",
            role: "CLIENT",
            signalStrengthDbm: -77,
            snrDb: 11,
            rxRateMbps: 585,
            txRateMbps: 260,
            channelWidthMhz: 80,
            active: true,
            dhcpLeaseActive: true
        ),
        RouterClient(
            id: "tesla",
            name: "Tesla",
            ipAddress: "192.168.1.209",
            macAddress: "0c:29:8f:XX:XX:XX",
            interface: "RF_2GHZ",
            role: "CLIENT",
            signalStrengthDbm: -92,
            snrDb: 2,
            rxRateMbps: 1,
            txRateMbps: 13,
            channelWidthMhz: 20,
            active: false,
            dhcpLeaseActive: true
        )
    ]
}

struct RouterConfig: Equatable, Sendable {
    var setupComplete: Bool
    var ssids: [String]
    var bands: [String]
    var ipv4: String?
    var domain: String?
    var dhcpRange: String?
    var leaseDurationSeconds: TimeInterval?

    static let sample = RouterConfig(
        setupComplete: true,
        ssids: ["StarlinkMini"],
        bands: ["RF_2GHZ", "RF_5GHZ"],
        ipv4: "192.168.1.1/24",
        domain: "lan",
        dhcpRange: "20-254",
        leaseDurationSeconds: 3600
    )
}

struct StarlinkDeviceInfo: Equatable, Sendable {
    var id: String
    var hardwareVersion: String
    var softwareVersion: String
    var countryCode: String?
    var bootCount: Int?
    var buildID: String?
    var hardwareIndex: String?
    var manufacturedVersion: String?
    var dishCohoused: Bool?

    static let sampleDish = StarlinkDeviceInfo(
        id: "ut10688325-c5116519-d8fc6695",
        hardwareVersion: "mini1_prod2",
        softwareVersion: "2026.05.11.mr80032.1",
        countryCode: "US",
        bootCount: 530,
        buildID: "uterm_catapult_manifest.release",
        hardwareIndex: nil,
        manufacturedVersion: nil,
        dishCohoused: nil
    )

    static let sampleRouter = StarlinkDeviceInfo(
        id: "Router-01000000000000000081F6BC",
        hardwareVersion: "v4",
        softwareVersion: "2026.05.08.mr76937",
        countryCode: "US",
        bootCount: 559,
        buildID: nil,
        hardwareIndex: "ROUTER_MINI_COHOUSED_1",
        manufacturedVersion: "2024.05.09.mr35632",
        dishCohoused: true
    )
}

struct RouterNetworkInterface: Identifiable, Equatable, Sendable {
    var name: String
    var up: Bool
    var macAddress: String?
    var ipv4Addresses: [String]
    var ipv6Addresses: [String]
    var rxBytes: Double?
    var txBytes: Double?
    var speedMbps: Double?
    var duplex: String?
    var wifiChannel: Int?
    var bridgeMembers: [String]

    var id: String { name }

    var kindLabel: String {
        if wifiChannel != nil {
            return "Wi-Fi"
        }
        if !bridgeMembers.isEmpty {
            return "Bridge"
        }
        if speedMbps != nil {
            return "Ethernet"
        }
        return "Interface"
    }

    static let sampleInterfaces = [
        RouterNetworkInterface(
            name: "eth1",
            up: true,
            macAddress: "74:24:9f:XX:XX:XX",
            ipv4Addresses: ["100.70.94.168/10"],
            ipv6Addresses: [],
            rxBytes: 8_688_196_682,
            txBytes: 11_831_740_415,
            speedMbps: 1_000,
            duplex: "FULL",
            wifiChannel: nil,
            bridgeMembers: []
        ),
        RouterNetworkInterface(
            name: "br-lan",
            up: true,
            macAddress: "74:24:9f:XX:XX:XX",
            ipv4Addresses: ["192.168.1.1/24"],
            ipv6Addresses: [],
            rxBytes: 11_939_431_310,
            txBytes: 661_314_711,
            speedMbps: nil,
            duplex: nil,
            wifiChannel: nil,
            bridgeMembers: ["eth0", "ra0", "rax0"]
        )
    ]
}

struct RouterRadioStats: Identifiable, Equatable, Sendable {
    var band: String
    var rxBytes: Double?
    var txBytes: Double?
    var rxPackets: Double?
    var txPackets: Double?
    var frameErrors: Double?
    var thermalTempC: Double?
    var thermalDutyCycle: Double?
    var rssiValues: [Double]

    var id: String { band }

    var bandLabel: String {
        switch band {
        case "RF_2GHZ": "2.4 GHz"
        case "RF_5GHZ": "5 GHz"
        default: band.replacingOccurrences(of: "_", with: " ")
        }
    }

    var averageRssi: Double? {
        guard !rssiValues.isEmpty else {
            return nil
        }
        return rssiValues.average
    }

    static let sampleStats = [
        RouterRadioStats(
            band: "RF_2GHZ",
            rxBytes: 2_935_994_362,
            txBytes: 3_323_510_009,
            rxPackets: 12_998_932,
            txPackets: 6_116_252,
            frameErrors: 4_518_696,
            thermalTempC: 49,
            thermalDutyCycle: 100,
            rssiValues: [-74, -73, -77]
        ),
        RouterRadioStats(
            band: "RF_5GHZ",
            rxBytes: 1_134_641_441,
            txBytes: 495_184_924,
            rxPackets: 3_107_352,
            txPackets: 4_305_297,
            frameErrors: 2_651_670,
            thermalTempC: 48,
            thermalDutyCycle: 100,
            rssiValues: [-72, -66, -71]
        )
    ]
}

struct RouterSpeedtestStatus: Equatable, Sendable {
    var id: String?
    var state: String?
    var running: Bool
    var downloadMbps: Double?
    var uploadMbps: Double?
    var downloadSamplesMbps: [Double]
    var uploadSamplesMbps: [Double]
    var error: String?

    var hasResult: Bool {
        downloadMbps != nil || uploadMbps != nil || state != nil || running
    }

    static let sample = RouterSpeedtestStatus(
        id: "2357472898",
        state: nil,
        running: false,
        downloadMbps: nil,
        uploadMbps: nil,
        downloadSamplesMbps: [],
        uploadSamplesMbps: [],
        error: nil
    )
}

struct RouterClientHistory: Equatable, Sendable {
    var current: String?
    var txThroughputMbps: [Double]
    var rxThroughputMbps: [Double]
    var pingDropRate: [Double]
    var pingLatencyMs: [Double]

    var latestRxMbps: Double? { rxThroughputMbps.last }
    var latestTxMbps: Double? { txThroughputMbps.last }

    static let sample = RouterClientHistory(
        current: "51257",
        txThroughputMbps: [0, 0.1, 0.3, 0.2, 0.1],
        rxThroughputMbps: [0.2, 0.7, 1.1, 0.5, 0.3],
        pingDropRate: [],
        pingLatencyMs: []
    )
}

enum NativeSpeedTestPhase: String, Equatable, Sendable {
    case idle
    case starting
    case running
    case complete
    case failed

    var title: String {
        switch self {
        case .idle: "Ready"
        case .starting: "Starting"
        case .running: "Running"
        case .complete: "Complete"
        case .failed: "Failed"
        }
    }
}

enum NativeSpeedTestStage: String, Codable, Equatable, Sendable {
    case download
    case upload
    case ping
}

struct NativeSpeedTestProgress: Equatable, Sendable {
    var phase: NativeSpeedTestPhase
    var stage: NativeSpeedTestStage?
    var latencyMs: Double?
    var downloadMbps: Double?
    var uploadMbps: Double?

    init(
        phase: NativeSpeedTestPhase,
        stage: NativeSpeedTestStage? = nil,
        latencyMs: Double? = nil,
        downloadMbps: Double? = nil,
        uploadMbps: Double? = nil
    ) {
        self.phase = phase
        self.stage = stage
        self.latencyMs = latencyMs
        self.downloadMbps = downloadMbps
        self.uploadMbps = uploadMbps
    }
}

struct NativeSpeedTestResult: Codable, Equatable, Sendable {
    var startedAt: Date
    var completedAt: Date?
    var latencyMs: Double?
    var downloadMbps: Double?
    var uploadMbps: Double?
    var serverLabel: String
    var error: String?

    static let empty = NativeSpeedTestResult(
        startedAt: Date(),
        completedAt: nil,
        latencyMs: nil,
        downloadMbps: nil,
        uploadMbps: nil,
        serverLabel: "Starlink",
        error: nil
    )
}

struct NativeSpeedTestState: Equatable, Sendable {
    var phase: NativeSpeedTestPhase
    var stage: NativeSpeedTestStage? = nil
    var result: NativeSpeedTestResult?

    var isRunning: Bool {
        phase == .starting || phase == .running
    }

    static let idle = NativeSpeedTestState(phase: .idle, stage: nil, result: nil)
}

struct NativeSpeedTestHistoryEntry: Codable, Identifiable, Equatable, Sendable {
    var id: UUID
    var result: NativeSpeedTestResult

    init(id: UUID = UUID(), result: NativeSpeedTestResult) {
        self.id = id
        self.result = result
    }
}

struct RouterGuestInfo: Equatable, Sendable {
    var isOnline: Bool
    var isGuest: Bool?
    var routerHardwareVersion: String?
    var dishHardwareVersion: String?

    static let sample = RouterGuestInfo(
        isOnline: true,
        isGuest: nil,
        routerHardwareVersion: "v4",
        dishHardwareVersion: "mini1_prod2"
    )
}

struct StarbarObstructionMap: Equatable, Sendable {
    var obstructedPercent: Double
    var coveragePercent: Double
    var accuracyDescription: String
    var cells: [StarbarObstructionCell]

    static let sample = StarbarObstructionMap(
        obstructedPercent: 6.8,
        coveragePercent: 81,
        accuracyDescription: "Map is usable, but still collecting sky samples.",
        cells: [
            StarbarObstructionCell(azimuth: 10, elevation: 22, severity: 0.25),
            StarbarObstructionCell(azimuth: 25, elevation: 28, severity: 0.34),
            StarbarObstructionCell(azimuth: 68, elevation: 18, severity: 0.78),
            StarbarObstructionCell(azimuth: 88, elevation: 30, severity: 0.86),
            StarbarObstructionCell(azimuth: 126, elevation: 40, severity: 0.28),
            StarbarObstructionCell(azimuth: 210, elevation: 44, severity: 0.16),
            StarbarObstructionCell(azimuth: 284, elevation: 24, severity: 0.52),
            StarbarObstructionCell(azimuth: 304, elevation: 28, severity: 0.7)
        ]
    )
}

struct StarbarObstructionCell: Identifiable, Equatable, Sendable {
    var azimuth: Double
    var elevation: Double
    var severity: Double
    var mapX: Double = 0
    var mapY: Double = 0

    var id: String {
        "\(Int((mapX * 1000).rounded()))-\(Int((mapY * 1000).rounded()))-\(Int((severity * 100).rounded()))"
    }
}

struct StarlinkSnapshot: Equatable, Sendable {
    var refreshedAt: Date?
    var dishStatus: DishStatus?
    var history: HistorySummary?
    var obstructionMap: StarbarObstructionMap?
    var routerStatus: RouterStatus?
    var routerClients: [RouterClient]
    var routerConfig: RouterConfig?
    var dishDeviceInfo: StarlinkDeviceInfo?
    var routerDeviceInfo: StarlinkDeviceInfo?
    var routerNetworkInterfaces: [RouterNetworkInterface]
    var routerRadioStats: [RouterRadioStats]
    var routerSpeedtestStatus: RouterSpeedtestStatus?
    var routerClientHistory: RouterClientHistory?
    var routerGuestInfo: RouterGuestInfo?
    var errors: [String]

    var health: StarbarHealth {
        if dishStatus == nil && routerStatus == nil {
            return errors.isEmpty ? .unavailable : .offline
        }
        if let dishStatus, dishStatus.disablementCode != "OKAY" {
            return .offline
        }
        if dishStatus?.isObstructed == true {
            return .degraded
        }
        if let history, (history.pingSuccessPercent ?? 100) < 99.0 {
            return .degraded
        }
        if !errors.isEmpty {
            return .degraded
        }
        return .healthy
    }

    var statusTitle: String {
        dishStatus?.statusTitle ?? health.title
    }

    func menuBarTitle(mode: MenuBarDisplayMode) -> String {
        switch mode {
        case .status:
            return statusTitle
        case .latency:
            return latencyMenuBarValue
        case .throughput:
            return throughputMenuBarTitle ?? statusTitle
        case .ping:
            return pingMenuBarValue
        case .events:
            return eventsMenuBarValue
        case .power:
            if let power = history?.powerSamplesWatts.last {
                return "\(Int(power.rounded())) W"
            }
            if let averagePower = history?.averagePowerWatts {
                return "\(Int(averagePower.rounded())) W"
            }
            return "-- W"
        case .satellite:
            return dishStatus?.trackedSatellite ?? "Satellite --"
        }
    }

    var menuBarTitle: String {
        menuBarTitle(mode: .latency)
    }

    var stackedLatencyMenuBarTitle: String {
        "LATENCY\n\(latencyMenuBarValue)"
    }

    var stackedPingMenuBarTitle: String {
        "PING\n\(pingMenuBarValue)"
    }

    var throughputMenuBarTitle: String? {
        guard let throughput = menuBarThroughputValues else {
            return nil
        }

        return "↓\(throughput.download.formatted) ↑\(throughput.upload.formatted)"
    }

    var stackedThroughputMenuBarTitle: String? {
        guard let throughput = menuBarThroughputValues else {
            return nil
        }

        return "↑\t\(throughput.upload.amount)\t\(throughput.upload.unit)\n↓\t\(throughput.download.amount)\t\(throughput.download.unit)"
    }

    private var menuBarThroughputValues: (download: MenuBarThroughputValue, upload: MenuBarThroughputValue)? {
        let downMbps = history?.currentDownloadMbps ?? dishStatus?.downlinkMbps
        let upMbps = history?.currentUploadMbps ?? dishStatus?.uplinkMbps
        guard let downMbps, let upMbps else {
            return nil
        }

        return (
            download: formatMenuBarThroughputValue(downMbps),
            upload: formatMenuBarThroughputValue(upMbps)
        )
    }

    private var latencyMenuBarValue: String {
        if let latency = history?.latestLatencyMs ?? dishStatus?.popPingLatencyMs {
            return "\(Int(latency.rounded())) ms"
        }
        return "-- ms"
    }

    private var pingMenuBarValue: String {
        if let pingSuccessPercent = history?.pingSuccessPercent {
            if pingSuccessPercent >= 99.95 {
                return "100%"
            }
            return "\(String(format: "%.1f", pingSuccessPercent))%"
        }
        return "--%"
    }

    private var eventsMenuBarValue: String {
        guard let events = history?.events else {
            return "-- events"
        }

        return "\(events.count) \(events.count == 1 ? "event" : "events")"
    }

    var satelliteMenuBarDetail: String {
        if let trackedSatellite = dishStatus?.trackedSatellite {
            return trackedSatellite
        }
        return "Not exposed by local Starlink telemetry yet"
    }

    private func formatMenuBarThroughput(_ mbps: Double) -> String {
        formatMenuBarThroughputValue(mbps).formatted
    }

    private func formatMenuBarThroughputValue(_ mbps: Double) -> MenuBarThroughputValue {
        let kbps = max(0, mbps * 125)
        if kbps < 1000 {
            return MenuBarThroughputValue(amount: String(format: "%3d", Int(kbps.rounded())), unit: "KB/s")
        }

        let mbps = kbps / 1000
        if mbps < 10 {
            return MenuBarThroughputValue(amount: String(format: "%3.1f", mbps), unit: "MB/s")
        }

        return MenuBarThroughputValue(amount: String(format: "%3.0f", mbps), unit: "MB/s")
    }

    var latencyMenuBarTitle: String {
        if let latency = history?.latestLatencyMs ?? dishStatus?.popPingLatencyMs {
            return "\(Int(latency.rounded())) ms"
        }
        return statusTitle
    }

    var primaryIssue: String {
        if dishStatus?.isObstructed == true {
            return "Starlink is partially obstructed."
        }
        if let ping = history?.pingSuccessPercent, ping < 99 {
            return "Recent ping drops detected."
        }
        if dishStatus == nil {
            return "Dish telemetry is unavailable."
        }
        if routerStatus == nil {
            return "Router telemetry is unavailable."
        }
        return "No major Starlink issues detected."
    }

    var alignmentStatusTitle: String {
        if dishStatus?.boresightAzimuthDeg != nil || dishStatus?.boresightElevationDeg != nil {
            return "Orientation known"
        }
        if dishStatus?.isObstructed == true {
            return "Check alignment"
        }
        if dishStatus != nil {
            return "Determining orientation"
        }
        return "Unavailable"
    }

    var alignmentStatusDetail: String {
        if let azimuth = dishStatus?.boresightAzimuthDeg, let elevation = dishStatus?.boresightElevationDeg {
            return "Azimuth \(formatNumber(azimuth, digits: 0)) degrees, elevation \(formatNumber(elevation, digits: 0)) degrees."
        }
        if dishStatus?.isObstructed == true {
            return "Starlink is obstructed. Use the obstruction map to decide whether to move or rotate it."
        }
        if dishStatus != nil {
            return "Starlink is talking to satellites to determine which way it is pointing."
        }
        return "Dish telemetry is unavailable."
    }

    var dishDisplayId: String {
        guard let raw = dishDeviceInfo?.id else {
            return "Starlink"
        }
        let hex = raw.replacingOccurrences(of: "ut", with: "")
            .replacingOccurrences(of: "-", with: "")
        let digits = hex.compactMap { $0.isHexDigit ? $0 : nil }
        guard digits.count >= 11 else {
            return raw.uppercased()
        }
        let a = String(digits.prefix(7))
        let b = String(digits.dropFirst(7).prefix(5))
        let c = String(digits.dropFirst(12).prefix(2))
        return "SL-\(a)-\(b)-\(c)".uppercased()
    }

    var productLabel: String {
        guard let hardware = dishDeviceInfo?.hardwareVersion ?? dishStatus?.hardwareVersion else {
            return "Dish"
        }
        if hardware.contains("mini") {
            return "Mini"
        }
        if hardware.lowercased().contains("hp") {
            return "High Performance"
        }
        if hardware.contains("rev") || hardware.contains("dishy") {
            return "Standard"
        }
        return hardware
    }

    var currentMacClient: RouterClient? {
        routerClients.first { $0.ipAddress == StarlinkSnapshot.localIPv4Address }
            ?? routerClients.first { $0.active }
            ?? routerClients.first { $0.name.localizedCaseInsensitiveContains("mac") }
    }

    static let sample = StarlinkSnapshot(
        refreshedAt: Date(),
        dishStatus: .sample,
        history: .sample,
        obstructionMap: .sample,
        routerStatus: .sample,
        routerClients: RouterClient.sampleClients,
        routerConfig: .sample,
        dishDeviceInfo: .sampleDish,
        routerDeviceInfo: .sampleRouter,
        routerNetworkInterfaces: RouterNetworkInterface.sampleInterfaces,
        routerRadioStats: RouterRadioStats.sampleStats,
        routerSpeedtestStatus: .sample,
        routerClientHistory: .sample,
        routerGuestInfo: .sample,
        errors: []
    )
}

extension StarlinkSnapshot {
    static var localIPv4Address: String? {
        var address: String?
        var interfaces: UnsafeMutablePointer<ifaddrs>?

        guard getifaddrs(&interfaces) == 0, let first = interfaces else {
            return nil
        }
        defer { freeifaddrs(interfaces) }

        for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let interface = pointer.pointee
            guard interface.ifa_addr != nil else {
                continue
            }
            let family = interface.ifa_addr.pointee.sa_family
            guard family == UInt8(AF_INET),
                  let name = String(validatingCString: interface.ifa_name),
                  name == "en0" || address == nil else {
                continue
            }

            var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            getnameinfo(
                interface.ifa_addr,
                socklen_t(interface.ifa_addr.pointee.sa_len),
                &hostname,
                socklen_t(hostname.count),
                nil,
                0,
                NI_NUMERICHOST
            )
            address = String(decoding: hostname.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
            if name == "en0" {
                break
            }
        }

        return address
    }
}
