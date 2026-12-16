#!/usr/bin/env bash
set -euo pipefail

# Store Tailscale OAuth client credentials as Podman secrets for tsbridge.
# Create an OAuth client in the Tailscale Admin Console:
#   https://login.tailscale.com/admin/settings/oauth
# Required scope: Auth Keys (write)
# Required tag:   tag:homelab (must be defined in tailnet ACL tagOwners)

if [[ $EUID -eq 0 ]]; then
  echo "Error: run this script as your normal user (not sudo) so secrets are created in rootless Podman." >&2
  exit 1
fi

CLIENT_ID="${TS_OAUTH_CLIENT_ID:-}"
CLIENT_SECRET="${TS_OAUTH_CLIENT_SECRET:-}"

if [[ -z "$CLIENT_ID" ]]; then
  read -r -p "Tailscale OAuth Client ID: " CLIENT_ID
fi

if [[ -z "$CLIENT_SECRET" ]]; then
  read -r -s -p "Tailscale OAuth Client Secret: " CLIENT_SECRET
  echo
fi

if [[ -z "$CLIENT_ID" || -z "$CLIENT_SECRET" ]]; then
  echo "Error: both Client ID and Client Secret are required." >&2
  exit 1
fi

set_secret() {
  local name="$1"
  local value="$2"
  printf '%s' "$value" | podman secret create --replace "$name" - >/dev/null
  echo "Stored Podman secret: ${name}"
}

set_secret "tsbridge_oauth_client_id" "$CLIENT_ID"
set_secret "tsbridge_oauth_client_secret" "$CLIENT_SECRET"

echo "Done. Run './up' to deploy tsbridge."
