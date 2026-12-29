import Foundation

struct MinifluxProfile: Decodable, Sendable {
    let id: Int
    let username: String
    let isAdmin: Bool?
}

struct MinifluxCategory: Decodable, Sendable {
    let id: Int
    let title: String
}

struct MinifluxFeed: Decodable, Identifiable, Sendable {
    let id: Int
    let title: String
    let siteUrl: String?
    let feedUrl: String?
    let parsingErrorCount: Int?
    let disabled: Bool?
    let category: MinifluxCategory?
}

struct MinifluxCounters: Decodable, Sendable {
    let reads: [String: Int]
    let unreads: [String: Int]
    var read: Int { reads.values.reduce(0, +) }
    var unread: Int { unreads.values.reduce(0, +) }
}

struct MinifluxEntry: Decodable, Identifiable, Sendable {
    struct Feed: Decodable, Sendable {
        let id: Int
        let title: String
    }

    let id: Int
    let title: String
    let url: String?
    let status: String?
    let starred: Bool?
    let publishedAt: Date?
    let createdAt: String?
    let feed: Feed?

    enum CodingKeys: String, CodingKey {
        case id, title, url, status, starred, publishedAt, createdAt, feed
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(Int.self, forKey: .id)
        title = try values.decode(String.self, forKey: .title)
        url = try values.decodeIfPresent(String.self, forKey: .url)
        status = try values.decodeIfPresent(String.self, forKey: .status)
        starred = try values.decodeIfPresent(Bool.self, forKey: .starred)
        createdAt = try values.decodeIfPresent(String.self, forKey: .createdAt)
        feed = try values.decodeIfPresent(Feed.self, forKey: .feed)
        if let raw = try? values.decode(String.self, forKey: .publishedAt) {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            publishedAt = formatter.date(from: raw) ?? ISO8601DateFormatter().date(from: raw)
        } else {
            publishedAt = nil
        }
    }
}

struct MinifluxEntries: Decodable, Sendable {
    let total: Int
    let entries: [MinifluxEntry]
}

struct MinifluxSummary: Sendable {
    let username: String
    let feeds: Int
    let unread: Int
}

enum MinifluxPanel<Value: Sendable>: Sendable {
    case available(Value)
    case forbidden
    case failed

    var value: Value? {
        if case .available(let data) = self { return data }
        return nil
    }
}

struct MinifluxDashboardSnapshot: Sendable {
    let profile: MinifluxProfile
    let feeds: MinifluxPanel<[MinifluxFeed]>
    let categories: MinifluxPanel<[MinifluxCategory]>
    let counters: MinifluxPanel<MinifluxCounters>
    let entries: MinifluxPanel<MinifluxEntries>
}
