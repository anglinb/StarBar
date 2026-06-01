#!/usr/bin/env python3
"""Read-only Starlink local API probe harness.

This intentionally shells out to grpcurl instead of depending on checked-in
generated protobuf bindings. Starlink exposes server reflection on the local
gRPC services, so grpcurl lets us validate the live schema and calls directly.
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import socket
import subprocess
import sys
import time
import urllib.error
import urllib.request
from collections import Counter
from datetime import datetime, timezone
from pathlib import Path
from typing import Any


DEFAULT_DISH_TARGET = "192.168.100.1:9200"
DEFAULT_ROUTER_TARGET = "192.168.1.1:9000"
SERVICE = "SpaceX.API.Device.Device/Handle"

DISH_PROBES = [
    "get_status",
    "get_history",
    "dish_get_obstruction_map",
    "get_diagnostics",
    "dish_get_config",
    "dish_get_context",
    "get_location",
    "get_network_interfaces",
    "get_ping",
]

ROUTER_PROBES = [
    "get_status",
    "wifi_get_clients",
    "wifi_get_config",
    "get_diagnostics",
    "get_network_interfaces",
    "wifi_get_ping_metrics",
]


def now_slug() -> str:
    return datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")


def find_grpcurl() -> str:
    env = os.environ.get("GRPCURL")
    if env and Path(env).exists():
        return env

    found = shutil.which("grpcurl")
    if found:
        return found

    try:
        gopath = subprocess.check_output(["go", "env", "GOPATH"], text=True).strip()
    except (FileNotFoundError, subprocess.CalledProcessError):
        gopath = ""

    if gopath:
        candidate = Path(gopath) / "bin" / "grpcurl"
        if candidate.exists():
            return str(candidate)

    raise SystemExit(
        "grpcurl not found. Install with:\n"
        "  go install github.com/fullstorydev/grpcurl/cmd/grpcurl@latest\n"
        "or set GRPCURL=/path/to/grpcurl"
    )


def split_host_port(target: str) -> tuple[str, int]:
    host, port = target.rsplit(":", 1)
    return host, int(port)


def socket_check(host: str, port: int, timeout: float) -> dict[str, Any]:
    start = time.monotonic()
    try:
        with socket.create_connection((host, port), timeout=timeout):
            return {"ok": True, "elapsed_ms": round((time.monotonic() - start) * 1000)}
    except OSError as exc:
        return {
            "ok": False,
            "elapsed_ms": round((time.monotonic() - start) * 1000),
            "error": str(exc),
        }


def http_get(url: str, timeout: float) -> dict[str, Any]:
    req = urllib.request.Request(url, method="GET")
    start = time.monotonic()
    try:
        with urllib.request.urlopen(req, timeout=timeout) as response:
            body = response.read(4096)
            return {
                "ok": 200 <= response.status < 400,
                "status": response.status,
                "elapsed_ms": round((time.monotonic() - start) * 1000),
                "content_type": response.headers.get("content-type"),
                "content_length_header": response.headers.get("content-length"),
                "body_prefix": body[:160].decode("utf-8", errors="replace"),
            }
    except urllib.error.HTTPError as exc:
        body = exc.read(4096)
        return {
            "ok": False,
            "status": exc.code,
            "elapsed_ms": round((time.monotonic() - start) * 1000),
            "content_type": exc.headers.get("content-type"),
            "body_prefix": body[:160].decode("utf-8", errors="replace"),
        }
    except Exception as exc:
        return {
            "ok": False,
            "elapsed_ms": round((time.monotonic() - start) * 1000),
            "error": str(exc),
        }


def grpcurl_json(
    grpcurl: str, target: str, request_name: str, timeout: int, output_path: Path
) -> dict[str, Any]:
    payload = json.dumps({request_name: {}})
    cmd = [
        grpcurl,
        "-plaintext",
        "-max-time",
        str(timeout),
        "-d",
        payload,
        target,
        SERVICE,
    ]
    start = time.monotonic()
    proc = subprocess.run(cmd, text=True, capture_output=True)
    elapsed_ms = round((time.monotonic() - start) * 1000)

    record: dict[str, Any] = {
        "target": target,
        "request": request_name,
        "ok": proc.returncode == 0,
        "returncode": proc.returncode,
        "elapsed_ms": elapsed_ms,
        "output": str(output_path),
    }

    if proc.returncode == 0:
        output_path.write_text(proc.stdout, encoding="utf-8")
        try:
            parsed = json.loads(proc.stdout)
        except json.JSONDecodeError as exc:
            record["ok"] = False
            record["error"] = f"invalid JSON from grpcurl: {exc}"
            record["stdout_prefix"] = proc.stdout[:300]
        else:
            record["response_keys"] = [k for k in parsed.keys() if k != "apiVersion"]
            record["api_version"] = parsed.get("apiVersion")
            record["summary"] = summarize_response(request_name, parsed)
    else:
        error_path = output_path.with_suffix(".error.txt")
        error_path.write_text(proc.stderr or proc.stdout, encoding="utf-8")
        record["output"] = str(error_path)
        record["error"] = (proc.stderr or proc.stdout).strip()

    return record


def summarize_response(request_name: str, data: dict[str, Any]) -> dict[str, Any]:
    if "dishGetStatus" in data:
        status = data["dishGetStatus"]
        obs = status.get("obstructionStats", {})
        info = status.get("deviceInfo", {})
        return {
            "device": {
                "kind": "dish",
                "hardware_version": info.get("hardwareVersion"),
                "software_version": info.get("softwareVersion"),
                "uptime_s": status.get("deviceState", {}).get("uptimeS"),
            },
            "throughput_bps": {
                "downlink": status.get("downlinkThroughputBps"),
                "uplink": status.get("uplinkThroughputBps"),
            },
            "latency_ms": {"pop_ping": status.get("popPingLatencyMs")},
            "obstruction": {
                "fraction_obstructed": obs.get("fractionObstructed"),
                "time_obstructed": obs.get("timeObstructed"),
                "avg_prolonged_duration_s": obs.get("avgProlongedObstructionDurationS"),
                "avg_prolonged_interval_s": obs.get("avgProlongedObstructionIntervalS"),
                "patches_valid": obs.get("patchesValid"),
            },
            "alerts": list(status.get("alerts", {}).keys()),
            "disablement_code": status.get("disablementCode"),
            "connected_router_count": len(status.get("connectedRouters", [])),
        }

    if "dishGetHistory" in data:
        history = data["dishGetHistory"]
        events = history.get("eventLog", {}).get("events", [])
        if not events:
            events = history.get("currentHistory", {}).get("events", [])
        reasons = Counter(event.get("reason", "UNKNOWN") for event in events)
        return {
            "samples": {
                "pop_ping_drop_rate": len(history.get("popPingDropRate", [])),
                "pop_ping_latency_ms": len(history.get("popPingLatencyMs", [])),
                "downlink_throughput_bps": len(history.get("downlinkThroughputBps", [])),
                "uplink_throughput_bps": len(history.get("uplinkThroughputBps", [])),
            },
            "outage_events": {
                "count": len(events),
                "by_reason": dict(reasons.most_common()),
            },
        }

    if "dishGetObstructionMap" in data:
        obs = data["dishGetObstructionMap"]
        snr = obs.get("snr", [])
        valid = [v for v in snr if isinstance(v, (int, float)) and v >= 0]
        blocked = [v for v in valid if v <= 0.1]
        return {
            "rows": obs.get("numRows"),
            "cols": obs.get("numCols"),
            "snr_cells": len(snr),
            "valid_cells": len(valid),
            "low_snr_cells_le_0_1": len(blocked),
            "min_elevation_deg": obs.get("minElevationDeg"),
            "max_theta_deg": obs.get("maxThetaDeg"),
            "map_reference_frame": obs.get("mapReferenceFrame"),
        }

    if "wifiGetStatus" in data:
        status = data["wifiGetStatus"]
        info = status.get("deviceInfo", {})
        leases = []
        for server in status.get("dhcpServers", []):
            leases.extend(server.get("leases", []))
        return {
            "device": {
                "kind": "router",
                "hardware_version": info.get("hardwareVersion"),
                "software_version": info.get("softwareVersion"),
                "uptime_s": status.get("deviceState", {}).get("uptimeS"),
            },
            "latency_ms": {
                "router_ping": status.get("pingLatencyMs"),
                "dish_ping": status.get("dishPingLatencyMs"),
                "pop_ping": status.get("popPingLatencyMs"),
            },
            "client_count": len(status.get("clients", [])),
            "dhcp_active_lease_count": sum(1 for lease in leases if lease.get("active")),
            "alerts": list(status.get("alerts", {}).keys()),
            "dish_disablement_code": status.get("dishDisablementCode"),
            "setup_complete": status.get("config", {}).get("setupComplete"),
        }

    if "wifiGetClients" in data:
        clients = data["wifiGetClients"].get("clients", [])
        by_iface = Counter(client.get("iface", "UNKNOWN") for client in clients)
        return {
            "client_count": len(clients),
            "by_iface": dict(by_iface.most_common()),
            "has_client_index": data["wifiGetClients"].get("hasClientIndex"),
        }

    if "wifiGetConfig" in data:
        config = data["wifiGetConfig"].get("wifiConfig", {})
        networks = config.get("networks", [])
        bsses = [
            bss
            for network in networks
            for bss in network.get("basicServiceSets", [])
        ]
        return {
            "setup_complete": config.get("setupComplete"),
            "network_count": len(networks),
            "bss_count": len(bsses),
            "bands": sorted({bss.get("band") for bss in bsses if bss.get("band")}),
            "domains": sorted({network.get("domain") for network in networks if network.get("domain")}),
        }

    if "wifiGetDiagnostics" in data:
        diag = data["wifiGetDiagnostics"]
        return {
            "kind": "router_diagnostics",
            "hardware_version": diag.get("hardwareVersion"),
            "software_version": diag.get("softwareVersion"),
            "networks": [
                {
                    "domain": network.get("domain"),
                    "ipv4": network.get("ipv4"),
                    "clients2ghz": network.get("clients2ghz"),
                    "clients5ghz": network.get("clients5ghz"),
                }
                for network in diag.get("networks", [])
            ],
        }

    if "dishGetDiagnostics" in data:
        diag = data["dishGetDiagnostics"]
        return {
            "kind": "dish_diagnostics",
            "hardware_version": diag.get("hardwareVersion"),
            "software_version": diag.get("softwareVersion"),
            "stowed": diag.get("stowed"),
            "disablement_code": diag.get("disablementCode"),
            "alerts": list(diag.get("alerts", {}).keys()) if isinstance(diag.get("alerts"), dict) else [],
        }

    if "getNetworkInterfaces" in data:
        interfaces = data["getNetworkInterfaces"].get("networkInterfaces", [])
        return {
            "interface_count": len(interfaces),
            "up_count": sum(1 for iface in interfaces if iface.get("up")),
            "names": [iface.get("name") for iface in interfaces],
        }

    if "getDeviceInfo" in data:
        info = data["getDeviceInfo"].get("deviceInfo", {})
        return {
            "id": info.get("id"),
            "hardware_version": info.get("hardwareVersion"),
            "software_version": info.get("softwareVersion"),
            "country_code": info.get("countryCode"),
            "bootcount": info.get("bootcount"),
            "build_id": info.get("buildId"),
            "hardware_index": info.get("hardwareIndex"),
            "dish_cohoused": info.get("dishCohoused"),
        }

    if "getSpeedtestStatus" in data:
        status = data["getSpeedtestStatus"].get("status", {})
        return {
            "id": status.get("id"),
            "has_download": bool(status.get("down")),
            "has_upload": bool(status.get("up")),
            "state": status.get("state"),
            "error": status.get("error"),
        }

    if "getRadioStats" in data:
        radios = data["getRadioStats"].get("radioStats", [])
        return {
            "radio_count": len(radios),
            "bands": [radio.get("band") for radio in radios],
            "thermal": [
                {
                    "band": radio.get("band"),
                    "temp2": radio.get("thermalStatus", {}).get("temp2"),
                    "duty_cycle": radio.get("thermalStatus", {}).get("dutyCycle"),
                }
                for radio in radios
            ],
        }

    if "wifiGetClientHistory" in data:
        history = data["wifiGetClientHistory"]
        return {
            "current": history.get("current"),
            "sample_counts": {
                "tx_throughput_mbps": len(history.get("txThroughputMbps", [])),
                "rx_throughput_mbps": len(history.get("rxThroughputMbps", [])),
                "ping_drop_rate": len(history.get("pingDropRate", [])),
                "ping_latency_ms": len(history.get("pingLatencyMs", [])),
            },
        }

    return {"response_keys": [k for k in data.keys() if k != "apiVersion"], "request": request_name}


def run_cloud_checks(timeout: float, access_token: str | None) -> list[dict[str, Any]]:
    checks: list[dict[str, Any]] = []
    checks.append(
        {
            "name": "oidc_discovery",
            "url": "https://starlink.com/api/auth/.well-known/openid-configuration",
            **http_get("https://starlink.com/api/auth/.well-known/openid-configuration", timeout),
        }
    )

    for name, url in [
        ("public_v2_service_lines_auth_gate", "https://starlink.com/api/public/v2/service-lines"),
        ("consumer_webagg_user_auth_gate", "https://api.starlink.com/webagg/v2/accounts/user?mobile=true"),
    ]:
        req = urllib.request.Request(url, method="GET")
        if access_token:
            req.add_header("Authorization", f"Bearer {access_token}")
        start = time.monotonic()
        try:
            with urllib.request.urlopen(req, timeout=timeout) as response:
                body = response.read(4096)
                checks.append(
                    {
                        "name": name,
                        "url": url,
                        "ok": 200 <= response.status < 400,
                        "status": response.status,
                        "elapsed_ms": round((time.monotonic() - start) * 1000),
                        "body_prefix": body[:160].decode("utf-8", errors="replace"),
                    }
                )
        except urllib.error.HTTPError as exc:
            body = exc.read(4096)
            checks.append(
                {
                    "name": name,
                    "url": url,
                    "ok": False,
                    "status": exc.code,
                    "elapsed_ms": round((time.monotonic() - start) * 1000),
                    "body_prefix": body[:160].decode("utf-8", errors="replace"),
                }
            )
        except Exception as exc:
            checks.append(
                {
                    "name": name,
                    "url": url,
                    "ok": False,
                    "elapsed_ms": round((time.monotonic() - start) * 1000),
                    "error": str(exc),
                }
            )
    return checks


def main() -> int:
    parser = argparse.ArgumentParser(description="Probe Starlink local APIs with grpcurl.")
    parser.add_argument("--dish-target", default=DEFAULT_DISH_TARGET)
    parser.add_argument("--router-target", default=DEFAULT_ROUTER_TARGET)
    parser.add_argument("--out", default=f"results/run-{now_slug()}")
    parser.add_argument("--timeout", type=int, default=8)
    parser.add_argument("--skip-cloud", action="store_true")
    parser.add_argument("--access-token", default=os.environ.get("STARLINK_ACCESS_TOKEN"))
    parser.add_argument("--skip-large", action="store_true", help="Skip history and obstruction-map captures.")
    args = parser.parse_args()

    grpcurl = find_grpcurl()
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)

    report: dict[str, Any] = {
        "started_at": datetime.now(timezone.utc).isoformat(),
        "grpcurl": grpcurl,
        "targets": {
            "dish": args.dish_target,
            "router": args.router_target,
        },
        "reachability": {},
        "http": {},
        "cloud": [],
        "grpc": [],
    }

    for name, target in [("dish", args.dish_target), ("router", args.router_target)]:
        host, port = split_host_port(target)
        report["reachability"][name] = socket_check(host, port, args.timeout)

    report["http"]["dish_ui"] = http_get("http://192.168.100.1/", args.timeout)
    report["http"]["dish_grpc_web_get_gate"] = http_get(
        "http://192.168.100.1:9201/SpaceX.API.Device.Device/Handle", args.timeout
    )
    report["http"]["router_ui"] = http_get("http://192.168.1.1/", args.timeout)

    if not args.skip_cloud:
        report["cloud"] = run_cloud_checks(args.timeout, args.access_token)

    probe_sets = [
        ("dish", args.dish_target, DISH_PROBES),
        ("router", args.router_target, ROUTER_PROBES),
    ]
    large = {"get_history", "dish_get_obstruction_map"}
    for target_name, target, probes in probe_sets:
        for request_name in probes:
            if args.skip_large and request_name in large:
                continue
            output_path = out_dir / f"{target_name}_{request_name}.json"
            record = grpcurl_json(grpcurl, target, request_name, args.timeout, output_path)
            record["target_name"] = target_name
            report["grpc"].append(record)
            status = "ok" if record["ok"] else "fail"
            print(f"{status:4} {target_name:6} {request_name}")

    summary_path = out_dir / "summary.json"
    summary_path.write_text(json.dumps(report, indent=2, sort_keys=True), encoding="utf-8")
    print(f"\nWrote {summary_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
