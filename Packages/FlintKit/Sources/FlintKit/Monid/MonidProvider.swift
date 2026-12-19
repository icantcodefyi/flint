import Foundation
import OpenUI

actor MonidProvider: OpenUIToolProvider {
    private let key: String
    private var budget: ScreenBudget
    private var cache = [String: OpenUIValue]()
    private var inFlight = [String: Task<OpenUIValue, Error>]()
    private var cancelled = false
    private var cachedBytes = 0

    private let observer: ToolObserver?

    init(key: String, limit: Decimal = 0.05, observer: ToolObserver? = nil) {
        self.observer = observer
        self.key = key
        budget = ScreenBudget(limit: limit)
    }

    func cancel() {
        cancelled = true
        for task in inFlight.values { task.cancel() }
    }

    func call(_ name: String, arguments: OpenUIValue) async throws -> OpenUIValue {
        let names = ["monid_run", "monid_inspect", "monid_discover"]
        guard names.contains(name) else { throw OpenUIToolNotFound(name: name, available: names) }
        guard !cancelled, !Task.isCancelled else { throw CancellationError() }
        guard !key.isEmpty else { throw MonidFailure.key }
        guard arguments.jsonString.utf8.count <= 8192 else { throw MonidFailure.invalid }
        let id = try toolID(name, arguments)
        if let hit = cache[id] { return hit }
        if let task = inFlight[id] { return try await task.value }
        guard inFlight.count < 6 else { throw MonidFailure.costLimit }
        let task = Task {
            let token = UUID()
            await observer?(.started(token, Lookup(name, arguments)))
            do {
                let result = try await execute(name, arguments: arguments, token: token)
                await observer?(.finished(token, result))
                return result
            } catch {
                await observer?(.finished(token, nil))
                throw error
            }
        }
        inFlight[id] = task
        defer { inFlight[id] = nil }
        let value = try await task.value
        let bytes = value.jsonString.utf8.count
        if cachedBytes + bytes <= 512 * 1024 {
            cachedBytes += bytes
            cache[id] = value
        }
        return value
    }

    private func execute(_ name: String, arguments: OpenUIValue, token: UUID) async throws -> OpenUIValue {
        let args = try MonidRows.object(arguments)
        let result: JSONObject
        if name == "monid_discover" {
            guard let query = args["query"] as? String else { throw MonidFailure.invalid }
            let limit = min(20, max(1, args["limit"] as? Int ?? 10))
            let response = try await send("discover", ["query": query, "limit": limit])
            let entries = response["results"] as? [JSONObject] ?? []
            let rows = entries.compactMap { entry -> JSONObject? in
                guard MonidRows.readOnly(entry, discovery: true) else { return nil }
                var row = MonidRows.describe(entry)
                guard !["outage","down","offline","disabled","unavailable"].contains(row["status"] as? String ?? ""),
                      (row["priceUsd"] as? Decimal ?? 0) <= budget.available else { return nil }
                row["readOnly"] = nil // discover has no HTTP method, inspect before running
                return row
            }
            result = ["query": query, "count": rows.count, "hidden": entries.count - rows.count, "rows": rows]
        } else {
            guard let provider = args["provider"] as? String, let endpoint = args["endpoint"] as? String else {
                throw MonidFailure.invalid
            }
            let target = ["provider": provider, "endpoint": endpoint]
            let inspected = try await send("inspect", target)
            guard inspected["provider"] as? String == provider, inspected["endpoint"] as? String == endpoint else {
                throw MonidFailure.invalid
            }
            let fields = MonidRows.fields(inspected)
            if name == "monid_inspect" {
                var info = MonidRows.describe(inspected)
                info["fields"] = fields
                info["rows"] = fields
                info["count"] = fields.count
                info["priceNotes"] = ((inspected["price"] as? JSONObject)?["notes"] as? [String])?.joined(separator: " ")
                result = info
            } else {
                guard MonidRows.readOnly(inspected) else { throw MonidFailure.sideEffects }
                let raw = args["input"] as? JSONObject ?? [:]
                let wrapped = !raw.isEmpty && raw.allSatisfy {
                    ["body","queryParams","pathParams"].contains($0.key) && $0.value is JSONObject
                }
                let input: JSONObject = wrapped ? raw : ["body": raw]
                var parameters = JSONObject()
                for field in fields {
                    if let key = field["name"] as? String, let value = field["default"] { parameters[key] = value }
                }
                for section in ["queryParams", "body"] {
                    parameters.merge(input[section] as? JSONObject ?? [:]) { _, value in value }
                }
                let providerName = inspected["providerName"] as? String
                let estimate = try Pricing.quote(inspected["price"], input: parameters)
                result = try await run(target, providerName: providerName, input: input, estimate: estimate, token: token)
            }
        }
        return try OpenUIValue(json: MonidRows.encode(result))
    }

    private func run(
        _ target: [String: String],
        providerName: String?,
        input: JSONObject,
        estimate: Decimal,
        token: UUID
    ) async throws -> JSONObject {
        try Task.checkCancellation()
        let cap = try budget.reserve(estimate)
        var payload: JSONObject = target
        payload["input"] = input
        payload["maxCost"] = cap
        let start = Date()
        var response = try await send("run", payload)
        guard let id = response["runId"] as? String, !id.isEmpty,
              id.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }) else {
            throw MonidFailure.unavailable
        }
        while ["PENDING", "QUEUED", "RUNNING", "ACCEPTED"].contains(response["status"] as? String ?? "") {
            guard Date().timeIntervalSince(start) < 55 else { throw MonidFailure.unavailable }
            try await Task.sleep(for: .seconds(1))
            response = try await send("runs/" + id)
        }
        guard let cost = Pricing.billed(response) else { throw MonidFailure.unavailable }
        budget.settle(cap: cap, cost: cost)
        await observer?(.billed(cost))
        guard response["status"] as? String == "COMPLETED", let output = response["output"], !(output is NSNull),
              ((response["providerResponse"] as? JSONObject)?["httpStatus"] as? Int ?? 200) < 400 else {
            throw MonidFailure.unavailable
        }
        await observer?(.settled(token, FlintMonidRun(
            provider: target["provider"] ?? "",
            endpoint: target["endpoint"] ?? "",
            providerName: providerName,
            costUSD: cost
        )))
        var receipt: JSONObject = target
        receipt["status"] = "COMPLETED"
        receipt["runId"] = id
        receipt["costUsd"] = cost
        receipt["cost"] = "$\(cost)"
        receipt["estimate"] = estimate
        receipt["ms"] = Int(Date().timeIntervalSince(start) * 1000)
        receipt["cached"] = false
        let rows: [JSONObject]?
        if target["provider"] == "litescrape", target["endpoint"] == "/google-play/movies",
           let groups = (output as? JSONObject)?["organic_results"] as? [JSONObject] {
            // The storefront nests movie records inside a single section.
            let items = groups.flatMap { $0["items"] as? [JSONObject] ?? [] }
            // Prefer distinct, readable titles with a poster and a rating.
            var seen = Set<String>()
            let compact = items.filter { item in
                guard let title = item["title"] as? String, title.count <= 22,
                      item["rating"] is NSNumber, item["thumbnail"] is String else { return false }
                return seen.insert(title).inserted
            }
            rows = (compact.count >= 3 ? compact : items).prefix(3).map { item in
                MonidRows.flatten(item.filter { ["title", "category", "rating", "thumbnail", "link"].contains($0.key) })
            }
        } else {
            rows = MonidRows.rows(output)
        }
        var result = receipt
        result["receipt"] = receipt
        result["output"] = output
        let forecast = target["endpoint"] == "/open-meteo/forecast"
        let location = (input["body"] as? JSONObject)?["location"] as? String
        result["rows"] = (rows ?? []).map { row in
            var enriched = row
            if forecast, let date = row["date"] as? String {
                enriched["weekday"] = MonidRows.weekday(date)
            }
            if target["endpoint"] == "/google/maps-places" { return MonidRows.place(row, location: location) }
            enriched["lower_weekday"] = (enriched["weekday"] as? String)?.lowercased()
            return enriched
        }
        result["count"] = rows?.count ?? 0
        if rows == nil { result["item"] = MonidRows.flatten(output) }
        return result
    }

    private func send(_ path: String, _ body: JSONObject? = nil) async throws -> JSONObject {
        try Task.checkCancellation()
        var request = URLRequest(url: URL(string: "https://api.monid.ai/v1/" + path)!)
        request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
        if let body {
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (bytes, response) = try await FlintTransport.session.bytes(for: request)
        defer { bytes.task.cancel() }
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200, 201, 202: break
        case 401, 403: throw MonidFailure.key
        case 402: throw MonidFailure.costLimit
        default: throw MonidFailure.unavailable
        }
        var data = Data()
        for try await byte in bytes {
            guard data.count < 512 * 1024 else { throw MonidFailure.unavailable }
            data.append(byte)
        }
        guard var object = try JSONSerialization.jsonObject(with: data) as? JSONObject else {
            throw MonidFailure.unavailable
        }
        if (response as? HTTPURLResponse)?.statusCode == 202 { object["status"] = "PENDING" }
        return object
    }
}

func toolID(_ name: String, _ arguments: OpenUIValue) throws -> String {
    try name + ":" + MonidRows.encode(MonidRows.object(arguments))
}
