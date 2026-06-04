# StarBar website

Static Astro site for StarBar.

## Framework

- Astro static output.
- Plain Astro components and scoped CSS.
- No client-side framework.
- Deployed output is `dist/`.

## Design Translation

The structure is inspired by the TodoAlarm Astro site: hero, product art,
feature sequence, telemetry highlight, supporting value props, purchase,
latest-release download actions, notes, support, privacy, and terms.

The visual language comes from the StarBar macOS app:

- Near-black surfaces with thin white dividers.
- NeoDIN for interface text and Roboto Mono for numeric telemetry.
- 8-12px radii, compact controls, and dense scan-friendly layout.
- Amber, green, and red used only as status colors.
- Product imagery rendered from the app snapshot harness.

## Local Dev

```sh
pnpm install
pnpm dev
pnpm build
pnpm preview
```

The site expects Node 22 or newer.

## Support Form

The support form posts to the Cloudflare Pages Function at `/api/support`. The
function forwards submissions into the Megabox inbox form endpoint so messages
land in `support@starbar.app`.

Required Pages secret:

```sh
pnpm exec wrangler pages secret put INBOX_FORM_TOKEN --project-name starbar
```

Optional Turnstile configuration:

```sh
PUBLIC_TURNSTILE_SITE_KEY=your-public-site-key
TURNSTILE_SECRET_KEY=your-private-secret-key
```

## Latest Download

Download buttons point to `/api/download/latest`, a Cloudflare Pages Function
that finds the `.dmg` asset on the latest `anglinb/StarBar` GitHub Release and
streams it back as an attachment. This keeps the website CTA as a direct DMG
download instead of sending visitors to GitHub Releases.
