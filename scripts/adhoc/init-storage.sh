#!/usr/bin/env bash
set -euo pipefail

# Ad-hoc one-time storage setup for homelab services on /dev/nvme1n1.
# Idempotently ensures 9 dedicated ext4 partitions (510 GiB total) and mounts them.

DISK="/dev/nvme1n1"
TARGET_USER="${SUDO_USER:-$USER}"

if [[ $EUID -ne 0 ]]; then
  echo "Error: run this script with sudo (e.g. sudo $0)" >&2
  exit 1
fi

if [[ ! -b "$DISK" ]]; then
  echo "Error: block device $DISK not found." >&2
  exit 1
fi

# Ensure GPT label if disk has no partition table yet
if ! parted -s "$DISK" print 2>/dev/null | grep -q 'Partition Table: gpt'; then
  if wipefs "$DISK" | grep -q .; then
    echo "Error: $DISK has non-GPT signatures. Inspect manually." >&2
    wipefs "$DISK" >&2
    exit 1
  fi
  echo "Creating GPT partition table on ${DISK}..."
  parted -s "$DISK" mklabel gpt
fi

# Format: "part_num:label:start:end:mount_point:data_subdir"
PARTITIONS=(
  "1:postgres-data:1MiB:80GiB:/mnt/postgres-data:pgdata"
  "2:forgejo-data:80GiB:180GiB:/mnt/forgejo-data:data"
  "3:prometheus-data:180GiB:220GiB:/mnt/prometheus-data:data"
  "4:loki-data:220GiB:260GiB:/mnt/loki-data:data"
  "5:tempo-data:260GiB:290GiB:/mnt/tempo-data:data"
  "6:alloy-data:290GiB:300GiB:/mnt/alloy-data:data"
  "7:grafana-data:300GiB:310GiB:/mnt/grafana-data:data"
  "8:seaweedfs-data:310GiB:410GiB:/mnt/seaweedfs-data:data"
  "9:nativelink-data:410GiB:510GiB:/mnt/nativelink-data:data"
)

for entry in "${PARTITIONS[@]}"; do
  IFS=':' read -r num label start end mount_point subdir <<< "$entry"
  part="${DISK}p${num}"

  if [[ ! -b "$part" ]]; then
    echo "Creating ${part} (${label}: ${start} -> ${end})..."
    parted -s "$DISK" mkpart "$label" ext4 "$start" "$end"
    partprobe "$DISK"
    udevadm settle
  fi

  if ! blkid -o value -s TYPE "$part" 2>/dev/null | grep -q '^ext4$'; then
    echo "Formatting ${part} as ext4 (label: ${label})..."
    mkfs.ext4 -L "$label" -m 1 "$part"
  fi

  uuid="$(blkid -s UUID -o value "$part")"
  mkdir -p "$mount_point"

  if ! grep -q "$uuid" /etc/fstab; then
    echo "Adding UUID=${uuid} (${mount_point}) to /etc/fstab..."
    printf 'UUID=%s %s ext4 defaults,noatime,nofail 0 2\n' "$uuid" "$mount_point" >> /etc/fstab
  fi

  if ! mountpoint -q "$mount_point"; then
    mount "$mount_point"
  fi

  mkdir -p "${mount_point}/${subdir}"
  chown "${TARGET_USER}:${TARGET_USER}" "$mount_point" "${mount_point}/${subdir}"
  chmod 0750 "$mount_point" "${mount_point}/${subdir}"
done

echo "All homelab partitions ready:"
lsblk -o NAME,SIZE,FSTYPE,LABEL,MOUNTPOINT "$DISK"
