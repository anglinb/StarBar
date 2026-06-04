# StarBar Implementation Plan

Date: 2026-05-24

Sources:

- `docs/starlink-menu-bar-parity-plan.md`
- `starlink-api-lab/README.md`
- `starlink-api-lab/VALIDATION.md`

Goal: build a local-first Mac menu bar diagnostic app that answers, in one click, whether the current problem is the Starlink link, the router/Wi-Fi path, DNS/internet reachability, or an obstructed dish.

## Guardrails

- MVP is read-only. Do not call reboot, stow, factory reset, bypass, snow melt write, sleep schedule write, reset obstruction map, pause device, speed-test trigger, or config-write methods.
- Use only validated local gRPC read paths for the first implementation pass:
  - Dish `192.168.100.1:9200`: `get_status`, `get_history`, `dish_get_obstruction_map`
  - Router `192.168.1.1:9000`: `get_status`, `wifi_get_clients`, `wifi_get_config`
- Avoid denied or unimplemented calls in production code and live tests:
  - Dish `dish_get_context`: `PermissionDenied`
  - Dish `get_location`: `PermissionDenied`
  - Dish `get_ping`: `Unimplemented`
  - Dish `get_network_interfaces`: `Unimplemented`
  - Router `wifi_get_ping_metrics`: `PermissionDenied`
- Cloud account/subscription APIs are out of scope until an authenticated cloud adapter is explicitly added.

## App Architecture

### Existing App Entry

- Keep `AppDelegate` as the menu bar app bootstrap.
- Keep `StatusBarController` as the owner of `NSStatusItem`, `NSPopover`, detached windows, and menu bar icon/title updates.
- Replace the placeholder `MenuBarView` with a route-driven SwiftUI popover rooted at Home.
- Keep `SettingsView` as the macOS Settings scene, but distinguish app preferences from Starlink/router settings shown inside the diagnostic popover.

### Runtime Components

- `StarBarStore`
  - Main-actor observable store consumed by SwiftUI screens and `StatusBarController`.
  - Holds current `DishStatus`, `RouterStatus`, `RouterClient`, `RouterConfig`, `ObstructionMap`, `HistorySample`, `StarBarEvent`, and `LocalReachability` snapshots.
  - Owns user-facing state: selected screen, selected time range, stale/error banners, and last refresh timestamp.

- `StarlinkTelemetryService`
  - Async service that polls dish, router, and local reachability sources.
  - Provides a single normalized `TelemetrySnapshot` update to the store.
  - Runs with short timeouts and treats partial failure as first-class state. Router unavailable should not hide dish telemetry, and dish unavailable should not hide router/client telemetry.

- `GrpcurlStarlinkClient`
  - Initial local gRPC implementation.
  - Uses `Process` to invoke `grpcurl -plaintext -max-time <seconds> -d '{"get_status":{}}' <target> SpaceX.API.Device.Device/Handle`.
  - Resolves `grpcurl` from `GRPCURL`, `PATH`, then `$(go env GOPATH)/bin/grpcurl`, matching the lab scripts.
  - Decodes JSON responses into narrow DTOs and maps them into app models.
  - Never shells out for write/control requests.

- `NativeStarlinkClient`
  - Future replacement behind the same protocol as `GrpcurlStarlinkClient`.
  - Generate Swift bindings from captured descriptor sets produced by `starlink-api-lab/scripts/capture_protoset.sh`.
  - Keep the mapper layer unchanged so UI and tests do not care whether telemetry came from `grpcurl` or native gRPC.

- `HistoryStore`
  - Local rolling cache under Application Support.
  - Persists normalized samples/events beyond the dish's 900-sample rolling window so StarBar can show `15m`, `1h`, `6h`, and `12h` views.
  - Store sanitized normalized records by default. Raw JSON capture should remain opt-in debug output and ignored by git.

### Polling Defaults

- Dish status: every 5 seconds while the popover is open, every 15 seconds in menu-bar-only background mode.
- Dish history: every 15 seconds to avoid losing the rolling buffer.
- Router status/clients: every 15-30 seconds.
- Router config: on app start, on Settings screen open, then every 5 minutes.
- Obstruction map: on Obstructions screen open, then every 60 seconds while visible.
- Local reachability: every 10 seconds, using non-mutating socket/DNS/HTTPS checks.

## Screen Plan In Build Order

### 1. Menu Bar / Home

Implementation:

- Update `StatusBarController` to inject `StarBarStore` into `MenuBarView`.
- Menu bar icon states:
  - green: online and healthy
  - yellow: obstructed, degraded, elevated latency, or recent outages
  - red: offline, no dish response, or no internet path
  - gray: Starlink telemetry unavailable
- Optional menu bar text should come from one compact metric: latest latency, ping success, current outage duration, or status reason.
- Home popover should show:
  - device/model/status header
  - primary problem card
  - last refresh and telemetry health
  - shortcut buttons for Statistics, Events, Network, and Obstructions
  - read-only rows for Settings and Speed Test placeholders

Data mapping:

- Dish `get_status`: device info, software version, disablement code, alerts, current throughput, POP latency, obstruction summary, alignment state if present.
- Dish `get_history`: recent outage/event summary and latest health trend.
- Router `get_status`: router online state, router/dish/POP latency fields, DHCP/client summary if present.
- Router `wifi_get_clients`: client count and "this Mac" candidate matching by IP/MAC/hostname.

Acceptance:

- One click shows current health, likely cause, and whether dish/router telemetry is stale or unavailable.

### 2. Statistics

Implementation:

- Build the default first detail screen after Home.
- Cards: ping success, latency, throughput down/up, power draw if available, events/outages.
- Start with `15m`; enable `1h`, `6h`, and `12h` once `HistoryStore` is populated.
- Show a small "changed recently" strip: latest outage, worst latency spike, current obstruction state.

Data mapping:

- Dish `get_history`: ping drop/success arrays, latency arrays, downlink/uplink throughput arrays, outage events.
- Dish `get_status`: current throughput, current POP latency, current alert/obstruction state.
- Local cache: longer windows and derived percentiles.

Acceptance:

- Statistics can render from one successful `get_history` response and degrade gracefully if optional fields are absent.

### 3. Events

Implementation:

- Build a scrollable event list with a compact timeline header.
- Filters: all, obstruction, no pings/network interruption, no downlink/satellite unreachable, sky search, booting/unknown, local router/DNS/internet.
- Summary row: total events, total downtime, longest event, most common cause.
- Add app-generated local events for router unreachable, dish unreachable, DNS failure, and internet unreachable.

Data mapping:

- Dish `get_history`: `eventLog.events` or `currentHistory.events` reasons/durations.
- Dish `get_status`: current status reason when an event is ongoing.
- Router `get_status`: router-side latency/reachability context.
- Local reachability: router/DNS/internet events not covered by dish history.

Acceptance:

- Intermittent failures are visible with timestamps, durations, and source labels.

### 4. Network

Implementation:

- Show router, dish, and connected clients.
- Put this Mac first and label it clearly.
- Device rows include name/hostname, IP, band/interface, signal, SNR, RX/TX rate, and DHCP state when available.
- Device detail is read-only in MVP. Do not include pause/block controls.
- Show "router reachable" and "dish reachable" status chips at the top.

Data mapping:

- Router `wifi_get_clients`: client inventory, band/interface, signal strength, SNR, RX/TX stats, DHCP state.
- Router `get_status`: router status, DHCP leases, router/dish/POP latency, setup state, dish disablement state.
- Router `wifi_get_config`: SSID/BSS bands, LAN subnet, DHCP range and lease duration.
- Dish `get_status`: connected router IDs and dish health row.

Acceptance:

- User can distinguish weak Mac Wi-Fi from Starlink-side degradation without opening the phone app.

### 5. Obstructions

Implementation:

- Render a compact obstruction map in the popover and a larger version in a detachable detail window later.
- Map states: clear view, obstructed, unmapped/unknown.
- Show obstruction percentage/score, map freshness, collection accuracy, and related outage count.
- Link back to Events filtered to obstruction-related events.
- Keep "Align Starlink" as navigation to status guidance, not a write/control action.

Data mapping:

- Dish `dish_get_obstruction_map`: 123x123 SNR map, `FRAME_UT`, min elevation, max theta.
- Dish `get_status`: obstruction stats, current obstruction alert/message, alignment fields if present.
- Dish `get_history`: obstruction events and durations.

Acceptance:

- Obstruction status and map explain whether current dropouts are caused by blocked sky view.

### 6. Settings

Implementation:

- Build as read-only diagnostic settings first, inside the popover/detail UI.
- Router tab:
  - SSID/network summary
  - LAN subnet
  - DHCP range/lease duration
  - setup/bypass-like state if exposed by read-only status/config
- Starlink tab:
  - dish software version
  - uptime/state
  - disablement/alert state
  - snow melt, sleep schedule, updates as placeholders unless available through approved read-only data
- App Settings scene remains for StarBar preferences such as menu bar label mode, poll interval, and debug logging.

Data mapping:

- Router `wifi_get_config`: network, LAN, DHCP, country/setup configuration.
- Router `get_status`: router software/version/status and dish disablement summary.
- Dish `get_status`: dish software/version/status/alerts.

Acceptance:

- Settings gives useful visibility without exposing any mutating control.

### 7. Speed Test And Read-Only Placeholders

Implementation:

- Add a Speed Test screen shell after diagnostics are stable.
- MVP placeholder shows:
  - latest Starlink-reported latency/throughput from telemetry
  - last local reachability timings
  - note that no test is running automatically
- Later Mac-native speed test can measure against public endpoints and store local results.
- Do not use Starlink/router speed-test trigger calls until they are separately validated as safe and expected.

Data mapping:

- Dish `get_status`: current downlink/uplink throughput and POP latency.
- Dish `get_history`: recent throughput/latency history.
- Router `get_status`: router/dish/POP latency context.
- Local reachability: DNS/HTTPS timing.

Acceptance:

- The screen is honest and read-only; it does not consume bandwidth or mutate device state.

## Test Plan

### Unit Tests

- Mapper tests with sanitized JSON fixtures for each validated response shape.
- Derived metric tests for ping success, latency p50/p95, event totals, outage duration, stale telemetry, and menu bar health classification.
- Store tests for partial failure: dish-only success, router-only success, no grpcurl, malformed JSON, and timeout.

### Live Read-Only XCTest Suite

- Add `StarlinkLiveReadOnlyTests` as opt-in tests.
- Run only when `STARBAR_LIVE_TESTS=1`; otherwise `throw XCTSkip`.
- Resolve targets from:
  - `STARBAR_DISH_TARGET`, default `192.168.100.1:9200`
  - `STARBAR_ROUTER_TARGET`, default `192.168.1.1:9000`
  - `GRPCURL`, `PATH`, or Go bin path
- Skip gracefully if:
  - `grpcurl` is unavailable
  - socket connection to a target fails
  - reflection/service is unavailable
  - request times out
- Fail only when a reachable endpoint returns invalid JSON or a mapper cannot handle a successful response.
- Allowed live calls:
  - dish `get_status`
  - dish `get_history`
  - dish `dish_get_obstruction_map`
  - router `get_status`
  - router `wifi_get_clients`
  - router `wifi_get_config`
- Explicitly assert the live test client does not expose mutating request names.
- Do not run denied/unimplemented calls as "expected failure" tests; that wastes time and creates noisy logs.

Suggested local command:

```sh
STARBAR_LIVE_TESTS=1 xcodebuild test -project StarBar.xcodeproj -scheme StarBar -destination 'platform=macOS'
```

## Integration Milestones For Parent

1. Create model and adapter protocols:
   - `StarlinkClient`
   - `TelemetrySnapshot`
   - `DishStatus`, `RouterStatus`, `RouterClient`, `RouterConfig`, `ObstructionMap`, `HistorySample`, `StarBarEvent`

2. Add `GrpcurlStarlinkClient`:
   - six validated read-only calls
   - short timeouts
   - JSON DTO decoding
   - graceful missing-binary and unreachable-endpoint errors

3. Add `StarBarStore` and polling:
   - partial snapshot updates
   - stale/error state
   - local reachability checks
   - rolling `HistoryStore`

4. Replace placeholder Home:
   - menu bar icon/text updates
   - health card
   - shortcut navigation
   - current status and last refresh

5. Build Statistics and Events:
   - map dish history
   - cache samples
   - derive metrics/events
   - add filters and time ranges

6. Build Network:
   - router client list
   - this-Mac matching
   - read-only device detail
   - weak Wi-Fi indicators

7. Build Obstructions:
   - SNR map renderer
   - obstruction summary
   - event cross-links

8. Add Settings and Speed Test placeholders:
   - read-only router/starlink config visibility
   - no automatic speed test
   - no control-plane actions

9. Add test coverage:
   - fixture mapper tests
   - store/metric tests
   - opt-in live XCTest suite that skips cleanly

10. Replace `grpcurl` with native gRPC when ready:
    - capture current protosets
    - generate Swift bindings
    - implement `NativeStarlinkClient`
    - keep UI/store/tests on the existing adapter protocol
