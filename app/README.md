# iPhone app

GitHub builds the app on a Mac, so you don't need one. Each release has
`HandheldAssistant.ipa`, unsigned. To install it from Windows with a free Apple ID:

1. Install iTunes and iCloud **from Apple's website** (not the Microsoft Store), then
   [Sideloadly](https://sideloadly.io).
2. Download `HandheldAssistant.ipa` from the newest release.
3. Connect the iPhone by USB and tap **Trust**. Drag the file into Sideloadly, enter your
   Apple ID and press **Start**. Sideloadly is a third-party tool that signs in to Apple with
   that ID; a separate Apple ID keeps your main one out of it.
4. On the iPhone: **Settings → General → VPN & Device Management**, trust your Apple ID.
   Then **Settings → Privacy & Security → Developer Mode**, turn it on and restart.

A free Apple ID signs for **7 days**. Install again with the same Apple ID to renew; the
recordings and settings stay.

If the update screen doesn't see the display's version after its firmware changed, turn
Bluetooth off and on once in Settings: iOS remembers a device's old services.

---

# iPhone app — draft (v0.2, not compiled yet)

SwiftUI + CoreBluetooth. **This draft was written without Xcode and has not been
built.** Expect a few compile fixes on first open. It shows the shape of the app and
the protocol, not a finished product.

## What it does

1. Connects to the EE04 (`HA-Meeting`) as a BLE central; reconnects on its own.
2. Receives audio packets the display relays from the remote, decodes IMA-ADPCM,
   and writes one WAV per push-to-talk clip or meeting (`IMADecoder.swift`).
3. Transcribes a clip on the phone (Apple Speech, `ar-EG` by default) and sends the
   text to the hub; meetings, or everything if *Transcribe on the hub* is on, go to
   the hub as WAV (`/api/audio`, faster-whisper).
4. The hub's Claude call turns text into tasks / events / meeting notes.
5. Shows the last clip (what was heard and what was done), meeting notes whose action
   items you accept with *Add*, a preview of the e-ink, and whether the remote, hub and
   Claude connector are reachable. The layout follows the mockup:
   https://claude.ai/artifact/8LNvmmoVoVx7UKrCksDcA3 (private to its owner).
6. Every 30 s (and on pull-to-refresh) it syncs from the hub, so changes Claude made
   through the connector appear here, and pushes the Today screen to the display
   **only when its text changed** (each push is a visible e-ink refresh).

## Set up in Xcode

1. New project → iOS App, SwiftUI, name *HandheldAssistant*, iOS 17+.
2. Delete the generated `ContentView.swift`, add every file in `HandheldAssistant/`.
3. Target → Signing: your personal team (free Apple ID works for your own phone,
   re-sign every 7 days; a paid developer account removes that).
4. Target → Info, add:
   - `NSBluetoothAlwaysUsageDescription` — "Talks to your desk display."
   - `NSSpeechRecognitionUsageDescription` — "Turns your voice notes into tasks."
5. Target → Signing & Capabilities → **Background Modes** → *Uses Bluetooth LE accessories*.
6. Run on the phone (the simulator has no Bluetooth). In the *Device* tab set the hub
   URL (e.g. `http://raspberrypi.local:8787/`) and the `HUB_TOKEN`, then Save.

Plain `http://` to a LAN address needs an App Transport Security exception
(`NSAppTransportSecurity` → `NSAllowsLocalNetworking = YES`). With the hub behind a
Cloudflare/Tailscale HTTPS address you don't need it, and the app also works away from home.

## Known limits / open questions

| Item | Status |
|---|---|
| Egyptian Arabic and mixed speech | **Unproven** with Apple Speech and Whisper. Bench Stage 16 measures both on your own clips. |
| Background | iOS keeps a BLE central alive in the background and relaunches it for BLE events (state restoration is wired up), but it can be suspended; the display's 8 min PSRAM backlog covers gaps. Test a full meeting with the phone locked. |
| Long meetings | Apple's file recogniser is meant for short audio, so meetings go to the hub. A 1 h meeting is ~115 MB of WAV; the next version should upload in 5 min chunks or send the ADPCM (4x smaller). |
| Token storage | `UserDefaults` in the draft; move to the Keychain. |
| Arabic on the e-ink | The display's current fonts are Latin-only and show `?` for Arabic. Needs a font with Arabic glyphs and shaping (open question in docs/spec.md). |

## Files

| File | |
|---|---|
| `HandheldAssistantApp.swift` | app entry |
| `ContentView.swift` | Today (last clip, pin, calendar, tasks), Meetings (live banner, notes, action items), Device (e-ink preview, links, hub, connector, log) |
| `DisplayLink.swift` | CoreBluetooth central for the EE04: audio, status, start/stop, screen push |
| `IMADecoder.swift` | packet decode, gap fill, WAV writer |
| `Transcriber.swift` | Apple Speech on a WAV file |
| `HubClient.swift` | REST client + `AppModel` (glue) |
| `Models.swift` | data types, Today screen text format |
