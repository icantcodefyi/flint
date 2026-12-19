import Foundation
import OpenUI

// MARK: - Shared Pure Math & Formatting

/// Pure split and currency math shared between the `Split` component and `@SplitSummary` / `@FormatPrice`.
/// Keeping one single source of truth guarantees UI rows and live Reply text always agree to the exact unit.
public enum FlintSplitMath {
    public struct PersonShare: Equatable, Sendable {
        public let name: String
        public let weight: Double
        public let amount: Int
        public var included: Bool { weight > 0 }
    }

    /// Formats a numeric amount with clean thousands grouping and no trailing `.0`.
    public static func formatCurrency(_ amount: Double, currency: String = "₹") -> String {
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
        let numberText = formatter.string(from: NSNumber(value: isWhole ? rounded : amount))
            ?? (isWhole ? String(Int(rounded)) : String(format: "%.2f", amount))
        if currency.count > 1 && currency.allSatisfy(\.isLetter) {
            return "\(currency) \(numberText)"
        }
        return "\(currency)\(numberText)"
    }

    /// Computes exact integer per-person totals from `total` and `people` + `shares`, balancing any
    /// rounding remainder across the highest-weighted participants so the split sums to `round(total)`.
    public static func compute(
        total: Double,
        people: [String],
        shares: [String: Double]
    ) -> [PersonShare] {
        let clampedTotal = max(0, total)
        let targetTotal = Int(clampedTotal.rounded())
        let activeWeights: [(index: Int, name: String, weight: Double)] = people.enumerated().compactMap { idx, name in
            let w = max(0, shares[name] ?? 0)
            return w > 0 ? (idx, name, w) : nil
        }
        let weightSum = activeWeights.reduce(0.0) { $0 + $1.weight }

        guard weightSum > 0, targetTotal > 0 else {
            return people.map { name in
                PersonShare(name: name, weight: max(0, shares[name] ?? 0), amount: 0)
            }
        }

        // Largest-remainder apportionment, deterministically tie-broken by person name so
        // `Split` rows and `@SplitSummary` always assign the exact same amount to each person.
        var floors: [Int: Int] = [:]
        var remainders: [(index: Int, name: String, remainder: Double)] = []
        var sumFloors = 0
        for item in activeWeights {
            let exact = Double(targetTotal) * (item.weight / weightSum)
            let floored = Int(floor(exact))
            floors[item.index] = floored
            sumFloors += floored
            remainders.append((item.index, item.name, exact - Double(floored)))
        }

        var leftover = targetTotal - sumFloors
        for entry in remainders.sorted(by: { a, b in
            if abs(a.remainder - b.remainder) > 1e-9 { return a.remainder > b.remainder }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }) {
            guard leftover > 0 else { break }
            floors[entry.index, default: 0] += 1
            leftover -= 1
        }

        return people.enumerated().map { idx, name in
            let w = max(0, shares[name] ?? 0)
            return PersonShare(name: name, weight: w, amount: floors[idx] ?? 0)
        }
    }

    /// Produces a concise chat-friendly split summary from `total` and `shares`.
    public static func summary(
        total: Double,
        shares: [String: Double],
        orderedPeople: [String]? = nil,
        currency: String = "₹"
    ) -> String {
        let names = orderedPeople ?? shares.keys.sorted()
        let computed = compute(total: total, people: names, shares: shares).filter(\.included)
        guard !computed.isEmpty else { return "No one included" }
        return computed
            .map { "\($0.name) \(formatCurrency(Double($0.amount), currency: currency))" }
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
