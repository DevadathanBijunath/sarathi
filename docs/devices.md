# Your devices, one Sarathi

Join your Mac, your Windows PC and your Android phone, then ask any of them to do something on another.

| You say | What happens |
|---|---|
| `open YouTube on the Dell` | it opens there |
| `on my phone, turn on the torch` | the torch comes on |
| `take a screenshot of the Dell and show me here` | the picture appears here |
| `send my essay from the MacBook to my phone` | the file goes straight across |
| `send this to my phone` | puts what you copied on the phone's clipboard |
| `what's the battery on my phone` | tells you |
| `find my phone` | it rings, even on silent |
| `lock all my devices` | locks each one |

## Joining

1. Get [Tailscale](https://tailscale.com) (free) on every device and sign in to the same account, or keep them all on the same home Wi-Fi.
2. On a Mac, open Sarathi, go to **Devices** and press **Create**. (You can also start on Windows or the phone.)
3. Press **Add a device**. You get a code like `ABCDE-FGHJK-MNPQR`, and on a Mac a square code your phone's camera can read.
4. On the other device, choose **Join** and type the code. It works once, for 10 minutes.

Only ever join with a code from your own device. **Devices in one account can control each other.** Someone who asks you to type their code is asking to control your phone.

Lost one? Press **Remove** next to its name on any other device.

## Good to know

- The other device must be on and awake, with Sarathi open.
- A locked computer or phone still answers things like battery, and still rings. It won't touch its screen until you unlock it.
- Restarting, shutting down, calling and texting ask you first, wherever you ask from.
- On a Mac, files from other devices go to **Downloads > Sarathi**. They're never opened by themselves, except screenshots you asked for.
- Windows calls out to the others and doesn't listen, so it needs no change to your firewall. If you start the account on Windows, it does listen, and Windows will ask you about that.

## How it's kept safe

There's no server, so nobody else holds your account, not even me. Nothing is sent anywhere but your own devices.

- Each device makes its own key and keeps the private half to itself: encrypted for your Windows user, or in a file only your user can read on a Mac or phone.
- The code holds the first device's address and a secret. Both sides must prove they know the secret before they trust each other's keys. Five wrong tries cancel it.
- Every connection makes fresh keys, checks both devices really are in the account, and encrypts everything. Messages that are changed, repeated or out of order are refused.
- It listens only on your Tailscale or home address, never on the open internet.
- Removing a device tells all the others, and they stop answering it.

It's my own design built from standard parts, and no outside expert has checked it. The code is short, so please read it and [tell me](https://github.com/DevadathanBijunath/sarathi/issues) what you find: [Mac](../app/Link.swift), [Windows](../windows/src/Link.cs), [Android](../android/app/src/main/java/sarathi/phone/Link.java).

<details><summary>For people who want the details</summary>

- TCP port 47821. Each message is a 4-byte big-endian length, then that many bytes.
- Keys are P-256, written as X and Y (64 bytes, base64). A device's id is the first 8 bytes of SHA-256 of its public key, in hex.
- **Connecting:** the caller sends `{"v":1,"from","to","eph"}` and gets `{"eph"}`. With `S(a,b) = SHA256(ECDH x)`, the key is `SHA256(S(static) | S(ephemeral) | "sarathi1" | ephC | ephS | idC | idS)`. HMAC-SHA256 of `c enc`, `c mac`, `s enc` and `s mac` gives the four working keys.
- **Messages:** JSON in AES-256-CBC with a random IV, then HMAC-SHA256 over an 8-byte counter, the IV and the ciphertext. The HMAC is checked first.
- **Joining:** the code is 4 bytes of address, 5 of secret and a 3-bit check, in 15 letters. Both sides prove the secret with an HMAC keyed by PBKDF2-HMAC-SHA256 (60,000 rounds).
- **The device list** is shared by all. The newest entry for a device wins, and a removal counts until that device is added again.

</details>
