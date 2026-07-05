#!/usr/bin/env bash
set -euo pipefail

# ipad-weylus.sh
# One-file setup and launcher for using an iPad as a left-side second monitor
# on Ubuntu/Xorg through Weylus Community Edition.
#
# First run:
#   bash ipad-weylus.sh
#
# Useful commands:
#   bash ipad-weylus.sh setup       Install/configure Flatpak, Weylus, uinput, VirtualHeads
#   bash ipad-weylus.sh start       Enable VIRTUAL1, start Weylus in the background, print iPad URLs
#   bash ipad-weylus.sh serve       Start foreground session; Ctrl+C cleans up and returns to normal
#   bash ipad-weylus.sh on          Enable VIRTUAL1 on the left of the laptop display
#   bash ipad-weylus.sh off         Disable VIRTUAL1
#   bash ipad-weylus.sh stop        Disable VIRTUAL1 and close Weylus
#   bash ipad-weylus.sh status      Show session, display, port, URL, and log status
#   bash ipad-weylus.sh nettest     Start a plain test page to verify iPad can reach Ubuntu
#   bash ipad-weylus.sh undo        Remove Weylus uinput and VirtualHeads config
#
# Defaults match this machine's previous setup. Override if needed:
#   LAPTOP_OUTPUT=eDP-1 VIRTUAL_OUTPUT=VIRTUAL1 bash ipad-weylus.sh start

VERSION="0.1.0"
APP_ID="${APP_ID:-io.github.electronstudio.WeylusCommunityEdition}"
LAPTOP_OUTPUT="${LAPTOP_OUTPUT:-eDP1}"
VIRTUAL_OUTPUT="${VIRTUAL_OUTPUT:-VIRTUAL1}"
MODE_NAME="${MODE_NAME:-1368x1024_60.00}"
MODE_ARGS="${MODE_ARGS:-115.50 1368 1448 1592 1816 1024 1027 1037 1063 -hsync +vsync}"
VIRTUAL_WIDTH="${VIRTUAL_WIDTH:-1368}"
VIRTUAL_HEIGHT="${VIRTUAL_HEIGHT:-1024}"
WEYLUS_PORT="${WEYLUS_PORT:-1701}"
WEYLUS_ACCESS_CODE="${WEYLUS_ACCESS_CODE:-ipad}"
NETTEST_PORT="${NETTEST_PORT:-8765}"
LOG_DIR="${XDG_CACHE_HOME:-$HOME/.cache}"
LOG_FILE="$LOG_DIR/ipad-weylus.log"
CUSTOM_LIB_JS="$LOG_DIR/ipad-weylus-lib.js"
CUSTOM_INDEX_HTML="$LOG_DIR/ipad-weylus-index.html"
XORG_CONF_DIR="/etc/X11/xorg.conf.d"
VIRTUALHEADS_CONF="${XORG_CONF_DIR}/20-intel-virtualheads.conf"
UINPUT_RULE="/etc/udev/rules.d/60-weylus.rules"

say() {
  printf "\n\033[1;32m%s\033[0m\n" "$*"
}

warn() {
  printf "\n\033[1;33m%s\033[0m\n" "$*"
}

err() {
  printf "\n\033[1;31m%s\033[0m\n" "$*" >&2
}

die() {
  err "ERROR: $*"
  exit 1
}

have_cmd() {
  command -v "$1" >/dev/null 2>&1
}

confirm() {
  local prompt="${1:-Continue?}"
  local default="${ASSUME_YES:-0}"

  if [[ "$default" == "1" ]]; then
    return 0
  fi

  read -r -p "$prompt [y/N]: " ans
  [[ "${ans,,}" == "y" || "${ans,,}" == "yes" ]]
}

need_sudo() {
  if ! sudo -v; then
    die "sudo is required for setup."
  fi
}

wifi_ip() {
  ip -4 route get 1.1.1.1 2>/dev/null | awk '{for (i=1; i<=NF; i++) if ($i == "src") {print $(i+1); exit}}'
}

wifi_device() {
  ip -4 route get 1.1.1.1 2>/dev/null | awk '{for (i=1; i<=NF; i++) if ($i == "dev") {print $(i+1); exit}}'
}

wifi_connection() {
  local dev
  dev="$(wifi_device || true)"
  if [[ -n "${dev:-}" ]] && have_cmd nmcli; then
    nmcli -t -f GENERAL.CONNECTION device show "$dev" 2>/dev/null | sed 's/^GENERAL.CONNECTION://'
  fi
}

tailscale_ip() {
  if have_cmd tailscale; then
    tailscale ip -4 2>/dev/null | head -n1 || true
  fi
}

print_urls() {
  local wip tip
  wip="$(wifi_ip || true)"
  tip="$(tailscale_ip || true)"

  say "Open this on the iPad"
  if [[ -n "${wip:-}" ]]; then
    echo "  Wi-Fi/LAN:  http://${wip}:${WEYLUS_PORT}/?access_code=${WEYLUS_ACCESS_CODE}"
    echo "  If it asks for Access code, enter: ${WEYLUS_ACCESS_CODE}"
  else
    echo "  Wi-Fi/LAN:  could not detect an IP"
  fi

  if [[ -n "${tip:-}" ]]; then
    echo "  Tailscale:  http://${tip}:${WEYLUS_PORT}/?access_code=${WEYLUS_ACCESS_CODE}"
  else
    echo "  Tailscale:  not detected"
  fi

  cat <<EOF

Use http, not https.
Do not use Docker bridge IPs like 172.17.x.x or 172.18.x.x.
For a cleaner iPad view, open the URL in Safari, Share, then Add to Home Screen.
EOF
}

print_project_info() {
  cat <<EOF
ipad-weylus.sh ${VERSION}

Turns an iPad browser into a left-side second monitor for Ubuntu/Xorg by:
  - enabling an Xorg VirtualHeads output such as ${VIRTUAL_OUTPUT}
  - launching Weylus Community Edition
  - serving a small cache-busting Weylus client patch that auto-selects Monitor: ${VIRTUAL_OUTPUT}

License suggestion for publishing: MIT.
EOF
}

weylus_url_for_ip() {
  printf 'http://%s:%s/?access_code=%s\n' "$1" "$WEYLUS_PORT" "$WEYLUS_ACCESS_CODE"
}

stabilize_wifi_best_effort() {
  local dev conn
  dev="$(wifi_device || true)"
  conn="$(wifi_connection || true)"

  if [[ -n "${conn:-}" ]] && have_cmd nmcli; then
    nmcli connection modify "$conn" 802-11-wireless.powersave 2 >/dev/null 2>&1 || true
  fi

  if [[ -n "${dev:-}" ]] && have_cmd iw && sudo -n true 2>/dev/null; then
    sudo iw dev "$dev" set power_save off >/dev/null 2>&1 || true
  fi
}

wait_for_weylus() {
  local wip http_code
  wip="$(wifi_ip || true)"

  say "Checking Weylus health..."
  for _ in $(seq 1 30); do
    http_code="$(curl -sS --max-time 1 -o /dev/null -w '%{http_code}' "http://127.0.0.1:${WEYLUS_PORT}/?access_code=${WEYLUS_ACCESS_CODE}" 2>/dev/null || true)"
    if [[ "$http_code" == "200" ]]; then
      if [[ -n "${wip:-}" ]]; then
        http_code="$(curl -sS --max-time 1 -o /dev/null -w '%{http_code}' "$(weylus_url_for_ip "$wip")" 2>/dev/null || true)"
        [[ "$http_code" == "200" ]] && return 0
      else
        return 0
      fi
    fi
    sleep 0.5
  done

  err "Weylus did not pass the local health check."
  echo "Log file: $LOG_FILE"
  tail -80 "$LOG_FILE" 2>/dev/null || true
  exit 1
}

write_custom_lib_js() {
  mkdir -p "$LOG_DIR"
  flatpak run --command=weylus "$APP_ID" --print-lib-js >"$CUSTOM_LIB_JS"
  flatpak run --command=weylus "$APP_ID" --print-index-html >"$CUSTOM_INDEX_HTML"
  sed -i "s#lib.js#lib.js?v=$(date +%s)#g" "$CUSTOM_INDEX_HTML"

  cat >>"$CUSTOM_LIB_JS" <<EOF

// Added by ipad-weylus.sh: make the iPad flow tolerant of an empty/flaky Capture dropdown.
(() => {
  const targetName = "Monitor: ${VIRTUAL_OUTPUT}";
  const fallbackId = 2;

  function forceVirtualCapture() {
    try {
      if (typeof settings === "undefined" || !settings || !settings.capturable_select) return;
      const select = settings.capturable_select;
      let targetOption = Array.from(select.options).find((opt) => opt.textContent === targetName);

      if (!targetOption && select.options.length === 0) {
        targetOption = document.createElement("option");
        targetOption.value = String(fallbackId);
        targetOption.textContent = targetName;
        select.appendChild(targetOption);
      }

      if (targetOption && select.value !== targetOption.value) {
        select.value = targetOption.value;
        settings.send_server_config();
      }
    } catch (_) {}
  }

  const originalOnCapturableList = Settings.prototype.onCapturableList;
  Settings.prototype.onCapturableList = function(windowNames) {
    originalOnCapturableList.call(this, windowNames);
    forceVirtualCapture();
  };

  setInterval(() => {
    try {
      if (typeof settings === "undefined" || !settings || !settings.webSocket) return;
      if (settings.webSocket.readyState === WebSocket.OPEN) {
        settings.webSocket.send('"GetCapturableList"');
        forceVirtualCapture();
      }
    } catch (_) {}
  }, 1000);
})();
EOF
}

flatpak_has_weylus() {
  have_cmd flatpak && flatpak info "$APP_ID" >/dev/null 2>&1
}

xorg_configured() {
  [[ -f "$VIRTUALHEADS_CONF" ]] && grep -q 'Option "VirtualHeads"' "$VIRTUALHEADS_CONF"
}

uinput_configured() {
  [[ -f "$UINPUT_RULE" ]] && id -nG "$USER" | grep -qw uinput
}

virtual_output_exists() {
  have_cmd xrandr && xrandr | grep -q "^${VIRTUAL_OUTPUT} "
}

check_x11() {
  local sess="${XDG_SESSION_TYPE:-unknown}"
  if [[ "$sess" != "x11" ]]; then
    warn "Current session is '$sess', not x11."
    warn "For VIRTUAL1, log out and choose 'Ubuntu on Xorg' at the login screen."
  fi
}

install_packages() {
  say "Installing system packages..."
  need_sudo
  sudo apt update
  sudo apt install -y flatpak gnome-software-plugin-flatpak xserver-xorg-video-intel
}

install_weylus() {
  say "Installing Weylus Community Edition through Flatpak..."
  flatpak remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo
  flatpak update --appstream -y || true
  flatpak install -y flathub "$APP_ID"
}

configure_uinput() {
  say "Configuring uinput permissions for touch and Apple Pencil..."
  need_sudo
  sudo groupadd -r uinput 2>/dev/null || true
  sudo usermod -aG uinput "$USER"
  echo 'KERNEL=="uinput", MODE="0660", GROUP="uinput", OPTIONS+="static_node=uinput"' | sudo tee "$UINPUT_RULE" >/dev/null
  sudo modprobe uinput || true
  sudo udevadm control --reload || true
  sudo udevadm trigger || true
}

configure_virtualheads() {
  say "Configuring Xorg VirtualHeads for VIRTUAL1/VIRTUAL2..."
  need_sudo
  sudo mkdir -p "$XORG_CONF_DIR"
  sudo tee "$VIRTUALHEADS_CONF" >/dev/null <<'EOF'
Section "Device"
    Identifier "Intel Graphics"
    Driver "intel"
    Option "VirtualHeads" "2"
EndSection
EOF
}

open_firewall_if_needed() {
  if have_cmd ufw && sudo -n ufw status 2>/dev/null | grep -qi '^Status: active'; then
    say "Opening Weylus ports in UFW..."
    sudo ufw allow "${WEYLUS_PORT}/tcp"
    sudo ufw allow 9001/tcp
  fi
}

setup_all() {
  say "iPad + Weylus setup"
  warn "This may install packages, write Xorg config, and change uinput permissions."

  if ! confirm "Proceed with setup?"; then
    echo "Cancelled."
    exit 0
  fi

  install_packages
  install_weylus
  configure_uinput
  configure_virtualheads
  open_firewall_if_needed

  say "Setup complete."
  cat <<EOF

Important next step:
  Reboot, or log out and back in:
    sudo reboot

At the login screen, choose 'Ubuntu on Xorg' if the gear menu is shown.

After logging in, run:
  bash $0 start

Expected checks after reboot:
  echo \$XDG_SESSION_TYPE        -> x11
  xrandr | grep VIRTUAL          -> VIRTUAL1 and VIRTUAL2 appear
EOF
}

ensure_ready_or_setup() {
  local changed=0

  if ! have_cmd flatpak || ! have_cmd xrandr; then
    warn "Missing required packages."
    install_packages
    changed=1
  fi

  if ! flatpak_has_weylus; then
    install_weylus
    changed=1
  fi

  if ! uinput_configured; then
    configure_uinput
    changed=1
  fi

  if ! xorg_configured; then
    configure_virtualheads
    changed=1
  fi

  open_firewall_if_needed || true

  if [[ "$changed" == "1" ]]; then
    warn "Setup changed system/session config. Reboot or log out and back in before using VIRTUAL1."
    echo "Then run: bash $0 start"
    exit 0
  fi
}

disable_virtual() {
  if have_cmd xrandr; then
    say "Turning off ${VIRTUAL_OUTPUT}..."
    xrandr --output "$VIRTUAL_OUTPUT" --off 2>/dev/null || true
  fi
}

enable_virtual() {
  local mode_args
  read -r -a mode_args <<<"$MODE_ARGS"

  check_x11

  if ! virtual_output_exists; then
    err "${VIRTUAL_OUTPUT} does not exist yet."
    cat <<EOF

Run:
  bash $0 setup
  sudo reboot

Then log in with Ubuntu on Xorg and run:
  bash $0 start

Current outputs:
EOF
    xrandr | grep -E " connected| disconnected|VIRTUAL" || true
    exit 1
  fi

  if ! xrandr | grep -q "^${LAPTOP_OUTPUT} connected"; then
    err "Laptop output '${LAPTOP_OUTPUT}' was not found as connected."
    echo
    echo "Available outputs:"
    xrandr | grep -E " connected| disconnected|VIRTUAL" || true
    cat <<EOF

Run again with the correct laptop output, for example:
  LAPTOP_OUTPUT=eDP-1 bash $0 start
EOF
    exit 1
  fi

  say "Enabling ${VIRTUAL_OUTPUT} on the LEFT of ${LAPTOP_OUTPUT}..."
  xrandr --newmode "$MODE_NAME" "${mode_args[@]}" 2>/dev/null || true
  xrandr --addmode "$VIRTUAL_OUTPUT" "$MODE_NAME" 2>/dev/null || true
  xrandr --output "$VIRTUAL_OUTPUT" --mode "$MODE_NAME" --left-of "$LAPTOP_OUTPUT"

  say "Monitor layout"
  xrandr --listmonitors || true

  cat <<EOF

On the iPad Weylus page:
  Capture: choose Monitor: ${VIRTUAL_OUTPUT}

If manual region is needed:
  x = 0
  y = 0
  width = ${VIRTUAL_WIDTH}
  height = ${VIRTUAL_HEIGHT}

Now drag windows through the LEFT edge of the laptop screen.
EOF
}

kill_weylus() {
  say "Closing old Weylus processes..."
  flatpak kill "$APP_ID" 2>/dev/null || true
  pkill -x weylus 2>/dev/null || true
  pkill -f "$APP_ID" 2>/dev/null || true
}

cleanup_session() {
  echo
  say "Cleaning up session..."
  disable_virtual
  kill_weylus
  say "Back to the original display layout."
}

launch_weylus() {
  mkdir -p "$LOG_DIR"
  : >"$LOG_FILE"
  write_custom_lib_js

  say "Starting Weylus server in the background..."
  setsid -f flatpak run \
    --filesystem="${LOG_DIR}:ro" \
    --command=weylus "$APP_ID" \
    --bind-address 0.0.0.0 \
    --web-port "$WEYLUS_PORT" \
    --access-code "$WEYLUS_ACCESS_CODE" \
    --custom-index-html "$CUSTOM_INDEX_HTML" \
    --custom-lib-js "$CUSTOM_LIB_JS" \
    --auto-start \
    >"$LOG_FILE" 2>&1 &
  wait_for_weylus

  cat <<EOF

Log file:
  $LOG_FILE
EOF
}

recover() {
  ensure_ready_or_setup
  stabilize_wifi_best_effort
  disable_virtual
  kill_weylus
  enable_virtual
  launch_weylus
  print_urls
}

start_flow() {
  ensure_ready_or_setup
  check_x11
  recover

  cat <<EOF

On the iPad:
  1. Open the URL above.
  2. In Capture, choose Monitor: ${VIRTUAL_OUTPUT}.
  3. If Capture is still empty, reload the iPad page once.
EOF
}

serve_flow() {
  trap cleanup_session INT TERM

  start_flow

  cat <<EOF

Foreground session is active.
Keep this terminal open while using the iPad.
Press Ctrl+C here to stop Weylus, turn off ${VIRTUAL_OUTPUT}, and return to the laptop-only layout.
EOF

  while true; do
    sleep 3600 &
    wait $!
  done
}

stop_all() {
  disable_virtual
  kill_weylus
  say "Stopped."
}

status() {
  local dev conn wip local_code lan_code

  say "Session"
  echo "  XDG_SESSION_TYPE=${XDG_SESSION_TYPE:-unknown}"
  echo "  USER=$USER"

  say "Setup"
  if flatpak_has_weylus; then
    echo "  Weylus Flatpak: installed"
  else
    echo "  Weylus Flatpak: missing"
  fi
  echo "  VirtualHeads config: $([[ -f "$VIRTUALHEADS_CONF" ]] && echo present || echo missing)"
  echo "  uinput rule: $([[ -f "$UINPUT_RULE" ]] && echo present || echo missing)"
  echo "  user groups: $(id -nG "$USER")"

  say "Displays"
  if have_cmd xrandr; then
    xrandr | grep -E " connected| disconnected|VIRTUAL" || true
    echo
    xrandr --listmonitors || true
  else
    echo "  xrandr is not installed."
  fi

  say "Weylus ports"
  ss -ltnp 2>/dev/null | grep -E ":${WEYLUS_PORT}|:9001|weylus" || echo "  No Weylus ports detected."

  say "Network"
  dev="$(wifi_device || true)"
  conn="$(wifi_connection || true)"
  wip="$(wifi_ip || true)"
  echo "  Wi-Fi device: ${dev:-not detected}"
  echo "  Wi-Fi connection: ${conn:-not detected}"
  echo "  Wi-Fi IP: ${wip:-not detected}"
  if [[ -n "${wip:-}" ]]; then
    local_code="$(curl -sS --max-time 2 -o /dev/null -w '%{http_code}' "http://127.0.0.1:${WEYLUS_PORT}/?access_code=${WEYLUS_ACCESS_CODE}" 2>/dev/null || true)"
    lan_code="$(curl -sS --max-time 2 -o /dev/null -w '%{http_code}' "$(weylus_url_for_ip "$wip")" 2>/dev/null || true)"
    echo "  Weylus local HTTP: ${local_code:-failed}"
    echo "  Weylus LAN HTTP: ${lan_code:-failed}"
  fi

  print_urls

  say "Last Weylus log lines"
  if [[ -f "$LOG_FILE" ]]; then
    tail -40 "$LOG_FILE"
  else
    echo "  No log file yet: $LOG_FILE"
  fi
}

nettest() {
  local wip
  wip="$(wifi_ip || true)"
  [[ -n "${wip:-}" ]] || die "Could not detect Wi-Fi/LAN IP."

  say "Plain network test"
  cat <<EOF
Open this on the iPad:
  http://${wip}:${NETTEST_PORT}

If this plain test page does not open, the router/iPad Wi-Fi is blocking local device access.
Press Ctrl+C here to stop the test server.
EOF

  cd "$LOG_DIR"
  python3 -m http.server "$NETTEST_PORT" --bind 0.0.0.0
}

undo_all() {
  warn "This removes the VirtualHeads Xorg config and Weylus uinput rule."
  if ! confirm "Proceed with undo?"; then
    echo "Cancelled."
    exit 0
  fi

  disable_virtual
  need_sudo
  sudo rm -f "$VIRTUALHEADS_CONF" "$UINPUT_RULE"
  sudo udevadm control --reload || true
  sudo udevadm trigger || true

  say "Undo complete."
  echo "Reboot for display changes to fully apply: sudo reboot"
}

usage() {
  cat <<EOF
Usage:
  bash $0                 Same as start
  bash $0 setup           Install/configure everything needed
  bash $0 start           Full daily flow: enable ${VIRTUAL_OUTPUT}, start Weylus, print iPad URL
  bash $0 serve           Foreground session; Ctrl+C stops Weylus and disables ${VIRTUAL_OUTPUT}
  bash $0 recover         Turn off ${VIRTUAL_OUTPUT}, relaunch Weylus, print iPad URL
  bash $0 on              Enable ${VIRTUAL_OUTPUT} on the left of ${LAPTOP_OUTPUT}
  bash $0 off             Disable ${VIRTUAL_OUTPUT}
  bash $0 stop            Disable ${VIRTUAL_OUTPUT} and close Weylus
  bash $0 status          Show setup, displays, ports, URLs, logs
  bash $0 nettest         Test whether iPad can reach Ubuntu over Wi-Fi
  bash $0 about           Show project info
  bash $0 undo            Remove VirtualHeads/uinput config

Non-interactive setup:
  ASSUME_YES=1 bash $0 setup

Common overrides:
  LAPTOP_OUTPUT=eDP-1 VIRTUAL_OUTPUT=VIRTUAL1 WEYLUS_PORT=1701 bash $0 serve
EOF
}

cmd="${1:-start}"

case "$cmd" in
  setup)
    setup_all
    ;;
  start)
    start_flow
    ;;
  serve)
    serve_flow
    ;;
  recover)
    recover
    ;;
  on)
    enable_virtual
    ;;
  off)
    disable_virtual
    ;;
  stop)
    stop_all
    ;;
  status)
    status
    ;;
  nettest)
    nettest
    ;;
  about|version|--version)
    print_project_info
    ;;
  undo)
    undo_all
    ;;
  help|-h|--help)
    usage
    ;;
  *)
    err "Unknown command: $cmd"
    usage
    exit 1
    ;;
esac
