import Foundation

/// Realistic OpenUI Lang programs covering the 4 demo scenarios in BRIEF.md plus 4 everyday chat flows.
/// Every program leads with `root = Screen(...)` and hoisted child statements so streaming renders top-down immediately.
public struct FlintFixture: Identifiable, Sendable, Equatable {
    public let id: String
    public let name: String
    public let prompt: String
    public let program: String

    public init(id: String, name: String, prompt: String, program: String) {
        self.id = id
        self.name = name
        self.prompt = prompt
        self.program = program
    }
}

public enum FlintFixtures {
    // MARK: - Demo Scenario 1: Dinner near Indiranagar
    public static let dinnerIndiranagar = FlintFixture(
        id: "dinner-indiranagar",
        name: "Dinner Saturday",
        prompt: "dinner saturday? somewhere near indiranagar, not too pricey",
        program: #"""
        root = Screen("Dinner Saturday", [rail, timeRow, guestsRow, reply], "3 places open near Indiranagar")
        $place = "Toit"
        $price = "~₹1,400 for two"
        $mapsUrl = "https://maps.google.com/?q=Toit+Indiranagar"
        $time = "8:30 PM"
        $guests = 2

        places = [
          { name: "Toit", area: "100 Feet Rd, Indiranagar", rating: 4.6, price: "~₹1,400 for two", openNow: true, distance: "0.8 km", mapsUrl: "https://maps.google.com/?q=Toit+Indiranagar" },
          { name: "Burma Burma", area: "12th Main, Indiranagar", rating: 4.5, price: "~₹1,500 for two", openNow: true, distance: "1.1 km", mapsUrl: "https://maps.google.com/?q=Burma+Burma+Indiranagar" },
          { name: "Smoke House Deli", area: "100 Feet Rd, Indiranagar", rating: 4.4, price: "~₹1,600 for two", openNow: true, distance: "0.9 km", mapsUrl: "https://maps.google.com/?q=Smoke+House+Deli+Indiranagar" },
          { name: "Bologna", area: "12th Main, Indiranagar", rating: 4.5, price: "~₹1,300 for two", openNow: false, distance: "1.4 km", mapsUrl: "https://maps.google.com/?q=Bologna+Indiranagar" }
        ]

        cards = @Each(places, "p", PlaceCard(
          p.name,
          p.area,
          p.rating,
          p.price,
          p.openNow,
          p.distance,
          p.mapsUrl,
          $place == p.name,
          Action([@Set($place, p.name), @Set($price, p.price), @Set($mapsUrl, p.mapsUrl)])
        ))

        rail = PlaceRail(cards, $place)
        timeRow = Choices(["7:30 PM", "8:00 PM", "8:30 PM", "9:00 PM"], $time, false, "Time")
        guestsRow = Stepper("Table for", $guests, 1, 10, 1, "people")
        reply = Reply(
          "Saturday " + $time + " at " + $place + ", Indiranagar (" + $price + ") for " + $guests + " — " + $mapsUrl + " In?",
          "Send",
          "Dinner Saturday",
          $place + " · " + $time
        )
        """#
    )

    // MARK: - Demo Scenario 2: Goa Trip Bill Split
    public static let goaTripSplit = FlintFixture(
        id: "goa-trip-split",
        name: "Goa Split",
        prompt: "split the goa trip: 18,400 for stays, 6,200 fuel, 4 of us, sam didn't come on day 2",
        program: #"""
        root = Screen("Goa trip split", [splitCard, upiToggle, reply], "Tap a person to toggle, or tap days to adjust")
        $shares = { Aniruddh: 2, Riya: 2, Dev: 2, Sam: 1 }
        $includeUpi = true

        splitCard = Split(
          [
            { label: "Stays", amount: 18400 },
            { label: "Fuel", amount: 6200 }
          ],
          ["Aniruddh", "Riya", "Dev", "Sam"],
          $shares,
          "₹",
          "day"
        )
        upiToggle = Toggle("Include UPI ID", $includeUpi, "Adds aniruddh@okicici to the reply")
        reply = Reply(
          "Goa split (" + @FormatPrice(24600, "₹") + "): " + @SplitSummary(24600, $shares, "₹") + ($includeUpi ? " — UPI: aniruddh@okicici" : ""),
          "Send",
          "Goa trip split",
          @FormatPrice(24600, "₹") + " total"
        )
        """#
    )

    // MARK: - Demo Scenario 3: Movie Tonight Poll
    public static let movieTonight = FlintFixture(
        id: "movie-tonight",
        name: "Movie Tonight",
        prompt: "movie tonight? something funny",
        program: #"""
        root = Screen("Movie tonight", [movies, pollCard, showtimeRow, reply], "Vote updates the live card")
        $movie = "The Nice Guys"
        $showtime = "8:15 PM"
        $vote = "The Nice Guys"

        movies = OptionRail([
          { title: "The Nice Guys", subtitle: "1h 56m · Buddy Comedy", detail: "PVR Orion", badge: "8:15 PM", rating: 7.4 },
          { title: "Game Night", subtitle: "1h 40m · Mystery Comedy", detail: "INOX Garuda", badge: "8:45 PM", rating: 6.9 },
          { title: "Superbad", subtitle: "1h 53m · Classic Comedy", detail: "PVR Forum", badge: "9:30 PM", rating: 7.6 }
        ], $movie)

        pollCard = Poll([
          { label: "The Nice Guys", detail: "8:15 PM · PVR Orion", votes: 2 },
          { label: "Game Night", detail: "8:45 PM · INOX Garuda", votes: 1 },
          { label: "Superbad", detail: "9:30 PM · PVR Forum", votes: 0 }
        ], $vote, "Group vote")

        showtimeRow = Choices(["7:30 PM", "8:15 PM", "8:45 PM", "9:30 PM"], $showtime, false, "Showtime")
        reply = Reply(
          "Voted " + $vote + " for tonight (" + $showtime + ") — picking " + $movie + " if everyone's in.",
          "Send",
          "Movie tonight",
          $vote + " · " + $showtime
        )
        """#
    )

    // MARK: - Demo Scenario 4: Airport Pickup
    public static let airportPickup = FlintFixture(
        id: "airport-pickup",
        name: "Airport Pickup",
        prompt: "can you pick me up from the airport, landing 6:40",
        program: #"""
        root = Screen("Airport pickup", [flightBanner, terminalMap, leavePicker, gateChoices, reply], "BLR Terminal 2")
        $leaveAt = "6:10 PM"
        $gate = "Arrivals Gate 4"

        flightBanner = Callout("Landing 6:40 PM · Terminal 2", "Leave around 6:10 PM to reach by 6:50 PM", "positive", "airplane.arrival")
        terminalMap = MapLink("Kempegowda Int'l Terminal 2", "https://maps.google.com/?q=Kempegowda+International+Airport+Terminal+2", "NH 44 via Hebbal", "34 km", "42 min")
        leavePicker = TimePicker(["5:55 PM", "6:10 PM", "6:20 PM", "6:30 PM"], $leaveAt, "Leave at", true)
        gateChoices = Choices(["Arrivals Gate 4", "P2 Short Stay", "Curbside"], $gate, false, "Meet at")
        reply = Reply(
          "Leaving at " + $leaveAt + ", I'll be at " + $gate + " by 6:50 PM.",
          "Send",
          "Airport pickup",
          "Leave " + $leaveAt + " · " + $gate
        )
        """#
    )

    // MARK: - Scenario 5: Weekend Packing Checklist
    public static let weekendPacking = FlintFixture(
        id: "weekend-packing",
        name: "Coorg Packing",
        prompt: "what do we still need to pack for coorg?",
        program: #"""
        root = Screen("Coorg packing", [list, rainToggle, reply], "Check what you can bring")
        $packed = ["Power bank", "Bluetooth speaker", "First-aid kit"]
        $rainCovers = true

        list = Checklist(
          ["Power bank", "Bluetooth speaker", "First-aid kit", "Extra car charger", "Torch"],
          $packed,
          "I'll bring"
        )
        rainToggle = Toggle("Pack rain covers", $rainCovers, "Light showers forecast Saturday evening")
        reply = Reply(
          "I've got: " + @Join($packed, ", ") + ($rainCovers ? " + rain covers." : "."),
          "Send",
          "Coorg packing",
          @Count($packed) + " items claimed"
        )
        """#
    )

    // MARK: - Scenario 6: Coffee Tomorrow Morning
    public static let coffeeCatchup = FlintFixture(
        id: "coffee-catchup",
        name: "Coffee Morning",
        prompt: "coffee tomorrow morning?",
        program: #"""
        root = Screen("Coffee tomorrow", [cafes, timePicker, breakfastToggle, reply], "Open by 8 AM")
        $cafe = "Araku Coffee"
        $time = "9:15 AM"
        $breakfast = false

        cafes = PlaceRail([
          PlaceCard("Araku Coffee", "12th Main, Indiranagar", 4.6, "~₹700 for two", true, "0.7 km", "https://maps.google.com/?q=Araku+Coffee+Indiranagar"),
          PlaceCard("Blue Tokai", "CMH Rd, Indiranagar", 4.5, "~₹600 for two", true, "1.0 km", "https://maps.google.com/?q=Blue+Tokai+Indiranagar"),
          PlaceCard("Subko Craft", "Koramangala", 4.7, "~₹850 for two", true, "3.6 km", "https://maps.google.com/?q=Subko+Bengaluru")
        ], $cafe)
        timePicker = TimePicker(["8:30 AM", "9:15 AM", "10:00 AM", "10:45 AM"], $time, "Time", true)
        breakfastToggle = Toggle("Grab breakfast too", $breakfast)
        reply = Reply(
          "Tomorrow " + $time + " at " + $cafe + ($breakfast ? " for coffee and breakfast?" : " for coffee?"),
          "Send",
          "Coffee tomorrow",
          $cafe + " · " + $time
        )
        """#
    )

    // MARK: - Scenario 7: Team Lunch Poll
    public static let teamLunchPoll = FlintFixture(
        id: "team-lunch-poll",
        name: "Team Lunch",
        prompt: "where should the team order lunch from?",
        program: #"""
        root = Screen("Team lunch", [pollCard, details, reply], "Ordering at 12:30 PM")
        $lunch = "Meghana Biryani"
        $headcount = 6
        $diet = ["Veg", "Spicy"]

        pollCard = Poll([
          { label: "Meghana Biryani", detail: "35 min · ~₹320/person", votes: 3 },
          { label: "California Burrito", detail: "25 min · ~₹290/person", votes: 2 },
          { label: "Truffles", detail: "40 min · ~₹380/person", votes: 1 }
        ], $lunch, "Where from?")

        details = Stack([
          Stepper("Order for", $headcount, 2, 20, 1, "people"),
          Choices(["Veg", "Non-veg", "No nuts", "Spicy"], $diet, true, "Preferences")
        ], "sm", false)

        reply = Reply(
          "Team lunch: " + $lunch + " for " + $headcount + " (" + @Join($diet, ", ") + ").",
          "Send",
          "Team lunch",
          $lunch + " · " + $headcount + " people"
        )
        """#
    )

    // MARK: - Scenario 8: Morning 5K Run
    public static let morningRun = FlintFixture(
        id: "morning-run",
        name: "Cubbon 5K",
        prompt: "5k at cubbon park tomorrow?",
        program: #"""
        root = Screen("Cubbon Park 5K", [weather, parkMap, startPicker, paceChoices, routeInfo, reply], "Tomorrow morning")
        $startTime = "6:15 AM"
        $pace = "Steady 5:30/km"

        weather = Callout("21°C · Clear tomorrow morning", "Sunrise 6:12 AM · Low humidity", "neutral", "sun.max.fill")
        parkMap = MapLink("Cubbon Park · Queen's Statue", "https://maps.google.com/?q=Cubbon+Park+Queens+Statue", "MG Road entrance", "3.2 km", "11 min")
        startPicker = TimePicker(["6:00 AM", "6:15 AM", "6:30 AM"], $startTime, "Start time", true)
        paceChoices = Choices(["Easy 6:00/km", "Steady 5:30/km", "Tempo 5:00/km"], $pace, false, "Pace")
        routeInfo = Row([
          Text("Route:", "muted"),
          Text("Inner loop · 5.0 km flat", "body")
        ], "xs", "center")
        reply = Reply(
          "In for 5K at Cubbon Park tomorrow at " + $startTime + " (" + $pace + "). Meet at Queen's Statue?",
          "Send",
          "Cubbon Park 5K",
          $startTime + " · " + $pace
        )
        """#
    )

    /// All 8 bundled fixtures (first 4 are the BRIEF.md demo scenarios).
    public static let all: [FlintFixture] = [
        dinnerIndiranagar,
        goaTripSplit,
        movieTonight,
        airportPickup,
        weekendPacking,
        coffeeCatchup,
        teamLunchPoll,
        morningRun,
    ]
}
