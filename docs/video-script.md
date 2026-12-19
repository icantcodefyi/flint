# Flint demo video: 60 seconds

One real iPhone 16 screen recording, one two-phone shot, voiceover on top. Every second of screen
is the real app in the real WhatsApp and iMessage. No simulator, no replay mode, no mockups, no
sped-up waiting. If a take is slow, shoot it again.

## Format

- **Master: 1080 × 1350 (4:5), 60 fps.** It fills the X and LinkedIn feed on a phone. Upload the same
  file to YouTube for the submission link.
- **Crop to the bottom two thirds of the phone screen.** The status bar and chat header are dead
  pixels; the story is the last two bubbles, the text field and the keyboard. Show the whole screen
  once, for one second, to establish that it is WhatsApp.
- **Sound: the phone's own audio first.** Key clicks, the strike, WhatsApp's send, iMessage's
  receive. No music for the first three seconds. After that the existing "Return key" score at low
  gain, ducked under the voice. Mix to −14 LUFS as before.
- **Voice:** Verity, same settings as the OpenUI/FX video. Calm, a little dry. 113 words.
- **Captions:** same pipeline (IBM Plex Sans Bold, dark box, light text), with the spoken-word
  highlight changed to Flint orange `#FF5A1F`. Sentence case. Bottom of frame is the keyboard, so
  captions sit at the top, over the cropped-out header area.
- **No zooms, no whip transitions, no title card at the start.** Hard cuts only.

## The first three seconds

Open mid-action. No logo, no "hi", no black frame.

- **Picture:** real camera, locked off, the iPhone in a hand, filling most of the frame. WhatsApp
  group "Saturday crew". `dinner saturday?` is already in the field. At 0.4 s the thumb taps the
  orange spark. The orange line runs across the draft, the keys fade, the keyboard grows, and three
  restaurant cards land where the keys were.
- **Sound:** two key clicks, then the strike.
- **Voice (starts at 0.3 s):** "My keyboard doesn't type any more."
- **Caption:** `My keyboard doesn't type any more.`

A thumb on glass and a keyboard turning into restaurants is the whole pitch. If a viewer leaves
after three seconds, they still saw it. This shot is the only one filmed with a camera; it is also
the proof that this is a phone and not a render.

## Script

| Time | Picture | Voice | Caption |
|---|---|---|---|
| 0:00 to 0:03 | Hook, real camera. Keys give way to three places. | My keyboard doesn't type any more. | My keyboard doesn't type any more. |
| 0:03 to 0:07 | Cut to screen recording, same moment from the tap. Status line `Looking near Indiranagar`, then `3 places open Saturday`. Source line `Google Maps via Monid` visible. | It builds the app the message needed. Real places near me, live. | Real places, live, via Monid |
| 0:07 to 0:14 | Tap the second place. Tap `8:30`. Stepper to 5. With each tap the text in WhatsApp's field retypes. | Every tap rewrites the message, in WhatsApp's own text field. | Every tap rewrites the message |
| 0:14 to 0:17 | Thumb taps WhatsApp's send. Bubble lands, the Maps preview renders. Keyboard shrinks to keys. | I press send. Flint never does. | You press send. Flint never does. |
| 0:17 to 0:23 | Three hard cuts, two seconds each. Slack, dark mode: `football sunday 7am?` becomes day chips with rain chances. Instagram DM: the `Late` starter, tap `10`, field reads `running 10 late, sorry`. Notes: any screen. | It's a keyboard, so it works in every app you already have. | Works in every app you already have |
| 0:23 to 0:33 | WhatsApp. Friend's bubble: `what do i owe for the villa? 18,400 for 2 nights, 4 of us, sam left after night 1`. Long-press, Copy. Spark bar chip: `Reply to copied message`. Tap. Split screen appears with Sam at one night. Tap Sam back to two, then to one: totals move. Field reads `₹5,257 each, sam ₹2,629`. | Copy a message and Flint answers it. Sam left after night one. The maths is done by code. The model never writes a number. | The model never writes a number |
| 0:33 to 0:36 | Two iPhones side by side on a table, real camera, or two synced screen recordings. Left: Flint in iMessage, the dinner plan as a time poll. Tap send. | In iMessage, the reply isn't text. | In iMessage, the reply isn't text |
| 0:36 to 0:46 | Right phone: the bubble arrives, Riya opens it, taps `8:30`. Left phone: the bubble updates, caption `Riya voted 8:30`. Left votes. | It's the interface. Your friends tap it, and the message updates. | Friends vote inside the bubble |
| 0:46 to 0:51 | Left taps `Lock 8:30`. The card becomes `Saturday 8:30 · Toit, Indiranagar` with Open in Maps. It arrives on the right phone. | Then the plan locks itself. | The chat got decided, not longer |
| 0:51 to 0:56 | Back to the single phone. Keys. The spark bar line is readable: `Flint reads your draft only when you tap the spark.` Tap the spark once more; keys give way again. | No chat window. No prompt box. It reads your draft only when you tap. | Reads your draft only when you tap |
| 0:56 to 1:00 | End card. | Flint. Burn the chat, inside the chat. | none |

Voiceover as one block, for the recording session:

> My keyboard doesn't type any more. It builds the app the message needed. Real places near me,
> live. Every tap rewrites the message, in WhatsApp's own text field. I press send. Flint never
> does. It's a keyboard, so it works in every app you already have. Copy a message and Flint answers
> it. Sam left after night one. The maths is done by code. The model never writes a number. In
> iMessage, the reply isn't text. It's the interface. Your friends tap it, and the message updates.
> Then the plan locks itself. No chat window. No prompt box. It reads your draft only when you tap.
> Flint. Burn the chat, inside the chat.

## End card

Four seconds. System background (white in light), nothing animated except the spark mark drawing
itself once in 400 ms.

- Spark mark, Flint orange, 96 px.
- `Flint`, system font, semibold, large.
- `Burn the chat, inside the chat.`
- `An iPhone keyboard and iMessage app. OpenUI Lang, Claude, Monid.`
- `github.com/icantcodefyi/flint` (use the real repo URL at export time)
- `On the Burn The Chat leaderboard until Dec 21`

No QR code, no "please vote", no social handles wall.

## Shot list

| # | Shot | How | Notes |
|---|---|---|---|
| 1 | Hook, phone in hand | Real camera on a tripod, daylight from a window, matte dark surface behind | Shoot ten takes. Keep the fastest live one. Thumb must not cover the spark bar. |
| 2 | Dinner, full flow | Screen recording | One unbroken take from the spark tap to the sent bubble. This take supplies 0:03 to 0:17. |
| 3 | Slack rain check | Screen recording, dark mode | Shows dark mode and a second Monid endpoint. |
| 4 | Instagram DM, Late starter | Screen recording | Instant, no network. Proves the zero-wait path. |
| 5 | Notes | Screen recording | Two seconds. Any screen. Drop it first if time is short. |
| 6 | Villa split from a copied message | Screen recording | Include the long-press and Copy; that is how Flint learns what the friend said. |
| 7 | Two phones, poll and lock | Real camera top-down, or two screen recordings started together | Second phone needs the build installed. Rehearse the tap order. |
| 8 | Keys and privacy line | Screen recording | Hold one full second so the line can be read. |
| 9 | End card | Brand export | |

## Before filming

- Both phones: Do Not Disturb, 100% battery or plugged in off-frame, Wi-Fi with a strong signal,
  brightness matched, same appearance (light) except the Slack shot.
- Chat names are the brief's test names (Riya, Sam) on accounts we control. No real friend's name,
  photo or number appears without their say-so.
- Settings > Flint: Full Access on, place label `Indiranagar, Bengaluru`, replay mode **off**.
  If iOS asks for paste permission, set Paste from Other Apps to Allow beforehand.
- Clear the threads so the last two bubbles above the field are the ones that matter.
- Warm the model and Monid with one throwaway request before each take.
- Screen recordings do not show touches. Every tap in the script lands on something with a visible
  pressed or selected state. If a tap is unclear in the edit, reshoot; do not paint fake dots.

## Honesty rules for the edit

- Cuts between scenes are fine. Shortening the wait inside a scene is not.
- If a shot uses a starter (bundled program), the caption does not say "generated".
- The two-phone shot shows a new message per vote. Do not caption it "real-time".
- If moment 3 is filmed on one phone because there was no second device, the voice line becomes
  "In iMessage, the reply is a card your friends can open and vote on," over the send only.
