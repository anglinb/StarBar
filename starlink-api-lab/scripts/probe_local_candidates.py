#!/usr/bin/env python3
"""Parallel POC for read-only local Starlink API candidates.

This script probes the interesting local gRPC request oneofs discovered from
the APK/protoset without issuing calls that intentionally mutate state, run
traffic tests, reboot, stow, reset, or alter radio/router configuration.
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import socket
import subprocess
import time
from collections import Counter
from concurrent.futures import ThreadPoolExecutor, as_completed
from dataclasses import asdict, dataclass
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Literal


DEFAULT_DISH_TARGET = "192.168.100.1:9200"
DEFAULT_ROUTER_TARGET = "192.168.1.1:9000"
SERVICE = "SpaceX.API.Device.Device/Handle"
TargetScope = Literal["dish", "router", "both"]


@dataclass(frozen=True)
class Candidate:
    request: str
    targets: TargetScope
    purpose: str
    response_oneof: str | None = None
    notes: str = ""


@dataclass(frozen=True)
class ExcludedCandidate:
    request: str
    reason: str
    notes: str = ""


READ_ONLY_CANDIDATES: tuple[Candidate, ...] = (
    Candidate(
        "get_status",
        "both",
        "Primary live status snapshot for dish/router.",
        "dish_get_status or wifi_get_status",
        "Validated baseline call.",
    ),
    Candidate(
        "get_history",
        "dish",
        "Dish history arrays and outage events.",
        "dish_get_history",
        "Validated baseline call; response can be large.",
    ),
    Candidate(
        "dish_get_obstruction_map",
        "dish",
        "Dish obstruction SNR grid.",
        "dish_get_obstruction_map",
        "Validated baseline call; response can be large.",
    ),
    Candidate(
        "get_diagnostics",
        "both",
        "Hardware/software/config health fields used by Starlink diagnostics UI.",
        "dish_get_diagnostics or wifi_get_diagnostics",
        "Already validated; included so the POC captures parity fields together.",
    ),
    Candidate(
        "dish_get_config",
        "dish",
        "Readable dish config snapshot.",
        "dish_get_config",
        "Already validated on dish.",
    ),
    Candidate(
        "dish_get_context",
        "dish",
        "Dish context if local policy allows it.",
        "dish_get_context",
        "Validated as PermissionDenied on this network.",
    ),
    Candidate(
        "get_location",
        "dish",
        "Dish location if local policy allows it.",
        "get_location",
        "Validated as policy-disabled on this network.",
    ),
    Candidate(
        "get_ping",
        "dish",
        "Dish ping metrics if implemented by firmware.",
        "get_ping",
        "Validated as Unimplemented on this dish.",
    ),
    Candidate(
        "get_network_interfaces",
        "both",
        "Interface state, addresses, counters, and bridge membership.",
        "get_network_interfaces",
        "Known useful on router; dish may return Unimplemented.",
    ),
    Candidate(
        "get_device_info",
        "both",
        "Compact hardware/software identity.",
        "get_device_info",
    ),
    Candidate(
        "time",
        "both",
        "Device clock as unix_nano.",
        "time",
    ),
    Candidate(
        "get_connections",
        "both",
        "Service connection addresses and seconds since last success.",
        "get_connections",
    ),
    Candidate(
        "get_persistent_stats",
        "both",
        "Persistent router/dish counters if exposed by firmware.",
        "wifi_get_persistent_stats",
        "Request is generic; response oneof is named wifi_get_persistent_stats in the protoset.",
    ),
    Candidate(
        "get_speedtest_status",
        "both",
        "Status/result of an already-running or prior speed test.",
        "get_speedtest_status",
        "Read-only status check only; does not start a test.",
    ),
    Candidate(
        "get_radio_stats",
        "both",
        "Wi-Fi/radio airtime, channel, error, RSSI, and thermal counters.",
        "get_radio_stats",
        "Likely router-oriented, but the oneof is common.",
    ),
    Candidate(
        "transceiver_get_status",
        "dish",
        "Dish modem/transceiver state, faults, blanking state, and temperatures.",
        "transceiver_get_status",
    ),
    Candidate(
        "transceiver_get_telemetry",
        "dish",
        "Dish pointing, SNR, satellite/cell, slot, and RF telemetry.",
        "transceiver_get_telemetry",
    ),
    Candidate(
        "dish_get_emc",
        "dish",
        "Dish EMC read endpoint discovered in APK strings.",
        "dish_get_emc",
        "Read-only but policy-gated on this network.",
    ),
    Candidate(
        "dish_get_rssi_scan_result",
        "dish",
        "Dish RSSI scan result if a scan exists and policy allows it.",
        "dish_get_rssi_scan_result",
        "Read-only result fetch; does not start a scan.",
    ),
    Candidate(
        "wifi_get_clients",
        "router",
        "Router client inventory.",
        "wifi_get_clients",
        "Validated baseline call.",
    ),
    Candidate(
        "wifi_get_config",
        "router",
        "Router Wi-Fi/LAN config snapshot.",
        "wifi_get_config",
        "Validated baseline call.",
    ),
    Candidate(
        "wifi_get_ping_metrics",
        "router",
        "Router ping metrics if local policy allows it.",
        "wifi_get_ping_metrics",
        "Validated as PermissionDenied on this network.",
    ),
    Candidate(
        "wifi_get_client_history",
        "router",
        "Router client throughput/history arrays.",
        "wifi_get_client_history",
        "APK/protoset-discovered read-only candidate.",
    ),
    Candidate(
        "wifi_guest_info",
        "router",
        "Guest/online/router-dish hardware summary.",
        "wifi_guest_info",
        "Empty read-only request.",
    ),
    Candidate(
        "wifi_get_firewall",
        "router",
        "Current iptables/ipset text for router firewall inspection.",
        "wifi_get_firewall",
        "Read-only but can be verbose and privacy-sensitive.",
    ),
    Candidate(
        "wifi_backhaul_stats",
        "router",
        "Mesh/backhaul BSSID, interface, preference, and site-survey-style stats.",
        "wifi_backhaul_stats",
        "Empty read-only request; may be denied on non-mesh setups.",
    ),
)


EXCLUDED_CANDIDATES: tuple[ExcludedCandidate, ...] = (
    ExcludedCandidate("speed_test", "Runs a speed test and consumes bandwidth."),
    ExcludedCandidate("start_speedtest", "Starts a speed test and consumes bandwidth."),
    ExcludedCandidate("report_client_speedtest", "Reports client speed-test data; not a local read."),
    ExcludedCandidate("ping_host", "Actively sends traffic to an arbitrary host."),
    ExcludedCandidate("tcp_connectivity_test", "Actively opens a TCP connection to a target."),
    ExcludedCandidate("udp_connectivity_test", "Actively sends UDP probe payloads."),
    ExcludedCandidate("run_iperf_server", "Starts a local iperf server process on the device."),
    ExcludedCandidate("transceiver_if_loopback_test", "Runs a radio/transceiver test procedure."),
    ExcludedCandidate("self_test", "Runs a device self-test procedure."),
    ExcludedCandidate("wifi_self_test", "Runs a Wi-Fi self-test procedure."),
    ExcludedCandidate("wifi_run_self_test", "Runs a Wi-Fi self-test procedure."),
    ExcludedCandidate("reboot", "Reboots the device."),
    ExcludedCandidate("dish_stow", "Moves/stows the dish."),
    ExcludedCandidate("factory_reset", "Factory-resets the device."),
    ExcludedCandidate("dish_factory_reset", "Factory-resets the dish."),
    ExcludedCandidate("dish_clear_obstruction_map", "Clears useful local history/state."),
    ExcludedCandidate("dish_inhibit_gps", "Changes GPS behavior."),
    ExcludedCandidate("dish_inhibit_rf", "Changes RF behavior."),
    ExcludedCandidate("dish_power_save", "Changes power-save behavior."),
    ExcludedCandidate("wifi_set_config", "Mutates router config."),
    ExcludedCandidate("wifi_setup", "Mutates router setup/config."),
    ExcludedCandidate("wifi_toggle_poe_negotiation", "Mutates Ethernet/PoE negotiation."),
    ExcludedCandidate("wifi_toggle_umbilical_mode", "Mutates router mode."),
    ExcludedCandidate("wifi_reset_eth_phy", "Resets Ethernet PHY."),
    ExcludedCandidate("wifi_flush_hardware_nat", "Flushes router NAT state."),
)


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


def target_names(scope: TargetScope) -> tuple[str, ...]:
    if scope == "both":
        return ("dish", "router")
    return (scope,)


def grpcurl_json(
    grpcurl: str,
    target_name: str,
    target: str,
    candidate: Candidate,
    timeout: int,
    output_path: Path,
) -> dict[str, Any]:
    payload = json.dumps({candidate.request: {}})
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
        "target_name": target_name,
        "target": target,
        "request": candidate.request,
        "purpose": candidate.purpose,
        "expected_response_oneof": candidate.response_oneof,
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
            return record

        response_keys = [k for k in parsed.keys() if k != "apiVersion"]
        record["api_version"] = parsed.get("apiVersion")
        record["response_keys"] = response_keys
        record["summary"] = summarize_response(parsed)
        return record

    error_path = output_path.with_suffix(".error.txt")
    error_path.write_text(proc.stderr or proc.stdout, encoding="utf-8")
    record["output"] = str(error_path)
    record["error"] = (proc.stderr or proc.stdout).strip()
    return record


def summarize_response(data: dict[str, Any]) -> dict[str, Any]:
    if "dishGetStatus" in data:
        status = data["dishGetStatus"]
        info = status.get("deviceInfo", {})
        obs = status.get("obstructionStats", {})
        return {
            "hardware_version": info.get("hardwareVersion"),
            "software_version": info.get("softwareVersion"),
            "downlink_bps": status.get("downlinkThroughputBps"),
            "uplink_bps": status.get("uplinkThroughputBps"),
            "pop_ping_latency_ms": status.get("popPingLatencyMs"),
            "disablement_code": status.get("disablementCode"),
            "alerts": list(status.get("alerts", {}).keys()),
            "fraction_obstructed": obs.get("fractionObstructed"),
        }

    if "dishGetHistory" in data:
        history = data["dishGetHistory"]
        events = history.get("eventLog", {}).get("events", [])
        if not events:
            events = history.get("currentHistory", {}).get("events", [])
        return {
            "sample_counts": {
                "pop_ping_drop_rate": len(history.get("popPingDropRate", [])),
                "pop_ping_latency_ms": len(history.get("popPingLatencyMs", [])),
                "downlink_throughput_bps": len(history.get("downlinkThroughputBps", [])),
                "uplink_throughput_bps": len(history.get("uplinkThroughputBps", [])),
            },
            "event_count": len(events),
        }

    if "dishGetObstructionMap" in data:
        obs = data["dishGetObstructionMap"]
        return {
            "rows": obs.get("numRows"),
            "cols": obs.get("numCols"),
            "snr_cells": len(obs.get("snr", [])),
            "min_elevation_deg": obs.get("minElevationDeg"),
            "max_theta_deg": obs.get("maxThetaDeg"),
            "map_reference_frame": obs.get("mapReferenceFrame"),
        }

    if "wifiGetStatus" in data:
        status = data["wifiGetStatus"]
        info = status.get("deviceInfo", {})
        return {
            "hardware_version": info.get("hardwareVersion"),
            "software_version": info.get("softwareVersion"),
            "client_count": len(status.get("clients", [])),
            "ping_latency_ms": status.get("pingLatencyMs"),
            "dish_ping_latency_ms": status.get("dishPingLatencyMs"),
            "pop_ping_latency_ms": status.get("popPingLatencyMs"),
            "alerts": list(status.get("alerts", {}).keys()),
        }

    if "wifiGetClients" in data:
        clients = data["wifiGetClients"].get("clients", [])
        return {
            "client_count": len(clients),
            "interfaces": sorted({client.get("iface") for client in clients if client.get("iface")}),
            "has_client_index": data["wifiGetClients"].get("hasClientIndex"),
        }

    if "wifiGetConfig" in data:
        config = data["wifiGetConfig"].get("wifiConfig", {})
        networks = config.get("networks", [])
        bsses = [bss for network in networks for bss in network.get("basicServiceSets", [])]
        return {
            "setup_complete": config.get("setupComplete"),
            "network_count": len(networks),
            "bss_count": len(bsses),
            "bands": sorted({bss.get("band") for bss in bsses if bss.get("band")}),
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

    if "getDeviceInfo" in data:
        info = data["getDeviceInfo"].get("deviceInfo", {})
        return {
            "id": info.get("id"),
            "hardware_version": info.get("hardwareVersion"),
            "software_version": info.get("softwareVersion"),
            "country_code": info.get("countryCode"),
        }

    if "getConnections" in data:
        services = data["getConnections"].get("services", {})
        return {
            "service_count": len(services),
            "services": sorted(services.keys()),
        }

    if "getNetworkInterfaces" in data:
        interfaces = data["getNetworkInterfaces"].get("networkInterfaces", [])
        return {
            "interface_count": len(interfaces),
            "up_count": sum(1 for iface in interfaces if iface.get("up")),
            "names": [iface.get("name") for iface in interfaces],
        }

    if "getRadioStats" in data:
        stats = data["getRadioStats"].get("radioStats", [])
        return {
            "radio_stats_count": len(stats),
            "bands": [
                {
                    "band": radio.get("band"),
                    "rx_bytes": radio.get("rxStats", {}).get("bytes"),
                    "rx_frame_errors": radio.get("rxStats", {}).get("frameErrors"),
                    "tx_bytes": radio.get("txStats", {}).get("bytes"),
                    "thermal_temp2": radio.get("thermalStatus", {}).get("temp2"),
                    "thermal_duty_cycle": radio.get("thermalStatus", {}).get("dutyCycle"),
                    "antenna_rssi": {
                        key: value
                        for key, value in radio.get("antennaStatus", {}).items()
                        if key.startswith("rssi")
                    },
                }
                for radio in stats
            ],
        }

    if "getSpeedtestStatus" in data:
        status = data["getSpeedtestStatus"].get("status", {})
        return {
            "id": status.get("id"),
            "state": status.get("state"),
            "download_mbps": status.get("downloadMbps") or status.get("down", {}).get("mbps"),
            "upload_mbps": status.get("uploadMbps") or status.get("up", {}).get("mbps"),
        }

    if "time" in data:
        return {"unix_nano": data["time"].get("unixNano")}

    if "dishGetConfig" in data:
        config = data["dishGetConfig"].get("dishConfig", {})
        return {
            "keys": sorted(config.keys()),
            "apply_snow_melt_mode": config.get("applySnowMeltMode"),
            "apply_location_request_mode": config.get("applyLocationRequestMode"),
        }

    if "dishGetDiagnostics" in data:
        diag = data["dishGetDiagnostics"]
        return {
            "hardware_version": diag.get("hardwareVersion"),
            "software_version": diag.get("softwareVersion"),
            "stowed": diag.get("stowed"),
            "disablement_code": diag.get("disablementCode"),
            "alerts": list(diag.get("alerts", {}).keys()) if isinstance(diag.get("alerts"), dict) else [],
        }

    if "wifiGetDiagnostics" in data:
        diag = data["wifiGetDiagnostics"]
        return {
            "hardware_version": diag.get("hardwareVersion"),
            "software_version": diag.get("softwareVersion"),
            "network_count": len(diag.get("networks", [])),
        }

    if "wifiGetPersistentStats" in data:
        stats = data["wifiGetPersistentStats"].get("stats", {})
        return {"top_level_keys": sorted(stats.keys())}

    if "wifiGuestInfo" in data:
        info = data["wifiGuestInfo"]
        return {
            "is_guest": info.get("isGuest"),
            "is_online": info.get("isOnline"),
            "router_hardware_version": info.get("routerHardwareVersion"),
            "dish_hardware_version": info.get("dishHardwareVersion"),
        }

    if "wifiGetFirewall" in data:
        firewall = data["wifiGetFirewall"]
        return {
            "iptables_chars": len(firewall.get("iptables", "")),
            "iptables_6_chars": len(firewall.get("iptables6", "")),
            "ipset_chars": len(firewall.get("ipset", "")),
        }

    if "wifiBackhaulStats" in data:
        backhaul = data["wifiBackhaulStats"]
        return {
            "success": backhaul.get("success"),
            "bssid_present": bool(backhaul.get("bssid")),
            "iface": backhaul.get("iface"),
            "site_survey_count": len(backhaul.get("siteSurveyScan", [])),
        }

    if "transceiverGetStatus" in data:
        status = data["transceiverGetStatus"]
        return {
            "mod_state": status.get("modState"),
            "demod_state": status.get("demodState"),
            "tx_state": status.get("txState"),
            "rx_state": status.get("rxState"),
            "state": status.get("state"),
            "modem_asic_temp": status.get("modemAsicTemp"),
            "tx_if_temp": status.get("txIfTemp"),
        }

    if "transceiverGetTelemetry" in data:
        telem = data["transceiverGetTelemetry"]
        return {
            "antenna_pointing_mode": telem.get("antennaPointingMode"),
            "antenna_pitch": telem.get("antennaPitch"),
            "antenna_roll": telem.get("antennaRoll"),
            "snr_db": telem.get("snrDb"),
            "l1_snr_avg_db": telem.get("l1SnrAvgDb"),
            "lmac_satellite_id": telem.get("lmacSatelliteId"),
            "target_satellite_id": telem.get("targetSatelliteId"),
            "current_cell_id": telem.get("currentCellId"),
        }

    return {"response_keys": [k for k in data.keys() if k != "apiVersion"]}


def classify_error(error: str) -> str:
    if "PermissionDenied" in error:
        return "permission_denied"
    if "Unimplemented" in error:
        return "unimplemented"
    if "no known field named" in error:
        return "unknown_request_field"
    if "DeadlineExceeded" in error:
        return "deadline_exceeded"
    if "Unavailable" in error:
        return "unavailable"
    return "failed"


def write_matrix(path: Path) -> None:
    lines = [
        "# Local Starlink Candidate Matrix",
        "",
        "Safe read-only candidates probed by `scripts/probe_local_candidates.py`.",
        "",
        "| Request oneof | Target | Expected response | Why probe | Notes |",
        "|---|---|---|---|---|",
    ]
    for candidate in READ_ONLY_CANDIDATES:
        lines.append(
            "| `{}` | `{}` | `{}` | {} | {} |".format(
                candidate.request,
                candidate.targets,
                candidate.response_oneof or "",
                candidate.purpose,
                candidate.notes,
            )
        )

    lines.extend(
        [
            "",
            "Excluded from the default POC because they are mutating, invasive, or intentionally generate traffic.",
            "",
            "| Request oneof | Reason | Notes |",
            "|---|---|---|",
        ]
    )
    for candidate in EXCLUDED_CANDIDATES:
        lines.append(f"| `{candidate.request}` | {candidate.reason} | {candidate.notes} |")

    path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def main() -> int:
    parser = argparse.ArgumentParser(description="Probe local Starlink API candidates in parallel.")
    parser.add_argument("--dish-target", default=DEFAULT_DISH_TARGET)
    parser.add_argument("--router-target", default=DEFAULT_ROUTER_TARGET)
    parser.add_argument("--out", default=f"results/local-candidates-{now_slug()}")
    parser.add_argument("--timeout", type=int, default=6)
    parser.add_argument("--workers", type=int, default=8)
    parser.add_argument("--matrix-only", action="store_true", help="Only write candidate-matrix.md.")
    args = parser.parse_args()

    grpcurl = find_grpcurl()
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    matrix_path = out_dir / "candidate-matrix.md"
    write_matrix(matrix_path)

    report: dict[str, Any] = {
        "started_at": datetime.now(timezone.utc).isoformat(),
        "grpcurl": grpcurl,
        "service": SERVICE,
        "targets": {
            "dish": args.dish_target,
            "router": args.router_target,
        },
        "candidate_matrix": str(matrix_path),
        "read_only_candidates": [asdict(candidate) for candidate in READ_ONLY_CANDIDATES],
        "excluded_candidates": [asdict(candidate) for candidate in EXCLUDED_CANDIDATES],
        "reachability": {},
        "grpc": [],
    }

    if args.matrix_only:
        summary_path = out_dir / "summary.json"
        summary_path.write_text(json.dumps(report, indent=2, sort_keys=True), encoding="utf-8")
        print(f"Wrote {matrix_path}")
        print(f"Wrote {summary_path}")
        return 0

    targets = {"dish": args.dish_target, "router": args.router_target}
    for name, target in targets.items():
        host, port = split_host_port(target)
        report["reachability"][name] = socket_check(host, port, args.timeout)

    jobs = []
    for candidate in READ_ONLY_CANDIDATES:
        for target_name in target_names(candidate.targets):
            target = targets[target_name]
            output_path = out_dir / f"{target_name}_{candidate.request}.json"
            jobs.append((target_name, target, candidate, output_path))

    max_workers = max(1, min(args.workers, len(jobs)))
    with ThreadPoolExecutor(max_workers=max_workers) as executor:
        futures = [
            executor.submit(
                grpcurl_json,
                grpcurl,
                target_name,
                target,
                candidate,
                args.timeout,
                output_path,
            )
            for target_name, target, candidate, output_path in jobs
        ]
        for future in as_completed(futures):
            record = future.result()
            report["grpc"].append(record)
            status = "ok" if record["ok"] else "fail"
            print(f"{status:4} {record['target_name']:6} {record['request']}")

    report["grpc"].sort(key=lambda row: (row["target_name"], row["request"]))
    report["status_counts"] = dict(
        Counter("ok" if row["ok"] else classify_error(row.get("error", "")) for row in report["grpc"])
    )
    report["finished_at"] = datetime.now(timezone.utc).isoformat()
    summary_path = out_dir / "summary.json"
    summary_path.write_text(json.dumps(report, indent=2, sort_keys=True), encoding="utf-8")
    print(f"\nWrote {matrix_path}")
    print(f"Wrote {summary_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
