#!/bin/bash
# Phone (Android) part of the SARATHI app.
# Uses adb and scrcpy to mirror the phone, choose where sound plays, turn the
# phone's screen off while mirroring, send files, and reconnect Wi-Fi debugging.
#
# Usage: sarathi-phone.sh <menu|battery|mirror|stop|set|send|reconnect|camera|camera-stop|screenshot|record|record-stop> [args]
#   set sound mac|phone     set screen on|off

export PATH="/opt/homebrew/bin:/usr/local/bin:$HOME/Library/Android/sdk/platform-tools:/usr/bin:/bin:$PATH"

CONF_DIR="$HOME/.config/sarathi"
CONFIG="$CONF_DIR/config"
STATE_FILE="$CONF_DIR/phone-state"
RUN_DIR="$HOME/.cache/sarathi"
PIDFILE="$RUN_DIR/scrcpy.pid"
CAM_PIDFILE="$RUN_DIR/camera.pid"
REC_PIDFILE="$RUN_DIR/record.pid"
REC_FILEFILE="$RUN_DIR/record.path"
BATTERY_CACHE="$RUN_DIR/battery"
SELF="$HOME/.local/share/sarathi/sarathi-phone.sh"

# Defaults. Change them in ~/.config/sarathi/config.
PHONE_NAME="Phone"
PHONE_SERIAL=""        # USB serial from `adb devices`
PHONE_LAN_IP=""        # phone's home Wi-Fi address
PHONE_TS_IP=""         # phone's Tailscale address
ADB_PORT="5555"
ADB_PATH=""            # leave empty to use the first adb on PATH
MIRROR_MAX_SIZE="1024"; MIRROR_BIT_RATE="4M"; MIRROR_MAX_FPS="30"   # USB and home Wi-Fi
MIRROR_TS_MAX_SIZE="800"; MIRROR_TS_BIT_RATE="2M"                     # over Tailscale
SAVE_DIR="$HOME/Desktop"   # where screenshots and recordings go
# shellcheck source=/dev/null
[ -f "$CONFIG" ] && . "$CONFIG"

SOUND="mac"; SCREEN_OFF="0"
# shellcheck source=/dev/null
[ -f "$STATE_FILE" ] && . "$STATE_FILE"
[ "$SOUND" = "phone" ] || SOUND="mac"
[ "$SCREEN_OFF" = "1" ] || SCREEN_OFF="0"
case "$ADB_PORT" in (*[!0-9]*|'') ADB_PORT=5555 ;; esac

ADB="${ADB_PATH:-$(command -v adb)}"
export ADB   # scrcpy uses the same adb, so two adb versions don't fight
mkdir -p "$RUN_DIR" "$CONF_DIR"
# shellcheck source=/dev/null
. "$HOME/.local/share/sarathi/sarathi-ui.sh" 2>/dev/null || . "$(dirname "$0")/sarathi-ui.sh"

notify() {
  /usr/bin/osascript - "$1" "$2" <<'OSA' >/dev/null 2>&1
on run argv
  display notification (item 2 of argv) with title (item 1 of argv)
end run
OSA
}

save_state() { printf 'SOUND="%s"\nSCREEN_OFF="%s"\n' "$SOUND" "$SCREEN_OFF" > "$STATE_FILE"; }

adb_state() { [ -n "$ADB" ] && "$ADB" devices 2>/dev/null | awk -v t="$1" '$1==t {print $2}'; }

# Prints "<kind> <adb-target>" for the best link that's already up, or "none".
current_link() {
  if [ -n "$PHONE_SERIAL" ] && [ "$(adb_state "$PHONE_SERIAL")" = "device" ]; then echo "usb $PHONE_SERIAL"; return; fi
  if [ -n "$PHONE_LAN_IP" ] && [ "$(adb_state "$PHONE_LAN_IP:$ADB_PORT")" = "device" ]; then echo "wifi $PHONE_LAN_IP:$ADB_PORT"; return; fi
  if [ -n "$PHONE_TS_IP" ] && [ "$(adb_state "$PHONE_TS_IP:$ADB_PORT")" = "device" ]; then echo "tailscale $PHONE_TS_IP:$ADB_PORT"; return; fi
  echo "none"
}

reachable() { nc -z -G 2 "$1" "$ADB_PORT" >/dev/null 2>&1; }

# Tries home Wi-Fi, then Tailscale. Prints the link it got, or "none".
try_connect() {
  local kind ip
  for pair in "wifi $PHONE_LAN_IP" "tailscale $PHONE_TS_IP"; do
    kind=${pair%% *}; ip=${pair#* }
    [ -z "$ip" ] && continue
    reachable "$ip" || continue
    "$ADB" connect "$ip:$ADB_PORT" >/dev/null 2>&1
    sleep 1
    if [ "$(adb_state "$ip:$ADB_PORT")" = "device" ]; then echo "$kind $ip:$ADB_PORT"; return; fi
  done
  echo "none"
}

get_link() {  # best link, connecting if needed
  local l; l=$(current_link)
  [ "$l" = "none" ] && l=$(try_connect)
  echo "$l"
}

running() { [ -s "$1" ] && kill -0 "$(cat "$1")" 2>/dev/null; }
mirror_running() { running "$PIDFILE"; }

# Runs a command, but gives up after N seconds (a phone that just left Wi-Fi can hang adb).
with_timeout() {
  local secs=$1; shift
  "$@" & local pid=$!
  ( sleep "$secs"; kill "$pid" 2>/dev/null ) >/dev/null 2>&1 &
  local watcher=$!
  wait "$pid"; local rc=$?
  kill "$watcher" 2>/dev/null
  return $rc
}

# Prints "<percent> <charging 0|1>" and caches it, or nothing if the phone isn't connected.
battery() {
  local link target out level status plugged
  link=$(current_link); [ "$link" = "none" ] && { rm -f "$BATTERY_CACHE"; return 1; }
  target=${link#* }
  out=$(with_timeout 4 "$ADB" -s "$target" shell dumpsys battery 2>/dev/null) || return 1
  level=$(printf '%s' "$out" | awk -F': *' '/^ *level:/ {print $2; exit}' | tr -dc '0-9')
  status=$(printf '%s' "$out" | awk -F': *' '/^ *status:/ {print $2; exit}' | tr -dc '0-9')
  plugged=0; { [ "$status" = "2" ] || [ "$status" = "5" ]; } && plugged=1
  [ -z "$level" ] && return 1
  echo "$level $plugged" | tee "$BATTERY_CACHE"
}

save_path() {  # prefix ext -> new file path in SAVE_DIR
  mkdir -p "$SAVE_DIR"
  echo "$SAVE_DIR/$(printf '%s' "$PHONE_NAME" | tr -c 'A-Za-z0-9' '-' | tr -s '-')-$1-$(date +%Y%m%d-%H%M%S).$2"
}

# Starts scrcpy in the background with Ctrl+C restored, so a stop can finish the file cleanly.
launch_scrcpy() {  # pidfile, then scrcpy args
  local pf=$1; shift
  local LOG="${pf%.pid}.log"
  if command -v perl >/dev/null 2>&1; then
    nohup perl -e '$SIG{INT}="DEFAULT"; exec @ARGV or exit 127' scrcpy "$@" > "$LOG" 2>&1 &
  else
    nohup scrcpy "$@" > "$LOG" 2>&1 &
  fi
  echo $! > "$pf"
}

need_tools() {
  command -v scrcpy >/dev/null 2>&1 || { notify "$PHONE_NAME" "scrcpy isn't installed. Run: brew install scrcpy"; return 1; }
  [ -n "$ADB" ] || { notify "$PHONE_NAME" "adb isn't installed. Run: brew install --cask android-platform-tools"; return 1; }
}

check_started() {  # pidfile, success message
  sleep 3
  if ! running "$1"; then
    notify "$PHONE_NAME" "It stopped: $(grep -v '^[[:space:]]*$' "${1%.pid}.log" | tail -n 1)"
    rm -f "$1"; return 1
  fi
  [ -n "$2" ] && notify "$PHONE_NAME" "$2"
  return 0
}

stop_mirror() { stop_pid "$PIDFILE"; }

start_mirror() {
  need_tools || return 1
  if mirror_running; then notify "$PHONE_NAME" "Already mirroring"; return 0; fi
  local link kind target size rate
  link=$(get_link)
  if [ "$link" = "none" ]; then
    notify "$PHONE_NAME" "Can't reach the phone. Plug it in by USB, or click Reconnect Wireless."
    return 1
  fi
  kind=${link%% *}; target=${link#* }
  size="$MIRROR_MAX_SIZE"; rate="$MIRROR_BIT_RATE"
  if [ "$kind" = "tailscale" ]; then size="$MIRROR_TS_MAX_SIZE"; rate="$MIRROR_TS_BIT_RATE"; fi
  local args=(-s "$target" --max-size "$size" --video-bit-rate "$rate" --max-fps "$MIRROR_MAX_FPS" --window-title "$PHONE_NAME")
  [ "$SOUND" = "phone" ] && args+=(--no-audio)
  [ "$SCREEN_OFF" = "1" ] && args+=(--turn-screen-off)
  launch_scrcpy "$PIDFILE" "${args[@]}"
  local how="USB"; [ "$kind" = "wifi" ] && how="home Wi-Fi"; [ "$kind" = "tailscale" ] && how="Tailscale"
  check_started "$PIDFILE" "Mirroring over $how, sound on the $( [ "$SOUND" = phone ] && echo phone || echo Mac )"
}

stop_pid() {  # pidfile [signal]
  if running "$1"; then
    kill "-${2:-TERM}" "$(cat "$1")" 2>/dev/null
    for _ in 1 2 3 4 5 6 7 8 9 10; do running "$1" || break; sleep 0.5; done
  fi
  rm -f "$1"
}

case "$1" in
  menu)
    ui_header "$(printf '%s' "$PHONE_NAME" | tr '[:lower:]' '[:upper:]')"
    if [ -z "$ADB" ]; then
      ui_item 0 "adb Not Installed" "exclamationmark.triangle"
      ui_note 1 "Run: brew install --cask android-platform-tools"
      exit 0
    fi
    S=$(ui_q "$SELF")
    act() { printf 'bash=%s param1=%s %s terminal=false' "$S" "$1" "$2"; }
    link=$(current_link)
    case "${link%% *}" in
      usb)       via="Connected via USB" ;;
      wifi)      via="Connected via Wi-Fi" ;;
      tailscale) via="Connected via Tailscale" ;;
      *)         via="Not connected" ;;
    esac
    status_line="$via"
    battery_colour=""
    if [ "${link%% *}" != "none" ] && b=$(battery); then
      lvl=${b% *}; chg=${b#* }
      status_line="$status_line · Battery ${lvl}%$( [ "$chg" = 1 ] && echo ' · Charging' )"
      if [ "$lvl" -le 20 ] 2>/dev/null && [ "$chg" != 1 ]; then battery_colour="color=$UI_RED sfcolor=$UI_RED"; fi
    fi
    if [ -n "$battery_colour" ]; then
      ui_item 0 "$status_line" "iphone" "size=12 $battery_colour"
    else
      ui_note 0 "$status_line" "iphone"
    fi

    if mirror_running; then
      ui_item 0 "Stop Mirroring" "stop.circle" "$(act stop "") refresh=true"
    else
      ui_item 0 "Mirror Screen" "rectangle.on.rectangle" "$(act mirror "") refresh=true"
    fi

    ui_item 0 "Sound" "speaker.wave.2"
    ui_item 1 "On This Mac" "-" "$(act set "param2=sound param3=mac") refresh=true checked=$( [ "$SOUND" = mac ] && echo true || echo false )"
    ui_item 1 "On the Phone" "-" "$(act set "param2=sound param3=phone") refresh=true checked=$( [ "$SOUND" = phone ] && echo true || echo false )"
    ui_sep 1
    ui_note 1 "Android 12 plays sound in one place at a time"

    if [ "$SCREEN_OFF" = "1" ]; then
      ui_item 0 "Phone Screen Off While Mirroring" "moon" "$(act set "param2=screen param3=on") refresh=true checked=true"
    else
      ui_item 0 "Phone Screen Off While Mirroring" "moon" "$(act set "param2=screen param3=off") refresh=true checked=false"
    fi

    ui_item 0 "Capture" "camera"
    ui_item 1 "Take Screenshot" "camera.viewfinder" "$(act screenshot "")"
    if running "$REC_PIDFILE"; then
      ui_item 1 "Stop Recording and Save" "stop.circle" "$(act record-stop "") refresh=true color=$UI_RED sfcolor=$UI_RED"
    else
      ui_item 1 "Start Recording" "record.circle" "$(act record "") refresh=true"
    fi
    ui_sep 1
    if running "$CAM_PIDFILE"; then
      ui_item 1 "Close Camera" "video.slash" "$(act camera-stop "") refresh=true"
    else
      ui_item 1 "Back Camera" "video" "$(act camera "param2=back") refresh=true"
      ui_item 1 "Front Camera" "person.crop.square" "$(act camera "param2=front") refresh=true"
    fi
    ui_sep 1
    ui_note 1 "Saved to $(basename "$SAVE_DIR")"

    ui_item 0 "Send Files to Phone…" "square.and.arrow.up" "$(act send "")"
    ui_item 0 "Reconnect Wireless" "arrow.triangle.2.circlepath" "$(act reconnect "") refresh=true"
    ;;

  mirror)
    start_mirror
    ;;

  stop)
    stop_mirror
    ;;

  set)
    case "$2:$3" in
      sound:mac)   SOUND="mac" ;;
      sound:phone) SOUND="phone" ;;
      screen:off)  SCREEN_OFF="1" ;;
      screen:on)   SCREEN_OFF="0" ;;
      *) exit 1 ;;
    esac
    save_state
    # Settings only take effect when scrcpy starts, so restart a running mirror.
    if mirror_running; then stop_mirror; start_mirror; fi
    ;;

  send)
    [ -n "$ADB" ] || { notify "$PHONE_NAME" "adb isn't installed"; exit 1; }
    link=$(get_link)
    [ "$link" = "none" ] && { notify "$PHONE_NAME" "Can't reach the phone. Plug it in by USB, or click Reconnect Wireless."; exit 1; }
    target=${link#* }
    files=$(/usr/bin/osascript - "$PHONE_NAME" <<'OSA'
on run argv
  set picked to choose file with prompt ("Send to " & (item 1 of argv) & " (Download folder)") with multiple selections allowed
  set out to ""
  repeat with f in picked
    set out to out & POSIX path of f & linefeed
  end repeat
  return out
end run
OSA
)
    [ -z "$files" ] && exit 0
    sent=0; failed=0; last_err=""
    while IFS= read -r f; do
      [ -z "$f" ] && continue
      if err=$("$ADB" -s "$target" push "$f" /sdcard/Download/ 2>&1); then sent=$((sent + 1)); else failed=$((failed + 1)); last_err="$err"; fi
    done <<< "$files"
    if [ "$failed" -eq 0 ]; then
      notify "$PHONE_NAME" "$sent file(s) copied to the phone's Download folder"
    else
      notify "$PHONE_NAME" "$sent copied, $failed failed: $(printf '%s' "$last_err" | tail -n 1)"
    fi
    ;;

  battery)
    battery
    ;;

  status)  # key=value lines for the Mac app
    link=$(current_link); echo "link=${link%% *}"
    if [ "$link" != "none" ] && b=$(battery); then echo "battery=${b% *}"; echo "charging=${b#* }"; fi
    echo "sound=$SOUND"; echo "screen_off=$SCREEN_OFF"
    mirror_running && echo "mirror=1"
    running "$REC_PIDFILE" && echo "record=1"
    running "$CAM_PIDFILE" && echo "camera=1"
    exit 0
    ;;

  alert)  # title text tag -> a notification on the phone itself
    link=$(get_link); [ "$link" = "none" ] && exit 1
    sq() { printf "'%s'" "$(printf '%s' "$1" | tr '\n' ' ' | sed "s/'/'\\\\''/g")"; }  # quoted for the phone's shell
    with_timeout 8 "$ADB" -s "${link#* }" shell "cmd notification post -S bigtext -t $(sq "$2") $(sq "${4:-sarathi}") $(sq "$3")" >/dev/null 2>&1
    ;;

  push)  # files dropped on the app
    shift
    link=$(get_link)
    [ "$link" = "none" ] && { notify "$PHONE_NAME" "Can't reach the phone. Plug it in by USB, or click Reconnect."; exit 1; }
    sent=0
    for f in "$@"; do "$ADB" -s "${link#* }" push "$f" /sdcard/Download/ >/dev/null 2>&1 && sent=$((sent + 1)); done
    notify "$PHONE_NAME" "$sent of $# file(s) copied to the phone's Download folder"
    ;;

  camera)
    need_tools || exit 1
    facing=back; [ "$2" = "front" ] && facing=front
    stop_pid "$CAM_PIDFILE"
    link=$(get_link)
    [ "$link" = "none" ] && { notify "$PHONE_NAME" "Can't reach the phone. Plug it in by USB, or click Reconnect Wireless."; exit 1; }
    kind=${link%% *}; target=${link#* }
    size="$MIRROR_MAX_SIZE"; [ "$kind" = "tailscale" ] && size="$MIRROR_TS_MAX_SIZE"
    # Picture only; add sound from the phone's mic by setting CAMERA_MIC=1 in the config.
    args=(-s "$target" --video-source=camera --camera-facing="$facing" --max-size "$size" --max-fps "$MIRROR_MAX_FPS" --window-title "$PHONE_NAME camera")
    [ "${CAMERA_MIC:-0}" = "1" ] || args+=(--no-audio)
    launch_scrcpy "$CAM_PIDFILE" "${args[@]}"
    check_started "$CAM_PIDFILE" "Phone camera ($facing) is open in a window"
    ;;

  camera-stop)
    stop_pid "$CAM_PIDFILE"
    ;;

  screenshot)
    [ -n "$ADB" ] || { notify "$PHONE_NAME" "adb isn't installed"; exit 1; }
    link=$(get_link)
    [ "$link" = "none" ] && { notify "$PHONE_NAME" "Can't reach the phone. Plug it in by USB, or click Reconnect Wireless."; exit 1; }
    target=${link#* }
    file=$(save_path screenshot png)
    if with_timeout 15 "$ADB" -s "$target" exec-out screencap -p > "$file" && [ -s "$file" ]; then
      notify "$PHONE_NAME" "Screenshot saved to $(basename "$SAVE_DIR")"
      /usr/bin/open -R "$file"
    else
      rm -f "$file"
      notify "$PHONE_NAME" "Couldn't take a screenshot"
    fi
    ;;

  record)
    need_tools || exit 1
    running "$REC_PIDFILE" && { notify "$PHONE_NAME" "Already recording"; exit 0; }
    link=$(get_link)
    [ "$link" = "none" ] && { notify "$PHONE_NAME" "Can't reach the phone. Plug it in by USB, or click Reconnect Wireless."; exit 1; }
    kind=${link%% *}; target=${link#* }
    file=$(save_path recording mp4)
    size="$MIRROR_MAX_SIZE"; rate="$MIRROR_BIT_RATE"
    [ "$kind" = "tailscale" ] && { size="$MIRROR_TS_MAX_SIZE"; rate="$MIRROR_TS_BIT_RATE"; }
    args=(-s "$target" --no-window --no-playback --record="$file" --max-size "$size" --video-bit-rate "$rate" --max-fps "$MIRROR_MAX_FPS")
    # Record the phone's sound only when it's set to play on the Mac and no mirror is already taking it.
    if [ "$SOUND" = "phone" ] || mirror_running; then args+=(--no-audio); fi
    launch_scrcpy "$REC_PIDFILE" "${args[@]}"
    echo "$file" > "$REC_FILEFILE"
    check_started "$REC_PIDFILE" "Recording. Click Stop recording in the menu to save it."
    ;;

  record-stop)
    file=$(cat "$REC_FILEFILE" 2>/dev/null)
    stop_pid "$REC_PIDFILE" INT
    if [ -n "$file" ] && [ -s "$file" ]; then
      notify "$PHONE_NAME" "Recording saved to $(basename "$SAVE_DIR")"
      /usr/bin/open -R "$file"
    else
      notify "$PHONE_NAME" "The recording didn't save"
    fi
    rm -f "$REC_FILEFILE"
    ;;

  reconnect)
    [ -n "$ADB" ] || { notify "$PHONE_NAME" "adb isn't installed"; exit 1; }
    if [ -n "$PHONE_SERIAL" ] && [ "$(adb_state "$PHONE_SERIAL")" = "device" ]; then
      "$ADB" -s "$PHONE_SERIAL" tcpip "$ADB_PORT" >/dev/null 2>&1
      sleep 3
    fi
    link=$(try_connect)
    case "${link%% *}" in
      wifi)      notify "$PHONE_NAME" "Reconnected over home Wi-Fi. You can unplug the cable." ;;
      tailscale) notify "$PHONE_NAME" "Reconnected over Tailscale. You can unplug the cable." ;;
      *)         notify "$PHONE_NAME" "Couldn't connect. After a phone restart, plug it in by USB once, allow debugging on the phone, then click Reconnect Wireless again." ;;
    esac
    ;;

  *)
    echo "Usage: $0 <menu|mirror|stop|set|send|reconnect>" >&2
    exit 1
    ;;
esac
