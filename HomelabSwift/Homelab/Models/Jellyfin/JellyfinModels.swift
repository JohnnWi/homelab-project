import Foundation

/// An absent or mistyped optional field becomes nil instead of failing the response.
private extension KeyedDecodingContainer {
    func jellyfinText(_ key: Key) -> String? {
        guard let text = try? decode(String.self, forKey: key),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return text
    }

    func jellyfinInt(_ key: Key) -> Int? {
        if let number = try? decode(Int.self, forKey: key) { return number }
        guard let text = try? decode(String.self, forKey: key) else { return nil }
        return Int(text)
    }
}

/// List that skips malformed rows and repeated ids instead of failing as a whole.
private struct JellyfinRows<Element: Decodable & Identifiable>: Decodable where Element.ID == String {
    private struct Row: Decodable {
        let value: Element?

        init(from decoder: Decoder) throws {
            value = try? Element(from: decoder)
        }
    }

    let values: [Element]

    init(from decoder: Decoder) throws {
        var seen = Set<String>()
        values = try [Row?](from: decoder).compactMap { $0?.value }
            .filter { seen.insert($0.id).inserted }
    }
}

/// GET /System/Info. The id is required: it identifies a Jellyfin server.
struct JellyfinServerInfo: Decodable {
    let id: String
    let name: String?
    let version: String?
    /// Nil on recent servers, which no longer fill the field.
    let operatingSystem: String?

    private enum CodingKeys: String, CodingKey {
        case id = "Id"
        case name = "ServerName"
        case version = "Version"
        case operatingSystem = "OperatingSystem"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = container.jellyfinText(.id) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: container, debugDescription: "Missing Id")
        }
        self.id = id
        name = container.jellyfinText(.name)
        version = container.jellyfinText(.version)
        operatingSystem = container.jellyfinText(.operatingSystem)
    }
}

/// GET /Items/Counts. Each count is nil when the server version does not report it.
struct JellyfinCounts: Decodable {
    let movies: Int?
    let series: Int?
    let episodes: Int?
    let artists: Int?
    let albums: Int?
    let songs: Int?
    let books: Int?

    private enum CodingKeys: String, CodingKey {
        case movies = "MovieCount"
        case series = "SeriesCount"
        case episodes = "EpisodeCount"
        case artists = "ArtistCount"
        case albums = "AlbumCount"
        case songs = "SongCount"
        case books = "BookCount"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        movies = container.jellyfinInt(.movies)
        series = container.jellyfinInt(.series)
        episodes = container.jellyfinInt(.episodes)
        artists = container.jellyfinInt(.artists)
        albums = container.jellyfinInt(.albums)
        songs = container.jellyfinInt(.songs)
        books = container.jellyfinInt(.books)
    }
}

struct JellyfinLibrary: Decodable, Identifiable {
    let id: String
    let name: String
    /// Nil for libraries with mixed content.
    let collectionType: String?

    private enum CodingKeys: String, CodingKey {
        case id = "Id"
        case name = "Name"
        case collectionType = "CollectionType"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = container.jellyfinText(.name) ?? "—"
        collectionType = container.jellyfinText(.collectionType)?.lowercased()
    }
}

/// GET /Library/MediaFolders
struct JellyfinLibraries: Decodable {
    let libraries: [JellyfinLibrary]

    private enum CodingKeys: String, CodingKey {
        case items = "Items"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        libraries = try container.decode(JellyfinRows<JellyfinLibrary>.self, forKey: .items).values
    }
}

struct JellyfinNowPlaying: Decodable {
    let title: String
    let seriesName: String?

    private enum CodingKeys: String, CodingKey {
        case title = "Name"
        case seriesName = "SeriesName"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        title = container.jellyfinText(.title) ?? "—"
        seriesName = container.jellyfinText(.seriesName)
    }
}

struct JellyfinSession: Decodable, Identifiable {
    private struct PlayState: Decodable {
        let isPaused: Bool?

        enum CodingKeys: String, CodingKey {
            case isPaused = "IsPaused"
        }
    }

    let id: String
    let userName: String?
    let client: String?
    let deviceName: String?
    /// Nil when the session is idle.
    let nowPlaying: JellyfinNowPlaying?
    let isPaused: Bool
    let lastActivity: String?

    private enum CodingKeys: String, CodingKey {
        case id = "Id"
        case userName = "UserName"
        case client = "Client"
        case deviceName = "DeviceName"
        case nowPlaying = "NowPlayingItem"
        case playState = "PlayState"
        case lastActivity = "LastActivityDate"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        userName = container.jellyfinText(.userName)
        client = container.jellyfinText(.client)
        deviceName = container.jellyfinText(.deviceName)
        nowPlaying = try? container.decode(JellyfinNowPlaying.self, forKey: .nowPlaying)
        isPaused = (try? container.decode(PlayState.self, forKey: .playState))?.isPaused == true
        lastActivity = container.jellyfinText(.lastActivity)
    }
}

/// GET /Sessions. Sessions that are playing something come first, then the most recently active ones.
struct JellyfinSessions: Decodable {
    let sessions: [JellyfinSession]

    init(from decoder: Decoder) throws {
        sessions = try JellyfinRows<JellyfinSession>(from: decoder).values.sorted { first, second in
            if (first.nowPlaying != nil) != (second.nowPlaying != nil) { return first.nowPlaying != nil }
            // Activity dates are ISO 8601 in UTC, so their text order is also the chronological one.
            return (first.lastActivity ?? "") > (second.lastActivity ?? "")
        }
    }
}

/// Result of a single endpoint: each panel succeeds or fails on its own.
enum JellyfinPanel<Value: Sendable>: Sendable {
    case available(Value)
    case forbidden
    case failed

    var value: Value? {
        if case .available(let value) = self { return value }
        return nil
    }
}

struct JellyfinDashboardSnapshot {
    let info: JellyfinServerInfo
    let counts: JellyfinPanel<JellyfinCounts>
    let libraries: JellyfinPanel<JellyfinLibraries>
    let sessions: JellyfinPanel<JellyfinSessions>
}

struct JellyfinSummary {
    let info: JellyfinServerInfo
    let counts: JellyfinCounts?
}
