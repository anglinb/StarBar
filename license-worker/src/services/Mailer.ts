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

export type SentLicenseEmail = ActivationEmail | LicenseRecoveryEmail

export class MailerError extends Data.TaggedError("MailerError")<{
  readonly cause: unknown
  readonly message: string
}> {}

export interface MailerShape {
  readonly sendActivationEmail: (email: ActivationEmail) => Effect.Effect<void, MailerError>
  readonly sendLicenseRecoveryEmail: (
    email: LicenseRecoveryEmail
  ) => Effect.Effect<void, MailerError>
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

export class Mailer extends Effect.Service<Mailer>()("Mailer", {
  effect: Effect.sync(
    (): MailerShape => ({
      sendActivationEmail: () =>
        Effect.dieMessage("Mailer must be provided from the Worker environment."),
      sendLicenseRecoveryEmail: () =>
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
      })
    )
  }
}
