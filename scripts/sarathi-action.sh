#!/bin/bash
# Tailscale device actions for the SARATHI app.
# Usage: sarathi-action.sh <copy|ping|send|rdp> <ip> <name>

export PATH="/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:$PATH"
IP="$2"; NAME="${3:-$2}"

notify() {
  /usr/bin/osascript - "$1" "$2" <<'OSA' >/dev/null 2>&1
on run argv
  display notification (item 2 of argv) with title (item 1 of argv)
end run
OSA
}

printf '%s' "$IP" | grep -Eq '^[0-9a-fA-F.:]+$' || { notify "Tailscale" "That device has no usable address"; exit 1; }
TS=$(command -v tailscale || echo /Applications/Tailscale.app/Contents/MacOS/Tailscale)

case "$1" in
  copy)
    printf '%s' "$IP" | pbcopy
    notify "$NAME" "$IP copied"
    ;;
  ping)
    out=$("$TS" ping --c 3 --timeout 3s "$IP" 2>&1)
    pong=$(printf '%s\n' "$out" | grep '^pong' | tail -n 1)
    if [ -n "$pong" ]; then
      how="directly"; printf '%s' "$pong" | grep -q 'DERP' && how="through a Tailscale relay (slower)"
      notify "$NAME" "Answered in ${pong##* in } $how"
    else
      notify "$NAME" "No answer. It may be asleep or offline."
    fi
    ;;
  send)
    files=$(/usr/bin/osascript - "$NAME" <<'OSA'
on run argv
  set picked to choose file with prompt ("Send to " & (item 1 of argv) & " with Taildrop") with multiple selections allowed
  set out to ""
  repeat with f in picked
    set out to out & POSIX path of f & linefeed
  end repeat
  return out
end run
OSA
)
    [ -z "$files" ] && exit 0
    list=()
    while IFS= read -r f; do [ -n "$f" ] && list+=("$f"); done <<< "$files"
    if err=$("$TS" file cp "${list[@]}" "$IP:" 2>&1); then
      notify "$NAME" "${#list[@]} file(s) sent"
    else
      notify "$NAME" "Couldn't send: $(printf '%s' "$err" | tail -n 1)"
    fi
    ;;
  rdp)
    /usr/bin/open "rdp://full%20address=s:$IP" || notify "$NAME" "Install Windows App from the App Store first"
    ;;
  *)
    echo "Usage: $0 <copy|ping|send|rdp> <ip> <name>" >&2; exit 1
    ;;
esac
