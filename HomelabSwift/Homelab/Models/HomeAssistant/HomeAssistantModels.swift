import Foundation

/// Scalar that never fails to decode: anything that is not a non-blank primitive becomes nil.
private struct HomeAssistantText: Decodable {
    let value: String?

    init(from decoder: Decoder) throws {
        guard let container = try? decoder.singleValueContainer() else {
            value = nil
            return
        }
        let text: String?
        if let string = try? container.decode(String.self) {
            text = string
        } else if let bool = try? container.decode(Bool.self) {
            text = String(bool)
        } else if let integer = try? container.decode(Int64.self) {
            text = String(integer)
        } else if let double = try? container.decode(Double.self) {
            text = String(double)
        } else {
            text = nil
        }
        value = text.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
    }
}

private extension KeyedDecodingContainer {
    func homeAssistantText(_ key: Key) -> String? {
        (try? decode(HomeAssistantText.self, forKey: key))?.value
    }
}

/// GET /api/
struct HomeAssistantStatus: Decodable {
    let message: String?
}

/// GET /api/config
struct HomeAssistantConfig: Decodable {
    let version: String?
    let locationName: String?
    let timeZone: String?
    let units: [String]
    let componentCount: Int?

    private enum CodingKeys: String, CodingKey {
        case version, components
        case locationName = "location_name"
        case timeZone = "time_zone"
        case unitSystem = "unit_system"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = container.homeAssistantText(.version)
        locationName = container.homeAssistantText(.locationName)
        timeZone = container.homeAssistantText(.timeZone)
        let unitSystem = try? container.decode([String: HomeAssistantText].self, forKey: .unitSystem)
        units = ["temperature", "length", "mass", "volume"].compactMap { unitSystem?[$0]?.value }
        componentCount = (try? container.decode([HomeAssistantText].self, forKey: .components))?.count
    }
}

struct HomeAssistantEntity: Decodable, Identifiable {
    let id: String
    let name: String
    let state: String
    let unit: String?
    let lastChanged: String?

    var domain: String { String(id.prefix { $0 != "." }) }

    var displayState: String {
        guard let unit, state != "unavailable", state != "unknown" else { return state }
        return "\(state) \(unit)"
    }

    private enum CodingKeys: String, CodingKey {
        case state, attributes
        case id = "entity_id"
        case lastChanged = "last_changed"
    }

    private enum AttributeKeys: String, CodingKey {
        case friendlyName = "friendly_name"
        case unit = "unit_of_measurement"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let entityId = container.homeAssistantText(.id) ?? ""
        guard let dot = entityId.firstIndex(of: "."),
              dot != entityId.startIndex,
              entityId.index(after: dot) != entityId.endIndex else {
            throw DecodingError.dataCorruptedError(
                forKey: .id, in: container, debugDescription: "Invalid entity_id"
            )
        }
        let attributes = try? container.nestedContainer(keyedBy: AttributeKeys.self, forKey: .attributes)
        id = entityId
        name = attributes?.homeAssistantText(.friendlyName) ?? entityId
        state = container.homeAssistantText(.state) ?? "—"
        unit = attributes?.homeAssistantText(.unit)
        // Home Assistant sends microseconds, which ISO8601DateFormatter does not reliably parse.
        lastChanged = container.homeAssistantText(.lastChanged)?
            .replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression)
    }
}

/// GET /api/states. Malformed rows are skipped instead of failing the whole list.
struct HomeAssistantStates: Decodable {
    private struct Row: Decodable {
        let entity: HomeAssistantEntity?

        init(from decoder: Decoder) throws {
            entity = try? HomeAssistantEntity(from: decoder)
        }
    }

    let entities: [HomeAssistantEntity]

    init(from decoder: Decoder) throws {
        entities = try [Row](from: decoder).compactMap(\.entity)
    }
}

struct HomeAssistantDomainGroup: Identifiable {
    let domain: String
    let entities: [HomeAssistantEntity]

    var id: String { domain }
}

struct HomeAssistantDashboardSnapshot {
    let config: HomeAssistantConfig
    let entities: [HomeAssistantEntity]

    var name: String { config.locationName ?? "Home Assistant" }
    var version: String { config.version ?? "—" }

    func groups(matching query: String) -> [HomeAssistantDomainGroup] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = term.isEmpty ? entities : entities.filter {
            $0.name.localizedCaseInsensitiveContains(term) || $0.id.localizedCaseInsensitiveContains(term)
        }
        return Dictionary(grouping: matches, by: \.domain)
            .map { HomeAssistantDomainGroup(domain: $0.key, entities: $0.value) }
            .sorted { $0.domain < $1.domain }
    }
}
