import Foundation
import ImageIO

struct Presence: Decodable {
    struct User: Decodable {
        let id, username: String
        let global_name, avatar: String?
        var avatar_url: String? = nil
        var avatar_decoration_data: AvatarDecoration? = nil
        struct Collectibles: Decodable {
            struct Plate: Decodable { let asset: String? }
            let nameplate: Plate?
        }
        var collectibles: Collectibles? = nil
        var nameplate: String? = nil
        var banner: String? = nil
        var banner_guild_id: String? = nil

        var bannerURL: URL? {
            guard Profile.validID(id), let banner, (1...128).contains(banner.utf8.count),
                  banner.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-") })
            else { return nil }
            let folder: String
            if let guild = banner_guild_id {
                guard Profile.validID(guild) else { return nil }
                folder = "guilds/\(guild)/users/\(id)/banners"
            } else {
                folder = "banners/\(id)"
            }
            return URL(string: "https://cdn.discordapp.com/\(folder)/\(banner).png?size=1024")
        }

        var avatarSource: AvatarSource {
            let url = avatar_url ?? avatar.map { "https://cdn.discordapp.com/avatars/\(id)/\($0).png?size=128" }
            return AvatarSource(url: url, decoration: avatar_decoration_data,
                                nameplate: nameplate ?? collectibles?.nameplate?.asset)
        }
    }
    struct Times: Decodable, Equatable {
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

        // Listening is provider-independent. Only use app names when a player
        // publishes Playing, which otherwise describes an actual game.
        private static let players: Set<String> = [
            "spotify", "bitchord", "applemusic", "youtubemusic", "amazonmusic",
            "tidal", "deezer", "soundcloud", "musicbee", "foobar2000", "cider",
            "itunes", "qobuz", "ytmdesktop", "youtubemusicdesktop", "plexamp",
            "aimp", "winamp", "kugoumusic", "neteasecloudmusic", "qqmusic",
            "linemusic", "audacious", "dopamineplayer", "tidalhifi", "musicpresence"
        ]

        static func isPlayer(_ name: String) -> Bool {
            players.contains(name.lowercased().filter { !$0.isWhitespace && $0 != "-" })
        }

        var isMusic: Bool { type == 2 || (type == 0 && Self.isPlayer(name)) }

        var symbol: String {
            if isMusic { return "music.note" }
            switch type {
            case 1: return "video.fill"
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
                if key.hasPrefix("spotify:") {
                    let id = key.dropFirst("spotify:".count)
                    if !id.isEmpty, id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) {
                        return URL(string: "https://i.scdn.co/image/\(id)")
                    }
                }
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
        var track_id: String? = nil

        var coverURL: URL? {
            guard let raw = album_art_url, let url = URL(string: raw),
                  url.scheme == "https", url.host == "i.scdn.co",
                  url.path.hasPrefix("/image/"), url.user == nil, url.password == nil,
                  url.port == nil else { return nil }
            return url
        }
    }
    struct NowPlaying: Equatable {
        let title: String
        let artist: String?
        let timestamps: Times
        let coverURL: URL?
        let player: String
        let trackID: String?

        func link(_ service: MusicService = .automatic) -> URL {
            let app = ActivityFilter.key(player)
            let provider: MusicService = service != .automatic ? service :
                (["applemusic", "itunes", "cider"].contains(app) ? .apple :
                    (app.contains("youtube") || app == "ytmdesktop" ? .youtube : .spotify))
            if provider == .spotify, let id = trackID, id.count == 22,
               id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) {
                return URL(string: "https://open.spotify.com/track/" + id)!
            }
            let query = [title, artist].compactMap { $0 }.joined(separator: " ")
            if provider == .spotify {
                let encoded = query.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
                return URL(string: "https://open.spotify.com/search/" + encoded)!
            }
            let apple = provider == .apple
            var url = URLComponents(string: apple ? "https://music.apple.com/search" : "https://music.youtube.com/search")!
            url.queryItems = [URLQueryItem(name: apple ? "term" : "q", value: query)]
            return url.url!
        }


        // A partial or future timestamp is not enough for a playback clock.
        func playback(at date: Date) -> ClosedRange<Date>? {
            guard let start = timestamps.begin, let end = timestamps.finish,
                  start <= date, date < end, (1...86400).contains(end.timeIntervalSince(start)) else { return nil }
            return start...end
        }

        static func length(_ interval: ClosedRange<Date>) -> String {
            let seconds = Int(interval.upperBound.timeIntervalSince(interval.lowerBound).rounded())
            return seconds >= 3600
                ? String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
                : String(format: "%d:%02d", seconds / 60, seconds % 60)
        }

        var summary: String { artist.map { title + " · " + $0 } ?? title }

        init?(title: String?, artist: String?, timestamps: Times?, coverURL: URL?, player: String = "Spotify", trackID: String? = nil) {
            self.player = player
            self.trackID = trackID
            func clean(_ raw: String?) -> String? {
                guard let raw else { return nil }
                let text = raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
                return text.isEmpty ? nil : text
            }
            let performer = clean(artist)
            guard let label = clean(title) ?? performer else { return nil }
            self.title = label
            self.artist = performer == label ? nil : performer
            self.timestamps = timestamps ?? Times(start: nil, end: nil)
            self.coverURL = coverURL
        }
    }

    let discord_user: User
    let discord_status: String
    let activities: [Game]
    let spotify: Track?
    let listening_to_spotify: Bool
    func excluding(_ filter: ActivityFilter) -> Presence {
        guard !filter.blocked.isEmpty else { return self }
        let muted = filter.hides("Spotify")
        return Presence(discord_user: discord_user, discord_status: discord_status,
                        activities: activities.filter { $0.type == 4 || !filter.hides($0.name) },
                        spotify: muted ? nil : spotify, listening_to_spotify: !muted && listening_to_spotify)
    }

    struct Display {
        var games: [Game] = []
        var tracks: [NowPlaying] = []
        var other: [Game] = []
        var count: Int { games.count + tracks.count + other.count }
        var soloTrack: NowPlaying? { count == 1 ? tracks.first : nil }
    }

    func display(at date: Date, limit: Int = .max) -> Display {
        // Fill the available rows only after removing expired items. Preserve the
        // provider's order for ties, including multiple simultaneous games.
        let current = activities.filter { ($0.timestamps?.finish ?? .distantFuture) > date }
        let capacity = max(0, limit)
        let games = Array(current.filter { $0.type == 0 && !$0.isMusic }.prefix(capacity))
        var tracks: [NowPlaying] = []
        if let spotify = song(at: date), let track = NowPlaying(
            title: spotify.song, artist: spotify.artist, timestamps: spotify.timestamps, coverURL: spotify.coverURL, trackID: spotify.track_id
        ) {
            tracks.append(track)
        }
        var unnamed: [Game] = []
        for item in current where item.isMusic {
            let isSpotify = item.name.caseInsensitiveCompare("Spotify") == .orderedSame
            // Lanyard can send the same Spotify session in both fields.
            if isSpotify && listening_to_spotify && spotify != nil { continue }
            if let track = NowPlaying(title: item.details, artist: item.state,
                                      timestamps: item.timestamps, coverURL: item.artworkURL, player: item.name) {
                if isSpotify { tracks.insert(track, at: 0) }
                else { tracks.append(track) }
            } else {
                unnamed.append(item)
            }
        }
        tracks = Array(tracks.prefix(capacity - games.count))
        let watching = current.filter { [1, 3, 5].contains($0.type) }
        let statuses = current.filter { $0.type == 4 }
        return Display(games: games, tracks: tracks,
                       other: Array((unnamed + watching + statuses).prefix(capacity - games.count - tracks.count)))
    }

    func song(at date: Date) -> Track? {
        guard listening_to_spotify, let spotify, (spotify.timestamps.finish ?? .distantFuture) > date else { return nil }
        return spotify
    }
}

struct Profile {
    struct Response: Decodable { let data: Presence? }
    var presence: Presence? = nil
    // Preserve the request identity even if the member has since left the server.
    var requestedID: String? = nil
    var image: AvatarImages? = nil
    var banner: CGImage? = nil
    var artworkImages: [URL: CGImage] = [:]
    func artwork(for game: Presence.Game) -> CGImage? {
        game.artworkURL.flatMap { artworkImages[$0] }
    }
    func artwork(for track: Presence.NowPlaying) -> CGImage? {
        track.coverURL.flatMap { artworkImages[$0] }
    }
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
    static func fetch(_ raw: String, source: String = "", artwork: Bool = true) async -> Profile {
        let id = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard validID(id) else {
            return Profile(problem: .invalid)
        }
        do {
            guard let url = endpoint(source)?.appendingPathComponent(id) else { return Profile(problem: .failed) }
            let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
            let (data, response) = try await BotTransport.data(for: request)
            switch response.statusCode {
            case 404: return Profile(problem: source.isEmpty ? .unavailable : .missing)
            case 503: return Profile(problem: .disconnected)
            case 429: return Profile(problem: .limited)
            case 200: break
            default: return Profile(problem: .failed)
            }
            guard let p = try JSONDecoder().decode(Response.self, from: data).data?.excluding(.current),
                  p.discord_user.id == id else { return Profile(problem: .failed) }
            let now = Date()
            if !artwork { return Profile(presence: p) }
            let visible = p.display(at: now)
            // Keep the art tied to the track even when another activity expires.
            let urls = Set(visible.games.prefix(2).compactMap(\.artworkURL)
                         + visible.tracks.prefix(2).compactMap(\.coverURL))
            async let avatar = p.discord_user.avatarSource.load()
            async let banner = Peek.thumbnail(p.discord_user.bannerURL, maxPixels: 640)
            var images: [URL: CGImage] = [:]
            await withTaskGroup(of: (URL, CGImage?).self) { group in
                for url in urls {
                    let pixels = visible.tracks.contains { $0.coverURL == url } ? 288 : 128
                    group.addTask { (url, await Peek.thumbnail(url, maxPixels: pixels)) }
                }
                for await (url, image) in group { images[url] = image }
            }
            return await Profile(presence: p, image: avatar, banner: banner, artworkImages: images,
                                 revision: response.value(forHTTPHeaderField: "X-CordPeek-Revision"))
        } catch { return Profile(problem: .failed) }
    }
}

enum MusicReload {
    // Allow the player to publish the new track before asking WidgetKit to fetch.
    // If the provider still sends the old timestamp, request one further check.
    static func date(fetched: Date, regular: Date, ends: [Date]) -> Date {
        ends.reduce(regular) { next, end in
            let first = end.addingTimeInterval(3)
            let target = first > fetched ? first : end.addingTimeInterval(12)
            return target > fetched ? min(next, target) : next
        }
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
                ordered[index].requestedID = users[index]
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

    func tracks(at date: Date) -> [[Presence.NowPlaying]] {
        profiles.map { $0.presence?.display(at: date, limit: 2).tracks ?? [] }
    }

    // Use the original end times, including a just-expired song that may
    // still be present in the response while Discord switches tracks.
    var musicEnds: [Date] {
        profiles.flatMap { profile -> [Date] in
            guard let p = profile.presence else { return [] }
            var ends = p.activities.filter(\.isMusic).compactMap { $0.timestamps?.finish }
            if p.listening_to_spotify, let end = p.spotify?.timestamps.finish { ends.append(end) }
            return ends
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
