import Foundation

struct NavidromeServerInfo: Sendable {
    let version: String
    let type: String?
    let serverVersion: String?
}

struct NavidromeLibrary: Sendable {
    let artists: Int
    let albums: Int
}

struct NavidromeAlbum: Sendable {
    let name: String
    let artist: String?
    let year: String?
}

struct NavidromeEntry: Sendable {
    let title: String
    let artist: String?
    let album: String?
    let username: String
    let minutesAgo: Int
}

enum NavidromePanel<Value: Sendable>: Sendable {
    case available(Value)
    case failed
}

struct NavidromeDashboardSnapshot: Sendable {
    let server: NavidromeServerInfo
    let library: NavidromePanel<NavidromeLibrary>
    let songs: NavidromePanel<Int?>
    let recent: NavidromePanel<[NavidromeAlbum]>
    let playing: NavidromePanel<[NavidromeEntry]>
}

struct NavidromeResponse {
    private typealias Object = [String: Any]
    private let fields: Object
    private static let invalid = URLError(.cannotParseResponse)

    init(_ data: Data) throws {
        guard let root = try JSONSerialization.jsonObject(with: data) as? Object,
              let response = root["subsonic-response"] as? Object else { throw Self.invalid }
        if response["status"] as? String == "failed",
           let error = response["error"] as? Object, Self.text(error["code"]) == "40" {
            throw APIError.unauthorized
        }
        guard response["status"] as? String == "ok" else { throw Self.invalid }
        fields = response
    }

    private static func text(_ value: Any?) -> String? {
        if let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() {
            return number.stringValue
        }
        guard let value = value as? String, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return value
    }

    private func required(_ value: Any?) throws -> String {
        guard let result = Self.text(value) else { throw Self.invalid }
        return result
    }

    private func rows(_ value: Any?) throws -> [Object] {
        guard let value else { return [] }
        guard let rows = value as? [Object] else { throw Self.invalid }
        return rows
    }

    func server() throws -> NavidromeServerInfo {
        NavidromeServerInfo(version: try required(fields["version"]), type: Self.text(fields["type"]),
                            serverVersion: Self.text(fields["serverVersion"]))
    }

    func library() throws -> NavidromeLibrary {
        guard let artists = fields["artists"] as? Object else { throw Self.invalid }
        let all = try rows(artists["index"]).flatMap { try rows($0["artist"]) }
        var albums = 0
        for artist in all {
            guard let count = Self.text(artist["albumCount"]).flatMap(Int.init),
                  count >= 0, albums <= Int.max - count else { throw Self.invalid }
            albums += count
        }
        return NavidromeLibrary(artists: all.count, albums: albums)
    }

    func songs() -> Int? {
        guard let search = fields["searchResult3"] as? Object,
              let count = Self.text(search["totalHits"]).flatMap(Int.init), count >= 0 else { return nil }
        return count
    }

    func recent() throws -> [NavidromeAlbum] {
        guard let list = fields["albumList2"] as? Object else { throw Self.invalid }
        return try rows(list["album"]).map {
            NavidromeAlbum(name: try required($0["name"]), artist: Self.text($0["artist"]), year: Self.text($0["year"]))
        }
    }

    func playing() throws -> [NavidromeEntry] {
        guard let value = fields["nowPlaying"] else { return [] }
        guard let playing = value as? Object else { throw Self.invalid }
        return try rows(playing["entry"]).map {
            guard let minutes = Self.text($0["minutesAgo"]).flatMap(Int.init) else { throw Self.invalid }
            return NavidromeEntry(title: try required($0["title"]), artist: Self.text($0["artist"]),
                                  album: Self.text($0["album"]), username: try required($0["username"]), minutesAgo: minutes)
        }
    }
}
