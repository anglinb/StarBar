import { Effect, Either } from "effect"
import { afterEach, describe, expect, it } from "vitest"
import { type DeviceId, type EmailAddress, type LicenseKey } from "../api/schemas/License"
import { LicenseRepository } from "./LicenseRepository"
import { makeTestD1, runWithDatabase, seedLicense, testEmail, testLicenseKey, type TestD1 } from "../test/TestD1"

let d1: TestD1 | undefined

const setup = async () => {
  d1 = await makeTestD1()
  return d1
}

afterEach(async () => {
  await d1?.dispose()
  d1 = undefined
})

const runWithRepo = <A, E>(
  db: D1Database,
  effect: Effect.Effect<A, E, LicenseRepository>
) =>
  runWithDatabase(
    db,
    effect.pipe(Effect.provide(LicenseRepository.Default))
  )

describe("LicenseRepository", () => {
  it("creates purchased licenses idempotently by Stripe session", async () => {
    const { db } = await setup()

    await runWithRepo(
      db,
      Effect.gen(function* () {
        const repo = yield* LicenseRepository

        const created = yield* repo.createPurchasedLicense({
          email: testEmail,
          licenseKey: testLicenseKey,
          stripeCheckoutSessionId: "cs_test_123",
          stripeMode: "test",
        })

        expect(created.alreadyProcessed).toBe(false)
        expect(created.emailSent).toBe(false)
        expect(created.stripeMode).toBe("test")

        yield* repo.markActivationEmailSent({
          licenseKey: testLicenseKey,
        })

        const duplicate = yield* repo.createPurchasedLicense({
          email: testEmail,
          licenseKey: "STARBAR-TEST-9999" as LicenseKey,
          stripeCheckoutSessionId: "cs_test_123",
          stripeMode: "test",
        })

        expect(duplicate.alreadyProcessed).toBe(true)
        expect(duplicate.emailSent).toBe(true)
        expect(duplicate.licenseKey).toBe(testLicenseKey)
      })
    )
  })

  it("creates standalone granted licenses without a Stripe session", async () => {
    const { db } = await setup()

    await runWithRepo(
      db,
      Effect.gen(function* () {
        const repo = yield* LicenseRepository

        const granted = yield* repo.createGrantedLicense({
          email: "friend@example.com" as EmailAddress,
          licenseKey: "STARBAR-GRANT-0001" as LicenseKey,
        })

        expect(granted).toMatchObject({
          object: "licenseGrant",
          email: "friend@example.com",
          licenseKey: "STARBAR-GRANT-0001",
          status: "active",
        })

        const row = yield* repo.getByKey("STARBAR-GRANT-0001" as LicenseKey)
        expect(row.stripeCheckoutSessionId).toBeNull()
        expect(row.source).toBe("grant")
      })
    )
  })

  it("reports active licenses as available before activation", async () => {
    const { db } = await setup()
    await seedLicense(db)

    await runWithRepo(
      db,
      Effect.gen(function* () {
        const repo = yield* LicenseRepository
        const response = yield* repo.status({
          deviceId: "device-a" as DeviceId,
          licenseKey: testLicenseKey,
        })

        expect(response.status).toBe("available")
        expect(response.message).toContain("available")
      })
    )
  })

  it("activates one device and treats the same device idempotently", async () => {
    const { db } = await setup()
    await seedLicense(db)

    await runWithRepo(
      db,
      Effect.gen(function* () {
        const repo = yield* LicenseRepository
        const first = yield* repo.activate({
          deviceId: "device-a" as DeviceId,
          licenseKey: testLicenseKey,
        })

        expect(first.alreadyActivated).toBe(false)

        const second = yield* repo.activate({
          deviceId: "device-a" as DeviceId,
          licenseKey: testLicenseKey,
        })

        expect(second.alreadyActivated).toBe(true)
        expect(second.activatedAt).toBe(first.activatedAt)
      })
    )
  })

  it("rejects activation from a second device with the active device metadata", async () => {
    const { db } = await setup()
    await seedLicense(db)

    await runWithRepo(
      db,
      Effect.gen(function* () {
        const repo = yield* LicenseRepository
        yield* repo.activate({
          deviceId: "device-a" as DeviceId,
          licenseKey: testLicenseKey,
          deviceName: "Brian's MacBook Pro",
          deviceModel: "MacBook16,2",
          osVersion: "macOS 15.5.0",
          appVersion: "1.0 (42)",
        })

        const secondDevice = yield* Effect.either(
          repo.activate({
            deviceId: "device-b" as DeviceId,
            licenseKey: testLicenseKey,
          })
        )

        expect(Either.isLeft(secondDevice)).toBe(true)
        if (Either.isLeft(secondDevice)) {
          expect(secondDevice.left._tag).toBe("errors/ActivationLimitExceeded")
          const error = secondDevice.left as {
            readonly detail: string
            readonly otherDevice: unknown
          }
          expect(error.otherDevice).toMatchObject({
            deviceId: "device-a",
            deviceName: "Brian's MacBook Pro",
            deviceModel: "MacBook16,2",
            osVersion: "macOS 15.5.0",
            appVersion: "1.0 (42)",
          })
          expect(error.detail).toBe(
            "This license is already being used on Brian's MacBook Pro."
          )
        }
      })
    )
  })

  it("moves activation to a new device when transfer is confirmed", async () => {
    const { db } = await setup()
    await seedLicense(db)

    await runWithRepo(
      db,
      Effect.gen(function* () {
        const repo = yield* LicenseRepository
        yield* repo.activate({
          deviceId: "device-a" as DeviceId,
          licenseKey: testLicenseKey,
          deviceName: "Office Mac",
          deviceModel: "Mac14,9",
          osVersion: "macOS 14.6.1",
          appVersion: "1.0 (40)",
        })

        const moved = yield* repo.transferActivation({
          deviceId: "device-b" as DeviceId,
          licenseKey: testLicenseKey,
          deviceName: "Studio Mac",
          deviceModel: "Mac15,6",
          osVersion: "macOS 15.5.0",
          appVersion: "1.0 (42)",
        })

        expect(moved).toMatchObject({
          status: "active",
          deviceId: "device-b",
          alreadyActivated: false,
          message: "This license has been moved to this Mac.",
        })

        const oldDevice = yield* repo.status({
          deviceId: "device-a" as DeviceId,
          licenseKey: testLicenseKey,
        })
        expect(oldDevice.status).toBe("activatedOnAnotherDevice")

        const newDevice = yield* repo.status({
          deviceId: "device-b" as DeviceId,
          licenseKey: testLicenseKey,
        })
        expect(newDevice.status).toBe("active")

        const activeRow = yield* repo.listAdminLicenses()
        expect(activeRow.licenses[0]?.activation).toMatchObject({
          deviceId: "device-b",
          deviceName: "Studio Mac",
          deviceModel: "Mac15,6",
          osVersion: "macOS 15.5.0",
          appVersion: "1.0 (42)",
        })
      })
    )
  })

  it("returns a non-active status but refuses activation", async () => {
    const { db } = await setup()
    await seedLicense(db, {
      status: "revoked",
      licenseKey: "STARBAR-REVOKED-0001" as LicenseKey,
      email: "revoked@example.com" as EmailAddress,
    })

    await runWithRepo(
      db,
      Effect.gen(function* () {
        const repo = yield* LicenseRepository
        const status = yield* repo.status({
          deviceId: "device-a" as DeviceId,
          licenseKey: "STARBAR-REVOKED-0001" as LicenseKey,
        })
        expect(status.status).toBe("revoked")

        const activation = yield* Effect.either(
          repo.activate({
            deviceId: "device-a" as DeviceId,
            licenseKey: "STARBAR-REVOKED-0001" as LicenseKey,
          })
        )

        expect(Either.isLeft(activation)).toBe(true)
        if (Either.isLeft(activation)) {
          expect(activation.left._tag).toBe("errors/LicenseUnavailable")
        }
      })
    )
  })
})
