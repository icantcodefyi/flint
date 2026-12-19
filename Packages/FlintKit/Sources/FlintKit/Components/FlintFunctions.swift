import Foundation
import OpenUI

// MARK: - Shared Pure Math & Formatting

/// Pure split and currency math shared between the `Split` component and `@SplitSummary` / `@FormatPrice`.
/// Keeping one single source of truth guarantees UI rows and live Reply text always agree to the exact unit.
public enum FlintSplitMath {
    /// Maximum supported split total in major currency units (100M → 10B minor units, safe from Int overflow).
    public static let maxSupportedTotal: Double = 100_000_000
    /// Maximum supported share weight per participant.
    public static let maxSupportedWeight: Double = 10_000

    public struct PersonShare: Equatable, Sendable {
        public let name: String
        public let weight: Double
        /// Rounded major-unit amount (preserved for whole-unit callers and compatibility).
        public let amount: Int
        /// Exact apportioned amount in minor currency units (cents / paise, 100 minor = 1 major).
        public let minorUnits: Int
        /// Exact apportioned amount in major currency units (`Double(minorUnits) / 100.0`).
        public var exactAmount: Double { Double(minorUnits) / 100.0 }
        public var included: Bool { weight > 0 }

        public init(name: String, weight: Double, amount: Int, minorUnits: Int? = nil) {
            self.name = name
            self.weight = weight
            self.amount = amount
            self.minorUnits = minorUnits ?? (amount * 100)
        }
    }

    /// Returns true if `amount` is finite, non-negative, and within supported currency bounds.
    public static func isValidAmount(_ amount: Double) -> Bool {
        amount.isFinite && amount >= 0 && amount <= maxSupportedTotal
    }

    /// Returns true if `weight` is finite, non-negative, and within supported weight bounds.
    public static func isValidWeight(_ weight: Double) -> Bool {
        weight.isFinite && weight >= 0 && weight <= maxSupportedWeight
    }

    /// Returns true if `total`, all share weights, and the included participant count form a valid split.
    public static func isValidSplit(
        total: Double,
        people: [String],
        shares: [String: Double]
    ) -> Bool {
        guard total.isFinite, total > 0, total <= maxSupportedTotal else { return false }
        guard !people.isEmpty else { return false }
        var weightSum = 0.0
        for weight in shares.values {
            guard isValidWeight(weight) else { return false }
        }
        var activeCount = 0
        for name in people {
            let weight = shares[name] ?? 0
            guard isValidWeight(weight) else { return false }
            if weight > 0 {
                activeCount += 1
                weightSum += weight
            }
        }
        return activeCount > 0 && weightSum.isFinite && weightSum > 0
    }

    /// Validates an array of expense amounts along with people and share weights.
    public static func isValidSplit(
        expenses: [Double],
        people: [String],
        shares: [String: Double]
    ) -> Bool {
        guard !expenses.isEmpty else { return false }
        var sum = 0.0
        for amount in expenses {
            guard isValidAmount(amount) else { return false }
            sum += amount
            guard sum.isFinite, sum <= maxSupportedTotal else { return false }
        }
        return isValidSplit(total: sum, people: people, shares: shares)
    }

    /// Formats a numeric amount with clean thousands grouping and no trailing `.0`.
    /// Safely handles non-finite or out-of-bounds values without trapping.
    public static func formatCurrency(_ amount: Double, currency: String = "₹") -> String {
        guard amount.isFinite, abs(amount) <= maxSupportedTotal * 100 else { return "—" }
        let rounded = amount.rounded()
        let isWhole = abs(amount - rounded) < 0.005
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = ","
        formatter.maximumFractionDigits = isWhole ? 0 : 2
        formatter.minimumFractionDigits = isWhole ? 0 : 2
        // Use Indian grouping when currency is ₹ for natural readability (e.g. ₹18,400 / ₹1,25,000).
        if currency.contains("₹") || currency.uppercased() == "INR" {
            formatter.locale = Locale(identifier: "en_IN")
        } else {
            formatter.locale = Locale(identifier: "en_US")
        }
        let valueToFormat = isWhole ? rounded : (amount * 100).rounded() / 100.0
        let numberText = formatter.string(from: NSNumber(value: valueToFormat))
            ?? (isWhole ? String(format: "%.0f", valueToFormat) : String(format: "%.2f", valueToFormat))
        if currency.count > 1 && currency.allSatisfy(\.isLetter) {
            return "\(currency) \(numberText)"
        }
        return "\(currency)\(numberText)"
    }

    /// Computes exact per-person totals from `total` and `people` + `shares`, validating finite bounds
    /// before any `Double → Int` conversion. Uses whole units for whole totals (e.g. ₹18,400 villa split)
    /// and minor units (cents/paise) when fractional currency is present, balancing rounding remainder
    /// deterministically so per-person shares always sum exactly to `total`.
    public static func compute(
        total: Double,
        people: [String],
        shares: [String: Double]
    ) -> [PersonShare] {
        guard isValidSplit(total: total, people: people, shares: shares) else {
            return people.map { name in
                let raw = shares[name] ?? 0
                let safeWeight = isValidWeight(raw) ? raw : 0
                return PersonShare(name: name, weight: safeWeight, amount: 0, minorUnits: 0)
            }
        }

        let activeWeights: [(index: Int, name: String, weight: Double)] = people.enumerated().compactMap { idx, name in
            let w = shares[name] ?? 0
            return w > 0 ? (idx, name, w) : nil
        }
        let weightSum = activeWeights.reduce(0.0) { $0 + $1.weight }

        let hasFractionalCurrency = abs(total - total.rounded()) >= 0.005
        let unitScale = hasFractionalCurrency ? 100 : 1
        let scaledTargetDouble = (total * Double(unitScale)).rounded()
        guard scaledTargetDouble.isFinite,
              scaledTargetDouble >= 0,
              scaledTargetDouble <= maxSupportedTotal * 100
        else {
            return people.map { PersonShare(name: $0, weight: 0, amount: 0, minorUnits: 0) }
        }
        let targetUnits = Int(scaledTargetDouble)

        // Largest-remainder apportionment, deterministically tie-broken by person name so
        // `Split` rows and `@SplitSummary` always assign the exact same amount to each person.
        var floors: [Int: Int] = [:]
        var remainders: [(index: Int, name: String, remainder: Double)] = []
        var sumFloors = 0
        for item in activeWeights {
            let exact = Double(targetUnits) * (item.weight / weightSum)
            guard exact.isFinite else {
                return people.map { PersonShare(name: $0, weight: 0, amount: 0, minorUnits: 0) }
            }
            let flooredDouble = floor(exact)
            guard flooredDouble.isFinite, flooredDouble >= 0, flooredDouble <= Double(targetUnits) else {
                return people.map { PersonShare(name: $0, weight: 0, amount: 0, minorUnits: 0) }
            }
            let floored = Int(flooredDouble)
            floors[item.index] = floored
            sumFloors += floored
            remainders.append((item.index, item.name, exact - flooredDouble))
        }

        var leftover = targetUnits - sumFloors
        for entry in remainders.sorted(by: { a, b in
            if abs(a.remainder - b.remainder) > 1e-9 { return a.remainder > b.remainder }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }) {
            guard leftover > 0 else { break }
            floors[entry.index, default: 0] += 1
            leftover -= 1
        }

        return people.enumerated().map { idx, name in
            let w = shares[name] ?? 0
            let units = floors[idx] ?? 0
            let minor = hasFractionalCurrency ? units : (units * 100)
            let majorRounded = hasFractionalCurrency ? Int((Double(minor) / 100.0).rounded()) : units
            return PersonShare(name: name, weight: w, amount: majorRounded, minorUnits: minor)
        }
    }

    /// Produces a concise chat-friendly split summary from `total` and `shares`.
    /// Returns an empty string for invalid/non-finite splits so invalid replies are never inserted.
    public static func summary(
        total: Double,
        shares: [String: Double],
        orderedPeople: [String]? = nil,
        currency: String = "₹"
    ) -> String {
        let names = orderedPeople ?? shares.keys.sorted()
        guard isValidSplit(total: total, people: names, shares: shares) else {
            return ""
        }
        let computed = compute(total: total, people: names, shares: shares).filter(\.included)
        guard !computed.isEmpty else { return "" }
        return computed
            .map { "\($0.name) \(formatCurrency($0.exactAmount, currency: currency))" }
            .joined(separator: " · ")
    }
}

// MARK: - OpenUI Library Functions

/// Format a number with currency symbol and grouping commas (e.g. @FormatPrice(1400, "₹") -> "₹1,400").
@OpenUIFunction
struct FormatPrice {
    var amount: Double
    var currency: String = "₹"

    nonisolated func callAsFunction() -> String {
        FlintSplitMath.formatCurrency(amount, currency: currency)
    }
}

/// Format per-person bill split totals from total amount, shares map ($shares), and currency (default "₹").
@OpenUIFunction
struct SplitSummary {
    var total: Double
    var shares: [String: Double]
    var currency: String = "₹"

    nonisolated func callAsFunction() -> String {
        // Order by descending weight, placing "You" first among peers of equal weight, then alphabetical.
        let ordered = shares.keys.sorted { a, b in
            let wa = shares[a] ?? 0
            let wb = shares[b] ?? 0
            if abs(wa - wb) > 1e-9 { return wa > wb }
            let aIsYou = a.caseInsensitiveCompare("You") == .orderedSame
            let bIsYou = b.caseInsensitiveCompare("You") == .orderedSame
            if aIsYou != bIsYou { return aIsYou }
            return a.localizedCaseInsensitiveCompare(b) == .orderedAscending
        }
        return FlintSplitMath.summary(total: total, shares: shares, orderedPeople: ordered, currency: currency)
    }
}

/// Join a string array into one readable line with separator (default ", ").
@OpenUIFunction
struct Join {
    var items: [String]
    var separator: String = ", "

    nonisolated func callAsFunction() -> String {
        items
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: separator)
    }
}
