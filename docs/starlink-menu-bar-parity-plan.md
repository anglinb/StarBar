# StarBar Starlink Menu Bar Parity Plan

Date: 2026-05-24

## Scope

This plan is based on the supplied recording:

`/Users/brian/Downloads/ScreenRecording_05-24-2026 14-54-03_1.MP4`

I sampled the 56.6 second recording at 1 frame per second with `ffmpeg`, reviewed contact sheets, and inspected key frames at full size. The app in the recording is the Starlink iOS app connected to a Starlink Mini named `SL-1312787-89732-83`, showing an obstructed state.

The goal for StarBar is not to recreate a phone app inside a popover. The goal is a Mac menu bar tool optimized for: "I am working on my Mac, connected through Starlink, and something feels wrong. What is wrong, how bad is it, and what should I check next?"

## Local Fetch Feasibility

The Mac is currently on the Starlink LAN:

- Local Mac address observed by system routing: `192.168.1.77`
- Default gateway: `192.168.1.1`
- Reachable local services:
  - `192.168.100.1:9200` succeeded, likely Starlink dish local gRPC.
  - `192.168.1.1:9000` succeeded, likely router gRPC/reflection.
  - `192.168.1.1:9001` succeeded.
  - `192.168.1.1:9005` succeeded.

Public reverse-engineering docs and tools indicate:

- The dish gRPC endpoint is commonly `192.168.100.1:9200`.
- The router gRPC endpoint is commonly `192.168.1.1:9000`.
- The Starlink app Statistics screen mostly maps to dish history data.
- The app Debug/status-style data mostly maps to dish status data.
- Obstruction maps can be fetched locally, but exact field format varies by firmware.
- Local GPS/location data has been removed or is being removed as of May 2026, so location should not be treated as a reliable local data source.

References:

- `sparky8512/starlink-grpc-tools`: https://github.com/sparky8512/starlink-grpc-tools
- Protoset/endpoint notes: https://deepwiki.com/clarkzjw/starlink-grpc-golang/4.1-capturing-and-decoding-protosets
- Location change note: https://pds.codes/posts/starlink-removing-gps-from-local-api/

## Product Shape

StarBar should have three layers:

1. Menu bar item
   - Tiny always-on status: online/degraded/offline.
   - Optional compact text: latency, ping success, or current outage count.
   - Click opens the diagnostic popover.

2. Popover
   - Fast health summary.
   - Drilldown navigation for statistics, interruptions, network devices, obstructions, alignment, speed test, and settings.
   - Designed for repeated checking while working.

3. Optional detached detail window
   - Larger charts, obstruction map, event timeline, and settings.
   - Useful because some Starlink app screens are too dense for a small menu popover.

## Priority Order

### P0: Core "Why Is My Internet Bad?" Workflow

Build these first.

1. Health overview
   - Online/degraded/offline state.
   - Current Starlink status reason: obstructed, searching, no satellites, network issue, disconnected, booting, unknown.
   - Last refresh time and fetch health.
   - Most important metrics: ping success, median/latest latency, download/upload throughput, outage count.

2. Statistics overview
   - Cards for ping success, latency, power draw, throughput, events/outages.
   - 15-minute sparklines.
   - Badges for current anomaly: dropouts, high latency, obstructed, no dish response, router unreachable.

3. Events and outages
   - Timeline with event type, start time, duration.
   - Event types seen: network interruption, obstructed, sky search, unable to reach satellite.
   - Filters by type and duration.
   - Summary count over the visible window.

4. Network/device list
   - Connected clients and router/dish device rows.
   - Highlight "this Mac".
   - Connection band, IP, signal, rx/tx rate, SNR if available.
   - Useful for distinguishing "Starlink is bad" from "my Mac Wi-Fi link is bad".

5. Data fetch layer
   - Poll dish status every 5-10 seconds.
   - Poll dish history frequently enough not to lose the short rolling buffer.
   - Cache second-by-second history locally so the Mac app can show 1h/6h/12h views even if the dish only returns recent history.

### P1: Deeper Diagnostics

6. Obstruction map and obstruction status
   - Show red/white/unmapped sky map.
   - Show obstruction warning and collection accuracy message.
   - Link obstruction events to the timeline.

7. Latency drilldown
   - Starlink vs router latency line chart.
   - Median/latest labels.
   - Latency distribution histogram.
   - High latency explanation and threshold annotations.

8. Ping success drilldown
   - IPv4, IPv6, and DNS success.
   - Separate Starlink and router reachability if available.
   - Dropout runs and shortest/longest outage bursts.

9. Throughput drilldown
   - Current download/upload.
   - Recent usage chart.
   - Optional speed test result history.

10. Power draw drilldown
    - Average/current watts.
    - Recent power sparkline.
    - Useful for Starlink Mini power/thermal troubleshooting.

11. Alignment
    - Current orientation state: determining orientation, misaligned, aligned, unknown.
    - Compass-style view with dish orientation.
    - CTA to view obstructions.

### P2: Control and App-Parity Features

12. Speed test
    - Built-in speed test with download, upload, latency.
    - Advanced panel for server/source details.
    - Use the Starlink router-native `start_speedtest` flow and poll `get_speedtest_status`.

13. Router settings
    - Networks list.
    - Add network.
    - Content filtering.
    - Custom DNS.
    - Bypass mode.
    - Reboot router.
    - Factory reset.
    - These are destructive or account/router-state-changing, so require confirmations.

14. Starlink settings
    - Snow melt.
    - Sleep schedule.
    - Software updates.
    - Reset obstruction map.
    - Reboot Starlink.
    - Factory reset.
    - These are also control-plane actions and should come after read-only diagnostics.

15. Subscription and support
    - Subscription summary: plan shown in recording is `Roam - Unlimited`.
    - Support links or local troubleshooting guide.
    - Likely requires authenticated Starlink cloud/account APIs, so keep out of the first local-only build.

## Screen-by-Screen Plan

### 1. Menu Bar Item

Recording source: not shown directly, this is the Mac adaptation.

What to build:

- Status icon:
  - Green: online and healthy.
  - Yellow: degraded, obstructed, elevated latency, or recent outages.
  - Red: offline, no dish response, no internet route.
  - Gray: cannot reach Starlink telemetry.
- Optional compact text modes:
  - `20 ms`
  - `99.8%`
  - `2s outage`
  - `Obstructed`
- Click target opens the Home popover.

Data needed:

- Dish status.
- Recent history summary.
- App's own internet reachability check.
- Last successful poll timestamp.

### 2. Home / Main Dashboard

Recording: frames 1-2, 20, 27-29, 34-36, 41-43, 56-57.

Observed UI:

- Device header: `SL-1312787-89732-83`, model `Mini`.
- Large 3D Starlink Mini illustration.
- Status card: `Obstructed`, message `Your Starlink is partially obstructed`, CTA `View obstructions`.
- Prompt/search field with examples like `Can I take my Starlink on a trip?` and `Walk me through how to...`.
- Navigation rows:
  - Statistics
  - Network, `3 devices`
  - Subscription, `Roam - Unlimited`
  - Obstructions
  - Alignment
  - Speed test
  - Settings
  - Support

Menu bar adaptation:

- Top compact health card with device name/model and status.
- Primary problem card with explanation and first CTA.
- P0 shortcut row:
  - Stats
  - Events
  - Network
  - Obstructions
- Secondary rows for speed test, settings, support.
- Replace the Starlink assistant/search prompt with a local diagnostic search later. For P0, omit it.

Data needed:

- Device identity: Starlink ID/name/model.
- Online/degraded state.
- Obstruction state and message.
- Device/client count.
- Subscription name if available locally or from later cloud integration.

### 3. Statistics Overview

Recording: frames 3-5, 17-18.

Observed UI:

- Header `Statistics`.
- Warning text: `Starlink obstructed`.
- Cards:
  - Ping success: `99.8%`, last 15 minutes, sparkline.
  - Latency: `20 ms`, median last 15 minutes, sparkline.
  - Power draw: `21 W`, average last 15 minutes, sparkline.
  - Throughput: `0 Mbps`, download, sparkline.
  - Events & outages: `115 events`, last 11 hours.

Menu bar adaptation:

- This should be the default first detail screen after Home.
- Use dense cards with trend sparklines.
- Show "last 15 minutes" by default, with segmented control for `15m`, `1h`, `6h`, `12h` after local caching exists.
- Add a "what changed recently?" mini-summary:
  - latest outage
  - worst latency spike
  - current obstruction status

Data needed:

- `get_history` or equivalent dish history:
  - ping drop/success samples
  - latency samples
  - power samples
  - downlink/uplink throughput samples
  - obstruction/outage event samples if available
- Local history cache for longer than the dish rolling window.
- Derived metrics:
  - ping success percent
  - median/latest latency
  - average/current power
  - current/peak throughput
  - event count over selected window

### 4. Ping Success Detail

Recording: frames 6-9.

Observed UI:

- Header `Ping success`.
- Sections:
  - This device: Google and Cloudflare checks.
  - Starlink: ping success, about `99.76%`.
  - Router: ping success, point-of-presence selector.
  - IPv4 and IPv6 success charts.
  - DNS query success, `100.00%`.
- Explainer: dropped pings can be normal and connection may remain unaffected.

Menu bar adaptation:

- High-value troubleshooting screen.
- Split checks into:
  - Mac to router
  - Mac to public DNS targets
  - Dish to internet, if provided by Starlink history/status
  - DNS query success
- Highlight where the failure is:
  - Wi-Fi/router path
  - Starlink path
  - DNS only
  - IPv6-only or IPv4-only

Data needed:

- Dish history ping success/drop metrics.
- Local Mac probes:
  - ICMP/TCP checks to `192.168.1.1`
  - DNS lookup checks
  - HTTPS/TCP checks to public targets
- Router telemetry for point-of-presence data if available.
- IPv4/IPv6 connectivity split.

### 5. Latency Detail

Recording: frames 10-12.

Observed UI:

- Header `Latency`.
- Top stats:
  - `20 ms` median.
  - `24 ms` latest.
- Line chart with Starlink and Router series.
- Latency distribution histogram for last 11 hours.
- Explainer: high latency affects gaming, video calls, browsing; weather/high network use may contribute.

Menu bar adaptation:

- Use this to answer "is the link slow or just down?"
- Show latest, median, p95, and max.
- Compare:
  - Mac to router latency.
  - Starlink reported latency.
  - Public target latency.
- Histogram can live in detached detail window; show compact distribution in popover.

Data needed:

- Dish history latency samples.
- Router latency if exposed.
- Local Mac ping/TCP timing to router and public targets.
- Derived p50/p95/p99.

### 6. Power Draw Detail

Recording: frames 13-14.

Observed UI:

- Header `Power draw`.
- `21 W` average.
- `22 W` current.
- Sparkline.
- Explainer that power draw measures power consumed and may vary between idle and heating/melting snow.

Menu bar adaptation:

- P1 screen, useful for Mini and mobile setups.
- Show current/average/min/max.
- Add status flags if snow melt or sleep schedule affect power.

Data needed:

- Dish power telemetry from status/history.
- Snow melt mode from Starlink settings/status if available.
- Sleep schedule state if available.

### 7. Throughput Detail

Recording: frames 15-16.

Observed UI:

- Header `Throughput`.
- Starlink throughput:
  - Download observed around `0.31 Mbps` in one frame.
  - Upload observed around `0.09 Mbps` in one frame and `2.31 Mbps` in another.
- Separate download/upload charts.
- CTA `Speed test`.
- Explainer: download/upload measure data sent and received.

Menu bar adaptation:

- P1 screen.
- Show current down/up, peak over window, and recent usage spikes.
- Make speed test an action from here.

Data needed:

- Dish history usage/downlink/uplink counters or rates.
- Local Mac network interface throughput for comparison.
- Optional speed test results cache.

### 8. Events and Outages

Recording: frames 18-19.

Observed UI:

- Header `Events`.
- Timeline/overview chart from around `11:36 AM` to `2:54 PM`.
- Event list:
  - `2:36 PM Network interruption 2s`
  - `2:36 PM Obstructed 11s`
  - `2:36 PM Sky search 8s`
  - `2:35 PM Unable to reach satellite 3s`
  - repeated `Obstructed`, `Sky search`, and `Unable to reach satellite` events.

Menu bar adaptation:

- This is P0 because it explains intermittent failures best.
- Build as a scrollable list with timeline at top.
- Filters:
  - All
  - Network interruption
  - Obstruction
  - Sky search
  - Satellite unreachable
  - Router/Wi-Fi local issues
- Summary:
  - Total events.
  - Total downtime.
  - Longest outage.
  - Most common cause.

Data needed:

- Dish event/history fields with event type, timestamp, duration.
- If Starlink only exposes raw arrays, derive events from:
  - ping drops
  - obstruction state
  - booleans/status reasons
  - no-satellite/searching states
- Local app event log for router unreachable, DNS failure, internet unreachable.

### 9. Network Overview

Recording: frames 21-23.

Observed UI:

- Header `Network`, `3 devices`.
- Tabs: `Devices`, `Nodes`.
- Device rows:
  - `Starlink Mini`
  - `Mac`, `Private`, `2.4 GHz`
  - `Tesla`, `Tesla`, `2.4 GHz`
- Gear/settings icon.

Menu bar adaptation:

- P0 screen.
- Show router, dish, and clients.
- Put this Mac first and clearly labeled.
- Show whether the Mac Wi-Fi connection itself is weak.
- Add "router reachable" and "dish reachable" status.

Data needed:

- Router client list.
- Client device name, hostname/manufacturer, IP, MAC, band.
- Router/dish reachability.
- Mesh/node list if present.

### 10. Device Detail

Recording: frames 24-26.

Observed UI for `Mac`:

- Device name and editable name card.
- Pause action.
- Pausing disables internet access for this device but still allows connection to the network.
- Identity:
  - Manufacturer: `Private`
  - Connection type: `2.4 GHz`
  - IP address: `192.168.1.88`
  - MAC address masked.
- Events: `No events for this device` or `Device switching WiFi bands`.
- Connection:
  - Signal strength: `-77 dBm`
  - Rx rate: `104 Mbps`
  - Tx rate: `39 Mbps`
  - Bandwidth: `20 MHz`
  - SNR: `17 dB`
  - MCS index: `5`
  - Spatial streams: `2`

Menu bar adaptation:

- P0 for "this Mac", P1 for all devices.
- Do not include pause/block controls in first version.
- Show Wi-Fi quality:
  - signal
  - SNR
  - Rx/Tx rate
  - band
  - channel width
- Add local macOS Wi-Fi data if router data is incomplete.

Data needed:

- Router client detail endpoint.
- macOS Wi-Fi interface data as fallback.
- Device event log if available.

### 11. Alignment

Recording: frames 30-33.

Observed UI:

- `Determining orientation`.
- Text: Starlink is talking to satellites to determine which way it is pointing.
- Compass/orientation visual with cardinal directions.
- Info note: connected remotely; updates may take a few seconds.
- CTA `View obstructions`.
- Later state: `Starlink is misaligned`, "Align your Starlink with the outline."

Menu bar adaptation:

- P1.
- Present state and simple orientation graphic.
- Only build full interactive alignment if telemetry gives enough orientation data.
- Otherwise provide status plus link to obstruction map.

Data needed:

- Alignment/orientation status.
- Dish boresight/azimuth/elevation/tilt fields if available.
- Misalignment boolean or warning state.

### 12. Obstructions

Recording: frames 35-40.

Observed UI:

- Header `Obstructions`.
- Gear icon.
- Sky map with:
  - Unmapped
  - Clear view
  - Obstructions
- Red obstruction regions, white clear-view regions, gray/unmapped regions.
- Warning: Starlink is partially obstructed; map accuracy improves as it collects more data.
- Buttons:
  - Align Starlink
  - Shop for mounts
  - Find a new location

Menu bar adaptation:

- P1, but linked from P0 alerts.
- Render a compact obstruction map in popover.
- Larger map in detail window.
- Show:
  - obstruction percentage/score if available
  - affected directions
  - when map was last updated
  - related outage events
- Omit shopping CTA. Keep "Find a new location" as informational/troubleshooting copy only.

Data needed:

- Obstruction map grid/data.
- Obstruction status and mapped/clear/obstructed percentages.
- Dish orientation/compass mapping.
- Reset obstruction map action later.

### 13. Speed Test

Recording: frames 44-47.

Observed UI:

- Header `Speed test`.
- Starlink beam animation.
- Metrics:
  - Download Mbps
  - Upload Mbps
  - Latency ms
- Button `Start`.
- `Advanced` collapsible section.

Menu bar adaptation:

- P2.
- Use the verified Starlink router-native speed test:
  - trigger `start_speedtest` on the local router
  - poll `get_speedtest_status` until the router reports completion
  - display router-reported download/upload results and current Starlink latency
- Avoid auto-running speed tests because they consume bandwidth.

Data needed:

- Router `start_speedtest` and `get_speedtest_status` responses.
- Result history.

### 14. Router Settings

Recording: frames 48-51.

Observed UI:

- Header `Settings`.
- Segmented control: `Router`, `Starlink`.
- Router tab:
  - Networks
  - `StarlinkMini` locked network row
  - Add network
  - Content filtering
  - Reboot router with slide-to-reboot
  - Advanced:
    - Custom DNS
    - Bypass mode
    - Factory reset

Menu bar adaptation:

- P2.
- First build as read-only settings display.
- Add actions only with clear confirmation.
- Reboot/factory reset/bypass mode must require explicit confirmation and probably a secondary confirmation.

Data needed:

- Router configuration endpoint.
- Network SSID/security list.
- Custom DNS state.
- Bypass mode state.
- Control endpoints for reboot/factory reset.

### 15. Starlink Settings

Recording: frames 52-55.

Observed UI:

- Starlink tab:
  - Snow melt
  - Sleep schedule
  - Software updates
  - Reset obstruction map with slide-to-reset
  - Reboot Starlink with slide-to-reboot
  - Advanced:
    - Factory reset

Menu bar adaptation:

- P2.
- Read-only first:
  - snow melt state
  - sleep schedule
  - software version/update status
- Later add guarded controls:
  - reboot
  - reset obstruction map
  - sleep schedule changes
  - snow melt changes

Data needed:

- Dish status/settings endpoint.
- Firmware version and update availability.
- Sleep schedule state.
- Snow melt state.
- Control endpoints.

### 16. Subscription

Recording: only visible as nav row, `Roam - Unlimited`.

Menu bar adaptation:

- P2 or later.
- Show simple plan label only if local data exposes it.
- Full billing/account details likely require authenticated Starlink cloud integration.

Data needed:

- Local plan name if exposed.
- Otherwise cloud account API/session, which is out of scope for the local-first build.

### 17. Support

Recording: visible as nav row.

Menu bar adaptation:

- P2.
- Prefer local support:
  - "Dish unreachable"
  - "Router reachable but no internet"
  - "Obstructed"
  - "High latency"
  - "This Mac has weak Wi-Fi"
- Link to official Starlink support later.

Data needed:

- Mostly derived from existing diagnostics.

## Data Model Draft

### DishStatus

- deviceName
- deviceId
- model
- softwareVersion
- onlineState
- statusReason
- uptime
- obstructionState
- obstructionMessage
- alignmentState
- boresight/orientation fields if available
- powerCurrentWatts
- powerAverageWatts
- alerts
- snowMeltState
- sleepSchedule
- updateState

### HistorySample

- timestamp
- pingSuccessPercent or pingDrop
- latencyMs
- loadedLatencyMs if available
- downloadMbps
- uploadMbps
- powerWatts
- obstructionFraction or obstructionFlags
- statusReason

### Event

- id
- startTime
- endTime
- durationSeconds
- type
- source: dish/router/mac
- severity
- relatedMetrics

### RouterDevice

- id
- name
- manufacturer
- hostname
- ipAddress
- macAddress
- connectionType
- band
- signalDbm
- rxMbps
- txMbps
- channelWidthMHz
- snrDb
- mcsIndex
- spatialStreams
- isThisMac
- events

### LocalReachability

- canReachRouter
- canReachDish
- canResolveDNS
- canReachInternetIPv4
- canReachInternetIPv6
- latencyToRouterMs
- latencyToPublicTargetMs
- lastCheckedAt

## Implementation Plan

### Phase 1: Local Telemetry Spike

Goal: verify fetches before UI expansion.

- Add a Starlink telemetry service layer.
- Capture/compile current protobuf schema or use a Swift gRPC client generated from a captured protoset.
- Confirm read-only calls:
  - dish status
  - dish history
  - obstruction data
  - router/client list
  - router/client detail
- Log raw JSON/protobuf snapshots to a local ignored folder for schema study.
- Build a mapper from raw fields to the data model above.

Acceptance criteria:

- StarBar can show current dish status.
- StarBar can show 15 minutes of ping/latency/throughput/power history.
- StarBar can list connected devices or clearly report router-client fetch unavailable.

### Phase 2: P0 Menu Bar Diagnostics

Goal: the app is useful while debugging a bad connection.

- Menu bar health icon.
- Home popover.
- Statistics overview.
- Events/outages list.
- Network overview with "this Mac" row.
- Local reachability probes.
- Local history cache.

Acceptance criteria:

- In one click, user sees whether the issue is Starlink, router/Wi-Fi, DNS, or general internet reachability.
- Intermittent dropouts are visible with timestamps and durations.

### Phase 3: P1 Detail Screens

Goal: close parity on diagnostic screens.

- Ping success detail.
- Latency detail.
- Throughput detail.
- Power detail.
- Obstruction map.
- Alignment status.
- Larger detached detail window for charts/maps.

Acceptance criteria:

- StarBar covers all read-only diagnostic views seen in the recording.
- Obstruction events and obstruction map are cross-linked.

### Phase 4: P2 Controls and Settings

Goal: app parity beyond diagnostics.

- Speed test.
- Read-only router settings.
- Read-only Starlink settings.
- Guarded controls:
  - reboot router
  - reboot Starlink
  - reset obstruction map
  - snow melt / sleep schedule if safe and verified

Acceptance criteria:

- Destructive controls are impossible to trigger accidentally.
- User can manage common Starlink/router actions without opening the phone app.

## Open Questions

- Which exact local gRPC schemas are exposed by this firmware on `192.168.100.1:9200` and `192.168.1.1:9000`?
- Are router device details available on `9000`, `9001`, or `9005` for this specific Starlink Mini setup?
- Should StarBar store router-native speed test result history?
- Is subscription plan available locally, or only through authenticated cloud APIs?
- Which control actions should StarBar support, and which should remain read-only?
- Should the menu bar label default to latency, ping success, or current status reason?

## Suggested First Build Slice

Start with the narrowest useful diagnostic loop:

1. Fetch dish status.
2. Fetch dish history.
3. Compute:
   - online/degraded/offline
   - ping success
   - median/latest latency
   - throughput
   - current status reason
   - recent outage events
4. Render:
   - menu bar state icon
   - Home health card
   - Statistics overview
   - Events list
5. Add router/client telemetry once the dish path is stable.

This gives the Mac user the highest-value answer first: "Is Starlink itself healthy right now, and if not, what changed?"
