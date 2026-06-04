import { HttpApiBuilder, HttpServer, OpenApi } from "@effect/platform"
import { Layer } from "effect"
import { ApiLiveFromEnv, type WorkerEnv } from "./ApiLive"
import { Api } from "./api/Api"
import type {
  AdminFeedbackResponse,
  AdminLicensesResponse,
  GrantLicenseResponse,
  RetryActivationEmailResponse,
  StripeMode,
} from "./api/schemas/License"

export const makeWorkerHandler = (env: WorkerEnv) =>
  HttpApiBuilder.toWebHandler(Layer.mergeAll(ApiLiveFromEnv(env), HttpServer.layerContext))

const docsRealm = "StarBar License API Docs"
const adminRealm = "StarBar License Admin"
const openApiSpec = OpenApi.fromApi(Api)

const localDevOrigin = /^http:\/\/(localhost|127\.0\.0\.1):\d+$/
const allowedOrigins = new Set(["https://starbar.app", "https://www.starbar.app"])

const internalRequestIdHeader = "x-starbar-request-id"
const responseRequestIdHeader = "x-request-id"

type LogLevel = "info" | "warn" | "error"
type LogFields = Record<string, unknown>

const logEvent = (level: LogLevel, event: string, fields: LogFields = {}) => {
  const payload = {
    service: "starbar-license",
    event,
    timestamp: new Date().toISOString(),
    ...fields,
  }

  if (level === "error") {
    console.error(payload)
    return
  }

  if (level === "warn") {
    console.warn(payload)
    return
  }

  console.log(payload)
}

const logError = (event: string, error: unknown, fields: LogFields = {}) => {
  logEvent("error", event, {
    ...fields,
    errorName: error instanceof Error ? error.name : typeof error,
    errorMessage: error instanceof Error ? error.message : String(error),
    errorStack: error instanceof Error ? error.stack : undefined,
  })
}

const requestIdFromRequest = (request: Request) =>
  request.headers.get(internalRequestIdHeader) ?? request.headers.get("cf-ray") ?? undefined

const makeRequestId = (request: Request) =>
  request.headers.get("cf-ray") ?? crypto.randomUUID()

const requestWithRequestId = (request: Request, requestId: string) => {
  const headers = new Headers(request.headers)
  headers.set(internalRequestIdHeader, requestId)
  return new Request(request, { headers })
}

const responseWithRequestId = (response: Response, requestId: string) => {
  const headers = new Headers(response.headers)
  headers.set(responseRequestIdHeader, requestId)

  return new Response(response.body, {
    status: response.status,
    statusText: response.statusText,
    headers,
  })
}

const cfRequestFields = (request: Request) => {
  const cf = request.cf as Record<string, unknown> | undefined
  if (!cf) return {}

  const botManagement = cf.botManagement as Record<string, unknown> | undefined

  return {
    colo: typeof cf.colo === "string" ? cf.colo : undefined,
    country: typeof cf.country === "string" ? cf.country : undefined,
    asn: typeof cf.asn === "number" ? cf.asn : undefined,
    tlsVersion: typeof cf.tlsVersion === "string" ? cf.tlsVersion : undefined,
    botScore:
      botManagement && typeof botManagement.score === "number"
        ? botManagement.score
        : undefined,
  }
}

const routeNameForPath = (pathname: string) => {
  if (isStripeWebhookPath(pathname)) return "stripeWebhook"
  if (isAdminDataPath(pathname)) return "adminData"
  if (isAdminFeedbackPath(pathname)) return "adminFeedback"
  if (isAdminGrantPath(pathname)) return "adminGrant"
  if (isAdminRetryEmailPath(pathname)) return "adminRetryEmail"
  if (isAdminPath(pathname) || isAdminAssetPath(pathname)) return "admin"
  if (isDocsPath(pathname)) return "docs"
  if (pathname === "/openapi.json") return "openApi"
  if (isPurchaseSuccessPath(pathname)) return "purchaseSuccess"
  if (pathname.startsWith("/v1/")) return "licenseApi"
  return "unknown"
}

const shouldLogRequest = (pathname: string) =>
  pathname !== "/favicon.ico" && !pathname.startsWith("/admin/assets/")

const observeRequest = async (
  request: Request,
  run: (request: Request) => Promise<Response>
) => {
  const url = new URL(request.url)
  const requestId = makeRequestId(request)
  const start = Date.now()
  const shouldLog = shouldLogRequest(url.pathname)
  const commonFields = {
    requestId,
    cfRay: request.headers.get("cf-ray") ?? undefined,
    method: request.method,
    host: url.host,
    path: url.pathname,
    route: routeNameForPath(url.pathname),
    ...cfRequestFields(request),
  }

  if (shouldLog) {
    logEvent("info", "workerRequest_start", commonFields)
  }

  try {
    const response = await run(requestWithRequestId(request, requestId))
    const durationMs = Date.now() - start
    const level: LogLevel =
      response.status >= 500 ? "error" : response.status >= 400 ? "warn" : "info"

    if (shouldLog) {
      logEvent(level, "workerRequest_complete", {
        ...commonFields,
        status: response.status,
        durationMs,
        contentType: response.headers.get("content-type") ?? undefined,
      })
    }

    return responseWithRequestId(response, requestId)
  } catch (error) {
    logError("workerRequest_error", error, {
      ...commonFields,
      durationMs: Date.now() - start,
    })
    throw error
  }
}

const logRequestEvent = (
  request: Request,
  level: LogLevel,
  event: string,
  fields: LogFields = {}
) =>
  logEvent(level, event, {
    requestId: requestIdFromRequest(request),
    ...fields,
  })

const identifierFingerprint = async (value: string) => {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value))
  return Array.from(new Uint8Array(digest).slice(0, 8))
    .map((byte) => byte.toString(16).padStart(2, "0"))
    .join("")
}

const getCorsOrigin = (request: Request) => {
  const origin = request.headers.get("Origin")
  if (!origin) return null
  if (allowedOrigins.has(origin) || localDevOrigin.test(origin)) return origin
  return null
}

const applyCors = (request: Request, response: Response) => {
  const origin = getCorsOrigin(request)
  if (!origin) return response

  const headers = new Headers(response.headers)
  const vary = headers.get("Vary")
  headers.set("Access-Control-Allow-Origin", origin)
  headers.set("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
  headers.set("Access-Control-Allow-Headers", "content-type, authorization")
  headers.set("Access-Control-Expose-Headers", responseRequestIdHeader)
  headers.set("Vary", vary ? `${vary}, Origin` : "Origin")

  return new Response(response.body, {
    status: response.status,
    statusText: response.statusText,
    headers,
  })
}

const corsPreflight = (request: Request) => {
  const origin = getCorsOrigin(request)
  if (!origin) return new Response(null, { status: 403 })

  return new Response(null, {
    status: 204,
    headers: {
      "Access-Control-Allow-Origin": origin,
      "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
      "Access-Control-Allow-Headers": "content-type, authorization",
      "Access-Control-Max-Age": "86400",
      Vary: "Origin",
    },
  })
}

const encodeScriptJson = (value: unknown) =>
  JSON.stringify(value)
    .replace(/<\/script>/gi, "<\\/script>")
    .replace(/[\u2028\u2029]/g, (character) => (character === "\u2028" ? "\\u2028" : "\\u2029"))

const unauthorizedDocsResponse = () =>
  new Response("Authentication is required for the StarBar License API docs.", {
    status: 401,
    headers: {
      "WWW-Authenticate": `Basic realm="${docsRealm}", charset="UTF-8"`,
      "content-type": "text/plain; charset=utf-8",
    },
  })

const unauthorizedAdminResponse = () =>
  new Response("Authentication is required for the StarBar license admin dashboard.", {
    status: 401,
    headers: {
      "WWW-Authenticate": `Basic realm="${adminRealm}", charset="UTF-8"`,
      "content-type": "text/plain; charset=utf-8",
    },
  })

const docsUnavailableResponse = () =>
  new Response("API docs password is not configured.", {
    status: 503,
    headers: {
      "content-type": "text/plain; charset=utf-8",
    },
  })

const adminUnavailableResponse = () =>
  new Response("API docs password is not configured.", {
    status: 503,
    headers: {
      "content-type": "text/plain; charset=utf-8",
    },
  })

const timingSafeStringEquals = async (actual: string, expected: string) => {
  const encoder = new TextEncoder()
  const [actualDigest, expectedDigest] = await Promise.all([
    crypto.subtle.digest("SHA-256", encoder.encode(actual)),
    crypto.subtle.digest("SHA-256", encoder.encode(expected)),
  ])

  const actualBytes = new Uint8Array(actualDigest)
  const expectedBytes = new Uint8Array(expectedDigest)
  let diff = actualBytes.length ^ expectedBytes.length

  for (let index = 0; index < actualBytes.length && index < expectedBytes.length; index += 1) {
    diff |= (actualBytes[index] ?? 0) ^ (expectedBytes[index] ?? 0)
  }

  return diff === 0
}

const getBasicAuthPassword = (request: Request) => {
  const authorization = request.headers.get("Authorization")
  if (!authorization?.startsWith("Basic ")) return null

  try {
    const decoded = atob(authorization.slice("Basic ".length).trim())
    const passwordStart = decoded.indexOf(":")
    return passwordStart === -1 ? decoded : decoded.slice(passwordStart + 1)
  } catch {
    return null
  }
}

const isDocsAuthorized = async (request: Request, password: string) => {
  const submittedPassword = getBasicAuthPassword(request)
  if (submittedPassword === null) return false
  return timingSafeStringEquals(submittedPassword, password)
}

const docsHtml = () => `<!doctype html>
<html lang="en">
  <head>
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <title>StarBar License API Docs</title>
    <style>
      body {
        margin: 0;
        font-family:
          Inter, ui-sans-serif, system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif;
      }
    </style>
  </head>
  <body>
    <script id="api-reference" type="application/json">
      ${encodeScriptJson(openApiSpec)}
    </script>
    <script>
      document.getElementById("api-reference").dataset.configuration = JSON.stringify({
        hideModels: false,
        hideTestRequestButton: true,
        layout: "modern",
        theme: "default"
      })
    </script>
    <script src="https://cdn.jsdelivr.net/npm/@scalar/api-reference@latest/dist/browser/standalone.min.js" crossorigin></script>
  </body>
</html>`

const withDocsAuth = async (request: Request, env: WorkerEnv, next: () => Response) => {
  if (!env.API_DOCS_PASSWORD) return docsUnavailableResponse()
  if (!(await isDocsAuthorized(request, env.API_DOCS_PASSWORD))) return unauthorizedDocsResponse()
  return next()
}

const withAdminAuth = async (request: Request, env: WorkerEnv, next: () => Promise<Response>) => {
  if (!env.API_DOCS_PASSWORD) return adminUnavailableResponse()
  if (!(await isDocsAuthorized(request, env.API_DOCS_PASSWORD))) return unauthorizedAdminResponse()
  return next()
}

const serveDocs = (request: Request, env: WorkerEnv) =>
  withDocsAuth(
    request,
    env,
    () =>
      new Response(docsHtml(), {
        headers: {
          "content-type": "text/html; charset=utf-8",
        },
      })
  )

const serveOpenApiSpec = (request: Request, env: WorkerEnv) =>
  withDocsAuth(
    request,
    env,
    () =>
      new Response(JSON.stringify(openApiSpec, null, 2), {
        headers: {
          "content-type": "application/json; charset=utf-8",
        },
      })
  )

const isDocsPath = (pathname: string) => pathname === "/docs" || pathname === "/docs/"
const isAdminPath = (pathname: string) => pathname === "/admin" || pathname === "/admin/"
const isAdminAssetPath = (pathname: string) =>
  pathname === "/admin/" || pathname.startsWith("/admin/assets/")
const isAdminDataPath = (pathname: string) => pathname === "/admin/data"
const isAdminFeedbackPath = (pathname: string) => pathname === "/admin/feedback"
const isAdminGrantPath = (pathname: string) => pathname === "/admin/grant"
const isAdminRetryEmailPath = (pathname: string) => pathname === "/admin/retry-email"
const isPurchaseSuccessPath = (pathname: string) =>
  pathname === "/purchase/success" || pathname === "/purchase/success/"
const isStripeWebhookPath = (pathname: string) =>
  pathname === "/v1/stripe-webhook" || pathname === "/v1/stripe-webhook/"

const htmlEscape = (value: string) =>
  value
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;")

const isRecord = (value: unknown): value is Record<string, unknown> =>
  typeof value === "object" && value !== null

interface PurchaseSuccessPageState {
  readonly kind: "success"
  readonly licenseKey: string
  readonly email: string
  readonly emailSent: boolean
  readonly alreadyProcessed: boolean
}

interface PurchaseErrorPageState {
  readonly kind: "error"
  readonly title: string
  readonly detail: string
}

type PurchasePageState = PurchaseSuccessPageState | PurchaseErrorPageState

const purchaseSuccessHtml = (state: PurchasePageState) => {
  const isSuccess = state.kind === "success"
  const title = isSuccess ? "Your StarBar license is ready." : state.title
  const detail = isSuccess
    ? state.emailSent
      ? "A copy has been sent to your purchase email. Save this key for StarBar activation."
      : "The license is ready, but the activation email could not be sent automatically. Save this key for StarBar activation."
    : state.detail
  const cardTitle = isSuccess
    ? state.alreadyProcessed
      ? "License already created"
      : "License created"
    : "Fulfillment needs attention"

  return `<!doctype html>
<html lang="en">
  <head>
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <meta name="robots" content="noindex" />
    <meta name="theme-color" content="#050505" />
    <title>${htmlEscape(title)} - StarBar</title>
    <style>
      :root {
        color-scheme: dark;
        --bg: #050505;
        --ink: #f4f4f1;
        --muted: rgba(244, 244, 241, 0.68);
        --hairline: rgba(244, 244, 241, 0.16);
        --panel: rgba(244, 244, 241, 0.08);
        --panel-strong: rgba(244, 244, 241, 0.13);
        --success: #69d982;
        --danger: #ef5555;
      }
      * { box-sizing: border-box; }
      body {
        margin: 0;
        min-height: 100vh;
        background:
          linear-gradient(rgba(244, 244, 241, 0.04) 1px, transparent 1px),
          linear-gradient(90deg, rgba(244, 244, 241, 0.04) 1px, transparent 1px),
          #050505;
        background-size: 46px 46px, 46px 46px, auto;
        color: var(--ink);
        font-family: ui-sans-serif, system-ui, -apple-system, BlinkMacSystemFont, "SF Pro Text", "Helvetica Neue", Arial, sans-serif;
      }
      header,
      main {
        width: min(100% - 48px, 1120px);
        margin: 0 auto;
      }
      header {
        min-height: 92px;
        display: flex;
        align-items: center;
        justify-content: space-between;
        gap: 20px;
        border-bottom: 1px solid var(--hairline);
      }
      .brand {
        color: var(--ink);
        text-decoration: none;
        font-weight: 800;
        font-size: 22px;
      }
      .actions {
        display: flex;
        gap: 10px;
      }
      a.button {
        min-height: 44px;
        display: inline-flex;
        align-items: center;
        justify-content: center;
        padding: 0 22px;
        border: 1px solid var(--hairline);
        border-radius: 999px;
        color: var(--ink);
        text-decoration: none;
        font-weight: 750;
      }
      a.button-primary {
        background: var(--ink);
        color: #050505;
      }
      main {
        padding: clamp(44px, 8vw, 96px) 0;
        display: grid;
        gap: clamp(30px, 6vw, 72px);
      }
      @media (min-width: 900px) {
        main {
          grid-template-columns: minmax(0, 1fr) minmax(380px, 0.62fr);
          align-items: start;
        }
      }
      .eyebrow {
        display: block;
        color: var(--muted);
        font-size: 12px;
        font-weight: 800;
        letter-spacing: 0.18em;
        text-transform: uppercase;
      }
      h1 {
        max-width: 760px;
        margin: 18px 0 24px;
        font-size: clamp(48px, 7vw, 92px);
        line-height: 0.92;
        letter-spacing: 0;
      }
      p {
        margin: 0;
        color: var(--muted);
        font-size: 18px;
        line-height: 1.62;
      }
      .hero-license {
        max-width: 720px;
        margin-top: 28px;
      }
      .card {
        display: grid;
        gap: 18px;
        padding: clamp(22px, 3vw, 34px);
        border: 1px solid var(--hairline);
        border-radius: 18px;
        background: linear-gradient(180deg, var(--panel-strong), transparent), var(--panel);
        box-shadow: 0 28px 80px rgba(0, 0, 0, 0.32);
      }
      .pulse {
        width: 48px;
        height: 48px;
        border-radius: 50%;
        background: ${isSuccess ? "var(--success)" : "var(--danger)"};
        box-shadow: 0 0 0 9px ${isSuccess ? "rgba(105, 217, 130, 0.14)" : "rgba(239, 85, 85, 0.14)"};
      }
      h2 {
        margin: 0;
        font-size: 34px;
        line-height: 1;
      }
      .license {
        display: ${isSuccess ? "grid" : "none"};
        gap: 12px;
        max-width: 100%;
        min-width: 0;
        padding: 18px;
        border: 1px solid var(--hairline);
        border-radius: 10px;
        background: rgba(0, 0, 0, 0.2);
        transition: border-color 160ms ease, background 160ms ease, box-shadow 160ms ease;
      }
      .license[data-copied="true"] {
        border-color: rgba(105, 217, 130, 0.7);
        background: rgba(105, 217, 130, 0.1);
        box-shadow: 0 0 0 3px rgba(105, 217, 130, 0.14);
      }
      .license-row {
        display: grid;
        grid-template-columns: minmax(0, 1fr) auto;
        gap: 12px;
        align-items: center;
        min-width: 0;
      }
      .label {
        color: var(--muted);
        font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
        font-size: 12px;
        letter-spacing: 0.12em;
      }
      code {
        display: block;
        width: 100%;
        min-width: 0;
        color: var(--ink);
        font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
        font-size: clamp(18px, 3vw, 24px);
        line-height: 1.35;
        overflow: visible;
        overflow-wrap: anywhere;
        user-select: all;
        white-space: normal;
        word-break: break-word;
      }
      small {
        color: var(--muted);
      }
      .copy-feedback {
        min-height: 18px;
        color: var(--success);
        font-weight: 750;
      }
      .copy-feedback:empty {
        display: none;
      }
      button.copy-button {
        min-height: 40px;
        padding: 0 16px;
        border: 1px solid var(--hairline);
        border-radius: 9px;
        background: var(--ink);
        color: #050505;
        cursor: pointer;
        font: inherit;
        font-weight: 800;
      }
      .card-actions {
        display: grid;
        gap: 10px;
      }
      .card-actions .button {
        border-radius: 10px;
      }
      @media (max-width: 640px) {
        header,
        main {
          width: min(100% - 32px, 1120px);
        }
        header {
          align-items: flex-start;
          flex-direction: column;
          padding: 22px 0;
        }
        .actions {
          width: 100%;
        }
        .actions .button {
          flex: 1;
        }
        .license-row {
          grid-template-columns: minmax(0, 1fr);
        }
        button.copy-button {
          width: 100%;
        }
      }
    </style>
  </head>
  <body>
    <header>
      <a class="brand" href="https://starbar.app/">StarBar</a>
      <nav class="actions" aria-label="Purchase actions">
        <a class="button" href="https://starbar.app/api/download/latest">Download</a>
        <a class="button button-primary" href="https://starbar.app/purchase/">Get StarBar</a>
      </nav>
    </header>
    <main>
      <section>
        <span class="eyebrow">${isSuccess ? "Purchase complete" : "Purchase issue"}</span>
        <h1>${htmlEscape(title)}</h1>
        <p>${htmlEscape(detail)}</p>
        <div class="license hero-license">
          <span class="label">LICENSE KEY</span>
          <div class="license-row">
            <code data-license-key>${isSuccess ? htmlEscape(state.licenseKey) : ""}</code>
            <button class="copy-button" type="button" data-copy-license>Copy</button>
          </div>
          <small class="copy-feedback" data-copy-feedback role="status" aria-live="polite"></small>
          <small>${
            isSuccess
              ? htmlEscape(
                  state.emailSent
                    ? `Sent to ${state.email}`
                    : `Email not sent automatically for ${state.email}`
                )
              : ""
          }</small>
        </div>
      </section>
      <section class="card" aria-live="polite">
        <span class="eyebrow">${isSuccess ? "Ready" : "Needs attention"}</span>
        <div class="pulse" aria-hidden="true"></div>
        <h2>${htmlEscape(cardTitle)}</h2>
        <p>${
          isSuccess
            ? htmlEscape(
                state.emailSent
                  ? "Open StarBar, choose Enter License Key, and paste the key below."
                  : "Copy this key now. You can also use the forgot license flow later with your purchase email."
              )
            : htmlEscape("Contact support and include your Stripe Checkout session id.")
        }</p>
        <div class="card-actions">
          <a class="button button-primary" href="https://starbar.app/api/download/latest">Download StarBar</a>
          <a class="button" href="https://starbar.app/support/">Contact support</a>
        </div>
      </section>
    </main>
    <script>
      (function () {
        var key = document.querySelector("[data-license-key]");
        var button = document.querySelector("[data-copy-license]");
        var license = document.querySelector(".license");
        var feedback = document.querySelector("[data-copy-feedback]");
        if (!key || !button) return;

        var value = key.textContent.trim();
        if (!value) {
          button.hidden = true;
          return;
        }

        function setCopied() {
          button.textContent = "Copied";
          button.setAttribute("aria-label", "License key copied");
          if (license) license.setAttribute("data-copied", "true");
          if (feedback) feedback.textContent = "Copied to clipboard.";
          window.setTimeout(function () {
            button.textContent = "Copy";
            button.removeAttribute("aria-label");
            if (license) license.removeAttribute("data-copied");
            if (feedback) feedback.textContent = "";
          }, 1600);
        }

        function fallbackCopy() {
          var field = document.createElement("textarea");
          field.value = value;
          field.setAttribute("readonly", "");
          field.style.position = "fixed";
          field.style.left = "-9999px";
          document.body.appendChild(field);
          field.select();
          document.execCommand("copy");
          document.body.removeChild(field);
        }

        button.addEventListener("click", function () {
          if (navigator.clipboard && navigator.clipboard.writeText) {
            navigator.clipboard.writeText(value).then(setCopied).catch(function () {
              fallbackCopy();
              setCopied();
            });
            return;
          }

          fallbackCopy();
          setCopied();
        });
      })();
    </script>
  </body>
</html>`
}

const purchasePageHeaders = {
  "content-type": "text/html; charset=utf-8",
  "cache-control": "no-store, private",
  "referrer-policy": "no-referrer",
  "x-content-type-options": "nosniff",
  "x-frame-options": "DENY",
}

const purchasePageResponse = (state: PurchasePageState, status = 200) =>
  new Response(purchaseSuccessHtml(state), {
    status,
    headers: purchasePageHeaders,
  })

const readJson = async (response: Response) => {
  try {
    return (await response.json()) as unknown
  } catch {
    return null
  }
}

const isAdminLicensesResponse = (value: unknown): value is AdminLicensesResponse =>
  isRecord(value) &&
  value.object === "adminLicenses" &&
  isRecord(value.summary) &&
  Array.isArray(value.licenses)

const isAdminFeedbackResponse = (value: unknown): value is AdminFeedbackResponse =>
  isRecord(value) && value.object === "adminFeedback" && Array.isArray(value.feedback)

const isGrantLicenseResponse = (value: unknown): value is GrantLicenseResponse =>
  isRecord(value) &&
  value.object === "licenseGrant" &&
  typeof value.licenseKey === "string" &&
  typeof value.email === "string" &&
  typeof value.emailSent === "boolean"

const isRetryActivationEmailResponse = (
  value: unknown
): value is RetryActivationEmailResponse =>
  isRecord(value) &&
  value.object === "activationEmailRetry" &&
  typeof value.licenseKey === "string" &&
  typeof value.email === "string" &&
  typeof value.emailSent === "boolean"

const adminSecurityHeaders = {
  "cache-control": "no-store, private",
  "referrer-policy": "no-referrer",
  "x-content-type-options": "nosniff",
  "x-frame-options": "DENY",
} as const

const withAdminSecurityHeaders = (response: Response) => {
  const headers = new Headers(response.headers)
  for (const [name, value] of Object.entries(adminSecurityHeaders)) {
    headers.set(name, value)
  }

  return new Response(response.body, {
    status: response.status,
    statusText: response.statusText,
    headers,
  })
}

const serveAdminData = async (request: Request, env: WorkerEnv, ctx: ExecutionContext) => {
  if (request.method !== "GET") return new Response(null, { status: 405 })

  return withAdminAuth(request, env, async () => {
    const { handler, dispose } = makeWorkerHandler(env)

    try {
      const response = await handler(
        new Request("https://license.starbar.app/v1/admin/licenses", {
          method: "GET",
          headers: {
            authorization: `Bearer ${env.ADMIN_API_TOKEN}`,
          },
        })
      )
      const body = await readJson(response)

      if (!response.ok || !isAdminLicensesResponse(body)) {
        return new Response(JSON.stringify({ error: "Could not load license administration data." }), {
          status: response.ok ? 502 : response.status,
          headers: {
            "content-type": "application/json; charset=utf-8",
            "cache-control": "no-store, private",
          },
        })
      }

      return new Response(JSON.stringify(body), {
        headers: {
          "content-type": "application/json; charset=utf-8",
          ...adminSecurityHeaders,
        },
      })
    } finally {
      ctx.waitUntil(dispose())
    }
  })
}

const serveAdminFeedback = async (request: Request, env: WorkerEnv, ctx: ExecutionContext) => {
  if (request.method !== "GET") return new Response(null, { status: 405 })

  return withAdminAuth(request, env, async () => {
    const { handler, dispose } = makeWorkerHandler(env)

    try {
      const response = await handler(
        new Request("https://license.starbar.app/v1/admin/feedback", {
          method: "GET",
          headers: {
            authorization: `Bearer ${env.ADMIN_API_TOKEN}`,
          },
        })
      )
      const body = await readJson(response)

      if (!response.ok || !isAdminFeedbackResponse(body)) {
        return new Response(JSON.stringify({ error: "Could not load feedback administration data." }), {
          status: response.ok ? 502 : response.status,
          headers: {
            "content-type": "application/json; charset=utf-8",
            "cache-control": "no-store, private",
          },
        })
      }

      return new Response(JSON.stringify(body), {
        headers: {
          "content-type": "application/json; charset=utf-8",
          ...adminSecurityHeaders,
        },
      })
    } finally {
      ctx.waitUntil(dispose())
    }
  })
}

const serveAdminGrant = async (request: Request, env: WorkerEnv, ctx: ExecutionContext) => {
  if (request.method !== "POST") return new Response(null, { status: 405 })

  return withAdminAuth(request, env, async () => {
    const { handler, dispose } = makeWorkerHandler(env)
    const payload = await request.text()

    try {
      const response = await handler(
        new Request("https://license.starbar.app/v1/grant-license", {
          method: "POST",
          headers: {
            authorization: `Bearer ${env.ADMIN_API_TOKEN}`,
            "content-type": request.headers.get("content-type") ?? "application/json",
          },
          body: payload,
        })
      )
      const body = await readJson(response)

      if (!response.ok) {
        return new Response(
          JSON.stringify(
            isRecord(body)
              ? body
              : { error: "Could not create the standalone license grant." }
          ),
          {
            status: response.status,
            headers: {
              "content-type": "application/json; charset=utf-8",
              ...adminSecurityHeaders,
            },
          }
        )
      }

      if (!isGrantLicenseResponse(body)) {
        return new Response(JSON.stringify({ error: "License grant response was not recognized." }), {
          status: 502,
          headers: {
            "content-type": "application/json; charset=utf-8",
            ...adminSecurityHeaders,
          },
        })
      }

      return new Response(JSON.stringify(body), {
        headers: {
          "content-type": "application/json; charset=utf-8",
          ...adminSecurityHeaders,
        },
      })
    } finally {
      ctx.waitUntil(dispose())
    }
  })
}

const serveAdminRetryEmail = async (request: Request, env: WorkerEnv, ctx: ExecutionContext) => {
  if (request.method !== "POST") return new Response(null, { status: 405 })

  return withAdminAuth(request, env, async () => {
    const { handler, dispose } = makeWorkerHandler(env)
    const payload = await request.text()

    try {
      const response = await handler(
        new Request("https://license.starbar.app/v1/admin/retry-email", {
          method: "POST",
          headers: {
            authorization: `Bearer ${env.ADMIN_API_TOKEN}`,
            "content-type": request.headers.get("content-type") ?? "application/json",
          },
          body: payload,
        })
      )
      const body = await readJson(response)

      if (!response.ok) {
        return new Response(
          JSON.stringify(
            isRecord(body)
              ? body
              : { error: "Could not retry the activation email." }
          ),
          {
            status: response.status,
            headers: {
              "content-type": "application/json; charset=utf-8",
              ...adminSecurityHeaders,
            },
          }
        )
      }

      if (!isRetryActivationEmailResponse(body)) {
        return new Response(JSON.stringify({ error: "Activation email retry response was not recognized." }), {
          status: 502,
          headers: {
            "content-type": "application/json; charset=utf-8",
            ...adminSecurityHeaders,
          },
        })
      }

      return new Response(JSON.stringify(body), {
        headers: {
          "content-type": "application/json; charset=utf-8",
          ...adminSecurityHeaders,
        },
      })
    } finally {
      ctx.waitUntil(dispose())
    }
  })
}

const serveAdminAsset = async (request: Request, env: WorkerEnv) => {
  if (request.method !== "GET" && request.method !== "HEAD") {
    return new Response(null, { status: 405 })
  }

  return withAdminAuth(request, env, async () => {
    const url = new URL(request.url)

    if (url.pathname === "/admin") {
      url.pathname = "/admin/"
      return Response.redirect(url.toString(), 302)
    }

    const response = await env.ASSETS.fetch(new Request(url.toString(), request))
    if (response.status === 404) {
      return new Response("Admin asset not found.", {
        status: 404,
        headers: {
          "content-type": "text/plain; charset=utf-8",
          ...adminSecurityHeaders,
        },
      })
    }

    return withAdminSecurityHeaders(response)
  })
}

const stripeWebhookJson = (body: Record<string, unknown>, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: {
      "content-type": "application/json; charset=utf-8",
      "cache-control": "no-store",
      "x-content-type-options": "nosniff",
    },
  })

const stripeSignatureToleranceSeconds = 300

const parseStripeSignatureHeader = (header: string) => {
  const values = header.split(",").map((part) => part.trim())
  const timestamp = values
    .find((part) => part.startsWith("t="))
    ?.slice("t=".length)
  const signatures = values
    .filter((part) => part.startsWith("v1="))
    .map((part) => part.slice("v1=".length))
    .filter((signature) => signature.length > 0)

  if (!timestamp || signatures.length === 0) return null

  const parsedTimestamp = Number(timestamp)
  if (!Number.isFinite(parsedTimestamp)) return null

  return {
    timestamp: parsedTimestamp,
    signatures,
  }
}

const bytesToHex = (bytes: ArrayBuffer) =>
  Array.from(new Uint8Array(bytes))
    .map((byte) => byte.toString(16).padStart(2, "0"))
    .join("")

const stripeSignatureForPayload = async (payload: string, timestamp: number, secret: string) => {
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
  return bytesToHex(signature)
}

const verifyStripeWebhookSignatureWithSecret = async (
  payload: string,
  signatureHeader: string,
  secret: string
) => {
  const parsed = parseStripeSignatureHeader(signatureHeader)
  if (!parsed) return false

  const ageSeconds = Math.abs(Date.now() / 1000 - parsed.timestamp)
  if (ageSeconds > stripeSignatureToleranceSeconds) return false

  const expectedSignature = await stripeSignatureForPayload(payload, parsed.timestamp, secret)
  for (const signature of parsed.signatures) {
    if (await timingSafeStringEquals(signature, expectedSignature)) return true
  }

  return false
}

const stripeWebhookSecrets = (env: WorkerEnv) =>
  [
    env.STRIPE_TEST_WEBHOOK_SECRET || env.STRIPE_WEBHOOK_SECRET
      ? {
          stripeMode: "test" as const,
          secret: env.STRIPE_TEST_WEBHOOK_SECRET ?? env.STRIPE_WEBHOOK_SECRET ?? "",
        }
      : null,
    env.STRIPE_LIVE_WEBHOOK_SECRET
      ? {
          stripeMode: "live" as const,
          secret: env.STRIPE_LIVE_WEBHOOK_SECRET,
        }
      : null,
  ].filter(
    (entry): entry is { readonly stripeMode: StripeMode; readonly secret: string } =>
      entry !== null && entry.secret.length > 0
  )

const verifyStripeWebhookSignature = async (
  payload: string,
  signatureHeader: string,
  env: WorkerEnv
) => {
  for (const entry of stripeWebhookSecrets(env)) {
    if (await verifyStripeWebhookSignatureWithSecret(payload, signatureHeader, entry.secret)) {
      return entry.stripeMode
    }
  }

  return null
}

const checkoutSessionIdFromStripeEvent = (event: Record<string, unknown>) => {
  const data = event.data
  if (!isRecord(data)) return null

  const object = data.object
  if (!isRecord(object)) return null
  if (object.object !== "checkout.session") return null

  return typeof object.id === "string" ? object.id : null
}

const fulfillableCheckoutSessionEvents = new Set([
  "checkout.session.completed",
  "checkout.session.async_payment_succeeded",
])

const serveStripeWebhook = async (
  request: Request,
  env: WorkerEnv,
  ctx: ExecutionContext
) => {
  if (request.method !== "POST") {
    logRequestEvent(request, "warn", "stripeWebhook_reject", {
      reason: "methodNotAllowed",
      method: request.method,
    })
    return stripeWebhookJson({ error: "Method not allowed" }, 405)
  }
  if (stripeWebhookSecrets(env).length === 0) {
    logRequestEvent(request, "error", "stripeWebhook_reject", {
      reason: "missingWebhookSecrets",
    })
    return stripeWebhookJson(
      {
        error: "Stripe webhook secrets are not configured.",
      },
      503
    )
  }

  const signatureHeader = request.headers.get("Stripe-Signature")
  if (!signatureHeader) {
    logRequestEvent(request, "warn", "stripeWebhook_reject", {
      reason: "missingSignatureHeader",
    })
    return stripeWebhookJson(
      {
        error: "Missing Stripe-Signature header.",
      },
      400
    )
  }

  const payload = await request.text()
  const stripeMode = await verifyStripeWebhookSignature(
    payload,
    signatureHeader,
    env
  )

  if (!stripeMode) {
    logRequestEvent(request, "warn", "stripeWebhook_reject", {
      reason: "invalidSignature",
    })
    return stripeWebhookJson(
      {
        error: "Invalid Stripe webhook signature.",
      },
      400
    )
  }

  let event: unknown
  try {
    event = JSON.parse(payload)
  } catch {
    logRequestEvent(request, "warn", "stripeWebhook_reject", {
      reason: "invalidJson",
      stripeMode,
    })
    return stripeWebhookJson(
      {
        error: "Stripe webhook payload was not valid JSON.",
      },
      400
    )
  }

  if (!isRecord(event) || typeof event.id !== "string" || typeof event.type !== "string") {
    logRequestEvent(request, "warn", "stripeWebhook_reject", {
      reason: "missingEventMetadata",
      stripeMode,
    })
    return stripeWebhookJson(
      {
        error: "Stripe webhook payload was missing an event id or type.",
      },
      400
    )
  }

  logRequestEvent(request, "info", "stripeWebhook_received", {
    eventId: event.id,
    eventType: event.type,
    stripeMode,
  })

  if (typeof event.livemode === "boolean" && event.livemode !== (stripeMode === "live")) {
    logRequestEvent(request, "warn", "stripeWebhook_reject", {
      reason: "livemodeMismatch",
      eventId: event.id,
      eventType: event.type,
      stripeMode,
    })
    return stripeWebhookJson(
      {
        error: "Stripe webhook livemode did not match the verified endpoint secret.",
        eventId: event.id,
        stripeMode,
      },
      400
    )
  }

  if (!fulfillableCheckoutSessionEvents.has(event.type)) {
    logRequestEvent(request, "info", "stripeWebhook_ignored", {
      eventId: event.id,
      eventType: event.type,
      stripeMode,
    })
    return stripeWebhookJson({
      object: "stripeWebhook",
      received: true,
      ignored: true,
      eventId: event.id,
      eventType: event.type,
      stripeMode,
    })
  }

  const stripeCheckoutSessionId = checkoutSessionIdFromStripeEvent(event)
  if (!stripeCheckoutSessionId) {
    logRequestEvent(request, "warn", "stripeWebhook_reject", {
      reason: "missingCheckoutSession",
      eventId: event.id,
      eventType: event.type,
      stripeMode,
    })
    return stripeWebhookJson(
      {
        error: "Stripe checkout session webhook did not include a Checkout Session id.",
        eventId: event.id,
        eventType: event.type,
      },
      400
    )
  }

  const { handler, dispose } = makeWorkerHandler(env)

  try {
    const response = await handler(
      new Request("https://license.starbar.app/v1/post-purchase", {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ stripeCheckoutSessionId, stripeMode }),
      })
    )
    const body = await readJson(response)

    if (!response.ok) {
      logRequestEvent(request, "error", "stripeWebhook_fulfillmentFailed", {
        eventId: event.id,
        eventType: event.type,
        stripeMode,
        stripeCheckoutSessionFingerprint: await identifierFingerprint(stripeCheckoutSessionId),
        status: response.status,
      })
      return stripeWebhookJson(
        {
          error: "Stripe webhook was received, but purchase fulfillment failed.",
          eventId: event.id,
          eventType: event.type,
          status: response.status,
          detail:
            isRecord(body) && typeof body.detail === "string"
              ? body.detail
              : "The checkout session could not be fulfilled.",
        },
        500
      )
    }

    logRequestEvent(request, "info", "stripeWebhook_fulfilled", {
      eventId: event.id,
      eventType: event.type,
      stripeMode,
      stripeCheckoutSessionFingerprint: await identifierFingerprint(stripeCheckoutSessionId),
      emailSent: isRecord(body) ? body.emailSent === true : undefined,
      alreadyProcessed: isRecord(body) ? body.alreadyProcessed === true : undefined,
    })

    return stripeWebhookJson({
      object: "stripeWebhook",
      received: true,
      ignored: false,
      eventId: event.id,
      eventType: event.type,
      stripeMode,
      stripeCheckoutSessionId,
      fulfillment: body,
    })
  } finally {
    ctx.waitUntil(dispose())
  }
}

const servePurchaseSuccess = async (
  request: Request,
  env: WorkerEnv,
  ctx: ExecutionContext
) => {
  if (request.method === "HEAD") {
    return new Response(null, {
      status: 200,
      headers: purchasePageHeaders,
    })
  }
  if (request.method !== "GET") {
    logRequestEvent(request, "warn", "purchaseSuccess_reject", {
      reason: "methodNotAllowed",
      method: request.method,
    })
    return new Response(null, { status: 405 })
  }

  const url = new URL(request.url)
  const sessionId = url.searchParams.get("session_id")
  if (!sessionId) {
    logRequestEvent(request, "warn", "purchaseSuccess_reject", {
      reason: "missingCheckoutSession",
    })
    return purchasePageResponse(
      {
        kind: "error",
        title: "We could not find a checkout session.",
        detail:
          "Open this page from the Stripe Checkout redirect, or contact support if you completed payment.",
      },
      400
    )
  }

  const stripeCheckoutSessionFingerprint = await identifierFingerprint(sessionId)
  logRequestEvent(request, "info", "purchaseSuccess_fulfillmentStart", {
    stripeCheckoutSessionFingerprint,
  })

  const { handler, dispose } = makeWorkerHandler(env)

  try {
    const response = await handler(
      new Request("https://license.starbar.app/v1/post-purchase", {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ stripeCheckoutSessionId: sessionId }),
      })
    )
    const body = await readJson(response)

    if (!response.ok) {
      logRequestEvent(request, "warn", "purchaseSuccess_fulfillmentFailed", {
        stripeCheckoutSessionFingerprint,
        status: response.status,
      })
      return purchasePageResponse(
        {
          kind: "error",
          title: isRecord(body) && typeof body.title === "string" ? body.title : "Could not create the license",
          detail:
            isRecord(body) && typeof body.detail === "string"
              ? body.detail
              : "Please contact support and include your Stripe Checkout session id.",
        },
        response.status
      )
    }

    if (
      !isRecord(body) ||
      typeof body.licenseKey !== "string" ||
      typeof body.email !== "string"
    ) {
      logRequestEvent(request, "error", "purchaseSuccess_incompleteResponse", {
        stripeCheckoutSessionFingerprint,
        status: response.status,
      })
      return purchasePageResponse(
        {
          kind: "error",
          title: "The license response was incomplete.",
          detail: "Please contact support and include your Stripe Checkout session id.",
        },
        502
      )
    }

    logRequestEvent(request, "info", "purchaseSuccess_fulfilled", {
      stripeCheckoutSessionFingerprint,
      emailSent: body.emailSent === true,
      alreadyProcessed: body.alreadyProcessed === true,
    })

    return purchasePageResponse({
      kind: "success",
      licenseKey: body.licenseKey,
      email: body.email,
      emailSent: body.emailSent === true,
      alreadyProcessed: body.alreadyProcessed === true,
    })
  } finally {
    ctx.waitUntil(dispose())
  }
}

const handleFetch = async (request: Request, env: WorkerEnv, ctx: ExecutionContext) => {
  if (request.method === "OPTIONS") {
    return corsPreflight(request)
  }

  const url = new URL(request.url)
  if (isStripeWebhookPath(url.pathname)) {
    return serveStripeWebhook(request, env, ctx)
  }
  if (isAdminDataPath(url.pathname)) {
    return serveAdminData(request, env, ctx)
  }
  if (isAdminFeedbackPath(url.pathname)) {
    return serveAdminFeedback(request, env, ctx)
  }
  if (isAdminGrantPath(url.pathname)) {
    return serveAdminGrant(request, env, ctx)
  }
  if (isAdminRetryEmailPath(url.pathname)) {
    return serveAdminRetryEmail(request, env, ctx)
  }
  if (isAdminPath(url.pathname) || isAdminAssetPath(url.pathname)) {
    return serveAdminAsset(request, env)
  }
  if (isDocsPath(url.pathname)) {
    if (request.method !== "GET") return new Response(null, { status: 405 })
    return serveDocs(request, env)
  }
  if (url.pathname === "/openapi.json") {
    if (request.method !== "GET") return new Response(null, { status: 405 })
    return serveOpenApiSpec(request, env)
  }
  if (isPurchaseSuccessPath(url.pathname)) {
    return servePurchaseSuccess(request, env, ctx)
  }

  const { handler, dispose } = makeWorkerHandler(env)

  try {
    const response = await handler(request)
    return applyCors(request, response)
  } finally {
    ctx.waitUntil(dispose())
  }
}

export default {
  async fetch(request, env, ctx) {
    return observeRequest(request, (observedRequest) => handleFetch(observedRequest, env, ctx))
  },
} satisfies ExportedHandler<WorkerEnv>
