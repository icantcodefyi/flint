# Flint launch posts

Post once, when the video is ready: Dec 20, 19:30 IST (06:00 PT, 09:00 ET). Submit the entry the
minute the X post is live, because the entry is only accepted after the post is verified, and it
only collects votes once accepted. Hard latest: 23:00 IST.

Before posting, read every line against the build on the phone and delete any that is not true yet.
Lines that depend on optional work are marked.

## Submission

**Title** (49 characters, limit 80)

> Flint: the iPhone keyboard that turns into an app

**One-line description** (130 characters)

> Type "dinner saturday?" in WhatsApp. Your keyboard becomes the plan: real places, times, a poll. Tap, and the reply writes itself.

**Longer description** (367 characters). The form takes about 400; the top entries use it. Use this
one if the field allows, since the leaderboard card is where most voters decide.

> Type "dinner saturday?" in WhatsApp and the keyboard itself becomes the plan: real places nearby, times, headcount. Tap, and the reply writes itself in the text field. Copy "what do I owe?" and it becomes a split. In iMessage the reply is a card friends vote on. It reads your draft only when you tap, and it never presses send. OpenUI Lang, streamed into a keyboard.

**Track:** Wildcard. **Also tick:** Best Use of Monid, Leaderboard.
**Repo:** https://github.com/icantcodefyi/flint
**Demo:** the YouTube upload of the 60-second video.

## X post (required)

Attach the video as a native upload, not a YouTube link. The first frame must be the phone in hand
with the draft in the field. 276 characters with the link.

> I replaced my iPhone keyboard with one that doesn't type.
>
> Type "dinner saturday?" in WhatsApp and the keyboard becomes the plan. Tap, and the reply writes itself. In iMessage, friends vote in the bubble.
>
> Flint, built with @openuidev for Burn The Chat
> [project link from the entry's Share button]

First reply, straight away, so the main post stays clean:

> How it works: the model answers in OpenUI Lang, and the keyboard draws it as native SwiftUI while it streams. Places come from Monid, live. Sums are done by code. Flint reads your draft only when you tap, and you press send yourself.
>
> Code: https://github.com/icantcodefyi/flint

## LinkedIn post

Tag the OpenUI page (it is "OpenUI" on LinkedIn, @openuidev on X). Upload Brand/readme/flint-launch.mp4
natively, not as a link. Paste the project link once the entry is accepted.

> My iPhone keyboard turns into an app.
>
> It's called Flint, and it's my Wildcard entry for Burn The Chat, the OpenUI buildathon. The brief was to stop AI answering with walls of text. I tried doing it inside the chat itself.
>
> You type "Dinner Saturday?" in Messages and tap the spark. The keys fold away and the keyboard becomes a small screen: real places open that night, times, a headcount. Every tap rewrites the message in the text field. Then you press send, and it's a keyboard again.
>
> Because it's a keyboard, it works anywhere there's a text field. In Apple Maps, the same tap puts just the place name in the search box. In iMessage, the reply can be a poll your friends vote on inside the bubble.
>
> A few rules I held it to:
>
> - It reads your draft only when you tap the spark.
> - It never presses send. The message is always yours.
> - The model never does the maths. Splits and totals are computed in code.
> - It's native SwiftUI inside a keyboard extension, with no web view.
>
> How it works: Claude answers in OpenUI Lang, and the keyboard renders it natively while it streams. Monid supplies the live places, with a hard cost cap of $0.05 per screen. The typing side, swipe included, is built on Hex, an open-source keyboard by anomalyco.
>
> The code is open, and the 28-second film is below. It's on the Burn The Chat leaderboard until Dec 21.
>
> @OpenUI
> [project link]
> https://github.com/icantcodefyi/flint
>
> Music in the film: "Origami" by Scott Buckley (CC BY 4.0), scottbuckley.com.au

## Three follow-ups

Each one shows something new. The leaderboard is mentioned once, in the second. None of them asks
for a vote.

### 1. Two to three hours after launch, as a reply in the thread

What a keyboard is not allowed to do is the most interesting part of the build for other
developers, and it is honest about the limits. Attach the 6-second clip of copying a message and
the chip appearing. 259 characters.

> What iOS won't let a keyboard do, and what Flint does instead:
>
> It can't read the chat. You copy a message, and Flint reads it when you tap.
> It can't draw outside its frame. The whole app fits in 430 points.
> It can't send. It writes the reply; you press send.

### 2. Dec 21, morning IST, as a quote of the OpenUI/FX launch post

The 328 people who voted for OpenUI/FX are already signed in on the leaderboard. This tells them
there is a second build and when voting ends. Say it once. Attach the 12-second loop of the keys
giving way. 257 characters with the link.

> Earlier this week I shipped OpenUI/FX, a JavaFX renderer for OpenUI Lang. Flint is the other end of the same idea: the same language, streamed into an iPhone keyboard.
>
> Both are on the Burn The Chat leaderboard. Voting closes Dec 21.
> [project link]

### 3. Dec 21, afternoon IST, standalone, with a clip

Only if the tone rules shipped. Attach a 10-second clip: a Hinglish draft in WhatsApp, the spark,
the reply in the field. 202 characters.

> It texts the way you text.
>
> Lowercase in, lowercase out. Hinglish in, Hinglish out. No emoji unless you used one.
>
> "sat ko dinner? indiranagar side" becomes a plan and a reply that still sounds like me.

If the tone rules did not ship, use the villa split clip instead:

> Sam left after night one. One tap, and everyone's share moves.
>
> The model picks the screen. Code does the sums. It never writes a number.

## Other places, once each

- OpenUI Discord, in the showcase channel: the X post link and one line, "a keyboard and an
  iMessage app; happy to answer anything about extension limits."
- Reply to people who respond. A real answer to "why would you even do that?" is worth more than
  another post: "because the message I was about to send was going to start forty more."
- Do not post the leaderboard link in unrelated threads, do not message people asking for votes,
  and do not ask anyone to make accounts to vote. Votes that look bought can be thrown out, and the
  judged reaction score is read from real replies.

## Lines to keep handy for replies

- "It's a keyboard, so it works in every app you already have."
- "The chat app's own text field is the prompt box. Flint doesn't have one."
- "Friends need Flint installed to vote in the bubble. Everyone else still gets the plan."
- "No, it can't read your chats. iOS doesn't allow it, and I wouldn't want it to."
