#!/bin/bash
# Shared look for the menu output: one place for colours, headers and items,
# so every section looks the same. Sourced by the plugin, the phone and the laptop scripts.

UI_GREY="#86868b,#98989d"     # secondary text, light and dark mode
UI_GREEN="#34c759,#30d158"
UI_ORANGE="#ff9500,#ff9f0a"
UI_RED="#ff3b30,#ff453a"

# Section header in small grey capitals.   ui_header "CLAUDE USAGE"
ui_header() { printf '%s| size=11 color=%s symbolize=false\n' "$1" "$UI_GREY"; }

# Menu item. depth 0 = top level, 1 = submenu, 2 = sub-submenu.
#   ui_item <depth> <text> <sf-symbol or -> [extra SwiftBar params...]
ui_item() {
  local depth=$1 text=$2 icon=$3; shift 3
  local prefix=""; local i
  for ((i = 0; i < depth; i++)); do prefix="$prefix--"; done
  local params="symbolize=false"
  [ -n "$icon" ] && [ "$icon" != "-" ] && params="$params sfimage=$icon"
  [ $# -gt 0 ] && params="$params $*"
  printf '%s%s| %s\n' "$prefix" "$text" "$params"
}

# Grey, smaller info line (not clickable).
ui_note() {
  local depth=$1 text=$2 icon=${3:--}
  ui_item "$depth" "$text" "$icon" "size=12 color=$UI_GREY sfcolor=$UI_GREY"
}

# Separator inside a submenu (depth 1 or more), or at the top level (depth 0).
ui_sep() {
  local depth=${1:-0} prefix=""; local i
  for ((i = 0; i < depth; i++)); do prefix="$prefix--"; done
  echo "${prefix}---"
}

# Ten-step bar for a percentage, e.g. ▰▰▰▱▱▱▱▱▱▱
ui_bar() {
  local p=${1%.*} n i out=""
  [ -z "$p" ] && p=0
  n=$(( (p + 5) / 10 )); [ "$n" -gt 10 ] && n=10; [ "$n" -lt 0 ] && n=0
  for ((i = 0; i < 10; i++)); do if [ "$i" -lt "$n" ]; then out="$out▰"; else out="$out▱"; fi; done
  printf '%s' "$out"
}

# Quote a value for a SwiftBar parameter.
ui_q() { printf '"%s"' "$(printf '%s' "$1" | tr -d '"|\n\r')"; }
