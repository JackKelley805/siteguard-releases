#!/usr/bin/env bash
set -Eeuo pipefail

SERVICE_NAME="${SERVICE_NAME:-siteguard-agent}"
APP_USER="${APP_USER:-siteguard-agent}"
APP_DIR="${APP_DIR:-}"
ZIP_NAME="${ZIP_NAME:-siteguard-agent-linux-x64.zip}"
DOWNLOAD_URL="${DOWNLOAD_URL:-https://github.com/JackKelley805/siteguard-releases/releases/latest/download/siteguard-agent-linux-x64.zip}"
EXECUTABLE="${EXECUTABLE:-SiteGuard.NetworkMonitor}"
DLL_NAME="${DLL_NAME:-SiteGuard.NetworkMonitor.dll}"

log() {
  echo "[$(date -u '+%Y-%m-%dT%H:%M:%SZ')] $*" >&2
}

require_installed_service() {
  if ! systemctl cat "$SERVICE_NAME.service" >/dev/null 2>&1; then
    echo "$SERVICE_NAME.service is not installed. Run install-agent.sh first." >&2
    exit 1
  fi
}

resolve_app_dir() {
  local resolved_dir
  if [ -n "$APP_DIR" ]; then
    return
  fi

  resolved_dir="$(systemctl show "$SERVICE_NAME.service" --property=WorkingDirectory --value 2>/dev/null || true)"
  APP_DIR="${resolved_dir:-/opt/siteguard-agent}"
}

download_and_extract() {
  local work_dir payload_dir entry_count first_entry
  work_dir="$(mktemp -d)"
  payload_dir="$work_dir/payload"
  mkdir -p "$payload_dir"

  log "Downloading $DOWNLOAD_URL"
  sudo curl -fL "$DOWNLOAD_URL" -o "$work_dir/$ZIP_NAME"
  sudo unzip -oq "$work_dir/$ZIP_NAME" -d "$payload_dir"

  entry_count="$(find "$payload_dir" -mindepth 1 -maxdepth 1 | wc -l | tr -d ' ')"
  first_entry="$(find "$payload_dir" -mindepth 1 -maxdepth 1 | head -n 1)"
  if [ "$entry_count" = "1" ] && [ -d "$first_entry" ]; then
    echo "$first_entry"
  else
    echo "$payload_dir"
  fi
}

backup_current_install() {
  sudo mkdir -p "$APP_DIR/backups"
  sudo tar \
    --exclude="./backups" \
    -czf "$APP_DIR/backups/siteguard-agent-backup-$(date +%Y%m%d-%H%M%S).tar.gz" \
    -C "$APP_DIR" .
}

sync_payload() {
  local payload_dir="$1"
  sudo rsync -a --delete \
    --exclude "backups" \
    --exclude "siteguard.config.json" \
    --exclude "siteguard.agent-state.json" \
    --exclude "siteguard.agent-runtime-settings.json" \
    --exclude "siteguard.discovered-devices.json" \
    --exclude "siteguard.snmp-metrics.json" \
    --exclude "siteguard.smokeping-queue.json" \
    "$payload_dir"/ "$APP_DIR"/
}

validate_payload() {
  if [ -f "$APP_DIR/$EXECUTABLE" ]; then
    sudo chmod +x "$APP_DIR/$EXECUTABLE"
    return
  fi

  if [ -f "$APP_DIR/$DLL_NAME" ]; then
    if ! command -v dotnet >/dev/null 2>&1; then
      echo "Release package is framework-dependent, but dotnet is not installed." >&2
      exit 1
    fi
    return
  fi

  echo "Release package does not contain $EXECUTABLE or $DLL_NAME." >&2
  exit 1
}

install_self_update_sudoers() {
  local sudoers_file="/etc/sudoers.d/siteguard-agent-self-update"
  local systemd_run_path

  if ! command -v systemd-run >/dev/null 2>&1; then
    log "systemd-run was not found. Agent self-update will require manual service restart support."
    return
  fi

  systemd_run_path="$(command -v systemd-run)"
  sudo tee "$sudoers_file" >/dev/null <<EOF
$APP_USER ALL=(root) NOPASSWD: $systemd_run_path *
EOF
  sudo chmod 0440 "$sudoers_file"
  sudo visudo -cf "$sudoers_file" >/dev/null
}

main() {
  require_installed_service
  resolve_app_dir
  log "Updating Site Guard Agent in $APP_DIR"

  sudo apt-get update
  sudo apt-get install -y ca-certificates curl unzip rsync sudo

  local payload_dir
  payload_dir="$(download_and_extract)"

  sudo systemctl stop "$SERVICE_NAME"
  backup_current_install
  sync_payload "$payload_dir"
  validate_payload
  sudo chown -R "$APP_USER:$APP_USER" "$APP_DIR"
  install_self_update_sudoers

  sudo systemctl start "$SERVICE_NAME"
  sudo systemctl status "$SERVICE_NAME" --no-pager
}

main "$@"
