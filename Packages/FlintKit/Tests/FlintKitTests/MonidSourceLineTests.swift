import Foundation
import OpenUI
import Testing
@testable import FlintKit

@Suite("Monid source line")
struct MonidSourceLineTests {
    @Test("Maps known and discovered Monid endpoints to concise human-readable source names")
    func sourceNaming() throws {
        let cases: [(provider: String, endpoint: String, providerName: String?, expected: String)] = [
            ("crawl4ai", "/google/maps-places", nil, "Google Maps via Monid"),
            ("crawl4ai", "/google/maps-reviews", nil, "Google Maps via Monid"),
            ("crawl4ai", "/open-meteo/forecast", nil, "Open-Meteo via Monid"),
            ("litescrape", "/google-play/movies", nil, "Google Play via Monid"),
            ("crawl4ai", "/google/news", nil, "Google News via Monid"),
            ("crawl4ai", "/coingecko/markets", nil, "CoinGecko via Monid"),
            ("openweather", "/v1/forecast", "OpenWeather", "OpenWeather via Monid"),
            ("crawl4ai", "/yelp/businesses", "Crawl4AI", "Yelp via Monid"),
            ("crawl4ai", "/google/flights", nil, "Google Flights via Monid"),
            ("serp-api", "/search", nil, "Serp Api via Monid"),
            ("", "", nil, "Monid"),
        ]

        for entry in cases {
            let run = FlintMonidRun(
                provider: entry.provider,
                endpoint: entry.endpoint,
                providerName: entry.providerName,
                costUSD: nil
            )
            let line = try #require(FlintMonidSourceLine.make(runs: [run], isLive: true))
            #expect(line.sourceText == entry.expected)
            #expect(line.displayText == entry.expected)
        }
    }

    @Test("Formats sub-cent, cent, dollar, zero, and tiny costs for display and VoiceOver")
    func costFormatting() throws {
        let cases: [(usd: String, display: String, voiceOverCost: String)] = [
            ("0.004", "$0.004", "0.4 cents"),
            ("0.00086", "$0.0009", "0.09 cents"),
            ("0.00095", "$0.001", "0.1 cents"),
            ("0.00015", "$0.0002", "0.02 cents"),
            ("0.00004", "<$0.0001", "under 0.01 cents"),
            ("0", "$0.00", "0 cents"),
            ("0.01", "$0.01", "1 cent"),
            ("0.015", "$0.015", "1.5 cents"),
            ("0.05", "$0.05", "5 cents"),
            ("1.25", "$1.25", "$1.25"),
        ]

        for entry in cases {
            let cost = try #require(Decimal(string: entry.usd, locale: Locale(identifier: "en_US_POSIX")))
            let run = FlintMonidRun(
                provider: "crawl4ai",
                endpoint: "/google/maps-places",
                costUSD: cost
            )
            let line = try #require(FlintMonidSourceLine.make(runs: [run], isLive: true))
            #expect(line.costText == entry.display)
            #expect(line.displayText == "Google Maps via Monid · \(entry.display)")
            #expect(line.accessibilityLabel == "Data from Google Maps via Monid, cost \(entry.voiceOverCost)")
        }
    }

    @Test("Shows only the source when settled cost is unknown or invalid")
    func unknownCostOmitsAmount() throws {
        let unknownRun = FlintMonidRun(
            provider: "crawl4ai",
            endpoint: "/google/maps-places",
            costUSD: nil
        )
        let line = try #require(FlintMonidSourceLine.make(runs: [unknownRun], isLive: true))
        #expect(line.sourceText == "Google Maps via Monid")
        #expect(line.costText == nil)
        #expect(line.displayText == "Google Maps via Monid")
        #expect(line.accessibilityLabel == "Data from Google Maps via Monid")

        // Negative or NaN costs are never displayed or estimated.
        let negativeRun = FlintMonidRun(provider: "crawl4ai", endpoint: "/google/maps-places", costUSD: -0.004)
        let negLine = try #require(FlintMonidSourceLine.make(runs: [negativeRun], isLive: true))
        #expect(negLine.costText == nil)
        #expect(negLine.displayText == "Google Maps via Monid")

        let nanRun = FlintMonidRun(provider: "crawl4ai", endpoint: "/google/maps-places", costUSD: .nan)
        let nanLine = try #require(FlintMonidSourceLine.make(runs: [nanRun], isLive: true))
        #expect(nanLine.costText == nil)

        // If any settled run on the screen has unknown cost, never show a partial sum.
        let knownRun = FlintMonidRun(provider: "crawl4ai", endpoint: "/open-meteo/forecast", costUSD: 0.001)
        let mixed = try #require(FlintMonidSourceLine.make(runs: [knownRun, unknownRun], isLive: true))
        #expect(mixed.sourceText == "Open-Meteo & Google Maps via Monid")
        #expect(mixed.costText == nil)
        #expect(mixed.displayText == "Open-Meteo & Google Maps via Monid")
        #expect(mixed.accessibilityLabel == "Data from Open-Meteo & Google Maps via Monid")
    }

    @Test("Deduplicates repeated sources and sums settled costs across runs on one screen")
    func multipleRunsOnSameScreen() throws {
        let places = FlintMonidRun(provider: "crawl4ai", endpoint: "/google/maps-places", costUSD: Decimal(string: "0.00086")!)
        let reviews = FlintMonidRun(provider: "crawl4ai", endpoint: "/google/maps-reviews", costUSD: Decimal(string: "0.00050")!)
        let combined = try #require(FlintMonidSourceLine.make(runs: [places, reviews], isLive: true))
        #expect(combined.sourceText == "Google Maps via Monid")
        #expect(combined.costText == "$0.0014")
        #expect(combined.displayText == "Google Maps via Monid · $0.0014")

        let weather = FlintMonidRun(provider: "crawl4ai", endpoint: "/open-meteo/forecast", costUSD: Decimal(string: "0.00095")!)
        let twoSources = try #require(FlintMonidSourceLine.make(runs: [places, weather], isLive: true))
        #expect(twoSources.sourceText == "Google Maps & Open-Meteo via Monid")
        #expect(twoSources.costText == "$0.0018")
        #expect(twoSources.accessibilityLabel == "Data from Google Maps & Open-Meteo via Monid, cost 0.18 cents")
    }

    @Test("Hidden in Replay mode, for empty runs, bundled starters, and untrusted cards")
    @MainActor
    func hiddenForReplayStartersAndUntrustedCards() async throws {
        let sampleRun = FlintMonidRun(provider: "crawl4ai", endpoint: "/google/maps-places", costUSD: 0.004)
        #expect(FlintMonidSourceLine.make(runs: [sampleRun], isLive: false) == nil)
        #expect(FlintMonidSourceLine.make(runs: [], isLive: true) == nil)

        // Full Replay session with a recorded Monid tool output (dinner.json contains costUsd) stays hidden.
        let replaySession = FlintSession(engine: .replay())
        replaySession.ask("dinner saturday?", context: .init(surface: .keyboard, draft: "dinner saturday?"))
        let deadline = ContinuousClock.now + .seconds(20)
        while ContinuousClock.now < deadline {
            if replaySession.phase == .done { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(replaySession.phase == .done)
        #expect(replaySession.monidSourceLine == nil)
        #expect(!replaySession.supportsLiveMonidSource)

        // Bundled starters never show or reserve a live Monid source line even on a live engine.
        let liveSession = FlintSession(engine: .live())
        for starter in [FlintStarters.late, FlintStarters.when, FlintStarters.split] {
            liveSession.open(starter, surface: .keyboard)
            #expect(liveSession.monidSourceLine == nil)
            #expect(!liveSession.supportsLiveMonidSource)
        }

        // Untrusted iMessage cards stay offline and never show a live Monid source line.
        let sharedCard = FlintCard(
            title: "Dinner",
            program: #"root = Screen("Dinner", [reply])"# + "\n"
                + #"places = Query("monid_run", {provider: "crawl4ai", endpoint: "/google/maps-places"}, {rows: []})"# + "\n"
                + #"reply = Reply("dinner?")"#,
            stateJSON: "{}"
        )
        liveSession.open(sharedCard, surface: .messages, trusted: false)
        #expect(liveSession.monidSourceLine == nil)
        #expect(!liveSession.supportsLiveMonidSource)
    }

    @Test("ToolProgress surfaces live settled runs only after completion and ignores failed or replay runs")
    @MainActor
    func toolProgressAndBudgetSettlement() throws {
        var budget = ScreenBudget()
        let cap = try budget.reserve(0.004)
        budget.settle(cap: cap, cost: 0.004)
        #expect(budget.settled == 0.004)

        let lookup = Lookup("monid_run", try OpenUIValue(json:
            #"{"provider":"crawl4ai","endpoint":"/google/maps-places","input":{"location":"Indiranagar"}}"#))
        let settledRun = FlintMonidRun(provider: "crawl4ai", endpoint: "/google/maps-places", costUSD: budget.settled)

        // Live progress waits until the in-flight lookup finishes before exposing the source line.
        let liveProgress = ToolProgress(live: true)
        let id = UUID()
        liveProgress.receive(.started(id, lookup), request: "dinner saturday?")
        #expect(liveProgress.sourceLine == nil)
        liveProgress.receive(.billed(budget.settled), request: "dinner saturday?")
        liveProgress.receive(.settled(id, settledRun), request: "dinner saturday?")
        #expect(liveProgress.sourceLine == nil)
        liveProgress.receive(.finished(id, .object(["rows": .array([])])), request: "dinner saturday?")
        let line = try #require(liveProgress.sourceLine)
        #expect(line.displayText == "Google Maps via Monid · $0.004")
        #expect(line.accessibilityLabel == "Data from Google Maps via Monid, cost 0.4 cents")

        // A billed-but-failed run (no .settled event) never surfaces a source line.
        let failedProgress = ToolProgress(live: true)
        let failID = UUID()
        failedProgress.receive(.started(failID, lookup), request: "dinner saturday?")
        failedProgress.receive(.billed(0.004), request: "dinner saturday?")
        failedProgress.receive(.finished(failID, nil), request: "dinner saturday?")
        #expect(failedProgress.sourceLine == nil)

        // Replay progress never exposes a source line even if settled is received.
        let replayProgress = ToolProgress(live: false)
        let replayID = UUID()
        replayProgress.receive(.started(replayID, lookup), request: "dinner saturday?")
        replayProgress.receive(.settled(replayID, settledRun), request: "dinner saturday?")
        replayProgress.receive(.finished(replayID, .object(["rows": .array([])])), request: "dinner saturday?")
        #expect(replayProgress.sourceLine == nil)
    }

    @Test("Only matching, successfully finished lookups contribute to the source line")
    @MainActor
    func interleavedOutcomes() throws {
        let progress = ToolProgress(live: true)
        let places = Lookup("monid_run", .object(["endpoint": .string("/google/maps-places")]))
        let weather = Lookup("monid_run", .object(["endpoint": .string("/open-meteo/forecast")]))
        let mapsRun = FlintMonidRun(provider: "crawl4ai", endpoint: places.endpoint, costUSD: 0.004)
        let weatherRun = FlintMonidRun(provider: "crawl4ai", endpoint: weather.endpoint, costUSD: 0.001)
        let a = UUID(), b = UUID()
        func send(_ event: ToolEvent) { progress.receive(event, request: "plan") }
        send(.started(a, places))
        send(.started(b, weather))
        send(.settled(a, mapsRun))
        send(.settled(b, weatherRun))
        send(.finished(b, .object([:])))
        #expect(progress.sourceLine == nil)
        // The gateway completed, but converting its output to an OpenUI value failed.
        send(.finished(a, nil))
        send(.settled(a, mapsRun))
        #expect(progress.sourceLine?.displayText == "Open-Meteo via Monid · $0.001")
    }

    @Test("Cancelling a refinement reconnects pending and future lookups only to the restored screen")
    @MainActor
    func cancelledRefinementRestoresProgress() throws {
        let session = FlintSession(engine: .live())
        let card = FlintCard(title: "Plan", program: #"""
        root = Screen("Plan", [reply])
        places = Query("monid_run", {provider: "crawl4ai", endpoint: "/google/maps-places"}, {rows: []})
        reply = Reply("Ready")
        """#, stateJSON: "{}")
        session.open(card, surface: .keyboard)
        let send = session.observeTools(ToolProgress(live: true))
        let lookup = Lookup("monid_run", .object(["endpoint": .string("/google/maps-places")]))
        let run = FlintMonidRun(provider: "crawl4ai", endpoint: lookup.endpoint, costUSD: 0.004)
        let a = UUID(), b = UUID()
        send(.started(a, lookup))
        // Cancel synchronously on the main actor before the live request task can start.
        session.followUp("Closer")
        send(.settled(a, run))
        send(.finished(a, .object([:])))
        #expect(session.monidSourceLine == nil)
        session.cancel()
        #expect(session.monidSourceLine?.costText == "$0.004")
        send(.started(b, lookup))
        #expect(session.monidSourceLine == nil)
        send(.settled(b, run))
        send(.finished(b, .object([:])))
        #expect(session.monidSourceLine?.costText == "$0.008")
        session.open(FlintStarters.late, surface: .keyboard)
        let c = UUID()
        send(.started(c, lookup))
        send(.settled(c, run))
        send(.finished(c, .object([:])))
        #expect(session.monidSourceLine == nil)
    }

    @Test("The canvas owns Monid attribution even for rails in recorded programs")
    @MainActor
    func placeRailSource() {
        #expect(PlaceRail.inlineSource("Google Maps via Monid", inCanvas: true) == nil)
        #expect(PlaceRail.inlineSource("Google Maps via Monid", inCanvas: false) == "Google Maps via Monid")
        #expect(PlaceRail.inlineSource("Local guide", inCanvas: true) == "Local guide")
    }
}
