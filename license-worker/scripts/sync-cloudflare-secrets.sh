#!/usr/bin/env bash
set -euo pipefail

DOPPLER_PROJECT="${DOPPLER_PROJECT:-starbar-license}"
DOPPLER_CONFIG="${DOPPLER_CONFIG:-prd}"

required_commands=(doppler jq pnpm)
for command_name in "${required_commands[@]}"; do
  if ! command -v "$command_name" >/dev/null 2>&1; then
    echo "Missing required command: $command_name" >&2
    exit 1
  fi
done

secrets_json="$(
  doppler secrets download \
    --project "$DOPPLER_PROJECT" \
    --config "$DOPPLER_CONFIG" \
    --format json \
    --no-file
)"

secret_names=(
  ADMIN_API_TOKEN
  API_DOCS_PASSWORD
  STRIPE_SECRET_KEY
  STRIPE_TEST_SECRET_KEY
  STRIPE_LIVE_SECRET_KEY
  STRIPE_WEBHOOK_SECRET
  STRIPE_TEST_WEBHOOK_SECRET
  STRIPE_LIVE_WEBHOOK_SECRET
  LICENSE_STATUS_SIGNING_PRIVATE_KEY
)

for secret_name in "${secret_names[@]}"; do
  if ! jq -e --arg name "$secret_name" 'has($name)' <<<"$secrets_json" >/dev/null; then
    echo "Skipping missing Doppler secret: $secret_name" >&2
    continue
  fi

  secret_value="$(jq -er --arg name "$secret_name" '.[$name]' <<<"$secrets_json")"

  wrangler_args=(secret put "$secret_name")
  if [[ -n "${CLOUDFLARE_ENV:-}" ]]; then
    wrangler_args+=(--env "$CLOUDFLARE_ENV")
  fi

  printf '%s' "$secret_value" | pnpm exec wrangler "${wrangler_args[@]}"
done
