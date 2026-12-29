import Foundation

/// Immich adds and removes fields often: an absent or mistyped field becomes nil instead of failing the response.
private extension KeyedDecodingContainer {
    func immichText(_ key: Key) -> String? {
        guard let text = try? decode(String.self, forKey: key),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return text
    }

    func immichInt(_ key: Key) -> Int? {
        if let number = try? decode(Int.self, forKey: key) { return number }
        guard let text = try? decode(String.self, forKey: key) else { return nil }
        return Int(text)
    }
}

/// List that skips malformed rows instead of failing as a whole.
private struct ImmichRows<Element: Decodable>: Decodable {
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

private func uniqueById<T: Identifiable>(_ items: [T]) -> [T] {
    var seen = Set<T.ID>()
    return items.filter { seen.insert($0.id).inserted }
}

/// GET /api/server/version. The three numbers are required: they identify an Immich server.
struct ImmichVersion: Decodable {
    let displayName: String

    private enum CodingKeys: String, CodingKey {
        case major, minor, patch, prerelease
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let major = try container.decode(Int.self, forKey: .major)
        let minor = try container.decode(Int.self, forKey: .minor)
        let patch = try container.decode(Int.self, forKey: .patch)
        let suffix = container.immichInt(.prerelease).map { "-rc.\($0)" } ?? ""
        displayName = "v\(major).\(minor).\(patch)\(suffix)"
    }
}

/// GET /api/server/about
struct ImmichAbout: Decodable {
    let build: String?
    let components: [String]

    private enum CodingKeys: String, CodingKey {
        case build, nodejs, ffmpeg, exiftool, libvips
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        build = container.immichText(.build)
        let labels: [(CodingKeys, String)] = [
            (.nodejs, "Node.js"), (.ffmpeg, "FFmpeg"), (.exiftool, "ExifTool"), (.libvips, "libvips")
        ]
        components = labels.compactMap { key, label in
            container.immichText(key).map { "\(label) \($0)" }
        }
    }
}

/// GET /api/users/me. The id is required: it proves that the server accepted the key.
struct ImmichUser: Decodable {
    let name: String
    let quotaSize: Int?
    let quotaUsage: Int?

    private enum CodingKeys: String, CodingKey {
        case id, name, email
        case quotaSize = "quotaSizeInBytes"
        case quotaUsage = "quotaUsageInBytes"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        _ = try container.decode(String.self, forKey: .id)
        name = container.immichText(.name) ?? container.immichText(.email) ?? "—"
        quotaSize = container.immichInt(.quotaSize)
        quotaUsage = container.immichInt(.quotaUsage)
    }
}

/// GET /api/assets/statistics
struct ImmichAssetStats: Decodable {
    let images: Int?
    let videos: Int?
    let total: Int?

    private enum CodingKeys: String, CodingKey {
        case images, videos, total
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        images = container.immichInt(.images)
        videos = container.immichInt(.videos)
        total = container.immichInt(.total)
    }
}

struct ImmichUserUsage: Decodable, Identifiable {
    let id: String
    let name: String
    let photos: Int?
    let videos: Int?
    let usage: Int?

    private enum CodingKeys: String, CodingKey {
        case photos, videos, usage
        case id = "userId"
        case name = "userName"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = container.immichText(.name) ?? "—"
        photos = container.immichInt(.photos)
        videos = container.immichInt(.videos)
        usage = container.immichInt(.usage)
    }
}

/// GET /api/server/statistics (administrators only)
struct ImmichServerStats: Decodable {
    let photos: Int?
    let videos: Int?
    let usage: Int?
    let users: [ImmichUserUsage]

    private enum CodingKeys: String, CodingKey {
        case photos, videos, usage, usageByUser
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        photos = container.immichInt(.photos)
        videos = container.immichInt(.videos)
        usage = container.immichInt(.usage)
        let rows = try? container.decode(ImmichRows<ImmichUserUsage>.self, forKey: .usageByUser)
        users = uniqueById(rows?.values ?? []).sorted { ($0.usage ?? 0) > ($1.usage ?? 0) }
    }
}

struct ImmichAlbum: Decodable, Identifiable {
    let id: String
    let name: String
    let assetCount: Int?
    let shared: Bool

    private enum CodingKeys: String, CodingKey {
        case id, assetCount, shared
        case name = "albumName"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = container.immichText(.name) ?? "—"
        assetCount = container.immichInt(.assetCount)
        shared = (try? container.decode(Bool.self, forKey: .shared)) ?? false
    }
}

/// GET /api/albums, largest first.
struct ImmichAlbums: Decodable {
    let albums: [ImmichAlbum]

    init(from decoder: Decoder) throws {
        let rows = try ImmichRows<ImmichAlbum>(from: decoder)
        albums = uniqueById(rows.values).sorted { ($0.assetCount ?? 0) > ($1.assetCount ?? 0) }
    }
}

/// Result of a single endpoint: API keys can be scoped, so each panel succeeds or fails on its own.
enum ImmichPanel<Value: Sendable>: Sendable {
    case available(Value)
    case forbidden
    case failed

    var value: Value? {
        if case .available(let value) = self { return value }
        return nil
    }

    var isForbidden: Bool {
        if case .forbidden = self { return true }
        return false
    }
}

struct ImmichDashboardSnapshot {
    let version: String
    let about: ImmichPanel<ImmichAbout>
    let user: ImmichPanel<ImmichUser>
    let assets: ImmichPanel<ImmichAssetStats>
    let server: ImmichPanel<ImmichServerStats>
    let albums: ImmichPanel<ImmichAlbums>
}

struct ImmichSummary {
    let version: String
    let assets: ImmichAssetStats?
    let serverUsage: Int?
}
