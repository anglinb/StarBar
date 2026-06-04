import { Data, Effect, Layer } from "effect"
import {
  type LicenseStatusResponse,
  type UnsignedLicenseStatusResponse,
} from "../api/schemas/License"

export const licenseStatusSignatureAlgorithm = "ECDSA_P256_SHA256" as const
export const licenseStatusSignatureVersion = "starbar-license-status.v1"

export class LicenseStatusSigningError extends Data.TaggedError("LicenseStatusSigningError")<{
  readonly cause: unknown
  readonly message: string
}> {}

export interface LicenseStatusSignerShape {
  readonly sign: (
    response: UnsignedLicenseStatusResponse
  ) => Effect.Effect<LicenseStatusResponse, LicenseStatusSigningError>
}

interface LicenseStatusSignerLayerOptions {
  readonly privateKeyPem: string
  readonly keyId: string
  readonly now?: () => string
}

const textEncoder = new TextEncoder()

const byteLength = (value: string) => textEncoder.encode(value).byteLength

const field = (name: string, value: string) => `${name}:${byteLength(value)}:${value}`

export const makeLicenseStatusSigningPayload = (
  response: UnsignedLicenseStatusResponse,
  signature: Pick<LicenseStatusResponse["signature"], "keyId" | "signedAt">
) =>
  [
    licenseStatusSignatureVersion,
    field("keyId", signature.keyId),
    field("signedAt", signature.signedAt),
    field("object", response.object),
    field("status", response.status),
    field("licenseKey", response.licenseKey),
    field("deviceId", response.deviceId),
    field("message", response.message),
    field("activatedAt", response.activatedAt ?? ""),
    field("lastCheckedAt", response.lastCheckedAt ?? ""),
    field("subscriptionStatus", response.subscription.status),
    field("subscriptionPlanName", response.subscription.planName),
    field("subscriptionPricing", response.subscription.pricing),
    field("subscriptionNextRenewalAt", response.subscription.nextRenewalAt ?? ""),
    field("subscriptionIsLifetime", String(response.subscription.isLifetime)),
    field("subscriptionManageAvailable", String(response.subscription.manageAvailable)),
  ].join("\n")

const pemToDer = (pem: string) => {
  const base64 = pem
    .replace(/-----BEGIN PRIVATE KEY-----/g, "")
    .replace(/-----END PRIVATE KEY-----/g, "")
    .replace(/\s+/g, "")

  const binary = atob(base64)
  const bytes = new Uint8Array(binary.length)
  for (let index = 0; index < binary.length; index += 1) {
    bytes[index] = binary.charCodeAt(index)
  }

  return bytes.buffer
}

const base64UrlEncode = (bytes: Uint8Array) => {
  const chunkSize = 0x8000
  let binary = ""
  for (let index = 0; index < bytes.length; index += chunkSize) {
    binary += String.fromCharCode(...bytes.subarray(index, index + chunkSize))
  }

  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "")
}

const importSigningKey = (privateKeyPem: string) =>
  crypto.subtle.importKey(
    "pkcs8",
    pemToDer(privateKeyPem),
    {
      name: "ECDSA",
      namedCurve: "P-256",
    },
    false,
    ["sign"]
  )

export class LicenseStatusSigner extends Effect.Service<LicenseStatusSigner>()(
  "LicenseStatusSigner",
  {
    effect: Effect.sync(
      (): LicenseStatusSignerShape => ({
        sign: () =>
          Effect.dieMessage("LicenseStatusSigner must be provided from the Worker environment."),
      })
    ),
  }
) {
  static layer(options: LicenseStatusSignerLayerOptions) {
    const now = options.now ?? (() => new Date().toISOString())
    let signingKey: Promise<CryptoKey> | undefined

    return Layer.succeed(
      LicenseStatusSigner,
      LicenseStatusSigner.make({
        sign: Effect.fn("LicenseStatusSigner.sign")(function* (
          response: UnsignedLicenseStatusResponse
        ) {
          const signedAt = now()
          const signingPayload = makeLicenseStatusSigningPayload(response, {
            keyId: options.keyId,
            signedAt,
          })

          const signature = yield* Effect.tryPromise({
            try: async () => {
              signingKey ??= importSigningKey(options.privateKeyPem)
              const key = await signingKey
              const signed = await crypto.subtle.sign(
                { name: "ECDSA", hash: "SHA-256" },
                key,
                textEncoder.encode(signingPayload)
              )
              return base64UrlEncode(new Uint8Array(signed))
            },
            catch: (cause) =>
              new LicenseStatusSigningError({
                cause,
                message: "Could not sign the license status response.",
              }),
          })

          return {
            ...response,
            signature: {
              algorithm: licenseStatusSignatureAlgorithm,
              keyId: options.keyId,
              signedAt,
              value: signature,
            },
          } satisfies LicenseStatusResponse
        }),
      })
    )
  }

  static test() {
    return Layer.succeed(
      LicenseStatusSigner,
      LicenseStatusSigner.make({
        sign: (response) =>
          Effect.succeed({
            ...response,
            signature: {
              algorithm: licenseStatusSignatureAlgorithm,
              keyId: "test-license-status-key",
              signedAt: "2026-06-03T00:00:00.000Z",
              value: "test-signature",
            },
          }),
      })
    )
  }
}
