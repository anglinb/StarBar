import Foundation

@MainActor
final class StarbarStore: ObservableObject {
    @Published private(set) var snapshot: StarlinkSnapshot
    @Published private(set) var isRefreshing = false
    @Published private(set) var lastRefreshError: String?
    @Published private(set) var nativeSpeedTest: NativeSpeedTestState = .idle

    private let client: StarlinkClient
    private let speedTestRunner: NativeSpeedTestRunning
    private var pollingTask: Task<Void, Never>?
    private var speedTestTask: Task<Void, Never>?

    init(
        client: StarlinkClient = StarlinkAPIClient(),
        speedTestRunner: NativeSpeedTestRunning? = nil,
        initialSnapshot: StarlinkSnapshot = .sample
    ) {
        self.client = client
        self.speedTestRunner = speedTestRunner ?? StarlinkRouterSpeedTestRunner(client: client)
        self.snapshot = initialSnapshot
    }

    deinit {
        pollingTask?.cancel()
        speedTestTask?.cancel()
    }

    func start() {
        guard pollingTask == nil else {
            return
        }

        refresh()
        pollingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                await self?.refreshNow(includeObstructionMap: false)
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

    func startNativeSpeedTest() {
        guard nativeSpeedTest.isRunning == false else {
            return
        }

        speedTestTask?.cancel()
        let runner = speedTestRunner
        nativeSpeedTest = NativeSpeedTestState(
            phase: .starting,
            result: NativeSpeedTestResult(
                startedAt: Date(),
                completedAt: nil,
                latencyMs: nil,
                downloadMbps: nil,
                uploadMbps: nil,
                serverLabel: runner.serverLabel,
                error: nil
            )
        )

        speedTestTask = Task { [weak self] in
            do {
                let result = try await runner.run { phase in
                    await MainActor.run {
                        guard let self else {
                            return
                        }
                        self.nativeSpeedTest.phase = phase
                    }
                }

                await MainActor.run {
                    self?.nativeSpeedTest = NativeSpeedTestState(phase: .complete, result: result)
                    self?.speedTestTask = nil
                }
            } catch is CancellationError {
                await MainActor.run {
                    self?.nativeSpeedTest = .idle
                    self?.speedTestTask = nil
                }
            } catch {
                await MainActor.run {
                    guard let self else {
                        return
                    }
                    var result = self.nativeSpeedTest.result ?? NativeSpeedTestResult.empty
                    result.completedAt = Date()
                    result.error = error.localizedDescription
                    self.nativeSpeedTest = NativeSpeedTestState(phase: .failed, result: result)
                    self.speedTestTask = nil
                }
            }
        }
    }

    func cancelNativeSpeedTest() {
        speedTestTask?.cancel()
        speedTestTask = nil
        nativeSpeedTest = .idle
    }
}

protocol NativeSpeedTestRunning: Sendable {
    var serverLabel: String { get }
    func run(progress: @Sendable @escaping (NativeSpeedTestPhase) async -> Void) async throws -> NativeSpeedTestResult
}

struct StarlinkRouterSpeedTestRunner: NativeSpeedTestRunning {
    var serverLabel: String { "Starlink router" }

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

    func run(progress: @Sendable @escaping (NativeSpeedTestPhase) async -> Void) async throws -> NativeSpeedTestResult {
        let startedAt = Date()

        try Task.checkCancellation()
        await progress(.starting)
        var status: RouterSpeedtestStatus
        if let startedStatus = try await client.startRouterSpeedtest() {
            status = startedStatus
        } else {
            status = try await client.fetchRouterSpeedtestStatus()
        }

        await progress(.running)
        let deadline = Date().addingTimeInterval(timeout.timeInterval)
        while status.running && Date() < deadline {
            try Task.checkCancellation()
            try await Task.sleep(for: pollInterval)
            status = try await client.fetchRouterSpeedtestStatus()
        }

        guard !status.running else {
            throw URLError(.timedOut)
        }

        if let error = status.error, !error.isEmpty {
            throw StarlinkNativeSpeedTestError.routerError(error)
        }

        let routerStatus = try? await client.fetchRouterStatus()
        return NativeSpeedTestResult(
            startedAt: startedAt,
            completedAt: Date(),
            latencyMs: routerStatus?.popPingLatencyMs ?? routerStatus?.pingLatencyMs,
            downloadMbps: status.downloadMbps,
            uploadMbps: status.uploadMbps,
            serverLabel: serverLabel,
            error: nil
        )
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
