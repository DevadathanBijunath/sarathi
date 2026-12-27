#!/bin/bash
# Laptop part of the SARATHI app.
# See and control its screen, wake it (home network only), sleep, restart or shut it down.
#
# Usage: sarathi-laptop.sh <menu|screen|wake|sleep|restart|shutdown>

export PATH="/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:$PATH"

CONF_DIR="$HOME/.config/sarathi"
CONFIG="$CONF_DIR/config"
SELF="$HOME/.local/share/sarathi/sarathi-laptop.sh"

# Defaults. Change them in ~/.config/sarathi/config.
LAPTOP_NAME="Laptop"
LAPTOP_MATCH=""              # part of its Tailscale name (case-insensitive)
LAPTOP_OS=""                 # windows or linux; empty = take it from Tailscale
LAPTOP_SSH_USER=""           # user name on the laptop for sleep/restart/shut down
LAPTOP_SSH_HOST=""           # entry in ~/.ssh/config to use instead of user@IP
LAPTOP_SCREEN="auto"         # auto, rdp, vnc or rustdesk
LAPTOP_VNC_PORT="5900"
LAPTOP_MAC_ADDRESS=""        # e.g. AA:BB:CC:DD:EE:FF, needed for Wake
LAPTOP_WAKE_BROADCAST="192.168.1.255"
# shellcheck source=/dev/null
[ -f "$CONFIG" ] && . "$CONFIG"
# shellcheck source=/dev/null
. "$HOME/.local/share/sarathi/sarathi-ui.sh" 2>/dev/null || . "$(dirname "$0")/sarathi-ui.sh"
case "$LAPTOP_VNC_PORT" in (*[!0-9]*|'') LAPTOP_VNC_PORT=5900 ;; esac

notify() {
  /usr/bin/osascript - "$1" "$2" <<'OSA' >/dev/null 2>&1
on run argv
  display notification (item 2 of argv) with title (item 1 of argv)
end run
OSA
}

confirm() {  # question -> exit 0 if the user clicks the action button
  /usr/bin/osascript - "$1" "$2" <<'OSA' >/dev/null 2>&1
on run argv
  display dialog (item 1 of argv) buttons {"Cancel", (item 2 of argv)} default button "Cancel" with icon caution
end run
OSA
}

find_tailscale() {
  if command -v tailscale >/dev/null 2>&1; then command -v tailscale
  elif [ -x /Applications/Tailscale.app/Contents/MacOS/Tailscale ]; then
    echo /Applications/Tailscale.app/Contents/MacOS/Tailscale
  fi
}

# Sets IP, OS and ONLINE from Tailscale. Returns 1 if the laptop isn't found.
lookup() {
  local ts info
  [ -z "$LAPTOP_MATCH" ] && return 1
  ts=$(find_tailscale); [ -z "$ts" ] && return 1
  command -v jq >/dev/null 2>&1 || return 1
  info=$("$ts" status --json 2>/dev/null | jq -r --arg m "$LAPTOP_MATCH" '
    [(.Peer // {}) | to_entries[] | .value
      | select(((.HostName // "") + " " + (.DNSName // "")) | test($m; "i"))][0]
    | if . == null then empty else
      "\(((.TailscaleIPs // []) | map(select(test("^[0-9.]+$"))) | .[0]) // "")\t\(.OS // "")\t\(.Online // false)" end')
  [ -z "$info" ] && return 1
  IFS=$'\t' read -r IP TS_OS ONLINE <<< "$info"
  OS=$(printf '%s' "${LAPTOP_OS:-$TS_OS}" | tr '[:upper:]' '[:lower:]')
  printf '%s' "$IP" | grep -Eq '^100\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$' || return 1
  return 0
}

screen_method() {
  local m="$LAPTOP_SCREEN"
  if [ "$m" = "auto" ] || [ -z "$m" ]; then
    if [ "$OS" = "windows" ]; then m="rdp"; else m="vnc"; fi
  fi
  echo "$m"
}

remote() {  # run a fixed power command on the laptop over SSH (key login only, no password prompts)
  local what="$1" win="$2" lin="$3" cmd out rc
  if [ "$OS" = "windows" ]; then cmd="$win"; else cmd="$lin"; fi
  out=$(ssh -o BatchMode=yes -o ConnectTimeout=6 "${LAPTOP_SSH_HOST:-${LAPTOP_SSH_USER:+$LAPTOP_SSH_USER@}$IP}" "$cmd" 2>&1)
  rc=$?
  if [ $rc -eq 0 ] || { [ $rc -eq 255 ] && ! printf '%s' "$out" | grep -qiE 'permission denied|connection refused|timed out|could not resolve'; }; then
    notify "$LAPTOP_NAME" "$what"
  elif printf '%s' "$out" | grep -qi 'permission denied'; then
    notify "$LAPTOP_NAME" "SSH login was refused. Set up an SSH key for the laptop (see README)."
  else
    notify "$LAPTOP_NAME" "Couldn't do it: $(printf '%s' "$out" | tail -n 1)"
  fi
}

case "$1" in
  menu)
    ui_header "$(printf '%s' "$LAPTOP_NAME" | tr '[:lower:]' '[:upper:]')"
    S=$(ui_q "$SELF")
    act() { printf 'bash=%s param1=%s terminal=false' "$S" "$1"; }
    if ! lookup; then
      ui_note 0 "Not found on Tailscale" "laptopcomputer"
      ui_note 1 "Set LAPTOP_MATCH in ~/.config/sarathi/config"
      exit 0
    fi
    method=$(screen_method)
    label="Remote Desktop"; [ "$method" = "vnc" ] && label="Screen Sharing"; [ "$method" = "rustdesk" ] && label="RustDesk"
    os_name="Windows"; [ "$OS" = "linux" ] && os_name="Linux"; [ -z "$OS" ] && os_name="Unknown OS"
    if [ "$ONLINE" = "true" ]; then
      ui_note 0 "Online · $os_name · $IP" "laptopcomputer"
      ui_item 0 "Open $label" "display" "$(act screen)"
    else
      ui_note 0 "Asleep or Off · $os_name" "laptopcomputer"
    fi
    ui_item 0 "Power" "power"
    if [ -n "$LAPTOP_MAC_ADDRESS" ]; then
      ui_item 1 "Wake" "sun.max" "$(act wake)"
      ui_note 1 "Works on your home network only"
    else
      ui_note 1 "Wake: add the MAC address in the config" "sun.max"
    fi
    if [ "$ONLINE" = "true" ]; then
      ui_sep 1
      ui_item 1 "Sleep" "moon.zzz" "$(act sleep)"
      ui_item 1 "Restart…" "arrow.counterclockwise" "$(act restart)"
      ui_item 1 "Shut Down…" "power" "$(act shutdown)"
    fi
    ;;

  screen)
    lookup || { notify "$LAPTOP_NAME" "Laptop not found on Tailscale"; exit 1; }
    case "$(screen_method)" in
      rdp)
        /usr/bin/open "rdp://full%20address=s:$IP" 2>/dev/null || {
          printf '%s' "$IP" | pbcopy
          notify "$LAPTOP_NAME" "Install Windows App from the App Store. $IP is copied, paste it there."
        } ;;
      vnc)
        /usr/bin/open "vnc://$IP:$LAPTOP_VNC_PORT" ;;
      rustdesk)
        printf '%s' "$IP" | pbcopy
        if /usr/bin/open -a RustDesk --args --connect "$IP" 2>/dev/null; then
          notify "$LAPTOP_NAME" "Opening RustDesk. If it doesn't connect, paste $IP (copied) into it."
        else
          notify "$LAPTOP_NAME" "Install RustDesk on the Mac. $IP is copied."
        fi ;;
      *) notify "$LAPTOP_NAME" "Unknown LAPTOP_SCREEN setting" ;;
    esac
    ;;

  wake)
    mac=$(printf '%s' "$LAPTOP_MAC_ADDRESS" | tr -d ':-' | tr '[:upper:]' '[:lower:]')
    printf '%s' "$mac" | grep -Eq '^[0-9a-f]{12}$' || { notify "$LAPTOP_NAME" "LAPTOP_MAC_ADDRESS doesn't look right"; exit 1; }
    printf '%s' "$LAPTOP_WAKE_BROADCAST" | grep -Eq '^[0-9]{1,3}(\.[0-9]{1,3}){3}$' || LAPTOP_WAKE_BROADCAST="255.255.255.255"
    ok=0
    for bc in "$LAPTOP_WAKE_BROADCAST" 255.255.255.255; do
      perl -MIO::Socket::INET -e '
        my ($mac, $bc) = @ARGV;
        my $packet = ("\xff" x 6) . (pack("H12", $mac) x 16);
        my $s = IO::Socket::INET->new(Proto => "udp", Broadcast => 1, PeerAddr => "$bc:9") or exit 1;
        $s->send($packet) or exit 1;' "$mac" "$bc" && ok=1
    done
    if [ $ok -eq 1 ]; then
      notify "$LAPTOP_NAME" "Wake signal sent. It shows as online in about a minute if it woke."
    else
      notify "$LAPTOP_NAME" "Couldn't send the wake signal"
    fi
    ;;

  sleep)
    lookup || { notify "$LAPTOP_NAME" "Laptop not found on Tailscale"; exit 1; }
    confirm "Put $LAPTOP_NAME to sleep? You may need to press its power button to wake it." "Sleep" || exit 0
    remote "Going to sleep" \
      'rundll32.exe powrprof.dll,SetSuspendState 0,1,0' \
      'systemctl suspend || sudo -n systemctl suspend'
    ;;

  restart)
    lookup || { notify "$LAPTOP_NAME" "Laptop not found on Tailscale"; exit 1; }
    confirm "Restart $LAPTOP_NAME now? Unsaved work on it will be lost." "Restart" || exit 0
    remote "Restarting in 5 seconds" 'shutdown /r /t 5' \
      'systemctl reboot || sudo -n systemctl reboot'
    ;;

  shutdown)
    lookup || { notify "$LAPTOP_NAME" "Laptop not found on Tailscale"; exit 1; }
    confirm "Shut down $LAPTOP_NAME now? Unsaved work on it will be lost." "Shut Down" || exit 0
    remote "Shutting down in 5 seconds" 'shutdown /s /t 5' \
      'systemctl poweroff || sudo -n systemctl poweroff'
    ;;

  *)
    echo "Usage: $0 <menu|screen|wake|sleep|restart|shutdown>" >&2
    exit 1
    ;;
esac
