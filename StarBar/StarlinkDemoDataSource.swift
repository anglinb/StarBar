import Foundation

actor StarlinkDataSource: StarlinkClient {
    private let liveClient: any StarlinkClient
    private let demoClient: any StarlinkClient

    init(
        liveClient: any StarlinkClient = StarlinkAPIClient(),
        demoClient: any StarlinkClient = StarlinkDemoClient()
    ) {
        self.liveClient = liveClient
        self.demoClient = demoClient
    }

    func fetchDishStatus() async throws -> DishStatus {
        try await selectedClient.fetchDishStatus()
    }

    func fetchHistorySummary() async throws -> HistorySummary {
        try await selectedClient.fetchHistorySummary()
    }

    func fetchObstructionMap() async throws -> StarBarObstructionMap {
        try await selectedClient.fetchObstructionMap()
    }

    func fetchDishDeviceInfo() async throws -> StarlinkDeviceInfo {
        try await selectedClient.fetchDishDeviceInfo()
    }

    func fetchRouterStatus() async throws -> RouterStatus {
        try await selectedClient.fetchRouterStatus()
    }

    func fetchRouterClients() async throws -> [RouterClient] {
        try await selectedClient.fetchRouterClients()
    }

    func fetchRouterConfig() async throws -> RouterConfig {
        try await selectedClient.fetchRouterConfig()
    }

    func fetchRouterDeviceInfo() async throws -> StarlinkDeviceInfo {
        try await selectedClient.fetchRouterDeviceInfo()
    }

    func fetchRouterNetworkInterfaces() async throws -> [RouterNetworkInterface] {
        try await selectedClient.fetchRouterNetworkInterfaces()
    }

    func fetchRouterRadioStats() async throws -> [RouterRadioStats] {
        try await selectedClient.fetchRouterRadioStats()
    }

    func fetchRouterSpeedtestStatus() async throws -> RouterSpeedtestStatus {
        try await selectedClient.fetchRouterSpeedtestStatus()
    }

    func startRouterSpeedtest() async throws -> RouterSpeedtestStatus? {
        try await selectedClient.startRouterSpeedtest()
    }

    func fetchRouterClientHistory() async throws -> RouterClientHistory {
        try await selectedClient.fetchRouterClientHistory()
    }

    func fetchRouterGuestInfo() async throws -> RouterGuestInfo {
        try await selectedClient.fetchRouterGuestInfo()
    }

    func fetchSnapshot(includeObstructionMap: Bool) async -> StarlinkSnapshot {
        await selectedClient.fetchSnapshot(includeObstructionMap: includeObstructionMap)
    }

    private var selectedClient: any StarlinkClient {
        StarBarAppSettings.isDemoModeEnabled ? demoClient : liveClient
    }
}

actor StarlinkDemoClient: StarlinkClient {
    private let startedAt = Date()
    private var speedtestStartedAt: Date?

    func fetchDishStatus() async throws -> DishStatus {
        var status = DishStatus.sample
        let phase = samplePhase()
        let latencySamples = demoLatencySamples(count: 8, phase: phase)
        let downloadSamples = demoDownloadSamples(count: 8, phase: phase)
        let uploadSamples = demoUploadSamples(count: 8, phase: phase)
        status.hardwareVersion = "mini1_prod2"
        status.softwareVersion = "2026.05.28.demo"
        status.uptimeSeconds = Date().timeIntervalSince(startedAt) + 86_400
        status.alerts = []
        status.downlinkMbps = downloadSamples.last ?? 0.05
        status.uplinkMbps = uploadSamples.last ?? 0.03
        status.popPingLatencyMs = latencySamples.last
        status.obstructionFraction = 0.018 + max(0, sin(phase * 0.35)) * 0.014
        status.timeObstructed = 0.0005
        status.avgProlongedObstructionDurationS = 0.6
        status.avgProlongedObstructionIntervalS = 780
        status.boresightAzimuthDeg = 17.5 + sin(phase * 0.22) * 1.6
        status.boresightElevationDeg = 68.2 + cos(phase * 0.18) * 1.1
        status.desiredBoresightAzimuthDeg = 16
        status.desiredBoresightElevationDeg = 68
        status.tiltAngleDeg = 10.8 + sin(phase * 0.2)
        status.connectedRouterCount = 1
        status.trackedSatellite = "SAT \(48_120 + Int(abs(sin(phase)) * 300))"
        return status
    }

    func fetchHistorySummary() async throws -> HistorySummary {
        let phase = samplePhase()
        let latencySamples = demoLatencySamples(count: 64, phase: phase)
        let downloadSamples = demoDownloadSamples(count: 64, phase: phase)
        let uploadSamples = demoUploadSamples(count: 64, phase: phase)
        let powerSamples = demoPowerSamples(phase: phase, downloadSamples: downloadSamples)
        let pingSamples = demoPingSuccessSamples(count: 64, phase: phase)
        let pingSuccess = pingSamples.average * 100

        return HistorySummary(
            pingSuccessPercent: pingSuccess,
            medianLatencyMs: latencySamples.sorted()[latencySamples.count / 2],
            latestLatencyMs: latencySamples.last,
            averagePowerWatts: powerSamples.average,
            currentDownloadMbps: downloadSamples.last,
            currentUploadMbps: uploadSamples.last,
            latencySamples: latencySamples,
            pingSuccessSamples: pingSamples,
            downloadSamplesMbps: downloadSamples,
            uploadSamplesMbps: uploadSamples,
            powerSamplesWatts: powerSamples,
            events: demoEvents()
        )
    }

    func fetchObstructionMap() async throws -> StarBarObstructionMap {
        .sample
    }

    func fetchDishDeviceInfo() async throws -> StarlinkDeviceInfo {
        StarlinkDeviceInfo(
            id: "utdemo0001-58b4a7d2-e01a0091",
            hardwareVersion: "mini1_prod2",
            softwareVersion: "2026.05.28.demo",
            countryCode: "US",
            bootCount: 42,
            buildID: "uterm_catapult_manifest.demo",
            hardwareIndex: nil,
            manufacturedVersion: nil,
            dishCohoused: true
        )
    }

    func fetchRouterStatus() async throws -> RouterStatus {
        var status = RouterStatus.sample
        let phase = samplePhase()
        let latencySamples = demoLatencySamples(count: 8, phase: phase + 0.8)
        status.hardwareVersion = "v4"
        status.softwareVersion = "2026.05.28.demo"
        status.uptimeSeconds = Date().timeIntervalSince(startedAt) + 86_412
        status.pingLatencyMs = latencySamples.last
        status.dishPingLatencyMs = max(0.3, 0.7 + sin(phase) * 0.2)
        status.popPingLatencyMs = latencySamples.last.map { max(18, $0 - 1.5) }
        status.clientCount = 5
        status.activeLeaseCount = 5
        status.setupComplete = true
        status.dishDisablementCode = "OKAY"
        return status
    }

    func fetchRouterClients() async throws -> [RouterClient] {
        let phase = samplePhase()
        var clients = RouterClient.sampleClients
        clients[0].name = "Brian's MacBook"
        clients[0].ipAddress = "192.168.1.42"
        clients[0].signalStrengthDbm = -58 + sin(phase) * 4
        clients[0].rxRateMbps = 866
        clients[0].txRateMbps = 585
        clients[1].active = true
        clients[1].name = "Garage Camera"
        clients.append(
            RouterClient(
                id: "phone",
                name: "iPhone",
                ipAddress: "192.168.1.88",
                macAddress: "a4:83:e7:XX:XX:XX",
                interface: "RF_5GHZ",
                role: "CLIENT",
                signalStrengthDbm: -63,
                snrDb: 21,
                rxRateMbps: 720,
                txRateMbps: 360,
                channelWidthMhz: 80,
                active: true,
                dhcpLeaseActive: true
            )
        )
        clients.append(
            RouterClient(
                id: "tablet",
                name: "Kitchen iPad",
                ipAddress: "192.168.1.121",
                macAddress: "34:ab:37:XX:XX:XX",
                interface: "RF_5GHZ",
                role: "CLIENT",
                signalStrengthDbm: -71,
                snrDb: 14,
                rxRateMbps: 390,
                txRateMbps: 220,
                channelWidthMhz: 80,
                active: true,
                dhcpLeaseActive: true
            )
        )
        clients.append(
            RouterClient(
                id: "ethernet",
                name: "NAS",
                ipAddress: "192.168.1.12",
                macAddress: "d8:5e:d3:XX:XX:XX",
                interface: "ETH",
                role: "CLIENT",
                signalStrengthDbm: nil,
                snrDb: nil,
                rxRateMbps: 1_000,
                txRateMbps: 1_000,
                channelWidthMhz: nil,
                active: true,
                dhcpLeaseActive: true
            )
        )
        return clients
    }

    func fetchRouterConfig() async throws -> RouterConfig {
        RouterConfig(
            setupComplete: true,
            ssids: ["StarBar Demo"],
            bands: ["RF_2GHZ", "RF_5GHZ"],
            ipv4: "192.168.1.1/24",
            domain: "lan",
            dhcpRange: "20-254",
            leaseDurationSeconds: 3600
        )
    }

    func fetchRouterDeviceInfo() async throws -> StarlinkDeviceInfo {
        StarlinkDeviceInfo(
            id: "Router-DEMO000000000000001",
            hardwareVersion: "v4",
            softwareVersion: "2026.05.28.demo",
            countryCode: "US",
            bootCount: 39,
            buildID: nil,
            hardwareIndex: "ROUTER_MINI_COHOUSED_1",
            manufacturedVersion: "2026.05.01.demo",
            dishCohoused: true
        )
    }

    func fetchRouterNetworkInterfaces() async throws -> [RouterNetworkInterface] {
        let phase = samplePhase()
        let byteOffset = Double(Int(Date().timeIntervalSince(startedAt))) * 96_000
        return [
            RouterNetworkInterface(
                name: "eth1",
                up: true,
                macAddress: "74:24:9f:DE:MO:01",
                ipv4Addresses: ["100.71.24.182/10"],
                ipv6Addresses: [],
                rxBytes: 12_688_196_682 + byteOffset,
                txBytes: 8_831_740_415 + byteOffset * 0.34,
                speedMbps: 1_000,
                duplex: "FULL",
                wifiChannel: nil,
                bridgeMembers: []
            ),
            RouterNetworkInterface(
                name: "br-lan",
                up: true,
                macAddress: "74:24:9f:DE:MO:02",
                ipv4Addresses: ["192.168.1.1/24"],
                ipv6Addresses: [],
                rxBytes: 8_939_431_310 + byteOffset * 0.48,
                txBytes: 5_661_314_711 + byteOffset,
                speedMbps: nil,
                duplex: nil,
                wifiChannel: nil,
                bridgeMembers: ["eth0", "ra0", "rax0"]
            ),
            RouterNetworkInterface(
                name: "rax0",
                up: true,
                macAddress: "74:24:9f:DE:MO:05",
                ipv4Addresses: [],
                ipv6Addresses: [],
                rxBytes: 4_312_000_000 + byteOffset * max(0.4, 1 + sin(phase) * 0.4),
                txBytes: 7_225_000_000 + byteOffset * max(0.4, 1 + cos(phase) * 0.4),
                speedMbps: nil,
                duplex: nil,
                wifiChannel: 149,
                bridgeMembers: []
            )
        ]
    }

    func fetchRouterRadioStats() async throws -> [RouterRadioStats] {
        let phase = samplePhase()
        return [
            RouterRadioStats(
                band: "RF_2GHZ",
                rxBytes: 3_135_994_362 + sin(phase) * 20_000,
                txBytes: 3_623_510_009 + cos(phase) * 20_000,
                rxPackets: 14_998_932,
                txPackets: 7_116_252,
                frameErrors: 218_696,
                thermalTempC: 46 + sin(phase * 0.4) * 2,
                thermalDutyCycle: 72,
                rssiValues: [-68, -72, -70]
            ),
            RouterRadioStats(
                band: "RF_5GHZ",
                rxBytes: 6_134_641_441 + sin(phase * 1.3) * 25_000,
                txBytes: 5_495_184_924 + cos(phase * 0.9) * 25_000,
                rxPackets: 8_107_352,
                txPackets: 7_305_297,
                frameErrors: 165_670,
                thermalTempC: 48 + cos(phase * 0.35) * 2,
                thermalDutyCycle: 78,
                rssiValues: [-58, -63, -71, -67]
            )
        ]
    }

    func fetchRouterSpeedtestStatus() async throws -> RouterSpeedtestStatus {
        guard let speedtestStartedAt else {
            return RouterSpeedtestStatus(
                id: "demo-idle",
                state: "IDLE",
                running: false,
                downloadMbps: 176,
                uploadMbps: 21,
                downloadSamplesMbps: [112, 138, 166, 176],
                uploadSamplesMbps: [15, 19, 21],
                error: nil
            )
        }

        let elapsed = Date().timeIntervalSince(speedtestStartedAt)
        let running = elapsed < 5.5
        let download = min(182, max(18, elapsed / 3.2 * 182))
        let upload = elapsed < 2.5 ? nil : min(24, max(4, (elapsed - 2.5) / 2.4 * 24))
        if running == false {
            self.speedtestStartedAt = nil
        }

        return RouterSpeedtestStatus(
            id: "demo-running",
            state: running ? "RUNNING" : "COMPLETE",
            running: running,
            downloadMbps: download,
            uploadMbps: upload ?? 24,
            downloadSamplesMbps: [28, 72, 118, download],
            uploadSamplesMbps: upload.map { [7, 14, $0] } ?? [],
            error: nil
        )
    }

    func startRouterSpeedtest() async throws -> RouterSpeedtestStatus? {
        speedtestStartedAt = Date()
        return try await fetchRouterSpeedtestStatus()
    }

    func fetchRouterClientHistory() async throws -> RouterClientHistory {
        let phase = samplePhase()
        return RouterClientHistory(
            current: "demo-current",
            txThroughputMbps: demoUploadSamples(count: 36, phase: phase + 0.6).map { $0 * 0.72 },
            rxThroughputMbps: demoDownloadSamples(count: 36, phase: phase + 1.2).map { $0 * 0.46 },
            pingDropRate: demoPingDropRateSamples(count: 36, phase: phase + 0.35),
            pingLatencyMs: demoLatencySamples(count: 36, phase: phase + 0.5)
        )
    }

    func fetchRouterGuestInfo() async throws -> RouterGuestInfo {
        RouterGuestInfo(
            isOnline: true,
            isGuest: false,
            routerHardwareVersion: "v4",
            dishHardwareVersion: "mini1_prod2"
        )
    }

    func fetchSnapshot(includeObstructionMap: Bool) async -> StarlinkSnapshot {
        let obstructionMap: StarBarObstructionMap?
        if includeObstructionMap {
            obstructionMap = try? await fetchObstructionMap()
        } else {
            obstructionMap = nil
        }

        return StarlinkSnapshot(
            refreshedAt: Date(),
            dishStatus: try? await fetchDishStatus(),
            history: try? await fetchHistorySummary(),
            obstructionMap: obstructionMap,
            routerStatus: try? await fetchRouterStatus(),
            routerClients: (try? await fetchRouterClients()) ?? [],
            routerConfig: try? await fetchRouterConfig(),
            dishDeviceInfo: try? await fetchDishDeviceInfo(),
            routerDeviceInfo: try? await fetchRouterDeviceInfo(),
            routerNetworkInterfaces: (try? await fetchRouterNetworkInterfaces()) ?? [],
            routerRadioStats: (try? await fetchRouterRadioStats()) ?? [],
            routerSpeedtestStatus: try? await fetchRouterSpeedtestStatus(),
            routerClientHistory: try? await fetchRouterClientHistory(),
            routerGuestInfo: try? await fetchRouterGuestInfo(),
            errors: []
        )
    }

    private func samplePhase() -> Double {
        Date().timeIntervalSince(startedAt) / 2.4
    }

    private func demoLatencySamples(count: Int, phase: Double) -> [Double] {
        (0..<count).map { index in
            let x = phase + Double(index) * 0.42
            let baseline = 27 + sin(x * 0.28) * 4 + cos(x * 0.11) * 3
            let jitter = (noise(x * 1.9) - 0.5) * 8
            let obstructionSpike = narrowPulse(x + 0.4, frequency: 0.38, sharpness: 18) * 54
            let networkSpike = narrowPulse(x + 1.9, frequency: 0.93, sharpness: 24) * 26
            return max(17, baseline + jitter + obstructionSpike + networkSpike)
        }
    }

    private func demoDownloadSamples(count: Int, phase: Double) -> [Double] {
        (0..<count).map { index in
            let x = phase + Double(index) * 0.46
            let idle = 0.35 + noise(x * 1.7) * 3.2
            let shoulder = max(0, sin(x * 0.23)) * 10
            let largeBurst = narrowPulse(x, frequency: 0.31, sharpness: 7) * 126
            let shortBurst = narrowPulse(x + 1.6, frequency: 0.67, sharpness: 18) * 52
            let syncBurst = narrowPulse(x + 3.1, frequency: 1.7, sharpness: 30) * 18
            let fade = 0.72 + noise(x * 0.23) * 0.28
            return max(0.05, (idle + shoulder + largeBurst + shortBurst + syncBurst) * fade)
        }
    }

    private func demoUploadSamples(count: Int, phase: Double) -> [Double] {
        (0..<count).map { index in
            let x = phase + Double(index) * 0.49
            let idle = 0.06 + noise(x * 2.3) * 0.45
            let callBurst = narrowPulse(x + 0.8, frequency: 0.43, sharpness: 9) * 7.2
            let ackBurst = narrowPulse(x + 2.2, frequency: 1.15, sharpness: 20) * 2.8
            return max(0.03, idle + callBurst + ackBurst)
        }
    }

    private func demoPowerSamples(phase: Double, downloadSamples: [Double]) -> [Double] {
        downloadSamples.enumerated().map { index, download in
            let x = phase + Double(index) * 0.34
            let thermalPulse = narrowPulse(x + 0.2, frequency: 0.36, sharpness: 9) * 5.5
            let load = min(17, download / 7.4)
            return max(23, 29 + sin(x * 0.18) * 2.8 + noise(x * 1.4) * 2.4 + load + thermalPulse)
        }
    }

    private func demoPingSuccessSamples(count: Int, phase: Double) -> [Double] {
        (0..<count).map { index in
            let x = phase + Double(index) * 0.44
            let obstructionDrop = narrowPulse(x + 0.9, frequency: 0.41, sharpness: 22) * 0.085
            let microDrop = narrowPulse(x + 2.2, frequency: 1.2, sharpness: 34) * 0.032
            let randomDrop = noise(x * 2.7) > 0.91 ? noise(x * 8.1) * 0.026 : 0
            return min(1, max(0.88, 0.999 - obstructionDrop - microDrop - randomDrop))
        }
    }

    private func demoPingDropRateSamples(count: Int, phase: Double) -> [Double] {
        demoPingSuccessSamples(count: count, phase: phase).map { success in
            max(0, (1 - success) * 0.92)
        }
    }

    private func narrowPulse(_ x: Double, frequency: Double, sharpness: Double) -> Double {
        pow(max(0, sin(x * frequency)), sharpness)
    }

    private func noise(_ x: Double) -> Double {
        let raw = sin(x * 12.9898 + cos(x * 3.7) * 78.233) * 43_758.5453
        return raw - floor(raw)
    }

    private func demoEvents() -> [StarlinkEvent] {
        [
            StarlinkEvent(
                id: "demo-obstruction",
                startedAt: Date().addingTimeInterval(-320),
                durationSeconds: 1.8,
                reason: "EVENT_REASON_OUTAGE_OBSTRUCTED",
                severity: "EVENT_SEVERITY_ADVISORY",
                source: "Dish"
            ),
            StarlinkEvent(
                id: "demo-no-pings",
                startedAt: Date().addingTimeInterval(-1_860),
                durationSeconds: 3.2,
                reason: "EVENT_REASON_OUTAGE_NO_PINGS",
                severity: "EVENT_SEVERITY_WARNING",
                source: "Router"
            )
        ]
    }
}

struct StarlinkDemoAwareSpeedTestRunner: NativeSpeedTestRunning {
    var serverLabel: String {
        selectedRunner.serverLabel
    }

    private let liveRunner: any NativeSpeedTestRunning
    private let demoRunner: any NativeSpeedTestRunning

    init(
        liveRunner: any NativeSpeedTestRunning,
        demoRunner: any NativeSpeedTestRunning
    ) {
        self.liveRunner = liveRunner
        self.demoRunner = demoRunner
    }

    func run(progress: @Sendable @escaping (NativeSpeedTestProgress) async -> Void) async throws -> NativeSpeedTestResult {
        try await selectedRunner.run(progress: progress)
    }

    private var selectedRunner: any NativeSpeedTestRunning {
        StarBarAppSettings.isDemoModeEnabled ? demoRunner : liveRunner
    }
}

struct StarlinkDemoSpeedTestRunner: NativeSpeedTestRunning {
    var serverLabel: String
    var downloadMbps: Double
    var uploadMbps: Double?
    var latencyMs: Double?

    func run(progress: @Sendable @escaping (NativeSpeedTestProgress) async -> Void) async throws -> NativeSpeedTestResult {
        let startedAt = Date()
        await progress(NativeSpeedTestProgress(phase: .starting, stage: .download))

        for step in 1...4 {
            try Task.checkCancellation()
            try await Task.sleep(for: .milliseconds(220))
            await progress(
                NativeSpeedTestProgress(
                    phase: .running,
                    stage: .download,
                    downloadMbps: downloadMbps * Double(step) / 4
                )
            )
        }

        if let uploadMbps {
            for step in 1...4 {
                try Task.checkCancellation()
                try await Task.sleep(for: .milliseconds(180))
                await progress(
                    NativeSpeedTestProgress(
                        phase: .running,
                        stage: .upload,
                        downloadMbps: downloadMbps,
                        uploadMbps: uploadMbps * Double(step) / 4
                    )
                )
            }
        }

        await progress(
            NativeSpeedTestProgress(
                phase: .running,
                stage: .ping,
                latencyMs: latencyMs,
                downloadMbps: downloadMbps,
                uploadMbps: uploadMbps
            )
        )

        return NativeSpeedTestResult(
            startedAt: startedAt,
            completedAt: Date(),
            latencyMs: latencyMs,
            downloadMbps: downloadMbps,
            uploadMbps: uploadMbps,
            serverLabel: serverLabel,
            error: nil
        )
    }
}
