import { Effect } from "effect"
import { afterEach, describe, expect, it, vi } from "vitest"
import { BadRequest } from "../api/errors"
import { type EmailAddress } from "../api/schemas/License"
import { StripeClient } from "./StripeClient"

afterEach(() => {
  vi.unstubAllGlobals()
})

describe("StripeClient", () => {
  const stripeLayer = StripeClient.layer({
    test: {
      secretKey: "sk_test_123",
      annualPriceId: "price_annual_123",
      foundersPriceId: "price_founders_123",
    },
    live: {
      secretKey: "sk_live_123",
      annualPriceId: "price_live_annual_123",
      foundersPriceId: "price_live_founders_123",
      foundersCouponId: "coupon_live_founders_50_off",
    },
    checkoutSuccessUrl:
      "https://starbar.app/purchase/success?session_id={CHECKOUT_SESSION_ID}",
    checkoutCancelUrl: "https://starbar.app/purchase?checkout=cancelled",
    apiBaseUrl: "https://api.stripe.test",
  })

  it("creates Checkout Sessions with Stripe-managed payment methods", async () => {
    const fetchMock = vi.fn(async (_url: string | URL | Request, _init?: RequestInit) =>
      Response.json({
        id: "cs_test_123",
        url: "https://checkout.stripe.com/c/pay/cs_test_123",
      })
    )
    vi.stubGlobal("fetch", fetchMock)

    const response = await Effect.runPromise(
      Effect.gen(function* () {
        const stripe = yield* StripeClient
        return yield* stripe.createCheckoutSession({
          plan: "annual",
          email: "buyer@example.com" as EmailAddress,
          stripeMode: "test",
        })
      }).pipe(Effect.provide(stripeLayer))
    )

    expect(response).toMatchObject({
      object: "checkoutSession",
      plan: "annual",
      stripeMode: "test",
      stripeCheckoutSessionId: "cs_test_123",
      url: "https://checkout.stripe.com/c/pay/cs_test_123",
    })

    expect(fetchMock).toHaveBeenCalledOnce()
    const [url, init] = fetchMock.mock.calls[0]!
    expect(url).toBe("https://api.stripe.test/v1/checkout/sessions")
    expect(init?.method).toBe("POST")
    expect(init?.headers).toMatchObject({
      Authorization: "Bearer sk_test_123",
      "Content-Type": "application/x-www-form-urlencoded",
      "Stripe-Version": "2026-03-04.preview",
    })

    const body = init?.body as URLSearchParams
    expect(body.get("mode")).toBe("subscription")
    expect(body.get("line_items[0][price]")).toBe("price_annual_123")
    expect(body.get("line_items[0][quantity]")).toBe("1")
    expect(body.get("success_url")).toBe(
      "https://starbar.app/purchase/success?session_id={CHECKOUT_SESSION_ID}"
    )
    expect(body.get("cancel_url")).toBe("https://starbar.app/purchase?checkout=cancelled")
    expect(body.get("managed_payments[enabled]")).toBe("true")
    expect(body.get("allow_promotion_codes")).toBe("true")
    expect(body.get("customer_email")).toBe("buyer@example.com")
    expect(body.get("metadata[product]")).toBe("starbar")
    expect(body.get("metadata[plan]")).toBe("annual")
    expect(body.get("metadata[stripeMode]")).toBe("test")
    expect(body.has("payment_method_types[0]")).toBe(false)
  })

  it("creates live-mode Checkout Sessions with live Stripe credentials", async () => {
    const fetchMock = vi.fn(async (_url: string | URL | Request, _init?: RequestInit) =>
      Response.json({
        id: "cs_live_123",
        url: "https://checkout.stripe.com/c/pay/cs_live_123",
      })
    )
    vi.stubGlobal("fetch", fetchMock)

    const response = await Effect.runPromise(
      Effect.gen(function* () {
        const stripe = yield* StripeClient
        return yield* stripe.createCheckoutSession({
          plan: "founders",
          stripeMode: "live",
        })
      }).pipe(Effect.provide(stripeLayer))
    )

    expect(response).toMatchObject({
      object: "checkoutSession",
      plan: "founders",
      stripeMode: "live",
      stripeCheckoutSessionId: "cs_live_123",
    })

    const [, init] = fetchMock.mock.calls[0]!
    expect(init?.headers).toMatchObject({
      Authorization: "Bearer sk_live_123",
      "Stripe-Version": "2026-03-04.preview",
    })

    const body = init?.body as URLSearchParams
    expect(body.get("mode")).toBe("payment")
    expect(body.get("line_items[0][price]")).toBe("price_live_founders_123")
    expect(body.get("managed_payments[enabled]")).toBe("true")
    expect(body.get("discounts[0][coupon]")).toBe("coupon_live_founders_50_off")
    expect(body.has("allow_promotion_codes")).toBe(false)
    expect(body.get("metadata[stripeMode]")).toBe("live")
  })

  it("fails descriptively when Stripe omits the Checkout URL", async () => {
    vi.stubGlobal("fetch", vi.fn(async () => Response.json({ id: "cs_test_123" })))

    const result = await Effect.runPromise(
      Effect.either(
        Effect.gen(function* () {
          const stripe = yield* StripeClient
          return yield* stripe.createCheckoutSession({ plan: "founders", stripeMode: "test" })
        }).pipe(Effect.provide(stripeLayer))
      )
    )

    expect(result._tag).toBe("Left")
    if (result._tag === "Left") {
      expect(result.left._tag).toBe("StripeClientError")
      expect(result.left.message).toBe(
        "Stripe Checkout Session response did not include an id and url."
      )
    }
  })

  it("fetches completed paid Checkout Sessions", async () => {
    const fetchMock = vi.fn(async (_url: string | URL | Request, _init?: RequestInit) =>
      Response.json({
        id: "cs_test_paid",
        status: "complete",
        payment_status: "paid",
        customer_details: {
          email: "buyer@example.com",
        },
      })
    )
    vi.stubGlobal("fetch", fetchMock)

    const response = await Effect.runPromise(
      Effect.gen(function* () {
        const stripe = yield* StripeClient
        return yield* stripe.fetchCheckoutSession({ sessionId: "cs_test_paid" })
      }).pipe(Effect.provide(stripeLayer))
    )

    expect(response).toEqual({
      id: "cs_test_paid",
      email: "buyer@example.com",
      stripeMode: "test",
    })
    expect(fetchMock).toHaveBeenCalledOnce()
    expect(fetchMock.mock.calls[0]?.[0]).toBe(
      "https://api.stripe.test/v1/checkout/sessions/cs_test_paid"
    )
  })

  it("reports scheduled cancellations with the access end date", async () => {
    const fetchMock = vi.fn(async (_url: string | URL | Request, _init?: RequestInit) =>
      Response.json({
        id: "cs_test_canceling",
        mode: "subscription",
        amount_total: 1900,
        currency: "usd",
        customer: { id: "cus_test_123" },
        subscription: {
          id: "sub_test_canceling",
          status: "active",
          cancel_at: 4_102_444_800,
          current_period_end: 4_102_444_800,
        },
        line_items: {
          data: [
            {
              description: "StarBar Annual",
              price: {
                unit_amount: 1900,
                currency: "usd",
                recurring: { interval: "year" },
                product: { name: "StarBar Annual" },
              },
            },
          ],
        },
      })
    )
    vi.stubGlobal("fetch", fetchMock)

    const response = await Effect.runPromise(
      Effect.gen(function* () {
        const stripe = yield* StripeClient
        return yield* stripe.fetchSubscriptionInfo({ sessionId: "cs_test_canceling" })
      }).pipe(Effect.provide(stripeLayer))
    )

    expect(response).toMatchObject({
      status: "scheduledCancellation",
      planName: "StarBar Annual",
      pricing: "$19.00/year",
      nextRenewalAt: "2100-01-01T00:00:00.000Z",
      isLifetime: false,
      manageAvailable: true,
    })
  })

  it("reports expired subscriptions when the paid period has ended", async () => {
    vi.stubGlobal(
      "fetch",
      vi.fn(async () =>
        Response.json({
          id: "cs_test_expired",
          mode: "subscription",
          amount_total: 1900,
          currency: "usd",
          customer: { id: "cus_test_123" },
          subscription: {
            id: "sub_test_expired",
            status: "active",
            current_period_end: 1_700_000_000,
          },
          line_items: {
            data: [
              {
                description: "StarBar Annual",
                price: {
                  unit_amount: 1900,
                  currency: "usd",
                  recurring: { interval: "year" },
                  product: { name: "StarBar Annual" },
                },
              },
            ],
          },
        })
      )
    )

    const response = await Effect.runPromise(
      Effect.gen(function* () {
        const stripe = yield* StripeClient
        return yield* stripe.fetchSubscriptionInfo({ sessionId: "cs_test_expired" })
      }).pipe(Effect.provide(stripeLayer))
    )

    expect(response).toMatchObject({
      status: "expired",
      nextRenewalAt: "2023-11-14T22:13:20.000Z",
      isLifetime: false,
      manageAvailable: true,
    })
  })

  it("rejects Checkout Sessions that are not complete and paid", async () => {
    vi.stubGlobal(
      "fetch",
      vi.fn(async () =>
        Response.json({
          id: "cs_test_open",
          status: "open",
          payment_status: "unpaid",
          customer_email: "buyer@example.com",
        })
      )
    )

    const result = await Effect.runPromise(
      Effect.either(
        Effect.gen(function* () {
          const stripe = yield* StripeClient
          return yield* stripe.fetchCheckoutSession({ sessionId: "cs_test_open" })
        }).pipe(Effect.provide(stripeLayer))
      )
    )

    expect(result._tag).toBe("Left")
    if (result._tag === "Left") {
      expect(BadRequest.is(result.left)).toBe(true)
      if (!BadRequest.is(result.left)) {
        return
      }
      expect(result.left.detail).toBe("The Stripe Checkout Session is not complete and paid yet.")
    }
  })
})
