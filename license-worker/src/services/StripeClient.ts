import { Data, Effect, Layer, Schema } from "effect"
import { BadRequest } from "../api/errors"
import {
  EmailAddress,
  type CheckoutPlan,
  type CreateCheckoutSessionResponse,
  type CreateManageSessionResponse,
  type LicenseSubscriptionInfo,
  type SubscriptionStatus,
  type StripeMode,
} from "../api/schemas/License"

export interface CheckoutSession {
  readonly id: string
  readonly email: EmailAddress
  readonly stripeMode: StripeMode
}

export interface CreateCheckoutSessionParams {
  readonly plan: CheckoutPlan
  readonly email?: EmailAddress
  readonly stripeMode: StripeMode
}

export class StripeClientError extends Data.TaggedError("StripeClientError")<{
  readonly cause: unknown
  readonly message: string
  readonly status?: number
}> {}

export interface StripeClientShape {
  readonly createCheckoutSession: (
    params: CreateCheckoutSessionParams
  ) => Effect.Effect<CreateCheckoutSessionResponse, StripeClientError>
  readonly fetchCheckoutSession: (
    params: FetchCheckoutSessionParams
  ) => Effect.Effect<CheckoutSession, StripeClientError | BadRequest>
  readonly fetchSubscriptionInfo: (
    params: FetchCheckoutSessionParams
  ) => Effect.Effect<LicenseSubscriptionInfo, StripeClientError>
  readonly createManageSession: (
    params: FetchCheckoutSessionParams
  ) => Effect.Effect<CreateManageSessionResponse, StripeClientError | BadRequest>
}

export interface FetchCheckoutSessionParams {
  readonly sessionId: string
  readonly stripeMode?: StripeMode
}

interface StripeModeOptions {
  readonly secretKey: string | undefined
  readonly annualPriceId: string
  readonly foundersPriceId: string
  readonly foundersCouponId?: string | undefined
}

interface StripeLayerOptions {
  readonly test: StripeModeOptions
  readonly live: StripeModeOptions
  readonly checkoutSuccessUrl: string
  readonly checkoutCancelUrl: string
  readonly portalReturnUrl?: string
  readonly apiBaseUrl?: string
}

const stripeManagedPaymentsApiVersion = "2026-03-04.preview"

export const stripeModeFromCheckoutSessionId = (sessionId: string): StripeMode =>
  sessionId.startsWith("cs_test_") ? "test" : "live"

const isRecord = (value: unknown): value is Record<string, unknown> =>
  typeof value === "object" && value !== null

const getObjectId = (value: unknown) => {
  if (typeof value === "string" && value.length > 0) return value
  if (isRecord(value) && typeof value.id === "string" && value.id.length > 0) return value.id
  return null
}

const getExpandedCheckoutSessionUrl = (apiBaseUrl: string, sessionId: string) => {
  const query = new URLSearchParams()
  query.append("expand[]", "customer")
  query.append("expand[]", "subscription")
  query.append("expand[]", "line_items.data.price.product")
  return `${apiBaseUrl}/v1/checkout/sessions/${encodeURIComponent(sessionId)}?${query}`
}

const currencyFormatter = (currency: string) =>
  new Intl.NumberFormat("en-US", {
    style: "currency",
    currency: currency.toUpperCase(),
  })

const formatPrice = (amount: number | null, currency: string, interval: string | null) => {
  if (amount === null) return interval === null ? "Paid once" : `Per ${interval}`

  const formatted = currencyFormatter(currency).format(amount / 100)
  if (interval === null) return `${formatted} one-time`
  if (interval === "year") return `${formatted}/year`
  if (interval === "month") return `${formatted}/month`
  return `${formatted}/${interval}`
}

const timestampToIso = (timestamp: unknown) =>
  typeof timestamp === "number" ? new Date(timestamp * 1_000).toISOString() : null

const hasIsoDateExpired = (date: string | null) => {
  if (date === null) return false
  const timestamp = Date.parse(date)
  return Number.isFinite(timestamp) && timestamp <= Date.now()
}

const subscriptionStatusForStripeSubscription = (
  subscription: Record<string, unknown> | undefined,
  accessUntil: string | null,
  hasScheduledCancellation: boolean
): SubscriptionStatus => {
  const stripeStatus = typeof subscription?.status === "string" ? subscription.status : null
  if (hasIsoDateExpired(accessUntil)) return "expired"

  if (stripeStatus === "active" || stripeStatus === "trialing" || stripeStatus === "past_due") {
    return hasScheduledCancellation ? "scheduledCancellation" : "active"
  }

  if (
    stripeStatus === "canceled" ||
    stripeStatus === "unpaid" ||
    stripeStatus === "incomplete" ||
    stripeStatus === "incomplete_expired"
  ) {
    return "expired"
  }

  return "unknown"
}

const extractSubscriptionInfo = (session: Record<string, unknown>): LicenseSubscriptionInfo => {
  const lineItems =
    isRecord(session.line_items) && Array.isArray(session.line_items.data)
      ? session.line_items.data
      : []
  const lineItem = lineItems.find(isRecord)
  const price = isRecord(lineItem?.price) ? lineItem.price : undefined
  const product = isRecord(price?.product) ? price.product : undefined
  const recurring = isRecord(price?.recurring) ? price.recurring : undefined
  const subscription = isRecord(session.subscription) ? session.subscription : undefined
  const isSubscription = session.mode === "subscription" || subscription !== undefined

  const amount =
    typeof price?.unit_amount === "number"
      ? price.unit_amount
      : typeof session.amount_total === "number"
        ? session.amount_total
        : null
  const currency =
    typeof price?.currency === "string"
      ? price.currency
      : typeof session.currency === "string"
        ? session.currency
        : "usd"
  const interval = typeof recurring?.interval === "string" ? recurring.interval : null
  const currentPeriodEnd = timestampToIso(subscription?.current_period_end)
  const cancelAt = timestampToIso(subscription?.cancel_at)
  const accessUntil = cancelAt ?? currentPeriodEnd
  const hasScheduledCancellation =
    subscription?.cancel_at_period_end === true || cancelAt !== null
  const subscriptionStatus = subscriptionStatusForStripeSubscription(
    subscription,
    accessUntil,
    hasScheduledCancellation
  )

  return {
    status: isSubscription ? subscriptionStatus : "lifetime",
    planName:
      (typeof price?.nickname === "string" && price.nickname) ||
      (typeof product?.name === "string" && product.name) ||
      (typeof lineItem?.description === "string" && lineItem.description) ||
      (isSubscription ? "StarBar Annual" : "StarBar Lifetime"),
    pricing: formatPrice(amount, currency, interval),
    nextRenewalAt: isSubscription ? accessUntil : null,
    isLifetime: !isSubscription,
    manageAvailable: getObjectId(session.customer) !== null,
  }
}

export class StripeClient extends Effect.Service<StripeClient>()("StripeClient", {
  effect: Effect.sync(
    (): StripeClientShape => ({
      createCheckoutSession: () =>
        Effect.dieMessage("StripeClient must be provided from the Worker environment."),
      fetchCheckoutSession: () =>
        Effect.dieMessage("StripeClient must be provided from the Worker environment."),
      fetchSubscriptionInfo: () =>
        Effect.dieMessage("StripeClient must be provided from the Worker environment."),
      createManageSession: () =>
        Effect.dieMessage("StripeClient must be provided from the Worker environment."),
    })
  ),
}) {
  static layer(options: StripeLayerOptions) {
    const apiBaseUrl = options.apiBaseUrl ?? "https://api.stripe.com"
    const portalReturnUrl = options.portalReturnUrl ?? "https://starbar.app"
    const configForMode = Effect.fn("StripeClient.configForMode")(function* (
      stripeMode: StripeMode
    ) {
      const config = options[stripeMode]
      if (!config.secretKey || config.secretKey.trim().length === 0) {
        return yield* Effect.fail(
          new StripeClientError({
            cause: new Error(`${stripeMode} Stripe secret key is not configured`),
            message: `Stripe ${stripeMode} mode is not configured.`,
          })
        )
      }

      return config
    })

    return Layer.succeed(
      StripeClient,
      StripeClient.make({
        createCheckoutSession: Effect.fn("StripeClient.createCheckoutSession")(function* (
          params: CreateCheckoutSessionParams
        ) {
          const config = yield* configForMode(params.stripeMode)
          const priceId = params.plan === "annual" ? config.annualPriceId : config.foundersPriceId
          if (priceId.trim().length === 0) {
            return yield* Effect.fail(
              new StripeClientError({
                cause: new Error(`${params.stripeMode} ${params.plan} price id is not configured`),
                message: `Stripe ${params.stripeMode} ${params.plan} Price ID is not configured.`,
              })
            )
          }
          const mode = params.plan === "annual" ? "subscription" : "payment"
          const foundersCouponId =
            params.plan === "founders" ? config.foundersCouponId?.trim() ?? "" : ""

          const body = new URLSearchParams()
          body.set("mode", mode)
          body.set("line_items[0][price]", priceId)
          body.set("line_items[0][quantity]", "1")
          body.set("success_url", options.checkoutSuccessUrl)
          body.set("cancel_url", options.checkoutCancelUrl)
          body.set("managed_payments[enabled]", "true")
          if (foundersCouponId.length > 0) {
            body.set("discounts[0][coupon]", foundersCouponId)
          } else {
            body.set("allow_promotion_codes", "true")
          }
          body.set("metadata[product]", "starbar")
          body.set("metadata[plan]", params.plan)
          body.set("metadata[stripeMode]", params.stripeMode)

          if (params.email) {
            body.set("customer_email", params.email)
          }

          const response = yield* Effect.tryPromise({
            try: () =>
              fetch(`${apiBaseUrl}/v1/checkout/sessions`, {
                method: "POST",
                headers: {
                  Authorization: `Bearer ${config.secretKey}`,
                  Accept: "application/json",
                  "Content-Type": "application/x-www-form-urlencoded",
                  "Stripe-Version": stripeManagedPaymentsApiVersion,
                },
                body,
              }),
            catch: (cause) =>
              new StripeClientError({
                cause,
                message: "Could not reach Stripe Checkout Session API.",
              }),
          })

          if (!response.ok) {
            const body = yield* Effect.promise(() => response.text()).pipe(
              Effect.catchAll(() => Effect.succeed(""))
            )

            return yield* Effect.fail(
              new StripeClientError({
                cause: body,
                message: `Stripe returned HTTP ${response.status} while creating a Checkout Session.`,
                status: response.status,
              })
            )
          }

          const json = yield* Effect.tryPromise({
            try: () => response.json() as Promise<Record<string, unknown>>,
            catch: (cause) =>
              new StripeClientError({
                cause,
                message: "Stripe returned an invalid JSON response.",
              }),
          })

          if (typeof json.id !== "string" || typeof json.url !== "string") {
            return yield* Effect.fail(
              new StripeClientError({
                cause: json,
                message: "Stripe Checkout Session response did not include an id and url.",
              })
            )
          }

          return {
            object: "checkoutSession" as const,
            plan: params.plan,
            stripeMode: params.stripeMode,
            stripeCheckoutSessionId: json.id,
            url: json.url,
          }
        }),

        fetchCheckoutSession: Effect.fn("StripeClient.fetchCheckoutSession")(function* (
          params: FetchCheckoutSessionParams
        ) {
          const sessionId = params.sessionId
          const stripeMode = params.stripeMode ?? stripeModeFromCheckoutSessionId(sessionId)
          const config = yield* configForMode(stripeMode)
          const url = `${apiBaseUrl}/v1/checkout/sessions/${encodeURIComponent(sessionId)}`

          const response = yield* Effect.tryPromise({
            try: () =>
              fetch(url, {
                headers: {
                  Authorization: `Bearer ${config.secretKey}`,
                  Accept: "application/json",
                },
              }),
            catch: (cause) =>
              new StripeClientError({
                cause,
                message: "Could not reach Stripe Checkout Session API.",
              }),
          })

          if (!response.ok) {
            const body = yield* Effect.promise(() => response.text()).pipe(
              Effect.catchAll(() => Effect.succeed(""))
            )

            return yield* Effect.fail(
              new StripeClientError({
                cause: body,
                message: `Stripe returned HTTP ${response.status} for Checkout Session ${sessionId}.`,
                status: response.status,
              })
            )
          }

          const json = yield* Effect.tryPromise({
            try: () => response.json() as Promise<Record<string, unknown>>,
            catch: (cause) =>
              new StripeClientError({
                cause,
                message: "Stripe returned an invalid JSON response.",
              }),
          })

          if (json.status !== "complete" || json.payment_status !== "paid") {
            return yield* Effect.fail(
              BadRequest.invalidPayload(
                "The Stripe Checkout Session is not complete and paid yet."
              )
            )
          }

          const customerDetails = json.customer_details as Record<string, unknown> | undefined
          const email = customerDetails?.email ?? json.customer_email

          if (typeof email !== "string") {
            return yield* Effect.fail(
              BadRequest.invalidPayload(
                "The Stripe Checkout Session does not contain a customer email address."
              )
            )
          }

          const decodedEmail = yield* Effect.either(Schema.decodeUnknown(EmailAddress)(email))
          if (decodedEmail._tag === "Left") {
            return yield* Effect.fail(
              BadRequest.invalidPayload(
                "The Stripe Checkout Session customer email address is not valid."
              )
            )
          }

          return { id: sessionId, email: decodedEmail.right, stripeMode }
        }),

        fetchSubscriptionInfo: Effect.fn("StripeClient.fetchSubscriptionInfo")(function* (
          params: FetchCheckoutSessionParams
        ) {
          const sessionId = params.sessionId
          const stripeMode = params.stripeMode ?? stripeModeFromCheckoutSessionId(sessionId)
          const config = yield* configForMode(stripeMode)
          const response = yield* Effect.tryPromise({
            try: () =>
              fetch(getExpandedCheckoutSessionUrl(apiBaseUrl, sessionId), {
                headers: {
                  Authorization: `Bearer ${config.secretKey}`,
                  Accept: "application/json",
                },
              }),
            catch: (cause) =>
              new StripeClientError({
                cause,
                message: "Could not reach Stripe Checkout Session API.",
              }),
          })

          if (!response.ok) {
            const body = yield* Effect.promise(() => response.text()).pipe(
              Effect.catchAll(() => Effect.succeed(""))
            )

            return yield* Effect.fail(
              new StripeClientError({
                cause: body,
                message: `Stripe returned HTTP ${response.status} for Checkout Session ${sessionId}.`,
                status: response.status,
              })
            )
          }

          const json = yield* Effect.tryPromise({
            try: () => response.json() as Promise<Record<string, unknown>>,
            catch: (cause) =>
              new StripeClientError({
                cause,
                message: "Stripe returned an invalid JSON response.",
              }),
          })

          return extractSubscriptionInfo(json)
        }),

        createManageSession: Effect.fn("StripeClient.createManageSession")(function* (
          params: FetchCheckoutSessionParams
        ) {
          const sessionId = params.sessionId
          const stripeMode = params.stripeMode ?? stripeModeFromCheckoutSessionId(sessionId)
          const config = yield* configForMode(stripeMode)
          const checkoutResponse = yield* Effect.tryPromise({
            try: () =>
              fetch(getExpandedCheckoutSessionUrl(apiBaseUrl, sessionId), {
                headers: {
                  Authorization: `Bearer ${config.secretKey}`,
                  Accept: "application/json",
                },
              }),
            catch: (cause) =>
              new StripeClientError({
                cause,
                message: "Could not reach Stripe Checkout Session API.",
              }),
          })

          if (!checkoutResponse.ok) {
            const body = yield* Effect.promise(() => checkoutResponse.text()).pipe(
              Effect.catchAll(() => Effect.succeed(""))
            )

            return yield* Effect.fail(
              new StripeClientError({
                cause: body,
                message: `Stripe returned HTTP ${checkoutResponse.status} for Checkout Session ${sessionId}.`,
                status: checkoutResponse.status,
              })
            )
          }

          const checkoutSession = yield* Effect.tryPromise({
            try: () => checkoutResponse.json() as Promise<Record<string, unknown>>,
            catch: (cause) =>
              new StripeClientError({
                cause,
                message: "Stripe returned an invalid JSON response.",
              }),
          })
          const customerId = getObjectId(checkoutSession.customer)
          if (!customerId) {
            return yield* Effect.fail(
              BadRequest.invalidPayload("This license does not have a Stripe customer to manage.")
            )
          }

          const body = new URLSearchParams()
          body.set("customer", customerId)
          body.set("return_url", portalReturnUrl)

          const portalResponse = yield* Effect.tryPromise({
            try: () =>
              fetch(`${apiBaseUrl}/v1/billing_portal/sessions`, {
                method: "POST",
                headers: {
                  Authorization: `Bearer ${config.secretKey}`,
                  Accept: "application/json",
                  "Content-Type": "application/x-www-form-urlencoded",
                },
                body,
              }),
            catch: (cause) =>
              new StripeClientError({
                cause,
                message: "Could not reach Stripe Billing Portal API.",
              }),
          })

          if (!portalResponse.ok) {
            const responseBody = yield* Effect.promise(() => portalResponse.text()).pipe(
              Effect.catchAll(() => Effect.succeed(""))
            )

            return yield* Effect.fail(
              new StripeClientError({
                cause: responseBody,
                message: `Stripe returned HTTP ${portalResponse.status} while creating a Billing Portal Session.`,
                status: portalResponse.status,
              })
            )
          }

          const portalSession = yield* Effect.tryPromise({
            try: () => portalResponse.json() as Promise<Record<string, unknown>>,
            catch: (cause) =>
              new StripeClientError({
                cause,
                message: "Stripe returned an invalid JSON response.",
              }),
          })

          if (typeof portalSession.url !== "string" || portalSession.url.length === 0) {
            return yield* Effect.fail(
              new StripeClientError({
                cause: portalSession,
                message: "Stripe Billing Portal Session response did not include a url.",
              })
            )
          }

          return {
            object: "subscriptionManageSession" as const,
            url: portalSession.url,
          }
        }),
      })
    )
  }

  static test(session: CheckoutSession) {
    return Layer.succeed(
      StripeClient,
      StripeClient.make({
        createCheckoutSession: (params) => {
          const sessionId =
            params.stripeMode === "live" ? "cs_live_checkout" : "cs_test_checkout"

          return Effect.succeed({
            object: "checkoutSession" as const,
            plan: params.plan,
            stripeMode: params.stripeMode,
            stripeCheckoutSessionId: sessionId,
            url: `https://checkout.stripe.com/c/pay/${sessionId}`,
          })
        },
        fetchCheckoutSession: (params) =>
          Effect.succeed({
            ...session,
            stripeMode: params.stripeMode ?? session.stripeMode,
          }),
        fetchSubscriptionInfo: () =>
          Effect.succeed({
            status: "active" as const,
            planName: "StarBar Annual",
            pricing: "$19.00/year",
            nextRenewalAt: "2027-06-03T00:00:00.000Z",
            isLifetime: false,
            manageAvailable: true,
          }),
        createManageSession: () =>
          Effect.succeed({
            object: "subscriptionManageSession" as const,
            url: "https://billing.stripe.com/session/test",
          }),
      })
    )
  }
}
