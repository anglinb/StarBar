import { HttpApiBuilder } from "@effect/platform"
import { Layer } from "effect"
import { Api } from "./api/Api"
import { Database } from "./db/Database"
import { LicenseHandlerLive } from "./handlers/LicenseHandler"
import { LicenseRepository } from "./repository/LicenseRepository"
import { AdminAuth } from "./services/AdminAuth"
import { LicenseKeyGenerator } from "./services/LicenseKeyGenerator"
import { LicenseStatusSigner } from "./services/LicenseStatusSigner"
import { Mailer } from "./services/Mailer"
import { StripeClient } from "./services/StripeClient"

export interface WorkerEnv {
  readonly ASSETS: Fetcher
  readonly DB: D1Database
  readonly SEND_LICENSE_EMAIL: SendEmail
  readonly ADMIN_API_TOKEN: string
  readonly STRIPE_SECRET_KEY?: string
  readonly STRIPE_TEST_SECRET_KEY?: string
  readonly STRIPE_LIVE_SECRET_KEY?: string
  readonly STRIPE_ANNUAL_PRICE_ID?: string
  readonly STRIPE_FOUNDERS_PRICE_ID?: string
  readonly STRIPE_FOUNDERS_COUPON_ID?: string
  readonly STRIPE_TEST_ANNUAL_PRICE_ID?: string
  readonly STRIPE_TEST_FOUNDERS_PRICE_ID?: string
  readonly STRIPE_TEST_FOUNDERS_COUPON_ID?: string
  readonly STRIPE_LIVE_ANNUAL_PRICE_ID?: string
  readonly STRIPE_LIVE_FOUNDERS_PRICE_ID?: string
  readonly STRIPE_LIVE_FOUNDERS_COUPON_ID?: string
  readonly STRIPE_CHECKOUT_SUCCESS_URL: string
  readonly STRIPE_CHECKOUT_CANCEL_URL: string
  readonly STRIPE_PORTAL_RETURN_URL?: string
  readonly STRIPE_WEBHOOK_SECRET?: string
  readonly STRIPE_TEST_WEBHOOK_SECRET?: string
  readonly STRIPE_LIVE_WEBHOOK_SECRET?: string
  readonly STRIPE_API_BASE_URL?: string
  readonly LICENSE_STATUS_SIGNING_PRIVATE_KEY: string
  readonly LICENSE_STATUS_SIGNING_KEY_ID: string
  readonly API_DOCS_PASSWORD: string
}

export const ApiHandlersLive = HttpApiBuilder.api(Api).pipe(Layer.provide(LicenseHandlerLive))

export const ApiLiveBase = ApiHandlersLive.pipe(Layer.provide(LicenseRepository.Default))

export const ApiLiveFromEnv = (env: WorkerEnv) =>
  ApiLiveBase.pipe(
    Layer.provide(Database.layer(env.DB)),
    Layer.provide(
      StripeClient.layer({
        test: {
          secretKey: env.STRIPE_TEST_SECRET_KEY ?? env.STRIPE_SECRET_KEY,
          annualPriceId: env.STRIPE_TEST_ANNUAL_PRICE_ID ?? env.STRIPE_ANNUAL_PRICE_ID ?? "",
          foundersPriceId:
            env.STRIPE_TEST_FOUNDERS_PRICE_ID ?? env.STRIPE_FOUNDERS_PRICE_ID ?? "",
          foundersCouponId:
            env.STRIPE_TEST_FOUNDERS_COUPON_ID ?? env.STRIPE_FOUNDERS_COUPON_ID,
        },
        live: {
          secretKey: env.STRIPE_LIVE_SECRET_KEY,
          annualPriceId: env.STRIPE_LIVE_ANNUAL_PRICE_ID ?? "",
          foundersPriceId: env.STRIPE_LIVE_FOUNDERS_PRICE_ID ?? "",
          foundersCouponId: env.STRIPE_LIVE_FOUNDERS_COUPON_ID,
        },
        checkoutSuccessUrl: env.STRIPE_CHECKOUT_SUCCESS_URL,
        checkoutCancelUrl: env.STRIPE_CHECKOUT_CANCEL_URL,
        ...(env.STRIPE_PORTAL_RETURN_URL ? { portalReturnUrl: env.STRIPE_PORTAL_RETURN_URL } : {}),
        ...(env.STRIPE_API_BASE_URL ? { apiBaseUrl: env.STRIPE_API_BASE_URL } : {}),
      })
    ),
    Layer.provide(AdminAuth.layer(env.ADMIN_API_TOKEN)),
    Layer.provide(
      LicenseStatusSigner.layer({
        privateKeyPem: env.LICENSE_STATUS_SIGNING_PRIVATE_KEY,
        keyId: env.LICENSE_STATUS_SIGNING_KEY_ID,
      })
    ),
    Layer.provide(Mailer.layer(env.SEND_LICENSE_EMAIL)),
    Layer.provide(LicenseKeyGenerator.Default)
  )
