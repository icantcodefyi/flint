# Flint love plan

Written Dec 19, 20:10 IST. Deadline is Dec 20, 23:59 PT (Dec 21, 13:29 IST). This is what to build
tonight, what to film tomorrow, and what to cut. Companion files: `video-script.md`, `launch-posts.md`.

## The position

One sentence, used everywhere: **the keyboard is the app.** Every other Wildcard entry asks you to
look at a strange place OpenUI runs. Flint is the only one that runs inside the viewer's own next
message, in WhatsApp, on the phone already in their hand. The surprise and the usefulness are the
same thing. Do not dilute that with features that live outside the keyboard.

## What the leaderboard says (310 entries, read Dec 19)

- **Votes do not come from the demo video.** Wat has 1,629 votes and 117 YouTube views. openui-solid
  has 1,309 votes and 161 views. PorchLight has 394 votes and 8 views. People vote from the maker's
  own post and from the leaderboard card, so the title, the first line of the description and the
  first three seconds of the clip in the X post carry nearly everything.
- **Originality alone earns nothing.** An LLM running on an Apple Watch has 1 vote. A font that
  draws OpenUI has 1. OpenUI running DOOM has 2. 248 of 310 entries have 5 votes or fewer. Late
  entries without their own distribution stay at zero.
- **An audience carries across entries.** Sid has 1,309 and 390. Pranav Karra has 438 and 199.
  Shreyash has 391 and 214. Our OpenUI/FX has 328. Those 328 people are already signed in to vote.
  They are the first people to tell.
- **What the top descriptions do.** Wat lists four concrete moments in second person and ends with a
  trust line ("nothing changes until you click"). PorchLight is a first-person story with a hard
  promise ("it never guesses a dose"). The Game Boy entry is constraint numbers (8 KB of RAM, 8192
  baud). None of them describe architecture. Top demo videos run 42 to 85 seconds; Wat's is 42.
- **Thresholds in Wildcard.** Ninth place has 11 votes. 131 puts Flint in the top eight, 215 in the
  top three, 374 in first. Hottest Build needs more than 1,629, which is not reachable in a day and
  a half. Keep Leaderboard ticked, but spend effort on the three judged scores and treat 215 as the
  stretch target.
- **Closest neighbour.** Rollcall (Application, 12 votes) answers group plans with polls and cost
  cards on a website. Nobody has a keyboard or an iMessage app. That gap is the entry.

## 1. The three moments

Times are seconds from the thumb landing. Everything after 0.6 s in moment 1 depends on Claude and
Monid, so film until a take lands; never speed-ramp these shots.

### Moment 1: the keys give way

Setup: real WhatsApp group "Saturday crew", light mode. The field holds `dinner saturday?`. The spark
bar quotes the draft on the left and holds the orange spark button on the right.

| Time | On screen |
|---|---|
| 0.00 | Thumb lands on the spark. Button scales to 0.94. One rigid haptic, one short strike sound. |
| 0.00 to 0.25 | A 2 pt orange line runs under the quoted draft, left to right. Letters behind it drop to tertiary grey. |
| 0.10 to 0.30 | Key glyphs fade out. The keycaps stay for a beat. |
| 0.20 to 0.55 | Keyboard height springs from keys to 430 pt (response 0.35, no overshoot). Keycaps crossfade into the skeleton at final positions: title line, three card outlines, a chip row, the reply bar. |
| 0.55 | The line reaches the right edge and becomes the progress hairline on the keyboard's top edge. The quote is replaced by `Looking near Indiranagar`. |
| 0.6 to 2.5 | Title streams in: `Dinner Saturday`. Time chips appear with 8:00 selected. They work while places load. |
| 2.5 to 3.5 | Three real places land in their outlines, 80 ms apart, fade plus 6 pt rise: name, category, rating, price tier, Saturday hours. Status becomes `3 places open Saturday`. The hairline retracts. One light haptic. |

Why it beats the leaders: the Game Boy (373) and the Kindle (200) surprise you with where the screen
is, then show cards nobody needs there. Here the object that changes is one every viewer has touched
ten thousand times, and it changes into something they wanted five minutes ago. kui's payoff (the
mixer survives a reboot) comes at the end of an 85-second video. This one arrives in two seconds.

### Moment 2: the message writes itself

Continues from moment 1. The thing to watch is WhatsApp's own text field.

| Time | On screen |
|---|---|
| 0.0 | As the places land, the field's `dinner saturday?` is replaced, typed in over 300 ms: `dinner saturday? 8:00 at Toit, indiranagar. 4 of us so far, in?` followed by the Maps link. |
| 1.5 | Thumb taps the second place card. In the field, only the place name retypes. |
| 2.5 | Thumb taps `8:30`. In the field, `8:00` becomes `8:30`. |
| 3.5 | Stepper to 5. `4 of us` becomes `5 of us`. |
| 5.0 | Thumb leaves the keyboard and taps WhatsApp's green send button. The bubble lands in the real thread. The keyboard shrinks back to keys. |
| 6.5 | WhatsApp renders the Maps link as its own preview card. |

Why it beats the leaders: every leader's demo happens on a surface the maker controls. This one ends
with text landing in an app Meta owns and a link preview WhatsApp drew by itself. That is the "real
demo on the real thing" score made visible, and it is the cause-and-effect shot (tap a chip, watch
another app's text change) that makes people replay the clip.

### Moment 3: the bubble is alive

Two real iPhones side by side, both in the same iMessage thread. Left is you, right is Riya.

| Time | On screen |
|---|---|
| 0.0 | Left: the Flint iMessage app shows the same dinner plan as a time poll. Tap iMessage's send arrow. A card bubble goes up: the rendered card, caption `Dinner Saturday`, subcaption `Vote for a time`. |
| 1.5 | Right: the bubble arrives. |
| 2.5 | Right: Riya taps the bubble. It opens as the same live screen. |
| 3.5 | Right: she taps `8:30`. The bar fills. |
| 4.5 | Left: the old bubble is replaced by the updated one. Caption: `Riya voted 8:30`. |
| 6.0 | Left: you tap the bubble and vote 8:30. `2 of 2`. A `Lock 8:30` button appears for the sender. |
| 8.0 | Left: tap Lock. The card becomes the plan: `Saturday 8:30 · Toit, Indiranagar`, with `Open in Maps`. Right: the locked card arrives. |

Why it beats the leaders: Splitwire (199) shares one OpenUI document between two halves of one
screen. This is two phones over Apple's own network, and the shared document is an ordinary
message bubble. It also finishes the story: the chat did not get longer, it got decided.

What this moment is not: it is not real-time sync. Each vote is a new message in the same
`MSSession`, which replaces the previous bubble. A friend needs Flint installed to vote; everyone
else sees the card image and caption. Say so in the README and never caption it as "live for
everyone".

**Needed tonight: a second real iPhone** on the same developer team with the Messages extension
installed. Without it, cut moment 3 to a single-phone shot of sending the card and say only what
that shot shows.

## 2. Eight things that make people keep it, ranked by love per hour

Finish the brief's base flow first. Nothing below ships ahead of a keyboard that types, streams,
inserts the reply and survives the memory limit. Hours are for one fast agent.

### 1. It texts like you. Engine, 1 hour

The prompt already says "use the user's language and tone" in half a line. Make it explicit rules
with tests. Mirror the draft's casing (an all-lowercase draft gets an all-lowercase reply, place
names included only if the draft capitalises). Mirror punctuation habits (no trailing full stop if
the draft has none). Use an emoji only if the draft or quote has one, and at most one. Never
translate: Hinglish in, Hinglish out (`sat ko dinner? indiranagar side` gets
`sat 8:30 toit chalein? 4 log, in?`). Keep the reply to one paragraph under 200 characters on the
keyboard surface, because newlines make deleting from a host field unreliable. Optional, same hour:
a "How you text" box in Settings that takes three sample messages, stored in the app group and
appended by the engine. Test with four drafts and assert casing, emoji count and length.

### 2. Only on tap. Keyboard and App, 1.5 hours

The first objection to any Full Access keyboard is "it logs what I type". Answer it in the product.
The spark bar always shows exactly what Flint would read: the draft, quoted. The copied-message chip
shows nothing from the pasteboard until tapped, then shows its first 40 characters. First run, the
spark bar carries one line: `Flint reads your draft only when you tap the spark.` Onboarding's Full
Access screen says in three plain lines what the access is for (reaching Claude and Monid, haptics,
the copied message on tap) and what never happens (nothing is sent while you type, nothing is
stored off the phone, Flint never presses send). Settings gets "Last request": the literal text
that left the phone, the Monid tools called and what they cost. That receipt is also the Monid
prize argument. Speculative prefetch while typing is banned for this reason, whatever it saves.

### 3. The text field is the preview. Keyboard, 3 hours, needed for the video

Mirror `session.replyText` into the host field as the user taps, so the app's own field shows the
message being written. Keep the last inserted string. On change, find the common prefix, call
`deleteBackward()` for the rest, insert the new tail in chunks over at most 300 ms so it reads as
typing. Debounce 80 ms. After each edit, check that `documentContextBeforeInput` ends with what was
inserted; on mismatch (the user moved the cursor, or the host truncates context) stop mirroring and
fall back to the Reply component's button. The Reply button on the keyboard surface becomes `Done`.
Going back to keys leaves the reply in the field and shows an `Undo` chip in the spark bar for ten
seconds that restores the original draft. Ship the send-time insert from the brief first; this goes
on top once that is solid on the device.

### 4. Three instant starters. Engine and Keyboard, 2.5 hours

With an empty draft and nothing copied, the spark bar shows three chips: `Late`, `When`, `Split`.
Each opens a bundled OpenUI Lang program through `session.open(card)`: no network, no key, no wait.
Late: minutes (5, 10, 15, 20) and an optional reason, reply `running 10 late, sorry`. When: days
(multi-select) and a time, reply `i can do thu or sat after 7`. Split: amount and people steppers,
reply `₹1,200 each`. They make Flint useful on a bad connection, they let a judge try it without a
key, and they are the three suggestions in the iMessage compact view. The README says plainly that
starters are hand-written programs drawn by the same renderer and everything else is generated.

### 5. The strike. Keyboard, Components and Brand, 3 hours, needed for the video

The "burn" is one orange line, not fire. It underlines the draft, becomes the progress hairline,
and retracts when the screen is done: one element carrying the whole transition (choreography in
moment 1). One haptic pair on the spark (rigid, then light when content lands), a selection tick on
every chip, a success tick on Done. One sound: a dry flint strike under 80 ms, bundled as a small
CAF from Brand, played on the spark only, respecting the silent switch. The status text is real: it
names the query that is actually running (`Looking near Indiranagar`, then
`3 places open Saturday`), never "Thinking". No flame emoji, no particles, no glow, no shimmer.
Every tappable element needs a pressed state that shows in a screen recording, because iOS
recordings do not show touches.

### 6. Nudges, and no prompt box. Engine and Components, 2.5 hours

Under the controls, up to three chips the model writes for this screen (`Cheaper`, `Closer`,
`Later`). A tap sends `@ToAssistant`; the current screen stays at 60% opacity with the hairline
running, then the new program replaces it in place. Bindings with the same name keep their values,
so the chosen time and headcount survive. There is no text field inside Flint. To refine in words,
go back to keys, type `somewhere quieter` in the host field, tap the spark: with a screen less than
two minutes old, that is a follow-up. The chat app's field is the prompt box. Needs a small
`Nudges(options)` component.

### 7. A poll that locks. Messages and Components, 4 hours, needed for the video

Behaviour is in moment 3. State carries votes keyed by participant identifier; the card image is
re-rendered with the tally on every vote. Use `$` plus the participant UUID in the caption and
`summaryText` so Messages substitutes the contact's name (`Riya voted 8:30`); inside the live view,
show `You` and counts, since the extension never learns names. When everyone has voted, or when the
sender chooses, `Lock` turns the card into the plan with an `Open in Maps` row. A locked card
ignores further votes. Never show a vote that was not cast.

### 8. Recents. Engine and Keyboard, 1.5 hours, first to cut

The last three screens, with their state, reopen instantly from a clock chip in the spark bar, so
the plan sent to one group can go to another without asking again. Stored in the app group only,
expired after 24 hours, with a Clear button in Settings.

### Details that cost minutes

- Split rounding must sum to the total (largest remainder), in code. The model never writes a number.
- The Maps link goes last in the reply so the sentence reads first. WhatsApp previews it after send.
- Monid returns a price tier, not an amount. Never print a rupee figure for a restaurant.
- A source line under places: `Google Maps via Monid`. Small, secondary colour.
- Empty result: `Nothing open near Indiranagar on Saturday.` with a `Wider` nudge. Not an error.
- Failure: `Couldn't reach Flint. Your draft is untouched.` And it must be true.
- No ellipsis animation, no spinner while the hairline runs.

### Cut, and why

- Sending the draft while typing to save a second: it makes the privacy promise false.
- A real-time poll backed by a server: a day of work for something `MSSession` already fakes well.
- Posters at full size, flames, confetti on lock, a tone slider that calls the model per step.
- A text field inside the keyboard: that is a chat box, the thing the buildathon is against.
- "Copy card as image" for WhatsApp: a second paste step nobody will do twice.
- Calendar access, contact names, voice input, streaks, any badge that says AI.

## 3. Scenarios, re-judged

| Scenario | Verdict | Why |
|---|---|---|
| Dinner Saturday near Indiranagar | Hero, India-local, keep | Real places through Monid, universal problem, ₹ and Indiranagar make it ours. Shorten the typed draft to `dinner saturday?`; the area comes from the place label, "cheaper" from a nudge. Drop `~₹1,400 for two` from the reply: Monid gives a tier, not a price. |
| Split the Goa trip | Keep, rewrite the sentence | Two expenses plus "Sam missed day 2" is ambiguous (does Sam pay full fuel?) and someone will check the maths on video. Use one expense where weights are exactly right: friend's message `what do i owe for the villa? 18,400 for 2 nights, 4 of us, sam left after night 1`. Weights 2, 2, 2, 1. Reply: `₹5,257 each, sam ₹2,629`. Start it from the copied message, so nobody watches a long draft being typed. |
| Movie tonight, something funny | Keep for the follow-up clip, not the main video | The catalogue thumbnails look good in a bubble, but there are no showtimes, and a second storyline costs ten seconds. The video's poll is the dinner time. |
| Airport pickup, landing 6:40 | Demote to the playground | We cannot know gates, traffic or flight status, and the prompt rightly forbids inventing them. Without those it is a time picker. Keep it as a copied-message example in the app with the reply `landing 6:40, i'll be at arrivals by 7`. |

Better ones, all buildable with what the engine already has:

| Scenario | Data | Why it earns a place |
|---|---|---|
| Rain check: `football sunday 7am?` | Monid forecast, real | Day chips with the real chance of rain on each. Reply `70% rain saturday, sunday's clear. sunday 7?` Works in any country, uses a second Monid endpoint. Film it in Slack or Instagram for the "every app" cut. |
| Running late | None, instant starter | The message everyone sends weekly. One tap. Shows the zero-wait path. |
| When are you free | None, instant starter | Ends the "what day works" thread. Multi-select days read instantly on video. |
| What should I bring | None | Checklist to `i'll bring ice, cups and the speaker`. Uses a component that already exists. Playground only. |
| Across time zones: `call thursday?` | Needs one function | Good for the X audience (remote teams), but time conversion must be code, not the model. Only if Components has a spare hour for `@TimeIn`. |

Video uses: dinner (WhatsApp), rain check and running late (two-second cuts in other apps), villa
split (copied message), dinner time poll (iMessage). Replay fixtures: dinner, villa split, movie
poll, rain check.

## 4. Check on the device tonight

These are platform behaviours from memory, not verified in this repo. Each can break a moment.

1. Reading the pasteboard from the keyboard may raise iOS's paste permission prompt. If it does,
   set Settings > Flint > Paste from Other Apps to Allow before filming, and say so in onboarding.
2. `documentContextBeforeInput` in WhatsApp and Messages: how much it returns, and whether one
   `deleteBackward()` removes a whole emoji. Feature 3 depends on both.
3. `MSConversation.send` from a vote tap, versus `insert` plus the user pressing send. If only
   insert works, the choreography gains one tap on Riya's phone.
4. `$UUID` name substitution in `caption` and `summaryText`.
5. Haptics and the strike sound inside a keyboard extension with Full Access, and with the silent
   switch on.
6. Memory with three thumbnails and a 430 pt canvas, in WhatsApp, after ten screens in a row.
7. WhatsApp's link preview for the Monid Maps URL.

## 5. Routing

| Lane | Tonight, in order |
|---|---|
| Engine | Tone rules and tests (1). Three starter programs (4). Nudge rule in the prompt (6). Rewrite the split fixture to the villa sentence, add a rain-check fixture. Recents store (8). `Last request` record for Settings (2). |
| Components | Skeleton-first streaming and the hairline hand-off (5). `Nudges` (6). Poll tally, voter count and locked state (7). Split rounding by largest remainder. Pressed states on everything. |
| Keyboard | Base flow solid on device. Spark bar quote and privacy line (2). Live mirror with Undo (3). Burn line, haptics, strike sound (5). Starter chips (4). Recents chip (8). |
| Messages | Session updates, name tokens, card re-render per vote, lock (7). Starters as the three compact suggestions (4). |
| App | Full Access explainer and `Last request` in Settings (2). "How you text" box (1). README honesty notes: starters are bundled, votes need Flint, never auto-sends. |
| Brand | Strike sound under 80 ms (5). End card and leaderboard card art. A 12-second loop export of moment 1 for the posts. |
| Lead | Add a `statusLine` string to `FlintSession` for the real status text (5). Find the second iPhone. Tick Best Use of Monid and Leaderboard on the entry. Run the device checks in section 4. |

## 6. Clock

| When (IST) | What |
|---|---|
| Dec 20, 10:00 | Feature freeze. Anything not working on the device is cut, starting with 8, then 6. |
| 10:00 to 14:00 | Device pass in WhatsApp and iMessage, light and dark. Record the replay fixtures. |
| 14:00 to 17:00 | Film, in daylight for the in-hand shot. |
| 17:00 to 19:00 | Edit. |
| 19:30 | Post on X and LinkedIn, submit the entry the minute the post is live (06:00 PT, 09:00 ET). |
| Dec 21, 13:29 | Submissions close. The entry can be edited until then; only a repo change needs a new post. |
