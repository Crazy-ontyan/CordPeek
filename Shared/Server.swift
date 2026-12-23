import Foundation
import ImageIO

struct Destination {
    let server: String
    let url: URL

    init?(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        func valid(_ id: String) -> Bool {
            (15...20).contains(id.count) && id.allSatisfy { $0.isASCII && $0.isNumber }
        }
        var path = text
        if !valid(text) {
            guard let link = URLComponents(string: text), link.scheme == "https",
                  link.host == "discord.com" else { return nil }
            let parts = link.path.split(separator: "/").map(String.init)
            guard (3...4).contains(parts.count), parts[0] == "channels",
                  parts[1] == "@me" || valid(parts[1]), valid(parts[2]),
                  parts.count == 3 || valid(parts[3]) else { return nil }
            path = parts[1] + "/" + parts[2]
        }
        guard let target = URL(string: "https://discord.com/channels/" + path) else { return nil }
        server = String(path.prefix { $0 != "/" })
        url = target
    }
}


struct AvatarDecoration: Decodable, Hashable {
    let asset: String?

    var url: URL? {
        guard let asset, (1...128).contains(asset.utf8.count),
              asset.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-") })
        else { return nil }
        // Request a scaled still instead of downloading the full animated PNG.
        return URL(string: "https://cdn.discordapp.com/avatar-decoration-presets/\(asset).png?size=128&passthrough=false")
    }
}

struct AvatarImages {
    let base: CGImage?
    let decoration: CGImage?
    let plate: CGImage?
}

struct AvatarSource: Hashable {
    let url: String?
    let decoration: AvatarDecoration?
    var nameplate: String? = nil
    var plateURL: URL? {
        guard let raw = nameplate, raw.hasPrefix("nameplates/"), raw.hasSuffix("/"),
              raw.utf8.count <= 200, !raw.contains("//"),
              raw.allSatisfy({ $0.isASCII && ($0.isNumber || $0.isLetter || "_-/".contains($0)) })
        else { return nil }
        return URL(string: "https://cdn.discordapp.com/assets/collectibles/\(raw)static.png")
    }

    func load() async -> AvatarImages {
        async let base = Peek.avatar(url)
        async let frame = Peek.thumbnail(decoration?.url)
        async let plate = Peek.thumbnail(plateURL, maxPixels: 480)
        return await AvatarImages(base: base, decoration: frame, plate: plate)
    }
}

struct Guild: Decodable {
    struct Channel: Decodable {
        let id, name: String
        var locked: Bool? = nil
    }
    struct Member: Decodable {
        struct Game: Decodable { let name: String? }
        let channel_id, avatar_url, username, status: String?
        var game: Game?
        var id: String? = nil
        var bot: Bool? = nil
        var nameplate: String? = nil
        var hints: [ActivityHint]? = nil
        var avatar_decoration_data: AvatarDecoration? = nil

        var avatarSource: AvatarSource {
            AvatarSource(url: avatar_url, decoration: avatar_decoration_data, nameplate: nameplate)
        }

        func starred(in favorites: Set<String>) -> Bool {
            guard bot != true, let id else { return false }
            return favorites.contains(id)
        }

        var online: Bool { ["online", "idle", "dnd"].contains(status ?? "") }

        func rank(in favorites: Set<String>) -> Int {
            return (bot == true ? 4 : 0) + (online ? 0 : 2) + (starred(in: favorites) ? 0 : 1)
        }
    }
    let name: String
    let partial: Bool?
    let presence_count: Int
    let channels: [Channel]
    var members: [Member]
    var member_favorites: Bool? = nil
    var icon_url: String? = nil
    var banner_url: String? = nil

    func iconURL(for server: String) -> URL? {
        assetURL(icon_url, folder: "icons", server: server)
    }

    func bannerURL(for server: String) -> URL? {
        assetURL(banner_url, folder: "banners", server: server)
    }

    private func assetURL(_ raw: String?, folder: String, server: String) -> URL? {
        guard let raw, let url = URL(string: raw),
              url.scheme == "https", url.host == "cdn.discordapp.com", url.port == nil,
              url.user == nil, url.password == nil, url.fragment == nil,
              url.path.hasPrefix("/\(folder)/\(server)/"), url.pathExtension == "png",
              url.pathComponents.count == 4 else { return nil }
        return url
    }

    func roster(matching filter: String, favorites: Set<String> = []) -> [Member] {
        let search = filter.trimmingCharacters(in: .whitespacesAndNewlines)
        return members.filter { search.isEmpty || ($0.username ?? "").localizedCaseInsensitiveContains(search) }
            .sorted {
                let a = $0.rank(in: favorites), b = $1.rank(in: favorites)
                if a != b { return a < b }
                return ($0.username ?? "").localizedCaseInsensitiveCompare($1.username ?? "") == .orderedAscending
            }
    }
}

enum Notice {
    case invalid, shortcut, unavailable, failed, limited, missing, disconnected, setup, voiceUnavailable
    func title(_ l: DisplayLanguage) -> String {
        switch self {
        case .setup: return l("長押しして設定", "Hold to set up")
        case .voiceUnavailable: return l("VCを選び直してください", "Choose another voice channel")
        case .missing: return l("Botの対象IDを確認", "Check configured IDs")
        case .disconnected: return l("Botの接続を確認", "Check bot connection")
        case .invalid: return l("リンクを確認", "Check link")
        case .shortcut: return l("開く", "Open")
        case .unavailable: return l("公開設定を確認", "Check server settings")
        case .failed: return l("取得できません", "Unavailable")
        case .limited: return l("時間をおいて再試行", "Try again later")
        }
    }
}

/// Only the selected label and its expiration are retained in a server timeline.
/// The personal activity card has a separate policy for custom statuses.
struct RosterActivity: Equatable {
    enum Kind { case game, music }
    let kind: Kind
    let text: String
    var end: Date? = nil

    private static func clean(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let text = raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return text.isEmpty ? nil : text
    }

    static func game(_ member: Guild.Member) -> Self? {
        guard member.status != "offline", let name = clean(member.game?.name), !Presence.Game.isPlayer(name) else { return nil }
        return Self(kind: .game, text: name)
    }

    static func select(_ presence: Presence, at date: Date) -> Self? {
        guard presence.discord_status != "offline" else { return nil }
        let visible = presence.display(at: date, limit: 1)
        if let game = visible.games.first, let name = clean(game.name) {
            return Self(kind: .game, text: name, end: game.timestamps?.finish)
        }
        guard let track = visible.tracks.first else { return nil }
        return Self(kind: .music, text: track.title, end: track.timestamps.finish)
    }

    static func usersURL(_ source: String) -> URL? {
        guard !source.isEmpty, let base = Profile.endpoint(source), base.lastPathComponent == "guilds",
              base.deletingLastPathComponent().lastPathComponent == "v1" else { return nil }
        return base.deletingLastPathComponent().appendingPathComponent("users")
    }

    static func fetch(_ id: String, from base: URL) async -> Self? {
        let request = URLRequest(url: base.appendingPathComponent(id),
                                 cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 4)
        guard let (data, response) = try? await BotTransport.data(for: request),
              response.statusCode == 200,
              let payload = try? JSONDecoder().decode(Profile.Response.self, from: data),
              let presence = payload.data, presence.discord_user.id == id else { return nil }
        return select(presence.excluding(.current), at: .now)
    }

    static func lookups(_ members: [Guild.Member], limit: Int) -> [(Int, String)] {
        members.prefix(min(5, max(0, limit))).enumerated().compactMap { i, member in
            guard member.online, member.bot == false, game(member) == nil,
                  let id = member.id, Profile.validID(id) else { return nil }
            return (i, id)
        }
    }

    static func load(_ members: [Guild.Member], limit: Int, source: String) async -> [Int: Self] {
        guard let base = usersURL(source) else { return [:] }
        return await withTaskGroup(of: (Int, Self?).self) { group in
            for (index, id) in lookups(members, limit: limit) {
                group.addTask { (index, await fetch(id, from: base)) }
            }
            var result: [Int: Self] = [:]
            for await (index, value) in group { result[index] = value }
            return result
        }
    }
}

struct Peek {
    var name: String
    var icon: CGImage? = nil
    var banner: CGImage? = nil
    var online = 0
    var favorites = Set<String>()
    var partial = false
    var notice: Notice? = nil
    var url: URL? = nil
    var revision: String? = nil
    var supportsFavorites = false
    var demo = false
    var rows: [Guild.Member] = []
    var faces: [Int: AvatarImages] = [:]
    var rowActivities: [Int: RosterActivity] = [:]

    var musicEnds: [Date] {
        rowActivities.values.compactMap { $0.kind == .music ? $0.end : nil }
    }

    func rowActivity(_ index: Int, at date: Date) -> RosterActivity? {
        guard rows.indices.contains(index) else { return nil }
        if let game = RosterActivity.game(rows[index]) { return game }
        guard rows[index].online, let activity = rowActivities[index],
              (activity.end ?? .distantFuture) > date else { return nil }
        return activity
    }

    var channels: [Guild.Channel] = []
    var members: [Guild.Member] = []
    var summaryFaces: [Int: AvatarImages] = [:]
    var summaryMembers: [Guild.Member] {
        Array(members.lazy.filter { $0.online && $0.bot != true }.prefix(3))
    }
    func voiceParticipants(in room: String? = nil) -> [Guild.Member] {
        let allowed = Set(channels.map(\.id))
        return members.filter { member in
            guard let channel = member.channel_id, allowed.contains(channel) else { return false }
            return room == nil || room == channel
        }
    }

    static let sample = Peek(name: "Megabox", online: 3, demo: true)
    static var rosterDemo: Peek {
        var value = sample
        value.favorites = ["0", "1", "3"]
        value.rows = ["Sora", "Mio", "Ren", "Haru", "Alex"].enumerated().map { i, name in
            Guild.Member(channel_id: i < 3 ? "1" : nil, avatar_url: nil, username: name,
                         status: ["online", "online", "idle", "offline", "offline"][i],
                         game: i == 0 ? .init(name: "Minecraft") : nil, id: String(i))
        }
        value.rowActivities[1] = RosterActivity(kind: .music, text: "Blue Hour")
        value.members = value.rows
        value.channels = [.init(id: "1", name: "Game_chat_1"), .init(id: "2", name: "Lounge")]
        return value
    }
    static let second = Peek(name: "Studio", online: 10, demo: true)

    static func make(_ guild: Guild, title: String, url: URL) -> Peek {
        let counts = Dictionary(grouping: guild.members.compactMap(\.channel_id), by: { $0 })
        let active = guild.channels.filter { counts[$0.id] != nil }
        return Peek(name: title.isEmpty ? guild.name : title, online: guild.presence_count,
                    partial: guild.partial ?? (guild.members.count >= 100 || guild.presence_count > guild.members.count),
                    url: url, channels: active + guild.channels.filter { counts[$0.id] == nil }, members: guild.members)
    }

    static func avatar(_ raw: String?) async -> CGImage? {
        guard let raw, let link = URL(string: raw), link.host == "cdn.discordapp.com" else { return nil }
        return await thumbnail(link)
    }

    private static let thumbnails: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.countLimit = 96
        cache.totalCostLimit = 6 * 1024 * 1024
        return cache
    }()

    static func thumbnail(_ link: URL?, maxPixels: Int = 128) async -> CGImage? {
        guard let link, link.scheme == "https", let host = link.host,
              ["cdn.discordapp.com", "media.discordapp.net", "i.scdn.co"].contains(host),
              link.user == nil, link.password == nil else { return nil }
        let key = "\(maxPixels):\(link.absoluteString)" as NSString
        if let image = thumbnails.object(forKey: key) { return image }
        guard let (data, response) = try? await URLSession.shared.data(for: URLRequest(url: link, timeoutInterval: 3)),
              (response as? HTTPURLResponse)?.statusCode == 200,
              data.count <= 5 * 1024 * 1024 else { return nil }
        guard let image = decodeThumbnail(data, maxPixels: maxPixels) else { return nil }
        thumbnails.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
        return image
    }

    static func decodeThumbnail(_ bytes: Data, maxPixels: Int = 128) -> CGImage? {
        guard !bytes.isEmpty,
              let source = CGImageSourceCreateWithData(bytes as CFData, nil) else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                       kCGImageSourceCreateThumbnailWithTransform: true,
                       kCGImageSourceThumbnailMaxPixelSize: maxPixels]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    static func guildRequest(_ dest: Destination, source: String) -> URLRequest? {
        let endpoint: URL
        if source.isEmpty {
            endpoint = URL(string: "https://discord.com/api/v10/guilds/\(dest.server)/widget.json")!
        } else {
            guard let base = Profile.endpoint(source), !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            else { return nil }
            endpoint = base.appendingPathComponent(dest.server)
        }
        var request = URLRequest(url: endpoint, timeoutInterval: 8)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        return request
    }

    mutating func selectVoiceRoom(_ room: String, serverID: String) {
        guard !room.isEmpty else {
            rows = voiceParticipants()
            return
        }
        guard let channel = channels.first(where: { $0.id == room }) else {
            rows = []
            notice = .voiceUnavailable
            return
        }
        rows = voiceParticipants(in: room)
        name = channel.name
        if Profile.validID(room) {
            url = URL(string: "https://discord.com/channels/\(serverID)/\(room)")
        }
    }

    static func load(_ input: String, label: String, shortcut: Bool, roster: Bool = false, filter: String = "", source: String = "", favorites: Set<String> = [], rowLimit: Int = 5, voiceRoom: String? = nil) async -> Peek {
        if input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return Peek(name: "CordPeek", notice: .setup) }
        guard let dest = Destination(input) else { return Peek(name: "Discord", notice: .invalid) }
        let title = label.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = title.isEmpty ? "Discord" : title
        if shortcut || dest.server == "@me" {
            return Peek(name: fallback, notice: .shortcut, url: dest.url)
        }
        guard let request = guildRequest(dest, source: source) else {
            return Peek(name: fallback, notice: .invalid)
        }
        do {
            let (data, response) = try await BotTransport.data(for: request)
            let notice: Notice
            switch response.statusCode {
            case 200:
                var guild = try JSONDecoder().decode(Guild.self, from: data)
                let excluded = ActivityFilter.current
                for i in guild.members.indices where excluded.hides(guild.members[i].game?.name ?? "") {
                    guild.members[i].game = nil
                }
                let iconURL = guild.iconURL(for: dest.server)
                let bannerURL = guild.bannerURL(for: dest.server)
                async let icon = thumbnail(iconURL)
                async let banner = thumbnail(bannerURL, maxPixels: 768)
                var item = make(guild, title: title, url: dest.url)
                item.supportsFavorites = !source.isEmpty && guild.member_favorites == true
                item.revision = response.value(forHTTPHeaderField: "X-CordPeek-Revision")
                // Discord's public widget uses anonymized IDs. Match only the private roster.
                item.favorites = item.supportsFavorites ? favorites : []
                item.members = guild.roster(matching: "", favorites: item.favorites)
                let summary = item.summaryMembers
                if let voiceRoom {
                    item.selectVoiceRoom(voiceRoom, serverID: dest.server)
                } else if roster {
                    item.rows = filter.isEmpty ? item.members : guild.roster(matching: filter, favorites: item.favorites)
                }
                let visible = Array(item.rows.prefix(min(8, max(0, rowLimit))))
                let privateSource = item.supportsFavorites && voiceRoom == nil ? source : ""
                async let details = RosterActivity.load(visible, limit: rowLimit, source: privateSource)
                let sources = Set((summary + visible).map(\.avatarSource))
                var images: [AvatarSource: AvatarImages] = [:]
                await withTaskGroup(of: (AvatarSource, AvatarImages).self) { group in
                    for face in sources { group.addTask { (face, await face.load()) } }
                    for await (face, image) in group { images[face] = image }
                }
                for (index, member) in visible.enumerated() {
                    item.faces[index] = images[member.avatarSource]
                }
                for (index, member) in summary.enumerated() {
                    item.summaryFaces[index] = images[member.avatarSource]
                }
                item.rowActivities = await details
                item.icon = await icon
                item.banner = await banner
                return item
            case 403, 404: notice = source.isEmpty ? .unavailable : .missing
            case 503: notice = .disconnected
            case 429: notice = .limited
            default: notice = .failed
            }
            return Peek(name: fallback, notice: notice, url: dest.url)
        } catch {
            return Peek(name: fallback, notice: .failed, url: dest.url)
        }
    }
}
