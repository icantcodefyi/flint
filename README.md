# Flint

An iOS custom keyboard and iMessage app that answers with live interfaces instead of text.
Switch to Flint in any chat app, tap the spark, and choose places, split a bill, or run a poll straight from your keyboard.

## Demo

<!-- Media filled by project lead before submission -->
- Demo video: _coming soon_
- Screenshots: _coming soon_

## How it works

1. **Streamed OpenUI Lang from Claude.** When you tap the spark in the keyboard or iMessage app, Flint sends your draft (and any message you explicitly choose to reply to) to Claude (`claude-opus-5-5` by default) over HTTPS SSE, streaming an OpenUI Lang program.
2. **Native rendering with the OpenUI Swift SDK.** `FlintCanvas` renders the streamed program natively in SwiftUI using the official OpenUI Swift SDK (`OpenUIView`, `OpenUIState`) and Flint's own compact component library built for keyboard height.
3. **Real-world data with Monid.** Screens query Monid (`monid.ai`) through read-only OpenUI tools for live nearby places, reviews, and local context, with per-session budget caps and price checks before each run.
4. **Two native surfaces.** In the custom keyboard, tapping Send writes the live-composed reply into the host app's text field and shrinks back to keys (Flint never auto-sends). In iMessage, sending inserts an interactive `MSMessage` carrying the compressed `FlintCard` so recipients can tap and update the same live card.

## Install

Requirements: macOS with Xcode 27, an iPhone running iOS 17 or later, and an Anthropic API key (plus a Monid API key for live place lookups).

1. Clone the repository and open `Flint.xcodeproj` in Xcode 27.
2. Select your Apple Development team under Signing & Capabilities for the `Flint`, `FlintKeyboard`, and `FlintMessages` targets.
3. Copy the example secrets file and add your keys:

   ```bash
   cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig
   ```

   Edit `Config/Secrets.xcconfig` with `FLINT_ANTHROPIC_API_KEY` and `FLINT_MONID_API_KEY` (or enter them later inside the app's Settings screen).
4. Build and run the `Flint` scheme on your iPhone.
5. Enable the keyboard on device:
   - Open **Settings > General > Keyboard > Keyboards > Add New Keyboard > Flint**.
   - Tap **Flint** in the list and turn on **Allow Full Access**.
6. Switch to Flint from any text field using the globe key, or try it inside the app's Playground. Replay mode in Settings plays recorded streams offline without network calls.

## Privacy

Only the text you choose to send when you tap the spark leaves your phone. Keystrokes are never recorded, stored, or transmitted. Copy-to-reply reads the pasteboard only when you explicitly tap it. API keys are stored in the device Keychain under the shared app group and are never logged or committed. Location uses a rough area label you type in Settings; Flint never requests GPS.

## Repository layout

```text
App/                  Containing SwiftUI app (onboarding, playground, settings, assets)
Keyboard/             iOS custom keyboard extension (keys, spark bar, live canvas)
Messages/             iMessage extension (compact bar, live MSMessage cards)
Packages/FlintKit/    Shared Swift package (API contracts, Claude engine, Monid tools, components)
Config/               Info.plists, entitlements, and xcconfig templates
Brand/                Mark and app icon sources and exports
project.yml           XcodeGen specification
```

## License

MIT. See [LICENSE](LICENSE).
