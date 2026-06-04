import Foundation

struct StarlinkSpeedTestConfiguration: Equatable, Sendable {
    var clientDownloadTarget: URL
    var clientUploadTarget: URL
    var clientDownloadDuration: Duration
    var clientUploadDuration: Duration
    var clientDownloadStreams: Int
    var clientUploadStreams: Int
    var uploadFileSize: Int
    var wifiDownloadDuration: Duration
    var wifiUploadDuration: Duration
    var wifiDownloadStreams: Int
    var wifiUploadStreams: Int

    static let androidDefault = StarlinkSpeedTestConfiguration(
        clientDownloadTarget: URL(string: "https://speedtest.tibro.space/app-250MB.bin")!,
        clientUploadTarget: URL(string: "https://speedtest.tibro.space/app-250MB.bin")!,
        clientDownloadDuration: .seconds(10),
        clientUploadDuration: .seconds(10),
        clientDownloadStreams: 8,
        clientUploadStreams: 3,
        uploadFileSize: 25_165_824,
        wifiDownloadDuration: .seconds(15),
        wifiUploadDuration: .seconds(15),
        wifiDownloadStreams: 8,
        wifiUploadStreams: 8
    )

    static func wifiSpeedEndpoint(routerHost: String) -> URL? {
        var components = URLComponents()
        components.scheme = "http"
        components.host = routerHost
        components.port = 80
        components.path = "/speedtest"
        return components.url
    }
}

struct StarlinkClientInternetSpeedTestRunner: NativeSpeedTestRunning {
    var serverLabel: String { "This Mac to internet" }

    private let client: StarlinkClient
    private let configuration: StarlinkSpeedTestConfiguration
    private let meter: StarlinkSpeedTransferMeter

    init(
        client: StarlinkClient,
        configuration: StarlinkSpeedTestConfiguration = .androidDefault,
        meter: StarlinkSpeedTransferMeter = StarlinkSpeedTransferMeter()
    ) {
        self.client = client
        self.configuration = configuration
        self.meter = meter
    }

    func run(progress: @Sendable @escaping (NativeSpeedTestProgress) async -> Void) async throws -> NativeSpeedTestResult {
        let startedAt = Date()

        try Task.checkCancellation()
        await progress(NativeSpeedTestProgress(phase: .starting, stage: .download))

        await progress(NativeSpeedTestProgress(phase: .running, stage: .download))
        let downloadMbps = try await meter.measureDownload(
            target: configuration.clientDownloadTarget,
            duration: configuration.clientDownloadDuration,
            streams: configuration.clientDownloadStreams,
            progress: { downloadMbps in
                await progress(NativeSpeedTestProgress(phase: .running, stage: .download, downloadMbps: downloadMbps))
            }
        )
        await progress(
            NativeSpeedTestProgress(
                phase: .running,
                stage: .download,
                downloadMbps: downloadMbps
            )
        )

        let routerStatus = try? await client.fetchRouterStatus()
        let latencyMs = routerStatus?.popPingLatencyMs ?? routerStatus?.pingLatencyMs
        await progress(
            NativeSpeedTestProgress(
                phase: .running,
                stage: .ping,
                latencyMs: latencyMs,
                downloadMbps: downloadMbps
            )
        )

        return NativeSpeedTestResult(
            startedAt: startedAt,
            completedAt: Date(),
            latencyMs: latencyMs,
            downloadMbps: downloadMbps,
            uploadMbps: nil,
            serverLabel: serverLabel,
            error: nil
        )
    }
}

typealias StarlinkAppSpeedTestRunner = StarlinkClientInternetSpeedTestRunner

struct StarlinkClientRouterSpeedTestRunner: NativeSpeedTestRunning {
    var serverLabel: String { "This Mac to router" }

    private let routerHost: String
    private let configuration: StarlinkSpeedTestConfiguration
    private let meter: StarlinkSpeedTransferMeter

    init(
        routerHost: String = "192.168.1.1",
        configuration: StarlinkSpeedTestConfiguration = .androidDefault,
        meter: StarlinkSpeedTransferMeter = StarlinkSpeedTransferMeter()
    ) {
        self.routerHost = routerHost
        self.configuration = configuration
        self.meter = meter
    }

    func run(progress: @Sendable @escaping (NativeSpeedTestProgress) async -> Void) async throws -> NativeSpeedTestResult {
        let startedAt = Date()
        guard let endpoint = StarlinkSpeedTestConfiguration.wifiSpeedEndpoint(routerHost: routerHost) else {
            throw URLError(.badURL)
        }

        try Task.checkCancellation()
        await progress(NativeSpeedTestProgress(phase: .starting, stage: .download))
        await progress(NativeSpeedTestProgress(phase: .running, stage: .download))

        let downloadMbps = try await meter.measureDownload(
            target: endpoint,
            duration: configuration.wifiDownloadDuration,
            streams: configuration.wifiDownloadStreams,
            progress: { downloadMbps in
                await progress(NativeSpeedTestProgress(phase: .running, stage: .download, downloadMbps: downloadMbps))
            }
        )
        await progress(
            NativeSpeedTestProgress(
                phase: .running,
                stage: .download,
                downloadMbps: downloadMbps
            )
        )

        try Task.checkCancellation()
        await progress(
            NativeSpeedTestProgress(
                phase: .running,
                stage: .upload,
                downloadMbps: downloadMbps,
                uploadMbps: 0
            )
        )
        let uploadMbps = try await meter.measureUpload(
            target: endpoint,
            duration: configuration.wifiUploadDuration,
            streams: configuration.wifiUploadStreams,
            uploadFileSize: configuration.uploadFileSize,
            progress: { uploadMbps in
                await progress(
                    NativeSpeedTestProgress(
                        phase: .running,
                        stage: .upload,
                        downloadMbps: downloadMbps,
                        uploadMbps: uploadMbps
                    )
                )
            }
        )
        await progress(
            NativeSpeedTestProgress(
                phase: .running,
                stage: .upload,
                downloadMbps: downloadMbps,
                uploadMbps: uploadMbps
            )
        )

        return NativeSpeedTestResult(
            startedAt: startedAt,
            completedAt: Date(),
            latencyMs: nil,
            downloadMbps: downloadMbps,
            uploadMbps: uploadMbps,
            serverLabel: serverLabel,
            error: nil
        )
    }
}

struct StarlinkSpeedTransferMeter: Sendable {
    func measureDownload(
        target: URL,
        duration: Duration,
        streams: Int,
        progress: (@Sendable (Double) async -> Void)? = nil
    ) async throws -> Double {
        try await measure(target: target, duration: duration, streams: streams, kind: .download, progress: progress)
    }

    func measureUpload(
        target: URL,
        duration: Duration,
        streams: Int,
        uploadFileSize: Int,
        progress: (@Sendable (Double) async -> Void)? = nil
    ) async throws -> Double {
        let uploadFile = try ensureUploadFile(size: uploadFileSize)
        return try await measure(
            target: target,
            duration: duration,
            streams: streams,
            kind: .uploadFile(uploadFile, size: uploadFileSize),
            progress: progress
        )
    }

    private func measure(
        target: URL,
        duration: Duration,
        streams: Int,
        kind: TransferKind,
        progress: (@Sendable (Double) async -> Void)? = nil
    ) async throws -> Double {
        let startedAt = Date()
        let deadline = startedAt.addingTimeInterval(duration.starlinkTimeInterval)
        let counter = StarlinkTransferCounter()
        let delegate = StarlinkTransferDelegate(counter: counter)
        let session = URLSession(configuration: .ephemeral, delegate: delegate, delegateQueue: nil)
        defer {
            session.invalidateAndCancel()
        }

        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<max(1, streams) {
                group.addTask {
                    while Date() < deadline {
                        try Task.checkCancellation()
                        try await runSingleTransfer(target: target, kind: kind, session: session, delegate: delegate, deadline: deadline)
                    }
                }
            }

            group.addTask {
                try await Task.sleep(for: duration)
                session.invalidateAndCancel()
            }

            if let progress {
                group.addTask {
                    while Date() < deadline {
                        try Task.checkCancellation()
                        try await Task.sleep(for: .milliseconds(500))
                        let elapsed = max(Date().timeIntervalSince(startedAt), 0.001)
                        let mbps = Double(counter.bytes) * 8 / elapsed / 1_000_000
                        await progress(mbps)
                    }
                }
            }

            do {
                try await group.waitForAll()
            } catch let error as URLError where error.code == .cancelled {
                // Expected when the timed window closes and in-flight streams are stopped.
            }
        }

        let elapsed = max(Date().timeIntervalSince(startedAt), 0.001)
        return Double(counter.bytes) * 8 / elapsed / 1_000_000
    }

    private func ensureUploadFile(size: Int) throws -> URL {
        let fileURL = FileManager.default.temporaryDirectory.appendingPathComponent("upload-\(size).dat")
        if let attributes = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
           let existingSize = attributes[.size] as? NSNumber,
           existingSize.intValue >= size {
            return fileURL
        }

        FileManager.default.createFile(atPath: fileURL.path, contents: nil)
        let handle = try FileHandle(forWritingTo: fileURL)
        defer {
            try? handle.close()
        }

        var generator = SystemRandomNumberGenerator()
        var remaining = size
        let chunkSize = 1_048_576
        while remaining > 0 {
            let byteCount = min(chunkSize, remaining)
            var bytes = [UInt8]()
            bytes.reserveCapacity(byteCount)
            for _ in 0..<byteCount {
                bytes.append(UInt8.random(in: UInt8.min...UInt8.max, using: &generator))
            }
            try handle.write(contentsOf: Data(bytes))
            remaining -= byteCount
        }

        return fileURL
    }
}

private enum TransferKind: @unchecked Sendable {
    case download
    case uploadFile(URL, size: Int)
}

private enum StarlinkTransferError: LocalizedError {
    case httpStatus(Int)

    var errorDescription: String? {
        switch self {
        case let .httpStatus(statusCode):
            "Speed test endpoint returned HTTP \(statusCode)."
        }
    }
}

private func runSingleTransfer(
    target: URL,
    kind: TransferKind,
    session: URLSession,
    delegate: StarlinkTransferDelegate,
    deadline: Date
) async throws {
    var request = URLRequest(url: target, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData)
    request.timeoutInterval = max(deadline.timeIntervalSinceNow + 5, 5)

    let task: URLSessionTask
    switch kind {
    case .download:
        task = session.dataTask(with: request)
    case let .uploadFile(fileURL, size):
        request.httpMethod = "POST"
        request.setValue("text/plain", forHTTPHeaderField: "Content-Type")
        request.setValue("\(size)", forHTTPHeaderField: "Content-Length")
        task = session.uploadTask(with: request, fromFile: fileURL)
    }

    try await withTaskCancellationHandler {
        try await withCheckedThrowingContinuation { continuation in
            delegate.register(continuation, for: task)
            task.resume()
        }
    } onCancel: {
        task.cancel()
    }
}

private final class StarlinkTransferCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var storedBytes: Int64 = 0

    var bytes: Int64 {
        lock.withLock { storedBytes }
    }

    func add(_ count: Int64) {
        lock.withLock {
            storedBytes += count
        }
    }
}

private final class StarlinkTransferDelegate: NSObject, URLSessionDataDelegate, URLSessionTaskDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var continuations: [Int: CheckedContinuation<Void, Error>] = [:]
    private var statusCodes: [Int: Int] = [:]
    private let counter: StarlinkTransferCounter

    init(counter: StarlinkTransferCounter) {
        self.counter = counter
    }

    func register(_ continuation: CheckedContinuation<Void, Error>, for task: URLSessionTask) {
        lock.withLock {
            continuations[task.taskIdentifier] = continuation
        }
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        if let httpResponse = response as? HTTPURLResponse {
            lock.withLock {
                statusCodes[dataTask.taskIdentifier] = httpResponse.statusCode
            }
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        counter.add(Int64(data.count))
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didSendBodyData bytesSent: Int64,
        totalBytesSent: Int64,
        totalBytesExpectedToSend: Int64
    ) {
        counter.add(bytesSent)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let completion = lock.withLock {
            (
                continuation: continuations.removeValue(forKey: task.taskIdentifier),
                statusCode: statusCodes.removeValue(forKey: task.taskIdentifier)
            )
        }

        if let error {
            completion.continuation?.resume(throwing: error)
        } else if let statusCode = completion.statusCode, statusCode >= 400 {
            completion.continuation?.resume(throwing: StarlinkTransferError.httpStatus(statusCode))
        } else {
            completion.continuation?.resume()
        }
    }
}

private extension NSLock {
    func withLock<T>(_ body: () throws -> T) rethrows -> T {
        lock()
        defer { unlock() }
        return try body()
    }
}

private extension Duration {
    var starlinkTimeInterval: TimeInterval {
        let components = self.components
        return TimeInterval(components.seconds) + TimeInterval(components.attoseconds) / 1_000_000_000_000_000_000
    }
}
