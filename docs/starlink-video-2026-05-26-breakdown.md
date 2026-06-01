# Starlink App Video Breakdown - 2026-05-26

Source video:

`/Users/brian/Downloads/ScreenRecording_05-26-2026 20-44-11_1.MP4`

APK reference:

`/Users/brian/Downloads/com.starlink.mobile_2026.12.0-2000015228_2arch_7dpi_24lang_d30fa05a81117b528c1ff74b06cffedd_apkmirror.com.apkm`

## Review Method

The recording is 105.18 seconds, 1260 x 2736, with 6,102 video frames. I sampled it at 1 FPS, then reviewed the resulting UI-state frames and contact sheets. For parity work, the useful unit is a distinct screen or state, not every duplicate video frame.

The APK is an APKM bundle containing `base.apk`, a React Native bundle at `assets/index.android.bundle`, Starlink hardware models such as `dish_mini.glb` and `router_mini1.glb`, and UI strings/assets for alignment, obstructions, router settings, speed test, and support flows. The bundle confirmed that the surfaces shown in the recording are first-party Starlink app flows, not transient overlays from another app.

## Frame-State Breakdown

| Time | Screen/state | Functionality shown |
| --- | --- | --- |
| 00:00-00:03 | Home dashboard | Starlink Mini account/device header, online state, obstruction alert card, assistant/search prompt, and navigation rows. |
| 00:04-00:05 | Statistics loading | Opens Statistics and shows loading state before telemetry cards populate. |
| 00:06-00:08 | Statistics overview | Shows obstruction warning, ping success, latency, power draw, throughput, and events/outages cards with sparklines. |
| 00:09-00:12 | Ping success detail | Breaks ping success down by this device, Starlink, router, IPv4, IPv6, and DNS; includes point-of-presence control and explainer text. |
| 00:13-00:15 | Latency detail | Shows median/latest latency, Starlink/router line chart, latency distribution histogram, and explanatory copy. |
| 00:16-00:17 | Power draw detail | Shows average/current watts and recent power chart. |
| 00:18-00:20 | Throughput detail | Shows download/upload charts, current rates, speed-test CTA, and throughput explanation. |
| 00:21-00:25 | Events list | Shows event timeline, scrollable event rows, timestamps, event type, and duration badges. |
| 00:26-00:35 | Event detail: Obstructed | Shows selected event type, start time, relative age, precise duration, explanation, link to Obstructions, and related events. |
| 00:36-00:42 | Event detail/list: Sky search and unable to reach satellite | Shows details for sky search and satellite-unreachable outage causes with related event lists. |
| 00:43-00:49 | Event detail: Network interruption | Explains internet gateway interruption and embeds ping success context. |
| 00:50-00:54 | Event filters | Bottom filter state for short events and source filters: Starlink, Router, Device. |
| 00:55-00:57 | Return home | Returns to dashboard; alert and navigation rows remain primary path. |
| 00:58-01:01 | Network devices | Devices tab lists Starlink Mini network clients, including iPhone, Mac, and Watch, with private-address/band badges. |
| 01:02-01:07 | Network nodes | Nodes tab shows Starlink Mini built-in router, connected device count, and Extend WiFi coverage entry. |
| 01:08-01:12 | Router settings | Settings opens on Router tab with Networks, locked SSID, Add network, Content filtering, reboot slider, Custom DNS, Bypass mode, and Factory reset. |
| 01:13-01:20 | Obstructions | Obstruction dome map rotates; legend distinguishes unmapped, clear view, and obstructions; actions include Align Starlink, shop mounts, and find a new location. |
| 01:21-01:24 | Home overlay/return | Returns to dashboard, still emphasizing the obstruction alert. |
| 01:25-01:29 | Alignment | Shows Starlink is misaligned/determining orientation style compass, dish direction visual, and View obstructions CTA. |
| 01:30-01:36 | Settings/home repeats | Revisits router settings and home, confirming router tab structure and dashboard nav. |
| 01:37-01:44 | Speed test | Speed test screen has Starlink beam animation, download/upload/latency result slots, Start button, and Advanced disclosure. |
| 01:45 | Home | Ends back on home dashboard. |

## Parity Comparison

Already present in Starbar before this pass:

- Menu bar telemetry and diagnostic popover.
- Home obstruction alert, assistant/search visual, and key navigation.
- Statistics cards for ping, latency, power, throughput, and events.
- Events timeline and event rows.
- Network telemetry for this Mac, router clients, radio stats, and interfaces.
- Obstruction dome with unmapped/clear/obstructed legend.
- Speed-test telemetry placeholder.
- Read-only router and Starlink settings data.

Gaps fixed in this pass:

- Added home navigation rows/screens for Subscription, Alignment, and Support.
- Added Alignment screen with orientation state, compass-style visual, azimuth/elevation fields, and View obstructions CTA.
- Added Subscription screen that explains the current local telemetry limit and anchors the observed `Roam - Unlimited` plan as an account/API gap.
- Added Support screen with local troubleshooting routes for obstruction outages, internet instability, and weak Mac WiFi.
- Added Events filtering by short-event visibility and event source.
- Added selected Event detail cards with cause-specific explanations.
- Split Network into Devices and Nodes tabs, including a built-in router node and Extend WiFi coverage entry.
- Reshaped Settings into Router, Starlink, and App tabs with Starlink-app-parity rows for Networks, Add network, Content filtering, reboot, Custom DNS, Bypass mode, snow melt, sleep schedule, software updates, obstruction reset, and reset/reboot actions.
- Added a Starlink router-native speed test with opt-in Start/Cancel flow that calls `start_speedtest`, polls `get_speedtest_status`, and displays latency, download, and upload.

Remaining parity gaps:

- Starlink account/cloud integration for live subscription plan and support account state.
- Write/control actions remain intentionally disabled: reboot, factory reset, bypass mode, DNS changes, snow melt, sleep schedule, and obstruction-map reset.
- Device pause/rename and deeper per-device event history are not implemented.
- Full Starlink assistant/search is not implemented; Starbar currently keeps the visual entry point only.
