import Foundation

struct ShelfAuthorization: Decodable, Sendable {
    struct User: Decodable, Sendable { let username: String }
    let user: User
}

struct ShelfLibraries: Decodable, Sendable {
    let libraries: [ShelfLibrary]
}

struct ShelfLibrary: Decodable, Sendable, Identifiable {
    let id: String
    let name: String
    let mediaType: String
    var count: Int? = nil

    enum CodingKeys: String, CodingKey { case id, name, mediaType }
}

struct ShelfProgress: Decodable, Sendable {
    struct Entry: Decodable, Sendable { let isFinished: Bool }
    let mediaProgress: [Entry]
    var inProgress: Int { mediaProgress.filter { !$0.isFinished }.count }
}

struct ShelfItem: Decodable, Sendable {
    struct Media: Decodable, Sendable {
        struct Metadata: Decodable, Sendable { let title: String }
        let metadata: Metadata
    }
    let media: Media
    let addedAt: Int64
}

struct ShelfPage: Decodable, Sendable {
    let total: Int?
    let results: [ShelfItem]?

    enum CodingKeys: String, CodingKey { case total, results }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        // A malformed item must not hide a valid count, or vice versa.
        let count = (try? values.decode(Int.self, forKey: .total))
            ?? (try? values.decode(String.self, forKey: .total)).flatMap(Int.init)
        total = count.flatMap { $0 >= 0 ? $0 : nil }
        results = try? values.decode([ShelfItem].self, forKey: .results)
    }
}

struct ShelfRecent: Sendable {
    let title: String
    let library: String
    let addedAt: Int64

    static func merge(_ libraries: [ShelfLibrary], pages: [ShelfPage?]) -> [Self]? {
        var items: [Self] = []
        for (library, page) in zip(libraries, pages) {
            guard let results = page?.results else { return nil }
            for item in results {
                let title = item.media.metadata.title
                guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
                items.append(Self(title: title, library: library.name, addedAt: item.addedAt))
            }
        }
        return Array(items.sorted { $0.addedAt > $1.addedAt }.prefix(10))
    }
}

struct AudiobookshelfSummary: Sendable {
    let username: String
    let libraries: Int
    let total: Int?

    static func totalCount(_ pages: [ShelfPage?]) -> Int? {
        var sum = 0
        for page in pages {
            guard let count = page?.total, count <= Int.max - sum else { return nil }
            sum += count
        }
        return sum
    }
}

struct AudiobookshelfDashboardSnapshot: Sendable {
    static let libraryLimit = 20
    let libraries: AudiobookshelfPanel<[ShelfLibrary]>
    let recent: AudiobookshelfPanel<[ShelfRecent]>
    let progress: AudiobookshelfPanel<Int>
}

enum AudiobookshelfPanel<Value: Sendable>: Sendable {
    case available(Value)
    case forbidden
    case failed
}
