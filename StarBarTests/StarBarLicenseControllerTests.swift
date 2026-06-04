import XCTest
@testable import StarBar

@MainActor
final class StarBarLicenseControllerTests: XCTestCase {
    func testActivationUnlocksStarBarAndCachesTwelveHourChecks() async throws {
        let suiteName = "StarBarLicenseControllerTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        userDefaults.removePersistentDomain(forName: suiteName)

        let activatedAt = Date(timeIntervalSince1970: 1_800_000_000)
        var now = activatedAt
        var demoModeChanges: [Bool] = []
        let client = StubLicenseClient()
        let licenseStore = InMemoryLicenseRecordStore()
        let controller = StarBarLicenseController(
            client: client,
            userDefaults: userDefaults,
            licenseStore: licenseStore,
            now: { now },
            setDemoMode: { demoModeChanges.append($0) }
        )

        let activation = await controller.activate(licenseKey: "starbar-test-0001")

        XCTAssertTrue(activation.isSuccess)
        XCTAssertTrue(controller.snapshot.isActive)
        XCTAssertEqual(controller.snapshot.licenseKey, "STARBAR-TEST-0001")
        XCTAssertEqual(demoModeChanges.last, false)

        now = activatedAt.addingTimeInterval(StarBarLicenseController.checkInterval - 60)
        await controller.validateStoredLicenseIfDue()
        let statusCallCountBeforeDue = await client.statusCallCount()
        XCTAssertEqual(statusCallCountBeforeDue, 0)
        XCTAssertEqual(demoModeChanges.last, false)

        now = activatedAt.addingTimeInterval(StarBarLicenseController.checkInterval)
        await controller.validateStoredLicenseIfDue()
        let statusCallCountAfterDue = await client.statusCallCount()
        XCTAssertEqual(statusCallCountAfterDue, 1)
        XCTAssertTrue(controller.snapshot.isActive)
        XCTAssertEqual(demoModeChanges.last, false)
    }

    func testScheduledCancellationKeepsStarBarUnlocked() async throws {
        let suiteName = "StarBarLicenseControllerTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        userDefaults.removePersistentDomain(forName: suiteName)

        var demoModeChanges: [Bool] = []
        let client = StubLicenseClient(
            statusResponse: StubLicenseClient.makeStatusResponse(
                status: "active",
                message: "This license is active on this device.",
                subscription: StarBarSubscriptionInfo(
                    status: "scheduledCancellation",
                    planName: "StarBar Annual",
                    pricing: "$19.00/year",
                    nextRenewalAt: "2028-01-15T08:00:00.000Z",
                    isLifetime: false,
                    manageAvailable: true
                )
            )
        )
        let licenseStore = InMemoryLicenseRecordStore()
        let controller = StarBarLicenseController(
            client: client,
            userDefaults: userDefaults,
            licenseStore: licenseStore,
            now: { Date(timeIntervalSince1970: 1_800_000_000) },
            setDemoMode: { demoModeChanges.append($0) }
        )

        _ = await controller.activate(licenseKey: "starbar-test-0001")
        await controller.validateStoredLicenseIfDue(force: true)

        XCTAssertTrue(controller.snapshot.isActive)
        XCTAssertEqual(controller.snapshot.subscription?.status, "scheduledCancellation")
        XCTAssertEqual(demoModeChanges.last, false)
    }

    func testExpiredStatusLocksStarBarAndEnablesDemoMode() async throws {
        let suiteName = "StarBarLicenseControllerTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        userDefaults.removePersistentDomain(forName: suiteName)

        var demoModeChanges: [Bool] = []
        let client = StubLicenseClient(
            statusResponse: StubLicenseClient.makeStatusResponse(
                status: "expired",
                message: "This subscription has expired.",
                subscription: StarBarSubscriptionInfo(
                    status: "expired",
                    planName: "StarBar Annual",
                    pricing: "$19.00/year",
                    nextRenewalAt: "2027-01-15T08:00:00.000Z",
                    isLifetime: false,
                    manageAvailable: true
                )
            )
        )
        let licenseStore = InMemoryLicenseRecordStore()
        let controller = StarBarLicenseController(
            client: client,
            userDefaults: userDefaults,
            licenseStore: licenseStore,
            now: { Date(timeIntervalSince1970: 1_800_000_000) },
            setDemoMode: { demoModeChanges.append($0) }
        )

        _ = await controller.activate(licenseKey: "starbar-test-0001")
        await controller.validateStoredLicenseIfDue(force: true)

        XCTAssertFalse(controller.snapshot.isActive)
        XCTAssertEqual(controller.snapshot.subscription?.status, "expired")
        XCTAssertEqual(demoModeChanges.last, true)
    }

    func testActivationConflictCanTransferLicenseToThisMac() async throws {
        let suiteName = "StarBarLicenseControllerTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        userDefaults.removePersistentDomain(forName: suiteName)

        let otherDevice = StarBarActivationDeviceInfo(
            deviceId: "other-device",
            deviceName: "Bedroom iMac",
            deviceModel: "iMac20,1",
            osVersion: "macOS 14.7.0",
            appVersion: "1.0 (40)",
            activatedAt: "2027-01-15T08:00:00.000Z",
            lastCheckedAt: "2027-01-15T20:00:00.000Z"
        )
        var demoModeChanges: [Bool] = []
        let client = StubLicenseClient(
            activationError: StarBarLicenseAPIError.activationLimitExceeded(
                detail: "This license is already being used on Bedroom iMac.",
                otherDevice: otherDevice
            )
        )
        let licenseStore = InMemoryLicenseRecordStore()
        let controller = StarBarLicenseController(
            client: client,
            userDefaults: userDefaults,
            licenseStore: licenseStore,
            now: { Date(timeIntervalSince1970: 1_800_000_000) },
            setDemoMode: { demoModeChanges.append($0) }
        )

        let conflict = await controller.activate(licenseKey: "starbar-test-0001")

        XCTAssertFalse(conflict.isSuccess)
        XCTAssertEqual(conflict.activationConflict?.otherDevice, otherDevice)
        XCTAssertFalse(controller.snapshot.isActive)
        XCTAssertEqual(demoModeChanges.last, true)

        let transfer = await controller.transferActivation(licenseKey: "starbar-test-0001")
        let transferCallCount = await client.transferCallCount()

        XCTAssertTrue(transfer.isSuccess)
        XCTAssertTrue(controller.snapshot.isActive)
        XCTAssertEqual(controller.snapshot.licenseKey, "STARBAR-TEST-0001")
        XCTAssertEqual(transferCallCount, 1)
        XCTAssertEqual(demoModeChanges.last, false)
    }

    func testUnlinkLicenseClearsLocalAccessAndEnablesDemoMode() async throws {
        let suiteName = "StarBarLicenseControllerTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        userDefaults.removePersistentDomain(forName: suiteName)

        var demoModeChanges: [Bool] = []
        let licenseStore = InMemoryLicenseRecordStore()
        let controller = StarBarLicenseController(
            client: StubLicenseClient(),
            userDefaults: userDefaults,
            licenseStore: licenseStore,
            now: { Date(timeIntervalSince1970: 1_800_000_000) },
            setDemoMode: { demoModeChanges.append($0) }
        )

        let activation = await controller.activate(licenseKey: "starbar-test-0001")
        XCTAssertTrue(activation.isSuccess)
        XCTAssertTrue(controller.snapshot.isActive)
        XCTAssertEqual(demoModeChanges.last, false)

        controller.unlinkLicense()

        XCTAssertNil(controller.snapshot.licenseKey)
        XCTAssertFalse(controller.snapshot.isActive)
        XCTAssertEqual(controller.snapshot.message, "License unlinked. StarBar is back in demo mode.")
        XCTAssertEqual(demoModeChanges.last, true)

        await controller.validateStoredLicenseIfDue(force: true)
        XCTAssertNil(controller.snapshot.licenseKey)
        XCTAssertFalse(controller.snapshot.isActive)
    }

    func testStoredLicenseSurvivesUserDefaultsReset() async throws {
        let suiteName = "StarBarLicenseControllerTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        userDefaults.removePersistentDomain(forName: suiteName)

        var demoModeChanges: [Bool] = []
        let licenseStore = InMemoryLicenseRecordStore()
        let activatedController = StarBarLicenseController(
            client: StubLicenseClient(),
            userDefaults: userDefaults,
            licenseStore: licenseStore,
            now: { Date(timeIntervalSince1970: 1_800_000_000) },
            setDemoMode: { demoModeChanges.append($0) }
        )

        let activation = await activatedController.activate(licenseKey: "starbar-test-0001")
        XCTAssertTrue(activation.isSuccess)
        XCTAssertTrue(activatedController.snapshot.isActive)
        XCTAssertEqual(activatedController.snapshot.licenseKey, "STARBAR-TEST-0001")
        XCTAssertNil(userDefaults.data(forKey: "com.brian.starbar.license.record.v1"))

        userDefaults.removePersistentDomain(forName: suiteName)

        let relaunchedController = StarBarLicenseController(
            client: StubLicenseClient(),
            userDefaults: userDefaults,
            licenseStore: licenseStore,
            now: { Date(timeIntervalSince1970: 1_800_000_000) },
            setDemoMode: { demoModeChanges.append($0) }
        )

        XCTAssertTrue(relaunchedController.snapshot.isActive)
        XCTAssertEqual(relaunchedController.snapshot.licenseKey, "STARBAR-TEST-0001")
        XCTAssertEqual(relaunchedController.snapshot.deviceID, activatedController.snapshot.deviceID)
    }

    func testFeedbackSubmissionRequiresMessageAndSendsCurrentLicenseContext() async throws {
        let suiteName = "StarBarLicenseControllerTests-\(UUID().uuidString)"
        let userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        userDefaults.removePersistentDomain(forName: suiteName)

        let client = StubLicenseClient()
        let controller = StarBarLicenseController(
            client: client,
            userDefaults: userDefaults,
            licenseStore: InMemoryLicenseRecordStore(),
            now: { Date(timeIntervalSince1970: 1_800_000_000) },
            setDemoMode: { _ in }
        )

        _ = await controller.activate(licenseKey: "starbar-test-0001")
        let missingMessage = await controller.submitFeedback(
            name: "Brian",
            email: "brian@example.com",
            message: " "
        )
        XCTAssertFalse(missingMessage.isSuccess)
        XCTAssertEqual(missingMessage.message, "Enter a message.")

        let result = await controller.submitFeedback(
            name: "Brian",
            email: "brian@example.com",
            message: "The menu bar looks great."
        )
        let feedback = await client.feedbackSubmissions()

        XCTAssertTrue(result.isSuccess)
        XCTAssertEqual(feedback.count, 1)
        XCTAssertEqual(feedback.first?.licenseSnapshot.licenseKey, "STARBAR-TEST-0001")
        XCTAssertEqual(feedback.first?.message, "The menu bar looks great.")
    }

}

private final class InMemoryLicenseRecordStore: StarBarLicenseRecordStoring {
    private var record: StarBarLicenseRecord?

    func loadRecord() -> StarBarLicenseRecord? {
        record
    }

    func saveRecord(_ record: StarBarLicenseRecord) -> Bool {
        self.record = record
        return true
    }

    func deleteRecord() -> Bool {
        record = nil
        return true
    }
}

private actor StubLicenseClient: StarBarLicenseServicing {
    struct FeedbackSubmission: Sendable {
        var name: String
        var email: String
        var message: String
        var licenseSnapshot: StarBarLicenseSnapshot
        var isDemoMode: Bool
    }

    private var statusCalls = 0
    private var transferCalls = 0
    private var feedback: [FeedbackSubmission] = []
    private let statusResponse: StarBarLicenseStatusResponse
    private let activationError: (any Error)?

    init(
        statusResponse: StarBarLicenseStatusResponse = StubLicenseClient.makeStatusResponse(),
        activationError: (any Error)? = nil
    ) {
        self.statusResponse = statusResponse
        self.activationError = activationError
    }

    func activate(deviceID: String, licenseKey: String) async throws -> StarBarLicenseActivationResponse {
        if let activationError {
            throw activationError
        }

        return StarBarLicenseActivationResponse(
            object: "licenseActivation",
            status: "active",
            licenseKey: licenseKey,
            deviceId: deviceID,
            message: "This license is now active on this device.",
            activatedAt: "2027-01-15T08:00:00.000Z",
            alreadyActivated: false
        )
    }

    func transferActivation(deviceID: String, licenseKey: String) async throws -> StarBarLicenseActivationResponse {
        transferCalls += 1
        return StarBarLicenseActivationResponse(
            object: "licenseActivation",
            status: "active",
            licenseKey: licenseKey,
            deviceId: deviceID,
            message: "This license has been moved to this Mac.",
            activatedAt: "2027-01-15T08:00:00.000Z",
            alreadyActivated: false
        )
    }

    func status(deviceID: String, licenseKey: String) async throws -> StarBarLicenseStatusResponse {
        statusCalls += 1
        return StarBarLicenseStatusResponse(
            object: "licenseStatus",
            status: statusResponse.status,
            licenseKey: licenseKey,
            deviceId: deviceID,
            message: statusResponse.message,
            activatedAt: statusResponse.activatedAt,
            lastCheckedAt: statusResponse.lastCheckedAt,
            subscription: statusResponse.subscription,
            signature: statusResponse.signature
        )
    }

    func statusCallCount() -> Int {
        statusCalls
    }

    func transferCallCount() -> Int {
        transferCalls
    }

    func manage(deviceID: String, licenseKey: String) async throws -> StarBarLicenseManageResponse {
        StarBarLicenseManageResponse(
            object: "subscriptionManageSession",
            url: "https://billing.stripe.test/session"
        )
    }

    func submitFeedback(
        name: String,
        email: String,
        message: String,
        licenseSnapshot: StarBarLicenseSnapshot,
        isDemoMode: Bool
    ) async throws -> StarBarFeedbackResponse {
        feedback.append(
            FeedbackSubmission(
                name: name,
                email: email,
                message: message,
                licenseSnapshot: licenseSnapshot,
                isDemoMode: isDemoMode
            )
        )
        return StarBarFeedbackResponse(
            object: "feedbackSubmission",
            id: "feedback-test",
            emailSent: true,
            createdAt: "2027-01-15T20:00:00.000Z",
            message: "Thanks for the feedback. It has been sent to StarBar support."
        )
    }

    func feedbackSubmissions() -> [FeedbackSubmission] {
        feedback
    }

    static func makeStatusResponse(
        status: String = "active",
        message: String = "This license is active on this device.",
        subscription: StarBarSubscriptionInfo = StarBarSubscriptionInfo(
            status: "active",
            planName: "StarBar Annual",
            pricing: "$19.00/year",
            nextRenewalAt: "2028-01-15T08:00:00.000Z",
            isLifetime: false,
            manageAvailable: true
        )
    ) -> StarBarLicenseStatusResponse {
        StarBarLicenseStatusResponse(
            object: "licenseStatus",
            status: status,
            licenseKey: "STARBAR-TEST-0001",
            deviceId: "test-device",
            message: message,
            activatedAt: "2027-01-15T08:00:00.000Z",
            lastCheckedAt: "2027-01-15T20:00:00.000Z",
            subscription: subscription,
            signature: StarBarLicenseStatusSignature(
                algorithm: "ECDSA_P256_SHA256",
                keyId: "test-license-status-key",
                signedAt: "2027-01-15T20:00:00.000Z",
                value: "test-signature"
            )
        )
    }
}
