# StarBar License Worker

Cloudflare Worker for StarBar license fulfillment and device activation. The
Worker is configured for `license.starbar.app` and stores license state in D1.

## Endpoints

The OpenAPI docs are available at `/docs` and the raw spec is available at
`/openapi.json`. Both are protected by HTTP Basic auth using `API_DOCS_PASSWORD`.
Any username is accepted; the password must match.

Most app endpoints are `POST` requests under `/v1`.

- `/status`
  - Request: `{ "DeviceID": "device-id", "LicenseKey": "STARBAR-XXXX-XXXX-XXXX-XXXX" }`
  - Returns whether the license is available, active on this device, active on
    another device, revoked, or refunded.
  - Responses include an ECDSA P-256 signature that the Mac app verifies before
    trusting an `active` status.
- `/activate`
  - Request: `{ "DeviceID": "device-id", "LicenseKey": "STARBAR-XXXX-XXXX-XXXX-XXXX" }`
  - Binds the license to the current device. Repeating the request from the same
    device is idempotent; another device receives a 409 error.
- `/checkout-session`
  - Request: `{ "plan": "founders", "stripeMode": "live", "email": "buyer@example.com" }`
  - Creates a Stripe Checkout Session for the matching configured StarBar Price ID and
    returns `{ "stripeMode": "live", "stripeCheckoutSessionId": "cs_...", "url": "https://checkout.stripe.com/..." }`.
    `founders` creates a one-time payment Checkout Session and `annual` creates
    a subscription Checkout Session. The `plan` field defaults to `founders`;
    `stripeMode` defaults to `live`; the `email` field is optional. Live mode
    requires `STRIPE_LIVE_SECRET_KEY`, `STRIPE_LIVE_ANNUAL_PRICE_ID`, and
    `STRIPE_LIVE_FOUNDERS_PRICE_ID`.
    Payment methods are managed in Stripe because the Worker does not pass
    `payment_method_types`.
- `/post-purchase`
  - Request: `{ "stripeCheckoutSessionId": "cs_...", "stripeMode": "live" }`
  - Fetches the Checkout Session from Stripe, stores the purchaser email,
    generates a license key, and sends the activation email from
    `support@starbar.app` through the Cloudflare Send Email binding. `stripeMode`
    is optional and is inferred from `cs_test_...` session IDs when omitted.
- `/forgot-license`
  - Request: `{ "email": "buyer@example.com" }`
  - Looks up active licenses for that email and sends a recovery email from
    `support@starbar.app` if any exist. The response is intentionally the same
    whether or not an active license was found.
- `/grant-license`
  - Header: `Authorization: Bearer <ADMIN_API_TOKEN>`
  - Request: `{ "email": "friend@example.com", "sendEmail": true }`
  - Generates a standalone license grant for someone without a Stripe Checkout
    Session. `sendEmail` defaults to `true`; set it to `false` to create the
    license without sending the activation email.
- `GET /v1/admin/licenses`
  - Header: `Authorization: Bearer <ADMIN_API_TOKEN>`
  - Returns summary counts and the newest 250 licenses with purchaser email,
    source, Stripe Checkout Session ID, status, and activation details.
- `/stripe-webhook`
  - Stripe webhook endpoint for `checkout.session.completed`.
  - Verifies the `Stripe-Signature` header with `STRIPE_TEST_WEBHOOK_SECRET` or
    `STRIPE_LIVE_WEBHOOK_SECRET`, then fulfills the Checkout Session through the
    same idempotent post-purchase flow.

## Admin dashboard

`/admin` serves the Vite React TypeScript admin app for purchases, standalone
grants, and activation state. It uses HTTP Basic auth. Any username is accepted;
the password must match `API_DOCS_PASSWORD`.

The browser app loads data from `GET /admin/data`, which is also protected by
`API_DOCS_PASSWORD`. The Worker uses `ADMIN_API_TOKEN` internally when proxying
that request to `GET /v1/admin/licenses`, so the admin bearer token is never sent
to the browser.

`pnpm admin:dev` serves the admin app locally with mock `/admin/data` responses.

## Setup

```sh
pnpm install
pnpm exec wrangler d1 create starbar-license
pnpm exec wrangler secret put STRIPE_TEST_SECRET_KEY
pnpm exec wrangler secret put STRIPE_LIVE_SECRET_KEY
pnpm exec wrangler secret put STRIPE_TEST_WEBHOOK_SECRET
pnpm exec wrangler secret put STRIPE_LIVE_WEBHOOK_SECRET
pnpm exec wrangler secret put ADMIN_API_TOKEN
pnpm exec wrangler secret put LICENSE_STATUS_SIGNING_PRIVATE_KEY
pnpm exec wrangler secret put API_DOCS_PASSWORD
```

Put the D1 `database_id` from `wrangler d1 create` into `wrangler.toml`, then
apply the migration:

```sh
pnpm d1:migrate:local
pnpm d1:migrate:remote
```

Cloudflare Email Routing/Send Email must be enabled for `starbar.app` before the
`SEND_LICENSE_EMAIL` binding can send from `support@starbar.app`.

Secrets can also be synced from Doppler without writing values to disk:

```sh
DOPPLER_PROJECT=starbar-license DOPPLER_CONFIG=prd pnpm secrets:sync
```

For Stripe sandbox mode, set `STRIPE_TEST_SECRET_KEY` to a `sk_test_...` key. The
current sandbox Product, Price, and webhook endpoint IDs are:

- Product: `prod_UdafYtKXMhktWd`
- Annual, $19/year: `price_1TeJUDHNtOpw9OBVYUPNNtYo`
- Founders Edition, $49 lifetime: `price_1TeJUDHNtOpw9OBVrOoSNCmv`
- Webhook endpoint: `we_1TeKMjHNtOpw9OBVNXRys5qE`
- Tax code: `txcd_10103100` (`Software as a service (SaaS) - electronic download - personal use`)

For live mode, set `STRIPE_LIVE_SECRET_KEY`, `STRIPE_LIVE_ANNUAL_PRICE_ID`,
`STRIPE_LIVE_FOUNDERS_PRICE_ID`, create a live webhook endpoint for
`https://license.starbar.app/v1/stripe-webhook`, and set
`STRIPE_LIVE_WEBHOOK_SECRET` with the live endpoint secret. Founders Edition
should use a $99 one-time Price plus `STRIPE_LIVE_FOUNDERS_COUPON_ID` for the
$50 checkout discount. The worker auto-applies that coupon to Founders Checkout
Sessions when it is configured. Checkout Session creation always sends
`managed_payments[enabled]=true` with Stripe API version `2026-03-04.preview`;
keep Managed Payments active in Stripe Dashboard and use Managed Payments
eligible product tax codes. The legacy
`STRIPE_SECRET_KEY`, `STRIPE_ANNUAL_PRICE_ID`, `STRIPE_FOUNDERS_PRICE_ID`, and
`STRIPE_WEBHOOK_SECRET` names are still accepted as sandbox fallbacks only.

The current live Product and Price IDs are:

- Product: `prod_Ude9SrxdYrQxk0`
- Annual, $19/year: `price_1TeMr9HQdZQbVLHyDHFtudby`
- Founders Edition legacy direct $49 lifetime: `price_1TeMrAHQdZQbVLHybvnhVBX2`
- Founders Edition target $99 lifetime: `price_1TeNSaHQdZQbVLHygrAISE7w`
- Founders Edition target $50 off Coupon: `fcUApOTl`
- Webhook endpoint: `we_1TeMtgHQdZQbVLHy05jNj577`

## Development

```sh
pnpm admin:dev
pnpm admin:build
pnpm build
pnpm test:run
pnpm exec wrangler deploy --dry-run
pnpm deploy
```
