#!/bin/bash
# Builds and installs SARATHI. Run it again to update:  bash install.sh
set -euo pipefail
export PATH="/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:$PATH"
here="$(cd "$(dirname "$0")" && pwd)"
scripts="$HOME/.local/share/sarathi"; conf="$HOME/.config/sarathi"

[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 26 ] || { echo "SARATHI needs macOS 26 or later."; exit 1; }
[ "$(uname -m)" = "arm64" ] || { echo "SARATHI needs a Mac with Apple silicon."; exit 1; }
xcrun --find swiftc >/dev/null 2>&1 || { echo "Install Apple's Command Line Tools first:  xcode-select --install"; exit 1; }

mkdir -p "$scripts" "$conf"
install -m 755 "$here"/scripts/* "$scripts/"
[ -f "$conf/config" ] || cp "$here/config.example" "$conf/config"

echo "Building (about a minute)..."
bash "$here/build-app.sh"
running=$(pgrep -x SARATHI || true); [ -z "$running" ] || kill $running
for _ in $(seq 50); do pgrep -x SARATHI >/dev/null || break; sleep 0.1; done   # opening it too soon fails
open "$HOME/Applications/SARATHI.app"
echo "Done. Look for the little character at the bottom of the screen and in the menu bar."
echo "Settings: $conf/config"
