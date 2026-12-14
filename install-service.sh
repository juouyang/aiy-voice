#!/usr/bin/env bash
set -euo pipefail

if (( EUID == 0 )); then
  echo "Run this installer as the normal AIY user, not as root." >&2
  exit 2
fi

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
service_template="$script_dir/systemd/aiy-button-daemon.service"
service_name="aiy-button-daemon.service"
temporary_unit="$(mktemp)"
trap 'rm -f "$temporary_unit"' EXIT
escaped_project_dir="${script_dir//&/\\&}"
escaped_project_dir="${escaped_project_dir//|/\\|}"

sed \
  -e "s|@AIY_USER@|$(id -un)|g" \
  -e "s|@AIY_GROUP@|$(id -gn)|g" \
  -e "s|@AIY_PROJECT_DIR@|$escaped_project_dir|g" \
  "$service_template" >"$temporary_unit"

sudo install -m 0644 "$temporary_unit" "/etc/systemd/system/$service_name"
sudo systemctl daemon-reload
sudo systemctl enable "$service_name"
sudo systemctl restart "$service_name"
sudo systemctl --no-pager --full status "$service_name"
