# Round 2: from working to loved

Round 1 works end to end (all three targets build; keyboard, iMessage, app, engine, components,
brand are in `main`). Round 2 turns it into the thing people gasp at. Read, in this order:
`BRIEF.md` (spec, design bar, lanes), `docs/love-plan.md` (the why and the three moments),
then your lane's section below. Same rules as round 1: stay in your lane, don't commit, look at
every screen you touch in light and dark, report changes needed outside your lane.

**Position, everywhere:** *the keyboard is the app.*

## Shared decisions (all lanes)

1. **No text field inside Flint.** Remove the keyboard's inline refinement field and its mini
   keyboard. Refinement = model-written nudge chips (`Cheaper`, `Later`, `Closer`) on the screen,
   or: go back to keys, type in the host field, tap the spark again; with a screen < 2 min old
   that is a `followUp`.
2. **The reply never shows a raw URL.** The reply text puts the Maps link last; the Reply
   component renders it as a small "Maps" link chip, not `https://www.google.com/...`.
3. **Status is true.** `FlintSession.statusLine` (new, in API) names the real step:
   `Looking near Indiranagar`, `3 places open Saturday`, `Checking the forecast`. Never
   "Thinking". `FlintSession.nudges` (new) holds up to 3 model-written chips.
4. **The strike** (love plan, moment 1): one 2pt Flint-orange line underlines the quoted draft,
   becomes the progress hairline on the canvas's top edge while streaming, and retracts when the
   screen is complete. Keys fade, keyboard springs to height, skeleton of the final layout is
   visible first, content fills it. One rigid haptic + one short strike sound on the spark, one
   light haptic when content lands. No flames, particles, glow, shimmer, spinners.
5. **Neutral demo data.** No real person's name or real-looking UPI/phone. People: You, Riya,
   Dev, Sam. UPI: `you@upi` style only if needed at all.
6. **Scenarios** (love plan §3): Dinner (`dinner saturday?`, Monid places, no rupee amount for
   restaurants: Monid gives a tier), Villa split (copied message: `what do i owe for the villa?
   18,400 for 2 nights, 4 of us, sam left after night 1`, weights 2,2,2,1 → `₹5,257 each, sam
   ₹2,629`), Rain check (`football sunday 7am?`, Monid forecast), Movie poll (iMessage), and the
   instant starters Late / When / Split (bundled programs, no network).
7. **Pressed states on every tappable thing** (screen recordings show no touches).

## Engine (Astra)
- Tone mirroring rules + tests (love plan §2.1): casing, punctuation, emoji (≤1, only if the user
  used one), language incl. Hinglish, one paragraph ≤ 200 chars on keyboard surface.
- `statusLine` driven by real events: request sent, each Monid tool call (human label per
  endpoint), results count, done. `nudges` parsed from the program (Components defines the
  `Nudges` component; read its options from the evaluated tree or a dedicated statement).
- Instant starters: `FlintStarters.late/when/split` → `session.open(card)` with bundled programs
  (Components writes the programs as fixtures; you expose them).
- Recents: last 3 screens + state in app group, 24h expiry, `FlintRecents` API, clear().
- "Last request" receipt: exact text sent, tools called, Monid cost → `FlintReceipt.latest`.
- Prompt: nudge rule, reply link-last rule, no restaurant prices, status-friendly tool labels.
- Info.plist key seeding only in DEBUG builds.
- After Components finish (poll `Components/` for `Nudges`), regenerate the prompt
  (`scripts/gen-prompt.sh`) and re-record replays for: dinner, villa split, rain check, movie
  poll (`scripts/record-scenarios.sh`), with neutral names. Budget ≤ $0.10 Monid.

## Components (Neon)
- `Nudges(options: string[])` → tap sends `@ToAssistant`; current screen dims to 60% with the
  hairline running while the new program streams; same-named bindings keep values.
- Canvas: skeleton-first streaming (layout outlines at final positions, filled in place, 80ms
  stagger, 6pt rise + fade), the hairline hand-off API the keyboard can drive
  (`FlintCanvas(..., strikeProgress:)` or an environment value), real `statusLine` text in a quiet
  header line, empty-result state (`Nothing open near Indiranagar on Saturday.` + `Wider` nudge),
  failure (`Couldn't reach Flint. Your draft is untouched.` + Retry).
- PlaceCard: name on up to 2 lines (no ellipsis on short names), category · rating · price tier ·
  open Saturday hours; no street address clutter; distance if known; a tiny source line under the
  rail: `Google Maps via Monid`. Selected state obvious (filled check + orange hairline border).
- Reply: link chip instead of raw URL; for the keyboard surface the button reads `Done` when the
  reply is already mirrored live (Keyboard tells you via an environment flag), else `Insert`.
- Poll: tally bars, `2 of 3 voted`, `You` marker, `Lock 8:30` for the sender, locked state turns
  into the plan (`Saturday 8:30 · Toit, Indiranagar` + `Open in Maps`), ignores votes when locked.
- Split: largest-remainder rounding that always sums to the total (already close; keep the test).
- Fixtures: rewrite to neutral names; add villa split, rain check, and the three starters
  (Late: minutes 5/10/15/20 + optional reason → `running 10 late, sorry`; When: multi-select days
  + time → `i can do thu or sat after 7`; Split: amount + people steppers → `₹1,200 each`).
- Density: the dinner screen at 390×430 shows title, 3 place cards rail, time chips, people
  stepper, reply, without dead space and without cut-off chips at rest.

## Keyboard (Neon)
- Remove the inline refinement field + mini keyboard (shared decision 1). Expanded top bar:
  `Keys` · status line (from `session.statusLine`) · `Cancel`.
- **Live mirror** (love plan §2.3): as the user taps, mirror `session.replyText` into the host
  field: common-prefix diff, `deleteBackward` the rest, insert the new tail in chunks over ≤300ms,
  80ms debounce, verify with `documentContextBeforeInput`, fall back to the Insert button on
  mismatch. Back to keys leaves the reply in the field and shows an `Undo` chip for 10s that
  restores the original draft.
- **The strike** choreography exactly as love plan moment 1 (timings in that table), using
  Brand's strike sound (`Brand/export/sound/strike.caf` when it exists; bundle it in Keyboard/).
- Empty draft + nothing copied: spark bar shows starter chips `Late` `When` `Split` (instant).
  A clock chip opens Recents.
- First run: spark bar line `Flint reads your draft only when you tap the spark.`
- Spark bar quotes exactly what will be read.

## Messages (Astra)
- Poll that locks (love plan moment 3): each vote = new message in the same `MSSession` with a
  re-rendered card image and caption using `$<participant-uuid>` tokens (`$uuid voted 8:30`) so
  Messages shows names; `Lock` for the sender; locked card = plan + Open in Maps.
- Compact view: starters (Late / When / Split) + a field; polish spacing; no dead space in
  expanded cards.
- Test both sides in the simulator Messages app's two-person test conversation; capture the
  sequence as screenshots: send → recipient opens → votes → sender sees update → lock.

## App (Neon)
- **Launch**: `UILaunchScreen` = warm off-white/near-black background (asset colors
  `LaunchBackground` light/dark) + centered spark mark image; then a 600ms in-app intro on first
  launch only: the mark's three shards strike in (staggered 60ms), the wordmark settles, then
  onboarding. Reduce Motion: crossfade. Never on later launches.
- Onboarding: keep the 3 steps; step 2 gets the Full Access explainer in 3 plain lines (what it's
  for / what never happens), step 3 "Try it" uses a starter.
- Playground: our own bubble style, lighter (outgoing = Flint ink at 92% on light, not pure black;
  dark mode correct); never show raw URLs (render link chip); fix the setup banner (one clean
  inset row); scenarios = Dinner, Villa split, Rain check, Late.
- Settings: `Last request` receipt row (text sent, tools, Monid cost), `How you text` (3 sample
  messages, stored in app group), Recents clear, keyboard status.
- README: honesty notes (starters are bundled programs drawn by the same renderer; votes need
  Flint installed; Flint never sends for you), Monid section near the top (what it fetches, cost
  per screen, budget), media placeholders.

## Brand (Neon)
- Strike sound: dry flint strike < 80ms, CAF + WAV in `Brand/export/sound/`, synthesized (no
  samples with unclear licence), mono, normalized to -16 LUFS-ish, no click at the end.
- Launch image: the mark as a PDF/SVG vector asset for the launch screen (`Brand/export/launch/`).
- Video kit in `Brand/video/`: end card 1080×1350 and 1920×1080 (mark, "Flint", "The keyboard is
  the app.", repo URL `github.com/icantcodefyi/flint`), title card, lower-third style sheet
  (SF Pro, sizes, colors), a 12s loop of the strike as a transparent ProRes 4444 or PNG sequence.
