import Foundation
import SwiftProtobuf
import XCTest
@testable import StarBar

final class StarlinkNativeTransportTests: XCTestCase {
    func testDishStatusMatchesDockerGrpcurlFixtureThroughNativeTransport() async throws {
        let root = try fixtureRoot("dish_get_status")
        let statusObject = try XCTUnwrap(root.object("dishGetStatus"))
        let responseFrame = try grpcWebFrame(response: response(dishStatus: statusObject))
        let session = MockStarlinkURLSession(responseFrame: responseFrame)
        let client = StarlinkAPIClient(session: session)

        let native = try await client.fetchDishStatus()
        let expected = StarlinkMapper.mapDishStatus(statusObject)

        XCTAssertEqual(native.hardwareVersion, expected.hardwareVersion)
        XCTAssertEqual(native.softwareVersion, expected.softwareVersion)
        XCTAssertEqual(native.disablementCode, expected.disablementCode)
        XCTAssertEqual(native.downlinkMbps, expected.downlinkMbps, accuracy: 0.001)
        XCTAssertEqual(native.uplinkMbps, expected.uplinkMbps, accuracy: 0.001)
        XCTAssertEqual(native.popPingLatencyMs ?? -1, expected.popPingLatencyMs ?? -1, accuracy: 0.001)
        XCTAssertEqual(session.lastRequestURL?.absoluteString, "http://192.168.100.1:9201/SpaceX.API.Device.Device/Handle")
        XCTAssertFalse(session.lastRequestBodyString.contains("get_status"))
        XCTAssertEqual(session.lastRequestBody.first, 0)
    }

    func testRouterStatusMatchesDockerGrpcurlFixtureThroughNativeTransport() async throws {
        let root = try fixtureRoot("router_get_status")
        let statusObject = try XCTUnwrap(root.object("wifiGetStatus"))
        let responseFrame = try grpcWebFrame(response: response(routerStatus: statusObject))
        let session = MockStarlinkURLSession(responseFrame: responseFrame)
        let client = StarlinkAPIClient(session: session)

        let native = try await client.fetchRouterStatus()
        let expected = StarlinkMapper.mapRouterStatus(statusObject)

        XCTAssertEqual(native.hardwareVersion, expected.hardwareVersion)
        XCTAssertEqual(native.softwareVersion, expected.softwareVersion)
        XCTAssertEqual(native.clientCount, expected.clientCount)
        XCTAssertEqual(native.activeLeaseCount, expected.activeLeaseCount)
        XCTAssertEqual(native.popPingLatencyMs ?? -1, expected.popPingLatencyMs ?? -1, accuracy: 0.001)
        XCTAssertEqual(session.lastRequestURL?.absoluteString, "http://192.168.1.1:9001/SpaceX.API.Device.Device/Handle")
        XCTAssertFalse(session.lastRequestBodyString.contains("get_status"))
        XCTAssertEqual(session.lastRequestBody.first, 0)
    }

    func testHistoryFixtureSurvivesProtobufJSONRoundTrip() throws {
        let root = try fixtureRoot("dish_get_history")
        let historyObject = try XCTUnwrap(root.object("dishGetHistory"))
        let history = try protobufMessage(SpaceX_API_Device_DishGetHistoryResponse.self, jsonObject: historyObject)
        let nativeObject = try jsonObject(history)

        let expected = StarlinkMapper.mapHistorySummary(historyObject)
        let native = StarlinkMapper.mapHistorySummary(nativeObject)

        XCTAssertEqual(native.latencySamples.count, expected.latencySamples.count)
        XCTAssertEqual(native.pingSuccessSamples.count, expected.pingSuccessSamples.count)
        XCTAssertEqual(native.downloadSamplesMbps.count, expected.downloadSamplesMbps.count)
        XCTAssertEqual(native.uploadSamplesMbps.count, expected.uploadSamplesMbps.count)
        XCTAssertEqual(native.events.count, expected.events.count)
        XCTAssertEqual(native.latestLatencyMs ?? -1, expected.latestLatencyMs ?? -1, accuracy: 0.001)
        XCTAssertEqual(native.currentDownloadMbps ?? -1, expected.currentDownloadMbps ?? -1, accuracy: 0.001)
    }

    private func response(dishStatus object: [String: Any]) throws -> SpaceX_API_Device_Response {
        var response = SpaceX_API_Device_Response()
        response.dishGetStatus = try protobufMessage(SpaceX_API_Device_DishGetStatusResponse.self, jsonObject: object)
        return response
    }

    private func response(routerStatus object: [String: Any]) throws -> SpaceX_API_Device_Response {
        var response = SpaceX_API_Device_Response()
        response.wifiGetStatus = try protobufMessage(SpaceX_API_Device_WifiGetStatusResponse.self, jsonObject: object)
        return response
    }

    private func grpcWebFrame(response: SpaceX_API_Device_Response) throws -> Data {
        var dataFrame = Data([0])
        let message = try response.serializedData()
        var length = UInt32(message.count).bigEndian
        withUnsafeBytes(of: &length) { bytes in
            dataFrame.append(contentsOf: bytes)
        }
        dataFrame.append(message)

        let trailer = Data("grpc-status: 0\r\n".utf8)
        var trailerFrame = Data([0x80])
        var trailerLength = UInt32(trailer.count).bigEndian
        withUnsafeBytes(of: &trailerLength) { bytes in
            trailerFrame.append(contentsOf: bytes)
        }
        trailerFrame.append(trailer)
        return dataFrame + trailerFrame
    }

    private func protobufMessage<Message: SwiftProtobuf.Message>(_ type: Message.Type, jsonObject: [String: Any]) throws -> Message {
        let data = try JSONSerialization.data(withJSONObject: jsonObject)
        return try Message(jsonUTF8Data: data)
    }

    private func jsonObject<Message: SwiftProtobuf.Message>(_ message: Message) throws -> [String: Any] {
        let data = try message.jsonUTF8Data()
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func fixtureRoot(_ name: String) throws -> [String: Any] {
        let file = URL(fileURLWithPath: #filePath)
        let path = file
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/StarlinkGrpcurl/\(name).json")
        let data = try Data(contentsOf: path)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }
}

private final class MockStarlinkURLSession: StarlinkURLSession {
    private let responseFrame: Data
    private(set) var lastRequestURL: URL?
    private(set) var lastRequestBody = Data()

    var lastRequestBodyString: String {
        String(data: lastRequestBody, encoding: .utf8) ?? ""
    }

    init(responseFrame: Data) {
        self.responseFrame = responseFrame
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        lastRequestURL = request.url
        lastRequestBody = request.httpBody ?? Data()
        let response = HTTPURLResponse(
            url: try XCTUnwrap(request.url),
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/grpc-web+proto"]
        )!
        return (responseFrame, response)
    }
}
