# StarBar SEO Growth Plan

Date: June 3, 2026

## Goal

Build `starbar.app` from a compact product site into the best independent web resource for Mac users who rely on Starlink and need faster access to connection health, outage context, obstruction state, latency, throughput, and power draw.

StarBar's defensible positioning is narrow and strong:

- Native macOS menu bar companion for Starlink.
- Local-network-first telemetry, not an account dashboard clone.
- Useful for unstable Starlink setups, digital nomads, RV users, van-life users, Starlink Mini users, and anyone whose Mac is their primary work surface.
- Independent from Starlink, SpaceX, and Apple.

## Current Site Baseline

The Astro website already has a good technical foundation:

- `website/src/layouts/Base.astro` includes canonical URLs, viewport, `lang`, Open Graph, Twitter card metadata, and GA4.
- `website/src/pages/sitemap.xml.ts` lists the current static pages.
- `website/public/robots.txt` allows crawling and points to the sitemap.
- The home page has strong app-specific copy and screenshots for latency, ping success, throughput, power draw, events, obstructions, alignment, hardware, network clients, radio/interface stats, speed tests, and partial telemetry.
- The site is currently shallow: home, purchase, support, license recovery, privacy, terms, and purchase success.

The main SEO gap is not a missing checklist item. It is that the site does not yet expose enough crawlable pages for the Starlink problems StarBar helps solve.

## Data Pulled

DataForSEO research artifacts are in `docs/seo-data/`:

- `seed-search-volume.csv`
- `expanded-search-volume.csv`
- `serp-summary.csv`
- `expanded-serp-summary.csv`
- `keyword-ideas.csv`

The broad keyword ideas endpoint produced noisy generic terms for words like "app" and "speed test", so the prioritization below relies most heavily on the Starlink-specific seed and expanded search-volume pulls.

## Search Demand Summary

Approximate monthly US search volume from DataForSEO:

| Cluster | Example queries | Volume signal | What it means for StarBar |
| --- | --- | ---: | --- |
| Official app / Mac app | `starlink app` 12,100, `starlink app for mac` 70, `starlink desktop app` 50, `starlink mac app` 10 | High brand demand, low native-Mac volume | Build the clearest "Starlink app for Mac" answer, but position StarBar as a companion, not the official mobile app. |
| Status and outage | `starlink outages` 49,500, `is starlink down` 14,800, `starlink outage map` 8,100, `starlink outage today` 4,400, `starlink status page` 1,900 | Very high | Hard to win head terms, but excellent for diagnostic explainers: "global outage vs local dish/router issue." |
| Diagnostics | `starlink speed test` 2,400, `starlink latency` 1,300, `starlink ping` 480, `starlink packet loss` 90, `starlink monitor` 70, `starlink diagnostics` 20 | Medium and highly relevant | These match StarBar's actual app surface and should become feature + guide pages. |
| Obstructions and alignment | `starlink obstruction` 390, `starlink obstruction map` 390, `starlink obstructed` 390, `starlink alignment` 170, `starlink obstruction test` 90 | Medium | StarBar can show product screenshots and local telemetry context, which many generic guides cannot. |
| Starlink Mini / off-grid power | `starlink mini battery` 2,900, `starlink mini battery pack` 2,400, `starlink mini power consumption` 880, `starlink mini power draw` 320, `starlink mini wattage` 320 | Medium with high buyer value | A strong nomad/off-grid cluster. StarBar's menu bar power draw is an excellent product tie-in. |
| Router/network setup | `starlink ethernet adapter` 22,200, `starlink bypass mode` 590, `starlink bridge mode` 140, `starlink connection issues` 210 | High to medium | Useful, but be selective. Some queries are accessory/setup intent rather than app intent. |
| Local API / telemetry | `starlink api` 170, `starlink grpc` 40, `starlink api documentation` 30, `starlink local api` no reported volume | Low but credible | Good for trust, developer links, and technical authority. Not the first conversion cluster. |

## SERP Observations

The inspected SERPs are mostly owned by official Starlink pages, app stores, Reddit, YouTube, Downdetector/status tools, and general publishers.

Most important openings:

- `starlink app for mac` has official app-store results, Reddit threads asking for a Mac app, and wrapper-style desktop app pages. StarBar can be the page that plainly says: there is an official mobile app, and StarBar is the native Mac menu bar companion for local telemetry.
- `starlink obstruction map`, `starlink ping test`, `starlink latency`, and `starlink mini power draw` include forum/community content. A real app with real screenshots can compete on usefulness and clarity.
- `is starlink down` and `starlink outage today` are dominated by status pages and official pages. StarBar should not pretend to be a live global outage tracker unless that feature exists. The page angle should be diagnostic: how to tell a global Starlink outage from local obstruction, router, Wi-Fi, or dish issues.

## Recommended Architecture

Use a small hub-and-spoke structure. Keep the product path short and make resources discoverable from crawlable links.

```text
/
/purchase/
/support/

/starlink-app-for-mac/

/features/
/features/latency/
/features/ping-success/
/features/throughput/
/features/power-draw/
/features/outages/
/features/obstructions/
/features/router-and-clients/
/features/speed-test/

/resources/
/resources/starlink-not-working/
/resources/is-starlink-down/
/resources/starlink-speed-test-latency-ping/
/resources/starlink-obstruction-map/
/resources/starlink-mini-power-consumption/
/resources/starlink-keeps-disconnecting/
/resources/starlink-bypass-mode-and-local-telemetry/
/resources/starlink-local-api/
```

This gives the site three clear layers:

- Product intent: buy/download StarBar.
- Feature intent: show what StarBar can monitor.
- Problem intent: help people diagnose real Starlink issues, then show where StarBar helps.

## Page Priorities

| Priority | Page | Primary query | Why build it | CTA |
| --- | --- | --- | --- | --- |
| P0 | `/starlink-app-for-mac/` | `starlink app for mac` | Directly owns StarBar's native Mac positioning. SERP has Reddit demand and weak desktop-wrapper alternatives. | Download StarBar / Get StarBar |
| P0 | `/features/` | `starlink monitor`, `starlink dashboard`, `starlink diagnostics` | Turns current home-page capabilities into a crawlable hub. | Download |
| P0 | `/features/latency/` | `starlink latency`, `starlink ping`, `starlink packet loss` | Strong fit to menu bar latency and ping success modes. | Show latency in menu bar |
| P0 | `/features/power-draw/` | `starlink power consumption`, `starlink mini power consumption`, `starlink mini watts` | Strong nomad/off-grid value. | Monitor Starlink power draw |
| P1 | `/resources/starlink-not-working/` | `starlink not working`, `starlink connection issues`, `starlink no internet` | High-volume diagnostic page with clear local-vs-network framing. | Use StarBar to check local telemetry |
| P1 | `/resources/is-starlink-down/` | `is starlink down`, `starlink outage today`, `starlink status page` | High volume, but needs careful promise: diagnostic checklist, not fake live status. | Download StarBar for local status |
| P1 | `/resources/starlink-obstruction-map/` | `starlink obstruction map`, `starlink obstruction`, `starlink obstructed` | Product can show obstruction state and history context. | See obstruction state from your Mac |
| P1 | `/resources/starlink-mini-power-consumption/` | `starlink mini power consumption`, `starlink mini battery`, `starlink mini power draw` | Strong digital nomad/RV/off-grid cluster. | Track watts in the menu bar |
| P2 | `/resources/starlink-speed-test-latency-ping/` | `starlink speed test`, `starlink ping test`, `starlink latency test` | Explains speed vs latency vs packet success. | Run/check diagnostics with StarBar |
| P2 | `/resources/starlink-local-api/` | `starlink api`, `starlink grpc`, `starlink local api` | Technical credibility and developer/link potential. | Download StarBar / read local telemetry limits |

## Template Requirements

### Product Landing Page

Use for `/starlink-app-for-mac/`.

Required modules:

- H1: "Starlink app for Mac" or close variant.
- Clear distinction between official Starlink mobile app and StarBar as an independent native Mac companion.
- Product screenshots above the fold.
- Feature comparison: official app vs StarBar.
- Use cases: menu bar status, video calls, off-grid power, obstruction diagnosis, router/client context.
- Trust block: local-network-first, no Starlink password required for core diagnostics, independent/non-affiliated.
- FAQ block.
- Strong CTA to download and purchase.

Suggested title:

```text
Starlink App for Mac | Native Starlink Menu Bar Telemetry | StarBar
```

Suggested description:

```text
StarBar is an independent native macOS companion for Starlink that shows latency, ping success, outages, obstructions, throughput, and power draw from your menu bar.
```

### Feature Page

Use for `/features/*`.

Required modules:

- H1 focused on the metric or diagnostic.
- App screenshot or rendered UI detail.
- "What this tells you" section.
- "When it matters" section for unstable connections, calls, RV/nomad/off-grid setups.
- "What StarBar can and cannot know locally" section.
- Related resources.
- CTA.

### Resource Guide

Use for `/resources/*`.

Required modules:

- Short answer at the top.
- Diagnostic checklist.
- How to read the signal in StarBar.
- Common causes.
- When to check official Starlink app/support.
- Related feature pages.
- FAQ.
- Updated date and clear authorship/publisher.

## Structured Data

Add structured-data support at the template level rather than hand-writing it in every page.

Recommended implementation:

- Add a `structuredData?: object | object[]` prop to `Base.astro`.
- Render JSON-LD scripts in the head.
- Add `BreadcrumbList` on feature/resource pages.
- Add `SoftwareApplication` on the home page and `/starlink-app-for-mac/`.
- Add `FAQPage` only when the visible FAQ is substantial and page-specific.
- Add `Article` or `TechArticle` on resource pages.

Keep schema conservative and make sure every marked-up claim is visible on the page.

## Internal Linking Rules

- Header: add `Features` and `Resources` once those hubs exist.
- Home page: each "Everything in your menu bar" card should link to its matching feature page.
- Feature pages: link to related troubleshooting guides and purchase/download.
- Resource pages: link back to one primary feature page and two related guides.
- Purchase page: link to `/starlink-app-for-mac/` and `/features/`.
- Footer: keep product/support/legal links, add `Features`, `Resources`, and `Starlink app for Mac`.

Important pages should have at least two crawlable internal links from existing high-importance pages.

## Analytics Plan

The repo-level analytics convention says events must use `subject_object` in camelCase, with the subject first. Use that for web events too.

Recommended events:

| Event | Trigger | Key event? |
| --- | --- | --- |
| `downloadButton_click` | Any direct app download CTA | Yes |
| `purchaseButton_click` | Pricing or purchase CTA | Yes |
| `checkoutSession_create` | Checkout session successfully created | Yes |
| `licensePurchase_complete` | Purchase success page confirms license | Yes |
| `supportForm_submit` | Support form submitted successfully | No |
| `licenseRecoveryForm_submit` | License recovery submitted successfully | No |
| `resourceCta_click` | CTA click from resource guide | No |
| `faqItem_open` | FAQ detail opened | No |

Use parameters such as `page_path`, `cta_location`, `plan`, `resource_slug`, and `feature_slug`.

## First Implementation Pass

1. Create a central page inventory for SEO pages.
   - Include slug, title, description, nav label, sitemap inclusion, page type, primary query, and related pages.
   - Generate `sitemap.xml` from the inventory plus legal/support pages.

2. Add shared SEO primitives.
   - `structuredData` support in `Base.astro`.
   - Breadcrumb component.
   - Resource/feature layout components.
   - Shared CTA component with analytics hooks.

3. Optimize existing pages.
   - Home: sharpen title toward native Starlink Mac/menu bar intent.
   - Purchase: make pricing title and description more purchase-intent specific.
   - Support: add links to new diagnostic resources as they launch.
   - Footer/header: expose `Features` and `Resources`.

4. Launch the first five pages.
   - `/starlink-app-for-mac/`
   - `/features/`
   - `/features/latency/`
   - `/features/power-draw/`
   - `/resources/starlink-not-working/`

5. Submit and validate.
   - Build locally.
   - Crawl local output for title/meta/H1/canonical/schema.
   - Submit updated sitemap in Search Console.
   - Use URL Inspection for the home page, Mac app page, feature hub, and first resource guide.

## 90-Day Roadmap

### Weeks 1-2: Foundation and Product Intent

- Implement SEO primitives and page inventory.
- Optimize home metadata.
- Launch `/starlink-app-for-mac/`.
- Launch `/features/`.
- Add internal links from home cards to feature pages.
- Add GA4 custom events using the repo analytics naming convention.

### Weeks 3-4: Diagnostics Cluster

- Launch latency/ping, power draw, obstructions, outages, throughput, and speed-test feature pages.
- Add screenshots and page-specific FAQs.
- Add `SoftwareApplication`, `BreadcrumbList`, and page-specific FAQ schema where appropriate.

### Weeks 5-6: Troubleshooting Cluster

- Launch `starlink-not-working`, `is-starlink-down`, `starlink-obstruction-map`, and `starlink-speed-test-latency-ping` resources.
- Keep the angle diagnostic and honest: StarBar helps inspect local telemetry; official Starlink status/support remains the source for account/network-wide issues.

### Weeks 7-8: Nomad / Off-Grid Cluster

- Launch `starlink-mini-power-consumption`.
- Add a lightweight battery-runtime calculator if feasible.
- Add RV/van-life sections to power and instability pages.
- Promote through founder channels, relevant communities, and support docs.

### Weeks 9-12: Measurement and Iteration

- Review Search Console impressions and query/page pairs weekly.
- Rewrite titles/descriptions for pages with impressions but low CTR.
- Expand pages where Search Console reveals unexpected long-tail queries.
- Add comparison/supporting pages only where real impressions appear.
- Start CRO work on resource-to-download and resource-to-purchase paths.

## Content Quality Bar

Every new page should pass this checklist:

- The page can stand alone as useful even if the visitor does not buy StarBar.
- The product CTA follows naturally from the diagnostic task.
- The page includes specific StarBar screenshots or UI examples where possible.
- The page says what StarBar cannot know locally.
- The page links to official Starlink support when account, billing, activation, or network-wide status is the right source.
- The page includes the non-affiliation statement when users might confuse StarBar with the official app.
- Title, description, H1, and first paragraph are all unique.

## Promotion Ideas

- Publish a short "Starlink app for Mac" launch post and link it from the site.
- Share the Mini power draw page with RV, van-life, and off-grid communities.
- Turn the latency/ping guide into a short video or animated screenshot.
- Use the local API article as a credibility asset for developer communities.
- Convert real support questions into FAQ expansions after launch.

## Success Metrics

First 30 days:

- All new URLs indexed or at least discovered in Search Console.
- First impressions for non-brand Starlink diagnostic queries.
- Download and purchase CTA events firing with the new naming convention.

First 60 days:

- At least 10 pages receiving Search Console impressions.
- Resource pages driving measurable download clicks.
- Clear query/page data for the next expansion.

First 90 days:

- Ranking movement on long-tail Mac app, diagnostics, obstruction, latency, and Mini power queries.
- Organic visitors reaching purchase/download paths.
- A refined content backlog based on actual Search Console data, not just keyword tools.
