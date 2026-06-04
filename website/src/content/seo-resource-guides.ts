import type { SeoPageBase } from "../data/seoPages";

const starlinkSources = {
  networkUpdate: "https://starlink.com/updates/network-update",
  suddenlyOffline: "https://starlink.com/support/article/4c83c5ac-ce14-83dd-46d7-987309ab87f6",
  routerLights: "https://starlink.com/support/article/26a1c6cf-eb8a-c7b1-4784-7e0eaf597cdb",
  obstructionTool: "https://starlink.com/support/article/bcbf0078-be81-d345-4bce-ebbcfa196f56",
  obstructionMap: "https://starlink.com/au/support/article/6ce7f901-ff51-e65c-8579-c3d87ac1a820",
  obstructionInterpret: "https://starlink.com/en-bd/support/article/71707228-cea9-52d5-6134-f3de8cc7437f",
  slowSpeeds: "https://starlink.com/sb/support/article/7cf0a30d-d72e-5228-84e7-83fa58821bb8",
  speedTest: "https://starlink.com/support/article/a72d6157-210d-d5f4-76d8-27c932dc4457",
  starlinkSpecs: "https://starlink.com/legal/documents/DOC-1470-99699-90",
  thirdPartyRouter: "https://starlink.com/am/support/article/0b372c01-c692-8920-8396-ffb7f429aab1",
  bypassMode: "https://starlink.com/am/support/article/a0fe8d51-32f7-d2b9-d74a-801e31ad9f6a",
  miniPower: "https://starlink.com/support/article/18836c7e-2d97-6153-fe67-c18427bd0558",
  miniPowerHowTo: "https://starlink.com/support/article/a7fe6525-5356-a837-48e6-33df176cdbc5",
  miniPowerSource: "https://starlink.com/gw/support/article/0b2d5227-1db6-0002-ecee-f49d3b516b49",
  miniSpecSheet: "https://www.starlink.com/public-files/specification_sheet_mini.pdf",
  latencyPdf: "https://starlink.com/public-files/StarlinkLatency.pdf",
  telemetryApi: "https://starlink.com/ci/support/article/90109cc2-c7ec-31ff-d160-0a87f16ef759",
  enterpriseApi: "https://web-api.starlink.com/enterprise/swagger/index.html",
  downdetector: "https://downdetector.com/status/starlink/",
};

export const seoResourceGuides: SeoPageBase[] = [
  {
    kind: "resource",
    path: "/resources/starlink-not-working/",
    title: "Starlink Not Working? Check Local Signals from Your Mac | StarBar",
    description:
      "A practical Starlink troubleshooting guide for separating local dish, obstruction, router, Wi-Fi, latency, and outage symptoms from broader service issues.",
    eyebrow: "Troubleshooting",
    h1: "Starlink not working? Start with the local signals.",
    lede:
      "When Starlink feels broken, the fastest first move is to separate local symptoms from account or network-wide issues. StarBar helps Mac users inspect reachable local telemetry before guessing.",
    primaryCta: "Check local telemetry",
    secondaryCta: "Get StarBar",
    heroImage: {
      src: "/screens/events.png",
      alt: "StarBar events screen showing recent local Starlink interruptions on macOS",
    },
    signalTiles: [
      { label: "Status", value: "Obstructed", detail: "local state", tone: "warning" },
      { label: "Ping", value: "93.4%", detail: "recent success", tone: "warning" },
      { label: "Events", value: "3", detail: "recent interruptions", tone: "danger" },
      { label: "Latency", value: "21 ms", detail: "round trip", tone: "success" },
    ],
    diagnosticRows: [
      {
        signal: "Router unreachable from the Mac",
        whatItSuggests: "The problem may be Wi-Fi, Ethernet, third-party router routing, or the Mac being on the wrong network before it is a dish issue.",
        checkInStarBar: "Look for missing router/client fields, partial telemetry, or no local Starlink hardware context.",
        nextStep: "Confirm the Mac network, then check router light state and third-party router/static route setup if applicable.",
      },
      {
        signal: "Official app says offline, booting, searching, or disconnected",
        whatItSuggests: "The terminal/router may be in a known local fault state rather than a Mac-only browser or app issue.",
        checkInStarBar: "Check whether StarBar can still see local status, events, obstruction, ping, and router context.",
        nextStep: "Use Starlink's offline troubleshooting path, then correlate any recovery with StarBar event timing.",
      },
      {
        signal: "Recent events increased",
        whatItSuggests: "The terminal is reporting local interruptions rather than a purely browser/app issue.",
        checkInStarBar: "Open Events and compare count, duration, reason, and timing against when the failure happened.",
        nextStep: "If events cluster around obstruction or reachability, inspect placement, cable/power, and official app status.",
      },
      {
        signal: "Low ping success with normal throughput",
        whatItSuggests: "The connection may be unstable in short bursts even when a speed test looks acceptable.",
        checkInStarBar: "Put ping success or latency in the menu bar during the next call/session.",
        nextStep: "Compare ping drops with obstruction, events, and local router/client changes.",
      },
      {
        signal: "Official status reports an incident",
        whatItSuggests: "Local troubleshooting may not resolve the root cause if Starlink is experiencing a broader event.",
        checkInStarBar: "Use StarBar to document local symptoms, but do not treat it as the source of global status.",
        nextStep: "Follow official Starlink status/support guidance and avoid unnecessary hardware changes.",
      },
    ],
    starBarChecks: [
      "Set the menu bar mode to Status, Latency, or Ping Success before changing hardware.",
      "Open the Events screen and note the time, reason, duration, and severity of recent interruptions.",
      "Check whether router, terminal, and client details are present or marked partial.",
      "Compare obstruction state with the exact time the user-visible failure happened.",
      "If only one Mac/app is affected, inspect client/router context before moving the dish.",
    ],
    decisionSteps: [
      {
        question: "Can your Mac reach local Starlink telemetry?",
        yes: "Inspect status, events, latency, ping success, obstruction, and router/client data.",
        no: "Treat this as a local network path problem first: Wi-Fi, Ethernet, bypass mode, router route, or power.",
      },
      {
        question: "Do recent events line up with the outage window?",
        yes: "Use the event reason and obstruction/power/router context to narrow the local cause.",
        no: "Check official Starlink status and whether the issue is limited to one client or service.",
      },
      {
        question: "Is the official Starlink app reporting an account or activation issue?",
        yes: "Use Starlink support; StarBar cannot repair account-side state.",
        no: "Continue with local telemetry and physical/network checks.",
      },
    ],
    sourceLinks: [
      {
        label: "Starlink router / power lights",
        href: starlinkSources.routerLights,
        note: "Official router-light meanings for power, connection, red, white, and bypass states.",
      },
      {
        label: "Suddenly offline troubleshooting",
        href: starlinkSources.suddenlyOffline,
        note: "Official Starlink workflow for local offline states before changing hardware.",
      },
      {
        label: "Starlink network update",
        href: starlinkSources.networkUpdate,
        note: "Official service-side update page for broader Starlink incidents.",
      },
      {
        label: "Using a third-party router",
        href: starlinkSources.thirdPartyRouter,
        note: "Official guidance for Ethernet, bypass mode, health checks, and static route status access.",
      },
    ],
    sections: [
      {
        title: "Short answer",
        body:
          "If Starlink is not working, check whether your Mac can still reach the Starlink router or terminal, whether local telemetry reports obstruction or recent events, whether ping success dropped, and whether official Starlink sources show a wider incident.",
      },
      {
        title: "Local checklist",
        body:
          "Start with signals you can observe from your own setup before changing hardware or support settings.",
        bullets: [
          "Confirm your Mac is on the Starlink network you expect.",
          "Check StarBar status, latency, ping success, and recent events.",
          "Compare the official app's state labels with StarBar's reachable local telemetry.",
          "Look for obstruction or alignment state changes.",
          "Compare Wi-Fi/router reachability with terminal telemetry.",
          "Open the official Starlink app for account, activation, billing, and official support checks.",
        ],
      },
      {
        title: "What StarBar adds",
        body:
          "StarBar keeps local Starlink telemetry close to the Mac menu bar. That makes it easier to notice whether the failure looks like no local reachability, recurring packet loss, obstruction, power behavior, or a short interruption pattern.",
      },
      {
        title: "What StarBar cannot confirm",
        body:
          "StarBar is not an official outage page and cannot verify billing, activation, plan state, or network-wide Starlink incidents beyond what your local hardware reports. Use official Starlink support for account and service-side issues.",
      },
      {
        title: "When to stop debugging locally",
        body:
          "If multiple devices are offline, the official app cannot reach the terminal, or official Starlink sources report an incident, local Mac telemetry may only confirm the symptom. At that point, account/support workflows matter more than additional local checks.",
      },
    ],
    faq: [
      {
        question: "Can StarBar fix Starlink when it is not working?",
        answer:
          "No. StarBar is a diagnostic utility. It helps you inspect local telemetry, but it does not change Starlink account, billing, activation, or network-side service state.",
      },
      {
        question: "Why does Starlink work on one device but not another?",
        answer:
          "That can point to Wi-Fi, router, DNS, client-device, or network setup issues rather than the dish itself. StarBar can help inspect local router/client context when those fields are available.",
      },
      {
        question: "Should I use the official Starlink app too?",
        answer:
          "Yes. Use the official Starlink app and Starlink support for setup, account, billing, activation, and official status or support workflows.",
      },
    ],
    relatedLinks: [
      { label: "Starlink app for Mac", href: "/starlink-app-for-mac/", description: "Use StarBar as a native Mac companion for local diagnostics." },
      { label: "Latency and ping", href: "/features/latency/", description: "Watch instability while you work." },
      { label: "Is Starlink down?", href: "/resources/is-starlink-down/", description: "Separate global outage questions from local telemetry." },
    ],
    updated: "2026-06-04",
    primaryQuery: "starlink not working",
  },
  {
    kind: "resource",
    path: "/resources/is-starlink-down/",
    title: "Is Starlink Down? Local vs Network-Wide Outage Checks | StarBar",
    description:
      "Learn how to tell whether Starlink is down broadly or your own setup has a local obstruction, router, Wi-Fi, latency, or terminal issue.",
    eyebrow: "Outage checks",
    h1: "Is Starlink down, or is it local?",
    lede:
      "A global outage, a local obstruction, a router problem, and a weak Wi-Fi hop can all feel the same in the moment. StarBar helps inspect the local side from your Mac.",
    primaryCta: "Check local status",
    secondaryCta: "Get StarBar",
    heroImage: {
      src: "/screens/home.png",
      alt: "StarBar status overview showing local Starlink state in a macOS popover",
    },
    signalTiles: [
      { label: "Events", value: "3", detail: "recent outages", tone: "danger" },
      { label: "Status", value: "Online", detail: "local reachability", tone: "success" },
      { label: "Ping", value: "99.8%", detail: "recent success", tone: "success" },
      { label: "Throughput", value: "1.0 MB/s", detail: "download movement" },
    ],
    diagnosticRows: [
      {
        signal: "Official network update shows an issue",
        whatItSuggests: "The failure may be broader than your installation.",
        checkInStarBar: "Use local telemetry to see how the incident appears on your own terminal.",
        nextStep: "Wait for official recovery guidance before moving equipment or factory resetting devices.",
      },
      {
        signal: "Third-party outage reports spike",
        whatItSuggests: "Other users may be affected, but user-reporting sites are not official Starlink status.",
        checkInStarBar: "Check whether your local status, events, and ping success changed at the same time.",
        nextStep: "Use third-party reports as context, then confirm with official Starlink sources and your local telemetry.",
      },
      {
        signal: "StarBar shows local events but official status is normal",
        whatItSuggests: "Your dish/router/path may be the problem even if Starlink service is operating normally.",
        checkInStarBar: "Compare Events, obstruction, ping success, latency, and router reachability.",
        nextStep: "Work the local checklist: placement, obstruction, power, cables, and router path.",
      },
      {
        signal: "Only one device is affected",
        whatItSuggests: "The issue may be Wi-Fi/client/VPN/DNS rather than Starlink service.",
        checkInStarBar: "Use network client and router context where available.",
        nextStep: "Test another device and disable VPN before treating it as a Starlink outage.",
      },
      {
        signal: "Latency spikes without full offline state",
        whatItSuggests: "The connection is degraded rather than completely down.",
        checkInStarBar: "Keep Latency or Ping Success visible and compare with throughput/events.",
        nextStep: "Use the speed/latency guide to separate bandwidth from stability.",
      },
    ],
    starBarChecks: [
      "Check official Starlink status first when many users seem affected.",
      "Watch local Status and Events to confirm whether your own terminal reports interruption.",
      "Compare ping success and latency before declaring the whole service down.",
      "Look for obstruction or router reachability changes that would explain a local-only failure.",
      "Save the support path for account, billing, activation, or official outage questions.",
    ],
    decisionSteps: [
      {
        question: "Are official Starlink sources reporting a service issue?",
        yes: "Treat local telemetry as evidence of impact, not as something you can fix locally.",
        no: "Move to local checks: obstruction, router reachability, Wi-Fi, power, events, and client behavior.",
      },
      {
        question: "Do other devices on the same network fail too?",
        yes: "Inspect dish/router/power/obstruction and recent events.",
        no: "Debug the affected client, VPN, DNS, Wi-Fi band, or app-specific issue.",
      },
      {
        question: "Does StarBar show stable ping and no events?",
        yes: "The issue may be remote service, browser/app, DNS, VPN, or device-specific.",
        no: "Use the local event reason and nearby telemetry to pick the next physical/network check.",
      },
    ],
    sourceLinks: [
      {
        label: "Starlink network update",
        href: starlinkSources.networkUpdate,
        note: "Official page to check for broad Starlink service updates.",
      },
      {
        label: "Downdetector Starlink reports",
        href: starlinkSources.downdetector,
        note: "Third-party user reports that can show patterns, but not official service status.",
      },
      {
        label: "Router / power lights",
        href: starlinkSources.routerLights,
        note: "Official meanings for router states that can look like an outage locally.",
      },
      {
        label: "Slow speeds troubleshooting",
        href: starlinkSources.slowSpeeds,
        note: "Official Starlink checks for VPN, device-specific issues, routers, and congestion.",
      },
    ],
    sections: [
      {
        title: "Short answer",
        body:
          "To answer 'is Starlink down?', check official Starlink sources for broad incidents and check your local telemetry for dish, router, obstruction, event, latency, or Wi-Fi symptoms.",
      },
      {
        title: "What broad outages look like",
        body:
          "Network-wide issues often appear in official Starlink communications, status tools, or many simultaneous community reports. StarBar can show how your own hardware is behaving, but it should not be treated as the final source for global status.",
      },
      {
        title: "What local issues look like",
        body:
          "Local symptoms include obstruction events, a reachable router with unstable terminal telemetry, low ping success, sudden latency spikes, partial telemetry, or a Mac that is connected to the wrong network.",
      },
      {
        title: "Use both views",
        body:
          "The best workflow is official status for the service-wide question and StarBar for the local question. If the official service looks normal but StarBar shows local events or obstruction, your next step is local troubleshooting.",
      },
      {
        title: "How to read third-party outage pages",
        body:
          "Downdetector-style pages are useful for spotting unusual report volume, but they cannot tell you whether your dish, router, power source, obstruction, or Wi-Fi path is healthy. Treat them as outside context, not a replacement for official Starlink status or local telemetry.",
      },
      {
        title: "Do not over-read one metric",
        body:
          "A good speed result does not prove stability, and a latency spike does not prove a global outage. Read status, ping success, events, obstruction, router reachability, and throughput together.",
      },
    ],
    faq: [
      {
        question: "Is StarBar a live Starlink outage map?",
        answer:
          "No. StarBar shows local telemetry from your reachable Starlink setup. It is not an official outage map or global Starlink status service.",
      },
      {
        question: "What should I check first during an outage?",
        answer:
          "Check official Starlink sources for broad incidents, then inspect local status, events, obstruction, ping success, and router reachability from your own setup.",
      },
      {
        question: "Can StarBar tell me if my account is affected?",
        answer:
          "No. Account, plan, activation, billing, and official support status belong in the official Starlink app or Starlink support.",
      },
    ],
    relatedLinks: [
      { label: "Starlink not working", href: "/resources/starlink-not-working/", description: "Work through local symptoms methodically." },
      { label: "Latency and ping", href: "/features/latency/", description: "Watch connection quality while service feels unstable." },
      { label: "Obstruction map", href: "/resources/starlink-obstruction-map/", description: "Understand obstruction as a local cause." },
    ],
    updated: "2026-06-04",
    primaryQuery: "is starlink down",
  },
  {
    kind: "resource",
    path: "/resources/starlink-obstruction-map/",
    title: "Starlink Obstruction Map: What to Check When Service Drops | StarBar",
    description:
      "Understand Starlink obstruction map signals, obstruction percentage, local events, and how StarBar can keep obstruction context visible on your Mac.",
    eyebrow: "Obstructions",
    h1: "Read Starlink obstruction signals without losing your work surface.",
    lede:
      "Obstruction can turn a connection that looks fine most of the time into one that drops at the worst moment. StarBar helps keep local obstruction and event context close on macOS.",
    primaryCta: "See obstruction context",
    secondaryCta: "Get StarBar",
    heroImage: {
      src: "/screens/home.png",
      alt: "StarBar overview with obstruction status and local Starlink diagnostics",
    },
    signalTiles: [
      { label: "Obstructed sky", value: "6.8%", detail: "mapped coverage", tone: "warning" },
      { label: "Events", value: "3", detail: "recent interruptions", tone: "danger" },
      { label: "Latency", value: "24 ms", detail: "nearby signal" },
      { label: "Status", value: "Obstructed", detail: "local state", tone: "warning" },
    ],
    diagnosticRows: [
      {
        signal: "Obstructed status appears",
        whatItSuggests: "The terminal sees sky blockage or obstruction-related connection impact.",
        checkInStarBar: "Compare Status, obstruction percentage, Events, and latency/ping behavior.",
        nextStep: "Use the official app obstruction tool for placement decisions and check whether events line up.",
      },
      {
        signal: "Events happen at repeat intervals",
        whatItSuggests: "A fixed obstruction may be affecting recurring satellite paths.",
        checkInStarBar: "Look at recent event timing and whether ping success drops during the same windows.",
        nextStep: "Try a cleaner view of sky and allow the obstruction map to refresh over time.",
      },
      {
        signal: "Blank or partial obstruction data",
        whatItSuggests: "The local field may not be exposed yet, or the map may still be building.",
        checkInStarBar: "Look for partial telemetry and whether dish/router fields are reachable.",
        nextStep: "Use official app guidance and give the terminal time online before trusting the map.",
      },
      {
        signal: "Map shows clear, blocked, or unmapped regions",
        whatItSuggests: "The map is a diagnostic view of observed sky visibility, not just a decorative heatmap.",
        checkInStarBar: "Use StarBar to compare obstruction state with real connection symptoms like events and ping success.",
        nextStep: "Interpret the official map colors, then test a placement change if blocked regions match interruptions.",
      },
      {
        signal: "Obstruction looks minor but calls drop",
        whatItSuggests: "Small or directional obstructions can still matter for real-time work.",
        checkInStarBar: "Compare obstruction with latency, ping success, events, and throughput during calls.",
        nextStep: "Prioritize stability signals over a single percentage.",
      },
    ],
    starBarChecks: [
      "Open the StarBar status/obstruction view and note whether the terminal reports obstructed state.",
      "Check recent Events for interruption reasons and timing.",
      "Keep Ping Success visible during a call to see whether obstruction correlates with packet failures.",
      "Compare obstruction with alignment state if the setup was moved recently.",
      "Use the official Starlink app for the camera-based obstruction scan and installation choices.",
    ],
    decisionSteps: [
      {
        question: "Is obstruction state present and events increased?",
        yes: "Treat obstruction as a likely local cause and test a clearer placement.",
        no: "Check router/client reachability, Wi-Fi, power, and service-side status.",
      },
      {
        question: "Was the Starlink moved recently?",
        yes: "Re-check alignment and let the obstruction map rebuild after uptime.",
        no: "Look for environmental changes: foliage, parking angle, weather, temporary blockage, or mount movement.",
      },
      {
        question: "Does ping success drop when obstruction appears?",
        yes: "Prioritize physical placement and sky view.",
        no: "Investigate other instability causes like router path, VPN, congestion, or remote service issues.",
      },
    ],
    sourceLinks: [
      {
        label: "Check for obstructions",
        href: starlinkSources.obstructionTool,
        note: "Official app workflow for scanning the install location and expected experience.",
      },
      {
        label: "Obstruction map behavior",
        href: starlinkSources.obstructionMap,
        note: "Official notes that the map is based on the dish's observed sky and can take time to complete.",
      },
      {
        label: "Interpreting the obstruction map",
        href: starlinkSources.obstructionInterpret,
        note: "Official explanation of clear, obstructed, unmapped, and excluded areas in the map.",
      },
      {
        label: "Router / power lights",
        href: starlinkSources.routerLights,
        note: "Useful when obstruction is not the only local symptom.",
      },
    ],
    sections: [
      {
        title: "Short answer",
        body:
          "The Starlink obstruction map helps show whether nearby trees, buildings, terrain, vehicle placement, or dish orientation are interfering with sky visibility. StarBar adds Mac-side context around obstruction state and recent events.",
      },
      {
        title: "What to compare",
        body:
          "Do not read obstruction alone. Compare obstruction state with recent events, latency, ping success, throughput, dish alignment, and whether the symptom happens at repeatable intervals.",
      },
      {
        title: "Map timing and color meaning",
        body:
          "The official map can show clear sky, obstructed regions, unmapped regions, and areas Starlink excludes from normal satellite service. Early or partial maps should be read with caution; compare them with real events before making installation decisions.",
      },
      {
        title: "Where StarBar helps",
        body:
          "StarBar keeps obstruction and outage context in the same diagnostic surface as latency and ping success. That makes it easier to notice whether a choppy meeting coincided with obstruction-related local events.",
      },
      {
        title: "When to use the official app",
        body:
          "Use the official Starlink app for setup flows, official obstruction scanning, installation guidance, and Starlink support. StarBar is an independent companion for local telemetry once your Mac can reach the setup.",
      },
      {
        title: "Mobile setups need repeat checks",
        body:
          "RV, van, boat, cabin, and Starlink Mini placements can change frequently. A spot that worked yesterday may have a new obstruction after parking orientation, tree cover, weather, or dish position changes.",
      },
    ],
    faq: [
      {
        question: "Can StarBar replace the official obstruction scanner?",
        answer:
          "No. Use the official Starlink app for setup and scanning workflows. StarBar helps show local obstruction-related telemetry from your Mac when available.",
      },
      {
        question: "Can small obstructions matter?",
        answer:
          "Yes. Even intermittent obstruction can cause short drops or quality changes. Read obstruction together with events, latency, and ping success.",
      },
      {
        question: "Why does obstruction data vary?",
        answer:
          "Obstruction telemetry can vary by hardware, firmware, dish state, setup, and local reachability. StarBar labels partial states when fields are not exposed.",
      },
    ],
    relatedLinks: [
      { label: "Starlink not working", href: "/resources/starlink-not-working/", description: "Use obstruction as one local troubleshooting clue." },
      { label: "Is Starlink down?", href: "/resources/is-starlink-down/", description: "Separate local obstruction from broad service issues." },
      { label: "StarBar features", href: "/features/", description: "See all local telemetry surfaces." },
    ],
    updated: "2026-06-04",
    primaryQuery: "starlink obstruction map",
  },
  {
    kind: "resource",
    path: "/resources/starlink-mini-power-consumption/",
    title: "Starlink Mini Power Consumption: Watch Watts from macOS | StarBar",
    description:
      "Learn why Starlink Mini power draw matters for RV, van-life, cabin, and battery setups, and how StarBar can show local watts from your Mac.",
    eyebrow: "Starlink Mini",
    h1: "Starlink Mini power consumption belongs next to connection health.",
    lede:
      "For mobile and off-grid Starlink, power draw is not trivia. It shapes runtime, heat, charging, and whether you can stay online. StarBar puts watts beside the rest of your local telemetry.",
    primaryCta: "Monitor power draw",
    secondaryCta: "Get StarBar",
    heroImage: {
      src: "/screens/power-draw.png",
      alt: "StarBar power draw screen showing Starlink watts on macOS",
    },
    signalTiles: [
      { label: "Power", value: "21 W", detail: "terminal draw" },
      { label: "Latency", value: "21 ms", detail: "connection context", tone: "success" },
      { label: "Ping", value: "99.8%", detail: "recent success", tone: "success" },
      { label: "Events", value: "0", detail: "stable window", tone: "success" },
    ],
    diagnosticRows: [
      {
        signal: "Power draw sits in expected Mini range",
        whatItSuggests: "Official Starlink guidance places Mini around 20-40 W average and about 15 W idle; power is probably not the first suspect if connection signals are stable too.",
        checkInStarBar: "Watch Power Draw alongside Latency, Ping Success, and Events.",
        nextStep: "If service still feels bad, investigate obstruction, router/client path, or service-side factors.",
      },
      {
        signal: "USB-C or DC source is under-rated",
        whatItSuggests: "The terminal may boot, brown out, or behave unpredictably if the power source cannot satisfy Starlink Mini requirements.",
        checkInStarBar: "Look for power telemetry gaps, sudden event clusters, and status changes around load changes.",
        nextStep: "Verify the source supports the required USB-PD/DC input and test with a known-good Starlink-rated supply.",
      },
      {
        signal: "Power drops or disappears",
        whatItSuggests: "Battery, cable, adapter, USB-PD source, or DC power path may be unstable.",
        checkInStarBar: "Look for power telemetry gaps, partial fields, and event timing around the drop.",
        nextStep: "Check the power source rating and Starlink Mini power requirements before blaming the network.",
      },
      {
        signal: "Power rises with degraded connection",
        whatItSuggests: "Thermal, usage, environment, or terminal behavior may be changing at the same time as connectivity.",
        checkInStarBar: "Compare watts with latency, ping success, events, obstruction, and throughput.",
        nextStep: "Record a before/after window and test placement, load, and power source separately.",
      },
      {
        signal: "Runtime estimate is worse than expected",
        whatItSuggests: "The full power system has losses or extra loads beyond the terminal's average draw.",
        checkInStarBar: "Use observed watts as one input, not a complete battery calculator.",
        nextStep: "Include inverter/DC losses, router/device loads, battery usable capacity, and weather in runtime math.",
      },
    ],
    starBarChecks: [
      "Put Power Draw in the menu bar during a battery session.",
      "Mark the time when the power source changes, then compare Events and Ping Success.",
      "Check whether the measured draw is stable, rising, dropping, or unavailable.",
      "Compare watts against Starlink's published Mini power ranges and your own power-source rating.",
      "Do not treat StarBar as a battery recommender; use it as live telemetry for your setup.",
    ],
    decisionSteps: [
      {
        question: "Is power telemetry present and stable?",
        yes: "Use latency, ping, obstruction, and events to diagnose the connection issue.",
        no: "Inspect power source, cable, adapter, USB-PD/DC rating, and terminal reachability.",
      },
      {
        question: "Are you using a third-party power source?",
        yes: "Verify it meets Starlink Mini requirements and account for conversion losses.",
        no: "Compare actual draw with the official average/idle ranges and nearby connection symptoms.",
      },
      {
        question: "Did connectivity degrade when watts changed?",
        yes: "Treat power as a candidate cause and test with a known-good source.",
        no: "Keep power in the background and focus on obstruction, router, and service-side signals.",
      },
    ],
    sourceLinks: [
      {
        label: "Starlink power requirements",
        href: starlinkSources.miniPower,
        note: "Official average/idle power ranges across Starlink models, including Mini.",
      },
      {
        label: "Powering Starlink Mini",
        href: starlinkSources.miniPowerHowTo,
        note: "Official Mini power guidance, including the 20-40 W average, 15 W idle, and USB-PD requirements surfaced in the SERP.",
      },
      {
        label: "Supported Mini power sources",
        href: starlinkSources.miniPowerSource,
        note: "Official input rating and power-source cautions for Starlink Mini.",
      },
      {
        label: "Mini specification sheet",
        href: starlinkSources.miniSpecSheet,
        note: "Official PDF with Mini power consumption, input rating, and USB-PD requirement.",
      },
    ],
    sections: [
      {
        title: "Short answer",
        body:
          "Starlink Mini power consumption matters because battery runtime depends on actual watts, not only published estimates. StarBar can show local power telemetry from your Mac when the reachable Starlink hardware exposes it.",
      },
      {
        title: "Why watts move",
        body:
          "Power can change with hardware state, environment, network activity, thermal behavior, setup mode, and power-system losses. That is why watching live local draw can be more useful than relying only on a single static estimate.",
      },
      {
        title: "Use power with diagnostics",
        body:
          "A watt reading is most useful when paired with latency, ping success, recent events, obstruction state, throughput, and router reachability. StarBar keeps those signals in one Mac-side diagnostic flow.",
      },
      {
        title: "Battery runtime is system-specific",
        body:
          "Runtime depends on battery capacity, voltage conversion, inverter or DC losses, other devices, cable quality, weather, and how Starlink is behaving. StarBar can help watch draw, but it cannot know your whole power system automatically.",
      },
      {
        title: "Simple runtime math",
        body:
          "Use observed watts as the denominator: usable watt-hours times your efficiency factor, divided by observed watts. A 300 Wh pack at 85% usable efficiency powering a 30 W load is roughly 8.5 hours before extra router, laptop, weather, and cable losses.",
      },
      {
        title: "Good fit for nomads",
        body:
          "Digital nomads, RV travelers, van-life setups, cabins, boats, and backup-power users often care about stable connectivity and power budget at the same time. StarBar is built for that mixed reality.",
      },
    ],
    faq: [
      {
        question: "Can StarBar show exact Starlink Mini watts?",
        answer:
          "StarBar shows local power telemetry when the reachable Starlink hardware exposes it. Availability can vary by model, firmware, router state, and local reachability.",
      },
      {
        question: "Does StarBar recommend a battery?",
        answer:
          "No. StarBar is a telemetry utility, not a battery selector. It can help you observe power draw, but battery choice depends on your full setup.",
      },
      {
        question: "Can StarBar run without my Starlink account password?",
        answer:
          "Yes for core diagnostics. StarBar is local-network-first and does not require your Starlink password for the core telemetry experience.",
      },
    ],
    relatedLinks: [
      { label: "Power draw feature", href: "/features/power-draw/", description: "See how StarBar exposes watts in the menu bar." },
      { label: "Latency and ping", href: "/features/latency/", description: "Pair power with connection stability." },
      { label: "Starlink app for Mac", href: "/starlink-app-for-mac/", description: "Use StarBar as the Mac companion." },
    ],
    updated: "2026-06-04",
    primaryQuery: "starlink mini power consumption",
  },
  {
    kind: "resource",
    path: "/resources/starlink-speed-test-latency-ping/",
    title: "Starlink Speed Test vs Latency and Ping: What Each Means | StarBar",
    description:
      "Understand Starlink speed tests, latency, ping success, packet loss symptoms, and why StarBar keeps multiple local connection signals visible on macOS.",
    eyebrow: "Speed and stability",
    h1: "A Starlink speed test is only one signal.",
    lede:
      "Speed matters, but unstable Starlink often shows up as latency spikes, lower ping success, and short events. StarBar keeps those signals visible together on your Mac.",
    primaryCta: "Watch latency and ping",
    secondaryCta: "Get StarBar",
    heroImage: {
      src: "/screens/latency.png",
      alt: "StarBar latency screen showing round-trip time and local Starlink diagnostics",
    },
    signalTiles: [
      { label: "Latency", value: "21 ms", detail: "round trip", tone: "success" },
      { label: "Ping", value: "93.4%", detail: "recent success", tone: "warning" },
      { label: "Throughput", value: "1.0 MB/s", detail: "download now" },
      { label: "Speed", value: "8 Mbps", detail: "test context" },
    ],
    diagnosticRows: [
      {
        signal: "High download, bad calls",
        whatItSuggests: "Bandwidth may be fine while latency, jitter, or packet success is the problem.",
        checkInStarBar: "Put Latency or Ping Success in the menu bar during the call.",
        nextStep: "Compare the call window with Events, obstruction, router reachability, and throughput.",
      },
      {
        signal: "Router-to-internet and device speed disagree",
        whatItSuggests: "The official Starlink speed test can separate Starlink/router performance from device or Wi-Fi performance.",
        checkInStarBar: "Compare local throughput, latency, ping success, and client/router context while testing.",
        nextStep: "If router performance is good but the device result is poor, debug Wi-Fi, client, VPN, DNS, or local routing.",
      },
      {
        signal: "Slow speed on one device",
        whatItSuggests: "Client, Wi-Fi, VPN, DNS, or app-specific behavior may be responsible.",
        checkInStarBar: "Check network client context where available and compare another device.",
        nextStep: "Follow official slow-speed guidance: test without VPN and isolate device/router causes.",
      },
      {
        signal: "Low ping success",
        whatItSuggests: "Packets are failing or timing out; this often feels like stutter more than slowness.",
        checkInStarBar: "Watch Ping Success with recent Events and obstruction state.",
        nextStep: "Prioritize stability troubleshooting before chasing higher download numbers.",
      },
      {
        signal: "Throughput flat but latency spikes",
        whatItSuggests: "The path may be congested, obstructed, or briefly interrupted even without active downloads.",
        checkInStarBar: "Compare Latency, Throughput, Events, and Status in the same time window.",
        nextStep: "Run a controlled test: same device, no VPN, same location, then repeat after a placement/router change.",
      },
    ],
    starBarChecks: [
      "Before running a speed test, put Latency or Ping Success in the menu bar.",
      "Run the speed test and watch whether latency or ping success changes during the test.",
      "Compare live throughput with the app or browser result.",
      "Check Events immediately after a failed call or stream.",
      "Use official support paths if speeds remain poor after VPN, device, router, and congestion checks.",
    ],
    decisionSteps: [
      {
        question: "Is the complaint about downloads or real-time stability?",
        yes: "For downloads, inspect throughput and speed-test context.",
        no: "For calls/games/remote work, prioritize latency, ping success, and events.",
      },
      {
        question: "Do all devices show the same speed/stability problem?",
        yes: "Investigate Starlink/router/obstruction/congestion.",
        no: "Investigate client device, Wi-Fi band, VPN, DNS, or app-specific behavior.",
      },
      {
        question: "Does the official slow-speed checklist still fail?",
        yes: "Use Starlink support with your local evidence.",
        no: "Keep the working configuration and monitor for recurrence.",
      },
    ],
    sourceLinks: [
      {
        label: "Slow speeds troubleshooting",
        href: starlinkSources.slowSpeeds,
        note: "Official Starlink guidance for VPN, device, router, equipment, congestion, and support escalation.",
      },
      {
        label: "Run a Starlink speed test",
        href: starlinkSources.speedTest,
        note: "Official explanation that app speed tests default to measuring router-to-internet speed.",
      },
      {
        label: "Starlink specifications",
        href: starlinkSources.starlinkSpecs,
        note: "Official Starlink performance specifications, including published latency ranges.",
      },
      {
        label: "Improving Starlink latency",
        href: starlinkSources.latencyPdf,
        note: "Official Starlink latency explainer for why delay has multiple contributing factors.",
      },
      {
        label: "Third-party router setup",
        href: starlinkSources.thirdPartyRouter,
        note: "Official router and health-check advice relevant to speed and stability diagnosis.",
      },
    ],
    sections: [
      {
        title: "Short answer",
        body:
          "A Starlink speed test measures transfer rate. Latency measures delay. Ping success helps reveal whether packets are getting through. For real-world stability, you need more than one number.",
      },
      {
        title: "Why speed can mislead",
        body:
          "A connection can test fast between interruptions but still feel bad during calls, games, remote desktops, or uploads. Brief drops and latency spikes can be more disruptive than a lower average download number.",
      },
      {
        title: "Router test vs device test",
        body:
          "A router-to-internet test answers whether Starlink itself can move traffic from the router outward. A device test adds Wi-Fi, Ethernet, VPN, DNS, adapter, and client load. When those disagree, StarBar's local client/router context helps keep the investigation grounded.",
      },
      {
        title: "What to watch during work",
        body:
          "During a call or focused session, keep latency or ping success in the menu bar. If the connection stutters, open StarBar and compare recent events, throughput, obstruction state, and router reachability.",
      },
      {
        title: "When to run a speed test",
        body:
          "Run a speed test when you need throughput context, but read it alongside the stability signals. StarBar keeps speed-test access and local telemetry near each other.",
      },
      {
        title: "What remains outside StarBar",
        body:
          "Remote service outages, internet routing, account state, and official service incidents may require sources outside local telemetry. Use official Starlink support for account and service-side questions.",
      },
    ],
    faq: [
      {
        question: "Is latency more important than speed?",
        answer:
          "It depends on the task. Calls, gaming, and remote work are often more sensitive to latency and packet loss than raw download speed.",
      },
      {
        question: "What is ping success?",
        answer:
          "Ping success is a recent measure of whether test packets are getting through. Drops can explain stutters even when bandwidth looks acceptable.",
      },
      {
        question: "Can StarBar run Starlink speed tests?",
        answer:
          "StarBar includes speed-test context where local Starlink router telemetry supports it, alongside latency, ping, throughput, and event signals.",
      },
    ],
    relatedLinks: [
      { label: "Latency feature", href: "/features/latency/", description: "Keep round-trip time in the menu bar." },
      { label: "Starlink not working", href: "/resources/starlink-not-working/", description: "Troubleshoot unstable behavior." },
      { label: "StarBar features", href: "/features/", description: "See the full diagnostic toolkit." },
    ],
    updated: "2026-06-04",
    primaryQuery: "starlink speed test",
  },
  {
    kind: "resource",
    path: "/resources/starlink-local-api/",
    title: "Starlink Local API and Telemetry: What a Mac App Can Read | StarBar",
    description:
      "A plain-language guide to Starlink local telemetry, API-like signals, partial fields, router reachability, and what StarBar can show from macOS.",
    eyebrow: "Local telemetry",
    h1: "Starlink local telemetry, explained for Mac users.",
    lede:
      "StarBar is built around local-network-first Starlink telemetry. That means it can be useful without asking for your Starlink account password, but it also means some fields depend on what your hardware exposes locally.",
    primaryCta: "Download StarBar",
    secondaryCta: "Get StarBar",
    heroImage: {
      src: "/screens/network.png",
      alt: "StarBar network screen showing local Starlink router and client telemetry on macOS",
    },
    signalTiles: [
      { label: "Router", value: "Reachable", detail: "local network", tone: "success" },
      { label: "Terminal", value: "Mini", detail: "hardware context" },
      { label: "Client", value: "Mac", detail: "local device" },
      { label: "Partial", value: "--", detail: "unexposed field", tone: "warning" },
    ],
    diagnosticRows: [
      {
        signal: "Router reachable, terminal fields present",
        whatItSuggests: "Your Mac has a useful local telemetry path into the Starlink setup.",
        checkInStarBar: "Inspect status, latency, ping success, events, obstruction, hardware, and network clients.",
        nextStep: "Use StarBar as the first-pass diagnostic surface before opening deeper support workflows.",
      },
      {
        signal: "Search result mentions Enterprise or Telemetry API",
        whatItSuggests: "The page may be about account/device management APIs, not the same local LAN telemetry path StarBar uses.",
        checkInStarBar: "Use StarBar for local status and diagnostics without treating it as an account-management client.",
        nextStep: "Use official Enterprise or Telemetry API docs if you need account, fleet, or portal-style integration.",
      },
      {
        signal: "Router reachable, terminal fields missing",
        whatItSuggests: "The router may be reachable while dish/terminal telemetry is unavailable, partial, or blocked by topology.",
        checkInStarBar: "Look for partial data labels and which cards are unavailable.",
        nextStep: "Check bypass mode, third-party router static route, mesh, or firmware/hardware limitations.",
      },
      {
        signal: "Everything local is unreachable",
        whatItSuggests: "The Mac may not have a route to Starlink local addresses or may be on another network.",
        checkInStarBar: "Confirm whether any hardware/client fields populate at all.",
        nextStep: "Check Wi-Fi/Ethernet network, third-party router route, VPN, and router light state.",
      },
      {
        signal: "Specific field shows --",
        whatItSuggests: "That field is not currently exposed or reliable for this hardware/firmware/setup state.",
        checkInStarBar: "Use the partial-data cue as information, not a bug by default.",
        nextStep: "Diagnose with adjacent signals rather than inventing the missing value.",
      },
    ],
    starBarChecks: [
      "Open StarBar while connected to the same local network as the Starlink hardware.",
      "Check whether router, terminal, hardware, and client sections populate.",
      "Look for partial-data labels before assuming a metric is zero or normal.",
      "If using a third-party router, verify whether local Starlink status access needs a static route.",
      "Use account-level Starlink tools for billing, activation, plans, and official support.",
    ],
    decisionSteps: [
      {
        question: "Does StarBar show router/client information?",
        yes: "The Mac can see at least part of the local network path.",
        no: "Start with network selection, Wi-Fi/Ethernet, VPN, and router reachability.",
      },
      {
        question: "Does StarBar show terminal/dish information?",
        yes: "Use local telemetry for status, events, obstruction, latency, and power checks.",
        no: "Investigate topology: bypass mode, third-party router route, mesh, firmware, or local endpoint reachability.",
      },
      {
        question: "Is the missing data account-related?",
        yes: "Use official Starlink account/support tools; local telemetry is not account authority.",
        no: "Compare adjacent local fields and note the partial state.",
      },
    ],
    sourceLinks: [
      {
        label: "Third-party router with Starlink",
        href: starlinkSources.thirdPartyRouter,
        note: "Official static-route and local status guidance for own-router setups.",
      },
      {
        label: "Starlink Telemetry API",
        href: starlinkSources.telemetryApi,
        note: "Official low-latency API reference for telemetry data exposed through Starlink account tooling.",
      },
      {
        label: "Starlink Enterprise API",
        href: starlinkSources.enterpriseApi,
        note: "Official account and device-management API surface, distinct from local LAN telemetry.",
      },
      {
        label: "Bypass mode",
        href: starlinkSources.bypassMode,
        note: "Official explanation of how bypass disables Starlink router Wi-Fi and changes topology.",
      },
      {
        label: "Router lights",
        href: starlinkSources.routerLights,
        note: "Official local hardware state clues when telemetry is unreachable.",
      },
    ],
    sections: [
      {
        title: "Short answer",
        body:
          "StarBar reads local Starlink telemetry exposed on your network when your Mac can reach the router or terminal. It is not the same as having full account-level API access.",
      },
      {
        title: "What local telemetry is good for",
        body:
          "Local telemetry is useful for status, latency, ping success, throughput, events, obstructions, hardware context, router clients, radio details, interfaces, and partial-data awareness when those fields are available.",
      },
      {
        title: "Local telemetry vs official APIs",
        body:
          "SERPs mix several concepts under 'Starlink API': local network telemetry, Starlink Telemetry API, and Enterprise/account APIs. StarBar is intentionally local-network-first for Mac diagnostics; it is not an account-management or fleet-provisioning console.",
      },
      {
        title: "Why fields can be missing",
        body:
          "Starlink telemetry can vary by hardware model, firmware, router mode, bypass/bridge setup, mesh configuration, and whether the dish or router is reachable from your Mac.",
      },
      {
        title: "What local telemetry is not",
        body:
          "It is not a guarantee of billing, activation, account status, plan details, official support status, or global outage state. Those require official Starlink account/support sources.",
      },
      {
        title: "Why StarBar labels partial data",
        body:
          "A diagnostic app should make uncertainty visible. When a field is not exposed locally, StarBar labels the partial state instead of guessing or pretending the data exists.",
      },
    ],
    faq: [
      {
        question: "Is there a public Starlink local API?",
        answer:
          "Starlink hardware exposes local telemetry in ways that can vary across hardware and firmware. StarBar focuses on presenting reachable local telemetry in a native Mac app rather than promising a stable public API contract.",
      },
      {
        question: "Does StarBar need my Starlink account password?",
        answer:
          "No for core diagnostics. StarBar is local-network-first and reads telemetry from reachable hardware on your network when available.",
      },
      {
        question: "Why does bypass mode matter?",
        answer:
          "Network topology can affect whether your Mac can reach router or terminal telemetry. Bypass, bridge, mesh, and third-party router setups may change what is reachable.",
      },
    ],
    relatedLinks: [
      { label: "Starlink app for Mac", href: "/starlink-app-for-mac/", description: "Understand StarBar's native Mac role." },
      { label: "StarBar features", href: "/features/", description: "See what local telemetry can power." },
      { label: "Starlink not working", href: "/resources/starlink-not-working/", description: "Use local telemetry for troubleshooting." },
    ],
    updated: "2026-06-04",
    primaryQuery: "starlink local api",
  },
];
