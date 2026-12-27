# SARATHI

**A tiny genie that lives at the bottom of your screen.** Tell it what you need in plain words, and it does it. For **Mac** and **Windows**. Free, with no account and no API key.

[![Windows](https://github.com/DevadathanBijunath/sarathi/actions/workflows/windows.yml/badge.svg)](https://github.com/DevadathanBijunath/sarathi/actions/workflows/windows.yml) [![License: MIT](https://img.shields.io/badge/license-MIT-8b6ce0.svg)](LICENSE)

<img src="images/demo.gif" width="640" alt="An animation: the genie adds milk to a list, starts a maths timer, works out 15% of 240, then dances">

**[Get it for Windows](#install-on-windows)** · **[Get it for Mac](#install-on-a-mac)** · **[Teach it a sentence](#teach-it)**

<img src="images/panel.png" width="420" alt="The SARATHI panel on a Mac, with small genies in different outfits"> <img src="images/windows.png" width="330" alt="SARATHI on Windows, showing a sum, a focus timer and a to-do list">

*Sarathi* means charioteer: the one who guides you.

## What it does

Press **Control-Option-C** on a Mac, or **Ctrl+Alt+C** on Windows, and type:

| You type | It does |
|---|---|
| `we're out of milk` | adds milk to your to-do list |
| `start a 25 minute maths timer` | starts a focus timer, and hides distracting apps |
| `remind me tomorrow at 7am to pack my bag` | sets a reminder |
| `set volume to 30`, `pause the music`, `close chrome` | does it |
| `find my essay file`, `open downloads`, `take a screenshot` | does it |
| `what's 15% of 240`, `5 km to miles` | works it out exactly |
| `email my teacher that I'm ill` | opens a draft. You press Send |
| `make a birthday invitation` | opens free designs to start from |
| `open notes and remind me at 5pm to call sam` | does both |
| `why is the sky blue` | looks it up, answers in a sentence or two, and links the pages it used |
| `what's the news`, `latest news about India` | today's stories, each with a link to the newspaper |

**What it won't do:** send messages, call people, pay, book, post or delete. It opens the right place or a draft and leaves the last step to you. It can't click around inside other apps.

## How it understands you

Three steps, fastest first:

1. **Rules** catch clear commands at once.
2. **A tiny brain** learns from [`app/examples.txt`](app/examples.txt), a plain list of example sentences. It trains in under a second when the app opens. Both versions learn from the same list.
3. **An AI on your computer** answers questions: Apple's own model on a Mac, or a small open model (Qwen3.5) on Windows.

Whatever step understands you, the result is always one of a fixed list of skills. The AI never runs commands of its own, and nothing it reads online can make it do something.

**Looking things up:** facts and news come from Wikipedia, with no account needed. To search the whole web, add your own [Brave Search key](https://brave.com/search/api/) in the **Home** tab on a Mac or the **AI** tab on Windows. Brave asks for a card and may charge you if you go past its free monthly credit. I tested that part with a stand-in for Brave, not a real key, so please tell me how it goes.

**How good is it?** On 30 requests it had never seen, the Windows version got 25 right and the Mac version 26. I then fixed what it missed. When it gets yours wrong, [tell me the sentence](https://github.com/DevadathanBijunath/sarathi/issues/new/choose) or teach it yourself.

## Install on Windows

You need 64-bit Windows 10 or 11. Commands, timers and to-dos use about 40 MB of memory.

**Quick way:** download `SARATHI.exe` from the [latest release](https://github.com/DevadathanBijunath/sarathi/releases/latest) and open it. Windows may warn you that it doesn't know the app, because it isn't signed with a paid certificate. GitHub builds it from the code you see here.

**Or build it yourself:** [download this project](https://github.com/DevadathanBijunath/sarathi/archive/refs/heads/main.zip), unzip it, open PowerShell in the `windows` folder, and run this. It uses the compiler that's already in Windows, so there's nothing else to install.

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1
```

Web answers work straight away, showing the closest passage it finds. For proper answers in a sentence or two, open the **AI** tab and press **Download it**. It's a 0.6 GB download and uses about 0.9 GB of memory, only while you're asking. On a 2019 laptop processor, most answers took 2 to 6 seconds. It's sized for PCs with 4 GB of memory, though I haven't tried it on one yet, so please tell me how it goes.

## Install on a Mac

You need a Mac with Apple silicon, macOS 26 or later, and Apple Intelligence turned on (for questions). Apple Intelligence needs 8 GB of memory, which these Macs all have.

```bash
xcode-select --install   # Apple's free developer tools, if you don't have them
git clone https://github.com/DevadathanBijunath/sarathi.git
cd sarathi
bash install.sh
```

To open it at login, add `~/Applications/SARATHI.app` in System Settings > General > Login Items. macOS will ask before Sarathi can take screenshots, write notes or control Spotify.

## Teach it

Open `app/examples.txt`, add your sentence under the right skill, and run `bash install.sh` again. Then check nothing else broke:

```bash
~/Applications/SARATHI.app/Contents/MacOS/SARATHI --eval tests/requests.txt   # Mac
```

On Windows, run `windows\install.ps1` again, then `cmd /c "%LOCALAPPDATA%\Programs\Sarathi\SARATHI.exe --eval tests\requests.txt"`.

That only checks understanding. Nothing is carried out. **Example sentences are the easiest way to contribute**, especially ones it got wrong.

## The genie

- Click it to open the panel. It stays still while you use it. Double-click for a trick, drag it to throw it, right-click for a menu.
- Hats, colors, sizes and a switch to stop it moving around are in the Style tab.
- On a Mac, to turn on Do Not Disturb during focus time, make two shortcuts in the Shortcuts app named `Focus On` and `Focus Off`.

## Claude chats, phone and laptop (Mac only, optional)

It shows your **Claude Code** chats as little genies, tells you when one finishes or needs you, and opens it with a click.

Settings are in `~/.config/sarathi/config`, which the gear button opens. Press refresh after you save.

**Android phone.** Run `brew install scrcpy` and `brew install --cask android-platform-tools`, turn on USB debugging on the phone, and put its serial number from `adb devices` in `PHONE_SERIAL`. You get mirroring, screenshots, recording, camera, sending files, and alerts when a Claude chat finishes. For wireless use, plug it in once, press Reconnect, and fill in `PHONE_LAN_IP` or `PHONE_TS_IP`. Only do this on networks you trust: wireless debugging gives strong control of a phone.

**Another laptop.** Put [Tailscale](https://tailscale.com) on both, then part of its Tailscale name in `LAPTOP_MATCH`. The screen opens with Windows App (Windows Pro), Screen Sharing (Linux with VNC) or RustDesk. Sleep, restart and shut down use an SSH key and ask first. Wake needs Wake-on-LAN and the same home network.

## Privacy

Your commands, to-dos and reminders stay on your computer. There's no analytics. General questions, like "how deep is the ocean", are sent to Wikipedia, or to Brave Search if you added a key. Questions with words like I, my, you, he or she aren't sent, but a name you type in a general question is. Turn off **Look up questions online** to keep every question on your computer. A Brave key is kept in the Mac's Keychain, or encrypted for your Windows account. Searching or opening a site uses your browser as usual. Claude limits come from Claude Code's own `/usage` command, and chats are read from its local files.

## Good to know

- Small AIs that run on your own computer can get facts wrong. Check anything important.
- Reading chats and limits relies on how Claude Code works today, so an update could break that part.
- Phone and laptop control has been tried with one Samsung phone and one Windows laptop.

## Remove it

**Windows:** turn off "Open when I sign in" in the Style tab, quit Sarathi, then delete `%LOCALAPPDATA%\Programs\Sarathi`, `%LOCALAPPDATA%\Sarathi` and its Start menu shortcut.

**Mac:** quit Sarathi, then delete `~/Applications/SARATHI.app`, `~/.local/share/sarathi`, `~/.config/sarathi`, `~/.cache/sarathi` and `~/.cache/claude-usage`.

## Credits

Made by [Devadathan B](https://github.com/DevadathanBijunath), with some help from AI. Phone mirroring uses [scrcpy](https://github.com/Genymobile/scrcpy). The Windows AI uses [llama.cpp](https://github.com/ggml-org/llama.cpp) (MIT) and [Qwen3.5](https://huggingface.co/Qwen/Qwen3.5-0.8B) (Apache 2.0). The genie is an original design. This is an independent project, not made or endorsed by Anthropic, Apple, Microsoft, Alibaba or Tailscale. Web answers use text from [Wikipedia](https://en.wikipedia.org), under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). [MIT licence](LICENSE).
