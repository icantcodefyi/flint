# Flint: OpenUI inside apps that never asked for it

A keyboard is the one thing iOS lets you put inside every other app's text field. So ours stops typing and becomes a live OpenUI screen, right under whatever text field you are in: Messages, Apple Maps, or any other app.

**The keyboard is the app.**

![In Messages, a tap on the spark turns the Flint keys into real restaurants, and each pick rewrites the reply](Brand/readme/hero.gif)

[Watch the 28-second film](Brand/readme/flint-launch.mp4)

![Messages in dark mode, Apple Maps and Messages in light mode, each with Flint open under its text field](Brand/readme/grid.png)

None of these apps shipped a line of code for this.

430 pt tall · no web view · no server of ours · four Monid lookups · $0.05 hard cap per screen

Built for [Burn The Chat](https://burnthechat.com), OpenUI's buildathon. Wildcard track, and Best Use of Monid.

## Is it real?

| Claim | Truth |
|---|---|
| The film | Captured in the iOS Simulator with live Claude and Monid requests and Replay mode off. Sped-up waits are labelled on screen with their speed. |
| Generated or bundled | `Late`, `When` and `Split` are hand-written OpenUI Lang programs bundled with the app, drawn by the same renderer with no network call. Every other screen streams live from Claude. |
| iMessage votes | Each vote is a new message in one `MSSession`. Voters need Flint on their own phone; everyone else sees the card image and caption. The voting shot in the video is from the iOS Simulator's two-person test conversation and is labelled on screen. |
| Try it | There is no TestFlight build. Build from source in three steps. The in-app Playground runs recorded streams in Replay mode and needs no API keys. |

## Try it

1. Clone, copy the secrets file, generate the project.
2. Run the `Flint` scheme on an iPhone.
3. Add the Flint keyboard and allow Full Access.

Details are in [Build from source](#build-from-source). With no keys at all, open the Playground tab: it plays recorded streams through the same renderer.

## What happens when you tap the spark

1. You are in a chat with a draft in the text field, for example `dinner saturday?`. You tap the spark on the bar above the keys.
2. The keycaps slide together and become the outline of the screen. Claude streams an OpenUI Lang program and the components fill in as it arrives.
3. Real places, forecasts and movies come from Monid through `Query` statements in that program.
4. You tap a place, a time, a headcount. Each tap rewrites the reply in the host app's own text field.
5. You press the host app's send button. Flint never does.

In a search field, such as Apple Maps, the reply is a bare query (`Toit, Indiranagar`) instead of a message.

Copy a friend's message and a chip appears on the bar. Tap it and Flint answers that message. The pasteboard is read only on that tap.

## Live data with Monid

Flint uses [Monid](https://monid.ai) as its only data source, so a screen shows real places and real weather instead of invented ones.

The generated program gets three tools:

| Tool | What it does |
|---|---|
| `monid_discover` | Finds endpoints for a question. Endpoints that are down, not read-only, or priced above the remaining budget are hidden. |
| `monid_inspect` | Returns an endpoint's fields, price and whether it is read-only. |
| `monid_run` | Inspects the endpoint again, quotes the price for the exact input, reserves it from the budget, and only then runs it with that amount as the maximum cost. |

Four lookups are written into the prompt by name:

| Endpoint | Used for |
|---|---|
| `crawl4ai /google/maps-places` | Nearby places, ratings, price tier, Maps links, Saturday hours |
| `crawl4ai /google/maps-reviews` | Reviews for a place |
| `crawl4ai /open-meteo/forecast` | Multi-day rain and temperature |
| `litescrape /google-play/movies` | Movie suggestions and ratings |

Three rules are enforced in code, not in the prompt:

- **A price check before every run.** If the price cannot be quoted from the endpoint's pricing, the run is refused.
- **A $0.05 budget per screen.** `ScreenBudget` in `Packages/FlintKit/Sources/FlintKit/Monid/MonidPricing.swift` cannot be raised above that.
- **Read-only endpoints only.** Anything that declares side effects, or whose name or tags suggest sending, buying or writing, is refused. `POST` is allowed only for a short list of known lookups.

A card received in iMessage never triggers a paid lookup. It opens with the results that were embedded when it was made.

**The receipt.** Open **Settings > Last request** in the Flint app to see the exact text sent to Claude, each Monid tool that was called, and the cost in USD for that screen.

![Settings in the Flint app, showing What Flint sends and the Last request receipt](Brand/readme/settings.png)

## Polls in iMessage

In Messages, the reply is a card. Flint inserts an `MSMessage` whose image is a snapshot of the screen and whose URL carries the compressed OpenUI Lang program and its vote state. A friend with Flint taps the bubble, votes, and their vote is staged as an update in the same `MSSession`. The sender can lock the result into a plan.

Flint only inserts into the compose field. Every poll, vote and lock is sent by pressing the Messages send arrow. There is no backend.

![A dinner time poll as an iMessage bubble](Brand/readme/poll.png)

## How it is built

- **Claude streams OpenUI Lang.** One HTTPS request to the Messages API with server-sent events. The model is `claude-opus-5-5` by default and can be changed in Settings.
- **The official OpenUI Swift SDK renders it.** `FlintCanvas` hosts the SDK's `OpenUIView` with a library of keyboard-sized SwiftUI components. No web view anywhere.
- **Sums are code.** Bill splits are computed by functions in the component library. The model does not write the totals.
- **The mirror is careful.** The keyboard replaces only text it wrote itself, in the same field it started in. If the field changes, it stops.

```text
Packages/FlintKit/    Shared Swift package
  API/                Context, session and card types shared by all three targets
  Engine/             Claude streaming, prompt, replay, recents, receipts
  Monid/              Discover, inspect, run; pricing and the screen budget
  Components/         The OpenUI component library and FlintCanvas
  Theme/              Colours, styles, haptics, the spark mark
App/                  Flint: onboarding, Playground, Settings
Keyboard/             FlintKeyboard: keys, spark bar, keys-to-screen transition, live mirror
Messages/             FlintMessages: starters and poll cards
Config/               Info.plists, entitlements, xcconfig files
project.yml           XcodeGen specification
```

Three targets: the `Flint` app, the `FlintKeyboard` extension and the `FlintMessages` extension. They share settings and keys through one app group.

## Privacy

This matches **Settings > What Flint sends** in the app.

**Claude, when you tap the spark**

- Your request and draft
- A copied message, only if you tap it
- The app you are in, your language, time zone and the time
- Your area, as the rough label you typed in Settings
- Up to three "How you text" samples
- On follow-ups, earlier turns and your choices, up to 12 turns

**Monid, for live places, weather and movies**

- Lookup details only, such as "restaurants near Indiranagar"
- Never your chat text

**On this iPhone only**

- Recent screens, up to three, kept for 24 hours
- The last request receipt
- Your "How you text" samples
- Your settings

Nothing is sent while you type. Flint reads your draft only when you tap the spark, and it never presses send. API keys are stored in the Keychain and are never logged. Flint does not ask for your location.

## Build from source

You need a Mac with Xcode 27, [XcodeGen](https://github.com/yonaskolb/XcodeGen), and an iPhone on iOS 17 or later. For live screens you also need an Anthropic API key and a Monid API key.

```bash
git clone https://github.com/icantcodefyi/flint.git && cd flint
cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig
xcodegen generate
```

1. **Keys.** Set `FLINT_ANTHROPIC_API_KEY` and `FLINT_MONID_API_KEY` in `Config/Secrets.xcconfig`. The file is gitignored and read by Debug builds only, which copy the keys into the Keychain on first launch. You can also leave it empty and paste keys into Settings in the app.
2. **Signing.** Open `Flint.xcodeproj`, choose your personal team for the `Flint`, `FlintKeyboard` and `FlintMessages` targets, and run the `Flint` scheme on your iPhone. Bundle identifiers and the app group must be unique to your team, so replace `dev.aniruddhdubge` with your own prefix across the repository and run `xcodegen generate` again.
3. **Keyboard.** On the phone, open **Settings > General > Keyboard > Keyboards > Add New Keyboard** and choose **Flint**. Tap **Flint** in the list and turn on **Allow Full Access**. Without it the keys still type, but the spark cannot reach the network.

Switch to Flint with the globe key in any text field.

**Without keys.** The Playground in the app uses recorded streams when Replay mode is on, or when no Anthropic key is saved. Five recordings ship with the app: dinner, split, movie, airport and rain.

Package tests: `cd Packages/FlintKit && swift test`.

## License

MIT. See [LICENSE](LICENSE).

## Credits

- The keyboard is based on [Hex](https://github.com/anomalyco/hex) by anomalyco, MIT. Its licence is in [ThirdParty/Hex](ThirdParty/Hex).
- Film music: "Origami" by Scott Buckley – released under CC-BY 4.0. [www.scottbuckley.com.au](https://www.scottbuckley.com.au)
- Film sound effects: Kenney Interface Sounds (CC0) and "Short air pass" by Joseph Sardin, BigSoundBank (CC0).
