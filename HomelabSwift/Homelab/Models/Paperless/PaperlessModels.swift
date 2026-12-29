import Foundation

/// An absent or mistyped optional field becomes nil instead of failing the response.
private extension KeyedDecodingContainer {
    func paperlessText(_ key: Key) -> String? {
        guard let text = try? decode(String.self, forKey: key),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return text
    }

    func paperlessInt(_ key: Key) -> Int? {
        if let number = try? decode(Int.self, forKey: key) { return number }
        guard let text = try? decode(String.self, forKey: key) else { return nil }
        return Int(text)
    }
}

/// List that skips malformed rows instead of failing as a whole.
private struct PaperlessRows<Element: Decodable>: Decodable {
    private struct Row: Decodable {
        let value: Element?

        init(from decoder: Decoder) throws {
            value = try? Element(from: decoder)
        }
    }

    let values: [Element]

    init(from decoder: Decoder) throws {
        values = try [Row?](from: decoder).compactMap { $0?.value }
    }
}

struct PaperlessFileType: Decodable, Identifiable {
    let mimeType: String
    let count: Int

    var id: String { mimeType }

    private enum CodingKeys: String, CodingKey {
        case mimeType = "mime_type"
        case mimeTypeCount = "mime_type_count"
        case documentCount = "document_count"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        mimeType = try container.decode(String.self, forKey: .mimeType)
        // Servers send mime_type_count; document_count is accepted as a tolerant alternative.
        if let value = container.paperlessInt(.mimeTypeCount) ?? container.paperlessInt(.documentCount) {
            count = value
        } else {
            count = try container.decode(Int.self, forKey: .mimeTypeCount)
        }
    }
}

/// GET /api/statistics/. The total is required: it identifies a Paperless-ngx server.
struct PaperlessStatistics: Decodable {
    let total: Int
    /// Nil when the server has no inbox tag.
    let inbox: Int?
    let characters: Int?
    let fileTypes: [PaperlessFileType]

    private enum CodingKeys: String, CodingKey {
        case total = "documents_total"
        case inbox = "documents_inbox"
        case characters = "character_count"
        case fileTypes = "document_file_type_counts"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        total = try container.decode(Int.self, forKey: .total)
        inbox = container.paperlessInt(.inbox)
        characters = container.paperlessInt(.characters)
        let rows = try? container.decode(PaperlessRows<PaperlessFileType>.self, forKey: .fileTypes)
        fileTypes = (rows?.values ?? []).sorted { $0.count > $1.count }
    }
}

struct PaperlessDocument: Decodable, Identifiable {
    let id: Int
    let title: String
    /// Midnight UTC of the document's day.
    let created: Date?
    let correspondentId: Int?
    let documentTypeId: Int?
    let tagIds: [Int]

    private enum CodingKeys: String, CodingKey {
        case id, title, created, tags
        case correspondent
        case documentType = "document_type"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int.self, forKey: .id)
        title = container.paperlessText(.title) ?? "—"
        created = container.paperlessText(.created).flatMap(Self.day)
        correspondentId = container.paperlessInt(.correspondent)
        documentTypeId = container.paperlessInt(.documentType)
        tagIds = (try? container.decode(PaperlessRows<Int>.self, forKey: .tags))?.values ?? []
    }

    /// A date since API version 9, a date-time before: the day is always the first ten characters.
    private static func day(_ text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: String(text.prefix(10)))
    }
}

/// GET /api/documents/
struct PaperlessDocuments: Decodable {
    let documents: [PaperlessDocument]

    private enum CodingKeys: String, CodingKey {
        case results
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        var seen = Set<Int>()
        documents = try container.decode(PaperlessRows<PaperlessDocument>.self, forKey: .results).values
            .filter { seen.insert($0.id).inserted }
    }
}

/// One page of GET /api/tags/, /api/correspondents/ or /api/document_types/.
struct PaperlessNamesPage: Decodable {
    private struct Entry: Decodable {
        let id: Int
        let name: String
    }

    let count: Int
    let hasNext: Bool
    let names: [Int: String]

    private enum CodingKeys: String, CodingKey {
        case count, next, results
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        count = try container.decode(Int.self, forKey: .count)
        hasNext = container.paperlessText(.next) != nil
        let entries = try container.decode(PaperlessRows<Entry>.self, forKey: .results).values
        names = Dictionary(entries.map { ($0.id, $0.name) }, uniquingKeysWith: { _, last in last })
    }
}

struct PaperlessNames {
    /// Size of the whole list, even when only part of the names was read.
    let count: Int
    let names: [Int: String]
}

/// Result of a single endpoint: users can lack model permissions, so each panel succeeds or fails on its own.
enum PaperlessPanel<Value: Sendable>: Sendable {
    case available(Value)
    case forbidden
    case failed

    var value: Value? {
        if case .available(let value) = self { return value }
        return nil
    }
}

struct PaperlessDashboardSnapshot {
    let statistics: PaperlessStatistics
    let documents: PaperlessPanel<[PaperlessDocument]>
    let tags: PaperlessPanel<PaperlessNames>
    let correspondents: PaperlessPanel<PaperlessNames>
    let documentTypes: PaperlessPanel<PaperlessNames>
}
