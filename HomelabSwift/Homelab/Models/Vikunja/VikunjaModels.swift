import Foundation

struct VikunjaProject: Codable, Identifiable, Sendable {
    let id: Int
    let title: String
    let isArchived: Bool?
    let description: String?

    enum CodingKeys: String, CodingKey {
        case id, title, description
        case isArchived = "is_archived"
    }
}

// Updates replace the entire task, including fields unknown to this client.
private enum VikunjaValue: Codable, Sendable {
    case null, boolean(Bool), number(Decimal), string(String)
    case array([Self]), object([String: Self])

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let value = try? c.decode(Bool.self) { self = .boolean(value) }
        else if let value = try? c.decode(Decimal.self) { self = .number(value) }
        else if let value = try? c.decode(String.self) { self = .string(value) }
        else if let value = try? c.decode([Self].self) { self = .array(value) }
        else { self = .object(try c.decode([String: Self].self)) }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .boolean(let value): try c.encode(value)
        case .number(let value): try c.encode(value)
        case .string(let value): try c.encode(value)
        case .array(let value): try c.encode(value)
        case .object(let value): try c.encode(value)
        }
    }
}

struct VikunjaTask: Codable, Identifiable, Sendable {
    private var fields: [String: VikunjaValue]
    let id: Int
    let title: String
    let priority: Int
    let projectId: Int?
    let identifier: String?
    let dueDate: Date?
    let created: Date?
    let updated: Date?

    var done: Bool {
        if case .boolean(let value) = fields["done"] { return value }
        return false
    }

    init(from decoder: Decoder) throws {
        let data = try [String: VikunjaValue](from: decoder)
        fields = data
        func string(_ key: String) -> String? {
            if case .string(let value) = data[key] { return value }
            return nil
        }
        func integer(_ key: String) -> Int? {
            if case .number(let value) = data[key] { return Int(NSDecimalNumber(decimal: value).stringValue) }
            return nil
        }
        func date(_ key: String) -> Date? {
            guard let raw = string(key), !raw.hasPrefix("0001-01-01T00:00:00") else { return nil }
            return (try? Date(raw, strategy: .iso8601)) ??
                (try? Date(raw, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
        }
        guard let taskId = integer("id"), let name = string("title") else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid task"))
        }
        id = taskId
        title = name
        priority = integer("priority") ?? 0
        projectId = integer("project_id")
        identifier = string("identifier")
        dueDate = date("due_date")
        created = date("created")
        updated = date("updated")
    }

    func encode(to encoder: Encoder) throws { try fields.encode(to: encoder) }

    func settingDone(_ value: Bool) -> Self {
        var copy = self
        copy.fields["done"] = .boolean(value)
        return copy
    }
}

struct VikunjaDashboardSnapshot: Sendable {
    let base: String
    let version: String
    let projects: [VikunjaProject]
    let tasks: [Int: [VikunjaTask]]
    let forbidden: Bool

    var openCount: Int { tasks.values.reduce(0) { $0 + $1.count } }
}
