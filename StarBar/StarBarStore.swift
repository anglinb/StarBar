import Darwin
import Combine
import Foundation

@MainActor
final class StarBarStore: ObservableObject {
    private static let speedTestHistoryKey = "com.brian.starbar.speedTestHistory.v1"
    private static let maximumSpeedTestHistoryCount = 30
    private static let liveSnapshotRefreshInterval: Duration = .seconds(15)
    private static let demoSnapshotRefreshInterval: Duration = .milliseconds(900)

    @Published private(set) var snapshot: StarlinkSnapshot
    @Published private(set) var isRefreshing = false
    @Published private(set) var lastRefreshError: String?
    @Published private(set) var nativeSpeedTest: NativeSpeedTestState = .idle
    @Published private(set) var clientInternetSpeedTest: NativeSpeedTestState = .idle
    @Published private(set) var clientRouterSpeedTest: NativeSpeedTestState = .idle
    @Published private(set) var speedTestHistory: [NativeSpeedTestHistoryEntry]
    @Published private(set) var isDemoModeEnabled: Bool

    private let client: StarlinkClient
    private let speedTestRunner: NativeSpeedTestRunning
    private let clientInternetSpeedTestRunner: NativeSpeedTestRunning
    private let clientRouterSpeedTestRunner: NativeSpeedTestRunning
    private var pollingTask: Task<Void, Never>?
    private var throughputPollingTask: Task<Void, Never>?
    private var speedTestTask: Task<Void, Never>?
    private var clientInternetSpeedTestTask: Task<Void, Never>?
    private var clientRouterSpeedTestTask: Task<Void, Never>?
    private var localThroughputSampler = LocalNetworkThroughputSampler()
    private var demoModeCancellable: AnyCancellable?

    init(
        client: StarlinkClient = StarlinkDataSource(),
        speedTestRunner: NativeSpeedTestRunning? = nil,
        clientInternetSpeedTestRunner: NativeSpeedTestRunning? = nil,
        clientRouterSpeedTestRunner: NativeSpeedTestRunning? = nil,
        initialSnapshot: StarlinkSnapshot = .sample
    ) {
        self.client = client
        self.speedTestRunner = speedTestRunner ?? StarlinkRouterSpeedTestRunner(client: client)
        self.clientInternetSpeedTestRunner = clientInternetSpeedTestRunner ?? StarlinkDemoAwareSpeedTestRunner(
            liveRunner: StarlinkClientInternetSpeedTestRunner(client: client),
            demoRunner: StarlinkDemoSpeedTestRunner(
                serverLabel: "This Mac to internet",
                downloadMbps: 142,
                uploadMbps: nil,
                latencyMs: 29
            )
        )
        self.clientRouterSpeedTestRunner = clientRouterSpeedTestRunner ?? StarlinkDemoAwareSpeedTestRunner(
            liveRunner: StarlinkClientRouterSpeedTestRunner(routerHost: Self.routerHost(from: initialSnapshot)),
            demoRunner: StarlinkDemoSpeedTestRunner(
                serverLabel: "This Mac to router",
                downloadMbps: 622,
                uploadMbps: 486,
                latencyMs: 2
            )
        )
        self.snapshot = initialSnapshot
        self.speedTestHistory = Self.loadSpeedTestHistory()
        self.isDemoModeEnabled = StarBarAppSettings.isDemoModeEnabled
        self.demoModeCancellable = NotificationCenter.default.publisher(for: StarBarAppSettings.demoModeDidChangeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] notification in
                let isEnabled = notification.userInfo?["isDemoModeEnabled"] as? Bool ?? StarBarAppSettings.isDemoModeEnabled
                Task { @MainActor [weak self] in
                    self?.applyDemoModeSetting(isEnabled, shouldRefresh: true)
                }
            }
    }

    deinit {
        pollingTask?.cancel()
        throughputPollingTask?.cancel()
        speedTestTask?.cancel()
        clientInternetSpeedTestTask?.cancel()
        clientRouterSpeedTestTask?.cancel()
    }

    func start() {
        guard pollingTask == nil else {
            return
        }

        refresh()
        startPollingTask()

        guard Self.isRunningUnderXCTest == false else {
            return
        }

        throughputPollingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                self?.refreshLocalThroughput()
            }
        }
    }

    func refresh(includeObstructionMap: Bool = true) {
        Task {
            await refreshNow(includeObstructionMap: includeObstructionMap)
        }
    }

    func refreshNow(includeObstructionMap: Bool = true) async {
        guard !isRefreshing else {
            return
        }

        isRefreshing = true
        let nextSnapshot = await client.fetchSnapshot(includeObstructionMap: includeObstructionMap)

        if includeObstructionMap || snapshot.obstructionMap == nil {
            snapshot = nextSnapshot
        } else {
            snapshot = StarlinkSnapshot(
                refreshedAt: nextSnapshot.refreshedAt,
                dishStatus: nextSnapshot.dishStatus,
                history: nextSnapshot.history,
                obstructionMap: snapshot.obstructionMap,
                routerStatus: nextSnapshot.routerStatus,
                routerClients: nextSnapshot.routerClients,
                routerConfig: nextSnapshot.routerConfig,
                dishDeviceInfo: nextSnapshot.dishDeviceInfo,
                routerDeviceInfo: nextSnapshot.routerDeviceInfo,
                routerNetworkInterfaces: nextSnapshot.routerNetworkInterfaces,
                routerRadioStats: nextSnapshot.routerRadioStats,
                routerSpeedtestStatus: nextSnapshot.routerSpeedtestStatus,
                routerClientHistory: nextSnapshot.routerClientHistory,
                routerGuestInfo: nextSnapshot.routerGuestInfo,
                errors: nextSnapshot.errors
            )
        }

        lastRefreshError = snapshot.errors.first
        isRefreshing = false
    }

    func setDemoMode(_ isEnabled: Bool) {
        StarBarAppSettings.isDemoModeEnabled = isEnabled
        applyDemoModeSetting(isEnabled, shouldRefresh: true)
    }

    private func applyDemoModeSetting(_ isEnabled: Bool, shouldRefresh: Bool) {
        let didChange = isDemoModeEnabled != isEnabled
        isDemoModeEnabled = isEnabled
        guard didChange || shouldRefresh else {
            return
        }

        speedTestTask?.cancel()
        clientInternetSpeedTestTask?.cancel()
        clientRouterSpeedTestTask?.cancel()
        speedTestTask = nil
        clientInternetSpeedTestTask = nil
        clientRouterSpeedTestTask = nil
        nativeSpeedTest = .idle
        clientInternetSpeedTest = .idle
        clientRouterSpeedTest = .idle

        if shouldRefresh {
            refresh(includeObstructionMap: true)
        }

        if didChange, pollingTask != nil {
            startPollingTask()
        }
    }

    private func startPollingTask() {
        pollingTask?.cancel()
        pollingTask = Task { [weak self] in
            while !Task.isCancelled {
                let interval = StarBarAppSettings.isDemoModeEnabled
                    ? Self.demoSnapshotRefreshInterval
                    : Self.liveSnapshotRefreshInterval
                try? await Task.sleep(for: interval)
                guard !Task.isCancelled else {
                    return
                }
                await self?.refreshNow(includeObstructionMap: false)
            }
        }
    }

    private func refreshLocalThroughput() {
        guard isDemoModeEnabled == false else {
            return
        }

        guard let throughput = localThroughputSampler.sample(),
              throughput.downloadMbps.isFinite,
              throughput.uploadMbps.isFinite else {
            return
        }

        var nextSnapshot = snapshot
        if var history = nextSnapshot.history {
            history.currentDownloadMbps = throughput.downloadMbps
            history.currentUploadMbps = throughput.uploadMbps
            nextSnapshot.history = history
        } else if var dishStatus = nextSnapshot.dishStatus {
            dishStatus.downlinkMbps = throughput.downloadMbps
            dishStatus.uplinkMbps = throughput.uploadMbps
            nextSnapshot.dishStatus = dishStatus
        } else {
            return
        }

        snapshot = nextSnapshot
    }

    func startNativeSpeedTest() {
        startSpeedTest(.starlink)
    }

    func cancelNativeSpeedTest() {
        cancelSpeedTest(.starlink)
    }

    func startClientInternetSpeedTest() {
        startSpeedTest(.clientInternet)
    }

    func cancelClientInternetSpeedTest() {
        cancelSpeedTest(.clientInternet)
    }

    func startClientRouterSpeedTest() {
        startSpeedTest(.clientRouter)
    }

    func cancelClientRouterSpeedTest() {
        cancelSpeedTest(.clientRouter)
    }

    func deleteSpeedTestHistoryEntry(_ entry: NativeSpeedTestHistoryEntry) {
        speedTestHistory.removeAll { $0.id == entry.id }
        saveSpeedTestHistory()
    }

    func clearSpeedTestHistory() {
        speedTestHistory.removeAll()
        saveSpeedTestHistory()
    }

    private func startSpeedTest(_ slot: SpeedTestSlot) {
        guard speedTestState(for: slot).isRunning == false else {
            return
        }

        speedTestTask(for: slot)?.cancel()
        let runner = speedTestRunner(for: slot)
        let initialResult = NativeSpeedTestResult(
            startedAt: Date(),
            completedAt: nil,
            latencyMs: 0,
            downloadMbps: 0,
            uploadMbps: 0,
            serverLabel: runner.serverLabel,
            error: nil
        )
        setSpeedTestState(
            NativeSpeedTestState(
                phase: .starting,
                stage: .download,
                result: initialResult
            ),
            for: slot
        )

        setSpeedTestTask(Task { [weak self] in
            do {
                let result = try await runner.run { update in
                    await MainActor.run {
                        guard let self else {
                            return
                        }
                        var state = self.speedTestState(for: slot)
                        state.phase = update.phase
                        state.stage = update.stage
                        var result = state.result ?? initialResult
                        if let latencyMs = update.latencyMs {
                            result.latencyMs = latencyMs
                        }
                        if let downloadMbps = update.downloadMbps {
                            result.downloadMbps = downloadMbps
                        }
                        if let uploadMbps = update.uploadMbps {
                            result.uploadMbps = uploadMbps
                        }
                        state.result = result
                        self.setSpeedTestState(state, for: slot)
                    }
                }

                await MainActor.run {
                    self?.setSpeedTestState(NativeSpeedTestState(phase: .complete, stage: nil, result: result), for: slot)
                    self?.recordSpeedTestResult(result)
                    self?.setSpeedTestTask(nil, for: slot)
                }
            } catch is CancellationError {
                await MainActor.run {
                    self?.setSpeedTestState(.idle, for: slot)
                    self?.setSpeedTestTask(nil, for: slot)
                }
            } catch {
                await MainActor.run {
                    guard let self else {
                        return
                    }
                    var result = self.speedTestState(for: slot).result ?? NativeSpeedTestResult.empty
                    result.completedAt = Date()
                    result.error = error.localizedDescription
                    self.setSpeedTestState(NativeSpeedTestState(phase: .failed, stage: nil, result: result), for: slot)
                    self.setSpeedTestTask(nil, for: slot)
                }
            }
        }, for: slot)
    }

    private func cancelSpeedTest(_ slot: SpeedTestSlot) {
        speedTestTask(for: slot)?.cancel()
        setSpeedTestTask(nil, for: slot)
        setSpeedTestState(.idle, for: slot)
    }

    private func recordSpeedTestResult(_ result: NativeSpeedTestResult) {
        guard result.error == nil else {
            return
        }

        speedTestHistory.insert(NativeSpeedTestHistoryEntry(result: result), at: 0)
        if speedTestHistory.count > Self.maximumSpeedTestHistoryCount {
            speedTestHistory = Array(speedTestHistory.prefix(Self.maximumSpeedTestHistoryCount))
        }
        saveSpeedTestHistory()
    }

    private static func loadSpeedTestHistory() -> [NativeSpeedTestHistoryEntry] {
        guard let data = UserDefaults.standard.data(forKey: speedTestHistoryKey),
              let history = try? JSONDecoder().decode([NativeSpeedTestHistoryEntry].self, from: data) else {
            return []
        }
        return history
    }

    private func saveSpeedTestHistory() {
        guard let data = try? JSONEncoder().encode(speedTestHistory) else {
            return
        }
        UserDefaults.standard.set(data, forKey: Self.speedTestHistoryKey)
    }

    private func speedTestRunner(for slot: SpeedTestSlot) -> NativeSpeedTestRunning {
        switch slot {
        case .starlink:
            speedTestRunner
        case .clientInternet:
            clientInternetSpeedTestRunner
        case .clientRouter:
            clientRouterSpeedTestRunner
        }
    }

    private func speedTestState(for slot: SpeedTestSlot) -> NativeSpeedTestState {
        switch slot {
        case .starlink:
            nativeSpeedTest
        case .clientInternet:
            clientInternetSpeedTest
        case .clientRouter:
            clientRouterSpeedTest
        }
    }

    private func setSpeedTestState(_ state: NativeSpeedTestState, for slot: SpeedTestSlot) {
        switch slot {
        case .starlink:
            nativeSpeedTest = state
        case .clientInternet:
            clientInternetSpeedTest = state
        case .clientRouter:
            clientRouterSpeedTest = state
        }
    }

    private func speedTestTask(for slot: SpeedTestSlot) -> Task<Void, Never>? {
        switch slot {
        case .starlink:
            speedTestTask
        case .clientInternet:
            clientInternetSpeedTestTask
        case .clientRouter:
            clientRouterSpeedTestTask
        }
    }

    private func setSpeedTestTask(_ task: Task<Void, Never>?, for slot: SpeedTestSlot) {
        switch slot {
        case .starlink:
            speedTestTask = task
        case .clientInternet:
            clientInternetSpeedTestTask = task
        case .clientRouter:
            clientRouterSpeedTestTask = task
        }
    }

    private static func routerHost(from snapshot: StarlinkSnapshot) -> String {
        guard let ipv4 = snapshot.routerConfig?.ipv4?.split(separator: "/").first else {
            return "192.168.1.1"
        }
        return String(ipv4)
    }

    private static var isRunningUnderXCTest: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    private enum SpeedTestSlot: Sendable {
        case starlink
        case clientInternet
        case clientRouter
    }
}

protocol NativeSpeedTestRunning: Sendable {
    var serverLabel: String { get }
    func run(progress: @Sendable @escaping (NativeSpeedTestProgress) async -> Void) async throws -> NativeSpeedTestResult
}

struct StarlinkRouterSpeedTestRunner: NativeSpeedTestRunning {
    var serverLabel: String { "Starlink" }

    private let client: StarlinkClient
    private let pollInterval: Duration
    private let timeout: Duration

    init(
        client: StarlinkClient,
        pollInterval: Duration = .seconds(2),
        timeout: Duration = .seconds(90)
    ) {
        self.client = client
        self.pollInterval = pollInterval
        self.timeout = timeout
    }

    func run(progress: @Sendable @escaping (NativeSpeedTestProgress) async -> Void) async throws -> NativeSpeedTestResult {
        let startedAt = Date()

        try Task.checkCancellation()
        await progress(NativeSpeedTestProgress(phase: .starting, stage: .download))
        var status: RouterSpeedtestStatus
        if let startedStatus = try await client.startRouterSpeedtest() {
            status = startedStatus
        } else {
            status = try await client.fetchRouterSpeedtestStatus()
        }

        await progress(
            NativeSpeedTestProgress(
                phase: .running,
                stage: stage(for: status),
                downloadMbps: status.downloadMbps,
                uploadMbps: status.uploadMbps
            )
        )
        let deadline = Date().addingTimeInterval(timeout.timeInterval)
        while status.running && Date() < deadline {
            try Task.checkCancellation()
            try await Task.sleep(for: pollInterval)
            status = try await client.fetchRouterSpeedtestStatus()
            await progress(
                NativeSpeedTestProgress(
                    phase: .running,
                    stage: stage(for: status),
                    downloadMbps: status.downloadMbps,
                    uploadMbps: status.uploadMbps
                )
            )
        }

        guard !status.running else {
            throw URLError(.timedOut)
        }

        if let error = status.error, !error.isEmpty {
            throw StarlinkNativeSpeedTestError.routerError(error)
        }

        let routerStatus = try? await client.fetchRouterStatus()
        let latencyMs = routerStatus?.popPingLatencyMs ?? routerStatus?.pingLatencyMs
        await progress(
            NativeSpeedTestProgress(
                phase: .running,
                stage: .ping,
                latencyMs: latencyMs,
                downloadMbps: status.downloadMbps,
                uploadMbps: status.uploadMbps
            )
        )
        return NativeSpeedTestResult(
            startedAt: startedAt,
            completedAt: Date(),
            latencyMs: latencyMs,
            downloadMbps: status.downloadMbps,
            uploadMbps: status.uploadMbps,
            serverLabel: serverLabel,
            error: nil
        )
    }

    private func stage(for status: RouterSpeedtestStatus) -> NativeSpeedTestStage {
        if status.uploadMbps != nil || status.uploadSamplesMbps.isEmpty == false {
            return .upload
        }
        return .download
    }
}

enum StarlinkNativeSpeedTestError: LocalizedError {
    case routerError(String)

    var errorDescription: String? {
        switch self {
        case let .routerError(message):
            message
        }
    }
}

private extension Duration {
    var timeInterval: TimeInterval {
        let components = self.components
        return TimeInterval(components.seconds) + TimeInterval(components.attoseconds) / 1_000_000_000_000_000_000
    }
}

private struct LocalNetworkThroughput: Equatable {
    var downloadMbps: Double
    var uploadMbps: Double
}

private struct LocalNetworkByteCounter {
    var receivedBytes: UInt64
    var sentBytes: UInt64
    var sampledAt: Date
}

private struct LocalNetworkThroughputSampler {
    private var previousCounter: LocalNetworkByteCounter?

    mutating func sample(now: Date = Date()) -> LocalNetworkThroughput? {
        guard let counter = Self.currentCounter(sampledAt: now) else {
            return nil
        }

        defer {
            previousCounter = counter
        }

        guard let previousCounter else {
            return nil
        }

        let elapsed = counter.sampledAt.timeIntervalSince(previousCounter.sampledAt)
        guard elapsed > 0 else {
            return nil
        }

        let receivedDelta = Self.delta(from: previousCounter.receivedBytes, to: counter.receivedBytes)
        let sentDelta = Self.delta(from: previousCounter.sentBytes, to: counter.sentBytes)

        return LocalNetworkThroughput(
            downloadMbps: Double(receivedDelta) * 8 / elapsed / 1_000_000,
            uploadMbps: Double(sentDelta) * 8 / elapsed / 1_000_000
        )
    }

    private static func currentCounter(sampledAt: Date) -> LocalNetworkByteCounter? {
        var interfaces: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&interfaces) == 0, let first = interfaces else {
            return nil
        }
        defer {
            freeifaddrs(interfaces)
        }

        var receivedBytes: UInt64 = 0
        var sentBytes: UInt64 = 0

        for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let interface = pointer.pointee
            guard let address = interface.ifa_addr,
                  address.pointee.sa_family == UInt8(AF_LINK),
                  isPrimaryNetworkInterface(interface),
                  let data = interface.ifa_data?.assumingMemoryBound(to: if_data.self).pointee else {
                continue
            }

            receivedBytes += UInt64(data.ifi_ibytes)
            sentBytes += UInt64(data.ifi_obytes)
        }

        guard receivedBytes > 0 || sentBytes > 0 else {
            return nil
        }

        return LocalNetworkByteCounter(receivedBytes: receivedBytes, sentBytes: sentBytes, sampledAt: sampledAt)
    }

    private static func isPrimaryNetworkInterface(_ interface: ifaddrs) -> Bool {
        let flags = interface.ifa_flags
        guard (flags & UInt32(IFF_UP)) != 0,
              (flags & UInt32(IFF_RUNNING)) != 0,
              (flags & UInt32(IFF_LOOPBACK)) == 0,
              let name = String(validatingCString: interface.ifa_name) else {
            return false
        }

        return name.hasPrefix("en")
    }

    private static func delta(from previous: UInt64, to current: UInt64) -> UInt64 {
        current >= previous ? current - previous : 0
    }
}
