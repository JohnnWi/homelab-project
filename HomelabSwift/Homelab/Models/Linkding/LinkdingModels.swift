import Foundation

private func nonblank(_ value: String?) -> String? {
    guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
    return value
}

private func linkdingDate(_ value: String?) -> Date? {
    guard let value else { return nil }
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter.date(from: value) ?? ISO8601DateFormatter().date(from: value)
}

struct LinkdingProfile: Decodable, Sendable {
    let id: Int?
    let username: String?

    private enum Keys: CodingKey { case id, username, theme }

    init(from decoder: Decoder) throws {
        let data = try decoder.container(keyedBy: Keys.self)
        id = try? data.decode(Int.self, forKey: .id)
        username = nonblank(try? data.decode(String.self, forKey: .username))
        // Older profiles expose preferences without an account name.
        if username == nil { _ = try data.decode(String.self, forKey: .theme) }
    }
}

struct LinkdingCount: Decodable, Sendable {
    let count: Int

    private enum Keys: CodingKey { case count }

    init(from decoder: Decoder) throws {
        let data = try decoder.container(keyedBy: Keys.self)
        count = try data.decode(Int.self, forKey: .count)
        guard count >= 0 else {
            throw DecodingError.dataCorruptedError(forKey: .count, in: data, debugDescription: "Negative count")
        }
    }
}

protocol LinkdingEntry: Decodable, Sendable {
    static var pageLimit: Int { get }
}

struct LinkdingPage<Entry: LinkdingEntry>: Decodable, Sendable {
    let count: Int
    let results: [Entry]

    private enum Keys: CodingKey { case results }

    init(from decoder: Decoder) throws {
        count = try LinkdingCount(from: decoder).count
        let data = try decoder.container(keyedBy: Keys.self)
        var rows = try data.nestedUnkeyedContainer(forKey: .results)
        var entries: [Entry] = []
        while !rows.isAtEnd && entries.count < Entry.pageLimit {
            entries.append(try rows.decode(Entry.self))
        }
        results = entries
    }
}

struct LinkdingBookmark: LinkdingEntry, Identifiable {
    static let pageLimit = 10
    let id: Int
    let url: String
    let title: String
    let description: String
    let archived: Bool
    let unread: Bool
    let shared: Bool
    let tags: [String]
    let added: Date?
    let modified: Date?

    private enum Keys: String, CodingKey {
        case id, url, title, description, unread, shared
        case websiteTitle = "website_title"
        case archived = "is_archived"
        case tags = "tag_names"
        case added = "date_added"
        case modified = "date_modified"
    }

    init(from decoder: Decoder) throws {
        let data = try decoder.container(keyedBy: Keys.self)
        id = try data.decode(Int.self, forKey: .id)
        let address = try data.decode(String.self, forKey: .url)
        url = address
        title = nonblank(try? data.decode(String.self, forKey: .title))
            ?? nonblank(try? data.decode(String.self, forKey: .websiteTitle)) ?? address
        description = (try? data.decode(String.self, forKey: .description)) ?? ""
        archived = (try? data.decode(Bool.self, forKey: .archived)) ?? false
        unread = (try? data.decode(Bool.self, forKey: .unread)) ?? false
        shared = (try? data.decode(Bool.self, forKey: .shared)) ?? false
        tags = try data.decodeIfPresent([String?].self, forKey: .tags)?.compactMap { $0 } ?? []
        added = linkdingDate(try? data.decode(String.self, forKey: .added))
        modified = linkdingDate(try? data.decode(String.self, forKey: .modified))
    }
}

struct LinkdingTag: LinkdingEntry, Identifiable {
    static let pageLimit = 100
    let id: Int
    let name: String
    let added: Date?

    private enum Keys: String, CodingKey {
        case id, name
        case added = "date_added"
    }

    init(from decoder: Decoder) throws {
        let data = try decoder.container(keyedBy: Keys.self)
        id = try data.decode(Int.self, forKey: .id)
        name = try data.decode(String.self, forKey: .name)
        added = linkdingDate(try? data.decode(String.self, forKey: .added))
    }
}

struct LinkdingSummary: Sendable {
    let username: String?
    let active: Int
    let tags: Int
}

enum LinkdingPanel<Value: Sendable>: Sendable {
    case available(Value)
    case forbidden
    case failed

    var value: Value? {
        if case .available(let value) = self { return value }
        return nil
    }
}

struct LinkdingDashboardSnapshot: Sendable {
    let username: String?
    let bookmarks: LinkdingPanel<LinkdingPage<LinkdingBookmark>>
    let archived: LinkdingPanel<Int>
    let tags: LinkdingPanel<LinkdingPage<LinkdingTag>>
}
