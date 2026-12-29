# Sarathi on Android

Needs Android 10 or later (screenshots need 11) on a 64-bit phone. I use it on a Samsung Galaxy M31 with Android 12, and tested it on an Android 16 emulator too. Please [tell me](https://github.com/DevadathanBijunath/sarathi/issues) how it goes on your phone.

## Install

1. On the phone, open the [latest release](https://github.com/DevadathanBijunath/sarathi/releases/latest) and download `Sarathi.apk`.
2. Open it. Android asks you to allow installing from your browser. It may also warn that it doesn't know the app, because it isn't in the Play Store.
3. In Sarathi, open **Set up** and turn on what you want. If Android calls a setting "restricted", go to Settings > Apps > Sarathi, press the three dots and choose **Allow restricted settings**.
4. In **Devices**, [join your computers](devices.md).

## What it does

`open WhatsApp` · `turn on the torch` · `volume 40` · `next song` · `set an alarm for 6:30 am` · `set a timer for 10 minutes` · `remind me to call Sam at 6pm` · `read my notifications` · `reply to Amma saying on my way` · `call Dad` · `text Sam saying I'm late` · `take a selfie` · `open settings and then privacy` · `scroll down` · `tap Search` · `type hello` · `what's on my screen` · `find my latest screenshot` · `navigate to the airport` · `play Believer on Spotify` · `lock my phone`

Say **"Hey Sarathi"** or press **Talk**. It answers questions itself once you press **Get** under **Smart answers** in **Set up** (a 2.6 GB download, for phones sold with 6 GB of memory or more). That AI runs on the phone, even with no internet. Without it, and for news or weather, questions go to your computer if it's joined and awake. If not, it opens a web search.

## What it won't do

- Unlock your phone or type passwords.
- Tap, type or read inside bank and payment apps. It spots them by name, so it could miss one.
- Call, text, reply, or tap buttons like Send, Buy or Delete without asking you first.
- Turn on its own permissions. That's always you.

## What it costs you

A notification shows whenever it's on, with a **Turn off** button. "Hey Sarathi" listens only while the screen is on, unless you choose otherwise, and that uses some battery. Hearing its name happens on the phone. What you say after that goes to your phone's own speech service, usually Google's.

## Build it yourself

You need JDK 21, Gradle and the Android SDK. Run `gradle assembleDebug` in the `android` folder.
