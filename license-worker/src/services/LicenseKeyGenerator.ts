import { Effect, Layer } from "effect"
import { type LicenseKey } from "../api/schemas/License"

const alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

const randomToken = (length: number) => {
  const bytes = new Uint8Array(length)
  crypto.getRandomValues(bytes)
  return Array.from(bytes, (byte) => alphabet[byte % alphabet.length]).join("")
}

export class LicenseKeyGenerator extends Effect.Service<LicenseKeyGenerator>()(
  "LicenseKeyGenerator",
  {
    effect: Effect.sync(() => ({
      generate: Effect.fn("LicenseKeyGenerator.generate")(function* () {
        const parts = [randomToken(4), randomToken(4), randomToken(4), randomToken(4)]
        return `STARBAR-${parts.join("-")}` as LicenseKey
      }),
    })),
  }
) {
  static layer(key: LicenseKey) {
    return Layer.succeed(
      LicenseKeyGenerator,
      LicenseKeyGenerator.make({
        generate: () => Effect.succeed(key),
      })
    )
  }
}
