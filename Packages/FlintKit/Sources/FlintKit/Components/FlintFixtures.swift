import Foundation

/// Realistic OpenUI Lang programs covering Round 2's hero scenarios and three instant starters.
/// Every program leads with `root = Screen(...)`, uses neutral demo data (You, Riya, Dev, Sam; you@upi),
/// puts any Maps URL last in Reply, and renders cleanly at keyboard size (390×430pt).
public struct FlintFixture: Identifiable, Sendable, Equatable {
    public let id: String
    public let name: String
    public let prompt: String
    public let program: String
    public let statusLine: String

    public init(
        id: String,
        name: String,
        prompt: String,
        program: String,
        statusLine: String = ""
    ) {
        self.id = id
        self.name = name
        self.prompt = prompt
        self.program = program
        self.statusLine = statusLine
    }
}

public enum FlintFixtures {
    // MARK: - Scenario 1: Dinner Saturday near Indiranagar (Hero)

    public static let dinnerIndiranagar = FlintFixture(
        id: "dinner-indiranagar",
        name: "Dinner Saturday",
        prompt: "dinner saturday?",
        program: #"""
        root = Screen("Dinner Saturday", [rail, timeRow, guestsRow, nudges, reply])
        $place = "Toit"
        $mapsUrl = "https://maps.google.com/?q=Toit+Indiranagar"
        $time = "8:00"
        $guests = 4

        places = [
          { name: "Toit", category: "Brewpub", rating: 4.6, price: "₹₹", openNow: true, distance: "0.8 km", mapsUrl: "https://maps.google.com/?q=Toit+Indiranagar", hours: "Sat 12 PM–1 AM", area: "Indiranagar" },
          { name: "Burma Burma", category: "Burmese restaurant", rating: 4.5, price: "₹₹", openNow: true, distance: "1.1 km", mapsUrl: "https://maps.google.com/?q=Burma+Burma+Indiranagar", hours: "Sat 12–11 PM", area: null },
          { name: "Smoke House Deli", category: "European restaurant", rating: 4.4, price: "₹₹", openNow: true, distance: "0.9 km", mapsUrl: "https://maps.google.com/?q=Smoke+House+Deli+Indiranagar", hours: "Sat 9 AM–11:30 PM", area: null }
        ]

        cards = @Each(places, "p", PlaceCard(
          p.name,
          p.category,
          p.rating,
          p.price,
          p.openNow,
          p.distance,
          p.mapsUrl,
          $place == p.name,
          Action([@Set($place, p.name), @Set($mapsUrl, p.mapsUrl)]),
          p.hours,
          p.area
        ))

        rail = PlaceRail(cards, $place)
        timeRow = Choices(["7:30", "8:00", "8:30", "9:00"], $time, false, "Time")
        guestsRow = Stepper("People", $guests, 1, 10, 1)
        nudges = Nudges(["Cheaper", "Closer", "Later"])
        reply = Reply(
          "dinner saturday? " + $time + " at " + $place + ", Indiranagar. " + $guests + " of us so far, in? " + $mapsUrl,
          "Insert",
          "Dinner Saturday",
          $place + " · " + $time
        )
        """#,
        statusLine: "3 places open Saturday"
    )

    // MARK: - Scenario 2: Villa Split (Copied Message Hero)

    public static let villaSplit = FlintFixture(
        id: "villa-split",
        name: "Villa Split",
        prompt: "what do i owe for the villa? 18,400 for 2 nights, 4 of us, sam left after night 1",
        program: #"""
        root = Screen("Villa split", [splitCard, upiToggle, nudges, reply], "Tap a person or night count to adjust")
        $shares = { You: 2, Riya: 2, Dev: 2, Sam: 1 }
        $includeUpi = false

        splitCard = Split(
          [
            { label: "Villa (2 nights)", amount: 18400 }
          ],
          ["You", "Riya", "Dev", "Sam"],
          $shares,
          "₹",
          "night"
        )
        upiToggle = Toggle("Include UPI", $includeUpi, "Adds you@upi to the reply")
        nudges = Nudges(["Equal split", "Add fuel"])
        reply = Reply(
          "villa split (" + @FormatPrice(18400, "₹") + "): " + @SplitSummary(18400, $shares, "₹") + ($includeUpi ? " · upi: you@upi" : ""),
          "Insert",
          "Villa split",
          @FormatPrice(18400, "₹") + " total"
        )
        """#,
        statusLine: ""
    )

    /// Backward-compatible alias for other lanes referencing `FlintFixtures.goaTripSplit`.
    public static var goaTripSplit: FlintFixture { villaSplit }

    // MARK: - Scenario 3: Rain Check (Monid Forecast)

    public static let rainCheck = FlintFixture(
        id: "rain-check",
        name: "Rain Check",
        prompt: "football sunday 7am?",
        program: #"""
        root = Screen("Football forecast", [forecast, dayRow, timeRow, nudges, reply])
        $day = "sunday"
        $time = "7:00"

        forecast = Callout("Sunday 7 AM · 10% rain, 22°C", "Saturday shows 70% rain · Sunday is clear", "positive", "cloud.sun.fill")
        dayRow = Choices(["saturday", "sunday", "monday"], $day, false, "Day")
        timeRow = Choices(["6:30", "7:00", "7:30", "8:00"], $time, false, "Kickoff")
        nudges = Nudges(["Indoor turf", "Evening"])
        reply = Reply(
          "70% rain saturday, sunday's clear. " + $day + " " + $time + "?",
          "Insert",
          "Football forecast",
          $day + " · " + $time
        )
        """#,
        statusLine: "Forecast via Monid"
    )

    // MARK: - Scenario 4: Dinner Time Poll (iMessage Moment 3 — Poll that Locks)

    public static let dinnerPoll = FlintFixture(
        id: "dinner-poll",
        name: "Dinner Poll",
        prompt: "dinner saturday? vote for a time",
        program: #"""
        root = Screen("Dinner Saturday", [pollCard, reply], "Toit, Indiranagar")
        $vote = "8:30"
        $locked = ""

        pollCard = Poll(
          [
            { label: "7:30", votes: 0 },
            { label: "8:00", votes: 0 },
            { label: "8:30", votes: 1 },
            { label: "9:00", votes: 0 }
          ],
          $vote,
          "Vote for a time",
          $locked,
          true,
          "Toit, Indiranagar",
          "Saturday",
          "https://maps.google.com/?q=Toit+Indiranagar",
          2
        )

        reply = Reply(
          $locked != "" ? "Saturday " + $locked + " at Toit, Indiranagar. https://maps.google.com/?q=Toit+Indiranagar" : "Voted " + $vote + " for Saturday at Toit, Indiranagar.",
          "Send",
          "Dinner Saturday",
          $locked != "" ? "Saturday " + $locked + " · Toit, Indiranagar" : "Vote for a time"
        )
        """#,
        statusLine: ""
    )

    // MARK: - Scenario 5: Movie Tonight Poll (iMessage Follow-up)

    public static let movieTonight = FlintFixture(
        id: "movie-tonight",
        name: "Movie Poll",
        prompt: "movie tonight? something funny",
        program: #"""
        root = Screen("Movie tonight", [movies, pollCard, timeRow, nudges, reply], "Tap a pick to vote")
        $vote = "The Nice Guys"
        $time = "8:30"
        $locked = ""

        movies = OptionRail([
          { title: "The Nice Guys", subtitle: "Buddy Comedy", rating: 4.6 },
          { title: "Game Night", subtitle: "Mystery Comedy", rating: 4.4 },
          { title: "Palm Springs", subtitle: "Sci-Fi Comedy", rating: 4.5 }
        ], $vote)

        pollCard = Poll([
          { label: "The Nice Guys", detail: "Buddy Comedy", votes: 0 },
          { label: "Game Night", detail: "Mystery Comedy", votes: 0 },
          { label: "Palm Springs", detail: "Sci-Fi Comedy", votes: 0 }
        ], $vote, "Group vote", $locked, true, "Movie night", "Tonight", null, 3)

        timeRow = TimePicker(["8:00", "8:30", "9:00", "9:30"], $time, "Watch at", true)
        nudges = Nudges(["Shorter", "Hindi", "Newer"])
        reply = Reply(
          "down for " + $vote + " at " + $time + " tonight?",
          "Send",
          "Movie tonight",
          $vote + " · " + $time
        )
        """#,
        statusLine: "3 comedy picks"
    )

    // MARK: - Scenario 6: Airport Pickup (Playground Copied Message — Honest, No Invented Gates)

    public static let airportPickup = FlintFixture(
        id: "airport-pickup",
        name: "Airport Pickup",
        prompt: "can you pick me up from the airport, landing 6:40",
        program: #"""
        root = Screen("Airport pickup", [banner, leavePicker, etaPicker, reply])
        $leave = "6:15"
        $eta = "7:00"

        banner = Callout("Landing 6:40", "Arrivals pickup", "neutral", "airplane.arrival")
        leavePicker = TimePicker(["6:00", "6:15", "6:30", "6:45"], $leave, "Leave at", true)
        etaPicker = TimePicker(["6:45", "7:00", "7:15"], $eta, "At arrivals by", true)
        reply = Reply(
          "landing 6:40, leaving at " + $leave + ", i'll be at arrivals by " + $eta,
          "Insert",
          "Airport pickup",
          "Arrivals by " + $eta
        )
        """#,
        statusLine: ""
    )

    // MARK: - Instant Starter 1: Late (Zero-Wait Bundled Program)

    public static let starterLate = FlintFixture(
        id: "starter-late",
        name: "Late",
        prompt: "running late",
        program: #"""
        root = Screen("Running late", [minsRow, reasonRow, reply])
        $mins = "10"
        $reason = "None"

        minsRow = Choices(["5", "10", "15", "20"], $mins, false, "Minutes late")
        reasonRow = Choices(["None", "Traffic", "On a call", "Parking"], $reason, false, "Reason")
        reply = Reply(
          "running " + $mins + " late, sorry" + ($reason != "None" ? " (" + $reason + ")" : ""),
          "Insert",
          "Running late",
          $mins + " min"
        )
        """#,
        statusLine: ""
    )

    // MARK: - Instant Starter 2: When (Zero-Wait Bundled Program)

    public static let starterWhen = FlintFixture(
        id: "starter-when",
        name: "When",
        prompt: "when are you free?",
        program: #"""
        root = Screen("When are you free", [daysRow, timeRow, reply])
        $days = ["thu", "sat"]
        $after = "7"

        daysRow = Choices(["thu", "fri", "sat", "sun"], $days, true, "Days")
        timeRow = Choices(["6", "7", "8", "9"], $after, false, "After")
        reply = Reply(
          "i can do " + @Join($days, " or ") + " after " + $after,
          "Insert",
          "When are you free",
          @Join($days, " / ")
        )
        """#,
        statusLine: ""
    )

    // MARK: - Instant Starter 3: Split (Zero-Wait Bundled Program)

    public static let starterSplit = FlintFixture(
        id: "starter-split",
        name: "Quick Split",
        prompt: "split a bill",
        program: #"""
        root = Screen("Quick split", [amountStepper, peopleStepper, reply])
        $total = 4800
        $people = 4

        amountStepper = Stepper("Total", $total, 200, 50000, 200, "₹")
        peopleStepper = Stepper("People", $people, 2, 12, 1)
        base = @Floor($total / $people)
        rem = $total - base * $people
        rest = $people - rem
        reply = Reply(
          rem == 0 ? @FormatPrice(base, "₹") + " each" : rem + (rem == 1 ? " pays " : " pay ") + @FormatPrice(base + 1, "₹") + ", " + rest + (rest == 1 ? " pays " : " pay ") + @FormatPrice(base, "₹"),
          "Insert",
          "Quick split",
          @FormatPrice($total, "₹") + " / " + $people
        )
        """#,
        statusLine: ""
    )

    // MARK: - Empty Result Fixture (Preview / Testing)

    public static let emptyPlaces = FlintFixture(
        id: "empty-places",
        name: "No Results",
        prompt: "dinner saturday near indiranagar",
        program: #"""
        root = Screen("Dinner Saturday", [rail, timeRow, reply])
        $place = ""
        $time = "8:00"

        rail = PlaceRail([], $place, "Nothing open near Indiranagar on Saturday.")
        timeRow = Choices(["7:30", "8:00", "8:30", "9:00"], $time, false, "Time")
        reply = Reply(
          "dinner saturday around " + $time + "?",
          "Insert",
          "Dinner Saturday",
          $time
        )
        """#,
        statusLine: "0 places open Saturday"
    )

    /// The three instant zero-wait starter programs (exposed for Engine's `FlintStarters`).
    public static let starters: [FlintFixture] = [
        starterLate,
        starterWhen,
        starterSplit,
    ]

    /// All bundled scenarios and starters rendered in `FlintGallery`.
    public static let all: [FlintFixture] = [
        dinnerIndiranagar,
        villaSplit,
        rainCheck,
        dinnerPoll,
        movieTonight,
        airportPickup,
        starterLate,
        starterWhen,
        starterSplit,
    ]
}
