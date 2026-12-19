# Flint

**The keyboard is the app.**

Flint is an iOS custom keyboard and iMessage app that answers with live interfaces instead of walls of text. Switch to Flint inside WhatsApp, Messages, or any chat app, tap the spark, and choose real places nearby, check a rain forecast, split a villa bill, or run a dinner poll — right where your keys live. As you tap, the reply writes itself in the chat app's text field.

## Demo

<!-- Media filled before submission -->
- Demo video: _placeholder — link added before submission_
- Strike loop (12s): _placeholder — `Brand/video/` clip added before submission_
- Screenshots (Keyboard, iMessage poll, App): _placeholder — images added before submission_

## Live data with Monid

Flint uses [Monid](https://monid.ai) as its read-only data provider so screens work with real facts instead of invented names or weather guesses.

- **What it fetches:**
  - Nearby places, ratings, relative price tier, Maps links, and Saturday hours (`crawl4ai /google/maps-places`)
  - Place reviews (`crawl4ai /google/maps-reviews`)
  - Multi-day precipitation and temperature forecasts (`crawl4ai /open-meteo/forecast`)
  - Movie suggestions and ratings (`litescrape /google-play/movies`)
- **Cost per screen and budget:** Every `monid_run` call inspects the endpoint first, verifies it is read-only, quotes the price upfront, and enforces a hard **$0.05 per-screen budget cap** (`ScreenBudget` in `Packages/FlintKit/Sources/FlintKit/Monid/`). Typical dinner or forecast screens cost between **$0.001 and $0.01**.
- **Transparent receipts:** Open **Settings > Last request** in the Flint app to inspect the exact text sent, every Monid tool called, and the USD cost billed for the last screen.

## How it works

1. **Streamed OpenUI Lang from Claude.** Tapping the spark sends your draft (and any message you explicitly choose to quote) to Claude (`claude-opus-5-5` by default) over HTTPS SSE, streaming an OpenUI Lang program.
2. **Native SwiftUI rendering.** `FlintCanvas` renders the streamed program natively with the OpenUI Swift SDK (`OpenUIView`, `OpenUIState`) and Flint's keyboard-sized component library.
3. **Two surfaces.**
   - **Keyboard extension:** Transforms from a native iOS keyboard into a compact OpenUI canvas. Choosing options mirrors the composed reply into the host app's text field.
   - **iMessage app:** Sends an interactive `MSMessage` card carrying the compressed `FlintCard` program and vote state so a group can vote and lock a plan.

## What Flint is (and isn't)

- **Instant starters are bundled.** The three zero-wait starters (`Late`, `When`, `Split`) are hand-written OpenUI Lang programs shipped inside the app and drawn by the same native renderer with no network call. Everything else is generated live by Claude.
- **iMessage votes need Flint installed.** Polls run over Apple's `MSSession` (each vote replaces the previous bubble with an updated card image and tally; there is no backend server). Recipients with Flint installed can tap to vote and lock a plan; everyone else still sees the rendered card image and caption.
- **Flint never sends for you.** On the keyboard, Flint only writes into the host text field — you always press WhatsApp's or Messages' own send button.
- **Only on tap.** Nothing is sent while you type. Flint reads your draft only when you tap the spark, and reads the pasteboard only when you tap the copied-message chip.

## Privacy

- Keystrokes are never logged, stored, or transmitted.
- No speculative prefetch while typing.
- Style samples from **Settings > How you text** stay in the local app group and are never sent to Monid.
- Recent screens (up to 3) stay on device in the app group, expire after 24 hours, and can be cleared anytime in Settings.
- API keys live in the device Keychain under the shared app group (`group.dev.aniruddhdubge.flint`) and are never logged or committed.
- Location uses a rough area label you enter in Settings (for example, `Indiranagar, Bengaluru`). Flint never requests GPS.

## Install

Requirements: macOS with Xcode 27, an iPhone running iOS 17 or later, an Anthropic API key, and a Monid API key for live lookups.

1. Clone the repository and open `Flint.xcodeproj` in Xcode 27.
2. Select your Apple Development team under **Signing & Capabilities** for the `Flint`, `FlintKeyboard`, and `FlintMessages` targets.
3. Copy the example secrets file and add your keys:

   ```bash
   cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig
   ```

   Set `FLINT_ANTHROPIC_API_KEY` and `FLINT_MONID_API_KEY` in `Config/Secrets.xcconfig` (Debug builds seed them on first launch), or enter them directly in **Settings**.
4. Build and run the `Flint` scheme on your iPhone.
5. Enable the keyboard on device:
   - Open **Settings > General > Keyboard > Keyboards > Add New Keyboard > Flint**.
   - Tap **Flint** and turn on **Allow Full Access**.
6. Switch to Flint from any text field with the globe key, or test offline in the app's **Playground** (enable **Replay mode** in Settings to play recorded streams without network calls).

## Repository layout

```text
App/                  Containing SwiftUI app (launch intro, onboarding, playground, settings)
Keyboard/             iOS custom keyboard extension (keys, spark bar, live mirror, canvas)
Messages/             iMessage extension (compact starters, live voting MSMessage cards)
Packages/FlintKit/    Shared Swift package (API contracts, Claude engine, Monid tools, components)
Config/               Info.plists, entitlements, and xcconfig templates
Brand/                Mark, launch vector, strike sound, app icons, and video kit
project.yml           XcodeGen specification
```

## License

MIT. See [LICENSE](LICENSE).
