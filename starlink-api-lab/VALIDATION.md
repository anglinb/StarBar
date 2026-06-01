# Starlink API Validation

Validated from `/Users/brian/Documents/starbar` on 2026-05-24 against the current local Starlink Mini/router network.

## Confirmed Local Surfaces

| Surface | Address | Result | Notes |
|---|---:|---|---|
| Dish gRPC | `192.168.100.1:9200` | Works | Reflection enabled. Service: `SpaceX.API.Device.Device`. |
| Dish local UI | `http://192.168.100.1/` | Works | Serves a diagnostics React app. |
| Dish gRPC-Web | `http://192.168.100.1:9201/SpaceX.API.Device.Device/Handle` | Works as POST endpoint | The local UI uses this for diagnostics/reboot/stow. GET returns method-not-allowed. |
| Router gRPC | `192.168.1.1:9000` | Works | Reflection enabled. Service: `SpaceX.API.Device.Device`. |
| Router local UI | `http://192.168.1.1/` | Works | Serves a router web UI. |

## Dish gRPC Results

| Request | Result | Useful for Starbar |
|---|---|---|
| `get_status` | Works | Live downlink/uplink throughput, POP ping latency, alert state, disablement code, alignment stats, obstruction summary, connected router IDs. |
| `get_history` | Works | 900-sample ping drop, latency, downlink, and uplink arrays plus outage events. Latest run found 258 events: obstructed, no downlink, no pings, sky search, booting, and unknown. |
| `dish_get_obstruction_map` | Works | 123x123 SNR map, `FRAME_UT`, min elevation 10 degrees, max theta 80 degrees. |
| `get_diagnostics` | Works | Hardware/software versions, alerts, disablement code, diagnostic fields used by the built-in local UI. |
| `dish_get_config` | Works | Dish config is readable. |
| `dish_get_context` | Permission denied | Present in schema but not readable on this firmware/account/policy. |
| `get_location` | Permission denied | Explicit error: `GetLocation requests disabled due to policy`. |
| `get_network_interfaces` | Unimplemented | Available on router endpoint instead. |
| `get_ping` | Unimplemented | Ping metrics should come from status/history or router status for now. |

## Router gRPC Results

| Request | Result | Useful for Starbar |
|---|---|---|
| `get_status` | Works | Router status, router/dish/POP latency, DHCP leases, client list, setup state, dish disablement code, config summary. |
| `wifi_get_clients` | Works | Client inventory, interface/band, signal strength, SNR, per-client RX/TX stats, DHCP state. |
| `wifi_get_config` | Works | SSID/BSS bands, LAN subnet, DHCP lease duration/range, country/setup state. |
| `get_diagnostics` | Works | Compact router diagnostics and 2.4/5 GHz client counts. |
| `get_network_interfaces` | Works | Interface names, up/down state, RX/TX counters, bridge membership, IPv4/IPv6 addresses. |
| `wifi_get_ping_metrics` | Permission denied | Present in schema but denied locally. |

## Cloud Results

| Surface | Result | Notes |
|---|---|---|
| OIDC discovery | Works unauthenticated | `https://starlink.com/api/auth/.well-known/openid-configuration` returns issuer, token, device auth, revocation, introspection, and supported grant metadata. |
| Official V2 service lines | Auth required | `https://starlink.com/api/public/v2/service-lines` returns `401 authenticated_user_required` without a bearer token. |
| Consumer `webagg` user endpoint | Auth required | `https://api.starlink.com/webagg/v2/accounts/user?mobile=true` returns `401 authenticated_user_required` without a bearer token. |

## Product Implications

- The menubar MVP can be local-only and still show the core useful data: throughput, ping latency, obstruction state/map, outage history, router health, and connected clients.
- Treat dish and router as separate local gRPC targets. The dish owns satellite/obstruction/history data; the router owns Wi-Fi/client/config/interface data.
- Avoid depending on `dish_get_context`, `get_location`, `get_ping`, and `wifi_get_ping_metrics` for the first version because they are denied or unimplemented here.
- Keep cloud account features optional. Official and consumer cloud surfaces both need credentials, and the undocumented consumer endpoints should be isolated behind a separate adapter if we ever use them.

