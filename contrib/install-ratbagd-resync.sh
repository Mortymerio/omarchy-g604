#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SERVICE_SRC="${SCRIPT_DIR}/systemd/ratbagd-g604-resync.service"
UDEV_SRC="${SCRIPT_DIR}/udev/99-logitech-g604-ratbagd.rules"

INSTALL_CMD="install -m 644 '${SERVICE_SRC}' /etc/systemd/system/ratbagd-g604-resync.service && \
install -m 644 '${UDEV_SRC}' /etc/udev/rules.d/99-logitech-g604-ratbagd.rules && \
systemctl daemon-reload && \
udevadm control --reload-rules && \
systemctl restart ratbagd"

if [[ "${EUID}" -eq 0 ]]; then
  /bin/sh -c "${INSTALL_CMD}"
elif command -v pkexec >/dev/null 2>&1 && [[ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]]; then
  pkexec /bin/sh -c "${INSTALL_CMD}"
else
  sudo /bin/sh -c "${INSTALL_CMD}"
fi

echo "Installed Logitech G604 ratbagd auto-resync udev rule and systemd service."
if command -v ratbagctl >/dev/null 2>&1; then
  ratbagctl list || true
fi
