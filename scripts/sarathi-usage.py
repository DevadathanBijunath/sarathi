#!/usr/bin/python3
"""Saves Claude plan limits to ~/.cache/claude-usage/latest.json for the menu bar.

Runs Claude Code's own /usage command, which sends no prompt and uses no tokens.
If anything fails, the last good reading stays and the menu shows its age.
"""
import fcntl, json, os, pwd, re, subprocess, sys, time
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo

HOME = Path.home()
OUT = HOME / ".cache/claude-usage"
LINE = re.compile(r"^Current (session|week \((.+?)\)): (\d+(?:\.\d+)?)% used(.*)$", re.M)
RESET = re.compile(r"resets (?:([A-Z][a-z]{2} \d{1,2})(?:,? at|,) )?(\d{1,2})(?::(\d\d))?(am|pm)(?: \((.+?)\))?")


def reset_time(text, now):
    m = RESET.search(text)
    if not m: return None
    day, hour, minute, half, zone = m.groups()
    try: tz = ZoneInfo(zone) if zone else now.astimezone().tzinfo
    except Exception: tz = now.astimezone().tzinfo
    local = now.astimezone(tz)
    d = local.replace(hour=int(hour) % 12 + (12 if half == "pm" else 0), minute=int(minute or 0),
                      second=0, microsecond=0)
    if day:
        md = datetime.strptime(day + " 2000", "%b %d %Y")
        d = d.replace(month=md.month, day=md.day)
        if (local - d).days > 180: d = d.replace(year=d.year + 1)  # December to January
    return int(d.timestamp())


def parse(text, now):
    out = {}
    for m in LINE.finditer(text):
        week, pct, rest = m[2], float(m[3]), m[4]
        key = "five_hour" if m[1] == "session" else "seven_day" if week == "all models" else \
              "seven_day_fable" if week.lower().startswith("fable") else None
        if key: out[key] = {"used_percentage": pct, "resets_at": reset_time(rest, now)}
    return out


def find_claude():
    for p in (HOME / ".local/bin/claude", Path("/opt/homebrew/bin/claude"), Path("/usr/local/bin/claude")):
        if os.access(p, os.X_OK): return str(p)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    lock = open(OUT / "lock", "w")
    try: fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError: return 0  # another refresh is running
    claude = find_claude()
    if not claude: return 1
    env = {k: v for k, v in os.environ.items() if not k.startswith("CLAUDE")}
    env["USER"] = env["LOGNAME"] = pwd.getpwuid(os.getuid()).pw_name  # needed to find the sign-in
    try:
        r = subprocess.run([claude, "-p", "/usage", "--output-format", "json", "--no-session-persistence",
                            "--strict-mcp-config", "--setting-sources", ""],
                           cwd=OUT, env=env, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=60)
        data = parse(json.loads(r.stdout).get("result") or "", datetime.now().astimezone())
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return 1
    if "five_hour" not in data and "seven_day" not in data: return 1
    data["captured_at"] = int(time.time())
    tmp = OUT / "latest.json.tmp"
    tmp.write_text(json.dumps(data))
    tmp.replace(OUT / "latest.json")
    return 0


if __name__ == "__main__":
    sys.exit(main())
