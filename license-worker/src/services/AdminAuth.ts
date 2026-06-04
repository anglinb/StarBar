import { Effect, Layer } from "effect"
import { Unauthorized } from "../api/errors"

export interface AdminAuthShape {
  readonly verifyAuthorization: (authorization: string) => Effect.Effect<void, Unauthorized>
}

const bearerPrefix = "Bearer "

export class AdminAuth extends Effect.Service<AdminAuth>()("AdminAuth", {
  effect: Effect.sync(
    (): AdminAuthShape => ({
      verifyAuthorization: () =>
        Effect.dieMessage("AdminAuth must be provided from the Worker environment."),
    })
  ),
}) {
  static layer(token: string) {
    return Layer.succeed(
      AdminAuth,
      AdminAuth.make({
        verifyAuthorization: Effect.fn("AdminAuth.verifyAuthorization")(function* (
          authorization: string
        ) {
          if (!authorization.startsWith(bearerPrefix)) {
            return yield* Effect.fail(Unauthorized.invalidAdminToken())
          }

          const provided = authorization.slice(bearerPrefix.length).trim()
          if (provided.length === 0 || provided !== token) {
            return yield* Effect.fail(Unauthorized.invalidAdminToken())
          }
        }),
      })
    )
  }
}
