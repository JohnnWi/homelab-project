import Foundation

struct ChangeDetectionSystemInfo: Decodable, Sendable {
    let version: String
    let watchCount: Int
    let queueSize: Int?

    enum CodingKeys: String, CodingKey {
        case version
        case watchCount = "watch_count"
        case queueSize = "queue_size"
    }
}

struct ChangeDetectionWatch: Decodable, Identifiable, Sendable {
    let id: String
    let url: String
    let title: String
    let lastChanged: Date?
    let lastChecked: Date?
    let lastError: String?
    let paused: Bool
    let muted: Bool
    let tags: [String]

    enum CodingKeys: String, CodingKey {
        case url, title, paused, muted, tags
        case lastChanged = "last_changed"
        case lastChecked = "last_checked"
        case lastError = "last_error"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let key = decoder.codingPath.last?.stringValue, UUID(uuidString: key) != nil else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid watch UUID"))
        }
        id = key
        url = try c.decode(String.self, forKey: .url)
        guard !url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DecodingError.dataCorruptedError(forKey: .url, in: c, debugDescription: "Empty URL")
        }
        let name = (try? c.decode(String.self, forKey: .title))?.trimmingCharacters(in: .whitespacesAndNewlines)
        title = name.flatMap { $0.isEmpty ? nil : $0 } ?? url
        paused = try c.decode(Bool.self, forKey: .paused)
        muted = (try? c.decode(Bool.self, forKey: .muted)) ?? false
        tags = (try? c.decode([String].self, forKey: .tags)) ?? []
        // Only a nonempty string represents an error. Booleans and null are sentinels.
        let message = (try? c.decode(String.self, forKey: .lastError))?.trimmingCharacters(in: .whitespacesAndNewlines)
        lastError = message.flatMap { $0.isEmpty ? nil : $0 }
        func date(_ key: CodingKeys) -> Date? {
            guard let seconds = try? c.decode(Double.self, forKey: key), seconds > 0 else { return nil }
            return Date(timeIntervalSince1970: seconds)
        }
        lastChanged = date(.lastChanged)
        lastChecked = date(.lastChecked)
    }
}

struct ChangeDetectionWatchList: Decodable, Sendable {
    let watches: [ChangeDetectionWatch]

    init(from decoder: Decoder) throws {
        struct Entry: Decodable {
            let watch: ChangeDetectionWatch?
            init(from decoder: Decoder) throws {
                watch = try? ChangeDetectionWatch(from: decoder)
            }
        }
        watches = try [String: Entry](from: decoder).values.compactMap(\.watch).sorted {
            if ($0.lastError == nil) != ($1.lastError == nil) { return $0.lastError != nil }
            let order = $0.title.localizedStandardCompare($1.title)
            return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
        }
    }
}

struct ChangeDetectionDashboardSnapshot: Sendable {
    let base: String
    let info: ChangeDetectionSystemInfo
    let watches: [ChangeDetectionWatch]
    var errorCount: Int { watches.filter { $0.lastError != nil }.count }
}
