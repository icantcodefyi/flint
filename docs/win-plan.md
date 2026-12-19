# Flint win plan

Written Dec 19, evening IST. Submissions close Dec 21, 13:29 IST. Two blind judges ranked Flint 4th
of 9: top Audience, top Craft and Monid, but Originality 4 ("a super-practical consumer app rather
than an absurd Wildcard stunt") and Demo 4 (no public video, the only recording was replay mode).
This plan fixes those two scores and touches nothing else. It supersedes the hook, beat sheet and
README top in `love-plan.md` and `video-script.md`; their format, sound, honesty and pre-shoot rules
still stand.

## The diagnosis

The three entries ahead of us each put OpenUI **somewhere it should not be**: a lid hinge, a link
cable, a 2015 Kindle. We have been pitching what Flint is *for* (dinner plans). Our "somewhere it
should not be" is better than theirs and we never say it: **Flint runs inside other companies'
apps.** WhatsApp, Instagram, Slack and ChatGPT are showing our generated interface and none of them
shipped a line of code for it. Lead with the trespass. The usefulness then becomes the punchline
instead of the pitch.

## 1. Positioning

**Title (leaderboard, video, README H1)**

> Flint: OpenUI inside apps that never asked for it

**One-line hook**

> A keyboard is the one thing iOS lets you put inside every other app's text field. So ours stops
> typing and becomes a live OpenUI screen: in WhatsApp, Instagram, Slack, Maps, even ChatGPT's
> prompt box.

**Leaderboard description** (second person, four moments, one trust line, as the top entries do)

> You are in WhatsApp. You tap the spark and the keys slide together into three real restaurants.
> You tap 8:30 and WhatsApp's own text field retypes itself. You open ChatGPT, and the keyboard
> under its prompt box turns into an app without sending it a word. In iMessage your reply is a poll
> your friends vote in. Nothing leaves the phone until you tap, and Flint never presses send.

**End line:** `Burn the chat, from inside it.` Keep `The keyboard is the app.` as the sub-line.

**First 3 seconds of the video**

- Picture: real camera, locked off, iPhone 16 in a hand. WhatsApp group, `dinner saturday?` in the
  field. At 0.3 s the thumb taps the spark. The keycaps do not fade: they slide together and fuse
  into three cards, the space bar stretches into the reply bar. By 3.0 s the three real places have
  landed in them.
- Caption, top of frame, two beats: `This is WhatsApp.` then at 1.2 s `That was its keyboard.`
- Voice: "This is WhatsApp. That was its keyboard."
- Sound: two key clicks, the strike. No music yet.

Words never used: "smart", "AI keyboard", "assistant". The frame is a stunt that turns out to be
useful, not a product that turns out to be clever.

## 2. Build additions: two, no more

### A. The keys become the screen. Keyboard lane, size M (5 to 6 hours with device tuning)

**What the viewer sees.** On the spark, glyphs fade as now, but the 33 keycaps stay solid and move.
Top row: ten keys close their gaps in groups of 3, 4, 3 and fuse into the three card outlines.
Second row compresses into the chip row. Third row collapses into the title line. Bottom row: the
space bar stretches into the reply bar, the return key becomes `Done`. Left to right, following
the orange line, 40 ms stagger, no overshoot, done by 0.55 s, which is where the skeleton hand-off
already happens. On `Done` or back to keys it runs in reverse: the cards break back into QWERTY.

**Why it is surprising.** Everyone has touched those keys ten thousand times and has never seen
them move. A crossfade reads as "a panel opened". Keys travelling and fusing reads as "the keyboard
itself turned into the app" with the sound off, in half a second. It is also the loop for the
README and the post.

**How.** A transition overlay only: one `CALayer` per keycap, same fill, radius and shadow as
`QWERTYBoardView`, spring-animated from key frames to the skeleton's rects, then the overlay fades
into the real skeleton at the existing hand-off in `performStrikeChoreography`. The canvas, the
engine and the mirror are not touched. Unknown screen shapes fuse into the generic skeleton.

**Risk: low to the product, medium to the schedule.** Guard with one flag; Reduce Motion and the
flag off both give today's crossfade. **Kill switch: if it is not smooth on the real iPhone inside
WhatsApp by Dec 20, 09:00 IST, ship the crossfade** and film the hook tighter on the hand.

### B. Field-aware replies. Engine and Keyboard, size S (2 hours). First to cut.

**What the viewer sees.** Apple Maps. The search field holds `dinner saturday`. Spark, keys fuse,
three places. Thumb taps one. The search field now reads `Toit, Indiranagar`, not a chat sentence.
Thumb presses Maps' own Search key and Apple's map flies to the pin.

**Why it is surprising.** It proves the claim in the title. Flint is not a chat add-on; it is in
any text field, and it drove an Apple app we have no API to. Three seconds, no caption needed.

**How.** The keyboard already reads `returnKeyType`. Derive a field kind (message, search, URL)
from `returnKeyType` and `keyboardType`, pass it in the context (lead adds the field), and add one
prompt rule: in a search field the Reply is the bare query, the place name and area, nothing else.
Three tests. The message path is unchanged when the kind is `message`.

**Risk: low.** If it slips, the Maps cut shows only the keys fusing and no insert.

### Free, no build: the ChatGPT shot

Open the ChatGPT app. Type `dinner saturday?` in its prompt box. Tap the spark. The keyboard under
the chatbot's own input turns into the screen. Never press send. Caption:
`ChatGPT's prompt box. Nothing was sent to it.` This is the single most on-theme frame available to
any entry in the buildathon, and it costs an app install. Keep the tone dry, no dunking. If the app
blocks third-party keyboards, use another chatbot app or drop the cut.

### Not building

- **A live, reshaping iMessage bubble (`MSMessageLiveLayout`).** Size L, in the lane that was only
  just stabilised, and with one iPhone we could only show it in the Simulator. It improves the
  moment judges already believe least and adds nothing to Originality.
- **Particles, flames, keys flying off screen.** The morph is purposeful movement to a final
  position. Anything else breaks the "Apple shipped it" rule that earned the Craft score.
- **TestFlight.** No time for external review. Say so plainly in the README.

## 3. The 60-second video

Format, voice, captions, sound and end card as in `video-script.md` (4:5, 1080 x 1350, Verity,
phone audio first, hard cuts). All shots on the real iPhone 16, live network, replay off, except
where marked. Montage cuts end on the fused skeleton, which is local animation, so no wait is
shortened.

| Time | Picture | Caption | Voice |
|---|---|---|---|
| 0:00 to 0:04 | Real camera, phone in hand. WhatsApp. Spark tap, keys fuse into three cards, real places land. | `This is WhatsApp.` then `That was its keyboard.` | This is WhatsApp. That was its keyboard. |
| 0:04 to 0:07 | Screen recordings, 1.5 s each: Instagram DM, then Slack in dark mode. Spark, keys fuse, cut. | `Instagram` then `Slack` | A keyboard is the one thing iOS lets you put inside someone else's app. |
| 0:07 to 0:10 | Apple Maps search. Places appear, tap one, field reads `Toit, Indiranagar`, press Search, map flies. | `Apple Maps` | So I put an app in it. |
| 0:10 to 0:13 | ChatGPT. Draft in its prompt box, spark, the screen appears. Hold one second on the unsent field. | `ChatGPT's prompt box. Nothing was sent to it.` | Even here. |
| 0:13 to 0:22 | Back to WhatsApp, one unbroken take. Tap second place, tap `8:30`, stepper to 5: the field retypes each time. Thumb presses WhatsApp's send. Bubble lands, Maps preview renders. | `Every tap rewrites WhatsApp's own text field` then `You press send. Flint never does.` | It streams OpenUI from Claude, with real places from Monid. Every tap rewrites the message. I press send. Flint never does. |
| 0:22 to 0:28 | WhatsApp. Long-press friend's villa message, Copy, chip, split screen, tap Sam: totals move. | `The model never writes a number` | Copy a message and it answers. The maths is code. |
| 0:28 to 0:32 | Flint app, Settings: Replay mode off, then Last request: the text sent, Monid tools, cost. | `Live. Replay off. $0.00X for that screen.` (real figure) | Live, and under a cent a screen. |
| 0:32 to 0:35 | Real iPhone, iMessage. The dinner time poll goes up as a bubble. | `In iMessage the reply is a poll` | In iMessage the reply is a poll. |
| 0:35 to 0:44 | **Simulator**, two-person test conversation. Other side opens the bubble, votes `8:30`, bubble updates, sender taps `Lock 8:30`, card becomes the plan. | Persistent small tag: `Votes shown in the iOS Simulator's two-person test conversation` plus `Friends vote in the bubble` | Friends vote inside the bubble. The sender locks it. |
| 0:44 to 0:50 | Real iPhone. `Done`: the cards break back into keys. Privacy line readable for one full second. | `Reads your draft only when you tap` | Then it turns back into keys. It reads your draft only when you tap. |
| 0:50 to 0:56 | 2 x 2 grid of four screen recordings started on the same frame: WhatsApp, Instagram, Maps, ChatGPT. All four keyboards fuse at once. | `Four apps that never agreed to this. One keyboard.` | Four apps that never agreed to this. One keyboard. |
| 0:56 to 1:00 | End card. Title line replaced with the new one. | none | Flint. Burn the chat, from inside it. |

About 125 words; if Verity runs long, drop "with real places from Monid" (the caption at 0:28 and
the on-screen `Google Maps via Monid` line carry it).

The 2 x 2 grid at 0:50 is also the video thumbnail, the README's second image and the X post's
still. The 0:00 to 0:04 hook, looped, is the README hero and the post's clip.

**If a second iPhone can be borrowed for twenty minutes, do it.** A two-phone vote on a table
replaces 0:35 to 0:44 and removes the only Simulator shot. It is worth more to the Demo score than
either build addition. Otherwise the Simulator tag stays on screen for the whole shot.

**Extra shots to capture:** Instagram, Slack, Maps and ChatGPT each from the same pre-tap frame
(for the grid), Settings with Replay off and Last request, the reverse morph.

## 4. README, first screenful

Nothing above the fold describes architecture, and no placeholder survives. Order:

1. `# Flint: OpenUI inside apps that never asked for it`
2. The hook sentence from section 1, one paragraph, then `The keyboard is the app.` in bold.
3. **Hero loop**: the 4-second WhatsApp morph as a GIF or inline MP4, under 8 MB, autoplaying on
   GitHub. Directly under it one line: `▶ Watch the 60-second video` linked to YouTube.
4. **The grid still**: WhatsApp, Instagram, Apple Maps, ChatGPT, each with Flint open. Caption:
   `None of these apps shipped a line of code for this.`
5. **One line of numbers**, Game Boy style, all measured, none rounded up: keyboard extension memory
   peak in WhatsApp (measure tonight; print it next to the limit), 430 pt tall, no web view, 0
   servers, cost of the dinner screen from Last request, number of Monid endpoints (4).
6. **Is it real?** A four-row table, because both judges marked us down on proof:

   | Claim | Truth |
   |---|---|
   | The video | One real iPhone 16, live Claude and Monid, replay off. Waits are not shortened. |
   | Generated or bundled | `Late`, `When`, `Split` are hand-written OpenUI Lang, drawn by the same renderer. Everything else streams live. |
   | iMessage votes | Each vote is a new message in one `MSSession`. Voters need Flint installed. Votes in the video are from the Simulator's test conversation; we own one iPhone. |
   | Try it | No TestFlight. Build from source in five minutes; the in-app Playground with Replay mode needs no keys. |

7. `Try it` (three lines, link down to Install), then the existing Monid section **first** below the
   fold (it is our prize case), then How it works, Privacy, Install, Layout.

## 5. Order of work

| When (IST) | What |
|---|---|
| Tonight, first | Device check, 30 minutes: does the Flint keyboard appear, with network, in ChatGPT, Apple Maps search, Instagram DM, Slack? These are from memory, not verified. Apps can refuse third-party keyboards; secure fields always do. Swap any app that refuses. |
| Tonight | Build A (morph) and B (field-aware reply) in parallel. Measure peak memory in WhatsApp for the README. |
| Dec 20, 09:00 | Kill-switch decision on A, on the real phone. B is cut first if anything else is red. |
| Dec 20, daylight | Shoot. Hook first, ten takes. Then the grid takes, then everything else. |
| Dec 20, evening | Edit, upload to YouTube, README top with real media, leaderboard title and description, post. |
| Dec 21, morning | Buffer only. Nothing new after the video is public. |
