import Foundation

struct GotifyUser: Decodable, Sendable {
    let id: Int
    let name: String
    let admin: Bool
}

struct GotifyVersion: Decodable, Sendable {
    let version: String
    let commit: String?
    let buildDate: String?
}

struct GotifyHealth: Decodable, Sendable {
    let health: String
    let database: String
}

// Only decode fields needed by the dashboard. Both lists contain credentials.
struct GotifyApplication: Decodable, Identifiable, Sendable {
    let id: Int
    let name: String
    let description: String?
    let defaultPriority: Int?
}

private func gotifyDate(_ raw: String?) -> Date? {
    guard let raw else { return nil }
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let date = formatter.date(from: raw) { return date }
    formatter.formatOptions = [.withInternetDateTime]
    return formatter.date(from: raw)
}

struct GotifyClient: Decodable, Identifiable, Sendable {
    let id: Int
    let name: String
    private let lastUsed: String?
    var lastUsedDate: Date? { gotifyDate(lastUsed) }
}

struct GotifyMessage: Decodable, Identifiable, Sendable {
    let id: Int
    let appid: Int
    let title: String?
    let message: String
    let priority: Int?
    private let date: String?
    var sentAt: Date? { gotifyDate(date) }

    func applicationName(in apps: [GotifyApplication]) -> String {
        apps.first { $0.id == appid }?.name ?? String(appid)
    }
}

struct GotifyPage: Decodable, Sendable {
    static let limit = 25
    let messages: [GotifyMessage]
}

struct GotifySummary: Sendable {
    let version: String
    let applications: Int
    let messages: Int
}

enum GotifyPanel<Value: Sendable>: Sendable {
    case available(Value)
    case forbidden
    case failed
}

struct GotifyStatus: Sendable {
    let version: String
    let health: GotifyHealth
    let user: String
}

struct GotifyDashboardSnapshot: Sendable {
    let server: GotifyPanel<GotifyStatus>
    let applications: GotifyPanel<[GotifyApplication]>
    let clients: GotifyPanel<[GotifyClient]>
    let messages: GotifyPanel<[GotifyMessage]>

    var apps: [GotifyApplication] {
        if case .available(let apps) = applications { return apps }
        return []
    }
}
