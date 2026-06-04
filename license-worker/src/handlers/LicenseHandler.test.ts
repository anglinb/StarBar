import { Effect, Layer } from "effect"
import { afterEach, describe, expect, it, vi } from "vitest"
import { type WorkerEnv } from "../ApiLive"
import { BadRequest } from "../api/errors"
import {
  type DeviceId,
  type EmailAddress,
  type LicenseKey,
  type LicenseSubscriptionInfo,
} from "../api/schemas/License"
import worker from "../index"
import {
  seedLicense,
  makeTestApi,
  makeTestD1,
  postJson,
  testEmail,
  testLicenseKey,
} from "../test/TestD1"
import { Mailer, MailerError } from "../services/Mailer"
import { StripeClient } from "../services/StripeClient"

let api: Awaited<ReturnType<typeof makeTestApi>> | undefined

const setup = async (options?: Parameters<typeof makeTestApi>[0]) => {
  api = await makeTestApi(options)
  return api
}

const docsEnv = {
  API_DOCS_PASSWORD: "docs-password",
} as WorkerEnv

const docsContext = {
  waitUntil: () => undefined,
} as unknown as ExecutionContext

const docsRequest = (path: string, password?: string) => {
  const request = new Request(
    `https://license.starbar.app${path}`,
    password === undefined
      ? undefined
      : {
          headers: {
            authorization: `Basic ${btoa(`anything:${password}`)}`,
          },
        }
  )

  return worker.fetch(
    request as Parameters<typeof worker.fetch>[0],
    docsEnv,
    docsContext
  )
}

const bytesToHex = (bytes: ArrayBuffer) =>
  Array.from(new Uint8Array(bytes))
    .map((byte) => byte.toString(16).padStart(2, "0"))
    .join("")

const stripeSignatureHeader = async (
  payload: string,
  secret: string,
  timestamp = Math.floor(Date.now() / 1000)
) => {
  const encoder = new TextEncoder()
  const key = await crypto.subtle.importKey(
    "raw",
    encoder.encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"]
  )
  const signature = await crypto.subtle.sign(
    "HMAC",
    key,
    encoder.encode(`${timestamp}.${payload}`)
  )

  return `t=${timestamp},v1=${bytesToHex(signature)}`
}

afterEach(async () => {
  vi.restoreAllMocks()
  vi.unstubAllGlobals()
  await api?.dispose()
  api = undefined
})

const makeWorkerEnv = (
  db: D1Database,
  send: SendEmail["send"] = async () => ({ messageId: "msg_test" })
): WorkerEnv => ({
  ASSETS: {
    fetch: async (request) => {
      const requestUrl =
        typeof request === "string"
          ? request
          : request instanceof URL
            ? request.toString()
            : request.url
      const pathname = new URL(requestUrl).pathname
      if (pathname === "/admin/" || pathname === "/admin/index.html") {
        return new Response(
          '<!doctype html><html><head><title>StarBar License Admin</title></head><body><div id="root"></div><script type="module" src="./assets/app.js"></script></body></html>',
          {
            headers: {
              "content-type": "text/html; charset=utf-8",
            },
          }
        )
      }
      if (pathname === "/admin/assets/app.js") {
        return new Response("console.log('admin')", {
          headers: {
            "content-type": "text/javascript; charset=utf-8",
          },
        })
      }
      return new Response("not found", { status: 404 })
    },
  } as Fetcher,
  DB: db,
  SEND_LICENSE_EMAIL: { send } as SendEmail,
  ADMIN_API_TOKEN: "admin-token",
  STRIPE_SECRET_KEY: "sk_test_123",
  STRIPE_ANNUAL_PRICE_ID: "price_annual_123",
  STRIPE_FOUNDERS_PRICE_ID: "price_founders_123",
  STRIPE_TEST_SECRET_KEY: "sk_test_123",
  STRIPE_LIVE_SECRET_KEY: "sk_live_123",
  STRIPE_TEST_ANNUAL_PRICE_ID: "price_test_annual_123",
  STRIPE_TEST_FOUNDERS_PRICE_ID: "price_test_founders_123",
  STRIPE_LIVE_ANNUAL_PRICE_ID: "price_live_annual_123",
  STRIPE_LIVE_FOUNDERS_PRICE_ID: "price_live_founders_123",
  STRIPE_CHECKOUT_SUCCESS_URL:
    "https://starbar.app/purchase/success?session_id={CHECKOUT_SESSION_ID}",
  STRIPE_CHECKOUT_CANCEL_URL: "https://starbar.app/purchase?checkout=cancelled",
  STRIPE_WEBHOOK_SECRET: "whsec_test_secret",
  STRIPE_TEST_WEBHOOK_SECRET: "whsec_test_secret",
  STRIPE_LIVE_WEBHOOK_SECRET: "whsec_live_secret",
  STRIPE_API_BASE_URL: "https://api.stripe.test",
  LICENSE_STATUS_SIGNING_PRIVATE_KEY: "unused",
  LICENSE_STATUS_SIGNING_KEY_ID: "test-license-status-key",
  API_DOCS_PASSWORD: "docs-password",
})

const stripeLayerReturningSubscription = (subscription: LicenseSubscriptionInfo) =>
  Layer.succeed(
    StripeClient,
    StripeClient.make({
      createCheckoutSession: () =>
        Effect.succeed({
          object: "checkoutSession" as const,
          plan: "annual" as const,
          stripeMode: "test" as const,
          stripeCheckoutSessionId: "cs_test_checkout",
          url: "https://checkout.stripe.com/c/pay/cs_test_checkout",
        }),
      fetchCheckoutSession: () =>
        Effect.succeed({
          id: "cs_test_checkout",
          email: testEmail,
          stripeMode: "test" as const,
        }),
      fetchSubscriptionInfo: () => Effect.succeed(subscription),
      createManageSession: () =>
        Effect.succeed({
          object: "subscriptionManageSession" as const,
          url: "https://billing.stripe.com/session/test",
        }),
    })
  )

describe("API docs", () => {
  it("challenges docs requests with HTTP Basic auth", async () => {
    const response = await docsRequest("/docs")

    expect(response.status).toBe(401)
    expect(response.headers.get("www-authenticate")).toContain("Basic")
    expect(response.headers.get("www-authenticate")).toContain("StarBar License API Docs")
  })

  it("serves the docs when the password matches", async () => {
    const response = await docsRequest("/docs", "docs-password")

    expect(response.status).toBe(200)
    expect(response.headers.get("content-type")).toContain("text/html")
    expect(await response.text()).toContain("StarBar License API Docs")
  })

  it("protects the OpenAPI spec with the same password", async () => {
    const response = await docsRequest("/openapi.json", "docs-password")

    expect(response.status).toBe(200)
    expect(response.headers.get("content-type")).toContain("application/json")
    expect(await response.json()).toMatchObject({
      info: {
        title: "StarBar License API",
      },
      servers: [{ url: "https://license.starbar.app" }],
    })
  })
})

describe("request observability", () => {
  it("adds request ids and logs paths without query strings", async () => {
    const log = vi.spyOn(console, "log").mockImplementation(() => undefined)
    const response = await docsRequest(
      "/docs?session_id=cs_test_should_not_be_logged",
      "docs-password"
    )
    const requestId = response.headers.get("x-request-id")

    expect(requestId).toBeTruthy()

    const entries = log.mock.calls.map(([message]) =>
      typeof message === "string" ? JSON.parse(message) : message
    )

    expect(entries).toEqual(
      expect.arrayContaining([
        expect.objectContaining({
          service: "starbar-license",
          event: "workerRequest_start",
          requestId,
          path: "/docs",
          route: "docs",
        }),
        expect.objectContaining({
          service: "starbar-license",
          event: "workerRequest_complete",
          requestId,
          path: "/docs",
          route: "docs",
          status: 200,
        }),
      ])
    )
    expect(JSON.stringify(entries)).not.toContain("cs_test_should_not_be_logged")
  })
})

describe("admin dashboard", () => {
  it("protects the admin dashboard with the docs password", async () => {
    const d1 = await makeTestD1()

    try {
      const response = await worker.fetch(
        new Request("https://license.starbar.app/admin") as Parameters<typeof worker.fetch>[0],
        makeWorkerEnv(d1.db),
        docsContext
      )

      expect(response.status).toBe(401)
      expect(response.headers.get("www-authenticate")).toContain("StarBar License Admin")
    } finally {
      await d1.dispose()
    }
  })

  it("serves the Vite admin app shell with the docs password", async () => {
    const d1 = await makeTestD1()

    try {
      const redirect = await worker.fetch(
        new Request("https://license.starbar.app/admin", {
          headers: {
            authorization: `Basic ${btoa("admin:docs-password")}`,
          },
          redirect: "manual",
        }) as Parameters<typeof worker.fetch>[0],
        makeWorkerEnv(d1.db),
        docsContext
      )

      expect(redirect.status).toBe(302)
      expect(redirect.headers.get("location")).toBe("https://license.starbar.app/admin/")

      const response = await worker.fetch(
        new Request("https://license.starbar.app/admin/", {
          headers: {
            authorization: `Basic ${btoa("admin:docs-password")}`,
          },
        }) as Parameters<typeof worker.fetch>[0],
        makeWorkerEnv(d1.db),
        docsContext
      )

      expect(response.status).toBe(200)
      expect(response.headers.get("content-type")).toContain("text/html")
      expect(await response.text()).toContain('<div id="root"></div>')
    } finally {
      await d1.dispose()
    }
  })

  it("proxies license purchases and activations to the React admin app", async () => {
    const d1 = await makeTestD1()
    await seedLicense(d1.db, {
      stripeCheckoutSessionId: "cs_admin_dashboard",
    })

    await d1.db
      .prepare(
        [
          "INSERT INTO license_activations",
          "(license_id, device_id, activated_at, last_checked_at)",
          "SELECT id, ?, ?, ? FROM licenses WHERE license_key = ?",
        ].join(" ")
      )
      .bind("admin-device", "2026-06-03T17:00:00.000Z", "2026-06-03T17:10:00.000Z", testLicenseKey)
      .run()

    try {
      const response = await worker.fetch(
        new Request("https://license.starbar.app/admin/data", {
          headers: {
            authorization: `Basic ${btoa("admin:docs-password")}`,
          },
        }) as Parameters<typeof worker.fetch>[0],
        makeWorkerEnv(d1.db),
        docsContext
      )

      expect(response.status).toBe(200)
      expect(await response.json()).toMatchObject({
        object: "adminLicenses",
        summary: {
          total: 1,
          purchased: 1,
          activated: 1,
        },
        licenses: [
          {
            licenseKey: testLicenseKey,
            email: testEmail,
            stripeCheckoutSessionId: "cs_admin_dashboard",
            activation: {
              deviceId: "admin-device",
            },
          },
        ],
      })
    } finally {
      await d1.dispose()
    }
  })

  it("proxies feedback submissions to the React admin app", async () => {
    const d1 = await makeTestD1()

    await d1.db
      .prepare(
        [
          "INSERT INTO feedback_submissions",
          "(id, name, email, message, license_key, device_id, device_name, device_model, os_version, app_version, app_is_demo_mode, subscription_status, subscription_plan_name, subscription_pricing, created_at, emailed_at)",
          "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
        ].join(" ")
      )
      .bind(
        "feedback-admin-test",
        "Brian",
        "feedback@example.com",
        "Please add more charts.",
        testLicenseKey,
        "device-admin-feedback",
        "Studio Mac",
        "Mac15,3",
        "macOS 15.5.0",
        "1.0.1 (4)",
        0,
        "active",
        "StarBar Annual",
        "Yearly",
        "2026-06-03T18:00:00.000Z",
        "2026-06-03T18:01:00.000Z"
      )
      .run()

    try {
      const response = await worker.fetch(
        new Request("https://license.starbar.app/admin/feedback", {
          headers: {
            authorization: `Basic ${btoa("admin:docs-password")}`,
          },
        }) as Parameters<typeof worker.fetch>[0],
        makeWorkerEnv(d1.db),
        docsContext
      )

      expect(response.status).toBe(200)
      expect(await response.json()).toMatchObject({
        object: "adminFeedback",
        feedback: [
          {
            id: "feedback-admin-test",
            name: "Brian",
            email: "feedback@example.com",
            message: "Please add more charts.",
            licenseKey: testLicenseKey,
            deviceName: "Studio Mac",
            osVersion: "macOS 15.5.0",
            appVersion: "1.0.1 (4)",
            subscription: {
              status: "active",
              planName: "StarBar Annual",
              pricing: "Yearly",
            },
          },
        ],
      })
    } finally {
      await d1.dispose()
    }
  })

  it("creates standalone license grants from the React admin app", async () => {
    const d1 = await makeTestD1()
    const sentEmails: unknown[] = []

    try {
      const grantResponse = await worker.fetch(
        new Request("https://license.starbar.app/admin/grant", {
          method: "POST",
          headers: {
            authorization: `Basic ${btoa("admin:docs-password")}`,
            "content-type": "application/json",
          },
          body: JSON.stringify({
            email: "grant-admin@example.com",
            sendEmail: true,
          }),
        }) as Parameters<typeof worker.fetch>[0],
        makeWorkerEnv(d1.db, async (message) => {
          sentEmails.push(message)
          return { messageId: "msg_test" }
        }),
        docsContext
      )

      expect(grantResponse.status).toBe(200)
      const grant = (await grantResponse.json()) as {
        readonly licenseKey: string
      }
      expect(grant).toMatchObject({
        object: "licenseGrant",
        email: "grant-admin@example.com",
        status: "active",
        emailSent: true,
      })
      expect(String(grant.licenseKey)).toMatch(/^STARBAR-[A-Z0-9-]+$/)
      expect(sentEmails).toHaveLength(1)

      const dataResponse = await worker.fetch(
        new Request("https://license.starbar.app/admin/data", {
          headers: {
            authorization: `Basic ${btoa("admin:docs-password")}`,
          },
        }) as Parameters<typeof worker.fetch>[0],
        makeWorkerEnv(d1.db),
        docsContext
      )

      expect(dataResponse.status).toBe(200)
      expect(await dataResponse.json()).toMatchObject({
        object: "adminLicenses",
        summary: {
          total: 1,
          granted: 1,
          available: 1,
        },
        licenses: [
          {
            licenseKey: grant.licenseKey,
            email: "grant-admin@example.com",
            source: "grant",
            stripeMode: null,
            status: "active",
            stripeCheckoutSessionId: null,
            activation: null,
          },
        ],
      })
    } finally {
      await d1.dispose()
    }
  })

  it("protects admin license grants with the docs password", async () => {
    const d1 = await makeTestD1()

    try {
      const response = await worker.fetch(
        new Request("https://license.starbar.app/admin/grant", {
          method: "POST",
          headers: {
            "content-type": "application/json",
          },
          body: JSON.stringify({
            email: "grant-admin@example.com",
          }),
        }) as Parameters<typeof worker.fetch>[0],
        makeWorkerEnv(d1.db),
        docsContext
      )

      expect(response.status).toBe(401)
      expect(response.headers.get("www-authenticate")).toContain("StarBar License Admin")
    } finally {
      await d1.dispose()
    }
  })

  it("retries activation emails from the React admin app", async () => {
    const d1 = await makeTestD1()
    const sentEmails: unknown[] = []
    await seedLicense(d1.db, {
      stripeCheckoutSessionId: "cs_admin_retry",
    })

    try {
      const response = await worker.fetch(
        new Request("https://license.starbar.app/admin/retry-email", {
          method: "POST",
          headers: {
            authorization: `Basic ${btoa("admin:docs-password")}`,
            "content-type": "application/json",
          },
          body: JSON.stringify({
            licenseKey: testLicenseKey,
          }),
        }) as Parameters<typeof worker.fetch>[0],
        makeWorkerEnv(d1.db, async (message) => {
          sentEmails.push(message)
          return { messageId: "msg_test" }
        }),
        docsContext
      )

      expect(response.status).toBe(200)
      expect(await response.json()).toMatchObject({
        object: "activationEmailRetry",
        licenseKey: testLicenseKey,
        email: testEmail,
        emailSent: true,
        activationEmailLastError: null,
      })
      expect(sentEmails).toHaveLength(1)

      const dataResponse = await worker.fetch(
        new Request("https://license.starbar.app/admin/data", {
          headers: {
            authorization: `Basic ${btoa("admin:docs-password")}`,
          },
        }) as Parameters<typeof worker.fetch>[0],
        makeWorkerEnv(d1.db),
        docsContext
      )

      expect(dataResponse.status).toBe(200)
      expect(await dataResponse.json()).toMatchObject({
        licenses: [
          {
            licenseKey: testLicenseKey,
            activationEmailLastError: null,
          },
        ],
      })
    } finally {
      await d1.dispose()
    }
  })
})

describe("feedback", () => {
  it("stores app feedback and emails StarBar support", async () => {
    const app = await setup()

    const response = await postJson(app, "/v1/feedback", {
      Name: "Brian",
      Email: "feedback@example.com",
      Message: "The latency chart should be taller.",
      LicenseKey: testLicenseKey,
      DeviceID: "feedback-device",
      DeviceName: "Brian's Mac",
      DeviceModel: "Mac15,3",
      OSVersion: "macOS 15.5.0",
      AppVersion: "1.0.1 (4)",
      IsDemoMode: false,
      Subscription: {
        status: "active",
        planName: "StarBar Annual",
        pricing: "Yearly",
        nextRenewalAt: "2027-06-03T00:00:00.000Z",
        isLifetime: false,
        manageAvailable: true,
      },
    })

    expect(response.status).toBe(200)
    expect(await response.json()).toMatchObject({
      object: "feedbackSubmission",
      emailSent: true,
    })
    expect(app.sent).toHaveLength(1)
    expect(app.sent[0]).toMatchObject({
      to: "brianranglin@gmail.com",
      replyTo: "feedback@example.com",
      name: "Brian",
      email: "feedback@example.com",
      licenseKey: testLicenseKey,
      deviceName: "Brian's Mac",
      subscription: {
        status: "active",
        pricing: "Yearly",
      },
    })

    const row = await app.db
      .prepare(
        [
          "SELECT name, email, message, license_key, device_id, device_name, os_version, app_version, subscription_status, emailed_at",
          "FROM feedback_submissions",
          "WHERE email = ?",
        ].join(" ")
      )
      .bind("feedback@example.com")
      .first<{
        name: string
        email: string
        message: string
        license_key: string
        device_id: string
        device_name: string
        os_version: string
        app_version: string
        subscription_status: string
        emailed_at: string | null
      }>()

    expect(row).toMatchObject({
      name: "Brian",
      email: "feedback@example.com",
      message: "The latency chart should be taller.",
      license_key: testLicenseKey,
      device_id: "feedback-device",
      device_name: "Brian's Mac",
      os_version: "macOS 15.5.0",
      app_version: "1.0.1 (4)",
      subscription_status: "active",
    })
    expect(row?.emailed_at).toBeTruthy()
  })
})

describe("purchase success page", () => {
  it("fulfills the Stripe session and renders the license key", async () => {
    const d1 = await makeTestD1()
    const waitUntil: Promise<unknown>[] = []
    const sentEmails: unknown[] = []
    const context = {
      waitUntil: (promise: Promise<unknown>) => {
        waitUntil.push(Promise.resolve(promise))
      },
    } as unknown as ExecutionContext

    vi.stubGlobal(
      "fetch",
      vi.fn(async (input: string | URL | Request, init?: RequestInit) => {
        const requestUrl = String(input)

        if (requestUrl === "https://api.stripe.test/v1/checkout/sessions/cs_success_route") {
          return Response.json({
            id: "cs_success_route",
            status: "complete",
            payment_status: "paid",
            customer_details: {
              email: testEmail,
            },
          })
        }

        if (
          requestUrl.startsWith(
            "https://api.stripe.test/v1/checkout/sessions/cs_success_route?"
          )
        ) {
          return Response.json({
            id: "cs_success_route",
            customer: { id: "cus_success_route" },
          })
        }

        if (requestUrl === "https://api.stripe.test/v1/billing_portal/sessions") {
          const body = init?.body as URLSearchParams
          expect(init?.method).toBe("POST")
          expect(body.get("customer")).toBe("cus_success_route")
          return Response.json({
            url: "https://billing.stripe.com/session/success-route",
          })
        }

        return new Response(`Unexpected Stripe URL: ${requestUrl}`, { status: 500 })
      })
    )

    try {
      const response = await worker.fetch(
        new Request(
          "https://starbar.app/purchase/success?session_id=cs_success_route"
        ) as Parameters<typeof worker.fetch>[0],
        makeWorkerEnv(d1.db, async (message) => {
          sentEmails.push(message)
          return { messageId: "msg_test" }
        }),
        context
      )
      await Promise.all(waitUntil)

      expect(response.status).toBe(200)
      expect(response.headers.get("cache-control")).toContain("no-store")

      const html = await response.text()
      expect(html).toContain("Your StarBar license is ready.")
      expect(html).toContain("LICENSE KEY")
      expect(html).toContain("data-copy-license")
      expect(html).toContain("overflow-wrap: anywhere")
      expect(html).toMatch(/STARBAR-[A-Z0-9-]+-[A-Z0-9-]+-[A-Z0-9-]+-[A-Z0-9-]+/)

      const row = await d1.db
        .prepare(
          [
            "SELECT purchaser_email, stripe_checkout_session_id, status",
            "FROM licenses",
            "WHERE stripe_checkout_session_id = ?",
          ].join(" ")
        )
        .bind("cs_success_route")
        .first<{ purchaser_email: string; stripe_checkout_session_id: string; status: string }>()

      expect(row).toMatchObject({
        purchaser_email: testEmail,
        stripe_checkout_session_id: "cs_success_route",
        status: "active",
      })
      expect(sentEmails).toHaveLength(1)
      expect(String((sentEmails[0] as { text?: string }).text)).toContain(
        "Manage your Stripe subscription:\r\nhttps://billing.stripe.com/session/success-route"
      )
    } finally {
      await d1.dispose()
    }
  })
})

describe("Stripe webhook", () => {
  it("rejects webhook payloads with invalid signatures", async () => {
    const d1 = await makeTestD1()

    try {
      const response = await worker.fetch(
        new Request("https://license.starbar.app/v1/stripe-webhook", {
          method: "POST",
          headers: {
            "stripe-signature": "t=123,v1=not-real",
          },
          body: JSON.stringify({ id: "evt_bad", type: "checkout.session.completed" }),
        }) as Parameters<typeof worker.fetch>[0],
        makeWorkerEnv(d1.db),
        docsContext
      )

      expect(response.status).toBe(400)
      expect(await response.json()).toMatchObject({
        error: "Invalid Stripe webhook signature.",
      })
    } finally {
      await d1.dispose()
    }
  })

  it("fulfills completed Checkout Sessions from signed Stripe webhooks", async () => {
    const d1 = await makeTestD1()
    const sentEmails: unknown[] = []
    const event = {
      id: "evt_checkout_completed",
      type: "checkout.session.completed",
      data: {
        object: {
          object: "checkout.session",
          id: "cs_webhook_completed",
        },
      },
    }
    const payload = JSON.stringify(event)
    const signature = await stripeSignatureHeader(payload, "whsec_test_secret")

    vi.stubGlobal(
      "fetch",
      vi.fn(async (input: string | URL | Request, init?: RequestInit) => {
        const requestUrl = String(input)

        if (requestUrl === "https://api.stripe.test/v1/checkout/sessions/cs_webhook_completed") {
          return Response.json({
            id: "cs_webhook_completed",
            status: "complete",
            payment_status: "paid",
            customer_details: {
              email: testEmail,
            },
          })
        }

        if (
          requestUrl.startsWith(
            "https://api.stripe.test/v1/checkout/sessions/cs_webhook_completed?"
          )
        ) {
          return Response.json({
            id: "cs_webhook_completed",
            customer: { id: "cus_webhook_completed" },
          })
        }

        if (requestUrl === "https://api.stripe.test/v1/billing_portal/sessions") {
          const body = init?.body as URLSearchParams
          expect(init?.method).toBe("POST")
          expect(body.get("customer")).toBe("cus_webhook_completed")
          return Response.json({
            url: "https://billing.stripe.com/session/webhook-completed",
          })
        }

        return new Response(`Unexpected Stripe URL: ${requestUrl}`, { status: 500 })
      })
    )

    try {
      const response = await worker.fetch(
        new Request("https://license.starbar.app/v1/stripe-webhook", {
          method: "POST",
          headers: {
            "stripe-signature": signature,
          },
          body: payload,
        }) as Parameters<typeof worker.fetch>[0],
        makeWorkerEnv(d1.db, async (message) => {
          sentEmails.push(message)
          return { messageId: "msg_test" }
        }),
        docsContext
      )

      expect(response.status).toBe(200)
      expect(await response.json()).toMatchObject({
        object: "stripeWebhook",
        received: true,
        ignored: false,
        eventId: "evt_checkout_completed",
        eventType: "checkout.session.completed",
        stripeCheckoutSessionId: "cs_webhook_completed",
        fulfillment: {
          object: "license",
          email: testEmail,
          stripeCheckoutSessionId: "cs_webhook_completed",
          emailSent: true,
          alreadyProcessed: false,
        },
      })

      const row = await d1.db
        .prepare(
          [
            "SELECT purchaser_email, stripe_checkout_session_id, status",
            "FROM licenses",
            "WHERE stripe_checkout_session_id = ?",
          ].join(" ")
        )
        .bind("cs_webhook_completed")
        .first<{ purchaser_email: string; stripe_checkout_session_id: string; status: string }>()

      expect(row).toMatchObject({
        purchaser_email: testEmail,
        stripe_checkout_session_id: "cs_webhook_completed",
        status: "active",
      })
      expect(sentEmails).toHaveLength(1)
      expect(String((sentEmails[0] as { text?: string }).text)).toContain(
        "Manage your Stripe subscription:\r\nhttps://billing.stripe.com/session/webhook-completed"
      )
    } finally {
      await d1.dispose()
    }
  })

  it("fulfills async successful Checkout Sessions from signed Stripe webhooks", async () => {
    const d1 = await makeTestD1()
    const event = {
      id: "evt_checkout_async_payment_succeeded",
      type: "checkout.session.async_payment_succeeded",
      data: {
        object: {
          object: "checkout.session",
          id: "cs_webhook_async_succeeded",
        },
      },
    }
    const payload = JSON.stringify(event)
    const signature = await stripeSignatureHeader(payload, "whsec_test_secret")

    vi.stubGlobal(
      "fetch",
      vi.fn(async (input: string | URL | Request, init?: RequestInit) => {
        const requestUrl = String(input)

        if (requestUrl === "https://api.stripe.test/v1/checkout/sessions/cs_webhook_async_succeeded") {
          return Response.json({
            id: "cs_webhook_async_succeeded",
            status: "complete",
            payment_status: "paid",
            customer_details: {
              email: testEmail,
            },
          })
        }

        if (
          requestUrl.startsWith(
            "https://api.stripe.test/v1/checkout/sessions/cs_webhook_async_succeeded?"
          )
        ) {
          return Response.json({
            id: "cs_webhook_async_succeeded",
            customer: { id: "cus_webhook_async_succeeded" },
          })
        }

        if (requestUrl === "https://api.stripe.test/v1/billing_portal/sessions") {
          const body = init?.body as URLSearchParams
          expect(init?.method).toBe("POST")
          expect(body.get("customer")).toBe("cus_webhook_async_succeeded")
          return Response.json({
            url: "https://billing.stripe.com/session/webhook-async-succeeded",
          })
        }

        return new Response(`Unexpected Stripe URL: ${requestUrl}`, { status: 500 })
      })
    )

    try {
      const response = await worker.fetch(
        new Request("https://license.starbar.app/v1/stripe-webhook", {
          method: "POST",
          headers: {
            "stripe-signature": signature,
          },
          body: payload,
        }) as Parameters<typeof worker.fetch>[0],
        makeWorkerEnv(d1.db),
        docsContext
      )

      expect(response.status).toBe(200)
      expect(await response.json()).toMatchObject({
        object: "stripeWebhook",
        received: true,
        ignored: false,
        eventId: "evt_checkout_async_payment_succeeded",
        eventType: "checkout.session.async_payment_succeeded",
        stripeCheckoutSessionId: "cs_webhook_async_succeeded",
        fulfillment: {
          object: "license",
          email: testEmail,
          stripeCheckoutSessionId: "cs_webhook_async_succeeded",
          alreadyProcessed: false,
        },
      })
    } finally {
      await d1.dispose()
    }
  })

  it("acknowledges non-checkout webhook events without fulfillment", async () => {
    const d1 = await makeTestD1()
    const event = {
      id: "evt_customer_created",
      type: "customer.created",
      data: {
        object: {
          object: "customer",
          id: "cus_test",
        },
      },
    }
    const payload = JSON.stringify(event)
    const signature = await stripeSignatureHeader(payload, "whsec_test_secret")

    try {
      const response = await worker.fetch(
        new Request("https://license.starbar.app/v1/stripe-webhook", {
          method: "POST",
          headers: {
            "stripe-signature": signature,
          },
          body: payload,
        }) as Parameters<typeof worker.fetch>[0],
        makeWorkerEnv(d1.db),
        docsContext
      )

      expect(response.status).toBe(200)
      expect(await response.json()).toMatchObject({
        object: "stripeWebhook",
        received: true,
        ignored: true,
        eventId: "evt_customer_created",
        eventType: "customer.created",
      })
    } finally {
      await d1.dispose()
    }
  })
})

describe("LicenseHandler", () => {
  it("creates Stripe Checkout Sessions", async () => {
    const testApi = await setup()

    const response = await postJson(testApi, "/v1/checkout-session", {
      plan: "founders",
      email: testEmail,
    })

    expect(response.status).toBe(200)
    expect(await response.json()).toMatchObject({
      object: "checkoutSession",
      plan: "founders",
      stripeMode: "live",
      stripeCheckoutSessionId: "cs_live_checkout",
      url: "https://checkout.stripe.com/c/pay/cs_live_checkout",
    })
  })

  it("does not fall back to sandbox credentials for live checkout", async () => {
    const d1 = await makeTestD1()
    const stripeFetch = vi.fn(async () => Response.json({ id: "cs_test_should_not_exist" }))
    vi.stubGlobal("fetch", stripeFetch)

    try {
      const { STRIPE_LIVE_SECRET_KEY: _liveSecret, ...envWithoutLiveSecret } = makeWorkerEnv(d1.db)
      const env = {
        ...envWithoutLiveSecret,
        STRIPE_LIVE_ANNUAL_PRICE_ID: "price_live_annual_123",
        STRIPE_LIVE_FOUNDERS_PRICE_ID: "price_live_founders_123",
      } satisfies WorkerEnv

      const response = await worker.fetch(
        new Request("https://license.starbar.app/v1/checkout-session", {
          method: "POST",
          headers: {
            "content-type": "application/json",
          },
          body: JSON.stringify({ plan: "annual", stripeMode: "live" }),
        }) as Parameters<typeof worker.fetch>[0],
        env,
        docsContext
      )

      expect(response.status).toBe(500)
      expect(await response.json()).toMatchObject({
        title: "Failed to create Stripe Checkout Session",
        detail: "Stripe live mode is not configured.",
      })
      expect(stripeFetch).not.toHaveBeenCalled()
    } finally {
      await d1.dispose()
    }
  })

  it("grants standalone licenses with an admin token", async () => {
    const testApi = await setup({
      licenseKey: "STARBAR-GRANT-0001" as LicenseKey,
      adminToken: "secret-admin-token",
    })

    const response = await postJson(
      testApi,
      "/v1/grant-license",
      {
        email: "friend@example.com",
      },
      {
        authorization: "Bearer secret-admin-token",
      }
    )

    expect(response.status).toBe(200)
    expect(await response.json()).toMatchObject({
      object: "licenseGrant",
      licenseKey: "STARBAR-GRANT-0001",
      email: "friend@example.com",
      emailSent: true,
    })

    expect(testApi.sent).toHaveLength(1)
    expect(testApi.sent[0]).toMatchObject({
      to: "friend@example.com",
      licenseKey: "STARBAR-GRANT-0001",
    })

    const status = await postJson(testApi, "/v1/status", {
      DeviceID: "device-a",
      LicenseKey: "STARBAR-GRANT-0001" as LicenseKey,
    })
    expect(status.status).toBe(200)
    expect(await status.json()).toMatchObject({
      status: "available",
      licenseKey: "STARBAR-GRANT-0001",
      signature: {
        algorithm: "ECDSA_P256_SHA256",
        keyId: "test-license-status-key",
      },
    })
  })

  it("can grant a standalone license without sending email", async () => {
    const testApi = await setup({
      licenseKey: "STARBAR-GRANT-0002" as LicenseKey,
      adminToken: "secret-admin-token",
    })

    const response = await postJson(
      testApi,
      "/v1/grant-license",
      {
        email: "quiet@example.com",
        sendEmail: false,
      },
      {
        authorization: "Bearer secret-admin-token",
      }
    )

    expect(response.status).toBe(200)
    expect(await response.json()).toMatchObject({
      licenseKey: "STARBAR-GRANT-0002",
      emailSent: false,
    })
    expect(testApi.sent).toHaveLength(0)
  })

  it("rejects standalone grants without the admin token", async () => {
    const testApi = await setup({ licenseKey: "STARBAR-GRANT-0003" as LicenseKey })

    const response = await postJson(testApi, "/v1/grant-license", {
      email: "friend@example.com",
    })

    expect(response.status).toBe(401)
    expect(await response.json()).toMatchObject({
      title: "Unauthorized",
      detail: "A valid admin bearer token is required to grant standalone licenses.",
    })
    expect(testApi.sent).toHaveLength(0)
  })

  it("lists purchases and activations for admins", async () => {
    const testApi = await setup({ adminToken: "secret-admin-token" })
    await seedLicense(testApi.db, {
      stripeCheckoutSessionId: "cs_admin_api",
    })

    const activation = await postJson(testApi, "/v1/activate", {
      DeviceID: "device-a",
      LicenseKey: testLicenseKey,
    })
    expect(activation.status).toBe(200)

    const response = await testApi.fetch("/v1/admin/licenses", {
      method: "GET",
      headers: {
        authorization: "Bearer secret-admin-token",
      },
    })

    expect(response.status).toBe(200)
    expect(await response.json()).toMatchObject({
      object: "adminLicenses",
      summary: {
        total: 1,
        purchased: 1,
        granted: 0,
        active: 1,
        activated: 1,
        available: 0,
      },
      licenses: [
        {
          licenseKey: testLicenseKey,
          email: testEmail,
          source: "stripe",
          status: "active",
          stripeCheckoutSessionId: "cs_admin_api",
          activation: {
            deviceId: "device-a",
          },
        },
      ],
    })
  })

  it("retries activation emails with an admin token", async () => {
    const testApi = await setup({ adminToken: "secret-admin-token" })
    await seedLicense(testApi.db, {
      stripeCheckoutSessionId: "cs_admin_retry_api",
    })

    const response = await postJson(
      testApi,
      "/v1/admin/retry-email",
      {
        licenseKey: testLicenseKey,
      },
      {
        authorization: "Bearer secret-admin-token",
      }
    )

    expect(response.status).toBe(200)
    expect(await response.json()).toMatchObject({
      object: "activationEmailRetry",
      licenseKey: testLicenseKey,
      email: testEmail,
      emailSent: true,
      activationEmailLastError: null,
    })
    expect(testApi.sent).toHaveLength(1)
    expect(testApi.sent[0]).toMatchObject({
      to: testEmail,
      licenseKey: testLicenseKey,
      manageSubscriptionUrl: "https://billing.stripe.com/session/test",
    })

    const admin = await testApi.fetch("/v1/admin/licenses", {
      headers: {
        authorization: "Bearer secret-admin-token",
      },
    })
    expect(admin.status).toBe(200)
    expect(await admin.json()).toMatchObject({
      licenses: [
        {
          licenseKey: testLicenseKey,
          activationEmailLastError: null,
        },
      ],
    })
  })

  it("records activation email retry failures for admins", async () => {
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined)
    const mailerLayer = Layer.succeed(
      Mailer,
      Mailer.make({
        sendActivationEmail: () =>
          Effect.fail(
            new MailerError({
              cause: { code: "E_RECIPIENT_NOT_ALLOWED" },
              message: "Could not send activation email.",
            })
          ),
        sendLicenseRecoveryEmail: () => Effect.void,
        sendFeedbackEmail: () => Effect.void,
      })
    )
    const testApi = await setup({
      adminToken: "secret-admin-token",
      mailerLayer,
    })
    await seedLicense(testApi.db, {
      stripeCheckoutSessionId: "cs_admin_retry_failed",
    })

    const response = await postJson(
      testApi,
      "/v1/admin/retry-email",
      {
        licenseKey: testLicenseKey,
      },
      {
        authorization: "Bearer secret-admin-token",
      }
    )

    expect(response.status).toBe(200)
    expect(await response.json()).toMatchObject({
      object: "activationEmailRetry",
      licenseKey: testLicenseKey,
      emailSent: false,
      activationEmailLastError: "Could not send activation email. (E_RECIPIENT_NOT_ALLOWED)",
    })
    expect(consoleError).toHaveBeenCalledWith(
      "Activation email send failed",
      expect.objectContaining({
        licenseKey: testLicenseKey,
        message: "Could not send activation email. (E_RECIPIENT_NOT_ALLOWED)",
      })
    )

    const admin = await testApi.fetch("/v1/admin/licenses", {
      headers: {
        authorization: "Bearer secret-admin-token",
      },
    })
    expect(admin.status).toBe(200)
    expect(await admin.json()).toMatchObject({
      licenses: [
        {
          licenseKey: testLicenseKey,
          activationEmailSentAt: null,
          activationEmailLastError: "Could not send activation email. (E_RECIPIENT_NOT_ALLOWED)",
        },
      ],
    })
  })

  it("rejects admin license listing without the admin token", async () => {
    const testApi = await setup()

    const response = await testApi.fetch("/v1/admin/licenses", {
      method: "GET",
    })

    expect(response.status).toBe(401)
  })

  it("fulfills post-purchase, stores the license, and sends one email", async () => {
    const testApi = await setup()

    const response = await postJson(testApi, "/v1/post-purchase", {
      stripeCheckoutSessionId: "cs_test_123",
    })

    expect(response.status).toBe(200)
    const body = await response.json()
    expect(body).toMatchObject({
      object: "license",
      licenseKey: testLicenseKey,
      email: testEmail,
      emailSent: true,
      alreadyProcessed: false,
    })

    expect(testApi.sent).toHaveLength(1)
    expect(testApi.sent[0]).toMatchObject({
      to: testEmail,
      licenseKey: testLicenseKey,
      manageSubscriptionUrl: "https://billing.stripe.com/session/test",
    })

    const status = await postJson(testApi, "/v1/status", {
      DeviceID: "device-a",
      LicenseKey: testLicenseKey,
    })
    expect(status.status).toBe(200)
    expect(await status.json()).toMatchObject({
      status: "available",
      deviceId: "device-a",
    })
  })

  it("keeps access active for subscriptions scheduled to cancel at period end", async () => {
    const testApi = await setup({
      stripeLayer: stripeLayerReturningSubscription({
        status: "scheduledCancellation",
        planName: "StarBar Annual",
        pricing: "$19.00/year",
        nextRenewalAt: "2100-01-01T00:00:00.000Z",
        isLifetime: false,
        manageAvailable: true,
      }),
    })
    await seedLicense(testApi.db, {
      stripeCheckoutSessionId: "cs_test_canceling",
    })

    const activate = await postJson(testApi, "/v1/activate", {
      DeviceID: "device-a",
      LicenseKey: testLicenseKey,
    })
    expect(activate.status).toBe(200)

    const status = await postJson(testApi, "/v1/status", {
      DeviceID: "device-a",
      LicenseKey: testLicenseKey,
    })
    expect(status.status).toBe(200)
    expect(await status.json()).toMatchObject({
      status: "active",
      message: "This license is active on this device.",
      subscription: {
        status: "scheduledCancellation",
        nextRenewalAt: "2100-01-01T00:00:00.000Z",
        manageAvailable: true,
      },
    })
  })

  it("marks expired Stripe subscriptions as unavailable and blocks activation", async () => {
    const testApi = await setup({
      stripeLayer: stripeLayerReturningSubscription({
        status: "expired",
        planName: "StarBar Annual",
        pricing: "$19.00/year",
        nextRenewalAt: "2023-11-14T22:13:20.000Z",
        isLifetime: false,
        manageAvailable: true,
      }),
    })
    await seedLicense(testApi.db, {
      stripeCheckoutSessionId: "cs_test_expired",
    })

    const status = await postJson(testApi, "/v1/status", {
      DeviceID: "device-a",
      LicenseKey: testLicenseKey,
    })
    expect(status.status).toBe(200)
    expect(await status.json()).toMatchObject({
      status: "expired",
      message: "This subscription has expired.",
      subscription: {
        status: "expired",
        nextRenewalAt: "2023-11-14T22:13:20.000Z",
      },
    })

    const activate = await postJson(testApi, "/v1/activate", {
      DeviceID: "device-a",
      LicenseKey: testLicenseKey,
    })
    expect(activate.status).toBe(403)
    expect(await activate.json()).toMatchObject({
      title: "License is not active",
      detail: "This license is expired and cannot be activated.",
    })
  })

  it("returns the purchased license when the activation email fails", async () => {
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined)
    const mailerLayer = Layer.succeed(
      Mailer,
      Mailer.make({
        sendActivationEmail: () =>
          Effect.fail(
            new MailerError({
              cause: new Error("email unavailable"),
              message: "Could not send activation email.",
            })
          ),
        sendLicenseRecoveryEmail: () => Effect.void,
        sendFeedbackEmail: () => Effect.void,
      })
    )
    const testApi = await setup({ mailerLayer })

    const response = await postJson(testApi, "/v1/post-purchase", {
      stripeCheckoutSessionId: "cs_test_123",
    })

    expect(response.status).toBe(200)
    expect(await response.json()).toMatchObject({
      object: "license",
      licenseKey: testLicenseKey,
      email: testEmail,
      emailSent: false,
      alreadyProcessed: false,
    })

    const status = await postJson(testApi, "/v1/status", {
      DeviceID: "device-a",
      LicenseKey: testLicenseKey,
    })
    expect(status.status).toBe(200)
    expect(consoleError).toHaveBeenCalledWith(
      "Activation email send failed",
      expect.objectContaining({
        email: testEmail,
        licenseKey: testLicenseKey,
        message: "Could not send activation email.",
      })
    )
  })

  it("handles duplicate post-purchase requests without duplicating email", async () => {
    const testApi = await setup()

    const first = await postJson(testApi, "/v1/post-purchase", {
      stripeCheckoutSessionId: "cs_test_123",
    })
    expect(first.status).toBe(200)

    const second = await postJson(testApi, "/v1/post-purchase", {
      stripeCheckoutSessionId: "cs_test_123",
    })

    expect(second.status).toBe(200)
    expect(await second.json()).toMatchObject({
      licenseKey: testLicenseKey,
      emailSent: true,
      alreadyProcessed: true,
    })
    expect(testApi.sent).toHaveLength(1)
  })

  it("retries activation email for already-processed purchases without a sent record", async () => {
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined)
    const sentEmails: unknown[] = []
    let sendAttempts = 0
    const mailerLayer = Layer.succeed(
      Mailer,
      Mailer.make({
        sendActivationEmail: (email) =>
          Effect.gen(function* () {
            sendAttempts += 1
            if (sendAttempts === 1) {
              return yield* Effect.fail(
                new MailerError({
                  cause: new Error("email unavailable"),
                  message: "Could not send activation email.",
                })
              )
            }

            sentEmails.push(email)
          }),
        sendLicenseRecoveryEmail: () => Effect.void,
        sendFeedbackEmail: () => Effect.void,
      })
    )
    const testApi = await setup({ mailerLayer })

    const first = await postJson(testApi, "/v1/post-purchase", {
      stripeCheckoutSessionId: "cs_test_123",
    })

    expect(first.status).toBe(200)
    expect(await first.json()).toMatchObject({
      licenseKey: testLicenseKey,
      emailSent: false,
      alreadyProcessed: false,
    })

    const second = await postJson(testApi, "/v1/post-purchase", {
      stripeCheckoutSessionId: "cs_test_123",
    })

    expect(second.status).toBe(200)
    expect(await second.json()).toMatchObject({
      licenseKey: testLicenseKey,
      emailSent: true,
      alreadyProcessed: true,
    })
    expect(sendAttempts).toBe(2)
    expect(sentEmails).toHaveLength(1)
    expect(consoleError).toHaveBeenCalledTimes(1)

    const third = await postJson(testApi, "/v1/post-purchase", {
      stripeCheckoutSessionId: "cs_test_123",
    })

    expect(third.status).toBe(200)
    expect(await third.json()).toMatchObject({
      licenseKey: testLicenseKey,
      emailSent: true,
      alreadyProcessed: true,
    })
    expect(sendAttempts).toBe(2)
    expect(sentEmails).toHaveLength(1)
  })

  it("sends a recovery email for active licenses", async () => {
    const testApi = await setup()
    await seedLicense(testApi.db)

    const response = await postJson(testApi, "/v1/forgot-license", {
      email: "BUYER@example.com",
    })

    expect(response.status).toBe(200)
    expect(await response.json()).toMatchObject({
      object: "forgotLicense",
      email: "BUYER@example.com",
      message: "If that email has active StarBar licenses, recovery details have been sent.",
    })
    expect(testApi.sent).toHaveLength(1)
    expect(testApi.sent[0]).toMatchObject({
      to: "BUYER@example.com",
      licenseKeys: [testLicenseKey],
    })
  })

  it("does not reveal missing or inactive recovery requests", async () => {
    const testApi = await setup()
    await seedLicense(testApi.db, {
      licenseKey: "STARBAR-REFUND-0001" as LicenseKey,
      email: "refund@example.com" as EmailAddress,
      status: "refunded",
      stripeCheckoutSessionId: "cs_refunded",
    })

    const missing = await postJson(testApi, "/v1/forgot-license", {
      email: "missing@example.com",
    })
    const inactive = await postJson(testApi, "/v1/forgot-license", {
      email: "refund@example.com",
    })

    expect(missing.status).toBe(200)
    expect(inactive.status).toBe(200)
    expect(await missing.json()).toMatchObject({
      object: "forgotLicense",
      email: "missing@example.com",
      message: "If that email has active StarBar licenses, recovery details have been sent.",
    })
    expect(await inactive.json()).toMatchObject({
      object: "forgotLicense",
      email: "refund@example.com",
      message: "If that email has active StarBar licenses, recovery details have been sent.",
    })
    expect(testApi.sent).toHaveLength(0)
  })

  it("activates a license and returns a conflict for another device", async () => {
    const testApi = await setup()
    await seedLicense(testApi.db)

    const activate = await postJson(testApi, "/v1/activate", {
      DeviceID: "device-a",
      LicenseKey: testLicenseKey,
      DeviceName: "Brian's MacBook Pro",
      DeviceModel: "MacBook16,2",
      OSVersion: "macOS 15.5.0",
      AppVersion: "1.0 (42)",
    })
    expect(activate.status).toBe(200)
    expect(await activate.json()).toMatchObject({
      status: "active",
      alreadyActivated: false,
      deviceId: "device-a",
    })

    const sameDevice = await postJson(testApi, "/v1/activate", {
      DeviceID: "device-a",
      LicenseKey: testLicenseKey,
    })
    expect(sameDevice.status).toBe(200)
    expect(await sameDevice.json()).toMatchObject({
      alreadyActivated: true,
    })

    const otherDevice = await postJson(testApi, "/v1/activate", {
      DeviceID: "device-b",
      LicenseKey: testLicenseKey,
    })
    expect(otherDevice.status).toBe(409)
    expect(await otherDevice.json()).toMatchObject({
      title: "License already activated",
      detail: "This license is already being used on Brian's MacBook Pro.",
      otherDevice: {
        deviceId: "device-a",
        deviceName: "Brian's MacBook Pro",
        deviceModel: "MacBook16,2",
        osVersion: "macOS 15.5.0",
        appVersion: "1.0 (42)",
      },
    })
  })

  it("moves a license activation after an activation conflict is confirmed", async () => {
    const testApi = await setup()
    await seedLicense(testApi.db)

    const activate = await postJson(testApi, "/v1/activate", {
      DeviceID: "device-a",
      LicenseKey: testLicenseKey,
      DeviceName: "Bedroom iMac",
      DeviceModel: "iMac20,1",
      OSVersion: "macOS 14.7.0",
      AppVersion: "1.0 (40)",
    })
    expect(activate.status).toBe(200)

    const transfer = await postJson(testApi, "/v1/transfer-activation", {
      DeviceID: "device-b",
      LicenseKey: testLicenseKey,
      DeviceName: "Studio Mac",
      DeviceModel: "Mac15,6",
      OSVersion: "macOS 15.5.0",
      AppVersion: "1.0 (42)",
    })

    expect(transfer.status).toBe(200)
    expect(await transfer.json()).toMatchObject({
      object: "licenseActivation",
      status: "active",
      deviceId: "device-b",
      message: "This license has been moved to this Mac.",
      alreadyActivated: false,
    })

    const oldStatus = await postJson(testApi, "/v1/status", {
      DeviceID: "device-a",
      LicenseKey: testLicenseKey,
    })
    expect(oldStatus.status).toBe(200)
    expect(await oldStatus.json()).toMatchObject({
      status: "activatedOnAnotherDevice",
      deviceId: "device-a",
    })

    const newStatus = await postJson(testApi, "/v1/status", {
      DeviceID: "device-b",
      LicenseKey: testLicenseKey,
    })
    expect(newStatus.status).toBe(200)
    expect(await newStatus.json()).toMatchObject({
      status: "active",
      deviceId: "device-b",
    })
  })

  it("returns descriptive errors for unknown licenses", async () => {
    const testApi = await setup()

    const response = await postJson(testApi, "/v1/status", {
      DeviceID: "device-a",
      LicenseKey: "STARBAR-MISSING-0001",
    })

    expect(response.status).toBe(404)
    expect(await response.json()).toMatchObject({
      title: "License key not found",
      detail: "No StarBar license exists for the provided license key.",
    })
  })

  it("surfaces missing Stripe email as a bad request", async () => {
    const stripeLayer = Layer.succeed(
      StripeClient,
      StripeClient.make({
        createCheckoutSession: () =>
          Effect.succeed({
            object: "checkoutSession" as const,
            plan: "founders" as const,
            stripeMode: "test" as const,
            stripeCheckoutSessionId: "cs_test_checkout",
            url: "https://checkout.stripe.com/c/pay/cs_test_checkout",
          }),
        fetchCheckoutSession: () =>
          Effect.fail(
            BadRequest.invalidPayload(
              "The Stripe Checkout Session does not contain a customer email address."
            )
          ),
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
    const testApi = await setup({ stripeLayer })

    const response = await postJson(testApi, "/v1/post-purchase", {
      stripeCheckoutSessionId: "cs_missing_email",
    })

    expect(response.status).toBe(400)
    expect(await response.json()).toMatchObject({
      title: "Invalid request payload",
      detail: "The Stripe Checkout Session does not contain a customer email address.",
    })
  })

  it("validates required status payload fields", async () => {
    const testApi = await setup()

    const response = await postJson(testApi, "/v1/status", {
      DeviceID: "" as DeviceId,
      LicenseKey: testLicenseKey,
      email: testEmail as EmailAddress,
    })

    expect(response.status).toBe(400)
  })
})
