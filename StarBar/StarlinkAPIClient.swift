import Foundation
import SwiftProtobuf

protocol StarlinkClient: Sendable {
    func fetchDishStatus() async throws -> DishStatus
    func fetchHistorySummary() async throws -> HistorySummary
    func fetchObstructionMap() async throws -> StarBarObstructionMap
    func fetchDishDeviceInfo() async throws -> StarlinkDeviceInfo
    func fetchRouterStatus() async throws -> RouterStatus
    func fetchRouterClients() async throws -> [RouterClient]
    func fetchRouterConfig() async throws -> RouterConfig
    func fetchRouterDeviceInfo() async throws -> StarlinkDeviceInfo
    func fetchRouterNetworkInterfaces() async throws -> [RouterNetworkInterface]
    func fetchRouterRadioStats() async throws -> [RouterRadioStats]
    func fetchRouterSpeedtestStatus() async throws -> RouterSpeedtestStatus
    func startRouterSpeedtest() async throws -> RouterSpeedtestStatus?
    func fetchRouterClientHistory() async throws -> RouterClientHistory
    func fetchRouterGuestInfo() async throws -> RouterGuestInfo
    func fetchSnapshot(includeObstructionMap: Bool) async -> StarlinkSnapshot
}

enum StarlinkAPIError: LocalizedError, Equatable, Sendable {
    case requestFailed(request: String, target: String, status: Int, message: String)
    case invalidJSON(request: String)
    case invalidResponse(request: String)
    case missingResponseKey(String)
    case permissionDenied(String)
    case unimplemented(String)
    case unsupportedCompression(request: String)

    var errorDescription: String? {
        switch self {
        case let .requestFailed(request, target, status, message):
            "\(request) failed on \(target) with status \(status): \(message)"
        case let .invalidJSON(request):
            "\(request) returned invalid JSON."
        case let .invalidResponse(request):
            "\(request) returned an invalid Starlink response."
        case let .missingResponseKey(key):
            "Starlink response did not include \(key)."
        case let .permissionDenied(request):
            "\(request) is denied by this Starlink."
        case let .unimplemented(request):
            "\(request) is not implemented by this Starlink."
        case let .unsupportedCompression(request):
            "\(request) returned a compressed gRPC-Web frame, which StarBar cannot decode yet."
        }
    }
}

private struct StarlinkGRPCWebEndpoint: Equatable, Sendable {
    var url: URL
    var displayTarget: String
}

protocol StarlinkURLSession {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

extension URLSession: StarlinkURLSession {}

final class StarlinkAPIClient: StarlinkClient, @unchecked Sendable {
    static let defaultDishTarget = "192.168.100.1:9200"
    static let defaultRouterTarget = "192.168.1.1:9000"

    private static let grpcWebServicePath = "SpaceX.API.Device.Device/Handle"

    private let dishEndpoint: StarlinkGRPCWebEndpoint
    private let routerEndpoint: StarlinkGRPCWebEndpoint
    private let timeoutSeconds: TimeInterval
    private let session: any StarlinkURLSession

    init(
        dishTarget: String = ProcessInfo.processInfo.environment["STARBAR_DISH_TARGET"] ?? defaultDishTarget,
        routerTarget: String = ProcessInfo.processInfo.environment["STARBAR_ROUTER_TARGET"] ?? defaultRouterTarget,
        timeoutSeconds: Int = 4,
        session: any StarlinkURLSession = URLSession.shared
    ) {
        let environment = ProcessInfo.processInfo.environment
        self.dishEndpoint = Self.grpcWebEndpoint(
            explicitURL: environment["STARBAR_DISH_GRPC_WEB_URL"],
            target: dishTarget,
            defaultPlaintextPort: 9200,
            defaultWebPort: 9201
        )
        self.routerEndpoint = Self.grpcWebEndpoint(
            explicitURL: environment["STARBAR_ROUTER_GRPC_WEB_URL"],
            target: routerTarget,
            defaultPlaintextPort: 9000,
            defaultWebPort: 9001
        )
        self.timeoutSeconds = TimeInterval(timeoutSeconds)
        self.session = session
    }

    func fetchDishStatus() async throws -> DishStatus {
        let response = try await call(.getStatus, endpoint: dishEndpoint)
        guard case let .dishGetStatus(status)? = response.response else {
            throw StarlinkAPIError.missingResponseKey("dishGetStatus")
        }
        return try StarlinkMapper.mapDishStatus(Self.jsonObject(status, request: "get_status"))
    }

    func fetchHistorySummary() async throws -> HistorySummary {
        let response = try await call(.getHistory, endpoint: dishEndpoint)
        guard case let .dishGetHistory(history)? = response.response else {
            throw StarlinkAPIError.missingResponseKey("dishGetHistory")
        }
        return try StarlinkMapper.mapHistorySummary(Self.jsonObject(history, request: "get_history"))
    }

    func fetchObstructionMap() async throws -> StarBarObstructionMap {
        let response = try await call(.dishGetObstructionMap, endpoint: dishEndpoint)
        guard case let .dishGetObstructionMap(obstruction)? = response.response else {
            throw StarlinkAPIError.missingResponseKey("dishGetObstructionMap")
        }
        return try StarlinkMapper.mapObstructionMap(Self.jsonObject(obstruction, request: "dish_get_obstruction_map"))
    }

    func fetchDishDeviceInfo() async throws -> StarlinkDeviceInfo {
        let response = try await call(.getDeviceInfo, endpoint: dishEndpoint)
        guard case let .getDeviceInfo(deviceInfo)? = response.response,
              let info = try Self.jsonObject(deviceInfo, request: "get_device_info").object("deviceInfo") else {
            throw StarlinkAPIError.missingResponseKey("getDeviceInfo.deviceInfo")
        }
        return StarlinkMapper.mapDeviceInfo(info)
    }

    func fetchRouterStatus() async throws -> RouterStatus {
        let response = try await call(.getStatus, endpoint: routerEndpoint)
        guard case let .wifiGetStatus(status)? = response.response else {
            throw StarlinkAPIError.missingResponseKey("wifiGetStatus")
        }
        return try StarlinkMapper.mapRouterStatus(Self.jsonObject(status, request: "get_status"))
    }

    func fetchRouterClients() async throws -> [RouterClient] {
        let response = try await call(.wifiGetClients, endpoint: routerEndpoint)
        guard case let .wifiGetClients(clientsResponse)? = response.response,
              let clients = try Self.jsonObject(clientsResponse, request: "wifi_get_clients").array("clients") else {
            throw StarlinkAPIError.missingResponseKey("wifiGetClients.clients")
        }
        return clients.compactMap { $0 as? [String: Any] }.map(StarlinkMapper.mapRouterClient)
    }

    func fetchRouterConfig() async throws -> RouterConfig {
        let response = try await call(.wifiGetConfig, endpoint: routerEndpoint)
        guard case let .wifiGetConfig(configResponse)? = response.response,
              let config = try Self.jsonObject(configResponse, request: "wifi_get_config").object("wifiConfig") else {
            throw StarlinkAPIError.missingResponseKey("wifiGetConfig.wifiConfig")
        }
        return StarlinkMapper.mapRouterConfig(config)
    }

    func fetchRouterDeviceInfo() async throws -> StarlinkDeviceInfo {
        let response = try await call(.getDeviceInfo, endpoint: routerEndpoint)
        guard case let .getDeviceInfo(deviceInfo)? = response.response,
              let info = try Self.jsonObject(deviceInfo, request: "get_device_info").object("deviceInfo") else {
            throw StarlinkAPIError.missingResponseKey("getDeviceInfo.deviceInfo")
        }
        return StarlinkMapper.mapDeviceInfo(info)
    }

    func fetchRouterNetworkInterfaces() async throws -> [RouterNetworkInterface] {
        let response = try await call(.getNetworkInterfaces, endpoint: routerEndpoint)
        guard case let .getNetworkInterfaces(interfacesResponse)? = response.response,
              let interfaces = try Self.jsonObject(interfacesResponse, request: "get_network_interfaces").array("networkInterfaces") else {
            throw StarlinkAPIError.missingResponseKey("getNetworkInterfaces.networkInterfaces")
        }
        return interfaces.compactMap { $0 as? [String: Any] }.map(StarlinkMapper.mapRouterNetworkInterface)
    }

    func fetchRouterRadioStats() async throws -> [RouterRadioStats] {
        let response = try await call(.getRadioStats, endpoint: routerEndpoint)
        guard case let .getRadioStats(statsResponse)? = response.response,
              let stats = try Self.jsonObject(statsResponse, request: "get_radio_stats").array("radioStats") else {
            throw StarlinkAPIError.missingResponseKey("getRadioStats.radioStats")
        }
        return stats.compactMap { $0 as? [String: Any] }.map(StarlinkMapper.mapRouterRadioStats)
    }

    func fetchRouterSpeedtestStatus() async throws -> RouterSpeedtestStatus {
        let response = try await call(.getSpeedtestStatus, endpoint: routerEndpoint)
        guard case let .getSpeedtestStatus(speedtestResponse)? = response.response,
              let status = try Self.jsonObject(speedtestResponse, request: "get_speedtest_status").object("status") else {
            throw StarlinkAPIError.missingResponseKey("getSpeedtestStatus.status")
        }
        return StarlinkMapper.mapRouterSpeedtestStatus(status)
    }

    func startRouterSpeedtest() async throws -> RouterSpeedtestStatus? {
        let response = try await call(.startSpeedtest, endpoint: routerEndpoint)
        guard case .startSpeedtest? = response.response else {
            throw StarlinkAPIError.missingResponseKey("startSpeedtest")
        }
        return try? await fetchRouterSpeedtestStatus()
    }

    func fetchRouterClientHistory() async throws -> RouterClientHistory {
        let response = try await call(.wifiGetClientHistory, endpoint: routerEndpoint)
        guard case let .wifiGetClientHistory(history)? = response.response else {
            throw StarlinkAPIError.missingResponseKey("wifiGetClientHistory")
        }
        return try StarlinkMapper.mapRouterClientHistory(Self.jsonObject(history, request: "wifi_get_client_history"))
    }

    func fetchRouterGuestInfo() async throws -> RouterGuestInfo {
        let response = try await call(.wifiGuestInfo, endpoint: routerEndpoint)
        guard case let .wifiGuestInfo(info)? = response.response else {
            throw StarlinkAPIError.missingResponseKey("wifiGuestInfo")
        }
        return try StarlinkMapper.mapRouterGuestInfo(Self.jsonObject(info, request: "wifi_guest_info"))
    }

    func fetchSnapshot(includeObstructionMap: Bool = true) async -> StarlinkSnapshot {
        async let dishStatusResult = Self.capture { try await self.fetchDishStatus() }
        async let historyResult = Self.capture { try await self.fetchHistorySummary() }
        async let dishDeviceInfoResult = Self.capture { try await self.fetchDishDeviceInfo() }
        async let routerStatusResult = Self.capture { try await self.fetchRouterStatus() }
        async let routerClientsResult = Self.capture { try await self.fetchRouterClients() }
        async let routerConfigResult = Self.capture { try await self.fetchRouterConfig() }
        async let routerDeviceInfoResult = Self.capture { try await self.fetchRouterDeviceInfo() }
        async let routerNetworkInterfacesResult = Self.capture { try await self.fetchRouterNetworkInterfaces() }
        async let routerRadioStatsResult = Self.capture { try await self.fetchRouterRadioStats() }
        async let routerSpeedtestStatusResult = Self.capture { try await self.fetchRouterSpeedtestStatus() }
        async let routerClientHistoryResult = Self.capture { try await self.fetchRouterClientHistory() }
        async let routerGuestInfoResult = Self.capture { try await self.fetchRouterGuestInfo() }

        let obstructionResult: Result<StarBarObstructionMap, Error>?
        if includeObstructionMap {
            obstructionResult = await Self.capture { try await self.fetchObstructionMap() }
        } else {
            obstructionResult = nil
        }

        var errors: [String] = []
        let dishStatus = Self.value(await dishStatusResult, errors: &errors)
        let history = Self.value(await historyResult, errors: &errors)
        let dishDeviceInfo = Self.value(await dishDeviceInfoResult, errors: &errors)
        let routerStatus = Self.value(await routerStatusResult, errors: &errors)
        let routerClients = Self.value(await routerClientsResult, errors: &errors) ?? []
        let routerConfig = Self.value(await routerConfigResult, errors: &errors)
        let routerDeviceInfo = Self.value(await routerDeviceInfoResult, errors: &errors)
        let routerNetworkInterfaces = Self.value(await routerNetworkInterfacesResult, errors: &errors) ?? []
        let routerRadioStats = Self.value(await routerRadioStatsResult, errors: &errors) ?? []
        let routerSpeedtestStatus = Self.value(await routerSpeedtestStatusResult, errors: &errors)
        let routerClientHistory = Self.value(await routerClientHistoryResult, errors: &errors)
        let routerGuestInfo = Self.value(await routerGuestInfoResult, errors: &errors)
        let obstructionMap = obstructionResult.flatMap { Self.value($0, errors: &errors) }

        return StarlinkSnapshot(
            refreshedAt: Date(),
            dishStatus: dishStatus,
            history: history,
            obstructionMap: obstructionMap,
            routerStatus: routerStatus,
            routerClients: routerClients,
            routerConfig: routerConfig,
            dishDeviceInfo: dishDeviceInfo,
            routerDeviceInfo: routerDeviceInfo,
            routerNetworkInterfaces: routerNetworkInterfaces,
            routerRadioStats: routerRadioStats,
            routerSpeedtestStatus: routerSpeedtestStatus,
            routerClientHistory: routerClientHistory,
            routerGuestInfo: routerGuestInfo,
            errors: errors
        )
    }

    private static func capture<T: Sendable>(_ operation: @Sendable @escaping () async throws -> T) async -> Result<T, Error> {
        do {
            return .success(try await operation())
        } catch {
            return .failure(error)
        }
    }

    private static func value<T>(_ result: Result<T, Error>, errors: inout [String]) -> T? {
        switch result {
        case let .success(value):
            return value
        case let .failure(error):
            errors.append(error.localizedDescription)
            return nil
        }
    }

    private func call(_ requestName: StarlinkRequestName, endpoint: StarlinkGRPCWebEndpoint) async throws -> SpaceX_API_Device_Response {
        let requestMessage = try requestName.protobufRequest().serializedData()
        var urlRequest = URLRequest(url: endpoint.url)
        urlRequest.httpMethod = "POST"
        urlRequest.timeoutInterval = timeoutSeconds
        urlRequest.setValue("application/grpc-web+proto", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("1", forHTTPHeaderField: "X-Grpc-Web")
        urlRequest.setValue("StarBar/1.0", forHTTPHeaderField: "User-Agent")
        urlRequest.httpBody = Self.grpcWebFrame(message: requestMessage)

        let (data, urlResponse) = try await session.data(for: urlRequest)
        guard let httpResponse = urlResponse as? HTTPURLResponse else {
            throw StarlinkAPIError.invalidResponse(request: requestName.rawValue)
        }

        guard (200..<300).contains(httpResponse.statusCode) else {
            let message = String(data: data, encoding: .utf8) ?? HTTPURLResponse.localizedString(forStatusCode: httpResponse.statusCode)
            throw StarlinkAPIError.requestFailed(
                request: requestName.rawValue,
                target: endpoint.displayTarget,
                status: httpResponse.statusCode,
                message: message.trimmingCharacters(in: .whitespacesAndNewlines)
            )
        }

        let parsed = try Self.parseGRPCWebResponse(data, request: requestName.rawValue)
        let headers = Self.normalizedHeaders(httpResponse)
        let status = parsed.trailers["grpc-status"] ?? headers["grpc-status"]
        if let status, status != "0" {
            let message = parsed.trailers["grpc-message"] ?? headers["grpc-message"] ?? "gRPC status \(status)"
            if status == "7" || message.localizedCaseInsensitiveContains("PermissionDenied") {
                throw StarlinkAPIError.permissionDenied(requestName.rawValue)
            }
            if status == "12" || message.localizedCaseInsensitiveContains("Unimplemented") {
                throw StarlinkAPIError.unimplemented(requestName.rawValue)
            }
            throw StarlinkAPIError.requestFailed(
                request: requestName.rawValue,
                target: endpoint.displayTarget,
                status: Int(status) ?? -1,
                message: message
            )
        }

        guard let messageData = parsed.messages.first else {
            throw StarlinkAPIError.invalidResponse(request: requestName.rawValue)
        }
        return try SpaceX_API_Device_Response(serializedBytes: messageData)
    }

    private static func grpcWebEndpoint(
        explicitURL: String?,
        target: String,
        defaultPlaintextPort: Int,
        defaultWebPort: Int
    ) -> StarlinkGRPCWebEndpoint {
        if let explicitURL, let url = URL(string: explicitURL) {
            return StarlinkGRPCWebEndpoint(url: url, displayTarget: explicitURL)
        }

        let normalizedTarget = target.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: normalizedTarget), let scheme = url.scheme, scheme.hasPrefix("http") {
            return StarlinkGRPCWebEndpoint(url: url, displayTarget: normalizedTarget)
        }

        let separator = normalizedTarget.lastIndex(of: ":")
        let host = separator.map { String(normalizedTarget[..<$0]) } ?? normalizedTarget
        let requestedPort = separator.flatMap { Int(normalizedTarget[normalizedTarget.index(after: $0)...]) }
        let webPort = requestedPort == defaultPlaintextPort ? defaultWebPort : (requestedPort ?? defaultWebPort)
        let url = URL(string: "http://\(host):\(webPort)/\(grpcWebServicePath)")!
        return StarlinkGRPCWebEndpoint(url: url, displayTarget: "\(host):\(webPort)")
    }

    private static func grpcWebFrame(message: Data) -> Data {
        var frame = Data([0])
        var length = UInt32(message.count).bigEndian
        withUnsafeBytes(of: &length) { bytes in
            frame.append(contentsOf: bytes)
        }
        frame.append(message)
        return frame
    }

    private static func parseGRPCWebResponse(_ data: Data, request: String) throws -> (messages: [Data], trailers: [String: String]) {
        var offset = 0
        var messages: [Data] = []
        var trailers: [String: String] = [:]

        while offset < data.count {
            guard data.count - offset >= 5 else {
                throw StarlinkAPIError.invalidResponse(request: request)
            }

            let flags = data[offset]
            let lengthStart = offset + 1
            let length = data[lengthStart..<(lengthStart + 4)].reduce(0) { ($0 << 8) | Int($1) }
            let payloadStart = offset + 5
            let payloadEnd = payloadStart + length
            guard payloadEnd <= data.count else {
                throw StarlinkAPIError.invalidResponse(request: request)
            }

            let payload = data[payloadStart..<payloadEnd]
            if flags & 0x80 == 0x80 {
                parseTrailerBlock(Data(payload)).forEach { trailers[$0.key] = $0.value }
            } else if flags & 0x01 == 0x01 {
                throw StarlinkAPIError.unsupportedCompression(request: request)
            } else {
                messages.append(Data(payload))
            }

            offset = payloadEnd
        }

        return (messages, trailers)
    }

    private static func parseTrailerBlock(_ data: Data) -> [String: String] {
        let text = String(data: data, encoding: .utf8) ?? ""
        var trailers: [String: String] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            guard let separator = line.firstIndex(of: ":") else {
                continue
            }
            let key = line[..<separator].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let valueStart = line.index(after: separator)
            let value = line[valueStart...].trimmingCharacters(in: .whitespacesAndNewlines)
            trailers[key] = value.removingPercentEncoding ?? value
        }
        return trailers
    }

    private static func normalizedHeaders(_ response: HTTPURLResponse) -> [String: String] {
        response.allHeaderFields.reduce(into: [:]) { result, pair in
            guard let key = pair.key as? String else {
                return
            }
            result[key.lowercased()] = "\(pair.value)"
        }
    }

    private static func jsonObject<Message: SwiftProtobuf.Message>(_ message: Message, request: String) throws -> [String: Any] {
        do {
            let data = try message.jsonUTF8Data()
            guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw StarlinkAPIError.invalidJSON(request: request)
            }
            return object
        } catch let error as StarlinkAPIError {
            throw error
        } catch {
            throw StarlinkAPIError.invalidJSON(request: request)
        }
    }
}

private enum StarlinkRequestName: String, Sendable {
    case getStatus = "get_status"
    case getHistory = "get_history"
    case dishGetObstructionMap = "dish_get_obstruction_map"
    case getDeviceInfo = "get_device_info"
    case wifiGetClients = "wifi_get_clients"
    case wifiGetConfig = "wifi_get_config"
    case getNetworkInterfaces = "get_network_interfaces"
    case getRadioStats = "get_radio_stats"
    case getSpeedtestStatus = "get_speedtest_status"
    case startSpeedtest = "start_speedtest"
    case wifiGetClientHistory = "wifi_get_client_history"
    case wifiGuestInfo = "wifi_guest_info"

    func protobufRequest() -> SpaceX_API_Device_Request {
        var request = SpaceX_API_Device_Request()
        switch self {
        case .getStatus:
            request.getStatus = SpaceX_API_Device_GetStatusRequest()
        case .getHistory:
            request.getHistory = SpaceX_API_Device_GetHistoryRequest()
        case .dishGetObstructionMap:
            request.dishGetObstructionMap = SpaceX_API_Device_DishGetObstructionMapRequest()
        case .getDeviceInfo:
            request.getDeviceInfo = SpaceX_API_Device_GetDeviceInfoRequest()
        case .wifiGetClients:
            request.wifiGetClients = SpaceX_API_Device_WifiGetClientsRequest()
        case .wifiGetConfig:
            request.wifiGetConfig = SpaceX_API_Device_WifiGetConfigRequest()
        case .getNetworkInterfaces:
            request.getNetworkInterfaces = SpaceX_API_Device_GetNetworkInterfacesRequest()
        case .getRadioStats:
            request.getRadioStats = SpaceX_API_Device_GetRadioStatsRequest()
        case .getSpeedtestStatus:
            request.getSpeedtestStatus = SpaceX_API_Device_GetSpeedtestStatusRequest()
        case .startSpeedtest:
            var speedtest = SpaceX_API_Device_StartSpeedtestRequest()
            speedtest.durationS = 0
            speedtest.sendTelemetry = false
            request.startSpeedtest = speedtest
        case .wifiGetClientHistory:
            request.wifiGetClientHistory = SpaceX_API_Device_WifiGetClientHistoryRequest()
        case .wifiGuestInfo:
            request.wifiGuestInfo = SpaceX_API_Device_WifiGuestInfoRequest()
        }
        return request
    }
}

enum StarlinkMapper {
    static func mapDishStatus(_ status: [String: Any]) -> DishStatus {
        let info = status.object("deviceInfo") ?? [:]
        let obstruction = status.object("obstructionStats") ?? [:]
        let alignment = status.object("alignmentStats") ?? [:]
        let alerts = status.object("alerts")?.keys.sorted() ?? []

        return DishStatus(
            hardwareVersion: info.string("hardwareVersion") ?? "Unknown",
            softwareVersion: info.string("softwareVersion") ?? "Unknown",
            uptimeSeconds: status.object("deviceState")?.double("uptimeS"),
            disablementCode: status.string("disablementCode") ?? "UNKNOWN",
            alerts: alerts,
            downlinkMbps: (status.double("downlinkThroughputBps") ?? 0) / 1_000_000,
            uplinkMbps: (status.double("uplinkThroughputBps") ?? 0) / 1_000_000,
            popPingLatencyMs: status.double("popPingLatencyMs"),
            obstructionFraction: obstruction.double("fractionObstructed"),
            timeObstructed: obstruction.double("timeObstructed"),
            avgProlongedObstructionDurationS: obstruction.double("avgProlongedObstructionDurationS"),
            avgProlongedObstructionIntervalS: obstruction.double("avgProlongedObstructionIntervalS"),
            boresightAzimuthDeg: status.double("boresightAzimuthDeg") ?? alignment.double("boresightAzimuthDeg"),
            boresightElevationDeg: status.double("boresightElevationDeg") ?? alignment.double("boresightElevationDeg"),
            desiredBoresightAzimuthDeg: alignment.double("desiredBoresightAzimuthDeg"),
            desiredBoresightElevationDeg: alignment.double("desiredBoresightElevationDeg"),
            tiltAngleDeg: alignment.double("tiltAngleDeg"),
            attitudeEstimationState: alignment.string("attitudeEstimationState"),
            connectedRouterCount: status.array("connectedRouters")?.count ?? 0,
            trackedSatellite: mapTrackedSatellite(status)
        )
    }

    static func mapTrackedSatellite(_ status: [String: Any]) -> String? {
        let likelyKeys = [
            "trackedSatellite",
            "trackingSatellite",
            "currentSatellite",
            "currentSatelliteId",
            "satelliteId",
            "satellite",
            "activeSatelliteId",
            "activeSatellite",
            "connectedSatelliteId"
        ]

        for key in likelyKeys {
            if let value = status.string(key), !value.isEmpty {
                return normalizedSatelliteLabel(value)
            }
        }

        return recursiveSatelliteValue(in: status).map(normalizedSatelliteLabel)
    }

    static func mapHistorySummary(_ history: [String: Any]) -> HistorySummary {
        let dropRates = history.doubleArray("popPingDropRate")
        let latency = history.doubleArray("popPingLatencyMs")
        let downlink = history.doubleArray("downlinkThroughputBps").map { $0 / 1_000_000 }
        let uplink = history.doubleArray("uplinkThroughputBps").map { $0 / 1_000_000 }
        let power = history.doubleArray("powerIn")
        let events = mapEvents(history)

        let pingSuccessSamples = dropRates.map { max(0, min(1, 1 - $0)) }
        let pingSuccessPercent = pingSuccessSamples.isEmpty ? nil : pingSuccessSamples.average * 100

        return HistorySummary(
            pingSuccessPercent: pingSuccessPercent,
            medianLatencyMs: latency.median,
            latestLatencyMs: latency.last,
            averagePowerWatts: power.isEmpty ? nil : power.average,
            currentDownloadMbps: downlink.last,
            currentUploadMbps: uplink.last,
            latencySamples: latency,
            pingSuccessSamples: pingSuccessSamples,
            downloadSamplesMbps: downlink,
            uploadSamplesMbps: uplink,
            powerSamplesWatts: power,
            events: events
        )
    }

    static func mapEvents(_ history: [String: Any]) -> [StarlinkEvent] {
        let eventLogEvents = history.object("eventLog")?.array("events") ?? []
        let currentHistoryEvents = history.object("currentHistory")?.array("events") ?? []
        let rawEvents = eventLogEvents.isEmpty ? currentHistoryEvents : eventLogEvents

        return rawEvents.enumerated().compactMap { index, raw in
            guard let event = raw as? [String: Any] else {
                return nil
            }
            let id = [
                event.string("startTimestampNs"),
                event.string("durationNs"),
                event.string("reason"),
                "\(index)"
            ].compactMap { $0 }.joined(separator: "-")
            let durationSeconds = (event.double("durationNs") ?? 0) / 1_000_000_000
            let startedAt = event.double("startTimestampNs").map { Date(timeIntervalSince1970: $0 / 1_000_000_000) }

            return StarlinkEvent(
                id: id,
                startedAt: startedAt,
                durationSeconds: durationSeconds,
                reason: event.string("reason") ?? "EVENT_REASON_OUTAGE_UNKNOWN",
                severity: event.string("severity") ?? "EVENT_SEVERITY_UNKNOWN",
                source: "Dish"
            )
        }
        .sorted { lhs, rhs in
            (lhs.startedAt ?? .distantPast) > (rhs.startedAt ?? .distantPast)
        }
    }

    static func mapObstructionMap(_ obstruction: [String: Any]) -> StarBarObstructionMap {
        let rows = obstruction.int("numRows") ?? 0
        let cols = obstruction.int("numCols") ?? 0
        let snr = obstruction.doubleArray("snr")
        guard rows > 0, cols > 0, snr.count == rows * cols else {
            return .sample
        }

        let maxTheta = obstruction.double("maxThetaDeg") ?? 80
        let centerX = Double(cols - 1) / 2
        let centerY = Double(rows - 1) / 2
        let radius = Double(min(rows, cols) - 1) / 2

        var validCount = 0
        var mappedDiscCount = 0
        var obstructedCount = 0
        var cells: [StarBarObstructionCell] = []
        let stride = max(1, min(rows, cols) / 46)

        for row in 0..<rows {
            for col in 0..<cols {
                let value = snr[row * cols + col]
                let x = (Double(col) - centerX) / radius
                let y = (Double(row) - centerY) / radius
                let radialDistance = sqrt(x * x + y * y)
                guard radialDistance <= 1 else {
                    continue
                }

                mappedDiscCount += 1
                let isMapped = value >= 0
                if isMapped {
                    validCount += 1
                    if value <= 0.1 {
                        obstructedCount += 1
                    }
                }

                guard row.isMultiple(of: stride), col.isMultiple(of: stride) else {
                    continue
                }

                let azimuth = normalizedDegrees(atan2(x, -y) * 180 / .pi)
                let elevation = 90 - radialDistance * maxTheta
                let severity = isMapped ? max(0, min(1, 1 - value)) : -1
                cells.append(StarBarObstructionCell(
                    azimuth: azimuth,
                    elevation: elevation,
                    severity: severity,
                    mapX: x,
                    mapY: y
                ))
            }
        }

        let coveragePercent = mappedDiscCount == 0 ? 0 : Double(validCount) / Double(mappedDiscCount) * 100
        let obstructedPercent = validCount == 0 ? 0 : Double(obstructedCount) / Double(validCount) * 100
        let description = coveragePercent < 50
            ? "Still collecting enough sky samples for a reliable map."
            : "Map is usable and updates as Starlink collects sky samples."

        return StarBarObstructionMap(
            obstructedPercent: obstructedPercent,
            coveragePercent: coveragePercent,
            accuracyDescription: description,
            cells: cells
        )
    }

    private static func normalizedDegrees(_ degrees: Double) -> Double {
        let value = degrees.truncatingRemainder(dividingBy: 360)
        return value < 0 ? value + 360 : value
    }

    static func mapRouterStatus(_ status: [String: Any]) -> RouterStatus {
        let info = status.object("deviceInfo") ?? [:]
        let leases = (status.array("dhcpServers") ?? [])
            .compactMap { ($0 as? [String: Any])?.array("leases") }
            .flatMap { $0 }

        return RouterStatus(
            hardwareVersion: info.string("hardwareVersion") ?? "Unknown",
            softwareVersion: info.string("softwareVersion") ?? "Unknown",
            uptimeSeconds: status.object("deviceState")?.double("uptimeS"),
            pingLatencyMs: status.double("pingLatencyMs"),
            dishPingLatencyMs: status.double("dishPingLatencyMs"),
            popPingLatencyMs: status.double("popPingLatencyMs"),
            clientCount: status.array("clients")?.count ?? 0,
            activeLeaseCount: leases.compactMap { $0 as? [String: Any] }.filter { $0.bool("active") == true }.count,
            setupComplete: status.object("config")?.bool("setupComplete") ?? false,
            dishDisablementCode: status.string("dishDisablementCode") ?? "UNKNOWN"
        )
    }

    static func mapRouterClient(_ client: [String: Any]) -> RouterClient {
        let rx = client.object("rxStats") ?? [:]
        let tx = client.object("txStats") ?? [:]
        let fallbackID = client.string("deviceId")
            ?? client.string("clientId")
            ?? client.string("macAddress")
            ?? UUID().uuidString

        return RouterClient(
            id: fallbackID,
            name: client.string("name") ?? client.string("hostname") ?? "Unknown device",
            ipAddress: client.string("ipAddress"),
            macAddress: client.string("macAddress"),
            interface: client.string("iface") ?? "UNKNOWN",
            role: client.string("role") ?? "UNKNOWN",
            signalStrengthDbm: client.double("signalStrength"),
            snrDb: client.double("snr"),
            rxRateMbps: rx.double("rateMbps") ?? rx.double("rateMbpsLast15s"),
            txRateMbps: tx.double("rateMbps") ?? tx.double("rateMbpsLast15s"),
            channelWidthMhz: client.double("channelWidth") ?? rx.double("bandwidth") ?? tx.double("bandwidth"),
            active: client.bool("active") ?? false,
            dhcpLeaseActive: client.bool("dhcpLeaseActive") ?? false
        )
    }

    static func mapRouterConfig(_ config: [String: Any]) -> RouterConfig {
        let networks = (config.array("networks") ?? []).compactMap { $0 as? [String: Any] }
        let bsses = networks.flatMap { network in
            (network.array("basicServiceSets") ?? []).compactMap { $0 as? [String: Any] }
        }
        let ssids = Array(Set(bsses.compactMap { $0.string("ssid") })).sorted()
        let bands = Array(Set(bsses.compactMap { $0.string("band") })).sorted()
        let firstNetwork = networks.first ?? [:]
        let dhcpStart = firstNetwork.int("dhcpv4Start")
        let dhcpEnd = firstNetwork.int("dhcpv4End")

        return RouterConfig(
            setupComplete: config.bool("setupComplete") ?? false,
            ssids: ssids,
            bands: bands,
            ipv4: firstNetwork.string("ipv4"),
            domain: firstNetwork.string("domain"),
            dhcpRange: dhcpStart.flatMap { start in dhcpEnd.map { "\(start)-\($0)" } },
            leaseDurationSeconds: firstNetwork.double("dhcpv4LeaseDurationS")
        )
    }

    static func mapDeviceInfo(_ info: [String: Any]) -> StarlinkDeviceInfo {
        StarlinkDeviceInfo(
            id: info.string("id") ?? "Unknown",
            hardwareVersion: info.string("hardwareVersion") ?? "Unknown",
            softwareVersion: info.string("softwareVersion") ?? "Unknown",
            countryCode: info.string("countryCode"),
            bootCount: info.int("bootcount") ?? info.int("bootCount"),
            buildID: info.string("buildId"),
            hardwareIndex: info.string("hardwareIndex"),
            manufacturedVersion: info.string("manufacturedVersion"),
            dishCohoused: info.bool("dishCohoused")
        )
    }

    static func mapRouterNetworkInterface(_ interface: [String: Any]) -> RouterNetworkInterface {
        let ethernet = interface.object("ethernet") ?? [:]
        let wifi = interface.object("wifi") ?? [:]
        let bridge = interface.object("bridge") ?? [:]

        return RouterNetworkInterface(
            name: interface.string("name") ?? "unknown",
            up: interface.bool("up") ?? false,
            macAddress: interface.string("macAddress"),
            ipv4Addresses: interface.array("ipv4Addresses")?.compactMap { $0 as? String } ?? [],
            ipv6Addresses: interface.array("ipv6Addresses")?.compactMap { $0 as? String } ?? [],
            rxBytes: interface.object("rxStats")?.double("bytes"),
            txBytes: interface.object("txStats")?.double("bytes"),
            speedMbps: ethernet.double("speedMbps"),
            duplex: ethernet.string("duplex"),
            wifiChannel: wifi.int("channel"),
            bridgeMembers: bridge.array("memberNames")?.compactMap { $0 as? String } ?? []
        )
    }

    static func mapRouterRadioStats(_ radio: [String: Any]) -> RouterRadioStats {
        let rx = radio.object("rxStats") ?? [:]
        let tx = radio.object("txStats") ?? [:]
        let thermal = radio.object("thermalStatus") ?? [:]
        let antenna = radio.object("antennaStatus") ?? [:]
        let rssiValues = ["rssi1", "rssi2", "rssi3", "rssi4"].compactMap { key in
            antenna.double(key).flatMap { $0.isNaN ? nil : $0 }
        }

        return RouterRadioStats(
            band: radio.string("band") ?? "UNKNOWN",
            rxBytes: rx.double("bytes"),
            txBytes: tx.double("bytes"),
            rxPackets: rx.double("packets"),
            txPackets: tx.double("packets"),
            frameErrors: rx.double("frameErrors"),
            thermalTempC: thermal.double("temp2") ?? thermal.double("temp"),
            thermalDutyCycle: thermal.double("dutyCycle"),
            rssiValues: rssiValues
        )
    }

    static func mapRouterSpeedtestStatus(_ status: [String: Any]) -> RouterSpeedtestStatus {
        let downSamples = status.object("down")?.doubleArray("throughputsMbps") ?? []
        let upSamples = status.object("up")?.doubleArray("throughputsMbps") ?? []

        return RouterSpeedtestStatus(
            id: status.string("id"),
            state: status.string("state"),
            running: status.bool("running") ?? false,
            downloadMbps: status.double("downloadMbps") ?? status.object("down")?.double("mbps") ?? downSamples.max(),
            uploadMbps: status.double("uploadMbps") ?? status.object("up")?.double("mbps") ?? upSamples.max(),
            downloadSamplesMbps: downSamples,
            uploadSamplesMbps: upSamples,
            error: status.string("error")
        )
    }

    static func mapRouterClientHistory(_ history: [String: Any]) -> RouterClientHistory {
        RouterClientHistory(
            current: history.string("current"),
            txThroughputMbps: history.doubleArray("txThroughputMbps"),
            rxThroughputMbps: history.doubleArray("rxThroughputMbps"),
            pingDropRate: history.doubleArray("pingDropRate"),
            pingLatencyMs: history.doubleArray("pingLatencyMs")
        )
    }

    static func mapRouterGuestInfo(_ info: [String: Any]) -> RouterGuestInfo {
        RouterGuestInfo(
            isOnline: info.bool("isOnline") ?? false,
            isGuest: info.bool("isGuest"),
            routerHardwareVersion: info.string("routerHardwareVersion"),
            dishHardwareVersion: info.string("dishHardwareVersion")
        )
    }

    private static func recursiveSatelliteValue(in object: Any) -> String? {
        if let dictionary = object as? [String: Any] {
            for (key, value) in dictionary where key.localizedCaseInsensitiveContains("satellite") {
                if let string = value as? String, !string.isEmpty {
                    return string
                }
                if let number = value as? NSNumber {
                    return number.stringValue
                }
            }

            for value in dictionary.values {
                if let found = recursiveSatelliteValue(in: value) {
                    return found
                }
            }
        } else if let array = object as? [Any] {
            for value in array {
                if let found = recursiveSatelliteValue(in: value) {
                    return found
                }
            }
        }

        return nil
    }

    private static func normalizedSatelliteLabel(_ rawValue: String) -> String {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.localizedCaseInsensitiveContains("sat") else {
            return trimmed
        }
        return "SAT \(trimmed)"
    }
}

extension Dictionary where Key == String, Value == Any {
    func object(_ key: String) -> [String: Any]? {
        self[key] as? [String: Any]
    }

    func array(_ key: String) -> [Any]? {
        self[key] as? [Any]
    }

    func string(_ key: String) -> String? {
        if let value = self[key] as? String {
            return value
        }
        if let value = self[key] as? NSNumber {
            return value.stringValue
        }
        return nil
    }

    func double(_ key: String) -> Double? {
        if let value = self[key] as? Double {
            return value
        }
        if let value = self[key] as? Int {
            return Double(value)
        }
        if let value = self[key] as? NSNumber {
            return value.doubleValue
        }
        if let value = self[key] as? String {
            return Double(value)
        }
        return nil
    }

    func int(_ key: String) -> Int? {
        if let value = self[key] as? Int {
            return value
        }
        if let value = self[key] as? NSNumber {
            return value.intValue
        }
        if let value = self[key] as? String {
            return Int(value)
        }
        return nil
    }

    func bool(_ key: String) -> Bool? {
        if let value = self[key] as? Bool {
            return value
        }
        if let value = self[key] as? NSNumber {
            return value.boolValue
        }
        return nil
    }

    func doubleArray(_ key: String) -> [Double] {
        guard let values = array(key) else {
            return []
        }
        return values.compactMap { value in
            if let double = value as? Double {
                return double
            }
            if let int = value as? Int {
                return Double(int)
            }
            if let number = value as? NSNumber {
                return number.doubleValue
            }
            if let string = value as? String {
                return Double(string)
            }
            return nil
        }
    }
}

extension Array where Element == Double {
    var average: Double {
        guard !isEmpty else {
            return 0
        }
        return reduce(0, +) / Double(count)
    }

    var median: Double? {
        guard !isEmpty else {
            return nil
        }
        let sortedValues = sorted()
        let middle = sortedValues.count / 2
        if sortedValues.count.isMultiple(of: 2) {
            return (sortedValues[middle - 1] + sortedValues[middle]) / 2
        }
        return sortedValues[middle]
    }
}
