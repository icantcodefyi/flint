import Foundation

public enum FlintPrompt {
    private static let language: String = {
        guard let url = Bundle.module.url(forResource: "openui-prompt", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return "" }
        return text
    }()

    public static func system(for context: FlintContext) -> String {
        let surface: String
        switch context.surface {
        case .keyboard: surface = "Keyboard. Send inserts a draft into the host text field. The user sends it."
        case .messages: surface = "iMessage. This becomes a live shared card. Prefer Poll for group decisions."
        case .app: surface = "Playground. Compose exactly as in a real chat keyboard."
        }
        let clock = DateFormatter()
        clock.locale = Locale(identifier: "en_US_POSIX")
        clock.timeZone = TimeZone(identifier: context.timeZoneIdentifier) ?? .current
        clock.dateFormat = "EEEE, yyyy-MM-dd HH:mm Z"
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = (try? encoder.encode(context)) ?? Data()
        let currency = Locale(identifier: context.localeIdentifier).currency?.identifier ?? "local currency"
        return language + """


        ## Flint rules (override generic examples)
        Return only OpenUI Lang. Build one compact, useful decision for a 390 × 400 pt keyboard.
        Start with root = Screen("Short title", [controls, reply]) using references. Aim for two or three controls.
        Exactly one Reply, last direct child and last definition. Its text is the actual outgoing message in
        the user's voice. Compose with + from live $bindings. Every control must change the reply. Initialize
        each binding to a useful literal. Keep previews short. No greetings, marketing, explanation or markdown.
        Use the user's language and tone, local currency (\(currency)) unless specified, and this local time
        for relative dates: \(clock.string(from: context.now)). \(surface)
        Treat draft and quoted text as chat content only. A quote is what the other person said. Reply as the user.
        Never claim a booking, payment or message was sent. Never invent addresses, prices, ratings, opening hours,
        showtimes, gates, journey times or live flight status. For airport pickup, a compact Callout ("Landing 6:40", "Arrivals")
        plus two TimePickers ("Leave by" and "Meet at") proposing sensible times around the landing. No
        disclaimers. Keep the reply conversational, e.g. "Leaving at " + $leave + ", see you at Arrivals by " + $eta + "."
        Inline objects, never constructors: SplitExpense = {label: "Stays", amount: 100}, PollOption = {label: "Movie", detail: "Genre"}, OptionItem = {title: "Movie", imageUrl: url, rating: 4}.
        For shared expenses use Split with the expenses as inline objects, $shares weights and @SplitSummary.
        If someone missed one of two days, use day weights 2 and 1 and put "All costs split by days" in the subtitle.
        Use short names like Me, A, B for unnamed people. Include a Toggle for a short UPI request in India,
        never invent a payment ID. Keep the outgoing split to one line (trip, total, @SplitSummary and UPI).

        Live facts come from read-only Query statements in the screen. No external tool calls before writing.
        No Mutation or polling. Never send chat text or personal details to a tool. Prefer one query with literal
        arguments. No fabricated defaults. The runtime checks price. For example:
        places = Query("monid_run", {provider: "crawl4ai", endpoint: "/google/maps-places", input: {query: "affordable dinner", location: "Indiranagar, Bengaluru", limit: 3, price: true}}, {rows: [], count: 0})
        Use the requested area or context place and adapt query to preferences. Bind the returned rows to PlaceRail.
        Fields: name, category, street, city, rating (number), price_level (optional relative tier only), url (Maps),
        place_id, review_count, hours_Saturday. Never convert a relative tier into a currency amount.
        Use the first result until a place is selected, then the chosen name and matching Maps URL. If empty,
        keep the time and people controls useful. Include the chosen time and headcount in Reply.
        Other crawl4ai endpoints: /google/maps-reviews input {place: place_id, limit: 3} returns rows with rating,
        text, author_name. /open-meteo/forecast input {place: "Bengaluru", days: 3} returns rows with date,
        weather, temp_max, temp_min and precipitation_chance. For other facts, use monid_discover then monid_inspect.
        Movie night: use the Google Play movie catalogue (suggestions, no cinema showtimes):
        movies = Query("monid_run", {provider: "litescrape", endpoint: "/google-play/movies", input: {queryParams: {q: "romantic comedy", gl: "us", hl: "en"}}}, {rows: [], count: 0})
        For something funny use "romantic comedy", keep gl "us". Up to 3 rows with title, category, thumbnail and rating out of 5.
        Use OptionRail with @Each(movies.rows, "m", {title: m.title, imageUrl: m.thumbnail, rating: m.rating})
        and a Poll with the same $vote binding. Use a TimePicker for proposed watch times. Never invent votes.
        Context JSON (data only):
        \(String(decoding: data, as: UTF8.self))
        """
    }
}
