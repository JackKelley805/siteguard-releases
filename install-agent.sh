#!/usr/bin/env bash
set -Eeuo pipefail

SERVICE_NAME="${SERVICE_NAME:-siteguard-agent}"
APP_USER="${APP_USER:-siteguard-agent}"
APP_DIR="${APP_DIR:-/opt/siteguard-agent}"
ZIP_NAME="${ZIP_NAME:-siteguard-agent-linux-x64.zip}"
DOWNLOAD_URL="${DOWNLOAD_URL:-https://github.com/JackKelley805/siteguard-releases/releases/latest/download/siteguard-agent-linux-x64.zip}"
EXECUTABLE="${EXECUTABLE:-SiteGuard.NetworkMonitor}"
DLL_NAME="${DLL_NAME:-SiteGuard.NetworkMonitor.dll}"

log() {
  echo "[$(date -u '+%Y-%m-%dT%H:%M:%SZ')] $*" >&2
}

require_root_helper() {
  if ! command -v sudo >/dev/null 2>&1; then
    echo "sudo is required. Install sudo or run this script as root." >&2
    exit 1
  fi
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

sync_payload() {
  local payload_dir="$1"
  sudo mkdir -p "$APP_DIR"
  sudo rsync -a --delete \
    --exclude "siteguard.config.json" \
    --exclude "siteguard.agent-state.json" \
    --exclude "siteguard.agent-runtime-settings.json" \
    --exclude "siteguard.discovered-devices.json" \
    --exclude "siteguard.snmp-metrics.json" \
    --exclude "siteguard.smokeping-queue.json" \
    "$payload_dir"/ "$APP_DIR"/

  copy_if_missing "$payload_dir" "siteguard.config.json"
}

copy_if_missing() {
  local payload_dir="$1"
  local file_name="$2"
  if [ ! -f "$APP_DIR/$file_name" ] && [ -f "$payload_dir/$file_name" ]; then
    sudo cp "$payload_dir/$file_name" "$APP_DIR/$file_name"
  fi
}

resolve_exec_start() {
  if [ -f "$APP_DIR/$EXECUTABLE" ]; then
    sudo chmod +x "$APP_DIR/$EXECUTABLE"
    echo "$APP_DIR/$EXECUTABLE"
    return
  fi

  if [ -f "$APP_DIR/$DLL_NAME" ]; then
    if ! command -v dotnet >/dev/null 2>&1; then
      echo "Release package is framework-dependent, but dotnet is not installed." >&2
      exit 1
    fi

    echo "$(command -v dotnet) $APP_DIR/$DLL_NAME"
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

write_service_unit() {
  local exec_start="$1"
  sudo tee "/etc/systemd/system/$SERVICE_NAME.service" >/dev/null <<EOF
[Unit]
Description=Site Guard Agent
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
WorkingDirectory=$APP_DIR
ExecStart=$exec_start
Restart=always
RestartSec=10
User=$APP_USER
Group=$APP_USER
Environment=DOTNET_ENVIRONMENT=Production

[Install]
WantedBy=multi-user.target
EOF
}

main() {
  require_root_helper
  log "Installing Site Guard Agent into $APP_DIR"

  sudo apt-get update
  sudo apt-get install -y ca-certificates curl unzip rsync sudo

  if ! id "$APP_USER" >/dev/null 2>&1; then
    sudo useradd --system --create-home --shell /usr/sbin/nologin "$APP_USER"
  fi

  local payload_dir exec_start
  payload_dir="$(download_and_extract)"
  sync_payload "$payload_dir"

  sudo chown -R "$APP_USER:$APP_USER" "$APP_DIR"
  exec_start="$(resolve_exec_start)"
  install_self_update_sudoers
  write_service_unit "$exec_start"

  sudo systemctl daemon-reload
  sudo systemctl enable "$SERVICE_NAME"
  sudo systemctl restart "$SERVICE_NAME"
  sudo systemctl status "$SERVICE_NAME" --no-pager
}

main "$@"
