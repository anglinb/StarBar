import { Data, Effect, Layer } from "effect"
import { type EmailAddress, type LicenseKey } from "../api/schemas/License"

export interface ActivationEmail {
  readonly to: EmailAddress
  readonly licenseKey: LicenseKey
  readonly manageSubscriptionUrl?: string
}

export interface LicenseRecoveryEmail {
  readonly to: EmailAddress
  readonly licenseKeys: readonly LicenseKey[]
}

export interface FeedbackEmail {
  readonly to: EmailAddress
  readonly replyTo: EmailAddress
  readonly name: string
  readonly email: EmailAddress
  readonly message: string
  readonly licenseKey?: LicenseKey
  readonly deviceId?: string
  readonly deviceName?: string
  readonly deviceModel?: string
  readonly osVersion?: string
  readonly appVersion?: string
  readonly isDemoMode: boolean
  readonly subscription?: {
    readonly status: string
    readonly planName: string
    readonly pricing: string
    readonly nextRenewalAt: string | null
    readonly isLifetime: boolean
    readonly manageAvailable: boolean
  }
}

export type SentLicenseEmail = ActivationEmail | LicenseRecoveryEmail | FeedbackEmail

export class MailerError extends Data.TaggedError("MailerError")<{
  readonly cause: unknown
  readonly message: string
}> {}

export interface MailerShape {
  readonly sendActivationEmail: (email: ActivationEmail) => Effect.Effect<void, MailerError>
  readonly sendLicenseRecoveryEmail: (
    email: LicenseRecoveryEmail
  ) => Effect.Effect<void, MailerError>
  readonly sendFeedbackEmail: (email: FeedbackEmail) => Effect.Effect<void, MailerError>
}

const activationEmail = (email: ActivationEmail) => ({
  to: email.to,
  from: { email: "support@starbar.app", name: "StarBar Support" },
  replyTo: "support@starbar.app",
  subject: "Your StarBar license key",
  text: [
    "Thanks for purchasing StarBar.",
    "",
    `Your license key is: ${email.licenseKey}`,
    "",
    "Open StarBar, choose Enter License Key, and paste this key to activate your device.",
    "",
    "If you need help, reply to this email or contact support@starbar.app.",
    "",
    ...(email.manageSubscriptionUrl
      ? [
          "Manage your Stripe subscription:",
          email.manageSubscriptionUrl,
          "",
        ]
      : []),
    "StarBar Support",
  ].join("\r\n")
})

const licenseRecoveryEmail = (email: LicenseRecoveryEmail) => ({
  to: email.to,
  from: { email: "support@starbar.app", name: "StarBar Support" },
  replyTo: "support@starbar.app",
  subject: email.licenseKeys.length === 1 ? "Your StarBar license key" : "Your StarBar license keys",
  text: [
    "You asked to recover your StarBar license.",
    "",
    email.licenseKeys.length === 1 ? "Your license key is:" : "Your license keys are:",
    ...email.licenseKeys.map((licenseKey) => `- ${licenseKey}`),
    "",
    "Open StarBar, choose Enter License Key, and paste your key to activate your device.",
    "",
    "If you did not request this email, you can ignore it.",
    "",
    "StarBar Support",
  ].join("\r\n")
})

const feedbackContextLines = (email: FeedbackEmail) =>
  [
    ["Name", email.name],
    ["Email", email.email],
    ["License key", email.licenseKey ?? "Not provided"],
    ["Device ID", email.deviceId ?? "Not provided"],
    ["Device name", email.deviceName ?? "Not provided"],
    ["Device model", email.deviceModel ?? "Not provided"],
    ["OS version", email.osVersion ?? "Not provided"],
    ["App version", email.appVersion ?? "Not provided"],
    ["Demo mode", email.isDemoMode ? "Yes" : "No"],
    ["Subscription status", email.subscription?.status ?? "Not provided"],
    ["Subscription plan", email.subscription?.planName ?? "Not provided"],
    ["Subscription pricing", email.subscription?.pricing ?? "Not provided"],
    ["Subscription renewal", email.subscription?.nextRenewalAt ?? "Not provided"],
    ["Lifetime", email.subscription ? (email.subscription.isLifetime ? "Yes" : "No") : "Not provided"],
    ["Manage available", email.subscription ? (email.subscription.manageAvailable ? "Yes" : "No") : "Not provided"],
  ].map(([label, value]) => `${label}: ${value}`)

const feedbackEmail = (email: FeedbackEmail) => ({
  to: email.to,
  from: { email: "support@starbar.app", name: "StarBar Feedback" },
  replyTo: email.replyTo,
  subject: `StarBar feedback from ${email.name}`,
  text: [
    `Feedback from ${email.name} (${email.email})`,
    "",
    email.message,
    "",
    "Context",
    "-------",
    ...feedbackContextLines(email),
  ].join("\r\n")
})

export class Mailer extends Effect.Service<Mailer>()("Mailer", {
  effect: Effect.sync(
    (): MailerShape => ({
      sendActivationEmail: () =>
        Effect.dieMessage("Mailer must be provided from the Worker environment."),
      sendLicenseRecoveryEmail: () =>
        Effect.dieMessage("Mailer must be provided from the Worker environment."),
      sendFeedbackEmail: () =>
        Effect.dieMessage("Mailer must be provided from the Worker environment."),
    })
  ),
}) {
  static layer(binding: SendEmail) {
    return Layer.succeed(
      Mailer,
      Mailer.make({
        sendActivationEmail: Effect.fn("Mailer.sendActivationEmail")(function* (
          email: ActivationEmail
        ) {
          yield* Effect.tryPromise({
            try: () => binding.send(activationEmail(email)),
            catch: (cause) =>
              new MailerError({
                cause,
                message: `Could not send activation email to ${email.to}.`,
              }),
          })
        }),
        sendLicenseRecoveryEmail: Effect.fn("Mailer.sendLicenseRecoveryEmail")(function* (
          email: LicenseRecoveryEmail
        ) {
          yield* Effect.tryPromise({
            try: () => binding.send(licenseRecoveryEmail(email)),
            catch: (cause) =>
              new MailerError({
                cause,
                message: `Could not send license recovery email to ${email.to}.`,
              }),
          })
        }),
        sendFeedbackEmail: Effect.fn("Mailer.sendFeedbackEmail")(function* (
          email: FeedbackEmail
        ) {
          yield* Effect.tryPromise({
            try: () => binding.send(feedbackEmail(email)),
            catch: (cause) =>
              new MailerError({
                cause,
                message: `Could not send feedback email from ${email.email}.`,
              }),
          })
        }),
      })
    )
  }

  static test(sent: SentLicenseEmail[]) {
    return Layer.succeed(
      Mailer,
      Mailer.make({
        sendActivationEmail: (email: ActivationEmail) =>
          Effect.sync(() => {
            sent.push(email)
          }),
        sendLicenseRecoveryEmail: (email: LicenseRecoveryEmail) =>
          Effect.sync(() => {
            sent.push(email)
          }),
        sendFeedbackEmail: (email: FeedbackEmail) =>
          Effect.sync(() => {
            sent.push(email)
          }),
      })
    )
  }
}
