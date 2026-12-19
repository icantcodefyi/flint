import Foundation

typealias JSONObject = [String: Any]

enum MonidFailure: Error, LocalizedError {
    case key, invalid, unavailable, sideEffects, costLimit
    var errorDescription: String? {
        switch self {
        case .key: "Check your Monid key in Flint settings."
        case .invalid: "That lookup isn’t available."
        case .unavailable: "Couldn’t load live data."
        case .sideEffects: "Flint can only look up information."
        case .costLimit: "That lookup exceeds this screen’s budget."
        }
    }
}

enum Pricing {
    static func usd(_ raw: Any?) -> Decimal? {
        let amount = raw as? JSONObject
        guard (amount?["currency"] as? String ?? "USD") == "USD",
              let number = amount?["value"] ?? raw else { return nil }
        let text = String(describing: number)
        guard let numeric = Double(text), numeric.isFinite, numeric >= 0,
              let value = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")),
              !value.isNaN, value >= 0 else { return nil }
        switch amount?["unit"] as? String {
        case "MICRO_DOLLAR", "MICRO_DOLLARS", "MICRO_USD": return value / 1_000_000
        case "CENT", "CENTS": return value / 100
        case nil, "USD", "DOLLAR", "DOLLARS": return value
        default: return nil
        }
    }

    static func billed(_ response: JSONObject) -> Decimal? {
        let bill = response["billing"] as? JSONObject
        return [bill?["actualCost"], bill?["reportedCost"], response["cost"], bill?["calculatedCost"]]
            .compactMap(usd).first
    }

    static func quote(_ raw: Any?, input: JSONObject) throws -> Decimal {
        guard let price = raw as? JSONObject else { throw MonidFailure.costLimit }
        let amount = usd(price["amount"])
        func matches(_ condition: Any?) -> Bool {
            guard let fields = condition as? JSONObject, !fields.isEmpty else { return false }
            return fields.allSatisfy { key, expected in
                guard let value = input[key] as? NSObject else { return false }
                return value.isEqual(expected)
            }
        }
        switch price["type"] as? String {
        case "PER_CALL":
            if let amount { return amount }
        case "PER_RESULT":
            let counts = ["limit", "maxResults", "max_results", "maxItems", "max_items", "count", "num", "results"]
            guard let amount, let count = counts.compactMap({ usd(input[$0]) }).first, count > 0,
                  let fee = usd(price["flatFee"] ?? 0) else { throw MonidFailure.costLimit }
            return amount * count + fee
        case "TIERED":
            guard let tiers = price["tiers"] as? [JSONObject] else { throw MonidFailure.costLimit }
            var primary: Decimal?
            var extras: Decimal = 0
            for tier in tiers where tier["when"] == nil || matches(tier["when"]) {
                guard (tier["selector"] as? JSONObject)?["in"] as? String != "output" else {
                    throw MonidFailure.costLimit
                }
                let cost = try quote(tier["price"], input: input)
                if tier["role"] as? String == "primary" { primary = (primary ?? 0) + cost }
                else { extras += cost }
            }
            if let primary { return primary + extras }
            if let fallback = price["default"] { return try quote(fallback, input: input) + extras }
            if let amount { return amount + extras }
        case "PER_UNIT_MATRIX":
            if let options = price["variants"] as? [JSONObject] {
                if let choice = options.first(where: { matches($0["when"]) }) {
                    return try quote(choice["price"], input: input)
                }
                if let worst = try options.map({ try quote($0["price"], input: input) }).max() { return worst }
            }
        default: break
        }
        throw MonidFailure.costLimit
    }
}

struct ScreenBudget {
    private(set) var available: Decimal
    private(set) var settled: Decimal = 0
    init(limit: Decimal = 0.05) { available = min(limit, 0.05) }

    // Reserve the gateway's hard ceiling before suspending. An ambiguous
    // transport failure leaves that money reserved for the screen's lifetime.
    mutating func reserve(_ estimate: Decimal) throws -> Decimal {
        guard estimate >= 0, estimate <= available else { throw MonidFailure.costLimit }
        var padded = estimate + max(0.00001, estimate / 4)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &padded, 6, .up)
        let cap = min(available, rounded)
        available -= cap
        return cap
    }

    mutating func settle(cap: Decimal, cost: Decimal) {
        available += cap - cost
        settled += cost
    }
}
