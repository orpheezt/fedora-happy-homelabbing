#!/usr/bin/env bash
set -euo pipefail

# Ad-hoc one-time host setup for local homelab hostnames and rootless port 80 binding.
# Idempotently configures:
#   1. /etc/sysctl.d/99-homelab-unprivileged-ports.conf (allows rootless Podman to bind port 80)
#   2. /etc/hosts entries for orphee.<service> hostnames

if [[ $EUID -ne 0 ]]; then
  echo "Error: run this script with sudo (e.g. sudo $0)" >&2
  exit 1
fi

SYSCTL_FILE="/etc/sysctl.d/99-homelab-unprivileged-ports.conf"
HOSTS_FILE="/etc/hosts"
BEGIN_MARKER="# BEGIN homelab hostnames"
END_MARKER="# END homelab hostnames"

HOSTNAMES=(
  "orphee.forgejo"
  "orphee.grafana"
  "orphee.prometheus"
  "orphee.alloy"
  "orphee.seaweedfs"
)

echo "Configuring unprivileged port 80 binding in ${SYSCTL_FILE}..."
printf 'net.ipv4.ip_unprivileged_port_start=80\n' > "$SYSCTL_FILE"
sysctl -q -p "$SYSCTL_FILE"

echo "Updating managed hostname block in ${HOSTS_FILE}..."
TMP_HOSTS="$(mktemp)"
trap 'rm -f "$TMP_HOSTS"' EXIT

awk -v begin="$BEGIN_MARKER" -v end="$END_MARKER" '
  $0 == begin { skip = 1; next }
  $0 == end   { skip = 0; next }
  !skip       { lines[++n] = $0 }
  END {
    while (n > 0 && lines[n] == "") n--
    for (i = 1; i <= n; i++) print lines[i]
  }
' "$HOSTS_FILE" > "$TMP_HOSTS"

{
  printf '\n%s\n' "$BEGIN_MARKER"
  printf '127.0.0.1 %s\n' "${HOSTNAMES[*]}"
  printf '::1 %s\n' "${HOSTNAMES[*]}"
  printf '%s\n' "$END_MARKER"
} >> "$TMP_HOSTS"

# Preserve permissions/ownership of /etc/hosts
cat "$TMP_HOSTS" > "$HOSTS_FILE"

echo "Hostnames ready:"
for host in "${HOSTNAMES[@]}"; do
  printf '  http://%s\n' "$host"
done
