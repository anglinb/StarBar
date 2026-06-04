import { Data, Effect } from "effect"
import {
  ActivationLimitExceeded,
  InternalServerError,
  LicenseNotFound,
  LicenseUnavailable,
} from "../api/errors"
import type {
  AdminFeedbackResponse,
  AdminLicensesResponse,
  DeviceId,
  EmailAddress,
  LicenseActivationResponse,
  GrantLicenseResponse,
  LicenseKey,
  LicenseSource,
  LicenseState,
  LicenseSubscriptionInfo,
  PostPurchaseResponse,
  StripeMode,
  UnsignedLicenseStatusResponse,
} from "../api/schemas/License"
import { Database } from "../db/Database"

interface LicenseRow {
  readonly id: number
  readonly licenseKey: LicenseKey
  readonly purchaserEmail: EmailAddress
  readonly stripeCheckoutSessionId: string | null
  readonly stripeMode: StripeMode | null
  readonly source: "stripe" | "grant"
  readonly status: LicenseState
  readonly activationEmailSentAt: string | null
  readonly activationEmailLastError: string | null
  readonly createdAt: string
  readonly updatedAt: string
}

interface ActivationRow {
  readonly id: number
  readonly licenseId: number
  readonly deviceId: DeviceId
  readonly deviceName: string | null
  readonly deviceModel: string | null
  readonly osVersion: string | null
  readonly appVersion: string | null
  readonly activatedAt: string
  readonly lastCheckedAt: string
}

interface AdminLicenseRow {
  readonly licenseKey: LicenseKey
  readonly purchaserEmail: EmailAddress
  readonly stripeCheckoutSessionId: string | null
  readonly stripeMode: StripeMode | null
  readonly source: LicenseSource
  readonly status: LicenseState
  readonly activationEmailSentAt: string | null
  readonly activationEmailLastError: string | null
  readonly createdAt: string
  readonly updatedAt: string
  readonly deviceId: DeviceId | null
  readonly deviceName: string | null
  readonly deviceModel: string | null
  readonly osVersion: string | null
  readonly appVersion: string | null
  readonly activatedAt: string | null
  readonly lastCheckedAt: string | null
}

interface ActivationDeviceMetadata {
  readonly deviceName?: string
  readonly deviceModel?: string
  readonly osVersion?: string
  readonly appVersion?: string
}

interface PurchasedLicenseParams {
  readonly email: EmailAddress
  readonly licenseKey: LicenseKey
  readonly stripeCheckoutSessionId: string
  readonly stripeMode: StripeMode
}

interface GrantedLicenseParams {
  readonly email: EmailAddress
  readonly licenseKey: LicenseKey
}

interface FeedbackSubmissionParams {
  readonly id: string
  readonly name: string
  readonly email: EmailAddress
  readonly message: string
  readonly licenseKey?: LicenseKey
  readonly deviceId?: DeviceId
  readonly deviceName?: string
  readonly deviceModel?: string
  readonly osVersion?: string
  readonly appVersion?: string
  readonly isDemoMode: boolean
  readonly subscription?: LicenseSubscriptionInfo
}

export interface RecoverableLicense {
  readonly email: EmailAddress
  readonly licenseKey: LicenseKey
}

interface RecoverableLicenseRow {
  readonly email: EmailAddress
  readonly license_key: LicenseKey
}

interface AdminFeedbackRow {
  readonly id: string
  readonly name: string
  readonly email: EmailAddress
  readonly message: string
  readonly licenseKey: LicenseKey | null
  readonly deviceId: DeviceId | null
  readonly deviceName: string | null
  readonly deviceModel: string | null
  readonly osVersion: string | null
  readonly appVersion: string | null
  readonly appIsDemoMode: number
  readonly subscriptionStatus: LicenseSubscriptionInfo["status"] | null
  readonly subscriptionPlanName: string | null
  readonly subscriptionPricing: string | null
  readonly subscriptionNextRenewalAt: string | null
  readonly subscriptionIsLifetime: number | null
  readonly subscriptionManageAvailable: number | null
  readonly createdAt: string
  readonly emailedAt: string | null
  readonly emailLastError: string | null
}

export class LicenseKeyCollision extends Data.TaggedError("LicenseKeyCollision")<{
  readonly licenseKey: LicenseKey
}> {}

const licenseColumns = [
  "id",
  "license_key AS licenseKey",
  "purchaser_email AS purchaserEmail",
  "stripe_checkout_session_id AS stripeCheckoutSessionId",
  "stripe_mode AS stripeMode",
  "source",
  "status",
  "activation_email_sent_at AS activationEmailSentAt",
  "activation_email_last_error AS activationEmailLastError",
  "created_at AS createdAt",
  "updated_at AS updatedAt",
].join(", ")

const activationColumns = [
  "id",
  "license_id AS licenseId",
  "device_id AS deviceId",
  "device_name AS deviceName",
  "device_model AS deviceModel",
  "os_version AS osVersion",
  "app_version AS appVersion",
  "activated_at AS activatedAt",
  "last_checked_at AS lastCheckedAt",
].join(", ")

const nowIso = () => new Date().toISOString()

const fallbackSubscriptionForLicense = (license: LicenseRow): LicenseSubscriptionInfo => {
  if (license.source === "grant") {
    return {
      status: license.status === "active" ? "lifetime" : license.status,
      planName: "Lifetime",
      pricing: "Lifetime",
      nextRenewalAt: null,
      isLifetime: true,
      manageAvailable: false,
    }
  }

  return {
    status: license.status === "active" ? "unknown" : license.status,
    planName: "StarBar",
    pricing: "Unknown",
    nextRenewalAt: null,
    isLifetime: false,
    manageAvailable: license.stripeCheckoutSessionId !== null,
  }
}

const databaseFailure = (title: string, detail: string, cause: unknown) =>
  new InternalServerError({
    title,
    detail,
    cause,
  })

const valueOrNull = (value: string | undefined) => {
  const trimmed = value?.trim()
  return trimmed && trimmed.length > 0 ? trimmed : null
}

const activationDeviceInfo = (activation: ActivationRow) => ({
  deviceId: activation.deviceId,
  deviceName: activation.deviceName,
  deviceModel: activation.deviceModel,
  osVersion: activation.osVersion,
  appVersion: activation.appVersion,
  activatedAt: activation.activatedAt,
  lastCheckedAt: activation.lastCheckedAt,
})

const feedbackSubmissionFromRow = (row: AdminFeedbackRow) => ({
  id: row.id,
  name: row.name,
  email: row.email,
  message: row.message,
  licenseKey: row.licenseKey,
  deviceId: row.deviceId,
  deviceName: row.deviceName,
  deviceModel: row.deviceModel,
  osVersion: row.osVersion,
  appVersion: row.appVersion,
  isDemoMode: row.appIsDemoMode === 1,
  subscription: row.subscriptionStatus
    ? {
        status: row.subscriptionStatus,
        planName: row.subscriptionPlanName ?? "Unknown",
        pricing: row.subscriptionPricing ?? "Unknown",
        nextRenewalAt: row.subscriptionNextRenewalAt,
        isLifetime: row.subscriptionIsLifetime === 1,
        manageAvailable: row.subscriptionManageAvailable === 1,
      }
    : null,
  createdAt: row.createdAt,
  emailedAt: row.emailedAt,
  emailLastError: row.emailLastError,
})

export class LicenseRepository extends Effect.Service<LicenseRepository>()(
  "LicenseRepository",
  {
    effect: Effect.gen(function* () {
      const db = yield* Database

      const findByKey = Effect.fn("LicenseRepository.findByKey")(function* (
        licenseKey: LicenseKey
      ) {
        yield* Effect.annotateCurrentSpan({ licenseKey })

        return yield* db
          .first<LicenseRow>(`SELECT ${licenseColumns} FROM licenses WHERE license_key = ?`, [
            licenseKey,
          ])
          .pipe(
            Effect.catchTag("DatabaseError", (e) =>
              Effect.fail(
                databaseFailure(
                  "Failed to load license",
                  "Could not load the requested license key.",
                  e
                )
              )
            )
          )
      })

      const getByKey = Effect.fn("LicenseRepository.getByKey")(function* (
        licenseKey: LicenseKey
      ) {
        const license = yield* findByKey(licenseKey)
        if (!license) return yield* Effect.fail(LicenseNotFound.forKey())
        return license
      })

      const findByStripeCheckoutSessionId = Effect.fn(
        "LicenseRepository.findByStripeCheckoutSessionId"
      )(function* (stripeCheckoutSessionId: string) {
        yield* Effect.annotateCurrentSpan({ stripeCheckoutSessionId })

        return yield* db
          .first<LicenseRow>(
            `SELECT ${licenseColumns} FROM licenses WHERE stripe_checkout_session_id = ?`,
            [stripeCheckoutSessionId]
          )
          .pipe(
            Effect.catchTag("DatabaseError", (e) =>
              Effect.fail(
                databaseFailure(
                  "Failed to load purchase",
                  "Could not look up the Stripe Checkout Session in the license database.",
                  e
                )
              )
            )
          )
      })

      const findActiveByEmail = Effect.fn("LicenseRepository.findActiveByEmail")(function* (
        email: EmailAddress
      ) {
        yield* Effect.annotateCurrentSpan({ email })

        const rows = yield* db
          .all<RecoverableLicenseRow>(
            [
              "SELECT purchaser_email AS email, license_key",
              "FROM licenses",
              "WHERE purchaser_email = ? COLLATE NOCASE",
              "AND status = 'active'",
              "ORDER BY created_at DESC",
            ].join(" "),
            [email]
          )
          .pipe(
            Effect.catchTag("DatabaseError", (e) =>
              Effect.fail(
                databaseFailure(
                  "Failed to recover licenses",
                  "Could not look up licenses for this email address.",
                  e
                )
              )
            )
          )

        return rows.map((row) => ({
          email: row.email,
          licenseKey: row.license_key,
        }))
      })

      const findActivation = Effect.fn("LicenseRepository.findActivation")(function* (
        licenseId: number
      ) {
        yield* Effect.annotateCurrentSpan({ licenseId })

        return yield* db
          .first<ActivationRow>(
            `SELECT ${activationColumns} FROM license_activations WHERE license_id = ?`,
            [licenseId]
          )
          .pipe(
            Effect.catchTag("DatabaseError", (e) =>
              Effect.fail(
                databaseFailure(
                  "Failed to load activation",
                  "Could not load activation information for this license.",
                  e
                )
              )
            )
          )
      })

      const listAdminLicenses = Effect.fn("LicenseRepository.listAdminLicenses")(function* () {
        const rows = yield* db
          .all<AdminLicenseRow>(
            [
              "SELECT",
              "l.license_key AS licenseKey,",
              "l.purchaser_email AS purchaserEmail,",
              "l.stripe_checkout_session_id AS stripeCheckoutSessionId,",
              "l.stripe_mode AS stripeMode,",
              "l.source,",
              "l.status,",
              "l.activation_email_sent_at AS activationEmailSentAt,",
              "l.activation_email_last_error AS activationEmailLastError,",
              "l.created_at AS createdAt,",
              "l.updated_at AS updatedAt,",
              "a.device_id AS deviceId,",
              "a.device_name AS deviceName,",
              "a.device_model AS deviceModel,",
              "a.os_version AS osVersion,",
              "a.app_version AS appVersion,",
              "a.activated_at AS activatedAt,",
              "a.last_checked_at AS lastCheckedAt",
              "FROM licenses l",
              "LEFT JOIN license_activations a ON a.license_id = l.id",
              "ORDER BY l.created_at DESC",
              "LIMIT 250",
            ].join(" ")
          )
          .pipe(
            Effect.catchTag("DatabaseError", (e) =>
              Effect.fail(
                databaseFailure(
                  "Failed to load admin licenses",
                  "Could not load license administration data.",
                  e
                )
              )
            )
          )

        const licenses = rows.map((row) => ({
          licenseKey: row.licenseKey,
          email: row.purchaserEmail,
          source: row.source,
          stripeMode: row.stripeMode,
          status: row.status,
          stripeCheckoutSessionId: row.stripeCheckoutSessionId,
          activationEmailSentAt: row.activationEmailSentAt,
          activationEmailLastError: row.activationEmailLastError,
          createdAt: row.createdAt,
          updatedAt: row.updatedAt,
          activation:
            row.deviceId && row.activatedAt && row.lastCheckedAt
              ? {
                  deviceId: row.deviceId,
                  deviceName: row.deviceName,
                  deviceModel: row.deviceModel,
                  osVersion: row.osVersion,
                  appVersion: row.appVersion,
                  activatedAt: row.activatedAt,
                  lastCheckedAt: row.lastCheckedAt,
                }
              : null,
        }))

        const summary = licenses.reduce(
          (accumulator, license) => {
            accumulator.total += 1
            accumulator[license.source === "stripe" ? "purchased" : "granted"] += 1
            if (license.stripeMode) {
              accumulator[license.stripeMode] += 1
            }
            accumulator[license.status] += 1
            if (license.activation) {
              accumulator.activated += 1
            } else if (license.status === "active") {
              accumulator.available += 1
            }
            return accumulator
          },
          {
            total: 0,
            purchased: 0,
            granted: 0,
            test: 0,
            live: 0,
            active: 0,
            revoked: 0,
            refunded: 0,
            activated: 0,
            available: 0,
          }
        )

        return {
          object: "adminLicenses" as const,
          summary,
          licenses,
        } satisfies AdminLicensesResponse
      })

      const createFeedbackSubmission = Effect.fn(
        "LicenseRepository.createFeedbackSubmission"
      )(function* (params: FeedbackSubmissionParams) {
        yield* Effect.annotateCurrentSpan({
          feedbackId: params.id,
          licenseKey: params.licenseKey ?? "none",
        })

        const timestamp = nowIso()
        yield* db
          .run(
            [
              "INSERT INTO feedback_submissions",
              "(",
              "id, name, email, message, license_key, device_id, device_name, device_model,",
              "os_version, app_version, app_is_demo_mode, subscription_status, subscription_plan_name,",
              "subscription_pricing, subscription_next_renewal_at, subscription_is_lifetime,",
              "subscription_manage_available, created_at",
              ")",
              "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            ].join(" "),
            [
              params.id,
              params.name.trim(),
              params.email,
              params.message.trim(),
              params.licenseKey ?? null,
              params.deviceId ?? null,
              valueOrNull(params.deviceName),
              valueOrNull(params.deviceModel),
              valueOrNull(params.osVersion),
              valueOrNull(params.appVersion),
              params.isDemoMode ? 1 : 0,
              params.subscription?.status ?? null,
              params.subscription?.planName ?? null,
              params.subscription?.pricing ?? null,
              params.subscription?.nextRenewalAt ?? null,
              params.subscription ? (params.subscription.isLifetime ? 1 : 0) : null,
              params.subscription ? (params.subscription.manageAvailable ? 1 : 0) : null,
              timestamp,
            ]
          )
          .pipe(
            Effect.catchTag("DatabaseError", (e) =>
              Effect.fail(
                databaseFailure(
                  "Failed to save feedback",
                  "Could not save this StarBar feedback submission.",
                  e
                )
              )
            )
          )

        return {
          id: params.id,
          createdAt: timestamp,
        }
      })

      const markFeedbackEmailed = Effect.fn("LicenseRepository.markFeedbackEmailed")(function* (
        params: {
          readonly id: string
        }
      ) {
        const timestamp = nowIso()
        yield* db
          .run(
            [
              "UPDATE feedback_submissions",
              "SET emailed_at = ?,",
              "email_last_error = NULL",
              "WHERE id = ?",
            ].join(" "),
            [timestamp, params.id]
          )
          .pipe(
            Effect.catchTag("DatabaseError", (e) =>
              Effect.fail(
                databaseFailure(
                  "Failed to record feedback email",
                  "The feedback email was sent, but its delivery status could not be saved.",
                  e
                )
              )
            )
          )

        return timestamp
      })

      const markFeedbackEmailFailed = Effect.fn(
        "LicenseRepository.markFeedbackEmailFailed"
      )(function* (params: {
        readonly id: string
        readonly error: string
      }) {
        yield* db
          .run(
            [
              "UPDATE feedback_submissions",
              "SET email_last_error = ?",
              "WHERE id = ?",
            ].join(" "),
            [params.error.slice(0, 1_000), params.id]
          )
          .pipe(
            Effect.catchTag("DatabaseError", (e) =>
              Effect.fail(
                databaseFailure(
                  "Failed to record feedback email failure",
                  "The feedback email failed, and the failure status could not be saved.",
                  e
                )
              )
            )
          )
      })

      const listAdminFeedback = Effect.fn("LicenseRepository.listAdminFeedback")(function* () {
        const rows = yield* db
          .all<AdminFeedbackRow>(
            [
              "SELECT",
              "id,",
              "name,",
              "email,",
              "message,",
              "license_key AS licenseKey,",
              "device_id AS deviceId,",
              "device_name AS deviceName,",
              "device_model AS deviceModel,",
              "os_version AS osVersion,",
              "app_version AS appVersion,",
              "app_is_demo_mode AS appIsDemoMode,",
              "subscription_status AS subscriptionStatus,",
              "subscription_plan_name AS subscriptionPlanName,",
              "subscription_pricing AS subscriptionPricing,",
              "subscription_next_renewal_at AS subscriptionNextRenewalAt,",
              "subscription_is_lifetime AS subscriptionIsLifetime,",
              "subscription_manage_available AS subscriptionManageAvailable,",
              "created_at AS createdAt,",
              "emailed_at AS emailedAt,",
              "email_last_error AS emailLastError",
              "FROM feedback_submissions",
              "ORDER BY created_at DESC",
              "LIMIT 250",
            ].join(" ")
          )
          .pipe(
            Effect.catchTag("DatabaseError", (e) =>
              Effect.fail(
                databaseFailure(
                  "Failed to load admin feedback",
                  "Could not load StarBar feedback administration data.",
                  e
                )
              )
            )
          )

        return {
          object: "adminFeedback" as const,
          feedback: rows.map(feedbackSubmissionFromRow),
        } satisfies AdminFeedbackResponse
      })

      const touchActivation = Effect.fn("LicenseRepository.touchActivation")(function* (
        activationId: number,
        timestamp: string,
        metadata: ActivationDeviceMetadata = {}
      ) {
        yield* db
          .run(
            [
              "UPDATE license_activations",
              "SET last_checked_at = ?,",
              "device_name = COALESCE(?, device_name),",
              "device_model = COALESCE(?, device_model),",
              "os_version = COALESCE(?, os_version),",
              "app_version = COALESCE(?, app_version)",
              "WHERE id = ?",
            ].join(" "),
            [
              timestamp,
              valueOrNull(metadata.deviceName),
              valueOrNull(metadata.deviceModel),
              valueOrNull(metadata.osVersion),
              valueOrNull(metadata.appVersion),
              activationId,
            ]
          )
          .pipe(
            Effect.catchTag("DatabaseError", (e) =>
              Effect.fail(
                databaseFailure(
                  "Failed to update activation",
                  "Could not update the license activation check-in time.",
                  e
                )
              )
            )
          )
      })

      const status = Effect.fn("LicenseRepository.status")(function* (params: {
        readonly deviceId: DeviceId
        readonly licenseKey: LicenseKey
      }) {
        yield* Effect.annotateCurrentSpan({
          deviceId: params.deviceId,
          licenseKey: params.licenseKey,
        })

        const license = yield* getByKey(params.licenseKey)

        if (license.status !== "active") {
          return {
            object: "licenseStatus" as const,
            status: license.status,
            licenseKey: license.licenseKey,
            deviceId: params.deviceId,
            message: `This license is ${license.status}.`,
            activatedAt: null,
            lastCheckedAt: null,
            subscription: fallbackSubscriptionForLicense(license),
          } satisfies UnsignedLicenseStatusResponse
        }

        const activation = yield* findActivation(license.id)

        if (!activation) {
          return {
            object: "licenseStatus" as const,
            status: "available" as const,
            licenseKey: license.licenseKey,
            deviceId: params.deviceId,
            message: "This license is active and available to activate on this device.",
            activatedAt: null,
            lastCheckedAt: null,
            subscription: fallbackSubscriptionForLicense(license),
          } satisfies UnsignedLicenseStatusResponse
        }

        if (activation.deviceId === params.deviceId) {
          const timestamp = nowIso()
          yield* touchActivation(activation.id, timestamp)

          return {
            object: "licenseStatus" as const,
            status: "active" as const,
            licenseKey: license.licenseKey,
            deviceId: params.deviceId,
            message: "This license is active on this device.",
            activatedAt: activation.activatedAt,
            lastCheckedAt: timestamp,
            subscription: fallbackSubscriptionForLicense(license),
          } satisfies UnsignedLicenseStatusResponse
        }

        return {
          object: "licenseStatus" as const,
          status: "activatedOnAnotherDevice" as const,
          licenseKey: license.licenseKey,
          deviceId: params.deviceId,
          message:
            "This license is active, but it is already activated on another device.",
          activatedAt: activation.activatedAt,
          lastCheckedAt: activation.lastCheckedAt,
          subscription: fallbackSubscriptionForLicense(license),
        } satisfies UnsignedLicenseStatusResponse
      })

      const activate = Effect.fn("LicenseRepository.activate")(function* (params: {
        readonly deviceId: DeviceId
        readonly licenseKey: LicenseKey
        readonly deviceName?: string
        readonly deviceModel?: string
        readonly osVersion?: string
        readonly appVersion?: string
      }) {
        yield* Effect.annotateCurrentSpan({
          deviceId: params.deviceId,
          licenseKey: params.licenseKey,
        })

        const license = yield* getByKey(params.licenseKey)
        if (license.status !== "active") {
          return yield* Effect.fail(LicenseUnavailable.forStatus(license.status))
        }

        const activation = yield* findActivation(license.id)
        if (activation?.deviceId === params.deviceId) {
          const timestamp = nowIso()
          yield* touchActivation(activation.id, timestamp, params)

          return {
            object: "licenseActivation" as const,
            status: "active" as const,
            licenseKey: license.licenseKey,
            deviceId: params.deviceId,
            message: "This license is already active on this device.",
            activatedAt: activation.activatedAt,
            alreadyActivated: true,
          } satisfies LicenseActivationResponse
        }

        if (activation) {
          return yield* Effect.fail(ActivationLimitExceeded.forDevice(activationDeviceInfo(activation)))
        }

        const timestamp = nowIso()
        yield* db
          .run(
            [
              "INSERT INTO license_activations",
              "(license_id, device_id, device_name, device_model, os_version, app_version, activated_at, last_checked_at)",
              "VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
            ].join(" "),
            [
              license.id,
              params.deviceId,
              valueOrNull(params.deviceName),
              valueOrNull(params.deviceModel),
              valueOrNull(params.osVersion),
              valueOrNull(params.appVersion),
              timestamp,
              timestamp,
            ]
          )
          .pipe(
            Effect.catchTag("DatabaseError", (e) =>
              Effect.fail(
                databaseFailure(
                  "Failed to activate license",
                  "Could not bind this license to the current device.",
                  e
                )
              )
            )
          )

        return {
          object: "licenseActivation" as const,
          status: "active" as const,
          licenseKey: license.licenseKey,
          deviceId: params.deviceId,
          message: "This license is now active on this device.",
          activatedAt: timestamp,
          alreadyActivated: false,
        } satisfies LicenseActivationResponse
      })

      const transferActivation = Effect.fn("LicenseRepository.transferActivation")(function* (params: {
        readonly deviceId: DeviceId
        readonly licenseKey: LicenseKey
        readonly deviceName?: string
        readonly deviceModel?: string
        readonly osVersion?: string
        readonly appVersion?: string
      }) {
        yield* Effect.annotateCurrentSpan({
          deviceId: params.deviceId,
          licenseKey: params.licenseKey,
        })

        const license = yield* getByKey(params.licenseKey)
        if (license.status !== "active") {
          return yield* Effect.fail(LicenseUnavailable.forStatus(license.status))
        }

        const activation = yield* findActivation(license.id)
        if (activation?.deviceId === params.deviceId) {
          const timestamp = nowIso()
          yield* touchActivation(activation.id, timestamp, params)

          return {
            object: "licenseActivation" as const,
            status: "active" as const,
            licenseKey: license.licenseKey,
            deviceId: params.deviceId,
            message: "This license is already active on this Mac.",
            activatedAt: activation.activatedAt,
            alreadyActivated: true,
          } satisfies LicenseActivationResponse
        }

        const timestamp = nowIso()
        yield* db
          .run(
            [
              "INSERT INTO license_activations",
              "(license_id, device_id, device_name, device_model, os_version, app_version, activated_at, last_checked_at)",
              "VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
              "ON CONFLICT(license_id) DO UPDATE SET",
              "device_id = excluded.device_id,",
              "device_name = excluded.device_name,",
              "device_model = excluded.device_model,",
              "os_version = excluded.os_version,",
              "app_version = excluded.app_version,",
              "activated_at = excluded.activated_at,",
              "last_checked_at = excluded.last_checked_at",
            ].join(" "),
            [
              license.id,
              params.deviceId,
              valueOrNull(params.deviceName),
              valueOrNull(params.deviceModel),
              valueOrNull(params.osVersion),
              valueOrNull(params.appVersion),
              timestamp,
              timestamp,
            ]
          )
          .pipe(
            Effect.catchTag("DatabaseError", (e) =>
              Effect.fail(
                databaseFailure(
                  "Failed to move license",
                  "Could not move this license to the current Mac.",
                  e
                )
              )
            )
          )

        return {
          object: "licenseActivation" as const,
          status: "active" as const,
          licenseKey: license.licenseKey,
          deviceId: params.deviceId,
          message: "This license has been moved to this Mac.",
          activatedAt: timestamp,
          alreadyActivated: false,
        } satisfies LicenseActivationResponse
      })

      const createPurchasedLicense = Effect.fn("LicenseRepository.createPurchasedLicense")(
        function* (params: PurchasedLicenseParams) {
          yield* Effect.annotateCurrentSpan({
            stripeCheckoutSessionId: params.stripeCheckoutSessionId,
          })

          const existing = yield* findByStripeCheckoutSessionId(params.stripeCheckoutSessionId)
          if (existing) {
            return {
              object: "license" as const,
              licenseKey: existing.licenseKey,
              email: existing.purchaserEmail,
              stripeMode: existing.stripeMode ?? params.stripeMode,
              stripeCheckoutSessionId: params.stripeCheckoutSessionId,
              status: "active" as const,
              emailSent: existing.activationEmailSentAt !== null,
              alreadyProcessed: true,
            } satisfies PostPurchaseResponse
          }

          const timestamp = nowIso()
          const insert = db.run(
            [
              "INSERT INTO licenses",
              "(license_key, purchaser_email, stripe_checkout_session_id, stripe_mode, status, created_at, updated_at)",
              "VALUES (?, ?, ?, ?, 'active', ?, ?)",
            ].join(" "),
            [
              params.licenseKey,
              params.email,
              params.stripeCheckoutSessionId,
              params.stripeMode,
              timestamp,
              timestamp,
            ]
          )

          const inserted = yield* Effect.either(insert)
          if (inserted._tag === "Left") {
            if (inserted.left.message.includes("licenses.license_key")) {
              return yield* Effect.fail(new LicenseKeyCollision({ licenseKey: params.licenseKey }))
            }

            if (inserted.left.message.includes("licenses.stripe_checkout_session_id")) {
              const racedExisting = yield* findByStripeCheckoutSessionId(
                params.stripeCheckoutSessionId
              )
              if (racedExisting) {
                return {
                  object: "license" as const,
                  licenseKey: racedExisting.licenseKey,
                  email: racedExisting.purchaserEmail,
                  stripeMode: racedExisting.stripeMode ?? params.stripeMode,
                  stripeCheckoutSessionId: params.stripeCheckoutSessionId,
                  status: "active" as const,
                  emailSent: racedExisting.activationEmailSentAt !== null,
                  alreadyProcessed: true,
                } satisfies PostPurchaseResponse
              }
            }

            return yield* Effect.fail(
              databaseFailure(
                "Failed to create license",
                "Could not create a license for this Stripe Checkout Session.",
                inserted.left
              )
            )
          }

          return {
            object: "license" as const,
            licenseKey: params.licenseKey,
            email: params.email,
            stripeMode: params.stripeMode,
            stripeCheckoutSessionId: params.stripeCheckoutSessionId,
            status: "active" as const,
            emailSent: false,
            alreadyProcessed: false,
          } satisfies PostPurchaseResponse
        }
      )

      const markActivationEmailSent = Effect.fn(
        "LicenseRepository.markActivationEmailSent"
      )(function* (params: { readonly licenseKey: LicenseKey }) {
        const timestamp = nowIso()
        yield* db
          .run(
            [
              "UPDATE licenses",
              "SET activation_email_sent_at = ?,",
              "activation_email_last_error = NULL,",
              "updated_at = ?",
              "WHERE license_key = ?",
            ].join(" "),
            [timestamp, timestamp, params.licenseKey]
          )
          .pipe(
            Effect.catchTag("DatabaseError", (e) =>
              Effect.fail(
                databaseFailure(
                  "Failed to record activation email",
                  "The activation email was sent, but the send status could not be saved.",
                  e
                )
              )
            )
          )

        return timestamp
      })

      const markActivationEmailFailed = Effect.fn(
        "LicenseRepository.markActivationEmailFailed"
      )(function* (params: {
        readonly licenseKey: LicenseKey
        readonly error: string
      }) {
        const timestamp = nowIso()
        yield* db
          .run(
            [
              "UPDATE licenses",
              "SET activation_email_last_error = ?,",
              "updated_at = ?",
              "WHERE license_key = ?",
            ].join(" "),
            [params.error.slice(0, 1_000), timestamp, params.licenseKey]
          )
          .pipe(
            Effect.catchTag("DatabaseError", (e) =>
              Effect.fail(
                databaseFailure(
                  "Failed to record activation email failure",
                  "The activation email failed, and the failure status could not be saved.",
                  e
                )
              )
            )
          )
      })

      const createGrantedLicense = Effect.fn("LicenseRepository.createGrantedLicense")(
        function* (params: GrantedLicenseParams) {
          yield* Effect.annotateCurrentSpan({ email: params.email })

          const timestamp = nowIso()
          const insert = db.run(
            [
              "INSERT INTO licenses",
              "(license_key, purchaser_email, stripe_checkout_session_id, source, status, created_at, updated_at)",
              "VALUES (?, ?, NULL, 'grant', 'active', ?, ?)",
            ].join(" "),
            [params.licenseKey, params.email, timestamp, timestamp]
          )

          const inserted = yield* Effect.either(insert)
          if (inserted._tag === "Left") {
            if (inserted.left.message.includes("licenses.license_key")) {
              return yield* Effect.fail(new LicenseKeyCollision({ licenseKey: params.licenseKey }))
            }

            return yield* Effect.fail(
              databaseFailure(
                "Failed to grant license",
                "Could not create a standalone license grant.",
                inserted.left
              )
            )
          }

          return {
            object: "licenseGrant" as const,
            licenseKey: params.licenseKey,
            email: params.email,
            status: "active" as const,
            emailSent: false,
          } satisfies GrantLicenseResponse
        }
      )

      return {
        findByKey,
        getByKey,
        findByStripeCheckoutSessionId,
        findActiveByEmail,
        listAdminLicenses,
        createFeedbackSubmission,
        markFeedbackEmailed,
        markFeedbackEmailFailed,
        listAdminFeedback,
        status,
        activate,
        transferActivation,
        createPurchasedLicense,
        markActivationEmailSent,
        markActivationEmailFailed,
        createGrantedLicense,
      } as const
    }),
  }
) {}
