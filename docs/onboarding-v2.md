# Onboarding v2

Spec for Neon. Written Dec 19, 2026. Replaces the three steps in `App/Onboarding/OnboardingFlowView.swift`.

The owner's feedback from a real iPhone: "the onboarding is so text heavy, can we make it very simple for even a dumb person to understand", and, about the keyboard, "take example from hex".

Today's flow asks a new person to read about 190 words across three screens. This one asks for 45, and every screen can be understood with the words covered up.

## 1. What changes

| | Today | v2 |
|---|---|---|
| Screens | 3, each scrolls | 3, none scroll |
| Words a person must read | about 190 | about 45 |
| Controls per screen | up to 6 | 1 button, plus `Skip` |
| Setup instructions | The long `Settings > General > Keyboard...` path as text | A looping 3-tap picture of the page the button opens |
| Knowing setup is done | Person comes back and taps `Continue to Try It` | The app notices and moves on by itself |
| Try it | Starter chips and an in-app canvas; the real keyboard is optional | The real Flint keyboard, in a real text field, ending on send |

## 2. Research

### What "Hex" is

**Hex is the open-source voice dictation app by Kit Langton, now published by Anomaly** ([anoma.ly/hex](https://anoma.ly/hex/), [github.com/anomalyco/hex](https://github.com/anomalyco/hex), 11k stars, MIT). It began on the Mac ("Hold Option, say what you mean") and now ships an iPhone app whose main surface is a custom keyboard with a "Hex key".

Confidence: high that this is the Hex the owner means. It is the only notable app of that name with an iPhone keyboard, it is well known among developers, its iPhone keyboard work is recent (October to December 2026), and it faces the same problem as Flint: a keyboard that needs Full Access and has to send people to Settings. No other "Hex" keyboard app or library came up in search. The owner's remark was "about the keyboard", so it may cover the keyboard's look as well as its setup; both are listed below.

Hex's iPhone source is public, so the points below are read from its code and its own design doc ([`ios/docs/onboarding-and-setup.md`](https://github.com/anomalyco/hex/blob/dev/ios/docs/onboarding-and-setup.md), `ios/HEXMobile/Onboarding.swift`, [PR 599](https://github.com/anomalyco/hex/pull/599), [PR 609](https://github.com/anomalyco/hex/pull/609)), not guessed from screenshots.

**What Flint should borrow from Hex**

1. **A demo that plays by itself.** Hex's second page, "With Hex", shows a chat bubble ("Are you near the store? Could you grab some milk?") and a reply being dictated, then moves on without a tap. Flint's screen 1 does the same with the spark.
2. **One short promise at the permission step, in place of a privacy essay.** Hex's whole explanation is one line: "Hex listens only after you tap the Hex key." Flint's equivalent is in section 5.
3. **Open the app's own page in Settings and show the short path.** Hex opens `UIApplication.openSettingsURLString`, which lands on Settings › Apps › Hex, and prints only `Keyboards › Hex Keyboard › Allow Full Access`. The long `General › Keyboard › Keyboards › Add New Keyboard` path is hidden behind a "Don't see Keyboards?" link.
4. **Live status that completes by itself.** A finished row "shows only its check, and the page moves on once both are done." The keyboard reports Full Access to the App Group and posts a Darwin notification so the app updates at once.
5. **Say "not confirmed yet", never guess.** iOS reports Full Access only inside the keyboard. Until the keyboard has run once, Hex says "Not confirmed yet. Switch to Hex below to confirm." and focuses a text field. Flint has the same blind spot today and hides it.
6. **A practice page that keeps the keyboard up and reacts to mistakes.** Hex's "Your turn" page finishes only when the real keyboard has produced text. If the wrong keyboard is up after 2 seconds it says: "Don't see the Hex key? Tap [globe] until the Hex keyboard appears."
7. **Quiet motion.** Parts rise 8 pt on a 0.34 s spring with no bounce, 0.05 s apart, and leave on 0.26 s. Under Reduce Motion they fade.
8. **For the keyboard itself (outside this spec, noted for the keyboard lane):** Hex's keyboard has a clear root so the system keyboard backdrop shows through, follows the host field's light or dark appearance, and keeps 12 pt side and 10 pt top insets so nothing touches the rounded container on iOS 26. Without Full Access it still types normally and shows its notice only after the person taps the Hex key.

Where Flint should not copy Hex: Hex has six onboarding pages because it must also get the microphone and download a speech model. Flint has neither, so three screens are enough.

### How other keyboards do it

- **Wispr Flow.** A single `Go to Settings` button, then "Flow detects these changes when you return." Its help page says the button "opens Settings directly at Apps ▸ Wispr Flow", and that the setup step "finishes only when the keyboard is added ... and Full Access is on." ([setup](https://docs.wisprflow.ai/articles/7453988911-set-up-the-flow-keyboard-on-iphone), [Settings link](https://docs.wisprflow.ai/articles/6269634092-adapting-to-ios-26-4))
- **Gboard.** Explains Full Access in one sentence that names what is sent and what is not: "Your searches will be sent to Google, but nothing else will be shared." ([Google support](https://support.google.com/gboard/answer/6380730?co=GENIE.Platform%3DiOS))
- **SwiftKey.** Speaks to Apple's alarming system alert directly: the warning "is there to make sure you are aware of what is technically possible." ([Microsoft support](https://support.microsoft.com/en-us/topic/72d7fb5e-76fd-4554-bc93-52c238958799))
- **Grammarly and Bitmoji.** I could not load a current first-party page describing their iPhone setup screens, so nothing here relies on them.

### Apple and usability research

- Apple HIG, [Onboarding](https://developer.apple.com/design/human-interface-guidelines/onboarding): "Teach through interactivity." A prerequisite flow should be "a brief, enjoyable experience that doesn't require people to memorize a lot of information." "Postpone nonessential setup flows or customization steps." Onboarding is the place to "show people why your app or game needs their permission and the benefits of granting it."
- Apple, [Configuring open access for a custom keyboard](https://developer.apple.com/documentation/uikit/configuring-open-access-for-a-custom-keyboard): people do not want keystrokes "used for purposes that aren't obvious to them"; "the burden is on you to explain and demonstrate the benefit."
- Apple, WWDC21 [Discoverable design](https://developer.apple.com/videos/play/wwdc2021/10126/): favours learning by doing over a multi-step tutorial.
- Nielsen Norman Group, [Mobile-App Onboarding](https://www.nngroup.com/articles/mobile-app-onboarding/): "Avoid feature-promotion onboarding at first launch." Instructions should be "brief, optional, and should only highlight the minimum that users need to know."

### Five principles this spec follows

1. **Show the thing happening.** One loop per screen; the words are a caption, not the lesson. (HIG; Hex's demo page)
2. **Learn by doing it once, for real.** The last screen is the real keyboard in a real field. (HIG "Teach through interactivity"; WWDC21; Hex's "Your turn")
3. **Take people to the exact page and show only the taps on it.** (Hex; Wispr Flow)
4. **Notice when it is done.** Never make a person report their own progress. (Hex; Wispr Flow)
5. **One honest sentence where the permission is asked.** Name what is sent and when. (Apple open access guidance; Gboard; Hex)

## 3. The flow

```
Launch intro (unchanged, 0.6 s)
  1  See it      autoplaying demo            [ Turn on Flint ]
  2  Turn it on  3-tap Settings guide        [ Open Settings ]   advances by itself
  3  Try it      real keyboard, real field   send arrow          ends in the Playground
```

Rules for all three screens:

- No `ScrollView`. Everything fits on an iPhone SE (375 x 667 pt) at the default text size. At accessibility text sizes the visual shrinks first (see each screen).
- One headline, one optional sub-line, one button. `Skip` in the top bar is the only other control and appears on screens 2 and 3.
- No emoji, no gradients, no illustrations of people, no SF Symbol used as decoration. Colours: `AppTheme.accent` (Flint orange `#FF5A1F`), `Brand.stone`, `Brand.chalk`, and system label, fill, separator and background colours. Font: system (SF Pro) text styles only.
- Both appearances. Dynamic Type through `.accessibility3`.

### Shared layout

| Part | Spec |
|---|---|
| Background | `Color(.systemBackground)` on all three screens (today screens 2 and 3 switch to grouped grey; stop doing that) |
| Top bar | Height 44, horizontal padding 20. Leading: `Brand.Lockup(fontSize: 18).fixedSize()` on every screen. Centre: three progress capsules, as today (6 pt high, current one 20 pt wide, others 6 pt, 6 pt apart, filled `AppTheme.accent` up to the current step, `Color(.systemFill)` after). Trailing: `Skip`, `.subheadline`, `.secondary`, 44 x 44 hit area, screens 2 and 3 only. |
| Visual | Centred, fills the space between top bar and text. Corner radius 20 continuous, hairline `Color(.separator).opacity(0.45)` at 0.75 pt, as the demo card has today. |
| Headline | `.title.weight(.bold)`, tracking -0.4, `.primary`, centred, up to 2 lines, `minimumScaleFactor(0.8)`. 24 pt below the visual. |
| Sub-line | `.body`, `.secondary`, centred, up to 2 lines. 8 pt below the headline. |
| Button | Full width less 20 pt margins, height 50, corner radius 14 continuous, fill `AppTheme.accent`, label `.headline.weight(.semibold)` in `FlintTheme.onAccent` (stone on orange; today's white label is about 3:1 and fails contrast). `FlintPressButtonStyle()`. 16 pt above the bottom safe area. No divider above it. |
| Back | Removed. Three screens do not need it, and screen 2 is reachable again from Settings. |

### Motion tokens

Add to `AppTheme`. All springs have no bounce. Nothing overshoots.

| Token | Value | Used for |
|---|---|---|
| `spring` (exists) | `.spring(response: 0.30, dampingFraction: 1.0)` | Screen changes, state changes |
| `quickSpring` (exists) | `.spring(response: 0.22, dampingFraction: 1.0)` | Presses, toggles, the progress capsules |
| `enter` (new) | `.spring(duration: 0.34, bounce: 0)` | Parts arriving on a screen |
| `exit` (new) | `.spring(duration: 0.26, bounce: 0)` | Parts leaving |
| Stagger | 0.05 s between visual, headline, sub-line, button; each rises 8 pt and fades in | Every screen's arrival |
| Screen change | Old screen: opacity to 0 and x -16 on `exit`. New screen: staggered arrival. | 1 to 2, 2 to 3 |
| Tap dot | 28 pt circle, `Color.primary.opacity(0.18)`; appears at scale 0.6, grows to 1.0 in 0.12 s `easeOut`, holds 0.10 s, fades in 0.20 s | The simulated finger in both loops |

Reduce Motion: no offsets, no scale, no tap-dot growth. Screen changes are a 0.2 s opacity fade. Loops are replaced by the still frames named in each screen.

Haptics: `.light` impact on each button press (as today), `.success` notification once when setup completes and once when the try-it message is sent.

## 4. Screen 1: See it

**Purpose:** the person watches a draft become a screen and a pick become a reply, with no reading.

| | |
|---|---|
| Headline | `Type it. Tap the spark.` |
| Sub-line | `Your keyboard turns into real places and times.` |
| Button | `Turn on Flint` → screen 2. If `status.isFullyReady` is already true, go to screen 3. |
| Skip | Not shown |

**Visual: `LiveKeyboardDemoView`, simplified.** Keep the replay-driven `FlintCanvas`; it is the real renderer and that matters. Change:

- Remove the header row (`Riya` and the stage caption `Tap spark to preview` / `Live OpenUI screen` / `Reply ready to send`).
- Remove the quoted prompt text and the `Flint` / `Keys` label from the spark bar. The bar shows a mini text field on the left (capsule, `Color(.tertiarySystemGroupedBackground)`, height 30) and the spark alone on the right in a 30 pt circle, matching the real `SparkBarView` layout.
- The loop no longer stops for good when touched. Touching the canvas pauses the loop; it resumes 4 s after the last touch.

Loop, 9.0 s, then repeat:

| Time | What happens |
|---|---|
| 0.0 | Incoming bubble `dinner saturday?` is showing. Field empty. Keys showing. |
| 0.4 to 1.5 | `dinner saturday?` types into the mini field, one character per 0.07 s |
| 1.9 | Tap dot on the spark; spark scales to 0.94 and back on `quickSpring`; the orange strike line crosses the bar in 0.25 s `easeOut` |
| 2.1 | Keys fade out, canvas appears: opacity plus scale from 0.98, anchored top, on `spring` |
| 2.1 to 4.6 | The recorded dinner screen streams in (existing behaviour) |
| 5.0 | Tap dot on the first place card (cosmetic: centred horizontally, 30% down the canvas) |
| 5.3 | The mini field's text is replaced by the reply (`session.replyText`, else the existing fallback), cross-fading over 0.2 s |
| 6.3 | Tap dot on a send arrow at the right end of the mini field (22 pt circle, `AppTheme.accent`, `arrow.up` in `FlintTheme.onAccent`) |
| 6.5 | Outgoing bubble rises from the bottom with opacity, on `spring`; field clears; canvas returns to keys |
| 6.5 to 9.0 | Hold, then outgoing bubble fades out in 0.3 s and the loop restarts |

Sizing: the card is designed at 353 x 520 pt (chat area 112, bar 44, canvas 364). Lay it out at that size and apply one uniform `scaleEffect` so it fits the available height; minimum scale 0.62, and below that hide the sub-line before shrinking further.

Reduce Motion still frame: canvas open on the finished dinner screen, reply in the field, outgoing bubble showing.

Accessibility: the card is one element, label `Demo. A draft, dinner saturday, becomes a screen of restaurants. Picking one writes the reply.`

## 5. Screen 2: Turn it on

**Purpose:** get the keyboard added with Full Access, with one tap in the app and three in Settings.

| | |
|---|---|
| Headline | `Turn on Flint` |
| Sub-line | `Three taps in Settings.` |
| Privacy line | `Nothing is sent until you tap the spark. Then your draft and picks go to Claude, and place lookups go through Monid.` |
| Button | `Open Settings` → `status.openKeyboardSettings()` |
| Skip | Shown. Finishes onboarding; the Playground's existing setup row brings the person back here. |

The privacy line is `.footnote`, `.secondary`, centred, up to 3 lines, 12 pt above the button. It is plain text, not a link. Do not shorten it to "only your draft": Claude also receives the context listed under Settings › What Flint sends, and that screen stays the full account.

**Where the button goes.** `UIApplication.openSettingsURLString` opens Settings › Apps › Flint. That page has a `Keyboards` row; inside it are the `Flint` switch and the `Allow Full Access` switch. This is the path Hex and Wispr Flow both use. There is no supported link that goes deeper, and the `prefs:` / `App-Prefs:` schemes are private; do not use them.

**Visual: `SettingsGuideView`, new.** A small drawing of that Settings page, built from SwiftUI shapes so it follows light and dark, never a screenshot.

- Card 300 x 196 pt, fill `Color(.secondarySystemGroupedBackground)`, radius 20, hairline as above.
- Inside: a title line (`.footnote.weight(.semibold)`, `.secondary`, 16 pt inset, 14 pt from top) and one list row at a time, 48 pt high, `.body`, 16 pt inset, centred vertically in the remaining space.
- A step numeral in a 22 pt circle (`.footnote.weight(.semibold).monospacedDigit()`, `.secondary` on `Color(.tertiarySystemFill)`) at the card's top-right. When a step is done the circle fills `AppTheme.accent` and shows a 10 pt `checkmark` in `FlintTheme.onAccent`.
- Switches are drawn (51 x 31 pt capsule, 27 pt knob). On colour is `Color(.systemGreen)`, because it must look like the real Settings switch the person is about to tap.

Loop, 6.0 s:

| Time | Title line | Row | Action |
|---|---|---|---|
| 0.0 to 1.6 | `Flint` | `Keyboards` with a trailing chevron | Step `1`. Tap dot on the row at 0.7; row background flashes `Color(.systemFill)` for 0.15 s |
| 1.6 to 3.2 | `Keyboards` | `Flint` with a switch, off | Step `2`. Tap dot on the switch at 2.3; knob slides on `quickSpring`, track turns green |
| 3.2 to 5.4 | `Keyboards` | `Allow Full Access` with a switch, off | Step `3`. Tap dot at 3.9; switch turns on. At 4.4 a small alert slides up over the card's lower half (radius 14, `Color(.systemBackground)`, two equal buttons `Don't Allow` and `Allow`, `Allow` in `.semibold`); tap dot on `Allow` at 4.9 |
| 5.4 to 6.0 | | | Alert and row fade out; restart |

Rows change with a 0.2 s cross-fade and a 12 pt slide from the trailing edge, the way Settings pushes a page.

The alert frame is there on purpose. iOS shows a system warning at that moment saying the developer can see what is typed. People who have just watched it in the guide expect it and tap `Allow`; people who have not, stop. The privacy line directly underneath is Flint's answer to that warning.

Reduce Motion still frame: the three rows stacked in one taller card (300 x 216), numbered 1 to 3, switches shown on.

Accessibility: one element, label `In Settings: tap Keyboards, turn on Flint, then turn on Allow Full Access and tap Allow.`

**Fallback link.** If the person returns from Settings and the keyboard is still not added, show one line under the sub-line, `.footnote`, `.secondary`, centred: `No Keyboards row? General › Keyboard › Keyboards › Add New Keyboard › Flint`. It is not shown on first arrival.

### States

iOS tells the app whether the keyboard is added. It does not tell the app whether Full Access is on; only the keyboard can see that, and only while it is on screen. So "added, Full Access off" cannot be known on this screen. It is detected on screen 3, where the keyboard runs.

| State | How it is known | What the screen does |
|---|---|---|
| **Not added** | `status.isKeyboardEnabled == false` | Loop plays all three steps. Button `Open Settings`. |
| **Added, Full Access not yet confirmed** | `isKeyboardEnabled == true`, no Full Access heartbeat | Loop stops. Steps 1 and 2 show checks. `.success` haptic. Headline changes to `Flint is added`. After 0.7 s, go to screen 3 by itself. |
| **All set** | `status.isFullyReady == true` (a heartbeat exists from an earlier run) | Same as above, with all three checks. If this is already true when the screen would open, skip the screen. |

Detection: call `status.refresh()` when the scene becomes active (exists in `FlintApp`), and also every 0.5 s from a `.task` while screen 2 or 3 is visible and the scene is active. The existing `UserDefaults.didChangeNotification` observer does not fire for changes made by the keyboard process, so do not rely on it.

## 6. Screen 3: Try it

**Purpose:** the person's own thumb makes the real Flint keyboard produce a screen, and they press send. No starter chips, no in-app canvas, no paragraph.

Layout, top to bottom: top bar, headline, sub-line, flexible space, incoming bubble, composer, then the keyboard.

| Part | Spec |
|---|---|
| Headline and sub-line | Same styles as the shared layout, 12 pt below the top bar. Copy changes with the state (table below), cross-fading in 0.2 s. |
| Incoming bubble | `dinner saturday?`, leading, existing incoming bubble style from `PlaygroundView.bubbleShape` (radii 6 / 18). Small `Riya` label above in `.caption`, `.secondary`. Hidden when less than 220 pt remains above the keyboard. |
| Composer | The `PlaygroundView` composer without its spark button: text field (radius 20, 1 to 4 lines) and the 38 pt send circle. Sits directly above the keyboard. |
| Field | Prefilled with `dinner saturday?`, cursor at the end, focused 0.4 s after the screen arrives so the keyboard rises after the stagger. Must be a `UITextField`/`UITextView` wrapped in `UIViewRepresentable`, because the screen needs the field's `textInputMode`. |
| The one button | The send circle. Disabled grey until the field holds a reply; then `AppTheme.accent` with the arrow in `FlintTheme.onAccent`. |
| Pointer | A 30 pt high capsule, `Color(.secondarySystemGroupedBackground)`, hairline, holding an SF Symbol and a 12 pt `arrow.down`. It sits 8 pt above the composer and bobs 4 pt down and back every 1.4 s (`easeInOut`, 0.7 s each way). Still under Reduce Motion. |

### States

| State | How it is known | Headline | Sub-line | Pointer |
|---|---|---|---|---|
| **A. Wrong keyboard** | Field focused, its `textInputMode` is not Flint | `Switch to Flint` | `Tap [globe] until the spark appears.` | Leading edge, shows `globe` |
| **B. Flint is up** | `textInputMode` is Flint and a heartbeat newer than the switch arrives within 1.5 s | `Tap the spark` | none | Trailing edge, shows the spark mark in `AppTheme.accent`. The spark is at the right end of the bar above the keys. |
| **C. Screen is open** | Keyboard height from `UIResponder.keyboardWillChangeFrameNotification` is 380 pt or more (the expanded keyboard is 430 pt; keys are about 300) | `Pick a place` | none | Hidden |
| **D. Reply written** | Field text differs from `dinner saturday?` and is longer than 20 characters | `Now press send` | `You press send. Flint never does.` | Trailing edge above the send circle, shows `arrow.up` |
| **E. Sent** | Send tapped | none | none | Hidden |
| **F. Full Access is off** | `textInputMode` is Flint for 1.5 s with no new heartbeat | `One switch left` | `Turn on Allow Full Access.` | Hidden |

`[globe]` is `Image(systemName: "globe")` inline in the text, as Hex does.

State E: the field clears, the reply rises into the thread as an outgoing bubble on `spring`, `.success` haptic, the field resigns focus. After 0.9 s call `onFinish()` and cross-fade to the Playground over 0.3 s. Remove the practice flag (below).

State F: resign focus so the keyboard drops. The bubble and composer fade out and `SettingsGuideView(mode: .fullAccessOnly)` takes their place, centred: steps 1 and 2 already checked, the loop plays only step 3 (3.2 s to 5.4 s of the timeline, on repeat). A full-width `Open Settings` button appears at the bottom, same style as screen 2, with the privacy line above it. When the scene becomes active again, return to state A and refocus the field; the keyboard then confirms.

Stuck in state A for 20 s: change the sub-line to `No globe? Hold the emoji key, then pick Flint.` Nothing else changes.

### What the keyboard runs here

The try must work with no API keys and no signal, and must never fail on a first run. So during screen 3 the keyboard plays the bundled dinner recording through the normal renderer.

- When screen 3 appears, the app writes `flint.onboarding.practiceUntil` (a `Date`, now plus 10 minutes) to the App Group defaults. It removes the key on finish, on `Skip`, and when the screen disappears.
- Keyboard lane, three lines in `KeyboardChromeModel`: treat a future `practiceUntil` the same as `FlintSettings.replayMode` when choosing `.replay()` over `.live()`. The request text contains "dinner", which `Replay.load` already maps to the dinner recording.
- Nothing is sent to Claude or Monid in this mode. That is why the page does not need its own privacy line. Do not add wording that says or implies the practice screen is live; the README's "Is it real?" table already says recordings exist, and this must stay consistent with it.

### Signals the app needs

| Signal | Source | Note |
|---|---|---|
| Flint is the field's keyboard | The wrapped field's `textInputMode`, checked on `UITextInputMode.currentInputModeDidChangeNotification`, using the identifier match already in `KeyboardSetupStatus.modeMatchesFlint` | `detectCurrentlyActiveKeyboard()` today reads `activeInputModes.first`, which is the first *enabled* keyboard, not the current one. Replace it with this. |
| Full Access is on | `flint.keyboard.lastSeenFullAccess` in the App Group, written by `FullAccessHeartbeat` when the keyboard appears. Compare its date with the time Flint became the field's keyboard, less 1 s. | Polled every 0.5 s, as on screen 2. |
| Faster update (optional, keyboard lane) | The keyboard posts a Darwin notification, `dev.aniruddhdubge.flint.keyboard.heartbeat`, after each heartbeat write; the app calls `refresh()` on it | Hex does this. Polling alone is acceptable for the first build. |
| Screen is open | Keyboard height | No keyboard change needed. |
| Reply written | Field text | No keyboard change needed. |

Known limit, do not fix here: the heartbeat is only written while Full Access is on, so if someone later turns Full Access off, Settings in the app keeps saying it is on. State F above handles it inside onboarding by requiring a *new* heartbeat. Hex's answer is to have the keyboard also record an explicit "off"; a keyboard without Full Access cannot write to the App Group, so that needs its own design.

## 7. Entry points

| From | Opens at |
|---|---|
| First launch | Screen 1, after the launch intro |
| Playground setup row, Settings › keyboard setup (`showSetupSheet`) | Screen 2; or screen 3 if the keyboard is already added |
| Launch argument `-flint-screen onboarding` / `setup` / `tryit` | Screens 1 / 2 / 3, as today |

Add launch arguments for screenshots, in the style of the existing ones: `-flint-setup-state notAdded|added` and `-flint-try-state a|b|c|d|f`, which freeze the screen in that state with loops paused on their still frames.

## 8. What to cut from today's screens

From `OnboardingFlowView.swift`:

- `Back` button.
- Welcome: the headline `The keyboard is the app.` and its 33-word paragraph. (The line stays in the README and the video; it is a tagline for people who already know what Flint is.)
- Setup: the two-row status card, the numbered instruction card with the long Settings path, both explainer blocks (`What Full Access is for`, `What never happens`), `explainerLine`, `statusRow`, `stepInstruction`, the `Continue to Try It` button, and the `Try a starter` button.
- Try it: the starter chips (`Late`, `When`, `Split`), the in-app `FlintCanvas`, `starterSession`, `selectedStarter`, `openSelectedStarter`, the `Your reply` label and `Clear` button, the status dot and its four sentences, the placeholder `Tap Insert above, or switch to the Flint keyboard...`, and the `Open Playground` button.
- The grouped-grey background switch and the divider above the bottom bar.

From `LiveKeyboardDemoView.swift`: the header row and stage captions, the quoted prompt, the `Flint` / `Keys` label, and the rule that the loop ends permanently on first touch.

Nothing is lost: starters remain in the Playground and on the keyboard's bar, and the full privacy account remains in Settings › What Flint sends.

## 9. Home toolbar: the truncated Flint mark

**Bug.** In `PlaygroundView`, `ToolbarItem(placement: .topBarLeading) { Brand.Lockup(fontSize: 18) }` shows on iOS 26 as the mark followed by "…" inside a glass capsule. Two causes: iOS 26 puts every bar item on a shared glass background, which makes a static logo look like a button; and the wordmark `Text` accepts the narrow width the bar proposes, so it truncates.

**Fix.** Keep the mark plus "Flint", leading, as plain content with no glass, and never let it truncate:

```swift
ToolbarItem(placement: .topBarLeading) {
    Brand.Lockup(fontSize: 18)
        .fixedSize()                    // never truncates
        .accessibilityAddTraits(.isHeader)
}
.sharedBackgroundVisibility(.hidden)    // iOS 26: no glass capsule behind a non-button
```

`sharedBackgroundVisibility` is iOS 26 only and the app targets iOS 17, so gate it with `if #available(iOS 26.0, *)` in a small `@ToolbarContentBuilder` helper; on earlier systems the item has no background anyway. Confirm the modifier name against the Xcode 27 SDK before relying on it.

If the glass cannot be removed cleanly, the fallback is `ToolbarItem(placement: .principal) { Brand.Lockup(fontSize: 17).fixedSize() }`, centred, where the system draws no capsule. Do not ship the mark alone: with two icon buttons on the right, an unlabelled mark on the left reads as a third button.

Accepted when: "Flint" is whole at every Dynamic Type size up to `.accessibility3`, in portrait and landscape, light and dark; there is no capsule or highlight behind it; and VoiceOver reads it once as "Flint, heading".

## 10. Check on a real iPhone before calling it done

These were confirmed from other apps' code and help pages, not on Flint's own build.

1. `Open Settings` lands on Settings › Apps › Flint, and that page shows a `Keyboards` row on a fresh install. If the row is missing until the keyboard is first added, make the fallback line on screen 2 visible from the start.
2. The rows inside are labelled `Flint` and `Allow Full Access`, in that order, and the alert's buttons read `Don't Allow` and `Allow`. Match the guide to whatever the phone shows.
3. `isKeyboardEnabled` turns true within one second of returning to the app.
4. On screen 3 the field's `textInputMode` identifies Flint, and states A, B and F each appear when they should, including with Full Access turned off on purpose.
5. The expanded keyboard reports 380 pt or more on the smallest supported iPhone, and the headline stays visible above it.
6. With the practice flag set and no API keys saved, the spark produces the dinner screen with Wi-Fi and mobile data both off.
7. The 20-second hint on screen 3 (`No globe? Hold the emoji key, then pick Flint.`) matches what the system keyboard shows on that phone. I did not verify which key carries the keyboard list when no globe is shown; reword the hint to match.
8. The whole flow, timed with someone who has not seen it: under 60 seconds from first launch to the Playground.
