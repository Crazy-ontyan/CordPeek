import Foundation
import ImageIO

struct Presence: Decodable {
    struct User: Decodable { let id, username: String; let global_name, avatar: String? }
    struct Times: Decodable {
        let start, end: Double?
        var begin: Date? { start.map { Date(timeIntervalSince1970: $0 / 1000) } }
        var finish: Date? { end.map { Date(timeIntervalSince1970: $0 / 1000) } }
    }
    struct Game: Decodable {
        struct Assets: Decodable {
            let large_image, small_image: String?
        }
        let type: Int
        let name: String
        let details, state: String?
        let timestamps: Times?
        var application_id: String? = nil
        var assets: Assets? = nil

        var symbol: String {
            switch type {
            case 1: return "video.fill"
            case 2: return "music.note"
            case 3: return "play.tv.fill"
            case 4: return "bubble.left.fill"
            case 5: return "trophy.fill"
            default: return "gamecontroller.fill"
            }
        }

        var summary: String {
            if type == 4 { return state ?? name }
            let parts = [name, details, state].compactMap { $0 }.filter { !$0.isEmpty }
            return parts.joined(separator: " · ")
        }

        var artworkURL: URL? {
            for key in [assets?.large_image, assets?.small_image].compactMap({ $0 }) {
                if key.hasPrefix("mp:"), key.count > 3,
                   let url = URL(string: "https://media.discordapp.net/\(key.dropFirst(3))"),
                   url.host == "media.discordapp.net" { return url }
                if let app = application_id, Self.numeric(app), Self.numeric(key) {
                    return URL(string: "https://cdn.discordapp.com/app-assets/\(app)/\(key).png?size=128")
                }
            }
            return nil
        }

        private static func numeric(_ key: String) -> Bool {
            (1...20).contains(key.count) && key.allSatisfy { $0.isASCII && $0.isNumber }
        }
    }
    struct Track: Decodable {
        let song, artist: String
        let timestamps: Times
        var album_art_url: String? = nil

        var coverURL: URL? {
            guard let raw = album_art_url, let url = URL(string: raw),
                  url.scheme == "https", url.host == "i.scdn.co",
                  url.path.hasPrefix("/image/"), url.user == nil, url.password == nil,
                  url.port == nil else { return nil }
            return url
        }
    }
    let discord_user: User
    let discord_status: String
    let activities: [Game]
    let spotify: Track?
    let listening_to_spotify: Bool
    struct Display {
        var games: [Game] = []
        var music: Track?
        var other: [Game] = []
        var count: Int { games.count + (music == nil ? 0 : 1) + other.count }
    }

    func display(at date: Date, limit: Int = .max) -> Display {
        // Fill the available rows only after removing expired items. Preserve the
        // provider's order for ties, including multiple simultaneous games.
        let current = activities.filter { ($0.timestamps?.finish ?? .distantFuture) > date }
        let games = Array(current.filter { $0.type == 0 }.prefix(max(0, limit)))
        let track = games.count < limit ? song(at: date) : nil
        let listening = current.filter { $0.type == 2 && !($0.name == "Spotify" && spotify != nil) }
        let watching = current.filter { [1, 3, 5].contains($0.type) }
        let statuses = current.filter { $0.type == 4 }
        let capacity = max(0, limit) - games.count - (track == nil ? 0 : 1)
        return Display(games: games, music: track,
                       other: Array((listening + watching + statuses).prefix(capacity)))
    }

    func song(at date: Date) -> Track? {
        guard listening_to_spotify, let spotify, (spotify.timestamps.finish ?? .distantFuture) > date else { return nil }
        return spotify
    }
}

struct Profile {
    struct Response: Decodable { let data: Presence? }
    var presence: Presence? = nil
    var image: CGImage? = nil
    var gameImages: [URL: CGImage] = [:]
    func artwork(for game: Presence.Game) -> CGImage? {
        game.artworkURL.flatMap { gameImages[$0] }
    }
    var albumImage: CGImage? = nil
    var problem: Notice? = nil
    var revision: String? = nil
    var demo = false
    static var sample: Profile {
        let ms = Date().timeIntervalSince1970 * 1000
        return Profile(presence: Presence(
            discord_user: .init(id: "", username: "sora", global_name: "Sora", avatar: nil),
            discord_status: "online",
            activities: [.init(type: 0, name: "Minecraft", details: "Survival", state: nil,
                               timestamps: .init(start: ms - 2450000, end: nil))],
            spotify: .init(song: "Night Walk", artist: "Aoi", timestamps: .init(start: ms - 30000, end: ms + 180000)),
            listening_to_spotify: true), demo: true)
    }
    static func validID(_ id: String) -> Bool {
        (15...20).contains(id.count) && id.allSatisfy { $0.isASCII && $0.isNumber }
    }
    static func endpoint(_ source: String) -> URL? {
        let raw = source.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.isEmpty { return URL(string: "https://api.lanyard.rest/v1/users") }
        guard let url = URL(string: raw), url.scheme == "https", let host = url.host, !host.isEmpty,
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil else { return nil }
        return url
    }
    static func fetch(_ raw: String, source: String = "") async -> Profile {
        let id = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard validID(id) else {
            return Profile(problem: .invalid)
        }
        do {
            guard let url = endpoint(source)?.appendingPathComponent(id) else { return Profile(problem: .failed) }
            let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
            let (data, response) = try await URLSession.shared.data(for: request)
            switch (response as? HTTPURLResponse)?.statusCode {
            case 404: return Profile(problem: source.isEmpty ? .unavailable : .missing)
            case 503: return Profile(problem: .disconnected)
            case 429: return Profile(problem: .limited)
            case 200: break
            default: return Profile(problem: .failed)
            }
            guard let p = try JSONDecoder().decode(Response.self, from: data).data,
                  p.discord_user.id == id else { return Profile(problem: .failed) }
            let now = Date()
            let gameURLs = Set(p.display(at: now, limit: 2).games.compactMap(\.artworkURL))
            let avatarURL = p.discord_user.avatar.map { "https://cdn.discordapp.com/avatars/\(id)/\($0).png?size=128" }
            async let avatar = Peek.avatar(avatarURL)
            async let cover = Peek.thumbnail(p.song(at: now)?.coverURL)
            var images: [URL: CGImage] = [:]
            await withTaskGroup(of: (URL, CGImage?).self) { group in
                for url in gameURLs { group.addTask { (url, await Peek.thumbnail(url)) } }
                for await (url, image) in group { images[url] = image }
            }
            return await Profile(presence: p, image: avatar, gameImages: images, albumImage: cover,
                                 revision: (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "X-CordPeek-Revision"))
        } catch { return Profile(problem: .failed) }
    }
}

struct ActivityList {
    static let limit = 4
    let profiles: [Profile]

    // Preserve the saved offset for star actions and widget slots even when status changes.
    var onlineFirst: [(offset: Int, element: Profile)] {
        let entries = Array(profiles.enumerated())
        func connected(_ item: (offset: Int, element: Profile)) -> Bool {
            ["online", "idle", "dnd"].contains(item.element.presence?.discord_status ?? "")
        }
        return entries.filter(connected) + entries.filter { !connected($0) }
    }

    var revision: String? {
        guard let first = profiles.first?.revision, profiles.allSatisfy({ $0.revision == first }) else { return nil }
        return first
    }

    static func ids(_ input: String) -> [String] {
        var seen = Set<String>()
        return input.split { $0.isWhitespace || ",、，;".contains($0) }
            .map(String.init).filter { seen.insert($0).inserted }
    }

    static var sample: ActivityList {
        let ms = Date().timeIntervalSince1970 * 1000
        let track = Presence.Track(song: "Blue Hour", artist: "Nagi",
                                   timestamps: .init(start: ms - 76000, end: ms + 90000))
        let game = Presence.Game(type: 0, name: "Rocket League", details: "2v2", state: nil,
                                 timestamps: .init(start: ms - 753000, end: nil))
        func person(_ name: String, _ status: String, games: [Presence.Game] = [],
                    music: Presence.Track? = nil) -> Profile {
            Profile(presence: Presence(
                discord_user: .init(id: "", username: name, global_name: nil, avatar: nil),
                discord_status: status, activities: games, spotify: music,
                listening_to_spotify: music != nil), demo: true)
        }
        return ActivityList(profiles: [.sample, person("Mio", "online", music: track),
                                       person("Ren", "dnd", games: [game]), person("Haru", "offline")])
    }

    static func toggling(_ id: String, in selected: [String]) -> [String] {
        guard Profile.validID(id) else { return selected }
        if selected.contains(id) { return selected.filter { $0 != id } }
        return selected + [id]
    }

    static func page<T>(_ values: [T], index: Int) -> [T] {
        guard index >= 0, index <= values.count / limit else { return [] }
        return Array(values.dropFirst(index * limit).prefix(limit))
    }

    static func load(_ input: String, large: Bool,
                     fetch: @escaping @Sendable (String) async -> Profile = { await Profile.fetch($0) }) async -> ActivityList {
        await loadFavorites(Array(ids(input).prefix(large ? limit : 1)), fetch: fetch)
    }

    static func loadFavorites(_ users: [String],
                              fetch: @escaping @Sendable (String) async -> Profile) async -> ActivityList {
        // Limit concurrent requests while preserving the order selected on the phone.
        await withTaskGroup(of: (Int, Profile).self) { group in
            let width = 4
            for index in users.indices.prefix(width) {
                group.addTask { (index, await fetch(users[index])) }
            }
            var next = width
            var ordered = Array(repeating: Profile(problem: .failed), count: users.count)
            for await (index, profile) in group {
                ordered[index] = profile
                if Task.isCancelled { group.cancelAll(); break }
                if next < users.count {
                    let position = next
                    group.addTask { (position, await fetch(users[position])) }
                    next += 1
                }
            }
            return ActivityList(profiles: ordered)
        }
    }

    func changes(after date: Date) -> [Date] {
        var ends = Set<Date>()
        for profile in profiles {
            guard let p = profile.presence else { continue }
            if let end = p.song(at: date)?.timestamps.finish { ends.insert(end) }
            for activity in p.activities {
                if let end = activity.timestamps?.finish, end > date { ends.insert(end) }
            }
        }
        return ends.sorted()
    }
}
