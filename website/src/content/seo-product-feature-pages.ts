export type SeoPageKind = "product" | "featureHub" | "feature";

export type SeoRelatedLink = {
  label: string;
  href: string;
};

export type SeoContentSection = {
  heading: string;
  body: string;
};

export type SeoFaqItem = {
  question: string;
  answer: string;
};

export type SeoProductFeaturePage = {
  slug: string;
  path: string;
  kind: SeoPageKind;
  title: string;
  description: string;
  h1: string;
  eyebrow: string;
  lede: string;
  primaryQuery: string;
  screenshot?: {
    src: string;
    alt: string;
  };
  sections: SeoContentSection[];
  faq: SeoFaqItem[];
  relatedLinks: SeoRelatedLink[];
  primaryCtaText: string;
};

export const seoProductFeaturePages: SeoProductFeaturePage[] = [
  {
    slug: "starlink-app-for-mac",
    path: "/starlink-app-for-mac/",
    kind: "product",
    title: "Starlink App for Mac | Native Starlink Menu Bar Telemetry | StarBar",
    description:
      "StarBar is an independent native macOS companion for Starlink that shows latency, ping success, events, obstructions, throughput, and power draw from your menu bar.",
    h1: "Starlink app for Mac",
    eyebrow: "Native macOS companion",
    lede:
      "StarBar brings Starlink telemetry to the Mac menu bar, so you can keep an eye on connection health while you work, call, stream, travel, or run a Starlink Mini from limited power.",
    primaryQuery: "starlink app for mac",
    screenshot: {
      src: "/screens/home.png",
      alt: "StarBar showing local Starlink status and diagnostics in a macOS menu bar popover",
    },
    sections: [
      {
        heading: "A Mac companion, not the official Starlink app",
        body:
          "The official Starlink app remains the right place for account, setup, billing, activation, and support tasks. StarBar is different: it is an independent native Mac utility focused on local telemetry that your Starlink hardware exposes on your network.",
      },
      {
        heading: "Glanceable diagnostics in the menu bar",
        body:
          "Choose the metric that matters in the moment, including status, latency, ping success, throughput, power draw, and satellite detail. When something feels wrong, open the popover for charts, recent events, obstruction context, hardware details, router information, speed tests, and partial telemetry warnings.",
      },
      {
        heading: "Built for unstable and mobile Starlink setups",
        body:
          "StarBar is useful when your Mac is the work surface and Starlink is the connection. It helps remote workers, RV travelers, van-life setups, boats, remote cabins, and Starlink Mini users watch the local signal without reaching for a phone.",
      },
      {
        heading: "Core diagnostics stay local-network-first",
        body:
          "StarBar does not need your Starlink account password for core diagnostics. It reads local telemetry when your Mac can reach the Starlink router or terminal, then labels unavailable account-only or firmware-dependent fields instead of filling gaps with guesses.",
      },
      {
        heading: "Useful context without overclaiming",
        body:
          "StarBar can help distinguish local symptoms such as obstruction, router reachability, packet loss, high latency, and unusual power draw. It cannot confirm account-wide status, billing state, activation problems, or whether a Starlink-wide outage is affecting every customer beyond what your local telemetry shows.",
      },
      {
        heading: "Independent from Starlink, SpaceX, and Apple",
        body:
          "StarBar is made for Mac users who want Starlink telemetry close at hand. It is not affiliated with, endorsed by, or sponsored by Starlink, SpaceX, or Apple.",
      },
    ],
    faq: [
      {
        question: "Is StarBar the official Starlink app for Mac?",
        answer:
          "No. StarBar is an independent native macOS companion for local Starlink telemetry. Use the official Starlink app and Starlink support for account, activation, billing, plan, and support workflows.",
      },
      {
        question: "Do I need to enter my Starlink account password?",
        answer:
          "No, not for core diagnostics. StarBar is local-network-first and reads telemetry exposed by reachable Starlink hardware on your network.",
      },
      {
        question: "What can StarBar show in the menu bar?",
        answer:
          "StarBar can show status, latency, ping success, throughput, power draw, and satellite detail in the macOS menu bar, with deeper diagnostics available in the popover.",
      },
      {
        question: "Can StarBar tell me if Starlink is down everywhere?",
        answer:
          "No. StarBar can show what your local Starlink telemetry reports, including recent events and reachability, but it cannot verify global or account-wide Starlink status beyond local signals.",
      },
      {
        question: "Which Starlink setups is StarBar designed for?",
        answer:
          "StarBar is designed for Macs on the same network as Starlink hardware, including Mini, Standard, High Performance, RV, mobile, and home setups when local telemetry is reachable.",
      },
    ],
    relatedLinks: [
      { label: "All StarBar features", href: "/features/" },
      { label: "Starlink latency monitoring", href: "/features/latency/" },
      { label: "Starlink power draw monitoring", href: "/features/power-draw/" },
      { label: "Support", href: "/support/" },
    ],
    primaryCtaText: "Download StarBar",
  },
  {
    slug: "features",
    path: "/features/",
    kind: "featureHub",
    title: "StarBar Features | Starlink Diagnostics in Your Mac Menu Bar",
    description:
      "Explore StarBar features for Starlink latency, ping success, throughput, events, obstructions, power draw, hardware, router clients, radios, interfaces, and speed tests.",
    h1: "StarBar features for Starlink diagnostics",
    eyebrow: "Feature hub",
    lede:
      "StarBar turns local Starlink telemetry into a Mac menu bar dashboard for the signals you check most: latency, ping success, throughput, power, events, obstructions, alignment, router details, and hardware context.",
    primaryQuery: "starlink monitor",
    screenshot: {
      src: "/screens/home.png",
      alt: "StarBar overview with local Starlink status, telemetry cards, and diagnostic sections",
    },
    sections: [
      {
        heading: "Menu bar metrics",
        body:
          "Keep a compact Starlink readout visible while you work. StarBar can put status, latency, ping success, throughput, power draw, and satellite detail directly in the macOS menu bar.",
      },
      {
        heading: "Latency and ping success",
        body:
          "Watch round-trip time in milliseconds alongside recent packet success. These signals help explain choppy calls, slow-feeling pages, game instability, and brief interruptions that a speed test may miss.",
      },
      {
        heading: "Throughput and speed tests",
        body:
          "See live upload and download movement from the menu bar, then open the popover for charts and Starlink router speed-test access when you need a fuller look.",
      },
      {
        heading: "Events, outages, and obstruction context",
        body:
          "Read recent interruption counts, event reasons, duration, severity, and obstruction state. StarBar helps you inspect local symptoms, while official Starlink sources remain the authority for broader service status.",
      },
      {
        heading: "Power draw for mobile and off-grid setups",
        body:
          "Monitor terminal power in watts from your Mac. This is especially helpful for Starlink Mini, RV, van, cabin, and battery-powered setups where power budget matters as much as speed.",
      },
      {
        heading: "Hardware, router, radio, and partial telemetry",
        body:
          "Identify hardware context when local telemetry exposes it, including Mini, Standard, High Performance, router generation, firmware, connected devices, bands, temperatures, Ethernet, bridge, and Wi-Fi details. When fields are unavailable, StarBar labels the partial state plainly.",
      },
    ],
    faq: [
      {
        question: "What does StarBar monitor?",
        answer:
          "StarBar monitors local Starlink telemetry such as status, latency, ping success, throughput, power draw, events, obstructions, alignment, hardware, router clients, radio details, interfaces, and speed-test context when those fields are available locally.",
      },
      {
        question: "Does StarBar replace the official Starlink app?",
        answer:
          "No. StarBar is a Mac menu bar companion for diagnostics. Use the official Starlink app and Starlink support for account, billing, activation, plan changes, and official support tasks.",
      },
      {
        question: "Why are some telemetry fields blank or partial?",
        answer:
          "Local Starlink telemetry can vary by hardware, firmware, setup mode, router reachability, and terminal state. StarBar labels unavailable fields instead of guessing.",
      },
      {
        question: "Can StarBar diagnose a network-wide Starlink outage?",
        answer:
          "StarBar can show local events and connection symptoms from your own hardware. It cannot confirm network-wide Starlink status beyond that local telemetry.",
      },
      {
        question: "Does StarBar require my Starlink password?",
        answer:
          "No, not for core diagnostics. StarBar is designed around local-network-first telemetry from reachable Starlink hardware.",
      },
    ],
    relatedLinks: [
      { label: "Starlink app for Mac", href: "/starlink-app-for-mac/" },
      { label: "Latency and ping success", href: "/features/latency/" },
      { label: "Power draw", href: "/features/power-draw/" },
      { label: "Purchase StarBar", href: "/purchase/" },
    ],
    primaryCtaText: "Download StarBar",
  },
  {
    slug: "features/latency",
    path: "/features/latency/",
    kind: "feature",
    title: "Starlink Latency Monitor for Mac | Ping Success in the Menu Bar",
    description:
      "Use StarBar to monitor Starlink latency and ping success from the macOS menu bar, with local telemetry context for calls, games, outages, obstructions, and packet loss.",
    h1: "Starlink latency and ping success in your Mac menu bar",
    eyebrow: "Latency monitoring",
    lede:
      "StarBar keeps Starlink round-trip time and recent ping success visible on your Mac, so you can spot latency spikes, packet loss patterns, and local interruption clues before a call or workflow falls apart.",
    primaryQuery: "starlink latency",
    screenshot: {
      src: "/screens/latency.png",
      alt: "StarBar latency detail screen showing local Starlink round-trip time on macOS",
    },
    sections: [
      {
        heading: "What latency tells you",
        body:
          "Latency is the round-trip time between your connection and a remote endpoint. Low throughput can make downloads slow, but high latency makes everything feel delayed: calls talk over themselves, games rubber-band, pages hesitate, and remote desktops feel heavy.",
      },
      {
        heading: "Ping success adds the missing clue",
        body:
          "A single latency number can look fine between drops. StarBar pairs latency with recent ping success, helping you notice packet loss and short interruptions that feel like stutters rather than a complete outage.",
      },
      {
        heading: "Built for calls, games, and work sessions",
        body:
          "Keep the latency or ping readout visible in the menu bar during video meetings, live streams, gaming sessions, uploads, remote support, or any work where a few unstable minutes matter.",
      },
      {
        heading: "Local Starlink context in one click",
        body:
          "Open StarBar for nearby telemetry such as recent events, obstruction state, throughput, router reachability, hardware context, and partial fields. The goal is not just to see a spike, but to understand what local signal changed around it.",
      },
      {
        heading: "What StarBar can and cannot know",
        body:
          "StarBar can show latency, ping success, and other local telemetry reported from your reachable Starlink setup. It cannot prove whether a latency spike came from a global Starlink incident, account issue, remote service problem, or wider internet route without signals outside the local network.",
      },
      {
        heading: "Use official sources for account and service issues",
        body:
          "If local telemetry points to activation, billing, plan, or account-specific problems, use the official Starlink app or Starlink support. StarBar is independent and does not act as an official status page.",
      },
    ],
    faq: [
      {
        question: "What is good Starlink latency?",
        answer:
          "Good latency depends on the workload and current network conditions. For StarBar, the useful pattern is whether your local latency is stable, spiking, or paired with lower ping success during the moments you feel trouble.",
      },
      {
        question: "Is ping success the same as speed?",
        answer:
          "No. Speed measures data transfer rate, while ping success measures whether recent packets are getting through. A connection can have enough bandwidth but still feel unreliable when ping success drops.",
      },
      {
        question: "Can StarBar show packet loss?",
        answer:
          "StarBar surfaces recent ping success, which helps reveal packet-loss-like behavior when packets fail. Exact fields depend on what local telemetry is reachable and exposed by your setup.",
      },
      {
        question: "Why does latency spike even when download speed looks fine?",
        answer:
          "Latency can spike from congestion, obstruction, brief outages, Wi-Fi or router issues, upstream routing, or remote service conditions. StarBar helps inspect the local Starlink signals around those spikes.",
      },
      {
        question: "Can StarBar confirm a global Starlink outage from latency data?",
        answer:
          "No. StarBar can show local events, reachability, latency, and ping success for your setup, but it cannot confirm global or account-wide Starlink status beyond local telemetry.",
      },
    ],
    relatedLinks: [
      { label: "All StarBar features", href: "/features/" },
      { label: "Starlink app for Mac", href: "/starlink-app-for-mac/" },
      { label: "Power draw monitoring", href: "/features/power-draw/" },
      { label: "Purchase StarBar", href: "/purchase/" },
    ],
    primaryCtaText: "Show latency in the menu bar",
  },
  {
    slug: "features/power-draw",
    path: "/features/power-draw/",
    kind: "feature",
    title: "Starlink Power Draw Monitor for Mac | Track Watts with StarBar",
    description:
      "Monitor Starlink power draw in watts from your macOS menu bar with StarBar, especially useful for Starlink Mini, RV, van, cabin, and off-grid battery setups.",
    h1: "Starlink power draw in your Mac menu bar",
    eyebrow: "Power monitoring",
    lede:
      "StarBar helps you watch Starlink terminal power draw from macOS, turning watts into a glanceable signal for Starlink Mini, RV, van-life, cabin, boat, and battery-powered setups.",
    primaryQuery: "starlink power consumption",
    screenshot: {
      src: "/screens/power-draw.png",
      alt: "StarBar power draw detail screen showing Starlink watts on macOS",
    },
    sections: [
      {
        heading: "Why power draw matters",
        body:
          "For fixed home service, watts can be background noise. For Starlink Mini, RV, van, boat, cabin, and backup-power setups, power draw affects runtime, heat, charging strategy, inverter sizing, and when you can keep working off-grid.",
      },
      {
        heading: "Watts at a glance",
        body:
          "StarBar can place the current Starlink power draw in the macOS menu bar, so you can watch terminal demand while changing locations, running on battery, testing a power bank, or deciding whether the setup is stable enough to stay online.",
      },
      {
        heading: "Pair power with connection health",
        body:
          "Power is more useful next to other local telemetry. StarBar lets you compare watts with latency, ping success, throughput, recent events, obstruction state, hardware context, and partial telemetry warnings.",
      },
      {
        heading: "Useful for Starlink Mini and mobile kits",
        body:
          "A small mobile Starlink setup can be limited by batteries and charging more than raw speed. StarBar gives Mac users a quick way to watch local power behavior without opening a separate dashboard.",
      },
      {
        heading: "What StarBar can and cannot calculate",
        body:
          "StarBar reports local power telemetry when your reachable Starlink hardware exposes it. Actual battery runtime still depends on battery capacity, voltage conversion, inverter losses, other connected devices, weather, usage, and hardware state.",
      },
      {
        heading: "Local telemetry limits",
        body:
          "Power fields may vary by Starlink model, firmware, router state, and local reachability. StarBar cannot know billing, activation, plan, or network-wide service status from power telemetry, and it labels unavailable fields rather than inventing values.",
      },
    ],
    faq: [
      {
        question: "Can StarBar show Starlink Mini power draw?",
        answer:
          "StarBar is designed to show local Starlink power draw when that telemetry is exposed by reachable hardware, including Starlink Mini setups where available.",
      },
      {
        question: "Does StarBar calculate battery runtime?",
        answer:
          "No exact runtime estimate is promised from watts alone. StarBar can show power telemetry when available, but runtime depends on the full power system, battery capacity, conversion losses, and other loads.",
      },
      {
        question: "Why is power draw sometimes unavailable?",
        answer:
          "Power telemetry can depend on Starlink hardware, firmware, router mode, and local reachability. StarBar labels unavailable or partial data instead of estimating it.",
      },
      {
        question: "Can power draw explain Starlink outages?",
        answer:
          "Power changes can be one local clue, especially in battery setups, but they do not explain every outage. StarBar is most useful when power is read alongside latency, ping success, events, obstructions, and router reachability.",
      },
      {
        question: "Do I need my Starlink password to see power draw?",
        answer:
          "No, not for core local diagnostics. StarBar is local-network-first and reads telemetry from reachable Starlink hardware when the field is available.",
      },
    ],
    relatedLinks: [
      { label: "All StarBar features", href: "/features/" },
      { label: "Starlink app for Mac", href: "/starlink-app-for-mac/" },
      { label: "Latency and ping success", href: "/features/latency/" },
      { label: "Purchase StarBar", href: "/purchase/" },
    ],
    primaryCtaText: "Monitor Starlink power draw",
  },
];
