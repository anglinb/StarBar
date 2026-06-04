import react from "@vitejs/plugin-react"
import { defineConfig, type Plugin } from "vite"

const adminDataMock = (): Plugin => ({
  name: "starbar-admin-data-mock",
  apply: "serve",
  configureServer(server) {
    const grantedLicenses: Array<{
      readonly licenseKey: string
      readonly email: string
      readonly activationEmailSentAt: string | null
      readonly createdAt: string
      readonly updatedAt: string
    }> = []
    const retriedEmailSentAt = new Map<string, string>()

    server.middlewares.use("/admin/grant", (request, response) => {
      if (request.method !== "POST") {
        response.statusCode = 405
        response.end()
        return
      }

      let body = ""
      request.on("data", (chunk: Buffer) => {
        body += chunk.toString("utf8")
      })
      request.on("end", () => {
        const timestamp = new Date().toISOString()
        const payload = JSON.parse(body || "{}") as {
          readonly email?: string
          readonly sendEmail?: boolean
        }
        const licenseKey = `STARBAR-GRANT-${Math.random()
          .toString(36)
          .slice(2, 6)
          .toUpperCase()}-${Math.random().toString(36).slice(2, 6).toUpperCase()}`
        const email = payload.email ?? "friend@example.com"
        grantedLicenses.unshift({
          licenseKey,
          email,
          activationEmailSentAt: payload.sendEmail === false ? null : timestamp,
          createdAt: timestamp,
          updatedAt: timestamp,
        })

        response.setHeader("content-type", "application/json; charset=utf-8")
        response.end(
          JSON.stringify({
            object: "licenseGrant",
            licenseKey,
            email,
            status: "active",
            emailSent: payload.sendEmail ?? true,
          })
        )
      })
    })

    server.middlewares.use("/admin/retry-email", (request, response) => {
      if (request.method !== "POST") {
        response.statusCode = 405
        response.end()
        return
      }

      let body = ""
      request.on("data", (chunk: Buffer) => {
        body += chunk.toString("utf8")
      })
      request.on("end", () => {
        const timestamp = new Date().toISOString()
        const payload = JSON.parse(body || "{}") as {
          readonly licenseKey?: string
        }
        const licenseKey = payload.licenseKey ?? "STARBAR-DEMO-H3K9-V2CX-Q6RJ"
        retriedEmailSentAt.set(licenseKey, timestamp)

        response.setHeader("content-type", "application/json; charset=utf-8")
        response.end(
          JSON.stringify({
            object: "activationEmailRetry",
            licenseKey,
            email: "annual@example.com",
            emailSent: true,
            activationEmailSentAt: timestamp,
            activationEmailLastError: null,
          })
        )
      })
    })

    server.middlewares.use("/admin/data", (_request, response) => {
      const timestamp = new Date().toISOString()
      response.setHeader("content-type", "application/json; charset=utf-8")
      response.end(
        JSON.stringify({
          object: "adminLicenses",
          summary: {
            total: 3 + grantedLicenses.length,
            purchased: 2,
            granted: 1 + grantedLicenses.length,
            test: 1,
            live: 1,
            active: 3 + grantedLicenses.length,
            revoked: 0,
            refunded: 0,
            activated: 2,
            available: 1 + grantedLicenses.length,
          },
          licenses: [
            ...grantedLicenses.map((license) => ({
              ...license,
              source: "grant",
              stripeMode: null,
              status: "active",
              stripeCheckoutSessionId: null,
              activationEmailSentAt:
                retriedEmailSentAt.get(license.licenseKey) ?? license.activationEmailSentAt,
              activationEmailLastError: null,
              activation: null,
            })),
            {
              licenseKey: "STARBAR-DEMO-9C4N-L7Q2-P8WA",
              email: "founder@example.com",
              source: "stripe",
              stripeMode: "live",
              status: "active",
              stripeCheckoutSessionId: "cs_test_demo_founder",
              activationEmailSentAt:
                retriedEmailSentAt.get("STARBAR-DEMO-9C4N-L7Q2-P8WA") ?? timestamp,
              activationEmailLastError: null,
              createdAt: timestamp,
              updatedAt: timestamp,
              activation: {
                deviceId: "macbook-pro-demo",
                activatedAt: timestamp,
                lastCheckedAt: timestamp,
              },
            },
            {
              licenseKey: "STARBAR-DEMO-H3K9-V2CX-Q6RJ",
              email: "annual@example.com",
              source: "stripe",
              stripeMode: "test",
              status: "active",
              stripeCheckoutSessionId: "cs_test_demo_annual",
              activationEmailSentAt: retriedEmailSentAt.get("STARBAR-DEMO-H3K9-V2CX-Q6RJ") ?? null,
              activationEmailLastError: retriedEmailSentAt.has("STARBAR-DEMO-H3K9-V2CX-Q6RJ")
                ? null
                : "Mailbox provider rejected the message.",
              createdAt: timestamp,
              updatedAt: timestamp,
              activation: null,
            },
            {
              licenseKey: "STARBAR-GIFT-82MC-7VJJ-2M6L",
              email: "friend@example.com",
              source: "grant",
              stripeMode: null,
              status: "active",
              stripeCheckoutSessionId: null,
              activationEmailSentAt:
                retriedEmailSentAt.get("STARBAR-GIFT-82MC-7VJJ-2M6L") ?? timestamp,
              activationEmailLastError: null,
              createdAt: timestamp,
              updatedAt: timestamp,
              activation: {
                deviceId: "mac-studio-gift",
                activatedAt: timestamp,
                lastCheckedAt: timestamp,
              },
            },
          ],
        })
      )
    })
  },
})

export default defineConfig({
  root: "admin",
  base: "./",
  plugins: [react(), adminDataMock()],
  build: {
    emptyOutDir: true,
    outDir: "dist/admin",
    sourcemap: true,
  },
})
