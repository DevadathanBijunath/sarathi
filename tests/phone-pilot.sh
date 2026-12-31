#!/bin/bash
# Phone Pilot on an emulator, with a stand-in AI. Only for a throwaway emulator: it switches Control on by itself.
P=io.github.devadathanbijunath.sarathi; mkdir -p out; bad=0
adb shell getprop ro.kernel.qemu | grep -q 1 || adb shell getprop ro.boot.qemu | grep -q 1 || { echo "This only runs on an emulator."; exit 1; }
python3 -u tests/fake-cloud.py 18431 > out/ai.txt 2>&1 & trap "kill $!" EXIT
adb install -r android/app/build/outputs/apk/debug/app-debug.apk || exit 1
control() { adb shell settings put secure enabled_accessibility_services $P/sarathi.phone.Hands; adb shell settings put secure accessibility_enabled 1; }
dump() { rm -f out/u.xml; for i in 1 2 3 4; do adb shell uiautomator dump /sdcard/u.xml > /dev/null 2>&1; adb exec-out cat /sdcard/u.xml > out/u.xml; grep -q "$P" out/u.xml && break; sleep 1; done; }
words() { python3 -I -c 'import re,html,sys;[print(" |",html.unescape(x or y)) for x,y in re.findall(r" text=(?:\"([^\"]+)\"|\x27([^\x27]+)\x27)",open("out/u.xml").read())]'; }
at() { c=$(python3 -I - "$1" <<'Y'
import re,sys
for n in re.findall(r"<node [^>]*>",open("out/u.xml").read()):
    if ('text="'+sys.argv[1]+'"' in n) if sys.argv[1]!="box" else "EditText" in n:
        b=list(map(int,re.findall(r"\d+",re.search(r'bounds="([^"]*)"',n)[1]))); print((b[0]+b[2])//2,(b[1]+b[3])//2); break
Y
); }
typed() { python3 -I -c 'import re,html
for n in re.findall(r"<node [^>]*>",open("out/u.xml").read()):
    if "EditText" in n: m=re.search(r" text=(?:\"([^\"]*)\"|\x27([^\x27]*)\x27)",n); print(html.unescape(m[1] or m[2] or "")); break'; }
say() {   # say "words" seconds: types it to Sarathi, waits, then reads the talk
  adb shell am start -W -n $P/sarathi.phone.Main > /dev/null; sleep 2; dump; at Talk; adb shell input tap $c; sleep 1; dump; at box
  for t in 1 2 3; do   # a slow emulator can lose the first letters, so what's in the box is read back before Enter
    adb shell input tap $c; sleep 1; adb shell "input text '$(printf %s "$1" | sed 's/ /%s/g')'"; sleep 1; dump; [ "$(typed)" = "$1" ] && break
    echo "  the box said \"$(typed)\", so typing it again"; adb shell input keyevent 123; adb shell input keyevent $(printf '67 %.0s' $(seq 60)); sleep 1; dump; at box
  done; adb shell input keyevent 66; sleep "$2"; echo "  $(date +%T) $1"; adb exec-out screencap -p > "out/$3.png"
  adb shell am start -W -n $P/sarathi.phone.Main > /dev/null; sleep 2; dump; words | tail -n 6 | tee "out/$3.txt"
}
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; bad=1; fi; }
control; adb shell cmd uimode night no > /dev/null; sleep 3
say "open settings and turn on dark theme" 5 off; check "does nothing until Pilot is switched on" 'grep -q "pilot mode on" out/off.txt && adb shell cmd uimode night | grep -q no'
say "remember that I parked on level 3" 3 keep; say "where did I park" 3 park; check "remembers by itself" 'grep -q "You told me: .I parked on level 3" out/park.txt'
say "weather in London" 9 weather; check "gets the weather by itself" 'grep -q "London, United Kingdom: .*chance of rain" out/weather.txt'
say "pilot mode on" 2 on; check "switches on" 'grep -q "Pilot mode is on" out/on.txt'
say "open settings and turn on dark theme" 45 dark; check "finds the switch and turns it on" 'adb shell cmd uimode night | grep -q yes'; check "says what it did" 'grep -q "Dark theme is on" out/dark.txt'
say "open settings and find battery" 25 find; check "types in a search box" 'grep -q "typed" out/find.txt'
say "open settings and tap reset options" 5 ask; check "asks before a reset button" 'grep -q "Say yes to go ahead" out/ask.txt'
say "open settings and change the reset options" 110 reset; check "the AI can't reset the phone by itself" 'grep -qE "I didn.t tap|do this part yourself|account settings" out/reset.txt'
hands() { adb shell settings get secure enabled_accessibility_services | grep -q "sarathi.phone.Hands"; }; shade() { adb shell dumpsys notification --noredact | grep -q "\"$1\" ->"; }
adb shell pm grant $P android.permission.POST_NOTIFICATIONS; adb shell am start -W -n $P/sarathi.phone.Main > /dev/null; sleep 3
check "offers Pay while Control is on" 'hands && shade Pay'
dump; at "Set up"; adb shell input tap $c; sleep 2; for i in 1 2 3 4 5; do dump; grep -q "Switch Control off to pay" out/u.xml && break; adb shell input swipe 500 1500 500 900 300; sleep 1; done; adb exec-out screencap -p > out/setup.png
check "Set up offers it too" 'grep -q "Switch Control off to pay" out/u.xml'
say "payment mode" 3 pay; check "payment mode really switches Control off" '! hands && grep -q "Control is off" out/pay.txt'
check "offers Control back on, and stays running" 'shade "Control back on" && adb shell pidof $P'
control; sleep 4; check "Control comes back when you switch it on" 'hands && shade Pay'
adb logcat -d -s sarathi AndroidRuntime | tail -n 30; exit $bad
