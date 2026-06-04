import { HttpApiBuilder } from "@effect/platform"
import { Effect } from "effect"
import { Api } from "../api/Api"
import { BadRequest, InternalServerError, LicenseUnavailable } from "../api/errors"
import {
  type EmailAddress,
  type FeedbackResponse,
  type ForgotLicenseResponse,
  type GrantLicenseResponse,
  type LicenseKey,
  type RetryActivationEmailResponse,
  type StripeMode,
  type UnsignedLicenseStatusResponse,
  type PostPurchaseResponse,
} from "../api/schemas/License"
import { LicenseKeyCollision, LicenseRepository } from "../repository/LicenseRepository"
import { AdminAuth } from "../services/AdminAuth"
import { LicenseKeyGenerator } from "../services/LicenseKeyGenerator"
import { LicenseStatusSigner } from "../services/LicenseStatusSigner"
import { Mailer } from "../services/Mailer"
import {
  StripeClient,
  type StripeClientError,
  stripeModeFromCheckoutSessionId,
} from "../services/StripeClient"

const mapStripeError = (cause: unknown) =>
  new InternalServerError({
    title: "Failed to retrieve Stripe Checkout Session",
    detail:
      "Could not retrieve purchase information from Stripe. Verify the session id and Stripe API credentials.",
    cause,
  })

const mapStripeCheckoutError = (cause: StripeClientError) =>
  new InternalServerError({
    title: "Failed to create Stripe Checkout Session",
    detail: cause.message || "Could not create a Stripe Checkout Session.",
    cause,
  })

const mapMailerError = (cause: unknown) =>
  new InternalServerError({
    title: "Failed to send activation email",
    detail:
      "A license was created, but the activation email could not be sent. Retry the post-purchase request or contact support.",
    cause,
  })

const mapLicenseRecoveryMailerError = (cause: unknown) =>
  new InternalServerError({
    title: "Failed to send license recovery email",
    detail:
      "Could not send the license recovery email. Please retry or contact support.",
    cause,
  })

const mapLicenseStatusSignerError = (cause: unknown) =>
  new InternalServerError({
    title: "Failed to sign license status",
    detail: "Could not sign the license status response. Please retry.",
    cause,
  })

const forgotLicenseMessage =
  "If that email has active StarBar licenses, recovery details have been sent."
const feedbackRecipient = "brianranglin@gmail.com" as EmailAddress
const feedbackAcceptedMessage = "Thanks for the feedback. It has been sent to StarBar support."
const feedbackSavedMessage =
  "Thanks for the feedback. It was saved, but email delivery needs attention."

const stripeBackedStatusCanChange = (status: UnsignedLicenseStatusResponse["status"]) =>
  status === "available" || status === "active" || status === "activatedOnAnotherDevice"

const activationMetadata = (payload: {
  readonly DeviceName?: string | undefined
  readonly DeviceModel?: string | undefined
  readonly OSVersion?: string | undefined
  readonly AppVersion?: string | undefined
}) => {
  const metadata: {
    deviceName?: string
    deviceModel?: string
    osVersion?: string
    appVersion?: string
  } = {}

  if (payload.DeviceName !== undefined) metadata.deviceName = payload.DeviceName
  if (payload.DeviceModel !== undefined) metadata.deviceModel = payload.DeviceModel
  if (payload.OSVersion !== undefined) metadata.osVersion = payload.OSVersion
  if (payload.AppVersion !== undefined) metadata.appVersion = payload.AppVersion

  return metadata
}

const enrichSubscriptionStatus = (
  status: UnsignedLicenseStatusResponse,
  stripeCheckoutSessionId: string | null,
  stripeMode: StripeMode | null
) =>
  Effect.gen(function* () {
    if (!stripeCheckoutSessionId || !stripeBackedStatusCanChange(status.status)) {
      return status
    }

    const stripe = yield* StripeClient
    const subscription = yield* stripe
      .fetchSubscriptionInfo({
        sessionId: stripeCheckoutSessionId,
        stripeMode: stripeMode ?? stripeModeFromCheckoutSessionId(stripeCheckoutSessionId),
      })
      .pipe(Effect.catchTag("StripeClientError", () => Effect.succeed(status.subscription)))

    if (subscription.status === "expired") {
      return {
        ...status,
        status: "expired" as const,
        message: "This subscription has expired.",
        subscription,
      } satisfies UnsignedLicenseStatusResponse
    }

    return {
      ...status,
      subscription,
    } satisfies UnsignedLicenseStatusResponse
  })

const createUniqueLicense = <A>(
  generate: () => Effect.Effect<LicenseKey>,
  create: (licenseKey: LicenseKey) => Effect.Effect<A, LicenseKeyCollision | InternalServerError>
) =>
  Effect.gen(function* () {
    for (let attempt = 1; attempt <= 5; attempt += 1) {
      const licenseKey = yield* generate()
      const created = yield* Effect.either(create(licenseKey))

      if (created._tag === "Right") {
        return created.right
      }

      if (created.left._tag !== "LicenseKeyCollision") {
        return yield* Effect.fail(created.left)
      }
    }

    return yield* Effect.fail(
      new InternalServerError({
        title: "Failed to generate license key",
        detail: "Could not generate a unique license key after several attempts. Please retry.",
        cause: new Error("license key collisions exhausted"),
      })
    )
  })

const stringifyMailerFailure = (message: string, cause: unknown) => {
  const code =
    typeof cause === "object" &&
    cause !== null &&
    "code" in cause &&
    typeof cause.code === "string"
      ? cause.code
      : null
  return code ? `${message} (${code})` : message
}

const sendActivationEmailForLicense = (params: {
  readonly licenseKey: LicenseKey
  readonly email: EmailAddress
  readonly stripeCheckoutSessionId: string | null
  readonly stripeMode: StripeMode | null
}) =>
  Effect.gen(function* () {
    const stripe = yield* StripeClient
    const mailer = yield* Mailer
    const repo = yield* LicenseRepository

    const manageSubscriptionUrl = params.stripeCheckoutSessionId
      ? yield* stripe
          .createManageSession({
            sessionId: params.stripeCheckoutSessionId,
            stripeMode:
              params.stripeMode ?? stripeModeFromCheckoutSessionId(params.stripeCheckoutSessionId),
          })
          .pipe(
            Effect.map((manageSession) => manageSession.url),
            Effect.catchAll(() => Effect.succeed(undefined))
          )
      : undefined

    const emailResult = yield* Effect.either(
      mailer.sendActivationEmail({
        to: params.email,
        licenseKey: params.licenseKey,
        ...(manageSubscriptionUrl ? { manageSubscriptionUrl } : {}),
      })
    )

    if (emailResult._tag === "Right") {
      const sentAt = yield* repo.markActivationEmailSent({
        licenseKey: params.licenseKey,
      })

      return {
        object: "activationEmailRetry" as const,
        licenseKey: params.licenseKey,
        email: params.email,
        emailSent: true,
        activationEmailSentAt: sentAt,
        activationEmailLastError: null,
      } satisfies RetryActivationEmailResponse
    }

    const message = stringifyMailerFailure(
      emailResult.left.message || "Activation email send failed.",
      emailResult.left.cause
    )
    yield* repo
      .markActivationEmailFailed({
        licenseKey: params.licenseKey,
        error: message,
      })
      .pipe(Effect.catchAll(() => Effect.void))
    yield* Effect.sync(() => {
      console.error("Activation email send failed", {
        email: params.email,
        licenseKey: params.licenseKey,
        message,
        cause: emailResult.left.cause,
      })
    })

    return {
      object: "activationEmailRetry" as const,
      licenseKey: params.licenseKey,
      email: params.email,
      emailSent: false,
      activationEmailSentAt: null,
      activationEmailLastError: message,
    } satisfies RetryActivationEmailResponse
  })

export const LicenseHandlerLive = HttpApiBuilder.group(Api, "licenses", (handlers) =>
  handlers
    .handle("status", ({ payload }) =>
      Effect.gen(function* () {
        yield* Effect.annotateCurrentSpan({
          deviceId: payload.DeviceID,
          licenseKey: payload.LicenseKey,
        })

        const repo = yield* LicenseRepository
        const signer = yield* LicenseStatusSigner
        const license = yield* repo.getByKey(payload.LicenseKey)
        const status = yield* repo.status({
          deviceId: payload.DeviceID,
          licenseKey: payload.LicenseKey,
        })
        const enrichedStatus = yield* enrichSubscriptionStatus(
          status,
          license.stripeCheckoutSessionId,
          license.stripeMode
        )
        return yield* signer
          .sign(enrichedStatus)
          .pipe(
            Effect.catchTag("LicenseStatusSigningError", (e) =>
              Effect.fail(mapLicenseStatusSignerError(e))
            )
          )
      }).pipe(Effect.withSpan("LicenseHandler.status"))
    )

    .handle("activate", ({ payload }) =>
      Effect.gen(function* () {
        yield* Effect.annotateCurrentSpan({
          deviceId: payload.DeviceID,
          licenseKey: payload.LicenseKey,
        })

        const repo = yield* LicenseRepository
        const license = yield* repo.getByKey(payload.LicenseKey)
        const status = yield* repo.status({
          deviceId: payload.DeviceID,
          licenseKey: payload.LicenseKey,
        })
        const enrichedStatus = yield* enrichSubscriptionStatus(
          status,
          license.stripeCheckoutSessionId,
          license.stripeMode
        )

        if (enrichedStatus.status === "expired") {
          return yield* Effect.fail(LicenseUnavailable.forStatus("expired"))
        }

        return yield* repo.activate({
          deviceId: payload.DeviceID,
          licenseKey: payload.LicenseKey,
          ...activationMetadata(payload),
        })
      }).pipe(Effect.withSpan("LicenseHandler.activate"))
    )

    .handle("transferActivation", ({ payload }) =>
      Effect.gen(function* () {
        yield* Effect.annotateCurrentSpan({
          deviceId: payload.DeviceID,
          licenseKey: payload.LicenseKey,
        })

        const repo = yield* LicenseRepository
        const license = yield* repo.getByKey(payload.LicenseKey)
        const status = yield* repo.status({
          deviceId: payload.DeviceID,
          licenseKey: payload.LicenseKey,
        })
        const enrichedStatus = yield* enrichSubscriptionStatus(
          status,
          license.stripeCheckoutSessionId,
          license.stripeMode
        )

        if (enrichedStatus.status === "expired") {
          return yield* Effect.fail(LicenseUnavailable.forStatus("expired"))
        }

        return yield* repo.transferActivation({
          deviceId: payload.DeviceID,
          licenseKey: payload.LicenseKey,
          ...activationMetadata(payload),
        })
      }).pipe(Effect.withSpan("LicenseHandler.transferActivation"))
    )

    .handle("manage", ({ payload }) =>
      Effect.gen(function* () {
        yield* Effect.annotateCurrentSpan({
          deviceId: payload.DeviceID,
          licenseKey: payload.LicenseKey,
        })

        const repo = yield* LicenseRepository
        const stripe = yield* StripeClient
        const license = yield* repo.getByKey(payload.LicenseKey)

        if (license.status !== "active") {
          return yield* Effect.fail(
            BadRequest.invalidPayload("Only active StarBar licenses can be managed.")
          )
        }

        if (license.source !== "stripe" || !license.stripeCheckoutSessionId) {
          return yield* Effect.fail(
            BadRequest.invalidPayload("This license is lifetime access and has no Stripe subscription to manage.")
          )
        }

        return yield* stripe
          .createManageSession({
            sessionId: license.stripeCheckoutSessionId,
            stripeMode: license.stripeMode ?? stripeModeFromCheckoutSessionId(license.stripeCheckoutSessionId),
          })
          .pipe(Effect.catchTag("StripeClientError", (e) => Effect.fail(mapStripeError(e))))
      }).pipe(Effect.withSpan("LicenseHandler.manage"))
    )

    .handle("createCheckoutSession", ({ payload }) =>
      Effect.gen(function* () {
        yield* Effect.annotateCurrentSpan({
          plan: payload.plan,
          stripeMode: payload.stripeMode,
          email: payload.email ?? "not_provided",
        })

        const stripe = yield* StripeClient
        const params = payload.email
          ? { plan: payload.plan, stripeMode: payload.stripeMode, email: payload.email }
          : { plan: payload.plan, stripeMode: payload.stripeMode }
        return yield* stripe
          .createCheckoutSession(params)
          .pipe(Effect.catchTag("StripeClientError", (e) => Effect.fail(mapStripeCheckoutError(e))))
      }).pipe(Effect.withSpan("LicenseHandler.createCheckoutSession"))
    )

    .handle("postPurchase", ({ payload }) =>
      Effect.gen(function* () {
        yield* Effect.annotateCurrentSpan({
          stripeCheckoutSessionId: payload.stripeCheckoutSessionId,
          stripeMode: payload.stripeMode ?? "inferred",
        })

        const stripe = yield* StripeClient
        const generator = yield* LicenseKeyGenerator
        const repo = yield* LicenseRepository
        const stripeMode =
          payload.stripeMode ?? stripeModeFromCheckoutSessionId(payload.stripeCheckoutSessionId)

        const session = yield* stripe
          .fetchCheckoutSession({
            sessionId: payload.stripeCheckoutSessionId,
            stripeMode,
          })
          .pipe(Effect.catchTag("StripeClientError", (e) => Effect.fail(mapStripeError(e))))

        const response = yield* createUniqueLicense<PostPurchaseResponse>(
          () => generator.generate(),
          (licenseKey) =>
            repo.createPurchasedLicense({
              email: session.email,
              licenseKey,
              stripeCheckoutSessionId: session.id,
              stripeMode: session.stripeMode,
            })
        )

        if (response.emailSent) {
          return response
        }

        const emailRetry = yield* sendActivationEmailForLicense({
          licenseKey: response.licenseKey,
          email: response.email,
          stripeCheckoutSessionId: session.id,
          stripeMode: session.stripeMode,
        })

        return {
          ...response,
          emailSent: emailRetry.emailSent,
        }
      }).pipe(Effect.withSpan("LicenseHandler.postPurchase"))
    )

    .handle("forgotLicense", ({ payload }) =>
      Effect.gen(function* () {
        yield* Effect.annotateCurrentSpan({ email: payload.email })

        const repo = yield* LicenseRepository
        const mailer = yield* Mailer
        const licenses = yield* repo.findActiveByEmail(payload.email)

        if (licenses.length > 0) {
          yield* mailer
            .sendLicenseRecoveryEmail({
              to: payload.email,
              licenseKeys: licenses.map((license) => license.licenseKey),
            })
            .pipe(
              Effect.catchTag("MailerError", (e) =>
                Effect.fail(mapLicenseRecoveryMailerError(e))
              )
            )
        }

        return {
          object: "forgotLicense" as const,
          email: payload.email,
          message: forgotLicenseMessage,
        } satisfies ForgotLicenseResponse
      }).pipe(Effect.withSpan("LicenseHandler.forgotLicense"))
    )

    .handle("submitFeedback", ({ payload }) =>
      Effect.gen(function* () {
        yield* Effect.annotateCurrentSpan({
          email: payload.Email,
          licenseKey: payload.LicenseKey ?? "none",
        })

        const repo = yield* LicenseRepository
        const mailer = yield* Mailer
        const submission = yield* repo.createFeedbackSubmission({
          id: crypto.randomUUID(),
          name: payload.Name,
          email: payload.Email,
          message: payload.Message,
          ...(payload.LicenseKey ? { licenseKey: payload.LicenseKey } : {}),
          ...(payload.DeviceID ? { deviceId: payload.DeviceID } : {}),
          ...(payload.DeviceName ? { deviceName: payload.DeviceName } : {}),
          ...(payload.DeviceModel ? { deviceModel: payload.DeviceModel } : {}),
          ...(payload.OSVersion ? { osVersion: payload.OSVersion } : {}),
          ...(payload.AppVersion ? { appVersion: payload.AppVersion } : {}),
          isDemoMode: payload.IsDemoMode,
          ...(payload.Subscription ? { subscription: payload.Subscription } : {}),
        })

        const emailResult = yield* Effect.either(
          mailer.sendFeedbackEmail({
            to: feedbackRecipient,
            replyTo: payload.Email,
            name: payload.Name,
            email: payload.Email,
            message: payload.Message,
            ...(payload.LicenseKey ? { licenseKey: payload.LicenseKey } : {}),
            ...(payload.DeviceID ? { deviceId: payload.DeviceID } : {}),
            ...(payload.DeviceName ? { deviceName: payload.DeviceName } : {}),
            ...(payload.DeviceModel ? { deviceModel: payload.DeviceModel } : {}),
            ...(payload.OSVersion ? { osVersion: payload.OSVersion } : {}),
            ...(payload.AppVersion ? { appVersion: payload.AppVersion } : {}),
            isDemoMode: payload.IsDemoMode,
            ...(payload.Subscription ? { subscription: payload.Subscription } : {}),
          })
        )

        if (emailResult._tag === "Right") {
          yield* repo
            .markFeedbackEmailed({ id: submission.id })
            .pipe(Effect.catchAll(() => Effect.void))
        } else {
          const message = stringifyMailerFailure(
            emailResult.left.message || "Feedback email send failed.",
            emailResult.left.cause
          )
          yield* repo
            .markFeedbackEmailFailed({
              id: submission.id,
              error: message,
            })
            .pipe(Effect.catchAll(() => Effect.void))
          yield* Effect.sync(() => {
            console.error("Feedback email send failed", {
              email: payload.Email,
              licenseKey: payload.LicenseKey,
              feedbackId: submission.id,
              message,
              cause: emailResult.left.cause,
            })
          })
        }

        return {
          object: "feedbackSubmission" as const,
          id: submission.id,
          emailSent: emailResult._tag === "Right",
          createdAt: submission.createdAt,
          message: emailResult._tag === "Right" ? feedbackAcceptedMessage : feedbackSavedMessage,
        } satisfies FeedbackResponse
      }).pipe(Effect.withSpan("LicenseHandler.submitFeedback"))
    )

    .handle("grantLicense", ({ headers, payload }) =>
      Effect.gen(function* () {
        yield* Effect.annotateCurrentSpan({ email: payload.email })

        const adminAuth = yield* AdminAuth
        yield* adminAuth.verifyAuthorization(headers.authorization)

        const generator = yield* LicenseKeyGenerator
        const repo = yield* LicenseRepository

        const granted = yield* createUniqueLicense<GrantLicenseResponse>(
          () => generator.generate(),
          (licenseKey) =>
            repo.createGrantedLicense({
              email: payload.email,
              licenseKey,
            })
        )

        if (payload.sendEmail) {
          const emailRetry = yield* sendActivationEmailForLicense({
            licenseKey: granted.licenseKey,
            email: granted.email,
            stripeCheckoutSessionId: null,
            stripeMode: null,
          })

          return {
            ...granted,
            emailSent: emailRetry.emailSent,
          }
        }

        return {
          ...granted,
          emailSent: payload.sendEmail,
        }
      }).pipe(Effect.withSpan("LicenseHandler.grantLicense"))
    )

    .handle("retryActivationEmail", ({ headers, payload }) =>
      Effect.gen(function* () {
        yield* Effect.annotateCurrentSpan({ licenseKey: payload.licenseKey })

        const adminAuth = yield* AdminAuth
        yield* adminAuth.verifyAuthorization(headers.authorization)

        const repo = yield* LicenseRepository
        const license = yield* repo.getByKey(payload.licenseKey)
        if (license.status !== "active") {
          return yield* Effect.fail(
            BadRequest.invalidPayload("Only active StarBar licenses can receive activation emails.")
          )
        }

        return yield* sendActivationEmailForLicense({
          licenseKey: license.licenseKey,
          email: license.purchaserEmail,
          stripeCheckoutSessionId: license.stripeCheckoutSessionId,
          stripeMode: license.stripeMode,
        })
      }).pipe(Effect.withSpan("LicenseHandler.retryActivationEmail"))
    )

    .handle("adminLicenses", ({ headers }) =>
      Effect.gen(function* () {
        const adminAuth = yield* AdminAuth
        yield* adminAuth.verifyAuthorization(headers.authorization)

        const repo = yield* LicenseRepository
        return yield* repo.listAdminLicenses()
      }).pipe(Effect.withSpan("LicenseHandler.adminLicenses"))
    )

    .handle("adminFeedback", ({ headers }) =>
      Effect.gen(function* () {
        const adminAuth = yield* AdminAuth
        yield* adminAuth.verifyAuthorization(headers.authorization)

        const repo = yield* LicenseRepository
        return yield* repo.listAdminFeedback()
      }).pipe(Effect.withSpan("LicenseHandler.adminFeedback"))
    )
)
