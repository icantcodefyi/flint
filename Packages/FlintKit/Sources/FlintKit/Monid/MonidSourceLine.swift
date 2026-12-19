import Foundation

/// A single live Monid `monid_run` that settled on the current screen.
public struct FlintMonidRun: Equatable, Sendable {
    public let provider: String
    public let endpoint: String
    public let providerName: String?
    /// Actual settled cost in USD from `ScreenBudget.settle`, or `nil` when unknown.
    public let costUSD: Decimal?

    public init(
        provider: String,
        endpoint: String,
        providerName: String? = nil,
        costUSD: Decimal? = nil
    ) {
        self.provider = provider
        self.endpoint = endpoint
        self.providerName = providerName
        self.costUSD = costUSD
    }
}

/// Compact, quiet attribution line for a live Monid-backed screen after settlement,
/// e.g. `"Google Maps via Monid · $0.004"` with VoiceOver `"Data from Google Maps via Monid, cost 0.4 cents"`.
public struct FlintMonidSourceLine: Equatable, Sendable {
    /// Human-readable source label, e.g. `"Google Maps via Monid"`.
    public let sourceText: String
    /// Formatted settled USD cost (e.g. `"$0.004"`), or `nil` when unknown.
    public let costText: String?
    /// Combined single-line text, e.g. `"Google Maps via Monid · $0.004"` or `"Google Maps via Monid"`.
    public let displayText: String
    /// Spoken VoiceOver description, e.g. `"Data from Google Maps via Monid, cost 0.4 cents"`.
    public let accessibilityLabel: String

    private static let subDisplayThreshold = Decimal(string: "0.0001", locale: Locale(identifier: "en_US_POSIX"))!
    private static let aggregatorProviders: Set<String> = ["crawl4ai", "litescrape"]
    private static let ignoredPathSegments: Set<String> = ["api", "v1", "v2", "v3", "v4"]

    /// Builds a source line only for settled live Monid runs. Returns `nil` in Replay mode,
    /// for bundled starters, or when no real Monid run settled on this screen.
    public static func make(runs: [FlintMonidRun], isLive: Bool) -> FlintMonidSourceLine? {
        guard isLive, !runs.isEmpty else { return nil }

        var names: [String] = []
        for run in runs {
            let name = sourceName(
                provider: run.provider,
                endpoint: run.endpoint,
                providerName: run.providerName
            )
            if !name.isEmpty, !names.contains(name) {
                names.append(name)
            }
        }

        let sourceText = formatSourceList(names)

        // Only show a cost when every settled run reported a valid non-negative settled cost.
        // Never invent, estimate, or show a partial total.
        let totalCost: Decimal?
        if runs.allSatisfy({ isValidCost($0.costUSD) }) {
            totalCost = runs.reduce(Decimal(0)) { $0 + ($1.costUSD ?? 0) }
        } else {
            totalCost = nil
        }

        let costText = totalCost.flatMap(formatCostUSD)
        let displayText = costText.map { "\(sourceText) · \($0)" } ?? sourceText

        let baseVoiceOver = "Data from \(sourceText)"
        let accessibilityLabel: String
        if let totalCost, let spokenCost = formatCostForVoiceOver(totalCost) {
            accessibilityLabel = "\(baseVoiceOver), cost \(spokenCost)"
        } else {
            accessibilityLabel = baseVoiceOver
        }

        return FlintMonidSourceLine(
            sourceText: sourceText,
            costText: costText,
            displayText: displayText,
            accessibilityLabel: accessibilityLabel
        )
    }

    /// Maps a Monid provider/endpoint pair to a concise human-readable source name (without `" via Monid"`).
    public static func sourceName(
        provider: String,
        endpoint: String,
        providerName: String? = nil
    ) -> String {
        let trimmedEndpoint = endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowerEndpoint = trimmedEndpoint.lowercased()
        let trimmedProvider = provider.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowerProvider = trimmedProvider.lowercased()
        let trimmedProviderName = providerName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        // 1. Known Monid endpoints map directly to their user-facing data source.
        if lowerEndpoint == "/google/maps-places"
            || lowerEndpoint == "/google/maps-reviews"
            || lowerEndpoint.hasPrefix("/google/maps") {
            return "Google Maps"
        }
        if lowerEndpoint == "/open-meteo/forecast" || lowerEndpoint.hasPrefix("/open-meteo/") {
            return "Open-Meteo"
        }
        if lowerEndpoint == "/google-play/movies" || lowerEndpoint.hasPrefix("/google-play/") {
            return "Google Play"
        }
        if lowerEndpoint == "/google/news" || lowerEndpoint.hasPrefix("/google/news/") {
            return "Google News"
        }
        if lowerEndpoint == "/coingecko/markets" || lowerEndpoint.hasPrefix("/coingecko/") {
            return "CoinGecko"
        }

        // 2. Aggregator providers encode the upstream source in the endpoint path.
        if aggregatorProviders.contains(lowerProvider),
           let fromEndpoint = sourceFromEndpoint(trimmedEndpoint) {
            return fromEndpoint
        }

        // 3. Explicit provider display name from Monid inspect metadata.
        if !trimmedProviderName.isEmpty {
            return trimmedProviderName
        }

        // 4. Provider slug fallback.
        if !trimmedProvider.isEmpty {
            return humanizeToken(trimmedProvider)
        }

        // 5. Endpoint path fallback when provider is absent.
        if let fromEndpoint = sourceFromEndpoint(trimmedEndpoint) {
            return fromEndpoint
        }

        return "Monid"
    }

    /// Formats a settled USD cost cleanly, preserving sub-cent precision (e.g. `$0.004`, `$0.0009`, `<$0.0001`).
    /// Returns `nil` for negative or NaN values.
    public static func formatCostUSD(_ usd: Decimal) -> String? {
        guard !usd.isNaN, usd >= 0 else { return nil }
        if usd == 0 { return "$0.00" }
        if usd < subDisplayThreshold { return "<$0.0001" }

        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.roundingMode = .halfUp
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 4
        guard let formatted = formatter.string(from: usd as NSDecimalNumber) else { return nil }
        return "$\(formatted)"
    }

    /// Formats a settled USD cost for VoiceOver (e.g. `"0.4 cents"`, `"1 cent"`, `"under 0.01 cents"`, `"$1.25"`).
    /// Returns `nil` for negative or NaN values.
    public static func formatCostForVoiceOver(_ usd: Decimal) -> String? {
        guard !usd.isNaN, usd >= 0 else { return nil }
        if usd == 0 { return "0 cents" }
        if usd < subDisplayThreshold { return "under 0.01 cents" }

        if usd < 1 {
            var cents = usd * 100
            var rounded = Decimal()
            NSDecimalRound(&rounded, &cents, 2, .plain)
            if rounded < 100 {
                let formatter = NumberFormatter()
                formatter.locale = Locale(identifier: "en_US_POSIX")
                formatter.numberStyle = .decimal
                formatter.usesGroupingSeparator = false
                formatter.minimumFractionDigits = 0
                formatter.maximumFractionDigits = 2
                guard let formatted = formatter.string(from: rounded as NSDecimalNumber) else { return nil }
                return formatted == "1" ? "1 cent" : "\(formatted) cents"
            }
        }

        return formatCostUSD(usd)
    }

    // MARK: - Helpers

    private static func isValidCost(_ cost: Decimal?) -> Bool {
        guard let cost else { return false }
        return !cost.isNaN && cost >= 0
    }

    private static func formatSourceList(_ rawNames: [String]) -> String {
        let specific = rawNames.filter { $0.caseInsensitiveCompare("Monid") != .orderedSame }
        guard !specific.isEmpty else { return "Monid" }
        let joined: String
        if specific.count == 1 {
            joined = specific[0]
        } else if specific.count == 2 {
            joined = "\(specific[0]) & \(specific[1])"
        } else {
            joined = specific.joined(separator: ", ")
        }
        if joined.localizedCaseInsensitiveContains("via Monid") {
            return joined
        }
        return "\(joined) via Monid"
    }

    private static func sourceFromEndpoint(_ endpoint: String) -> String? {
        let segments = endpoint
            .split(separator: "/")
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && !ignoredPathSegments.contains($0.lowercased()) }
        guard let first = segments.first else { return nil }
        if first.lowercased() == "google", segments.count >= 2 {
            return "Google \(humanizeToken(segments[1]))"
        }
        return humanizeToken(first)
    }

    private static func humanizeToken(_ token: String) -> String {
        let words = token
            .split(whereSeparator: { $0 == "-" || $0 == "_" || $0.isWhitespace })
            .map(String.init)
            .filter { !$0.isEmpty }
        guard !words.isEmpty else { return token }
        return words.map { word in
            // Preserve intentional mixed-case brand names (e.g. "OpenWeather", "CoinGecko").
            if word.contains(where: \.isUppercase) && word.contains(where: \.isLowercase) {
                return word
            }
            return word.prefix(1).uppercased() + word.dropFirst().lowercased()
        }.joined(separator: " ")
    }
}
