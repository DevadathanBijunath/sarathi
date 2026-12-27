# SARATHI

A tiny helper that lives at the bottom of your Mac's screen. Tell it what you need in plain words, and it does it. It runs on your Mac, for free, with no account and no API key.

<img src="images/panel.png" width="420" alt="The SARATHI panel: three little agents at work, an ask box, limits and quick buttons, with the helper's outfits below">

*Sarathi* means charioteer: the one who guides you.

## What it does

Press **Control-Option-C** anywhere and type:

| You type | It does |
|---|---|
| `we're out of milk` | adds milk to your to-do list |
| `start a 25 minute maths timer` | starts a focus timer, and hides distracting apps |
| `remind me tomorrow at 7am to pack my bag` | sets a reminder |
| `play lofi` | searches YouTube |
| `open notes and remind me at 5pm to call sam` | does both |
| `why is the sky blue` | answers, using Apple's on-device AI |
| `dance` | dances |

It also shows your **Claude Code** chats as little agents, tells you when one finishes or needs you, and opens it with a click. If you set them up, it can mirror an **Android phone** and control **another laptop**.

It can't send messages, delete files, buy things or change Mac settings, and it says so if you ask.

## How it understands you

Three steps, fastest first:

1. **Rules** ([`app/Skills.swift`](app/Skills.swift)) catch clear commands at once.
2. **A tiny brain** learns from [`app/examples.txt`](app/examples.txt), a plain list of example sentences. It's a small text classifier that trains in a moment when the app opens.
3. **Apple's on-device model** answers questions, and helps when the tiny brain is unsure.

Whatever step understands you, the result is always one of a fixed list of skills. The AI never runs commands of its own.

**How good is it?** On the last 40 requests it had never seen, it got 37 right. I wrote those test sentences myself with an AI's help, so expect it to do a bit worse with your own wording. When it gets something wrong, add your sentence to the examples (see below).

## Install

You need a Mac with Apple silicon, macOS 26 or later, and Apple Intelligence turned on (for questions).

```bash
xcode-select --install   # Apple's free developer tools, if you don't have them
git clone https://github.com/DevadathanBijunath/sarathi.git
cd sarathi
bash install.sh
```

To open it at login, add `~/Applications/SARATHI.app` in System Settings > General > Login Items.

## Teach it

Open `app/examples.txt`, add your sentence under the right skill, and run `bash install.sh` again. Then check nothing else broke:

```bash
~/Applications/SARATHI.app/Contents/MacOS/SARATHI --eval tests/requests.txt
```

That only checks understanding. Nothing is carried out. **Example sentences are the easiest way to contribute**, especially ones it got wrong.

## The helper

- Click it to open the panel. It stays still while you use it. Double-click for a trick, drag it to throw it, right-click for a menu.
- Hats, colors, sizes and a "Walk around" switch are in the Style tab.
- To turn on Do Not Disturb during focus time, make two shortcuts in the Shortcuts app named `Focus On` and `Focus Off`.

## Phone and laptop (optional)

Settings are in `~/.config/sarathi/config`, which the gear button opens. Press refresh after you save.

**Android phone.** Run `brew install scrcpy` and `brew install --cask android-platform-tools`, turn on USB debugging on the phone, and put its serial number from `adb devices` in `PHONE_SERIAL`. You get mirroring, screenshots, recording, camera, sending files, and alerts when a Claude chat finishes. For wireless use, plug it in once, press Reconnect, and fill in `PHONE_LAN_IP` or `PHONE_TS_IP`. Only do this on networks you trust: wireless debugging gives strong control of a phone.

**Another laptop.** Put [Tailscale](https://tailscale.com) on both, then part of its Tailscale name in `LAPTOP_MATCH`. The screen opens with Windows App (Windows Pro), Screen Sharing (Linux with VNC) or RustDesk. Sleep, restart and shut down use an SSH key and ask first. Wake needs Wake-on-LAN and the same home network.

## Privacy

What you type, your to-dos and your reminders stay on your Mac. There's no analytics. Searching or opening a site uses your browser as usual. Claude limits come from Claude Code's own `/usage` command, and chats are read from its local files.

## Good to know

- Apple's small AI can get facts wrong. Check anything important.
- Reading chats and limits relies on how Claude Code works today, so an update could break that part.
- Phone and laptop control has been tried with one Samsung phone and one Windows laptop.

## Remove it

Quit SARATHI, then delete `~/Applications/SARATHI.app`, `~/.local/share/sarathi`, `~/.config/sarathi`, `~/.cache/sarathi` and `~/.cache/claude-usage`.

## Credits

Made by [Devadathan B](https://github.com/DevadathanBijunath), with some help from AI. Phone mirroring uses [scrcpy](https://github.com/Genymobile/scrcpy). This is an independent project, not made or endorsed by Anthropic, Apple or Tailscale. [MIT licence](LICENSE).
