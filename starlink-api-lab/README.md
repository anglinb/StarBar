# Starlink API Lab

Read-only probes for validating the undocumented/local Starlink API surfaces before wiring them into the Mac menubar app.

## What this validates

- Dish gRPC at `192.168.100.1:9200`
- Router gRPC at `192.168.1.1:9000`
- Dish local browser UI and gRPC-Web gate at `192.168.100.1` / `:9201`
- Router local browser UI at `192.168.1.1`
- Starlink cloud auth discovery and unauthenticated auth gates

The scripts default to read-only requests. They deliberately do not issue reboot, stow, speed-test, service-plan, or config-write calls.

## Setup

Install `grpcurl` once:

```sh
go install github.com/fullstorydev/grpcurl/cmd/grpcurl@latest
```

If `grpcurl` is not on `PATH`, set:

```sh
export GRPCURL="$(go env GOPATH)/bin/grpcurl"
```

## Run

From this folder:

```sh
python3 scripts/probe_starlink.py
```

The probe writes a timestamped folder under `results/` with:

- raw JSON responses for successful gRPC calls
- `.error.txt` files for unsupported or denied calls
- `summary.json` with compact, UI-relevant findings

Raw results can include device IDs, local IP addresses, client names, MAC addresses, and other local-network details, so `results/` is ignored by git.

## Probe APK-discovered local candidates

After mining the mobile APK for additional local protobuf request names, run the parallel read-only POC:

```sh
python3 scripts/probe_local_candidates.py
```

By default it probes empty read-only request oneofs plus a few validated baseline calls, and writes `results/local-candidates-<timestamp>/summary.json` and `candidate-matrix.md`. It excludes mutating or active-traffic calls such as reboot, stow, config writes, factory reset, speed-test start/report, iperf, and connectivity tests.

## Capture the live protobuf descriptor set

The local gRPC services expose reflection. Capture the current descriptor set with:

```sh
scripts/capture_protoset.sh 192.168.100.1:9200 results/dish.protoset
scripts/capture_protoset.sh 192.168.1.1:9000 results/router.protoset
```

Those protosets are useful later if we want to generate Swift, Python, or TypeScript bindings from the exact schema shipped by the current firmware.

## Notes from the initial validation

- `192.168.100.1:9200` is reachable and exposes `SpaceX.API.Device.Device` plus reflection.
- `get_status` on the dish returns live downlink/uplink throughput, POP ping latency, alerts, disablement code, alignment stats, and obstruction summary.
- `get_history` on the dish returns ping/drop/throughput arrays and outage events, including reasons such as obstructed, no pings, no downlink, and sky search.
- `dish_get_obstruction_map` returns a 123x123 SNR map with `FRAME_UT` reference frame on this hardware/firmware.
- `dish_get_context` exists in the schema but returned `PermissionDenied` in this test.
- `get_ping` exists in the schema but returned `Unimplemented` on the dish in this test.
- `192.168.1.1:9000` is reachable and exposes router-side status/config/client data through the same `Device/Handle` service.
- Router `get_status` returns `wifiGetStatus`, including router latency, dish latency, POP latency, DHCP leases, clients, Wi-Fi config summary, and dish disablement state.
- Router `wifi_get_clients`, `wifi_get_config`, `get_diagnostics`, and `get_network_interfaces` worked.
- Router `wifi_get_ping_metrics` returned `PermissionDenied` in this test.
- `http://192.168.100.1/` serves the Starlink local diagnostics UI, and its content security policy points at `http://192.168.100.1:9201/SpaceX.API.Device.Device/Handle` for gRPC-Web.
- `https://starlink.com/api/auth/.well-known/openid-configuration` is publicly reachable. Unauthenticated official V2 and consumer `webagg` calls both returned `authenticated_user_required`, as expected.
