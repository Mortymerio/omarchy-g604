#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SERVICE_SRC="${SCRIPT_DIR}/systemd/ratbagd-g604-resync.service"
UDEV_SRC="${SCRIPT_DIR}/udev/99-logitech-g604-ratbagd.rules"

if [[ ! -f "${SERVICE_SRC}" || -L "${SERVICE_SRC}" ]]; then
  echo "Error: missing or invalid unit file: ${SERVICE_SRC}" >&2
  exit 1
fi
if [[ ! -f "${UDEV_SRC}" || -L "${UDEV_SRC}" ]]; then
  echo "Error: missing or invalid udev rule: ${UDEV_SRC}" >&2
  exit 1
fi

PRIV_CMD=()
if [[ "${EUID}" -ne 0 ]]; then
  if command -v pkexec >/dev/null 2>&1 && [[ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]]; then
    PRIV_CMD=(pkexec)
  else
    PRIV_CMD=(sudo)
  fi
fi

# Pass source paths as separate positional arguments ($1, $2) through the
# privilege boundary so checkout directory names are never parsed by a shell.
"${PRIV_CMD[@]}" /bin/sh -eu -c '
  service_src="$1"
  udev_src="$2"
  service_dir="/etc/systemd/system"
  udev_dir="/etc/udev/rules.d"
  service_dst="${service_dir}/ratbagd-g604-resync.service"
  udev_dst="${udev_dir}/99-logitech-g604-ratbagd.rules"

  check_dir() {
    dir="$1"
    if [ -L "$dir" ] || [ ! -d "$dir" ]; then
      echo "Refusing to install: $dir is not a real directory" >&2
      exit 1
    fi
    owner="$(/usr/bin/stat -c "%u:%g" "$dir")"
    if [ "$owner" != "0:0" ]; then
      echo "Refusing to install: $dir is owned by $owner, expected 0:0" >&2
      exit 1
    fi
  }

  check_dst() {
    dst="$1"
    if [ -L "$dst" ]; then
      echo "Refusing to replace symlink destination: $dst" >&2
      exit 1
    fi
    if [ -e "$dst" ]; then
      if [ ! -f "$dst" ]; then
        echo "Refusing to replace non-regular file: $dst" >&2
        exit 1
      fi
      owner="$(/usr/bin/stat -c "%u:%g" "$dst")"
      if [ "$owner" != "0:0" ]; then
        echo "Refusing to replace $dst: owned by $owner, expected 0:0" >&2
        exit 1
      fi
    fi
  }

  check_dir "$service_dir"
  check_dir "$udev_dir"
  check_dst "$service_dst"
  check_dst "$udev_dst"

  /usr/bin/install -o root -g root -m 0644 -- "$service_src" "$service_dst"
  /usr/bin/install -o root -g root -m 0644 -- "$udev_src" "$udev_dst"
  /usr/bin/systemctl daemon-reload
  /usr/bin/udevadm control --reload-rules
  /usr/bin/systemctl restart ratbagd
' _ "${SERVICE_SRC}" "${UDEV_SRC}"

echo "Installed Logitech G604 ratbagd auto-resync udev rule and systemd service."
if command -v ratbagctl >/dev/null 2>&1; then
  ratbagctl list || true
fi
