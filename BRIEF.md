# Flint: build brief (read all of it before you write code)

Flint is our entry for the **Wildcard** track of Burn The Chat (OpenUI's buildathon, burnthechat.com).
Wildcard is judged on three equal scores: **originality**, **a real demo on the real thing**, and
**audience reaction** ("why would you even do that?"). Deadline: Dec 20, 11:59pm PT. We film it on a
real iPhone 16 tomorrow. Nothing can look like a hackathon project or "AI slop".

## Competition (live leaderboard, 310 entries: 178 application, 89 renderer, 43 wildcard)

Wildcard leaders by votes: a Game Boy over a link cable (373), kui, a Rust OS where a model writes
OpenUI apps on the desktop (282), a Chrome extension that turns pages into manga (214), a CRT
oscilloscope renderer (205), CalmOS on a Kindle (200), a split-screen co-op heist (199), a voice-first
"screenless computer" (174), a MacBook-lid zoom (130). Nobody has a keyboard or an iMessage app.
Our edge: the theme taken literally, in the real chat apps people use, filmed on a real iPhone, and
finished to Apple quality. A half-finished Flint loses to them. Finish everything.

## The idea in one line

**Burn the chat inside the chat.** Flint is an iPhone keyboard (and an iMessage app) that answers
with an interface instead of words. You are in WhatsApp or iMessage, a friend asks "dinner saturday?",
you switch to the Flint keyboard, and the keyboard itself becomes a small app, streamed live from
OpenUI Lang: real places nearby, time chips, a bill split, a poll. You tap. The reply writes itself
in the text field. You hit send. In iMessage, the reply is a live card your friends can tap and vote on.

## Surfaces

1. **Keyboard extension** (`Keyboard/`), the hero. Works in any app.
   - Looks and feels like the iOS system keyboard (same key shapes, materials, light/dark,
     key-press popups, haptics, sounds via `UIDevice.current.playInputClick()`), plus a thin
     **spark bar** on top.
   - Spark bar: shows what Flint can see. The draft in the text field (`textDocumentProxy`), and a
     "Reply to copied message" chip if the pasteboard has text (only read on tap, with Full Access).
     A single Flint button (the spark mark) starts a screen for the draft.
   - Tapping it grows the keyboard (height constraint, animated, ~430pt) and streams a
     `FlintCanvas`. While streaming: a quiet progress state, no spinners-on-spinners.
   - The screen's Reply component shows the reply as it will be sent and updates live as the user
     taps. **Send** replaces the draft in the host text field with the reply text
     (delete the draft via `deleteBackward` and `insertText`), then the keyboard shrinks back.
     The user presses the host app's own send button. We never auto-send.
   - "Back to keys" always one tap away. A refinement line ("make it cheaper") follows up.
   - Without Full Access: keys work, the spark bar explains in one line how to turn it on.
   - Memory limit for keyboards is tight (~70MB). No big images, no web views.
2. **iMessage app** (`Messages/`). Compact mode: a field and 3 suggestions. Expanded: the canvas.
   Send inserts an `MSMessage` in an `MSSession` whose layout is an `MSMessageTemplateLayout`
   (image = snapshot of the card rendered with `ImageRenderer`, caption/subcaption) and whose URL
   carries the `FlintCard` (program + state, compressed, base64url). A recipient who taps it opens
   the same live screen; a vote/choice updates the same session message ("Riya voted 8:30").
3. **App** (`App/`). Onboarding that gets someone to a working keyboard in under a minute
   (Settings > General > Keyboard > Keyboards > Add > Flint > Allow Full Access, with a deep link
   to the app's settings page), a playground where you can try Flint without switching apps
   (a fake chat thread with the keyboard UI embedded), and Settings (API key, model, place label,
   replay mode toggle).

## Engine (FlintKit)

- Model: Claude **`claude-opus-5-5`**, raw HTTPS to `https://api.anthropic.com/v1/messages` with SSE
  streaming (`"stream": true`), headers `x-api-key`, `anthropic-version: 2026-10-21`,
  `anthropic-beta: server-side-fallback-2026-07-01`, body includes `"fallbacks": "default"`,
  `"output_config": {"effort": "low"}`, `max_tokens` 8000. Do NOT send `thinking` or `temperature`.
  Check `stop_reason == "refusal"` and turn it into a friendly failure. Model id is a setting.
- System prompt = generated OpenUI Lang prompt for our library (from `library.specJSON` via
  `@openuidev/lang-core` `generateSystemPrompt`, generated at build time into a bundled resource,
  with a test that fails when the spec changes) + Flint's own rules (short screens that fit a
  keyboard, always end with a Reply, use Monid queries for real places/weather, never invent
  addresses, prices in local currency, etc.) + the `FlintContext`.
- Keys: the app stores the Anthropic and Monid keys in the **shared keychain** (access group via the
  app group `group.dev.aniruddhdubge.flint`) so the extensions can read them. In dev builds the app
  seeds them on first launch from Info.plist keys `FlintDevAnthropicKey` / `FlintDevMonidKey`
  (filled from the gitignored `Config/Secrets.xcconfig`). Never log or commit a key.
- **Monid** (monid.ai, the buildathon's data partner, $1,500 prize for best use): Swift port of the
  read-only tool provider in `/Users/aniruddhdubge/Desktop/openui/openui-fx-monid` (Java). Expose
  `monid_run` etc. as OpenUI tools so screens use `Query("monid_run", {...})` for real places,
  reviews, weather. Per-session budget cap, price check before each run, only read-only endpoints.
- **Replay mode**: record real streams (program chunks with timings + tool results) to JSON
  fixtures, play them back with the same timing. Used for tests, for offline demo, and as a
  fallback if the network fails while filming. Ship 4 recorded scenarios.

## The four demo scenarios (they must be excellent)

1. "dinner saturday? somewhere near indiranagar, not too pricey" → nearby places (Monid, real),
   time chips, headcount, Reply: "Saturday 8:30 at Toit, Indiranagar (~₹1,400 for two) 📍 maps link. In?"
2. "split the goa trip: 18,400 for stays, 6,200 fuel, 4 of us, sam didn't come on day 2"
   → a bill split screen with people, toggles, per-person totals, UPI-friendly Reply.
3. "movie tonight? something funny" → a poll of 3 options with posters/rating/times → in iMessage
   it's a live poll.
4. "can you pick me up from the airport, landing 6:40" (friend's message copied) → flight-aware
   time picker, ETA, Reply "Leaving at 6:10, I'll be at Arrivals gate 4 by 6:50".

## Design: non-negotiable

- It must look like Apple shipped it. Native SwiftUI, SF Pro / SF Rounded only where it earns it,
  system materials, Dynamic Type sizes, light and dark both perfect, 44pt hit targets, haptics on
  choices, spring animations that are quick (response ~0.3), no bouncing for fun.
- **No AI-slop tells**: no purple/blue gradients, no sparkle emoji everywhere, no glowing borders,
  no "✨ AI generated" badges, no glassmorphism soup, no centered-everything, no lorem ipsum, no
  emoji in UI chrome. Copy is plain, short, human ("3 places open Saturday", not "Here are some
  amazing options for you!").
- One accent: Flint orange `#FF5A1F` (spark), used sparingly. Everything else is system colors.
- The spark mark: a simple geometric flint spark (draw it in SwiftUI `Path`, no emoji).
- Content density like Apple Maps cards / Wallet passes. Horizontal scroll for options.
- Streaming should look intentional: components appear in place with a short fade/slide, the
  skeleton of the layout appears first, text grows; never a jumping layout.

## Shared API (already in `Packages/FlintKit/Sources/FlintKit/API/`; do not change signatures without telling the lead)

- `FlintContext`, `FlintSurface`, `FlintOutgoing`, `FlintCard`, `FlintEngine`, `FlintSession`
  (`ask`, `followUp`, `cancel`, `reset`, `open(card)`, `program`, `phase`, `state`, `replyText`).
- `FlintCanvas(session:onSend:)` and `FlintLibrary.library` (Components agent).

## Ownership (stay in your lane; do not edit other lanes' files)

| Lane | Owns |
|---|---|
| Engine | `Packages/FlintKit/Sources/FlintKit/Engine/`, `Monid/`, `Resources/`, `Package.swift`, `scripts/`, engine tests |
| Components | `Packages/FlintKit/Sources/FlintKit/Components/`, `Theme/`, fixtures for previews, component tests |
| Keyboard | `Keyboard/` |
| Messages | `Messages/` |
| App | `App/`, `README.md`, `docs/` |
| Brand | `Brand/` (logo sources, exports, scripts), `Packages/FlintKit/Sources/FlintKit/Theme/Brand.swift` + `SparkMark.swift` |
| Review | read-only everywhere; writes only `docs/review/` |
| Lead | `project.yml`, `Config/`, `API/`, `BRIEF.md`, git commits |

If you need a change outside your lane (e.g. an Info.plist key, entitlement, new API), write it in
your final report; the lead applies it. Do not run `git commit`; the lead commits.

## Design references (read before any UI work)

- `/Users/aniruddhdubge/.claude/skills/apple-design/` (SKILL.md and references): Apple's motion,
  materials, typography, restraint.
- `/Users/aniruddhdubge/.claude/skills/emil-design-eng/` : polish details, animation decisions.
- Apple Human Interface Guidelines for custom keyboards and iMessage apps.

## Building

- Regenerate the project only if the lead tells you to; it is `xcodegen generate` from `project.yml`.
- Build with your own derived data so lanes don't block each other:
  `xcodebuild -project Flint.xcodeproj -scheme Flint -destination 'platform=iOS Simulator,id=<your sim>' -derivedDataPath build/<lane> -skipMacroValidation -skipPackagePluginValidation build`
- Package tests: `cd Packages/FlintKit && swift test` (or xcodebuild test on the FlintKit scheme
  for iOS-only code).
- Simulators (iOS 18.5): Main F42218FC-DDF5-4607-A5DE-1F4327D38B73, Components
  C72233C1-ED9C-466D-BEC9-FA2F7DC5FD35, Keyboard B1805ECD-DF5E-4CE1-AD46-2FC18C903180, Messages
  6227A6E4-0528-44DE-AE11-20CAD91BECC6, App FBF310BD-0C78-489A-A531-DC9431DDEF9B.
- Look at your work. Take simulator screenshots (`xcrun simctl io <sim> screenshot <file>`) and
  read them, in light and dark, and fix what looks off. A screen you have not looked at is not done.
- OpenUI Swift SDK source and README (for API questions):
  `/private/tmp/claude-501/-Users-aniruddhdubge-Desktop-openui/8c092b7b-eebe-45c5-af03-5bdd38fd9fc2/scratchpad/openui-src/packages/swift-lang`
  and the official components for reference in `.../openui-src/packages/libraries/intelligent-ui-swift`.
  The OpenUI Lang spec is in `.../openui-src/spec`.
