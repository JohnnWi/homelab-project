import CommonCrypto
import CryptoKit
import Foundation

actor MaltrailAPIClient {
    private let instanceId: UUID
    private var storedAllowSelfSigned = true
    private var baseURL = ""
    private var fallbackURL = ""
    private var username = ""
    private var password = ""
    private var sessionCookie = ""

    init(instanceId: UUID) {
        self.instanceId = instanceId
    }

    func configure(
        url: String,
        fallbackUrl: String? = nil,
        username: String? = nil,
        password: String? = nil,
        sessionCookie: String? = nil,
        allowSelfSigned: Bool? = nil
    ) {
        baseURL = Self.cleanURL(url)
        fallbackURL = Self.cleanURL(fallbackUrl ?? "")
        self.username = username?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.password = password ?? ""
        self.sessionCookie = sessionCookie?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if let allowSelfSigned {
            storedAllowSelfSigned = allowSelfSigned
        }
    }

    func ping() async -> Bool {
        guard !baseURL.isEmpty else { return false }
        do {
            _ = try await requestData(path: "/counts")
            return true
        } catch {
            return false
        }
    }

    func authenticate(
        url: String,
        username: String? = nil,
        password: String? = nil,
        fallbackUrl: String? = nil
    ) async throws -> String {
        let cleanURL = Self.cleanURL(url)
        let cleanFallback = Self.cleanURL(fallbackUrl ?? "")
        let resolvedUsername = username?.trimmingCharacters(in: .whitespacesAndNewlines) ?? self.username
        let resolvedPassword = password ?? self.password

        if resolvedUsername.isEmpty && resolvedPassword.isEmpty {
            do {
                _ = try await requestDataAgainst(baseURL: cleanURL, path: "/counts", cookie: nil)
                sessionCookie = ""
                return ""
            } catch let primaryError {
                guard !cleanFallback.isEmpty else { throw mapError(primaryError) }
                do {
                    _ = try await requestDataAgainst(baseURL: cleanFallback, path: "/counts", cookie: nil)
                    sessionCookie = ""
                    return ""
                } catch let fallbackError {
                    throw mapError(APIError.bothURLsFailed(primaryError: primaryError, fallbackError: fallbackError))
                }
            }
        }

        guard !resolvedUsername.isEmpty, !resolvedPassword.isEmpty else {
            throw APIError.custom(Translations.current().loginErrorCredentials)
        }

        do {
            let cookie = try await authenticateAgainst(baseURL: cleanURL, username: resolvedUsername, password: resolvedPassword)
            self.username = resolvedUsername
            self.password = resolvedPassword
            self.sessionCookie = cookie
            return cookie
        } catch let primaryError {
            guard !cleanFallback.isEmpty else { throw mapError(primaryError) }
            do {
                let cookie = try await authenticateAgainst(baseURL: cleanFallback, username: resolvedUsername, password: resolvedPassword)
                self.username = resolvedUsername
                self.password = resolvedPassword
                self.sessionCookie = cookie
                return cookie
            } catch let fallbackError {
                throw mapError(APIError.bothURLsFailed(primaryError: primaryError, fallbackError: fallbackError))
            }
        }
    }

    func getCounts() async throws -> [MaltrailCountPoint] {
        do {
            let data = try await requestData(path: "/counts")
            return try parseCounts(from: data)
        } catch {
            throw mapError(error)
        }
    }

    func getEvents(date: Date) async throws -> [MaltrailEvent] {
        do {
            let data = try await requestData(path: eventsPath(for: date))
            return try parseEvents(from: data)
        } catch {
            throw mapError(error)
        }
    }

    func getDashboard(selectedDate: Date? = nil) async throws -> MaltrailDashboardData {
        let counts = try await getCounts()
        let fallbackDate = counts.sorted { $0.timestamp > $1.timestamp }.first?.date ?? Date()
        let date = selectedDate ?? fallbackDate
        let events = (try? await getEvents(date: date)) ?? []
        return MaltrailDashboardData(counts: counts, selectedDate: date, events: events)
    }

    func getSummary() async throws -> MaltrailSummary {
        let counts = try await getCounts()
        let latest = counts.sorted { $0.timestamp > $1.timestamp }.first
        return MaltrailSummary(
            latestCount: latest?.count ?? 0,
            latestDayLabel: latest?.displayDate ?? Translations.current().notAvailable,
            totalFindings: counts.reduce(0) { $0 + $1.count }
        )
    }

    private var headers: [String: String] {
        var result = ["Accept": "application/json"]
        if !sessionCookie.isEmpty {
            result["Cookie"] = sessionCookie
        }
        return result
    }

    private func requestData(path: String) async throws -> Data {
        if !username.isEmpty && !password.isEmpty && sessionCookie.isEmpty {
            _ = try await authenticate(url: baseURL, username: username, password: password, fallbackUrl: fallbackURL)
        }

        do {
            return try await requestDataAgainst(baseURL: baseURL, fallbackURL: fallbackURL, path: path, cookie: sessionCookie)
        } catch let error as APIError {
            guard case .unauthorized = error else { throw error }
            guard !username.isEmpty, !password.isEmpty else { throw error }
            let newCookie = try await authenticate(url: baseURL, username: username, password: password, fallbackUrl: fallbackURL)
            return try await requestDataAgainst(baseURL: baseURL, fallbackURL: fallbackURL, path: path, cookie: newCookie)
        }
    }

    private func eventsPath(for date: Date) -> String {
        var components = URLComponents()
        components.path = "/events"
        components.queryItems = [
            URLQueryItem(name: "date", value: MaltrailDateFormatting.apiDayString(from: date))
        ]
        return components.url?.absoluteString ?? "/events?date=\(MaltrailDateFormatting.apiDayString(from: date))"
    }

    private func parseCounts(from data: Data) throws -> [MaltrailCountPoint] {
        let json = try JSONSerialization.jsonObject(with: data)
        let dictionary: [String: Any]

        if let direct = json as? [String: Any] {
            dictionary = direct
        } else if let wrapped = (json as? [Any])?.first as? [String: Any] {
            dictionary = wrapped
        } else {
            throw APIError.custom(Translations.current().loginErrorFailed)
        }

        let day = DateFormatter()
        day.locale = Locale(identifier: "en_US_POSIX")
        day.calendar = Calendar(identifier: .gregorian)
        day.dateFormat = "yyyy-MM-dd"
        return dictionary.compactMap { key, value in
            let timestamp = Int(key) ?? day.date(from: key).map { Int($0.timeIntervalSince1970) }
            guard let timestamp, let count = Self.intValue(value) else { return nil }
            return MaltrailCountPoint(timestamp: timestamp, count: count)
        }
        .sorted { $0.timestamp > $1.timestamp }
    }

    private func parseEvents(from data: Data) throws -> [MaltrailEvent] {
        if let json = try? JSONSerialization.jsonObject(with: data) {
            let rows = eventRows(from: json)
            if !rows.isEmpty {
                return parseEventRows(rows)
            }
        }

        let raw = String(data: data, encoding: .utf8) ?? ""
        return parseTextEvents(raw)
    }

    private func parseEventRows(_ rows: [[String: Any]]) -> [MaltrailEvent] {
        return rows.enumerated().map { index, row in
            let raw = row.reduce(into: [String: String]()) { partial, item in
                if let text = Self.stringValue(item.value), !text.isEmpty {
                    partial[item.key] = text
                }
            }
            let id = Self.firstString(in: row, keys: ["id", "event_id", "uid", "uuid"])
                ?? "\(index)-\(raw.hashValue)"
            return MaltrailEvent(
                id: id,
                timestamp: Self.firstString(in: row, keys: ["timestamp", "time", "datetime", "date"]),
                source: Self.firstString(in: row, keys: ["src_ip", "srcip", "source_ip", "source", "src", "attacker"]),
                destination: Self.firstString(in: row, keys: ["dst_ip", "dstip", "destination_ip", "destination", "dst", "target"]),
                protocolName: Self.firstString(in: row, keys: ["proto", "protocol"]),
                trail: Self.firstString(in: row, keys: ["trail", "indicator", "ioc", "signature", "threat"]),
                severity: Self.firstString(in: row, keys: ["severity", "level", "risk", "priority"]),
                sensor: Self.firstString(in: row, keys: ["sensor", "sensor_name", "host"]),
                info: Self.firstString(in: row, keys: ["info", "details", "description", "message", "event"]),
                rawFields: raw
            )
        }
    }

    private func parseTextEvents(_ raw: String) -> [MaltrailEvent] {
        raw.split(whereSeparator: \.isNewline)
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .enumerated()
            .map { index, line in
                let parts = splitLogLine(line)
                guard parts.count >= 10 else {
                    return MaltrailEvent(
                        id: "raw-\(index)-\(line.hashValue)",
                        timestamp: nil,
                        source: nil,
                        destination: nil,
                        protocolName: nil,
                        trail: nil,
                        severity: nil,
                        sensor: nil,
                        info: line,
                        rawFields: ["raw": line]
                    )
                }

                let hasSplitTimestamp = parts.indices.contains(1)
                    && parts[0].range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil
                    && parts[1].contains(":")
                let offset = hasSplitTimestamp ? 1 : 0
                let timestamp = hasSplitTimestamp ? "\(parts[0]) \(parts[1])" : parts[0]
                let sensor = parts[safe: 1 + offset]
                let source = parts[safe: 2 + offset]
                let sourcePort = parts[safe: 3 + offset]
                let destination = parts[safe: 4 + offset]
                let destinationPort = parts[safe: 5 + offset]
                let protocolName = parts[safe: 6 + offset]
                let trailType = parts[safe: 7 + offset]
                let trail = parts[safe: 8 + offset]
                let infoPartsStart = 9 + offset
                let info = parts.indices.contains(infoPartsStart)
                    ? parts[infoPartsStart...].joined(separator: " ").nonEmptyValue
                    : nil
                let rawFields = [
                    "timestamp": timestamp,
                    "sensor": sensor,
                    "src_ip": source,
                    "src_port": sourcePort,
                    "dst_ip": destination,
                    "dst_port": destinationPort,
                    "protocol": protocolName,
                    "type": trailType,
                    "trail": trail,
                    "info": info
                ].compactMapValues { $0?.nonEmptyValue }

                return MaltrailEvent(
                    id: "\(timestamp)|\(source ?? "")|\(destination ?? "")|\(trail ?? "")|\(index)",
                    timestamp: timestamp,
                    source: source,
                    destination: destination,
                    protocolName: protocolName,
                    trail: trail,
                    severity: inferSeverity(info: info, trailType: trailType),
                    sensor: sensor,
                    info: info,
                    rawFields: rawFields
                )
            }
    }

    private func splitLogLine(_ line: String) -> [String] {
        var result: [String] = []
        var current = ""
        var inQuotes = false
        var escaping = false

        for character in line {
            if escaping {
                current.append(character)
                escaping = false
            } else if character == "\\" && inQuotes {
                escaping = true
            } else if character == "\"" {
                inQuotes.toggle()
            } else if character.isWhitespace && !inQuotes {
                if !current.isEmpty {
                    result.append(current)
                    current.removeAll(keepingCapacity: true)
                }
            } else {
                current.append(character)
            }
        }

        if !current.isEmpty {
            result.append(current)
        }
        return result
    }

    private func inferSeverity(info: String?, trailType: String?) -> String? {
        let value = "\(info ?? "") \(trailType ?? "")".lowercased()
        if value.contains("malware") || value.contains("ransom") || value.contains("trojan") {
            return "high"
        }
        if value.contains("malicious") || value.contains("attack") || value.contains("scanner") {
            return "medium"
        }
        if value.contains("suspicious") {
            return "low"
        }
        return nil
    }

    private func eventRows(from json: Any) -> [[String: Any]] {
        if let rows = json as? [[String: Any]] {
            return rows
        }

        if let dictionary = json as? [String: Any] {
            for key in ["events", "data", "items", "results"] {
                if let rows = dictionary[key] as? [[String: Any]] {
                    return rows
                }
            }

            let nestedArrays = dictionary.values.compactMap { $0 as? [[String: Any]] }
            if let first = nestedArrays.first {
                return first
            }
        }

        return []
    }

    private static func firstString(in dictionary: [String: Any], keys: [String]) -> String? {
        for key in keys {
            if let value = stringValue(dictionary[key]), !value.isEmpty {
                return value
            }
        }
        return nil
    }

    private static func stringValue(_ value: Any?) -> String? {
        switch value {
        case let value as String:
            return value.trimmingCharacters(in: .whitespacesAndNewlines)
        case let value as Int:
            return String(value)
        case let value as Double:
            return value.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(value)) : String(value)
        case let value as Bool:
            return value ? "true" : "false"
        case let values as [Any]:
            return values.compactMap { stringValue($0) }.joined(separator: ", ")
        default:
            return nil
        }
    }

    private static func intValue(_ value: Any) -> Int? {
        switch value {
        case let value as Int:
            return value
        case let value as Double:
            return Int(value)
        case let value as String:
            return Int(value.trimmingCharacters(in: .whitespacesAndNewlines))
        default:
            return nil
        }
    }

    private static func cleanURL(_ value: String) -> String {
        value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/+$", with: "", options: .regularExpression)
    }

    private func requestDataAgainst(
        baseURL: String,
        fallbackURL: String = "",
        path: String,
        cookie: String?
    ) async throws -> Data {
        guard !baseURL.isEmpty else { throw APIError.notConfigured }

        do {
            return try await performDataRequest(baseURL: baseURL, path: path, cookie: cookie)
        } catch let primaryError {
            guard !fallbackURL.isEmpty else { throw primaryError }
            do {
                return try await performDataRequest(baseURL: fallbackURL, path: path, cookie: cookie)
            } catch let fallbackError {
                throw APIError.bothURLsFailed(primaryError: primaryError, fallbackError: fallbackError)
            }
        }
    }

    private func performDataRequest(baseURL: String, path: String, cookie: String?) async throws -> Data {
        let urlString = path.hasPrefix("http://") || path.hasPrefix("https://") ? path : baseURL + path
        guard let url = URL(string: urlString) else { throw APIError.invalidURL }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 10
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let cookie, !cookie.isEmpty {
            request.setValue(cookie, forHTTPHeaderField: "Cookie")
        }

        let session = BaseNetworkEngine.authSession(allowSelfSigned: storedAllowSelfSigned, timeout: 10)
        let (data, response) = try await session.data(for: request)
        try Self.validate(response: response, data: data)
        return data
    }

    private func authenticateAgainst(baseURL: String, username: String, password: String) async throws -> String {
        guard let url = URL(string: "\(baseURL)/login") else { throw APIError.invalidURL }

        let session = BaseNetworkEngine.authSession(allowSelfSigned: storedAllowSelfSigned, timeout: 10)
        guard var components = URLComponents(url: url.appendingPathComponent("params"), resolvingAgainstBaseURL: false) else {
            throw APIError.invalidURL
        }
        components.queryItems = [URLQueryItem(name: "username", value: username)]
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let paramsURL = components.url else { throw APIError.invalidURL }
        let (params, responseInfo) = try await session.data(from: paramsURL)
        let status = try Self.httpResponse(from: responseInfo).statusCode
        let challenge: LoginChallenge?
        switch status {
        case 200: challenge = try JSONDecoder().decode(LoginChallenge.self, from: params)
        case 401, 404: challenge = nil // Older servers have no challenge endpoint.
        default: throw APIError.httpError(statusCode: status, body: "")
        }
        let payload = try Self.loginPayload(username: username, password: password, challenge: challenge)

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 10
        request.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue("text/plain", forHTTPHeaderField: "Accept")
        request.httpBody = payload.data(using: .utf8)

        let (data, response) = try await session.data(for: request)
        let http = try Self.httpResponse(from: response)

        if http.statusCode == 401 {
            throw APIError.unauthorized
        }
        if !(200..<300).contains(http.statusCode) {
            throw APIError.httpError(statusCode: http.statusCode, body: String(data: data, encoding: .utf8) ?? "")
        }

        guard let cookie = Self.extractCookie(from: http), !cookie.isEmpty else {
            throw APIError.custom("Maltrail login succeeded without a session cookie.")
        }

        _ = try await performDataRequest(baseURL: baseURL, path: "/counts", cookie: cookie)
        return cookie
    }

    private struct LoginChallenge: Decodable {
        let nonce: String
        let iterations: Int
        let salt: String
    }

    private static func loginPayload(username: String, password: String, challenge: LoginChallenge?) throws -> String {
        let passwordHash = sha256(password)
        let nonce = challenge?.nonce ?? Self.nonce()
        let credential: URLQueryItem
        if let challenge {
            let proof = try loginProof(username: username, passwordHash: passwordHash, challenge: challenge)
            credential = URLQueryItem(name: "proof", value: proof)
        } else {
            credential = URLQueryItem(name: "hash", value: sha256(passwordHash + nonce))
        }
        var components = URLComponents()
        components.queryItems = [
            URLQueryItem(name: "username", value: username),
            URLQueryItem(name: "nonce", value: nonce),
            credential
        ]
        return components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B") ?? ""
    }

    private static func loginProof(username: String, passwordHash: String, challenge: LoginChallenge) throws -> String {
        let hex = Array(challenge.salt.utf8)
        guard (1...10_000_000).contains(challenge.iterations), !hex.isEmpty, hex.count.isMultiple(of: 2) else {
            throw APIError.custom("Invalid Maltrail challenge")
        }
        var salt = [UInt8]()
        for index in stride(from: 0, to: hex.count, by: 2) {
            guard let byte = UInt8(String(decoding: hex[index...index + 1], as: UTF8.self), radix: 16) else {
                throw APIError.custom("Invalid Maltrail salt")
            }
            salt.append(byte)
        }
        var salted = [UInt8](repeating: 0, count: 32)
        let result = CCKeyDerivationPBKDF(
            CCPBKDFAlgorithm(kCCPBKDF2), passwordHash, passwordHash.utf8.count, salt, salt.count,
            CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), UInt32(challenge.iterations), &salted, 32
        )
        guard result == kCCSuccess else { throw APIError.custom("Maltrail key derivation failed") }
        let clientKey = Data(HMAC<SHA256>.authenticationCode(for: Data("Client Key".utf8), using: SymmetricKey(data: Data(salted))))
        let storedKey = SymmetricKey(data: SHA256.hash(data: clientKey))
        let message = Data("\(username):\(challenge.nonce)".utf8)
        let signature = HMAC<SHA256>.authenticationCode(for: message, using: storedKey)
        return zip(clientKey, signature).map { String(format: "%02x", $0.0 ^ $0.1) }.joined()
    }

    private static func nonce() -> String {
        let bytes = (0..<16).map { _ in UInt8.random(in: .min ... .max) }
        return Data(bytes).map { String(format: "%02x", $0) }.joined()
    }

    private static func sha256(_ value: String) -> String {
        let digest = SHA256.hash(data: Data(value.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private static func extractCookie(from response: HTTPURLResponse) -> String? {
        let cookies = response.value(forHTTPHeaderField: "Set-Cookie") ?? response.allHeaderFields.first { key, _ in
            String(describing: key).caseInsensitiveCompare("Set-Cookie") == .orderedSame
        }.map { String(describing: $0.value) }

        guard let rawCookie = cookies else { return nil }
        return rawCookie
            .split(separator: ";", maxSplits: 1)
            .first
            .map(String.init)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func validate(response: URLResponse, data: Data) throws {
        let http = try httpResponse(from: response)
        if http.statusCode == 401 {
            throw APIError.unauthorized
        }
        if http.statusCode >= 400 {
            throw APIError.httpError(statusCode: http.statusCode, body: String(data: data, encoding: .utf8) ?? "")
        }
        if let contentType = http.value(forHTTPHeaderField: "Content-Type")?.lowercased(),
           contentType.contains("text/html"),
           let body = String(data: data.prefix(500), encoding: .utf8),
           body.lowercased().contains("<html") {
            throw APIError.custom("Received an HTML response instead of JSON. This often happens when authentication is still required.")
        }
    }

    private static func httpResponse(from response: URLResponse) throws -> HTTPURLResponse {
        guard let http = response as? HTTPURLResponse else {
            throw APIError.custom("Invalid response")
        }
        return http
    }

    private func mapError(_ error: Error) -> APIError {
        if let apiError = error as? APIError {
            return apiError
        }
        return .custom(error.localizedDescription)
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

private extension String {
    var nonEmptyValue: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
