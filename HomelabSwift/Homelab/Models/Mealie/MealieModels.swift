import Foundation

private func cleaned(_ value: String?) -> String? {
    guard let text = value?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
    return text
}

struct MealieUser: Decodable, Sendable {
    let username: String?
    let fullName: String?
    let email: String?

    var identity: String? { cleaned(username) ?? cleaned(fullName) ?? cleaned(email) }
}

struct MealieAbout: Decodable, Sendable {
    let version: String?
}

struct MealieStatistics: Decodable, Sendable {
    let totalRecipes: Int
    let totalUsers: Int
    let totalCategories: Int
    let totalTags: Int
    let totalTools: Int
}

struct MealieName: Decodable, Sendable {
    let name: String?
}

struct MealieRecipe: Decodable, Sendable {
    let id: String?
    let name: String
    let slug: String?
    let rating: Double?
    let dateAdded: Date?
    let createdAt: Date?
    let recipeCategory: [MealieName?]?
    let tags: [MealieName?]?

    var category: String? { cleaned(recipeCategory?.first.flatMap { $0 }?.name) }

    private enum CodingKeys: String, CodingKey {
        case id, name, slug, rating, dateAdded, createdAt, recipeCategory, tags
    }

    init(from decoder: Decoder) throws {
        let data = try decoder.container(keyedBy: CodingKeys.self)
        guard let title = cleaned(try data.decode(String.self, forKey: .name)) else {
            throw DecodingError.dataCorruptedError(forKey: .name, in: data, debugDescription: "Empty recipe name")
        }
        name = title
        id = try? data.decode(String.self, forKey: .id)
        slug = try? data.decode(String.self, forKey: .slug)
        let score = (try? data.decode(Double.self, forKey: .rating))
            ?? (try? data.decode(String.self, forKey: .rating)).flatMap(Double.init)
        rating = score?.isFinite == true ? score : nil
        dateAdded = Self.date(try? data.decode(String.self, forKey: .dateAdded))
        createdAt = Self.date(try? data.decode(String.self, forKey: .createdAt))
        recipeCategory = try? data.decode([MealieName?].self, forKey: .recipeCategory)
        tags = try? data.decode([MealieName?].self, forKey: .tags)
    }

    private static func date(_ raw: String?) -> Date? {
        guard var iso = cleaned(raw)?.replacingOccurrences(of: " ", with: "T") else { return nil }
        if iso.count == 10 { iso += "T00:00:00" }
        if iso.count == 16 { iso += ":00" }
        if !iso.hasSuffix("Z"), !iso.dropFirst(10).contains(where: { $0 == "+" || $0 == "-" }) {
            iso += "Z"
        }
        let parser = ISO8601DateFormatter()
        if iso.contains(".") { parser.formatOptions.insert(.withFractionalSeconds) }
        return parser.date(from: iso)
    }
}

struct MealiePage: Decodable, Sendable {
    let page: Int?
    let perPage: Int?
    let total: Int?
    let totalPages: Int?
    let items: [MealieRecipe]

    var recent: [MealieRecipe] {
        Array(items.sorted { lhs, rhs in
            let a = lhs.dateAdded ?? lhs.createdAt ?? .distantPast
            let b = rhs.dateAdded ?? rhs.createdAt ?? .distantPast
            if a != b { return a > b }
            return (lhs.createdAt ?? .distantPast) > (rhs.createdAt ?? .distantPast)
        }.prefix(10))
    }
}

struct MealieMeal: Decodable, Sendable {
    let id: Int?
    let date: String?
    let entryType: String?
    let title: String?
    let text: String?
    let recipe: MealieName?

    var label: String? { cleaned(title) ?? cleaned(recipe?.name) ?? cleaned(text) }
}

enum MealiePanel<Value: Sendable>: Sendable {
    case available(Value)
    case forbidden
    case failed
}

struct MealieDashboardSnapshot: Sendable {
    let statistics: MealiePanel<MealieStatistics>
    let recent: MealiePanel<[MealieRecipe]>
    let today: MealiePanel<[String]>
}

struct MealieSummary: Sendable {
    let version: String?
    let statistics: MealieStatistics

    init(about: MealieAbout?, statistics: MealieStatistics) {
        version = cleaned(about?.version)
        self.statistics = statistics
    }
}
