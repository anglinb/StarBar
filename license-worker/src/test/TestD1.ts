import { HttpApiBuilder, HttpServer } from "@effect/platform"
import { Effect, Layer } from "effect"
import { Miniflare } from "miniflare"
import { readdir, readFile } from "node:fs/promises"
import { ApiLiveBase } from "../ApiLive"
import { type EmailAddress, type LicenseKey } from "../api/schemas/License"
import { Database } from "../db/Database"
import { AdminAuth } from "../services/AdminAuth"
import { LicenseKeyGenerator } from "../services/LicenseKeyGenerator"
import { LicenseStatusSigner } from "../services/LicenseStatusSigner"
import { Mailer, type SentLicenseEmail } from "../services/Mailer"
import { StripeClient, type CheckoutSession } from "../services/StripeClient"

export const testLicenseKey = "STARBAR-TEST-0001" as LicenseKey
export const testEmail = "buyer@example.com" as EmailAddress

export interface TestD1 {
  readonly db: D1Database
  readonly dispose: () => Promise<void>
}

export const makeTestD1 = async (): Promise<TestD1> => {
  const mf = new Miniflare({
    modules: true,
    script: "export default { async fetch() { return new Response('ok') } }",
    compatibilityDate: "2026-05-15",
    d1Databases: {
      DB: "starbar-license-test",
    },
  })

  const db = await mf.getD1Database("DB")
  const migrationsUrl = new URL("../../migrations/", import.meta.url)
  const migrationFiles = (await readdir(migrationsUrl))
    .filter((file) => file.endsWith(".sql"))
    .sort()

  for (const migrationFile of migrationFiles) {
    const migration = await readFile(new URL(migrationFile, migrationsUrl), {
      encoding: "utf8",
    })
    for (const statement of migration
      .split(";")
      .map((part) => part.trim())
      .filter((part) => part.length > 0)) {
      await db.prepare(statement).run()
    }
  }

  return {
    db,
    dispose: () => mf.dispose(),
  }
}

export const seedLicense = async (
  db: D1Database,
  params: {
    readonly licenseKey?: LicenseKey
    readonly email?: EmailAddress
    readonly status?: "active" | "revoked" | "refunded"
    readonly stripeCheckoutSessionId?: string
    readonly stripeMode?: "test" | "live"
  } = {}
) => {
  const timestamp = new Date().toISOString()

  await db
    .prepare(
      [
        "INSERT INTO licenses",
        "(license_key, purchaser_email, stripe_checkout_session_id, stripe_mode, status, created_at, updated_at)",
        "VALUES (?, ?, ?, ?, ?, ?, ?)",
      ].join(" ")
    )
    .bind(
      params.licenseKey ?? testLicenseKey,
      params.email ?? testEmail,
      params.stripeCheckoutSessionId ?? "cs_seeded",
      params.stripeMode ?? "test",
      params.status ?? "active",
      timestamp,
      timestamp
    )
    .run()
}

export const runWithDatabase = <A, E>(
  db: D1Database,
  effect: Effect.Effect<A, E, Database>
) => Effect.runPromise(effect.pipe(Effect.provide(Database.layer(db))))

interface TestApiOptions {
  readonly session?: CheckoutSession
  readonly licenseKey?: LicenseKey
  readonly sent?: SentLicenseEmail[]
  readonly stripeLayer?: Layer.Layer<StripeClient>
  readonly mailerLayer?: Layer.Layer<Mailer>
  readonly adminToken?: string
}

export const makeTestApi = async (options: TestApiOptions = {}) => {
  const d1 = await makeTestD1()
  const sent = options.sent ?? []
  const session = options.session ?? {
    id: "cs_test_123",
    email: testEmail,
    stripeMode: "test" as const,
  }

  const apiLayer = ApiLiveBase.pipe(
    Layer.provide(Database.layer(d1.db)),
    Layer.provide(options.stripeLayer ?? StripeClient.test(session)),
    Layer.provide(AdminAuth.layer(options.adminToken ?? "admin-token")),
    Layer.provide(LicenseStatusSigner.test()),
    Layer.provide(options.mailerLayer ?? Mailer.test(sent)),
    Layer.provide(LicenseKeyGenerator.layer(options.licenseKey ?? testLicenseKey))
  )

  const { handler, dispose } = HttpApiBuilder.toWebHandler(
    Layer.mergeAll(apiLayer, HttpServer.layerContext)
  )

  return {
    db: d1.db,
    sent,
    fetch: (path: string, init?: RequestInit) =>
      handler(new Request(`http://localhost${path}`, init)),
    dispose: async () => {
      await dispose()
      await d1.dispose()
    },
  }
}

export const postJson = (
  api: Awaited<ReturnType<typeof makeTestApi>>,
  path: string,
  body: unknown,
  headers: HeadersInit = {}
) =>
  api.fetch(path, {
    method: "POST",
    headers: {
      "content-type": "application/json",
      ...headers,
    },
    body: JSON.stringify(body),
  })
