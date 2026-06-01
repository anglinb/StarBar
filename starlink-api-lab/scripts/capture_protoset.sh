#!/usr/bin/env bash
set -euo pipefail

TARGET="${1:-192.168.100.1:9200}"
OUT="${2:-results/$(echo "$TARGET" | tr ':/' '___').protoset}"

find_grpcurl() {
  if [[ -n "${GRPCURL:-}" && -x "${GRPCURL}" ]]; then
    printf '%s\n' "${GRPCURL}"
    return
  fi
  if command -v grpcurl >/dev/null 2>&1; then
    command -v grpcurl
    return
  fi
  local gopath
  gopath="$(go env GOPATH 2>/dev/null || true)"
  if [[ -n "${gopath}" && -x "${gopath}/bin/grpcurl" ]]; then
    printf '%s\n' "${gopath}/bin/grpcurl"
    return
  fi
  printf 'grpcurl not found. Install with: go install github.com/fullstorydev/grpcurl/cmd/grpcurl@latest\n' >&2
  return 1
}

GRPCURL_BIN="$(find_grpcurl)"
mkdir -p "$(dirname "${OUT}")"
"${GRPCURL_BIN}" -plaintext -protoset-out "${OUT}" "${TARGET}" describe SpaceX.API.Device.Device >/dev/null
printf 'Wrote %s\n' "${OUT}"

