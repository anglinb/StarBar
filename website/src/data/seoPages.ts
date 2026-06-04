export type SeoPageKind = "product" | "feature" | "resource" | "hub";

export interface FaqItem {
  question: string;
  answer: string;
}

export interface RelatedLink {
  label: string;
  href: string;
  description?: string;
}

export interface SignalTile {
  label: string;
  value: string;
  detail: string;
  tone?: "default" | "success" | "warning" | "danger";
}

export interface SeoContentSection {
  eyebrow?: string;
  title: string;
  body: string;
  bullets?: string[];
}

export interface DiagnosticRow {
  signal: string;
  whatItSuggests: string;
  checkInStarBar: string;
  nextStep: string;
}

export interface DecisionStep {
  question: string;
  yes: string;
  no: string;
}

export interface SourceLink {
  label: string;
  href: string;
  note: string;
}

export interface SeoPageBase {
  kind: SeoPageKind;
  path: string;
  title: string;
  description: string;
  eyebrow: string;
  h1: string;
  lede: string;
  primaryCta: string;
  secondaryCta?: string;
  heroImage?: {
    src: string;
    alt: string;
  };
  signalTiles?: SignalTile[];
  diagnosticRows?: DiagnosticRow[];
  starBarChecks?: string[];
  decisionSteps?: DecisionStep[];
  sourceLinks?: SourceLink[];
  sections: SeoContentSection[];
  faq: FaqItem[];
  relatedLinks: RelatedLink[];
  updated?: string;
  primaryQuery?: string;
}

export const coreSitePages = [
  "/",
  "/purchase/",
  "/forgot-license/",
  "/support/",
  "/privacy/",
  "/terms/",
];

export const plannedSeoPaths = [
  "/starlink-app-for-mac/",
  "/features/",
  "/features/latency/",
  "/features/power-draw/",
  "/resources/",
  "/resources/starlink-not-working/",
  "/resources/is-starlink-down/",
  "/resources/starlink-obstruction-map/",
  "/resources/starlink-mini-power-consumption/",
  "/resources/starlink-speed-test-latency-ping/",
  "/resources/starlink-local-api/",
];

export const allSitemapPaths = [...coreSitePages, ...plannedSeoPaths];

export function absoluteUrl(path: string, site: URL | undefined): string {
  return new URL(path, site ?? "https://starbar.app").toString();
}

export function breadcrumbJsonLd(
  items: Array<{ label: string; href: string }>,
  site: URL | undefined,
): Record<string, unknown> {
  return {
    "@context": "https://schema.org",
    "@type": "BreadcrumbList",
    itemListElement: items.map((item, index) => ({
      "@type": "ListItem",
      position: index + 1,
      name: item.label,
      item: absoluteUrl(item.href, site),
    })),
  };
}

export function faqJsonLd(faq: FaqItem[]): Record<string, unknown> {
  return {
    "@context": "https://schema.org",
    "@type": "FAQPage",
    mainEntity: faq.map((item) => ({
      "@type": "Question",
      name: item.question,
      acceptedAnswer: {
        "@type": "Answer",
        text: item.answer,
      },
    })),
  };
}

export function softwareApplicationJsonLd(site: URL | undefined): Record<string, unknown> {
  return {
    "@context": "https://schema.org",
    "@type": "SoftwareApplication",
    name: "StarBar",
    applicationCategory: "UtilitiesApplication",
    operatingSystem: "macOS 14 or later",
    url: absoluteUrl("/", site),
    offers: [
      {
        "@type": "Offer",
        price: "19",
        priceCurrency: "USD",
        category: "annual subscription",
      },
      {
        "@type": "Offer",
        price: "49",
        priceCurrency: "USD",
        category: "lifetime license",
      },
    ],
    description:
      "StarBar is an independent native macOS menu bar app for local Starlink telemetry, including latency, ping success, throughput, power draw, outages, obstructions, and diagnostics.",
  };
}

export function articleJsonLd(page: SeoPageBase, site: URL | undefined): Record<string, unknown> {
  return {
    "@context": "https://schema.org",
    "@type": "TechArticle",
    headline: page.h1,
    description: page.description,
    dateModified: page.updated ?? "2026-06-03",
    datePublished: "2026-06-03",
    publisher: {
      "@type": "Organization",
      name: "Latch Creative Studios, LLC",
      url: absoluteUrl("/", site),
    },
    author: {
      "@type": "Organization",
      name: "Latch Creative Studios, LLC",
    },
    mainEntityOfPage: absoluteUrl(page.path, site),
  };
}
