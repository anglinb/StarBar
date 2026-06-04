import CryptoKit
import Darwin
import Foundation
import Security
#if canImport(UIKit)
import UIKit
#endif

protocol StarBarLicenseServicing: Sendable {
    func activate(deviceID: String, licenseKey: String) async throws -> StarBarLicenseActivationResponse
    func transferActivation(deviceID: String, licenseKey: String) async throws -> StarBarLicenseActivationResponse
    func status(deviceID: String, licenseKey: String) async throws -> StarBarLicenseStatusResponse
    func manage(deviceID: String, licenseKey: String) async throws -> StarBarLicenseManageResponse
    func submitFeedback(
        name: String,
        email: String,
        message: String,
        licenseSnapshot: StarBarLicenseSnapshot,
        isDemoMode: Bool
    ) async throws -> StarBarFeedbackResponse
}

struct StarBarLicenseActivationResponse: Decodable, Equatable, Sendable {
    var object: String
    var status: String
    var licenseKey: String
    var deviceId: String
    var message: String
    var activatedAt: String
    var alreadyActivated: Bool
}

struct StarBarLicenseStatusResponse: Decodable, Equatable, Sendable {
    var object: String
    var status: String
    var licenseKey: String
    var deviceId: String
    var message: String
    var activatedAt: String?
    var lastCheckedAt: String?
    var subscription: StarBarSubscriptionInfo?
    var signature: StarBarLicenseStatusSignature
}

struct StarBarSubscriptionInfo: Codable, Equatable, Sendable {
    var status: String
    var planName: String
    var pricing: String
    var nextRenewalAt: String?
    var isLifetime: Bool
    var manageAvailable: Bool
}

struct StarBarLicenseStatusSignature: Decodable, Equatable, Sendable {
    var algorithm: String
    var keyId: String
    var signedAt: String
    var value: String
}

struct StarBarLicenseActionResult: Equatable, Sendable {
    var isSuccess: Bool
    var message: String
    var activationConflict: StarBarActivationConflict? = nil
}

struct StarBarActivationConflict: Equatable, Sendable {
    var otherDevice: StarBarActivationDeviceInfo?
}

struct StarBarActivationDeviceInfo: Decodable, Equatable, Sendable {
    var deviceId: String
    var deviceName: String?
    var deviceModel: String?
    var osVersion: String?
    var appVersion: String?
    var activatedAt: String
    var lastCheckedAt: String
}

struct StarBarLicenseManageResponse: Decodable, Equatable, Sendable {
    var object: String
    var url: String
}

struct StarBarLicenseManageResult: Equatable, Sendable {
    var isSuccess: Bool
    var message: String
    var url: URL?
}

struct StarBarFeedbackResponse: Decodable, Equatable, Sendable {
    var object: String
    var id: String
    var emailSent: Bool
    var createdAt: String
    var message: String
}

struct StarBarFeedbackResult: Equatable, Sendable {
    var isSuccess: Bool
    var message: String
}

enum StarBarLicenseAPIError: LocalizedError, Equatable, Sendable {
    case invalidResponse
    case invalidJSON
    case invalidSignature
    case server(statusCode: Int, title: String, detail: String)
    case activationLimitExceeded(detail: String, otherDevice: StarBarActivationDeviceInfo?)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            "The license server returned an invalid response."
        case .invalidJSON:
            "The license server returned data StarBar could not read."
        case .invalidSignature:
            "The license server returned a status response StarBar could not verify."
        case let .server(_, title, detail):
            detail.isEmpty ? title : detail
        case let .activationLimitExceeded(detail, _):
            detail
        }
    }
}

final class StarBarLicenseAPIClient: StarBarLicenseServicing, @unchecked Sendable {
    private struct DeviceRequest: Encodable {
        var DeviceID: String
        var LicenseKey: String
        var DeviceName: String
        var DeviceModel: String?
        var OSVersion: String
        var AppVersion: String
    }

    private struct FeedbackRequest: Encodable {
        var Name: String
        var Email: String
        var Message: String
        var LicenseKey: String?
        var DeviceID: String
        var DeviceName: String
        var DeviceModel: String?
        var OSVersion: String
        var AppVersion: String
        var IsDemoMode: Bool
        var Subscription: StarBarSubscriptionInfo?
    }

    private struct ProblemResponse: Decodable {
        var title: String?
        var detail: String?
        var otherDevice: StarBarActivationDeviceInfo?
    }

    private let baseURL: URL
    private let session: any StarlinkURLSession
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private static let licenseStatusSignatureAlgorithm = "ECDSA_P256_SHA256"
    private static let licenseStatusSignatureVersion = "starbar-license-status.v1"
    private static let licenseStatusSigningKeyID = "starbar-license-status-2026-06-03"
    private static let licenseStatusSigningPublicKeyX963Base64 = "BKTP+IyM7dwACdZxKiIP248VqUM4WeloZXTKTeC0+GwLYqLR1afG7UuekeCqQerp4+0bbGUU7pX5VvwAOXa9sWo="

    init(
        baseURL: URL = StarBarLicenseAPIClient.defaultBaseURL,
        session: any StarlinkURLSession = URLSession.shared
    ) {
        self.baseURL = baseURL
        self.session = session
    }

    func activate(deviceID: String, licenseKey: String) async throws -> StarBarLicenseActivationResponse {
        try await post("activate", payload: Self.deviceRequest(deviceID: deviceID, licenseKey: licenseKey))
    }

    func transferActivation(deviceID: String, licenseKey: String) async throws -> StarBarLicenseActivationResponse {
        try await post("transfer-activation", payload: Self.deviceRequest(deviceID: deviceID, licenseKey: licenseKey))
    }

    func status(deviceID: String, licenseKey: String) async throws -> StarBarLicenseStatusResponse {
        let response: StarBarLicenseStatusResponse = try await post(
            "status",
            payload: Self.deviceRequest(deviceID: deviceID, licenseKey: licenseKey)
        )

        guard Self.isValidSignature(for: response) else {
            throw StarBarLicenseAPIError.invalidSignature
        }

        return response
    }

    func manage(deviceID: String, licenseKey: String) async throws -> StarBarLicenseManageResponse {
        try await post("manage", payload: Self.deviceRequest(deviceID: deviceID, licenseKey: licenseKey))
    }

    func submitFeedback(
        name: String,
        email: String,
        message: String,
        licenseSnapshot: StarBarLicenseSnapshot,
        isDemoMode: Bool
    ) async throws -> StarBarFeedbackResponse {
        try await post(
            "feedback",
            payload: FeedbackRequest(
                Name: name,
                Email: email,
                Message: message,
                LicenseKey: licenseSnapshot.licenseKey,
                DeviceID: licenseSnapshot.deviceID,
                DeviceName: Self.currentDeviceName,
                DeviceModel: Self.currentDeviceModel,
                OSVersion: Self.currentOSVersion,
                AppVersion: Self.currentAppVersion,
                IsDemoMode: isDemoMode,
                Subscription: licenseSnapshot.subscription
            )
        )
    }

    private func post<Response: Decodable, Payload: Encodable>(_ path: String, payload: Payload) async throws -> Response {
        let url = baseURL.appendingPathComponent(path)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try encoder.encode(payload)

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw StarBarLicenseAPIError.invalidResponse
        }

        guard (200..<300).contains(httpResponse.statusCode) else {
            let problem = try? decoder.decode(ProblemResponse.self, from: data)
            if httpResponse.statusCode == 409, problem?.otherDevice != nil || problem?.title == "License already activated" {
                throw StarBarLicenseAPIError.activationLimitExceeded(
                    detail: problem?.detail ?? "This license is already being used on another Mac.",
                    otherDevice: problem?.otherDevice
                )
            }

            throw StarBarLicenseAPIError.server(
                statusCode: httpResponse.statusCode,
                title: problem?.title ?? "License check failed",
                detail: problem?.detail ?? "The license server returned status \(httpResponse.statusCode)."
            )
        }

        do {
            return try decoder.decode(Response.self, from: data)
        } catch {
            throw StarBarLicenseAPIError.invalidJSON
        }
    }

    private static func deviceRequest(deviceID: String, licenseKey: String) -> DeviceRequest {
        DeviceRequest(
            DeviceID: deviceID,
            LicenseKey: licenseKey,
            DeviceName: currentDeviceName,
            DeviceModel: currentDeviceModel,
            OSVersion: currentOSVersion,
            AppVersion: currentAppVersion
        )
    }

    private static var currentDeviceName: String {
        #if canImport(UIKit)
        UIDevice.current.name
        #else
        Host.current().localizedName ?? ProcessInfo.processInfo.hostName
        #endif
    }

    private static var currentOSVersion: String {
        #if canImport(UIKit)
        "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)"
        #else
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return "macOS \(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
        #endif
    }

    private static var currentAppVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String

        switch (version, build) {
        case let (version?, build?) where version.isEmpty == false && build.isEmpty == false:
            return "\(version) (\(build))"
        case let (version?, _) where version.isEmpty == false:
            return version
        case let (_, build?) where build.isEmpty == false:
            return build
        default:
            return "Unknown"
        }
    }

    private static var currentDeviceModel: String? {
        #if canImport(UIKit)
        let modelKey = "hw.machine"
        #else
        let modelKey = "hw.model"
        #endif
        var size = 0
        guard sysctlbyname(modelKey, nil, &size, nil, 0) == 0, size > 0 else {
            return nil
        }

        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(modelKey, &buffer, &size, nil, 0) == 0 else {
            return nil
        }

        let bytes = buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
        guard let model = String(bytes: bytes, encoding: .utf8) else {
            return nil
        }

        return model.isEmpty ? nil : model
    }

    static var defaultBaseURL: URL {
        if let value = ProcessInfo.processInfo.environment["STARBAR_LICENSE_API_BASE_URL"],
           let url = URL(string: value) {
            return url
        }

        return URL(string: "https://license.starbar.app/v1")!
    }

    private static func isValidSignature(for response: StarBarLicenseStatusResponse) -> Bool {
        guard response.signature.algorithm == licenseStatusSignatureAlgorithm,
              response.signature.keyId == licenseStatusSigningKeyID,
              let publicKeyData = Data(base64Encoded: licenseStatusSigningPublicKeyX963Base64),
              let signatureData = Data(base64URLEncoded: response.signature.value),
              let publicKey = try? P256.Signing.PublicKey(x963Representation: publicKeyData),
              let signature = try? P256.Signing.ECDSASignature(rawRepresentation: signatureData) else {
            return false
        }

        let payload = licenseStatusSigningPayload(for: response)
        return publicKey.isValidSignature(signature, for: Data(payload.utf8))
    }

    private static func licenseStatusSigningPayload(for response: StarBarLicenseStatusResponse) -> String {
        var fields = [
            licenseStatusSignatureVersion,
            signingField("keyId", response.signature.keyId),
            signingField("signedAt", response.signature.signedAt),
            signingField("object", response.object),
            signingField("status", response.status),
            signingField("licenseKey", response.licenseKey),
            signingField("deviceId", response.deviceId),
            signingField("message", response.message),
            signingField("activatedAt", response.activatedAt ?? ""),
            signingField("lastCheckedAt", response.lastCheckedAt ?? ""),
        ]

        if let subscription = response.subscription {
            fields.append(contentsOf: [
                signingField("subscriptionStatus", subscription.status),
                signingField("subscriptionPlanName", subscription.planName),
                signingField("subscriptionPricing", subscription.pricing),
                signingField("subscriptionNextRenewalAt", subscription.nextRenewalAt ?? ""),
                signingField("subscriptionIsLifetime", String(subscription.isLifetime)),
                signingField("subscriptionManageAvailable", String(subscription.manageAvailable))
            ])
        }

        return fields.joined(separator: "\n")
    }

    private static func signingField(_ name: String, _ value: String) -> String {
        "\(name):\(value.utf8.count):\(value)"
    }
}

struct StarBarLicenseSnapshot: Equatable, Sendable {
    var licenseKey: String?
    var deviceID: String
    var isActive: Bool
    var isChecking: Bool
    var message: String?
    var lastCheckedAt: Date?
    var subscription: StarBarSubscriptionInfo?
}

@MainActor
final class StarBarLicenseController: ObservableObject {
    static let checkInterval: TimeInterval = 12 * 60 * 60

    private static let licenseRecordKey = "com.brian.starbar.license.record.v1"
    private static let deviceIDKey = "com.brian.starbar.license.deviceID.v1"

    @Published private(set) var snapshot: StarBarLicenseSnapshot

    private let client: any StarBarLicenseServicing
    private let userDefaults: UserDefaults
    private let licenseStore: any StarBarLicenseRecordStoring
    private let now: @MainActor () -> Date
    private let setDemoMode: @MainActor (Bool) -> Void
    private var validationTask: Task<Void, Never>?

    init(
        client: any StarBarLicenseServicing = StarBarLicenseAPIClient(),
        userDefaults: UserDefaults = .standard,
        licenseStore: any StarBarLicenseRecordStoring = StarBarKeychainLicenseRecordStore(),
        now: @escaping @MainActor () -> Date = Date.init,
        setDemoMode: @escaping @MainActor (Bool) -> Void = { StarBarAppSettings.isDemoModeEnabled = $0 }
    ) {
        self.client = client
        self.userDefaults = userDefaults
        self.licenseStore = licenseStore
        self.now = now
        self.setDemoMode = setDemoMode

        let storedRecord = Self.loadStoredRecord(userDefaults: userDefaults, licenseStore: licenseStore)
        let deviceID = storedRecord?.deviceID ?? Self.loadDeviceID(from: userDefaults)
        if let record = storedRecord, record.deviceID == deviceID {
            Self.saveDeviceID(deviceID, to: userDefaults)
            self.snapshot = StarBarLicenseSnapshot(record: record, isChecking: false)
        } else {
            self.snapshot = StarBarLicenseSnapshot(
                licenseKey: nil,
                deviceID: deviceID,
                isActive: false,
                isChecking: false,
                message: nil,
                lastCheckedAt: nil,
                subscription: nil
            )
        }
    }

    deinit {
        validationTask?.cancel()
    }

    func start() {
        applyAccessModeForCurrentSnapshot()

        validationTask?.cancel()
        validationTask = Task { [weak self] in
            await self?.validateStoredLicenseIfDue()

            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(Int(Self.checkInterval)))
                } catch {
                    return
                }

                await self?.validateStoredLicenseIfDue(force: true)
            }
        }
    }

    func activate(licenseKey rawLicenseKey: String) async -> StarBarLicenseActionResult {
        let licenseKey = Self.normalizedLicenseKey(rawLicenseKey)
        guard licenseKey.isEmpty == false else {
            return StarBarLicenseActionResult(
                isSuccess: false,
                message: "Enter the license key from your StarBar purchase email."
            )
        }

        snapshot.isChecking = true
        snapshot.message = "Checking license..."

        do {
            let response = try await client.activate(deviceID: snapshot.deviceID, licenseKey: licenseKey)
            let checkedAt = now()
            let record = StarBarLicenseRecord(
                licenseKey: response.licenseKey,
                deviceID: response.deviceId,
                isActive: true,
                message: response.message,
                activatedAt: Self.date(from: response.activatedAt) ?? checkedAt,
                lastCheckedAt: checkedAt,
                subscription: nil
            )
            save(record)
            snapshot = StarBarLicenseSnapshot(record: record, isChecking: false)
            setDemoMode(false)
            return StarBarLicenseActionResult(isSuccess: true, message: response.message)
        } catch {
            let message = Self.message(for: error)
            let activationConflict = Self.activationConflict(for: error)
            snapshot = StarBarLicenseSnapshot(
                licenseKey: licenseKey,
                deviceID: snapshot.deviceID,
                isActive: false,
                isChecking: false,
                message: message,
                lastCheckedAt: snapshot.lastCheckedAt,
                subscription: snapshot.subscription
            )
            setDemoMode(true)
            return StarBarLicenseActionResult(
                isSuccess: false,
                message: message,
                activationConflict: activationConflict
            )
        }
    }

    func transferActivation(licenseKey rawLicenseKey: String) async -> StarBarLicenseActionResult {
        let licenseKey = Self.normalizedLicenseKey(rawLicenseKey)
        guard licenseKey.isEmpty == false else {
            return StarBarLicenseActionResult(
                isSuccess: false,
                message: "Enter the license key from your StarBar purchase email."
            )
        }

        snapshot.isChecking = true
        snapshot.message = "Moving license..."

        do {
            let response = try await client.transferActivation(deviceID: snapshot.deviceID, licenseKey: licenseKey)
            let checkedAt = now()
            let record = StarBarLicenseRecord(
                licenseKey: response.licenseKey,
                deviceID: response.deviceId,
                isActive: true,
                message: response.message,
                activatedAt: Self.date(from: response.activatedAt) ?? checkedAt,
                lastCheckedAt: checkedAt,
                subscription: nil
            )
            save(record)
            snapshot = StarBarLicenseSnapshot(record: record, isChecking: false)
            setDemoMode(false)
            return StarBarLicenseActionResult(isSuccess: true, message: response.message)
        } catch {
            let message = Self.message(for: error)
            snapshot = StarBarLicenseSnapshot(
                licenseKey: licenseKey,
                deviceID: snapshot.deviceID,
                isActive: false,
                isChecking: false,
                message: message,
                lastCheckedAt: snapshot.lastCheckedAt,
                subscription: snapshot.subscription
            )
            setDemoMode(true)
            return StarBarLicenseActionResult(isSuccess: false, message: message)
        }
    }

    func createManageSubscriptionURL() async -> StarBarLicenseManageResult {
        guard let licenseKey = snapshot.licenseKey, licenseKey.isEmpty == false else {
            return StarBarLicenseManageResult(
                isSuccess: false,
                message: "Enter a StarBar license key before managing your subscription.",
                url: nil
            )
        }

        snapshot.isChecking = true
        snapshot.message = "Opening subscription..."

        do {
            let response = try await client.manage(deviceID: snapshot.deviceID, licenseKey: licenseKey)
            guard let url = URL(string: response.url) else {
                let message = "Stripe returned a manage link StarBar could not open."
                snapshot.isChecking = false
                snapshot.message = message
                return StarBarLicenseManageResult(isSuccess: false, message: message, url: nil)
            }

            snapshot.isChecking = false
            snapshot.message = "Opening subscription management..."
            return StarBarLicenseManageResult(
                isSuccess: true,
                message: "Opening subscription management...",
                url: url
            )
        } catch {
            let message = Self.message(for: error)
            snapshot.isChecking = false
            snapshot.message = message
            return StarBarLicenseManageResult(isSuccess: false, message: message, url: nil)
        }
    }

    func submitFeedback(name: String, email: String, message: String) async -> StarBarFeedbackResult {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedMessage = message.trimmingCharacters(in: .whitespacesAndNewlines)

        guard trimmedName.isEmpty == false else {
            return StarBarFeedbackResult(isSuccess: false, message: "Enter your name.")
        }
        guard trimmedEmail.contains("@"), trimmedEmail.contains(".") else {
            return StarBarFeedbackResult(isSuccess: false, message: "Enter a valid email address.")
        }
        guard trimmedMessage.isEmpty == false else {
            return StarBarFeedbackResult(isSuccess: false, message: "Enter a message.")
        }

        do {
            let response = try await client.submitFeedback(
                name: trimmedName,
                email: trimmedEmail,
                message: trimmedMessage,
                licenseSnapshot: snapshot,
                isDemoMode: StarBarAppSettings.isDemoModeEnabled
            )
            return StarBarFeedbackResult(isSuccess: true, message: response.message)
        } catch {
            return StarBarFeedbackResult(isSuccess: false, message: Self.message(for: error))
        }
    }

    func unlinkLicense() {
        _ = licenseStore.deleteRecord()
        userDefaults.removeObject(forKey: Self.licenseRecordKey)
        snapshot = StarBarLicenseSnapshot(
            licenseKey: nil,
            deviceID: snapshot.deviceID,
            isActive: false,
            isChecking: false,
            message: "License unlinked. StarBar is back in demo mode.",
            lastCheckedAt: nil,
            subscription: nil
        )
        setDemoMode(true)
    }

    func validateStoredLicenseIfDue(force: Bool = false) async {
        guard let record = Self.loadStoredRecord(userDefaults: userDefaults, licenseStore: licenseStore) else {
            snapshot = StarBarLicenseSnapshot(
                licenseKey: nil,
                deviceID: snapshot.deviceID,
                isActive: false,
                isChecking: false,
                message: nil,
                lastCheckedAt: nil,
                subscription: nil
            )
            setDemoMode(true)
            return
        }

        snapshot = StarBarLicenseSnapshot(record: record, isChecking: false)

        guard force || record.shouldCheck(now: now(), interval: Self.checkInterval) else {
            applyAccessModeForCurrentSnapshot()
            return
        }

        snapshot.isChecking = true
        snapshot.message = "Checking license..."

        do {
            let response = try await client.status(deviceID: record.deviceID, licenseKey: record.licenseKey)
            let checkedAt = now()
            let updatedRecord = StarBarLicenseRecord(
                licenseKey: response.licenseKey,
                deviceID: response.deviceId,
                isActive: response.status == "active",
                message: response.message,
                activatedAt: Self.date(from: response.activatedAt) ?? record.activatedAt,
                lastCheckedAt: checkedAt,
                subscription: response.subscription
            )
            save(updatedRecord)
            snapshot = StarBarLicenseSnapshot(record: updatedRecord, isChecking: false)
            setDemoMode(updatedRecord.isActive == false)
        } catch {
            let message = Self.message(for: error)
            snapshot = StarBarLicenseSnapshot(
                licenseKey: record.licenseKey,
                deviceID: record.deviceID,
                isActive: record.isActive,
                isChecking: false,
                message: message,
                lastCheckedAt: record.lastCheckedAt,
                subscription: record.subscription
            )

            if isDefinitiveLicenseFailure(error) {
                var invalidRecord = record
                invalidRecord.isActive = false
                invalidRecord.message = message
                save(invalidRecord)
                snapshot.isActive = false
                setDemoMode(true)
            } else {
                setDemoMode(record.isActive == false)
            }
        }
    }

    private func applyAccessModeForCurrentSnapshot() {
        setDemoMode(snapshot.isActive == false)
    }

    private func save(_ record: StarBarLicenseRecord) {
        guard let data = try? JSONEncoder().encode(record) else {
            return
        }

        if licenseStore.saveRecord(record) {
            userDefaults.removeObject(forKey: Self.licenseRecordKey)
        } else {
            userDefaults.set(data, forKey: Self.licenseRecordKey)
        }
        Self.saveDeviceID(record.deviceID, to: userDefaults)
    }

    private func isDefinitiveLicenseFailure(_ error: Error) -> Bool {
        guard let apiError = error as? StarBarLicenseAPIError else {
            return false
        }

        switch apiError {
        case .invalidSignature:
            return true
        case let .server(statusCode, _, _):
            return [403, 404, 409].contains(statusCode)
        case .activationLimitExceeded:
            return false
        case .invalidResponse, .invalidJSON:
            return false
        }
    }

    private static func loadRecord(from userDefaults: UserDefaults) -> StarBarLicenseRecord? {
        guard let data = userDefaults.data(forKey: licenseRecordKey) else {
            return nil
        }

        return try? JSONDecoder().decode(StarBarLicenseRecord.self, from: data)
    }

    private static func loadStoredRecord(
        userDefaults: UserDefaults,
        licenseStore: any StarBarLicenseRecordStoring
    ) -> StarBarLicenseRecord? {
        if let record = licenseStore.loadRecord() {
            return record
        }

        guard let record = loadRecord(from: userDefaults) else {
            return nil
        }

        if licenseStore.saveRecord(record) {
            userDefaults.removeObject(forKey: licenseRecordKey)
        }

        return record
    }

    private static func loadDeviceID(from userDefaults: UserDefaults) -> String {
        if let override = ProcessInfo.processInfo.environment["STARBAR_LICENSE_DEVICE_ID"],
           override.isEmpty == false {
            return override
        }

        if let stored = userDefaults.string(forKey: deviceIDKey), stored.isEmpty == false {
            return stored
        }

        let deviceID = UUID().uuidString
        saveDeviceID(deviceID, to: userDefaults)
        return deviceID
    }

    private static func saveDeviceID(_ deviceID: String, to userDefaults: UserDefaults) {
        userDefaults.set(deviceID, forKey: deviceIDKey)
    }

    static func normalizedLicenseKey(_ licenseKey: String) -> String {
        licenseKey
            .uppercased()
            .split(whereSeparator: { $0.isWhitespace || $0.isNewline })
            .joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func message(for error: Error) -> String {
        if let localizedDescription = (error as? LocalizedError)?.errorDescription,
           localizedDescription.isEmpty == false {
            return localizedDescription
        }

        return error.localizedDescription
    }

    private static func activationConflict(for error: Error) -> StarBarActivationConflict? {
        guard let apiError = error as? StarBarLicenseAPIError else {
            return nil
        }

        if case let .activationLimitExceeded(_, otherDevice) = apiError {
            return StarBarActivationConflict(otherDevice: otherDevice)
        }

        return nil
    }

    private static func date(from string: String?) -> Date? {
        guard let string else {
            return nil
        }

        if let date = iso8601FormatterWithFractionalSeconds.date(from: string) {
            return date
        }

        return iso8601Formatter.date(from: string)
    }

    private static let iso8601FormatterWithFractionalSeconds: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let iso8601Formatter = ISO8601DateFormatter()
}

protocol StarBarLicenseRecordStoring {
    func loadRecord() -> StarBarLicenseRecord?
    func saveRecord(_ record: StarBarLicenseRecord) -> Bool
    func deleteRecord() -> Bool
}

private final class StarBarKeychainLicenseRecordStore: StarBarLicenseRecordStoring {
    private static let service = "com.brian.starbar.license"
    private static let account = "license-record-v1"

    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    func loadRecord() -> StarBarLicenseRecord? {
        var query = Self.baseQuery
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        query[kSecReturnData as String] = true

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else {
            return nil
        }

        return try? decoder.decode(StarBarLicenseRecord.self, from: data)
    }

    func saveRecord(_ record: StarBarLicenseRecord) -> Bool {
        guard let data = try? encoder.encode(record) else {
            return false
        }

        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]

        let updateStatus = SecItemUpdate(Self.baseQuery as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess {
            return true
        }

        guard updateStatus == errSecItemNotFound else {
            return false
        }

        var addQuery = Self.baseQuery
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(addQuery as CFDictionary, nil) == errSecSuccess
    }

    func deleteRecord() -> Bool {
        let status = SecItemDelete(Self.baseQuery as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    private static var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }
}

struct StarBarLicenseRecord: Codable, Equatable, Sendable {
    var licenseKey: String
    var deviceID: String
    var isActive: Bool
    var message: String?
    var activatedAt: Date?
    var lastCheckedAt: Date?
    var subscription: StarBarSubscriptionInfo?

    func shouldCheck(now: Date, interval: TimeInterval) -> Bool {
        guard let lastCheckedAt else {
            return true
        }

        return now.timeIntervalSince(lastCheckedAt) >= interval
    }
}

private extension StarBarLicenseSnapshot {
    init(record: StarBarLicenseRecord, isChecking: Bool) {
        self.init(
            licenseKey: record.licenseKey,
            deviceID: record.deviceID,
            isActive: record.isActive,
            isChecking: isChecking,
            message: record.message,
            lastCheckedAt: record.lastCheckedAt,
            subscription: record.subscription
        )
    }
}

private extension Data {
    init?(base64URLEncoded string: String) {
        var base64 = string
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")

        let remainder = base64.count % 4
        if remainder > 0 {
            base64.append(String(repeating: "=", count: 4 - remainder))
        }

        self.init(base64Encoded: base64)
    }
}
