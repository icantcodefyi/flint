import Foundation
import OpenUI

enum MonidRows {
    static func encode(_ value: Any) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .withoutEscapingSlashes])
        return String(decoding: data, as: UTF8.self)
    }

    static func object(_ value: OpenUIValue) throws -> JSONObject {
        guard let object = try JSONSerialization.jsonObject(with: Data(value.jsonString.utf8)) as? JSONObject else {
            throw MonidFailure.invalid
        }
        return object
    }

    /// Keep name and URL intact for selection and Maps. A branch suffix
    /// must match a whole locality, allowing "Indiranagar" vs "Indira Nagar".
    static func place(_ row: JSONObject, location: String? = nil) -> JSONObject {
        guard let name = row["name"] as? String else { return row }
        var result = row
        result["display_name"] = name
        result["reply_name"] = name
        result["area"] = nil
        guard let separator = [" - ", " – ", " — ", " | ", ", "]
            .compactMap({ name.range(of: $0, options: .backwards) })
            .max(by: { $0.lowerBound < $1.lowerBound }) else { return result }
        let title = name[..<separator.lowerBound].trimmingCharacters(in: .whitespaces)
        let area = name[separator.upperBound...].trimmingCharacters(in: .whitespaces)
        func normalized(_ text: String) -> String { text.lowercased().filter { !$0.isWhitespace } }
        var localities = ["locality", "neighborhood", "city", "area"].compactMap { row[$0] as? String }
        // A street, cuisine or brand in the address alone is not a locality.
        if let address = row["address"] as? String, let location {
            let requested = Set(location.components(separatedBy: ",").map(normalized))
            localities += address.components(separatedBy: ",").filter { requested.contains(normalized($0)) }
        }
        guard !title.isEmpty, area.contains(where: \.isLetter),
              localities.contains(where: { normalized($0) == normalized(area) }) else { return result }
        result["display_name"] = title
        result["area"] = area
        result["reply_name"] = "\(title), \(area)"
        return result
    }

    static func flatten(_ value: Any) -> JSONObject {
        guard let item = value as? JSONObject else { return ["value": cell(value)] }
        var row = JSONObject()
        for (key, value) in item {
            if let nested = value as? JSONObject {
                for (child, field) in nested { row[key + "_" + child] = cell(field) }
            } else { row[key] = cell(value) }
        }
        return row
    }

    private static func cell(_ value: Any) -> Any {
        if value is NSNull || value is NSNumber { return value }
        let text: String
        if let string = value as? String { text = string }
        else if let array = value as? [Any], array.allSatisfy({ $0 is String || $0 is NSNumber || $0 is NSNull }) {
            text = array.map { $0 is NSNull ? "null" : String(describing: $0) }.joined(separator: ", ")
        } else { text = (try? encode(value)) ?? "" }
        return text.count > 400 ? String(text.prefix(399)) + "…" : text
    }

    /// Forecast dates are local calendar days. Parse and format in one fixed
    /// zone so the device's time zone cannot shift a day across midnight.
    static func weekday(_ date: String) -> String? {
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.timeZone = TimeZone(secondsFromGMT: 0)
        parser.dateFormat = "yyyy-MM-dd"
        guard let day = parser.date(from: date), parser.string(from: day) == date else { return nil }
        parser.dateFormat = "EEEE"
        return parser.string(from: day)
    }

    static func rows(_ output: Any) -> [JSONObject]? {
        if let values = output as? [Any] { return values.prefix(200).map(flatten) }
        guard let object = output as? JSONObject else { return nil }
        let keys = ["rows", "results", "items", "data", "records", "reviews", "places", "posts",
                    "videos", "comments", "products", "jobs", "organic_results", "local_results"]
        for key in keys + object.keys.sorted() {
            if let list = object[key] as? [JSONObject], !list.isEmpty || keys.contains(key) {
                return list.prefix(200).map(flatten)
            }
        }
        return nil
    }

    static func fields(_ inspection: JSONObject) -> [JSONObject] {
        let schema = inspection["input"] as? JSONObject
        var result = [JSONObject]()
        for part in ["queryParams", "query", "pathParams", "path", "body"] {
            guard let section = schema?[part] as? JSONObject,
                  let properties = section["properties"] as? [String: JSONObject] else { continue }
            let required = section["required"] as? [String] ?? []
            for name in properties.keys.sorted() {
                guard let field = properties[name] else { continue }
                var row: JSONObject = ["name": name, "required": required.contains(name),
                    "in": part == "body" ? part : (part.hasPrefix("path") ? "pathParams" : "queryParams"),
                    "type": field["type"] ?? "string", "description": field["description"] ?? ""]
                row["options"] = field["enum"] ?? (field["items"] as? JSONObject)?["enum"]
                for key in ["minimum", "maximum", "default"] { row[key] = field[key] }
                result.append(row)
            }
        }
        return result
    }

    static func readOnly(_ entry: JSONObject, discovery: Bool = false) -> Bool {
        guard let endpoint = entry["endpoint"] as? String, let provider = entry["provider"] as? String,
              endpoint.hasPrefix("/"), !endpoint.contains(".."), !endpoint.contains("%") else { return false }
        for flag in ["readOnly", "readonly"] {
            if let value = entry[flag], value as? Bool != true && value as? String != "true" { return false }
        }
        for flag in ["sideEffects", "side_effects"] {
            if let value = entry[flag], value as? Bool != false, (value as? [Any])?.isEmpty != true,
               !["", "false", "none"].contains((value as? String)?.lowercased() ?? "?") { return false }
        }
        let denied: Set<String> = ["send","delete","remove","purchase","buy","checkout","pay","charge","refund",
            "transfer","publish","create","update","write","put","cancel","reply","upload","mint","tweet",
            "subscribe","unsubscribe","invite","edit","modify","save","submit","payment","payments","mutating",
            "commit","book","order","execute","deploy","side-effect","side-effects"]
        if endpoint.lowercased().split(whereSeparator: { !$0.isLetter }).contains(where: { denied.contains(String($0)) }) {
            return false
        }
        for key in ["tags", "categories", "category"] {
            let labels = entry[key] as? [String] ?? [entry[key] as? String ?? ""]
            if labels.contains(where: { denied.contains($0.lowercased()) || $0.lowercased() == "post" }) { return false }
        }
        // Many Monid lookups use POST. Only allow known read operations for
        // non-GET endpoints, even if a generated program requests another one.
        let lookup = provider == "crawl4ai" && ["/google/maps-places", "/google/maps-reviews",
            "/open-meteo/forecast", "/google/news", "/coingecko/markets"].contains(endpoint)
        switch (entry["method"] as? String)?.uppercased() {
        case "GET": return true
        case nil: return discovery || lookup
        case "POST": return lookup
        default: return false
        }
    }

    static func describe(_ entry: JSONObject) -> JSONObject {
        var row = entry.filter { ["provider","providerName","endpoint","description","summary","docUrl","method"].contains($0.key) }
        let metrics = entry["metrics"] as? JSONObject
        row["status"] = (metrics?["status"] as? String)?.lowercased() ?? "unknown"
        row["p50Ms"] = (metrics?["runTimeMs"] as? JSONObject)?["p50"]
        let price = entry["price"] as? JSONObject
        row["priceType"] = price?["type"]
        if let amount = Pricing.usd(price?["amount"]) {
            row["priceUsd"] = amount
            row["price"] = "$\(amount) " + (price?["type"] as? String ?? "").lowercased().replacingOccurrences(of: "_", with: " ")
        }
        row["readOnly"] = readOnly(entry)
        return row
    }
}
